-- Consecuencias reales de cómo le hablas a un NPC, usando los sistemas de A-Life:
--   * su opinión de ti (reputación) baja si lo insultas, lo amenazas o ignoras sus advertencias,
--     y la noticia corre a su grupo;
--   * acumula TENSIÓN contigo: primero te advierte, después EMPUÑA EL ARMA (enfrentamiento de A-Life)
--     y si sigues, se vuelve HOSTIL (lo mismo que hace A-Life cuando le apuntas con un arma).
VozGeminiConsecuencias = {}
local C = VozGeminiConsecuencias

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- ===== Ajustes =====

-- Cuánto baja su opinión de ti (en A-Life va de -100 a 100) y cuánta tensión suma
C.TONO = {
    grosero = { opinion = -4,  tension = 0.5, motivo = "You were rude to them." },
    insulto = { opinion = -8,  tension = 1,   motivo = "You insulted them to their face." },
    amenaza = { opinion = -12, tension = 2,   motivo = "You threatened them." },
}
C.TENSION_ARMA    = 3      -- con esta tensión, saca el arma y te apunta
C.TENSION_HOSTIL  = 5      -- con esta tensión, se vuelve hostil y ataca
C.TENSION_BAJA_MS = 90000  -- la tensión baja 1 punto cada 90 s

C.CASTIGO_ADVERTENCIA = { -5, "You ignored their warning to keep back." } -- se multiplica por el nivel
C.ADVERTENCIA_MS = 30000   -- cuánto tiempo vigila si le haces caso a una advertencia
C.ACERCARSE      = 0.7     -- un paso más cerca ya cuenta como "no hacer caso"
C.PEGADO         = 1.5     -- a esta distancia ya estás encima de él (cuenta aunque no hayas avanzado tanto)
C.CERCA_MAX      = 7       -- solo cuenta si quedas a menos de esta distancia
-- Nivel 1: te advirtió. Das el paso -> saca el arma y te apunta (nivel 2). Das otro -> ataca.

C.PERDON_TOLERA_MS = 240000 -- si te perdona, él y su grupo te toleran 4 minutos
C.DISCULPA_SUBE    = 2       -- una disculpa sincera sube un poco su opinión...
C.DISCULPA_CADA_MS = 600000  -- ...como máximo una vez cada 10 minutos

local tensiones = {}       -- uid -> { valor, ms }
local intentosPiedad = {}  -- uid -> cuántas veces le has rogado (se cansa)
local ultimaDisculpa = {}  -- uid -> ms
local advertencias = {}    -- uid -> { npc, nivel, distancia, hastaMs, linea }

-- ===== Ayudas =====

local function distancia(shell, player)
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local function registroDe(npc)
    return seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
end

local function esCompanero(record)
    return type(record) == "table" and type(record.memory) == "table" and record.memory.companion ~= nil
end

-- Si te cae bien o es tu compañero, no le importa que te acerques
local function teTieneConfianza(npc, player)
    local record = registroDe(npc)
    if esCompanero(record) then return true end
    if seguro(ProjectALife.TalkSocial.mood, record, player) == "warm" then return true end
    local valor = seguro(ProjectALife.NpcOpinion.valueOf, record, player)
    return type(valor) == "number" and valor >= 41
end

-- ¿Te está apuntando (enfrentamiento de A-Life) o ya es tu enemigo?
function C.enTension(npc, player)
    if not npc or not player then return false end
    local record = registroDe(npc)
    if seguro(ProjectALife.Standoff.talking, record, player) == true then return true end
    return seguro(ProjectALife.Relations.hostileToPlayer, record, player) == true
end

-- ===== Acciones de A-Life =====

-- A-Life lo pone en guardia contra ti (lo mismo que hace con insultos o amenazas escritas)
function C.escalar(npc, player)
    local talk, speech = ProjectALife and ProjectALife.Talk, ProjectALife and ProjectALife.Speech
    if not talk or not speech then return end
    local record = registroDe(npc)
    local ctx = seguro(speech.contextFor, record, player) or {}
    ctx.stance = seguro(talk.stance, record, player) or ctx.stance
    pcall(talk.escalate, record, npc.shell, player, ctx, getTimestampMs())
end

