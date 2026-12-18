-- Director de reacciones: decide CUÁNDO un NPC te habla por su cuenta, mirando lo que pasa.
-- A-Life saluda poco; esto hace que reaccionen a ti: te ven llegar, te acercas de golpe,
-- hay un zombie detrás tuyo, estás sangrando, matas un zombie frente a ellos o llevan rato en silencio.
-- También socializan: te saludan cuando llegas cerca, sacan conversación y se despiden cuando te vas.
-- Qué dicen lo decide Gemini con su personalidad, su opinión de ti y su situación.
VozGeminiReacciones = {}
local R = VozGeminiReacciones

R.AJUSTES = {
    cadaMs        = 1500,    -- cada cuánto revisa
    radio         = 14,      -- casillas: hasta dónde te "ven"
    reencuentroMs = 180000,  -- si no te veía hace 3 min, te saluda de nuevo como si llegaras
    saludoRadio   = 7,       -- te saluda cuando llegas a esta distancia (la de conversar)
    saludoProb    = 85,      -- % de que te salude (no todos son simpáticos)
    saludoVenceMs = 90000,   -- si no llegas cerca en este tiempo, se le pasa
    despedidaDesde = 9,      -- estuviste cerca, conversaron, y ahora te alejas a esta distancia...
    despedidaProb = 60,      -- ...% de que se despida
    conversoMs    = 300000,  -- "conversaron" = en los últimos 5 min
    acercaDesde   = 6,       -- estabas a 6+ casillas...
    acercaHasta   = 3.5,     -- ...y en pocos segundos quedaste a 3.5 o menos
    acercaMs      = 4000,
    silencioRadio = 6,       -- cerca sin hablar...
    silencioMs    = 15000,   -- ...durante 15 s
    charlaProb    = 65,      -- % de que saque conversación cada vez que toca
    charlaCadaMs  = 80000,   -- y como máximo una vez cada 80 s por NPC
    heridoRadio   = 7,
    heridoCadaMs  = 180000,
    zombieRadio   = 3.5,     -- un zombie así de cerca tuyo...
    zombieCadaMs  = 40000,
    ayudaRadio    = 15,      -- peleando o superados, te piden ayuda a gritos si estás a esta distancia
    ayudaCadaMs   = 60000,
    curarmeCadaMs = 300000,  -- herido, te pide que lo cures (como máximo cada 5 min)
    favorProb     = 30,      -- % de que una charla sea pedirte un favor (una tarea)
    favorCadaMs   = 900000,  -- como máximo un favor cada 15 min por NPC
    matarRadio    = 10,
    matarProb     = 35,
}

-- Temas para sacar conversación (se eligen al azar, sin repetir los últimos con la misma persona)
R.TEMAS = {
    { "pregunta", "pregúntale de dónde viene o qué hacía antes del brote" },
    { "pregunta", "pregúntale cuánto tiempo lleva sobreviviendo sola y cómo lo ha hecho" },
    { "pregunta", "pregúntale qué anda buscando por aquí o hacia dónde va" },
    { "pregunta", "pregúntale por algo que lleva puesto o en las manos (su arma, su ropa, su mochila)" },
    { "contar", "cuéntale algo corto de tu vida antes del brote (tu trabajo, tu familia, tu barrio)" },
    { "contar", "cuéntale algo que extrañas del mundo de antes" },
    { "contar", "comenta algo de alguien de tu grupo (por su nombre si lo sabes), o de lo que hacen ustedes aquí" },
    { "contar", "cuéntale un rumor que escuchaste: otro grupo, algo en la radio, un lugar peligroso o con provisiones" },
    { "comentar", "comenta algo del lugar donde están, o de lo que estás haciendo ahora mismo" },
    { "comentar", "comenta la hora, el clima o el frío, como lo haría alguien cansado de esta vida" },
    { "comentar", "quéjate de algo cotidiano: el hambre, dormir mal, la comida en lata, el ruido de los zombies" },
    { "comentar", "di algo con humor negro sobre el fin del mundo" },
    { "plan", "comenta qué necesita tu grupo o qué piensas hacer mañana; quizá pídele una mano" },
}
R.TEMAS_AMIGO = {
    { "pregunta", "pregúntale cómo está de verdad, si ha dormido o comido" },
    { "contar", "cuéntale algo personal, algo que no le contarías a un desconocido" },
    { "plan", "propónle algo: ir a buscar algo juntos, cubrirse la espalda, quedarse con ustedes" },
    { "comentar", "recuérdale algo que pasó entre ustedes (si está en tu memoria) y coméntalo" },
}

