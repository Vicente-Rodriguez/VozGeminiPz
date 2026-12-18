-- Opciones del mod (menú de sandbox al crear la partida). Si no existen, se usan estos valores.
VozGeminiOpciones = {}

local POR_DEFECTO = {
    Idioma = 1, -- 1 = automático (idioma del juego), 2 = español, 3 = inglés
    Iniciativa = true,
    GanasDeHablar = 100,
    CharlasEntreNPCs = true,
    Groserias = true,
    Consecuencias = true,
    ValorAnteHordas = true,
    ZombiesPorLuchador = 3,
    Depuracion = false,
}

function VozGeminiOpciones.valor(nombre)
    local sv = SandboxVars and SandboxVars.VozGemini
    if type(sv) == "table" and sv[nombre] ~= nil then return sv[nombre] end
    return POR_DEFECTO[nombre]
end