-- Baja su opinión de ti, y la noticia llega a su grupo
function C.bajarOpinion(npc, player, delta, motivo)
    local opinion = ProjectALife and ProjectALife.NpcOpinion
    if not opinion or not seguro(opinion.enabled) then return false end
    local record = registroDe(npc)
    local ok = seguro(opinion.adjust, record, player, delta, motivo) == true
    if ok then seguro(opinion.spreadTo, record, player, delta, motivo, false) end
    print("[VozGemini] Opinion de " .. tostring(npc.nombre or npc.uid) .. ": " .. delta .. " (" .. motivo .. ")")
    return ok
end

-- Saca el arma y te apunta: empieza un enfrentamiento de A-Life (si te acercas o haces algo raro, dispara)
function C.empunar(npc, player)
    local standoff = ProjectALife and ProjectALife.Standoff
    if not standoff then return false end
    local record = registroDe(npc)
    local ok, s, razon = pcall(standoff.start, record, npc.shell, player, "surprise", nil, getTimestampMs())
    local logro = ok and s ~= nil
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " empuña su arma: "
        .. (logro and "si" or ("no (" .. tostring(ok and razon or s) .. ")")))
    return logro
end

-- Se vuelve hostil con su grupo y ataca (lo mismo que hace A-Life cuando le apuntas con un arma)
function C.volverHostil(npc, player)
    local act = ProjectALife and ProjectALife.HostileAct
    if not act then return false end
    local record = registroDe(npc)
    local ok, r = pcall(act.turn, record, npc.shell, player, "aim", getTimestampMs())
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " se vuelve HOSTIL: " .. tostring(ok and r))
    tensiones[npc.uid] = nil
    advertencias[npc.uid] = nil
    return ok and r == true
end

-- ===== Tensión =====

local function tensionActual(uid)
    local t = tensiones[uid]
    if not t then return 0 end
    local bajada = math.floor((getTimestampMs() - t.ms) / C.TENSION_BAJA_MS)
    if bajada > 0 then
        t.valor = math.max(0, t.valor - bajada)
        t.ms = t.ms + bajada * C.TENSION_BAJA_MS
    end
    return t.valor
end

-- Suma tensión y decide: nil (nada), "arma" (te apunta) u "hostil" (te ataca)
-- Tensión actual con este NPC (para la voz)
function C.tension(uid)
    return tensionActual(uid)
end

function C.subirTension(npc, player, cuanto, amenazo)
    local record = registroDe(npc)
    if esCompanero(record) then return nil end
    local antes = tensionActual(npc.uid)
    local valor = antes + cuanto
    tensiones[npc.uid] = { valor = valor, ms = getTimestampMs() }

    -- Amenazarlo mientras ya te apunta: cruzaste la línea
    local apuntando = seguro(ProjectALife.Standoff.talking, record, player) == true
    if (apuntando and amenazo) or valor >= C.TENSION_HOSTIL then
        if C.volverHostil(npc, player) then return "hostil" end
    end
    if antes < C.TENSION_ARMA and valor >= C.TENSION_ARMA and not apuntando then
        if C.empunar(npc, player) then
            C.vigilarApuntando(npc, player)
            return "arma"
        end
    end
    return nil
end

-- ===== Calmar las cosas: súplicas y disculpas =====

local function bajarTension(npc, cuanto)
    local valor = math.max(0, tensionActual(npc.uid) - cuanto)
    tensiones[npc.uid] = { valor = valor, ms = getTimestampMs() }
    advertencias[npc.uid] = nil -- te disculpaste: se olvida la advertencia en curso
end

-- ¿Hay un enfrentamiento de A-Life contigo en el que participa este NPC?
local function enfrentamiento(npc, player)
    local standoff = ProjectALife and ProjectALife.Standoff
    if not standoff then return nil end
    local s = seguro(standoff.stateFor, player)
    if not s or s.phase == "done" or s.phase == "turning" then return nil end
    for _, uid in ipairs(s.members or {}) do
        if uid == npc.uid then return s end
    end
    return nil
end

-- Te rindes en el enfrentamiento (lo mismo que levantar las manos en A-Life)
function C.rendirse(player)
    local standoff = ProjectALife and ProjectALife.Standoff
    return standoff ~= nil and seguro(standoff.onPlayerEmote, player, "surrender") == true
end