local function elegirTema(e, amigo)
    local opciones = {}
    for _, tema in ipairs(R.TEMAS) do table.insert(opciones, tema) end
    if amigo then for _, tema in ipairs(R.TEMAS_AMIGO) do table.insert(opciones, tema) end end
    e.temas = e.temas or {}
    local libres = {}
    for _, tema in ipairs(opciones) do
        local usado = false
        for _, u in ipairs(e.temas) do if u == tema[2] then usado = true end end
        if not usado then table.insert(libres, tema) end
    end
    if #libres == 0 then libres, e.temas = opciones, {} end
    local tema = libres[ZombRand(#libres) + 1]
    table.insert(e.temas, tema[2])
    if #e.temas > 4 then table.remove(e.temas, 1) end
    return tema
end

local estado = {}    -- uid -> lo que recuerda de ti

-- ¿Cuándo te pidió un favor este NPC? (si dices "dale" justo después, es que aceptaste)
function R.pidioFavor(uid)
    local e = estado[uid]
    return e and e.favorMs or nil
end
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

    local function proponer(prioridad, npc, motivo, mensaje, urgente, alElegir, funciones)
        if mejor and mejor.prioridad <= prioridad then return end
        if not puede(npc.uid, urgente) then return end
        mejor = { prioridad = prioridad, npc = npc, motivo = motivo, mensaje = mensaje, modo = "charla",
            alElegir = alElegir, funciones = funciones }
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
        -- Basta que ÉL te vea (sin paredes de por medio), aunque tú estés mirando a otro lado
        local te_ve = seguro(player.CanSee, player, c.shell)
        if VozGeminiAlcance and seguro(VozGeminiAlcance.paredesEntre, c.shell, player) == 0 then te_ve = true end
        -- ¿Están conversando ahora? (para saber si despedirse cuando te vayas)
        if c.uid == sesionUid then e.conversoMs = ahora end
        if c.d <= A.saludoRadio then e.cercaMs = ahora end
        if nuevo then e.porSaludar, e.saludoTirado = ahora, nil end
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

                -- 1b) Está peleando contra zombies (o lo superan) y estás cerca: te pide ayuda a gritos
                local valor = seguro(function() return c.shell:getModData().VozGeminiValor end)
                local enApuros = ocupado == "fight" or ocupado == "retreat" or ocupado == "flee"
                    or (type(valor) == "table" and valor.estado == "superado")
                if enApuros and c.d <= A.ayudaRadio and opinion > -20 and (VozGeminiSituacion == nil
                        or (seguro(VozGeminiSituacion.zombies, c.shell) or 0) > 0)
                        and ahora - (e.ayudaMs or -A.ayudaCadaMs) >= A.ayudaCadaMs then
                    proponer(1, npc, "pide ayuda",
                        "Estás peleando contra zombies (o son demasiados para ti) y esta persona está a " .. metros
                        .. " metros. Pídele ayuda a GRITOS, en muy pocas palabras (por ejemplo: \"¡Ayúdame con"
                        .. " estos!\" o \"¡No me dejes solo!\").", true, function() e.ayudaMs = ahora end)
                end

                -- 1c) Está herido y no está peleando: te pide que lo cures (o vendas)
                local heridas = VozGeminiCurar and not ocupado and c.d <= A.saludoRadio
                    and ahora - (e.curarmeMs or -A.curarmeCadaMs) >= A.curarmeCadaMs
                    and seguro(VozGeminiCurar.heridasNPC, c.shell) or nil
                if heridas and heridas.necesita and opinion > -10
                        and not (VozGeminiCurar.estaCurando and VozGeminiCurar.estaCurando(c.uid)) then
                    proponer(4, npc, "pide que lo curen",
                        "Estás herido (" .. VozGeminiCurar.describirNPC(heridas) .. "). Pídele ayuda a esta persona"
                        .. " en 1 o 2 frases, según cuánto confías en ella: que te cure, o que te dé vendas o algo para"
                        .. " el dolor.", false, function() e.curarmeMs = ahora end)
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

                -- 3) Saludo: cuando llegas a distancia de conversar (queda pendiente hasta que le toque)
                if e.porSaludar and ahora - e.porSaludar > A.saludoVenceMs then e.porSaludar = nil end
                if e.porSaludar and not ocupado and c.d <= A.saludoRadio then
                    if e.saludoTirado == nil then e.saludoTirado = tirar(A.saludoProb) end
                    if not e.saludoTirado then
                        e.porSaludar = nil
                    else
                        local conocida = opinion >= 15 or companero
                        proponer(3, npc, "saludo",
                            "Te acabas de encontrar con esta persona (está a unos " .. metros .. " metros)."
                            .. " Salúdala como lo harías tú y empieza una conversación, en 1 o 2 frases cortas:"
                            .. (conocida
                                and " ya la conoces y te cae bien: salúdala con confianza (por su nombre si lo sabes)"
                                    .. " y pregúntale cómo le ha ido o algo de lo que hablaron antes."
                                or " si es un desconocido, preséntate o pregúntale quién es y qué busca, con la"
                                    .. " desconfianza o la curiosidad que te corresponda; si desconfías de ella,"
                                    .. " adviértele que no se acerque más.")
                            .. " Si no desconfías, termina con una pregunta para que te conteste. Nada genérico.",
                            false, function()
                                e.porSaludar, e.saludoTirado, e.saludoMs = nil, nil, ahora
                                e.cercaDesdeMs = ahora -- el silencio se cuenta desde el saludo
                            end)
                    end
                end

                -- 4) Estás sangrando o muy herido
                if herido and not ocupado and c.d <= A.heridoRadio and opinion > -10
                        and ahora - (e.heridoMs or 0) > A.heridoCadaMs and tirar(100) then
                    e.heridoMs = ahora
                    proponer(4, npc, "jugador herido",
                        "Esta persona está sangrando o muy herida. Coméntaselo en UNA frase con tu carácter:"
                        .. " preocupado, práctico (que se venda la herida, que se cure) o burlón, según tu opinión de ella."
                        .. (opinion >= 20 and " Si te cae bien y está cerca, puedes ofrecerte a curarla tú mismo"
                            .. " (llama a curar_herida si decides hacerlo)." or ""), false, nil, opinion >= 20)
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
                    local favor = VozGeminiMisiones and opinion >= -5
                        and ahora - (e.favorMs or -A.favorCadaMs) >= A.favorCadaMs
                        and not seguro(VozGeminiMisiones.tieneMision, player)
                    if favor and tirar(A.charlaProb) and ZombRand(100) < A.favorProb then
                        e.charlaMs = ahora
                        proponer(6, npc, "pide un favor",
                            "Pídele un favor a esta persona, natural, en 1 o 2 frases: algo que tú o tu grupo necesitan"
                            .. " de verdad (que te traiga algo concreto, como cigarros, comida, vendas o pilas; o una"
                            .. " tarea, como revisar una casa o ver cómo está un vecino). Dile qué le darías a cambio."
                            .. " Si acepta, llama a mision con accion 'dar'. Si no quiere, no insistas.",
                            false, function() e.favorMs, e.cercaDesdeMs = ahora, ahora end)
                    elseif tirar(A.charlaProb) then
                        e.charlaMs = ahora
                        local tema = elegirTema(e, opinion >= 25 or companero)
                        proponer(6, npc, "charla: " .. tema[1],
                            "Llevan un rato cerca sin hablar. Saca conversación tú, natural, en 1 o 2 frases cortas: "
                            .. tema[2] .. "." .. (tema[1] == "pregunta" and "" or " Si viene al caso, termina con una"
                            .. " pregunta para que te conteste.") .. " No la saludes de nuevo ni repitas temas que ya"
                            .. " hablaron (mira tu memoria). Habla como una persona, no como un narrador.",
                            false, function() e.cercaDesdeMs = ahora end)
                    else
                        e.charlaMs = ahora - A.charlaCadaMs + 30000 -- vuelve a intentarlo en 30 s
                    end
                end
            end
        end
    end

    -- 7) Te vas después de haber conversado: se despide (una vez)
    for _, c in ipairs(npcsCerca(player)) do
        local e = estado[c.uid]
        if e and e.cercaMs and c.d >= A.despedidaDesde and c.uid ~= sesionUid
                and ahora - (e.despedidaMs or -A.conversoMs) >= 180000
                and ahora - math.max(e.conversoMs or 0, e.saludoMs or 0, e.charlaMs or 0) <= A.conversoMs then
            e.cercaMs = nil
            local record = seguro(ProjectALife.TalkMenu.recordFor, c.uid)
            local npc = record and { uid = c.uid, shell = c.shell, record = record }
            local hostil = npc and VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player)
            if npc and not hostil and not seguro(ProjectALife.Talk.busyWhy, record, ahora) and tirar(A.despedidaProb) then
                proponer(7, npc, "despedida",
                    "La persona con la que estabas hablando se está yendo (ya está a " .. math.floor(c.d + 0.5)
                    .. " metros). Despídete en UNA frase corta, alzando un poco la voz, según tu carácter y lo que"
                    .. " piensas de ella (cuídate, vuelve cuando quieras, ojo con tal lugar, o que no vuelva).",
                    true, function() e.despedidaMs = ahora end) -- "urgente": se despide aunque haya hablado hace poco
            end
        elseif e and c.d >= A.despedidaDesde then
            e.cercaMs = nil
        end
    end

    -- Olvidamos a los que no vemos hace mucho
    for uid, e in pairs(estado) do
        if ahora - (e.vistoMs or 0) > A.reencuentroMs * 2 then estado[uid] = nil end
    end

    if not mejor then return nil end
    if mejor.alElegir then pcall(mejor.alElegir) end
    return { npc = mejor.npc, mensaje = mejor.mensaje, modo = mejor.modo, motivo = mejor.motivo,
        funciones = mejor.funciones }
end
