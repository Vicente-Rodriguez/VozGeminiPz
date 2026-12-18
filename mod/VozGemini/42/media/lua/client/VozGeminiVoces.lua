-- Elige la voz de Gemini según quién es el NPC: sexo, oficio (registro de A-Life) y cuánto lleva sobreviviendo.
-- Un saqueador suena ronco, un policía firme, un civil recién llegado suave o nervioso.
-- Para el mismo NPC siempre sale la misma voz (se elige con un número que sale de su id).
VozGeminiVoces = {}
local V = VozGeminiVoces

-- Las 30 voces de Gemini Live, agrupadas por cómo suenan
local HOMBRE = {
    rudo      = { "Algenib", "Alnilam", "Orus", "Fenrir" },         -- ronca, firme, excitable
    autoridad = { "Alnilam", "Orus", "Charon", "Iapetus" },         -- firme, clara, informativa
    veterano  = { "Algenib", "Schedar", "Sadaltager", "Charon" },   -- ronca, pareja, con experiencia
    nervioso  = { "Enceladus", "Puck", "Fenrir", "Sadachbia" },     -- aireada, alegre, excitable
    comun     = { "Achird", "Umbriel", "Zubenelgenubi", "Algieba", "Rasalgethi", "Puck", "Iapetus", "Sadachbia" },
}
local MUJER = {
    ruda      = { "Pulcherrima", "Kore" },                          -- directa, firme
    autoridad = { "Kore", "Erinome", "Pulcherrima" },               -- firme, clara
    veterana  = { "Gacrux", "Kore", "Erinome" },                    -- madura, firme
    nerviosa  = { "Achernar", "Leda", "Vindemiatrix", "Laomedeia" },-- suave, juvenil, amable
    comun     = { "Aoede", "Callirrhoe", "Autonoe", "Despina", "Sulafat", "Zephyr", "Leda", "Laomedeia" },
}

local RUDOS = { raider = true, outlaw = true, gang = true, club = true, prison = true, crime = true }
local AUTORIDAD = { military = true, law = true, swat = true, elite = true, rescue = true }

local function numero(uid)
    local suma = 0
    for i = 1, #uid do suma = (suma * 31 + string.byte(uid, i)) % 1000003 end
    return suma
end

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- npc: { uid, record, shell }; mujer: true/false
function V.elegir(npc, mujer)
    local ctx = seguro(ProjectALife.Speech.contextFor, npc.record, getPlayer()) or {}
    local registro, temple = ctx.register or "civilian", ctx.temperament or ""
    local grupos = mujer and MUJER or HOMBRE
    local lista
    if RUDOS[registro] or temple == "predator" then
        lista = mujer and grupos.ruda or grupos.rudo
    elseif AUTORIDAD[registro] then
        lista = grupos.autoridad
    elseif temple == "veteran" then
        lista = mujer and grupos.veterana or grupos.veterano
    elseif temple == "fresh" then
        lista = mujer and grupos.nerviosa or grupos.nervioso
    else
        lista = grupos.comun
    end
    return lista[(numero(tostring(npc.uid)) % #lista) + 1]
end