-- ¿La hostilidad la provocamos nosotros (y se puede perdonar)?
local function hostilidadPerdonable(npc, player)
    local act = ProjectALife and ProjectALife.HostileAct
    if not act then return false end
    local record = registroDe(npc)
    local key = seguro(act.keyOf, player)
    return key ~= nil and seguro(act.live, record.memory, key) == true
end

-- ¿Te perdona? Depende de quién es, de su opinión de ti y de cuántas veces le has rogado
function C.decidirPiedad(npc, player)
    local record = registroDe(npc)
    local ctx = seguro(ProjectALife.Speech.contextFor, record, player) or {}
    local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
    local p = 40 + opinion * 0.3
    local temperamento = { fresh = 20, seasoned = 0, veteran = -10, predator = -40 }
    p = p + (temperamento[ctx.temperament or ""] or 0)
    local tipo = { rescue = 20, family = 15, civilian = 10, worker = 5,
                   raider = -25, gang = -15, crime = -15, prison = -10, outlaw = -10 }
    p = p + (tipo[ctx.register or ""] or 0)
    local intentos = intentosPiedad[npc.uid] or 0
    p = p - intentos * 15
    intentosPiedad[npc.uid] = intentos + 1
    p = math.max(5, math.min(90, p))
    local perdona = ZombRand(100) < p
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " decide si perdona (" .. math.floor(p) .. "%): "
        .. (perdona and "SI" or "no"))
    return perdona
end

-- Termina la hostilidad de él y su grupo, y te toleran un rato (el "déjalo estar" de A-Life)
function C.perdonar(npc, player)
    local act, reg = ProjectALife and ProjectALife.HostileAct, ProjectALife and ProjectALife.ActorRegistry
    if not act or not reg then return false end
    local key = seguro(act.keyOf, player)
    if not key then return false end
    local record = registroDe(npc)
    local miembros = seguro(act.crewOf, record, npc.shell) or {}
    if #miembros == 0 then miembros = { { record = record } } end
    for _, m in ipairs(miembros) do
        local actual = m.record and seguro(reg.read, m.record.uid)
        if actual then
            pcall(reg.update, actual.uid, actual.revision, function(r)
                if type(r.memory) == "table" and type(r.memory.hostileAct) == "table" then
                    r.memory.hostileAct[key] = nil
                end
            end)
        end
    end
    pcall(ProjectALife.Talk.tolerate, record, ProjectALife.Speech.playerKey(player), getTimestampMs() + C.PERDON_TOLERA_MS)
    tensiones[npc.uid] = nil
    advertencias[npc.uid] = nil
    intentosPiedad[npc.uid] = nil
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " te perdona: su grupo deja de atacarte")
    return true
end

-- Súplica o disculpa. Devuelve (texto para Gemini, acción)
--   acción "rendicion": te rendiste en el enfrentamiento (A-Life ya lo procesó, no hay que pasarle la frase)
--   acción "perdon": te perdonó y dejó de atacarte
local function calmar(npc, player, tono)
    local record = registroDe(npc)

    -- 1) Te está apuntando: rogar = rendirse (manos arriba en A-Life)
    if enfrentamiento(npc, player) then
        if tono == "suplica" and C.rendirse(player) then
            bajarTension(npc, 2)
            return "Te está rogando y se rinde, con las manos arriba. Decide según tu personalidad qué haces con él:"
                .. " puedes humillarlo, quitarle lo que tiene o dejarlo ir, pero baja un poco la tensión.", "rendicion"
        end
        bajarTension(npc, 1)
        return "Intenta calmar las cosas mientras le apuntas. Sigues desconfiando, pero escuchas.", nil
    end

    -- 2) Ya te está atacando
    local hostil = seguro(ProjectALife.Relations.hostileToPlayer, record, player) == true
    if hostil then
        if tono ~= "suplica" then
            return "Intenta disculparse, pero ya estás atacándolo: no te basta con eso.", nil
        end
        if hostilidadPerdonable(npc, player) and C.decidirPiedad(npc, player) then
            C.perdonar(npc, player)
            return "Te suplicó por su vida y DECIDISTE PERDONARLO: bajas el arma y le dices que se largue"
                .. " y no vuelva. Sigues furioso, pero lo dejas ir.", "perdon"
        end
        return "Te suplicó por su vida, pero NO te convence: sigues decidido a atacarlo. Díselo.", nil
    end

    -- 3) Está tenso pero no te ataca: baja la tensión
    bajarTension(npc, tono == "suplica" and 2 or 1)
    if tono == "disculpa" then
        local ahora = getTimestampMs()
        if ahora - (ultimaDisculpa[npc.uid] or -C.DISCULPA_CADA_MS) >= C.DISCULPA_CADA_MS then
            ultimaDisculpa[npc.uid] = ahora
            local opinion = ProjectALife and ProjectALife.NpcOpinion
            if opinion and seguro(opinion.enabled) then
                seguro(opinion.adjust, record, player, C.DISCULPA_SUBE, "They apologized.")
            end
        end
        return "Te pidió disculpas. La tensión baja un poco: puedes aceptarlo a tu manera, aunque sigas con cautela.", nil
    end
    return "Te ruega que lo dejes en paz. La tensión baja: decide según tu personalidad si lo dejas tranquilo.", nil
