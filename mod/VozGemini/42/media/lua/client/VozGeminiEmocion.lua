-- Dirección de voz: cómo debe SONAR el NPC ahora mismo, como un director le indica a un actor.
-- El modelo de voz de Gemini actúa el tono que se le pide; mientras más concreto, más emoción.
VozGeminiEmocion = {}
local E = VozGeminiEmocion

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Cada emoción con su forma concreta de sonar
local VOCES = {
    dolor     = "Voz quebrada por el dolor: jadeas, te quejas de verdad, cortas las frases a la mitad, casi no puedes hablar.",
    furia     = "Gritas con rabia: voz dura y fuerte, escupes las palabras, sin una pizca de amabilidad.",
    apuntando = "Voz baja, firme y muy tensa: cortante, amenazante, cada palabra es una orden. No gritas, pero das miedo.",
    molesto   = "Voz seca y molesta, con desprecio: respuestas cortas, suspiras de fastidio, no tienes paciencia.",
    susurro   = "Susurras: voz muy baja y rápida, nerviosa, con miedo a que los zombies te escuchen.",
    agitado   = "Sin aliento y agitado: hablas a gritos y entrecortado, por encima del ruido, con urgencia.",
    miedo     = "Voz temblorosa e insegura: titubeas, tragas saliva, hablas rápido y bajito, se nota el miedo.",
    cansado   = "Voz cansada y lenta: suspiras, arrastras las palabras, se nota el agotamiento.",
    calido    = "Voz cálida y relajada: hablas con confianza, con una sonrisa en la voz, hasta te ríes un poco.",
    normal    = "Habla con naturalidad y fluidez según tu carácter, como en una charla de verdad: ritmo que varía,"
        .. " pausas donde una persona respira, matices en la entonación. Nunca plano, monótono ni leído.",
    duelo     = "Voz rota por el duelo: se te quiebra al hablar, sollozas, respiras entrecortado, a ratos te desesperas"
        .. " o te quedas sin palabras. Hablas despacio, como si cada palabra pesara.",
    triste    = "Voz apagada y triste: hablas bajo y más lento, sin energía, con suspiros; se nota que perdiste a alguien.",
}

-- Decide la emoción principal (la más urgente manda)
function E.emocion(npc, player)
    local shell, record = npc.shell, npc.record
    local data = shell:getModData() or {}

    -- Dolor: lo están mordiendo, está en el suelo, desangrándose o muy herido
    local cerca, atacando, golpean = 0, 0, 0
    if VozGeminiSituacion then
        local ok, c, a, _, _, _, g = pcall(VozGeminiSituacion.zombies, shell)
        if ok then cerca, atacando, golpean = c or 0, a or 0, g or 0 end
    end
    local vida = seguro(ProjectALife.Companions.hpFraction, shell) or 1
    if atacando > 0 or data.ProjectALifeInjured == "down" or data.ProjectALifeBleedOutAtMs ~= nil or vida < 0.35 then
        return "dolor"
    end

    -- Enemigo tuyo / te está atacando
    local hostil = VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player)
    if hostil then return "furia" end

    -- Te está apuntando (enfrentamiento de A-Life)
    if seguro(ProjectALife.Standoff.talking, record, player) == true then return "apuntando" end

    -- Acaba de morir un compañero: duelo crudo (manda sobre casi todo)
    local duelo = VozGeminiDuelo and seguro(VozGeminiDuelo.estado, npc.uid)
    if duelo == "crudo" then return "duelo" end

    -- Superado por los zombies: retrocede con miedo
    local valor = data.VozGeminiValor
    if type(valor) == "table" and valor.estado == "superado" then return "miedo" end

    -- Huyendo o peleando contra otros
    local por = seguro(ProjectALife.Talk.busyWhy, record, getTimestampMs())
    if por == "fight" or por == "flee" then return "agitado" end

    -- Zombies que pueden llegar, o golpeando para entrar: susurra
    -- (los que están afuera, tras paredes y puertas cerradas, no lo asustan)
    if cerca > 0 or golpean > 0 then return "susurro" end

    -- Le tienes tensión acumulada (insultos, amenazas, advertencias ignoradas)
    local tension = VozGeminiConsecuencias and seguro(VozGeminiConsecuencias.tension, npc.uid) or 0
    if tension >= 1 then return "molesto" end

    -- Perdió a alguien hace unas horas: triste
    if duelo == "triste" then return "triste" end

    -- Ánimo según A-Life
    local animo = seguro(ProjectALife.TalkSocial.mood, record, player)
    if animo == "angry" then return "molesto" end
    if animo == "fear" then return "miedo" end
    if animo == "warm" then return "calido" end

    -- Cansado: sin aliento, herido, de madrugada o con frío
    local hora = getGameTime():getHour()
    local frio = (seguro(getClimateManager().getTemperature, getClimateManager()) or 20) < 2
    if por == "breath" or vida < 0.7 or (hora >= 1 and hora < 5) or frio then return "cansado" end

    return "normal"
end

function E.describir(npc, player)
    local emocion = E.emocion(npc, player) or "normal"
    return "CÓMO SUENA TU VOZ (actúalo, es lo más importante): " .. VOCES[emocion]
        .. " Exagera un poco la emoción. Puedes reír, suspirar, jadear o gruñir de verdad con la voz,"
        .. " nunca escribiéndolo."
end
