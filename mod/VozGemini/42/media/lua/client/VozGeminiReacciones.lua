-- Director de reacciones: decide CUÁNDO un NPC te habla por su cuenta, mirando lo que pasa.
-- A-Life saluda poco; esto hace que reaccionen a ti: te ven llegar, te acercas de golpe,
-- hay un zombie detrás tuyo, estás sangrando, matas un zombie frente a ellos o llevan rato en silencio.
-- Qué dicen lo decide Gemini con su personalidad, su opinión de ti y su situación.
VozGeminiReacciones = {}
local R = VozGeminiReacciones

R.AJUSTES = {
    cadaMs        = 1500,    -- cada cuánto revisa
    radio         = 12,      -- casillas: hasta dónde te "ven"
    reencuentroMs = 300000,  -- si no te veía hace 5 min, reacciona como si te viera llegar
    encuentroProb = 70,      -- % de que comente cuando te ve llegar
    acercaDesde   = 6,       -- estabas a 6+ casillas...
    acercaHasta   = 3.5,     -- ...y en pocos segundos quedaste a 3.5 o menos
    acercaMs      = 4000,
    silencioRadio = 5,       -- cerca sin hablar...
    silencioMs    = 25000,   -- ...durante 25 s
    charlaProb    = 40,      -- % de que rompa el silencio cada vez que toca
    charlaCadaMs  = 150000,  -- y como máximo una vez cada 2,5 min por NPC
    heridoRadio   = 7,
    heridoCadaMs  = 180000,
    zombieRadio   = 3.5,     -- un zombie así de cerca tuyo...
    zombieCadaMs  = 40000,
    matarRadio    = 10,
    matarProb     = 35,
}

local estado = {}    -- uid -> lo que recuerda de ti
local enPuertaDesde = nil  -- desde cuándo estás en la puerta de un lugar con NPC adentro
local puertaAvisoMs = {}   -- uid -> última vez que te preguntó quién eres desde adentro
local proximoMs = 0
local muertes = {}   -- zombies que mataste hace poco { x, y, ms }

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Las probabilidades se multiplican por la opción "Ganas de hablar" (100 = normal)
local function tirar(porcentaje)
    local ganas = VozGeminiOpciones and VozGeminiOpciones.valor("GanasDeHablar") or 100
    return ZombRand(100) < porcentaje * (tonumber(ganas) or 100) / 100
end

local function esNPC(cuerpo)
    local uid = seguro(ProjectALife.Speech.variable, cuerpo, "ALifeUID")
    if uid ~= nil and tostring(uid) ~= "" then return tostring(uid) end
    return nil
end

-- ¿Por dónde está algo respecto a hacia dónde miras?
local function lado(player, x, y)
    local dx, dy = x - player:getX(), y - player:getY()
    local f = seguro(player.getForwardDirection, player)
    if not f then return "cerca de ti" end
    local adelante = dx * f:getX() + dy * f:getY()
    local costado = dx * f:getY() - dy * f:getX()
    if adelante < -0.5 then return "detrás de ti" end
    if math.abs(costado) > math.abs(adelante) then
        return costado > 0 and "a tu izquierda" or "a tu derecha"
    end
    return "frente a ti"
end

-- Los NPC de A-Life cerca del jugador (por dentro son zombies con un ALifeUID)
local function npcsCerca(player)
    local lista = {}
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local r2 = R.AJUSTES.radio * R.AJUSTES.radio
    pcall(function()
        local todos = getCell():getZombieList()
        for i = 0, todos:size() - 1 do
            local s = todos:get(i)
            if s ~= nil and not s:isDead() and math.abs(s:getZ() - pz) < 1 then
                local dx, dy = s:getX() - px, s:getY() - py
                local d2 = dx * dx + dy * dy
                if d2 <= r2 then
                    local uid = esNPC(s)
                    if uid then table.insert(lista, { uid = uid, shell = s, d = math.sqrt(d2) }) end
                end
            end
        end
    end)
    table.sort(lista, function(a, b) return a.d < b.d end)
    return lista
end

-- El zombie (de verdad) más cercano al jugador
local function zombieJuntoAlJugador(player)
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local mejor, mz = nil, nil
    pcall(function()
        local todos = getCell():getZombieList()
        for i = 0, todos:size() - 1 do
            local z = todos:get(i)
            if z ~= nil and not z:isDead() and math.abs(z:getZ() - pz) < 1 and not esNPC(z) then
                local dx, dy = z:getX() - px, z:getY() - py
                local d = math.sqrt(dx * dx + dy * dy)
                -- Si hay una pared o puerta cerrada entre medio, no es un peligro para ti
                if d <= R.AJUSTES.zombieRadio and (mejor == nil or d < mejor)
                        and (VozGeminiAlcance == nil or VozGeminiAlcance.puedeLlegar(z, player)) then
                    mejor, mz = d, z
                end
            end
        end
    end)
    return mejor, mz
end

local function sangrando(player)
    local bd = seguro(player.getBodyDamage, player)
    if not bd then return false end
    if (seguro(bd.getNumPartsBleeding, bd) or 0) > 0 then return true end
    return (seguro(bd.getOverallBodyHealth, bd) or 100) < 50
