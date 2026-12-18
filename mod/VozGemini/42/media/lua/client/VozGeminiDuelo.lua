-- Duelo: cuando muere un NPC de A-Life, sus compañeros lo sienten.
-- * El compañero más cercano reacciona en el momento (llanto, shock, desesperación; rabia si lo mataste tú).
-- * Otro compañero cercano le habla a él (se consuelan o se desesperan juntos).
-- * Todo el grupo lo recuerda (memoria), y quedan de duelo unas horas: la voz se les quiebra,
--   les cuesta concentrarse, y si sale el tema, hablan de él.
VozGeminiDuelo = {}
local D = VozGeminiDuelo

D.AJUSTES = {
    radioVer      = 25,   -- casillas: los compañeros a esta distancia lo vieron morir
    radioJugador  = 30,   -- y tú tienes que estar cerca para oír la reacción
    horasCrudo    = 1,    -- horas de juego de duelo "crudo" (voz quebrada, llanto)
    horasDuelo    = 12,   -- horas de juego de tristeza después
}

local duelos = {} -- uid del que está de duelo -> { muerto, porJugador, asesino, horas }

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function horas()
    return seguro(function() return getGameTime():getWorldAgeHours() end) or 0
end

local function uidDe(cuerpo)
    local uid = seguro(ProjectALife.Speech.variable, cuerpo, "ALifeUID")
    if uid ~= nil and tostring(uid) ~= "" then return tostring(uid) end
    return nil
end

local function nombreDe(cuerpo, record)
    return seguro(ProjectALife.Speech.nameOf, cuerpo, record) or "tu compañero"
end

local function dist(a, b)
    return math.sqrt((a:getX() - b:getX()) ^ 2 + (a:getY() - b:getY()) ^ 2)
end

local function recordar(uid, hecho)
    if VozGeminiMemoria then seguro(VozGeminiMemoria.recordar, uid, hecho) end
end

-- ¿Este NPC está de duelo? Devuelve "crudo", "triste" o nil, y los datos
function D.estado(uid)
    local d = duelos[uid]
    if not d then return nil end
    local pasaron = horas() - d.horas
    if pasaron < D.AJUSTES.horasCrudo then return "crudo", d end
    if pasaron < D.AJUSTES.horasDuelo then return "triste", d end
    duelos[uid] = nil
    return nil
end

-- Para las instrucciones de Gemini
function D.contexto(npc)
    local estado, d = D.estado(npc.uid)
    if not estado then return nil end
    local como = d.porJugador and "lo mató la persona que tienes en frente"
        or (d.asesino and ("lo mató " .. d.asesino) or "lo mataron los zombies")
    if estado == "crudo" then
        return "ESTÁS DE DUELO: hace muy poco murió " .. d.muerto .. ", de tu grupo (" .. como .. ")."
            .. " Estás destrozado: te cuesta hablar, se te quiebra la voz, puedes llorar, quedarte en shock o"
            .. " desesperarte. Nada te importa mucho ahora; si te hablan de otra cosa, contestas corto y vuelves a lo que pasó."
    end
    return "Estás de duelo: hace unas horas murió " .. d.muerto .. ", de tu grupo (" .. como .. "). La extrañas;"
        .. " estás más callado y triste. Si sale el tema, hablas de esa persona con cariño o con rabia por cómo murió."
end