end

-- Lo que dijiste por voz según Gemini: "amable", "neutral", "grosero", "insulto" o "amenaza"
-- Devuelve un texto para Gemini con la consecuencia (o nil si no hubo) y la acción ("arma"/"hostil"/nil)
local function activas()
    return not VozGeminiOpciones or VozGeminiOpciones.valor("Consecuencias") ~= false
end

C.AMABLE_SUBE    = 2       -- hablarle bien sube un poco su opinión de ti...
C.AMABLE_TOPE    = 30      -- ...hasta este punto (para más confianza, hay que hacer cosas, no solo hablar)
C.AMABLE_CADA_MS = 180000  -- ...como máximo una vez cada 3 minutos por NPC
local ultimaAmabilidad = {}

local function amable(npc, player)
    local record = registroDe(npc)
    local valor = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
    local ahora = getTimestampMs()
    if valor >= C.AMABLE_TOPE or ahora - (ultimaAmabilidad[npc.uid] or -C.AMABLE_CADA_MS) < C.AMABLE_CADA_MS then
        return nil, nil
    end
    ultimaAmabilidad[npc.uid] = ahora
    bajarTension(npc, 0.5)
    C.bajarOpinion(npc, player, C.AMABLE_SUBE, "You were kind to them.")
    return "Te habló con amabilidad: te cae un poco mejor.", nil
end

function C.porTono(npc, player, tono)
    if not activas() then return nil, nil end
    if tono == "amable" and npc and player then return amable(npc, player) end
    if (tono == "suplica" or tono == "disculpa") and npc and player then
        return calmar(npc, player, tono)
    end
    local t = C.TONO[tono or ""]
    if not t or not npc or not player then return nil, nil end
    C.bajarOpinion(npc, player, t.opinion, t.motivo)
    if tono ~= "grosero" then C.escalar(npc, player) end
    local accion = C.subirTension(npc, player, t.tension, tono == "amenaza")

    if accion == "hostil" then
        return "Cruzó la línea. Ahora es tu ENEMIGO y lo vas a atacar en este mismo instante.", accion
    elseif accion == "arma" then
        return "Ya fue demasiado: SACASTE TU ARMA y le estás apuntando. Si se acerca o te amenaza otra vez, disparas.", accion
    elseif tono == "amenaza" then
        return "Te acaba de amenazar. Te cae mucho peor y estás en guardia contra esta persona.", nil
    elseif tono == "insulto" then
        return "Te acaba de insultar. Te cae peor y estás molesto con esta persona.", nil
    end
    return "Te habló de forma grosera. Te cae un poco peor.", nil
end

-- ===== Advertencias: "no te acerques más" =====

local PALABRAS_ADVERTENCIA = {
    "stop", "stay", "back off", "step back", "get back", "close enough", "far enough", "right there",
    "hold it", "don't move", "dont move", "keep your distance", "not a step", "no closer", "closer", "freeze",
    "alto ahí", "alto ahi", "quieto", "atrás", "atras", "retrocede", "no te acerques", "ni un paso",
    "un paso más", "un paso mas", "no des un paso", "no avances", "detente", "quédate ahí", "quedate ahi",
    "aléjate", "alejate", "no te muevas", "mantén la distancia", "manten la distancia", "ahí mismo", "ahi mismo",
    "no te me acerques", "ni se te ocurra acercarte", "más cerca", "mas cerca",
}

function C.esAdvertencia(linea)
    local l = string.lower(tostring(linea or ""))
    for _, p in ipairs(PALABRAS_ADVERTENCIA) do
        if string.find(l, p, 1, true) then return true end
    end
    return false
