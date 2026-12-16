-- Consecuencias reales de cómo le hablas a un NPC, usando los sistemas de A-Life:
--   * su opinión de ti (reputación) baja si lo insultas, lo amenazas o ignoras sus advertencias,
--     y la noticia corre a su grupo, igual que cuando le robas o le pegas a alguien;
--   * se pone en guardia contra ti (la misma "escalada" que usa A-Life con insultos escritos);
--   * si te advierte que no te acerques y te acercas igual, la advertencia sube de nivel.
VozGeminiConsecuencias = {}
local C = VozGeminiConsecuencias

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Cuánto baja su opinión de ti (en A-Life va de -100 a 100)
C.CASTIGO = {
    grosero = { -4,  "You were rude to them." },
    insulto = { -8,  "You insulted them to their face." },
    amenaza = { -12, "You threatened them." },
}
C.CASTIGO_ADVERTENCIA = { -5, "You ignored their warning to keep back." } -- se multiplica por el nivel

C.ADVERTENCIA_MS = 30000   -- cuánto tiempo vigila si le haces caso a una advertencia
C.ACERCARSE      = 1.5     -- cuántos metros más cerca cuenta como "no hacer caso"
C.CERCA_MAX      = 4       -- solo cuenta si quedas a menos de esta distancia
C.NIVEL_MAX      = 3

local advertencias = {}    -- uid -> { npc, nivel, distancia, hastaMs, linea }

local function distancia(shell, player)
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local function registroDe(npc)
    return seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
end

-- A-Life pone al NPC en guardia contra ti (lo mismo que hace con insultos o amenazas escritas)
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

-- Lo que dijiste por voz según Gemini: "amable", "neutral", "grosero", "insulto" o "amenaza"
-- Devuelve un texto para Gemini con la consecuencia (o nil si no hubo)
function C.porTono(npc, player, tono)
    local castigo = C.CASTIGO[tono or ""]
    if not castigo or not npc or not player then return nil end
    C.bajarOpinion(npc, player, castigo[1], castigo[2])
    if tono ~= "grosero" then C.escalar(npc, player) end
    if tono == "amenaza" then return "Te acaba de amenazar. Te cae mucho peor y estás en guardia contra esta persona." end
    if tono == "insulto" then return "Te acaba de insultar. Te cae peor y estás molesto con esta persona." end
    return "Te habló de forma grosera. Te cae un poco peor."
end

-- ===== Advertencias: "no te acerques más" =====

local PALABRAS_ADVERTENCIA = {
    "stop", "stay", "back off", "step back", "get back", "close enough", "far enough", "right there",
    "hold it", "don't move", "dont move", "keep your distance", "not a step", "no closer", "closer", "freeze",
    "alto", "quieto", "atrás", "atras", "retrocede", "no te acerques", "ni un paso", "distancia", "ahí mismo",
}

function C.esAdvertencia(linea)
    local l = string.lower(tostring(linea or ""))
    for _, p in ipairs(PALABRAS_ADVERTENCIA) do
        if string.find(l, p, 1, true) then return true end
    end
    return false
end

-- Si te cae bien o es tu compañero, no le importa que te acerques
local function teTieneConfianza(npc, player)
    local record = registroDe(npc)
    if type(record.memory) == "table" and record.memory.companion ~= nil then return true end
    if seguro(ProjectALife.TalkSocial.mood, record, player) == "warm" then return true end
    local valor = seguro(ProjectALife.NpcOpinion.valueOf, record, player)
    return type(valor) == "number" and valor >= 41
end

-- El NPC te acaba de advertir: anotamos a qué distancia estabas
function C.anotarAdvertencia(npc, player, linea)
    if not npc or not player or teTieneConfianza(npc, player) then return end
    local a = advertencias[npc.uid]
    if a and a.nivel > 1 then return end -- ya hay una advertencia en curso
    advertencias[npc.uid] = {
        npc = { uid = npc.uid, shell = npc.shell, record = npc.record, nombre = npc.nombre },
        nivel = 1, distancia = distancia(npc.shell, player),
        hastaMs = getTimestampMs() + C.ADVERTENCIA_MS, linea = linea,
    }
end

-- Cada tick: ¿le hiciste caso? Devuelve la advertencia que subió de nivel (o nil)
-- sesionUid: con quién estás conversando ahora (eso no cuenta como acercarse a la mala)
function C.revisar(player, sesionUid)
    if not player then return nil end
    local ahora = getTimestampMs()
    for uid, a in pairs(advertencias) do
        local shell = a.npc.shell
        if ahora > a.hastaMs or seguro(shell.isDead, shell) == true or uid == sesionUid then
            advertencias[uid] = nil
        else
            local d = distancia(shell, player)
            if d < a.distancia - C.ACERCARSE and d <= C.CERCA_MAX then
                a.nivel = a.nivel + 1
                a.distancia = d
                a.hastaMs = ahora + C.ADVERTENCIA_MS
                local castigo = C.CASTIGO_ADVERTENCIA
                C.bajarOpinion(a.npc, player, castigo[1] * (a.nivel - 1), castigo[2])
                C.escalar(a.npc, player)
                if a.nivel >= C.NIVEL_MAX then advertencias[uid] = nil end
                return a
            end
        end
    end
    return nil
end

-- Qué le pedimos a Gemini según el nivel
function C.mensaje(a)
    local metros = math.floor(a.distancia + 0.5)
    if a.nivel >= C.NIVEL_MAX then
        return "Es la TERCERA vez que esta persona se acerca después de que le advertiste que no lo hiciera"
            .. " (ahora está a " .. metros .. " metros). Dale un ultimátum: es tu ÚLTIMO aviso,"
            .. " estás a punto de atacarla. Muy tenso, con rabia. Una sola frase corta."
    end
    return "Le advertiste que no se acercara y la persona SIGUIÓ acercándose (ahora está a " .. metros .. " metros)."
        .. " Dale una segunda advertencia mucho más dura y tensa: que pare ya o habrá consecuencias."
        .. " Una sola frase corta."
end
