-- El NPC le cuenta a su grupo lo que piensa de ti (cuando se lo pides o cuando él lo decide).
-- Si confía en ti y habla bien, todo su grupo te mira mejor; si les advierte, te miran peor.
-- Cada miembro lo recuerda, y si un compañero está cerca, se lo dice en voz alta.
VozGeminiGrupo = {}
local G = VozGeminiGrupo

G.AJUSTES = {
    confianzaMinima = 15,   -- opinión mínima para responder por ti ante su grupo
    favorBase       = 6,    -- cuánto sube la opinión del grupo cuando habla bien de ti...
    favorMaximo     = 12,   -- ...y como máximo
    contra          = -8,   -- cuánto baja cuando les advierte sobre ti
    liderMultiplica = 1.5,  -- el líder del grupo convence más
    esperaHoras     = 24,   -- solo puede responder por ti una vez al día (de juego)
    cercaCompanero  = 15,   -- si un compañero está a esta distancia, se lo dice en voz alta
}

local ultimaVez = {} -- uid -> horas de juego en que habló bien de ti

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function registroDe(npc)
    return seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
end

local function horas()
    return getGameTime():getWorldAgeHours()
end

-- Todos los miembros vivos de su grupo (estén cerca o no)
function G.miembros(record)
    local miembros = {}
    local grupo = type(record.memory) == "table" and record.memory.groupId or nil
    if not grupo then return miembros end
    pcall(ProjectALife.ActorRegistry.each, function(otro)
        if otro.uid ~= record.uid and otro.lifecycle ~= "dead" and type(otro.memory) == "table"
                and otro.memory.groupId == grupo then
            table.insert(miembros, otro)
        end
        return #miembros > 40
    end)
    return miembros
end

-- El compañero más cercano a ella que esté a la vista (para decírselo en voz alta)
local function companeroCerca(npc, miembros)
    local mejor, md = nil, nil
    local x, y = npc.shell:getX(), npc.shell:getY()
    for _, m in ipairs(miembros) do
        local shell = seguro(ProjectALife.Speech.findShell, m.uid)
        if shell and seguro(shell.isDead, shell) ~= true then
            local d = math.sqrt((shell:getX() - x) ^ 2 + (shell:getY() - y) ^ 2)
            if d <= G.AJUSTES.cercaCompanero and (md == nil or d < md) then mejor, md = shell, d end
        end
    end
    return mejor
end

-- Devuelve resultado, línea para Gemini (la línea entre paréntesis explica lo que pasó)
function G.contar(npc, player, mensaje, postura)
    if not npc or not player then return "sin_efecto", "" end
    local record = registroDe(npc)
    if type(record) ~= "table" then return "sin_efecto", "" end
    mensaje = (mensaje and mensaje ~= "") and mensaje or "lo que piensas de esta persona"
    local nombre = npc.nombre or seguro(ProjectALife.Names.of, record) or "alguien de tu grupo"

    local miembros = G.miembros(record)
    if #miembros == 0 then
        return "sin_grupo", "(No tienes un grupo a quién contarle: andas solo. Díselo a la persona a tu manera.)"
    end

    local opinionApi = ProjectALife.NpcOpinion
    local opinion = seguro(opinionApi.valueOf, record, player) or 0
    local delta, motivo = 0, nil

    if postura == "a_favor" then
        if opinion < G.AJUSTES.confianzaMinima then
            print("[VozGemini] " .. nombre .. " no confia lo suficiente para responder por ti (" .. opinion .. ")")
            return "no_confias", "(Todavía NO confías lo suficiente en esta persona como para responder por ella"
                .. " ante tu grupo. Díselo a tu manera: que primero se lo tiene que ganar.)"
        end
        local ultima = ultimaVez[npc.uid]
        if ultima and horas() - ultima < G.AJUSTES.esperaHoras then
            return "ya_lo_hiciste", "(Ya les hablaste bien de esta persona hace poco; tu grupo ya lo sabe.)"
        end
        ultimaVez[npc.uid] = horas()
        delta = math.min(G.AJUSTES.favorMaximo, G.AJUSTES.favorBase + math.floor(opinion / 15))
        motivo = nombre .. " vouched for you."
    elseif postura == "en_contra" then
        delta = G.AJUSTES.contra
        motivo = nombre .. " warned them about you."
    end

    local lider = type(record.memory) == "table" and record.memory.groupRole == "leader"
    if lider then delta = math.floor(delta * G.AJUSTES.liderMultiplica + 0.5) end

    -- Cada miembro cambia su opinión de ti y lo recuerda
    local cambiados = 0
    for _, m in ipairs(miembros) do
        if delta ~= 0 and opinionApi and seguro(opinionApi.adjust, m, player, delta, motivo) == true then
            cambiados = cambiados + 1
        end
        if VozGeminiMemoria then
            seguro(VozGeminiMemoria.recordar, m.uid, nombre .. " les contó sobre esta persona: \"" .. mensaje .. "\"")
        end
    end
    print(string.format("[VozGemini] %s le conto a su grupo (%d miembros, %s, %+d opinion): %s",
        nombre, #miembros, tostring(postura), delta, mensaje))

    -- Si un compañero está cerca, se lo dice en voz alta (después de responderte)
    local companero = companeroCerca(npc, miembros)
    if companero and VozGeminiCharla then
        seguro(VozGeminiCharla.encolar, npc.shell, companero,
            "Cuéntale a tu compañero sobre la persona que está contigo: " .. mensaje, 8000)
    end

    local cuando = companero and "Se lo vas a decir ahora mismo a un compañero que está cerca."
        or "Se lo vas a contar a tu grupo cuando los veas."
    if postura == "a_favor" then
        return "aceptado", "(Aceptas responder por esta persona ante tu grupo" .. (lider and ", y como eres el líder te harán caso" or "")
            .. ". " .. cuando .. ")"
    elseif postura == "en_contra" then
        return "advertido", "(Les vas a advertir a tu grupo sobre esta persona. " .. cuando .. ")"
    end
    return "informado", "(Les vas a pasar el dato a tu grupo. " .. cuando .. ")"
end