end

local function copiaNPC(npc)
    return { uid = npc.uid, shell = npc.shell, record = npc.record, nombre = npc.nombre }
end

-- El NPC te acaba de advertir ("no des un paso más"): anotamos a qué distancia estabas
function C.anotarAdvertencia(npc, player, linea)
    if not npc or not player or not activas() or teTieneConfianza(npc, player) then return false end
    -- Si ya es tu enemigo, no hay nada que advertir: ya te ataca
    if seguro(ProjectALife.Relations.hostileToPlayer, registroDe(npc), player) == true then return false end
    local a = advertencias[npc.uid]
    if a and a.nivel > 1 then return false end -- ya te está apuntando: sigue vigilando eso
    advertencias[npc.uid] = {
        npc = copiaNPC(npc), nivel = 1, distancia = distancia(npc.shell, player),
        hastaMs = getTimestampMs() + C.ADVERTENCIA_MS, linea = linea,
    }
    -- Se queda mirándote, atento a lo que haces
    seguro(ProjectALife.Speech.face, npc.shell, player)
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " te advirtio a "
        .. math.floor(advertencias[npc.uid].distancia * 10 + 0.5) / 10 .. " m: vigilando si te acercas")
    return true
end

-- Ya te está apuntando (sacó el arma): si te acercas, ataca
function C.vigilarApuntando(npc, player)
    advertencias[npc.uid] = {
        npc = copiaNPC(npc), nivel = 2, distancia = distancia(npc.shell, player),
        hastaMs = getTimestampMs() + C.ADVERTENCIA_MS,
    }
end

function C.advertenciaDe(uid)
    return advertencias[uid]
end

-- Cada tick: ¿le hiciste caso? Devuelve la advertencia que subió de nivel (o nil)
function C.revisar(player)
    if not player then return nil end
    local ahora = getTimestampMs()
    for uid, a in pairs(advertencias) do
        local shell = a.npc.shell
        if ahora > a.hastaMs or seguro(shell.isDead, shell) == true then
            advertencias[uid] = nil
        else
            local d = distancia(shell, player)
            local avanzo = d < a.distancia - C.ACERCARSE or (d <= C.PEGADO and a.distancia > C.PEGADO)
            if avanzo and d <= C.CERCA_MAX then
                a.distancia = d
                a.hastaMs = ahora + C.ADVERTENCIA_MS

                -- Ya te apuntaba y diste otro paso: ataca
                if a.nivel >= 2 then
                    advertencias[uid] = nil
                    a.hostil = C.volverHostil(a.npc, player)
                    a.accion = "hostil"
                    return a
                end

                -- Te advirtió y diste el paso igual: se pone en guardia, saca el arma y te apunta
                a.nivel = 2
                C.bajarOpinion(a.npc, player, C.CASTIGO_ADVERTENCIA[1], C.CASTIGO_ADVERTENCIA[2])
                C.escalar(a.npc, player)
                if C.empunar(a.npc, player) then
                    a.accion = "arma"
                    tensiones[uid] = { valor = math.max(tensionActual(uid), C.TENSION_ARMA), ms = ahora }
                else
                    a.accion = "ultimatum" -- no pudo sacar arma: último aviso a gritos
                end
                return a
            end
        end
    end
    return nil
end

-- Qué le pedimos a Gemini según lo que pasó
function C.mensaje(a)
    local metros = math.floor(a.distancia + 0.5)
    if a.hostil or a.accion == "hostil" then
        return "Le advertiste varias veces que no se acercara y lo hizo igual (está a " .. metros .. " metros)."
            .. " Se acabó: lo vas a ATACAR ahora mismo. Grita algo corto y furioso antes de atacar."
    end
    if a.accion == "arma" then
        return "Le advertiste y siguió acercándose (está a " .. metros .. " metros). SACASTE TU ARMA y le estás"
            .. " apuntando: ordénale que se detenga y levante las manos, o disparas. Una sola frase corta, muy tensa."
    end
    return "Le advertiste que no se acercara y la persona dio el paso igual (está a " .. metros .. " metros)."
        .. " Te pones en guardia: dale tu ÚLTIMO aviso a gritos, si da un paso más la atacas."
        .. " Muy tenso, con rabia. Una sola frase corta."
end
