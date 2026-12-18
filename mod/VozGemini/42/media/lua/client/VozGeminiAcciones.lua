-- Pasa a A-Life lo que dijiste por voz: como si lo escribieras en su chat,
-- o como si eligieras una opción de su menú (trabajos, órdenes, reportes).
-- A-Life aplica los efectos y nos dice qué decidió el NPC; Gemini lo dice con su voz.
VozGeminiAcciones = {}
local A = VozGeminiAcciones

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Opciones especiales del menú de A-Life disponibles ahora con este NPC
function A.opciones(npc, player)
    local HS = ProjectALife and ProjectALife.TalkRowHookServer
    local Hook = ProjectALife and ProjectALife.TalkRowHook
    if not HS or not Hook or not npc then return {} end
    local estado = seguro(HS.stateFor, npc.record, npc.shell, player)
    local lista = {}
    if estado and estado.open then
        for _, id in ipairs(estado.open) do
            local def = Hook.rows and Hook.rows[id]
            if def then
                table.insert(lista, { id = id, texto = tostring(def.text or id), efecto = def.impact })
            end
        end
    end
    return lista
end

-- Texto para Gemini con las opciones disponibles
function A.describirOpciones(lista)
    local partes = { "OPCIONES ESPECIALES QUE PUEDES OFRECERLE AHORA (trabajos, misiones, encargos, órdenes):" }
    if not lista or #lista == 0 then
        table.insert(partes, "- Ninguna. Ahora mismo NO tienes trabajos, misiones ni encargos para esta persona."
            .. " Si te pide uno, dile que no tienes nada para ella por ahora.")
    else
        for _, o in ipairs(lista) do
            local linea = "- " .. o.id .. ": \"" .. o.texto .. "\""
            if o.efecto then linea = linea .. " (" .. tostring(o.efecto) .. ")" end
            table.insert(partes, linea)
        end
        table.insert(partes, "Si lo que te pide la persona coincide con una de estas opciones (por ejemplo, pide trabajo"
            .. " o una misión), pon su código en 'opcion_menu' al llamar a decir_en_el_juego."
            .. " Solo puedes ofrecer los trabajos que están en esta lista.")
    end
    return table.concat(partes, "\n")
end

-- El "oyente" de A-Life para este NPC (cómo lo representa su sistema de diálogo)
local function oyenteDe(talk, player, npc)
    local lista = seguro(talk.listeners, player, 12) or {}
    for _, l in ipairs(lista) do
        if l.record and l.record.uid == npc.uid then return l end
    end
    return { record = npc.record, shell = npc.shell, distance = 1, inCone = true }
end

function A.ejecutar(npc, player, frase, opcion, tono)
    local talk = ProjectALife and ProjectALife.Talk
    local speech = ProjectALife and ProjectALife.Speech
    if not talk or not speech or not player then return "sin_efecto", "" end

    -- Consecuencias del tono (insultos, amenazas): reputación y tensión en A-Life
    local consecuencia, accion = nil, nil
    if VozGeminiConsecuencias then
        local ok, c, a = pcall(VozGeminiConsecuencias.porTono, npc, player, tono)
        if ok then consecuencia, accion = c, a end
    end
    A.ultimaAccion = accion -- el Client la revisa: si sacó el arma o se volvió hostil, deja de retenerlo

    -- Te rendiste en el enfrentamiento: A-Life ya lo registró (manos arriba), no le pasamos la frase otra vez
    if accion == "rendicion" then
        print("[VozGemini] A-Life: te rendiste en el enfrentamiento")
        return "rendicion", "(" .. tostring(consecuencia) .. ")"
    end

    -- ¿Gemini eligió una opción del menú? Solo la aceptamos si está en la lista disponible
    local elegida = nil
    if opcion and opcion ~= "" and npc and npc.opciones then
        for _, o in ipairs(npc.opciones) do
            if o.id == opcion then elegida = o end
        end
    end
    if not elegida and (not frase or frase == "") then
        return "sin_efecto", consecuencia and ("(" .. consecuencia .. ")") or ""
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

    -- Recuperando el aliento después de pelear: A-Life lo marca "ocupado", pero por voz sí puede
    -- hablar (jadeando). Pelear o huir siguen cortando la conversación.
    local busyOriginal = talk.busy
    talk.busy = function(record, now)
        if type(record) == "table" and record.intent == "recover_endurance"
                and not (type(talk.inFight) == "function" and talk.inFight(record, now)) then
            return false
        end
        return busyOriginal(record, now)
    end

    local ok, a, motivo
    if elegida then
        -- Igual que hacer clic en esa opción del menú
        ok, a, motivo = pcall(talk.respond, player, oyenteDe(talk, player, npc), elegida.texto, getTimestampMs(), elegida.id)
    else
        -- Igual que escribir la frase en el chat de A-Life
        ok, a, motivo = pcall(talk.onPlayerText, player, frase, false)
    end
    speech.say = sayOriginal
    talk.busy = busyOriginal

    if not ok then
        print("[VozGemini] Error en A-Life: " .. tostring(a))
        return "sin_efecto", consecuencia and ("(" .. consecuencia .. ")") or ""
    end
    local linea = table.concat(dichos, " ")
    if linea == "" and type(a) == "string" then linea = a end
    if consecuencia then linea = "(" .. consecuencia .. ") " .. linea end
    local que = elegida and ("opcion " .. elegida.id) or ("'" .. tostring(frase) .. "'")
    print("[VozGemini] A-Life: " .. que .. " [tono " .. tostring(tono) .. "] -> " .. tostring(motivo) .. " | " .. linea)
    return tostring(motivo or "sin_respuesta"), linea
end