-- Muere un NPC: avisamos a su grupo
local function alMorir(cuerpo)
    local uid = uidDe(cuerpo)
    if not uid then return end
    local record = seguro(ProjectALife.ActorRegistry.read, uid) or seguro(ProjectALife.TalkMenu.recordFor, uid)
    if type(record) ~= "table" then return end
    local muerto = nombreDe(cuerpo, record)
    local player = getPlayer()

    -- ¿Quién lo mató?
    local atacante = seguro(cuerpo.getAttackedBy, cuerpo)
    local porJugador = atacante ~= nil and player ~= nil and atacante == player
    local asesino = nil
    if atacante and not porJugador and uidDe(atacante) then
        asesino = nombreDe(atacante, seguro(ProjectALife.ActorRegistry.read, uidDe(atacante)))
    end
    local como = porJugador and "lo mató la persona (el jugador)" or (asesino and ("lo mató " .. asesino)
        or "lo mataron los zombies")

    -- Sus compañeros: todos lo recuerdan; los que están cerca quedan de duelo
    local cercanos = {}
    local miembros = VozGeminiGrupo and seguro(VozGeminiGrupo.miembros, record) or {}
    local ahora = horas()
    for _, m in ipairs(miembros) do
        recordar(m.uid, muerto .. ", de mi grupo, murió: " .. como .. ".")
        duelos[m.uid] = { muerto = muerto, porJugador = porJugador, asesino = asesino, horas = ahora }
        local shell = seguro(ProjectALife.Speech.findShell, m.uid)
        if shell and seguro(shell.isDead, shell) ~= true and dist(shell, cuerpo) <= D.AJUSTES.radioVer then
            table.insert(cercanos, { uid = m.uid, shell = shell, record = m, d = dist(shell, cuerpo) })
        end
    end
    table.sort(cercanos, function(a, b) return a.d < b.d end)
    print("[VozGemini] Murio " .. muerto .. " (" .. como .. "): " .. #miembros .. " companero(s) de duelo, "
        .. #cercanos .. " lo vieron")
    if #cercanos == 0 or not player then return end

    -- El más cercano reacciona en el momento (si estás cerca para oírlo)
    local primero = cercanos[1]
    if dist(primero.shell, player) <= D.AJUSTES.radioJugador and VozGeminiReacciones then
        local mensaje = porJugador
            and ("¡La persona que tienes en frente acaba de MATAR a " .. muerto .. ", de tu grupo! Reacciona de"
                .. " verdad, en 1 o 2 frases: grita su nombre, con dolor y rabia, llorando; maldícela o amenázala.")
            or ("¡" .. muerto .. ", de tu grupo, acaba de morir frente a ti (" .. como .. ")! Reacciona de verdad,"
                .. " en 1 o 2 frases: grita su nombre, llora, quédate en shock o desesperado. No hables como un"
                .. " narrador: estás destrozado.")
        seguro(VozGeminiReacciones.forzar, { uid = primero.uid, shell = primero.shell, record = primero.record },
            "duelo", mensaje)
    end

    -- Otro compañero le habla al primero (se consuelan o se desesperan juntos)
    local segundo = cercanos[2]
    if segundo and VozGeminiCharla and dist(segundo.shell, primero.shell) <= 15 then
        seguro(VozGeminiCharla.encolar, segundo.shell, primero.shell,
            muerto .. ", de su grupo, acaba de morir (" .. como .. "). Háblale a tu compañero que está a tu lado,"
            .. " destrozado: consuélalo, o desespérate con él, o di que hay que salir de aquí. 1 o 2 frases, con la"
            .. " voz quebrada.", 7000)
    end
end

------------------------------------------------------------------------
-- Mueres tú: los NPC que te vieron reaccionan según lo que pensaban de ti
------------------------------------------------------------------------
D.RADIO_JUGADOR = 20

-- Devuelve el NPC que reacciona y su mensaje (o nil si nadie te vio)
function D.jugadorMurio(player)
    local testigos = {}
    pcall(function()
        local lista = getCell():getZombieList()
        for i = 0, lista:size() - 1 do
            local s = lista:get(i)
            local uid = s and not s:isDead() and uidDe(s)
            if uid and dist(s, player) <= D.RADIO_JUGADOR
                    and (not VozGeminiAlcance or (seguro(VozGeminiAlcance.paredesEntre, s, player) or 0) <= 1) then
                local record = seguro(ProjectALife.TalkMenu.recordFor, uid) or seguro(ProjectALife.ActorRegistry.read, uid)
                if type(record) == "table" then
                    local npc = { uid = uid, shell = s, record = record }
                    local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
                    local companero = type(record.memory) == "table" and record.memory.companion ~= nil
                    local hostil = VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player)
                    npc.relacion = (companero or opinion >= 25) and "amigo"
                        or ((hostil or opinion <= -20) and "enemigo" or "neutral")
                    npc.d = dist(s, player)
                    table.insert(testigos, npc)
                end
            end
        end
    end)
    if #testigos == 0 then
        print("[VozGemini] Moriste sin NPC cerca que lo vieran")
        return nil
    end
    -- Primero reacciona un amigo (si hay), si no el más cercano
    local orden = { amigo = 0, enemigo = 1, neutral = 2 }
    table.sort(testigos, function(a, b)
        if orden[a.relacion] ~= orden[b.relacion] then return orden[a.relacion] < orden[b.relacion] end
        return a.d < b.d
    end)
    local mordido = seguro(function() return player:getBodyDamage():IsInfected() end) == true
    for _, t in ipairs(testigos) do
        recordar(t.uid, t.relacion == "amigo" and "Vi morir a la persona que me acompañaba. No pude salvarla."
            or (t.relacion == "enemigo" and "Vi morir a la persona que era mi enemiga." or "Vi morir a una persona que andaba por aquí."))
    end

    local primero = testigos[1]
    local levantarse = mordido and " Estaba mordida: sabes que en un rato se va a levantar como uno de ellos." or ""
    local mensaje
    if primero.relacion == "amigo" then
        mensaje = "¡La persona que te acompañaba (la que te hablaba) acaba de MORIR frente a ti!" .. levantarse
            .. " Reacciona de verdad, en 1 o 2 frases, hablándole a su cuerpo: grita su nombre si lo sabes, llora,"
            .. " desesperado, no lo puedes creer. Estás destrozado."
    elseif primero.relacion == "enemigo" then
        mensaje = "La persona que era tu enemiga acaba de morir frente a ti." .. levantarse
            .. " Reacciona en 1 o 2 frases según quién eres: desprecio, alivio, burla o una frase fría."
    else
        mensaje = "La persona con la que te cruzaste acaba de morir frente a ti." .. levantarse
            .. " Reacciona en 1 o 2 frases: shock, miedo, una oración corta, o algo práctico"
            .. (mordido and " (que hay que alejarse o rematarla antes de que se levante)." or " (que hay que irse de aquí).")
    end
    print("[VozGemini] Moriste: reacciona " .. tostring(nombreDe(primero.shell, primero.record)) .. " ("
        .. primero.relacion .. "), " .. #testigos .. " testigo(s)")

    -- Otro testigo le habla al primero
    local segundo = testigos[2]
    if segundo and VozGeminiCharla and dist(segundo.shell, primero.shell) <= 12 then
        seguro(VozGeminiCharla.encolar, segundo.shell, primero.shell,
            "La persona que estaba con ustedes acaba de morir." .. levantarse .. " Háblale a tu compañero en 1 o 2"
            .. " frases, según lo que sentías por ella: consuélalo, dile que hay que irse, o que se lo buscó.", 9000)
    end
    return { uid = primero.uid, shell = primero.shell, record = primero.record }, mensaje
end

Events.OnZombieDead.Add(function(cuerpo)
    if cuerpo and uidDe(cuerpo) then pcall(alMorir, cuerpo) end
end)
