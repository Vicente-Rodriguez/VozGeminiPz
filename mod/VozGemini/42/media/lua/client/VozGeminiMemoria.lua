-- Guarda las conversaciones con cada NPC dentro de la partida guardada
VozGeminiMemoria = {}
local M = VozGeminiMemoria
local MAXIMO = 8   -- cuántas conversaciones recuerda cada NPC
local EN_PROMPT = 4 -- cuántas de ellas se le mandan a Gemini en cada conversación
local MAXIMO_HECHOS = 15 -- hechos importantes que nunca olvida (si se llena, se va el más antiguo)

local function datos()
    return ModData.getOrCreate("VozGeminiMemoria")
end

function M.guardar(uid, dijo, respondio)
    if not uid then return end
    if not respondio or respondio == "" then return end
    local todo = datos()
    todo[uid] = todo[uid] or {}
    local lista = todo[uid]
    local tiempo = getGameTime()
    table.insert(lista, {
        dia = tiempo:getNightsSurvived(),
        hora = tiempo:getHour(),
        jugador = (dijo and dijo ~= "") and dijo or "(no se le entendió)",
        npc = respondio,
    })
    while #lista > MAXIMO do table.remove(lista, 1) end
end

-- Hechos importantes que el NPC decidió recordar (Gemini llama a la función "recordar")
local function hechosDe(uid)
    local todo = ModData.getOrCreate("VozGeminiHechos")
    todo[uid] = todo[uid] or {}
    return todo[uid]
end

function M.recordar(uid, hecho)
    if not uid or type(hecho) ~= "string" or hecho == "" then return end
    local lista = hechosDe(uid)
    local nuevo = string.lower(hecho)
    for _, h in ipairs(lista) do
        if string.lower(h.texto) == nuevo then return end -- ya lo sabía
    end
    table.insert(lista, { texto = hecho, dia = getGameTime():getNightsSurvived() })
    while #lista > MAXIMO_HECHOS do table.remove(lista, 1) end
end

local function describirHechos(uid)
    local lista = hechosDe(uid)
    if #lista == 0 then return nil end
    local partes = { "LO QUE SABES DE ESTA PERSONA (nunca lo olvidas):" }
    for _, h in ipairs(lista) do table.insert(partes, "- " .. h.texto) end
    return table.concat(partes, "\n")
end

function M.describir(uid)
    local hechos = describirHechos(uid)
    local primeraVez = "RELACIÓN: Es la primera vez que hablas con esta persona. No la conoces."
    local lista = datos()[uid]
    if not lista or #lista == 0 then
        if hechos then return hechos .. "\nNo recuerdas bien lo que hablaron, pero sí lo de arriba." end
        return primeraVez
    end

    local hoy = getGameTime():getNightsSurvived()
    local partes = { "CONVERSACIONES ANTERIORES CON ESTA PERSONA (de la más antigua a la más reciente):" }
    -- Al prompt van solo las últimas EN_PROMPT (se guardan MAXIMO): ahorra cuota
    local desde = math.max(1, #lista - EN_PROMPT + 1)
    for i = desde, #lista do
        local c = lista[i]
        if c.npc and c.npc ~= "" then
            local dias = hoy - c.dia
            local cuando = dias == 0 and "Hoy" or ("Hace " .. dias .. " día(s)")
            table.insert(partes, "- " .. cuando .. ", a las " .. c.hora .. ":00. Te dijo: \"" .. c.jugador
                .. "\". Tú respondiste: \"" .. c.npc .. "\"")
        end
    end

    -- Si todos los recuerdos estaban vacíos, es como si fuera la primera vez
    if #partes == 1 then return hechos or primeraVez end

    table.insert(partes, "Recuerdas a esta persona y lo que hablaron. Sé coherente con eso.")
    local texto = table.concat(partes, "\n")
    if hechos then texto = hechos .. "\n\n" .. texto end
    return texto
end