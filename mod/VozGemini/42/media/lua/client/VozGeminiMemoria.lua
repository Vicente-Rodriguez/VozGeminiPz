-- Guarda las conversaciones con cada NPC dentro de la partida guardada
VozGeminiMemoria = {}
local M = VozGeminiMemoria
local MAXIMO = 8   -- cuántas conversaciones recuerda cada NPC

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

function M.describir(uid)
    local primeraVez = "RELACIÓN: Es la primera vez que hablas con esta persona. No la conoces."
    local lista = datos()[uid]
    if not lista or #lista == 0 then return primeraVez end

    local hoy = getGameTime():getNightsSurvived()
    local partes = { "CONVERSACIONES ANTERIORES CON ESTA PERSONA (de la más antigua a la más reciente):" }
    for _, c in ipairs(lista) do
        if c.npc and c.npc ~= "" then
            local dias = hoy - c.dia
            local cuando = dias == 0 and "Hoy" or ("Hace " .. dias .. " día(s)")
            table.insert(partes, "- " .. cuando .. ", a las " .. c.hora .. ":00. Te dijo: \"" .. c.jugador
                .. "\". Tú respondiste: \"" .. c.npc .. "\"")
        end
    end

    -- Si todos los recuerdos estaban vacíos, es como si fuera la primera vez
    if #partes == 1 then return primeraVez end

    table.insert(partes, "Recuerdas a esta persona y lo que hablaron. Sé coherente con eso.")
    return table.concat(partes, "\n")
end