end

-- Anotamos los zombies que matas (los NPC por dentro también son zombies: esos no cuentan)
Events.OnZombieDead.Add(function(zombie)
    pcall(function()
        if esNPC(zombie) then return end
        local player = getPlayer()
        if not player or zombie:getAttackedBy() ~= player then return end
        table.insert(muertes, { x = zombie:getX(), y = zombie:getY(), ms = getTimestampMs() })
    end)
end)

-- Algo pasó que merece una reacción inmediata (por ejemplo, le salvaste la vida)
local forzada = nil
function R.forzar(npc, motivo, mensaje)
    forzada = { npc = npc, motivo = motivo, mensaje = mensaje, modo = "charla", ms = getTimestampMs() }
end

-- Revisa a quién le toca hablar. Devuelve { npc, mensaje, modo, motivo } o nil
-- puede(uid, urgente): las esperas del cliente; sesionUid: con quién ya estás conversando
function R.revisar(player, puede, sesionUid)
    local ahora = getTimestampMs()
    -- Al cargar la partida esperamos unos segundos (si no, todos los de alrededor "te ven llegar" a la vez)
    if R.inicioMs == nil then R.inicioMs = ahora + 8000 end
    if ahora < R.inicioMs then return nil end
    -- Una reacción forzada va primero (si no pasaron más de 6 s)
    if forzada then
        local f = forzada
        if ahora - f.ms > 6000 then
            forzada = nil
        elseif puede(f.npc.uid, true) then
            forzada = nil
            return { npc = f.npc, mensaje = f.mensaje, modo = f.modo, motivo = f.motivo }
        end
    end
    if ahora < proximoMs then return nil end
    proximoMs = ahora + R.AJUSTES.cadaMs
    local A = R.AJUSTES

    -- Muertes viejas fuera
    for i = #muertes, 1, -1 do
        if ahora - muertes[i].ms > 3000 then table.remove(muertes, i) end
    end

    local zd, zombie = zombieJuntoAlJugador(player)
    local herido = sangrando(player)
    local mejor = nil -- { prioridad, ... }

    local function proponer(prioridad, npc, motivo, mensaje, urgente)
        if mejor and mejor.prioridad <= prioridad then return end
        if not puede(npc.uid, urgente) then return end
        mejor = { prioridad = prioridad, npc = npc, motivo = motivo, mensaje = mensaje, modo = "charla" }
    end

    -- 0) Estás en la puerta de un lugar con gente adentro: alguien te pregunta quién eres
    local adentro = VozGeminiPuertas and seguro(VozGeminiPuertas.npcTrasPuerta, player) or nil
    if adentro then
        enPuertaDesde = enPuertaDesde or ahora
        if ahora - enPuertaDesde >= 4000 and ahora - (puertaAvisoMs[adentro.uid] or -120000) >= 120000
                and not (VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, adentro, player)) then
            proponer(2, adentro, "alguien en la puerta",
                "Alguien está afuera, en la puerta de tu refugio, hace unos segundos. Pregúntale a través de la"
                .. " puerta quién es y qué quiere, con la confianza o desconfianza que te corresponda. Una frase corta.")
            if mejor and mejor.npc == adentro then puertaAvisoMs[adentro.uid] = ahora end
        end
    else
        enPuertaDesde = nil
    end

    for _, c in ipairs(npcsCerca(player)) do
        local e = estado[c.uid]
        local nuevo = e == nil or ahora - (e.vistoMs or 0) > A.reencuentroMs
        if e == nil then e = {}; estado[c.uid] = e end
        local antes = e.d

        -- Lo que recuerda de tus movimientos
        if c.d >= A.acercaDesde then e.lejosMs = ahora end
        if c.d > A.silencioRadio then e.cercaDesdeMs = nil
        elseif e.cercaDesdeMs == nil then e.cercaDesdeMs = ahora end
        e.vistoMs, e.d = ahora, c.d

        local record = c.uid ~= sesionUid and seguro(ProjectALife.TalkMenu.recordFor, c.uid) or nil
        local te_ve = seguro(player.CanSee, player, c.shell)
        if record and te_ve ~= false then
            local npc = { uid = c.uid, shell = c.shell, record = record }
            local hostil = VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player)
            local ocupado = seguro(ProjectALife.Talk.busyWhy, record, ahora)
            local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
            local companero = type(record.memory) == "table" and record.memory.companion ~= nil
            local metros = math.floor(c.d + 0.5)
            local advertido = VozGeminiConsecuencias and seguro(VozGeminiConsecuencias.advertenciaDe, c.uid)

            -- Los médicos curan solos a sus compañeros heridos (y lo dicen en voz alta si estás cerca)
            if VozGeminiCurar and not ocupado then
                local paciente = seguro(VozGeminiCurar.automatico, npc)
                if paciente and c.d <= 12 then
                    proponer(3, npc, "va a curar a un companero",
                        "Vas a curar a " .. paciente.nombre .. ", que está herido ("
                        .. VozGeminiCurar.describirNPC(paciente.heridas) .. "). Dilo en voz alta en UNA frase corta,"
                        .. " a " .. paciente.nombre .. " o al aire (por ejemplo: \"Quieto, déjame ver eso\").")
                end
            end

            if not hostil and not advertido then
                -- 1) Un zombie encima tuyo que NO estás viendo (atrás o al costado): te avisa a gritos
                local donde = zombie and lado(player, zombie:getX(), zombie:getY()) or nil
                if zombie and donde ~= "frente a ti" and opinion > -30
                        and ahora - (e.zombieMs or 0) > A.zombieCadaMs then
                    proponer(1, npc, "zombie junto al jugador",
                        "¡Hay un zombie a " .. math.floor(zd + 0.5) .. " metros de esta persona, "
                        .. donde .. "! Avísale YA a gritos, con urgencia,"
                        .. " en muy pocas palabras (por ejemplo: \"¡Cuidado, atrás!\"). Háblale a ella, de tú.", true)
                    if mejor and mejor.npc == npc then e.zombieMs = ahora end
                end

                -- 2) Te acercaste de golpe (y no te tiene confianza)
                if not ocupado and not companero and opinion < 30 and c.d <= A.acercaHasta
                        and e.lejosMs and ahora - e.lejosMs <= A.acercaMs then
                    e.lejosMs = nil
                    proponer(2, npc, "se acerco de golpe",
                        "Esta persona se te acaba de acercar rápido y sin decir nada (ahora está a " .. metros
                        .. " metros). Reacciona en UNA frase según cuánto confías en ella: pregúntale qué quiere,"
                        .. " o si desconfías, dile que se detenga ahí.")
                end

                -- 3) Te ve llegar
                if nuevo and not ocupado and tirar(A.encuentroProb) then
                    local viene = antes == nil and "" or (c.d < antes and ", viene hacia ti" or "")
                    proponer(3, npc, "te ve llegar",
                        "Acabas de ver a esta persona a unos " .. metros .. " metros" .. viene .. "."
                        .. " Reacciona en UNA frase corta, como lo harías tú: si la conoces y te cae bien,"
                        .. " salúdala con confianza; si es un desconocido, llámale la atención o pregúntale quién es"
                        .. " y qué busca; si desconfías de ella, adviértele que no se acerque. Nada de saludos genéricos.")
                end

                -- 4) Estás sangrando o muy herido
                if herido and not ocupado and c.d <= A.heridoRadio and opinion > -10
                        and ahora - (e.heridoMs or 0) > A.heridoCadaMs and tirar(100) then
                    e.heridoMs = ahora
                    proponer(4, npc, "jugador herido",
                        "Esta persona está sangrando o muy herida. Coméntaselo en UNA frase con tu carácter:"
                        .. " preocupado, práctico (que se venda la herida, que se cure) o burlón, según tu opinión de ella."
                        .. (opinion >= 20 and " Si te cae bien y está cerca, puedes ofrecerte a curarla tú mismo"
                            .. " (llama a curar_herida si decides hacerlo)." or ""))
                end

                -- 5) Mataste un zombie frente a él
                for i, m in ipairs(muertes) do
                    local dx, dy = m.x - c.shell:getX(), m.y - c.shell:getY()
                    if not ocupado and dx * dx + dy * dy <= A.matarRadio * A.matarRadio then
                        table.remove(muertes, i)
                        if tirar(A.matarProb) then
                            proponer(5, npc, "mataste un zombie",
                                "Esta persona acaba de matar a un zombie frente a ti. Coméntalo en UNA frase corta"
                                .. " según tu carácter: admiración, burla, alivio, o una crítica por el ruido que hizo.")
                        end
                        break
                    end
                end

                -- 6) Llevan rato cerca en silencio: saca tema (con "ganas de hablar" en 0, nunca)
                if not ocupado and opinion > -20 and e.cercaDesdeMs and ahora - e.cercaDesdeMs >= A.silencioMs
                        and ahora - (e.charlaMs or -A.charlaCadaMs) >= A.charlaCadaMs then
                    if tirar(A.charlaProb) then
                        e.charlaMs = ahora
                        proponer(6, npc, "rompe el silencio",
                            "Llevan un rato cerca sin hablar. Rompe el silencio tú, con UNA frase natural: algo sobre"
                            .. " lo que estás haciendo, el lugar, la hora o el clima, un recuerdo de tu vida, o una"
                            .. " pregunta sobre esta persona. No la saludes de nuevo.")
                    else
                        e.charlaMs = ahora - A.charlaCadaMs + 30000 -- vuelve a intentarlo en 30 s
                    end
                end
            end
        end
    end

    -- Olvidamos a los que no vemos hace mucho
    for uid, e in pairs(estado) do
        if ahora - (e.vistoMs or 0) > A.reencuentroMs * 2 then estado[uid] = nil end
    end

    if not mejor then return nil end
    return { npc = mejor.npc, mensaje = mejor.mensaje, modo = mejor.modo, motivo = mejor.motivo }
end
