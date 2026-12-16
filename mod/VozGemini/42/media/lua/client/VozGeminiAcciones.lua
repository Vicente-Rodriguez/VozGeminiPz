-- Pasa a A-Life lo que dijiste por voz, como si lo hubieras escrito en su chat.
-- A-Life aplica los efectos (presentaciones, reputación, órdenes...) y nos dice
-- qué decidió el NPC; Gemini lo dice con su voz y sus palabras.
VozGeminiAcciones = {}
local A = VozGeminiAcciones

function A.ejecutar(npc, player, frase)
    local talk = ProjectALife and ProjectALife.Talk
    local speech = ProjectALife and ProjectALife.Speech
    if not talk or not speech or not player or not frase or frase == "" then
        return "sin_efecto", ""
    end

    -- Mirar al NPC: A-Life le habla a quien tienes en frente
    if npc and npc.shell then pcall(player.faceThisObject, player, npc.shell) end

    -- Capturamos lo que A-Life le haría decir al NPC, sin mostrarlo ni reproducirlo
    local dichos = {}
    local sayOriginal = speech.say
    speech.say = function(shell, text, options)
        table.insert(dichos, tostring(text))
        if options and options.face then pcall(speech.face, shell, options.face) end
        return true
    end
    local ok, respondio, motivo = pcall(talk.onPlayerText, player, frase, false)
    speech.say = sayOriginal

    if not ok then
        print("[VozGemini] Error en A-Life con '" .. frase .. "': " .. tostring(respondio))
        return "sin_efecto", ""
    end
    local linea = table.concat(dichos, " ")
    print("[VozGemini] A-Life entendio '" .. frase .. "' -> " .. tostring(motivo) .. " | " .. linea)
    return tostring(motivo or "sin_respuesta"), linea
end