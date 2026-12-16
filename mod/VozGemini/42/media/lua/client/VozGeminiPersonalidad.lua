-- Le da a cada NPC una personalidad propia y estable (siempre la misma para el mismo NPC),
-- combinando rasgos que salen de su ID con lo que A-Life sabe de su carácter.
VozGeminiPersonalidad = {}
local P = VozGeminiPersonalidad

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Un número que siempre es el mismo para el mismo NPC (y distinto para cada rasgo)
local function semilla(uid, rasgo)
    local h = 7
    local s = tostring(uid) .. ":" .. rasgo
    for i = 1, #s do h = (h * 31 + string.byte(s, i)) % 2147483647 end
    return h
end

local function elegir(lista, uid, rasgo)
    return lista[(semilla(uid, rasgo) % #lista) + 1]
end

-- Qué hacía antes del brote, según el tipo de NPC que es en A-Life
local OFICIOS = {
    military = { "soldado de la Guardia Nacional", "cabo de infantería", "mecánico del ejército", "médico de combate" },
    law      = { "policía de patrulla", "ayudante del sheriff", "guardia de prisión", "detective de Louisville" },
    swat     = { "agente de SWAT", "francotirador de la policía" },
    elite    = { "ex marine", "contratista de seguridad privada" },
    rescue   = { "bombero", "paramédico", "voluntario de la Cruz Roja" },
    family   = { "vendedor de seguros con tres hijos", "enfermera y madre soltera", "dueño de una ferretería", "profesor de colegio" },
    civilian = { "cajero de supermercado", "camionero", "estudiante universitario", "cocinero de un diner",
                 "granjero", "cartero", "peluquero", "contador" },
    worker   = { "obrero de la construcción", "electricista", "operario de fábrica", "mecánico de taller" },
    raider   = { "ex convicto", "traficante de poca monta", "matón de bar" },
    outlaw   = { "ladrón de autos", "ex convicto" },
    gang     = { "miembro de una pandilla de Louisville" },
    club     = { "miembro de un club de motociclistas" },
    prison   = { "recluso que escapó cuando cayó la prisión" },
    crime    = { "estafador", "traficante" },
}

local PUEBLOS = { "Muldraugh", "West Point", "Riverside", "Rosewood", "March Ridge", "Louisville",
                  "Brandenburg", "Irvington", "Ekron", "Valley Station", "Fallas Lake" }

local CARACTER = {
    "seco y de pocas palabras", "nervioso, habla rápido", "sarcástico, con humor negro",
    "amable pero muy cansado", "desconfiado y cortante", "religioso, a veces menciona a Dios",
    "optimista a pesar de todo", "frío y calculador", "bromista, le quita peso a las cosas",
    "melancólico, piensa mucho en el pasado", "mandón, acostumbrado a dar órdenes",
    "tímido, le cuesta hablar con desconocidos",
}

local MULETILLAS = { "mira", "o sea", "te lo juro", "maldita sea", "a ver", "en serio", "ya sabes", "escucha" }

local DESEOS = {
    "encontrar a su hermana, que estaba en Louisville cuando empezó todo", "llegar a Fort Knox",
    "que su grupo sobreviva el invierno", "encontrar un lugar seguro para quedarse",
    "conseguir medicinas para un compañero enfermo", "solo sobrevivir un día más",
    "volver a su casa aunque sea una vez", "saber si queda alguien del gobierno",
}

local MIEDOS = {
    "morir solo", "convertirse en uno de ellos", "quedarse sin munición",
    "la noche", "perder a su grupo", "los saqueadores",
}

-- Cómo habla según su tipo
local REGISTRO = {
    military = "Hablas como militar: directo, con jerga y frases cortas, como dando órdenes.",
    law      = "Hablas como policía: con autoridad, das instrucciones y pides identificarse.",
    swat     = "Hablas como policía de élite: frío, profesional, todo es procedimiento.",
    elite    = "Hablas como soldado de élite: tranquilo, preciso, no pierdes la calma.",
    rescue   = "Hablas como rescatista: calmado, te preocupan los heridos.",
    family   = "Hablas como alguien común que solo quiere proteger a su familia.",
    civilian = "Hablas como una persona común, sin entrenamiento, a veces asustada.",
    worker   = "Hablas de forma simple y práctica, como un trabajador.",
    raider   = "Hablas como saqueador: amenazante, burlón, ves a los demás como presas.",
    outlaw   = "Hablas como un fuera de la ley: desconfiado y oportunista.",
    gang     = "Hablas con jerga callejera, a la defensiva.",
    club     = "Hablas como motociclista rudo, leal solo a tu club.",
    prison   = "Hablas como ex recluso: duro, odias a la autoridad.",
    crime    = "Hablas como criminal: astuto, siempre buscando sacar ventaja.",
}

-- Cuánto lleva sobreviviendo (según A-Life)
local TEMPERAMENTO = {
    fresh    = "Llevas poco tiempo sobreviviendo: todavía te afecta todo lo que ves.",
    seasoned = "Ya llevas un tiempo sobreviviendo y te has endurecido.",
    veteran  = "Eres un veterano de este infierno: casi nada te sorprende.",
    predator = "Te has vuelto un depredador: los demás son presas o herramientas.",
}

-- Cómo se siente contigo ahora mismo (según A-Life)
local ANIMO = {
    angry = "Ahora mismo estás ENOJADO con esta persona.",
    fear  = "Ahora mismo tienes MIEDO.",
    warm  = "Esta persona te cae bien: le hablas con confianza.",
}

function P.describir(npc, player)
    local ctx = seguro(ProjectALife.Speech.contextFor, npc.record, player) or {}
    local registro = ctx.register or "civilian"
    local uid = npc.uid
    local l = {}

    table.insert(l, "Antes del brote eras " .. elegir(OFICIOS[registro] or OFICIOS.civilian, uid, "oficio")
        .. " y vivías en " .. elegir(PUEBLOS, uid, "pueblo") .. ".")
    table.insert(l, "Tu carácter: " .. elegir(CARACTER, uid, "caracter") .. ".")
    if REGISTRO[registro] then table.insert(l, REGISTRO[registro]) end
    if TEMPERAMENTO[ctx.temperament or ""] then table.insert(l, TEMPERAMENTO[ctx.temperament]) end
    table.insert(l, "Lo que más quieres: " .. elegir(DESEOS, uid, "deseo")
        .. ". Lo que más temes: " .. elegir(MIEDOS, uid, "miedo") .. ".")
    table.insert(l, "A veces usas la muletilla \"" .. elegir(MULETILLAS, uid, "muletilla") .. "\", sin abusar.")

    local animo = seguro(ProjectALife.TalkSocial.mood, npc.record, player)
    if ANIMO[animo or ""] then table.insert(l, ANIMO[animo]) end

    return "TU PERSONALIDAD (siempre eres así):\n- " .. table.concat(l, "\n- ")
end
