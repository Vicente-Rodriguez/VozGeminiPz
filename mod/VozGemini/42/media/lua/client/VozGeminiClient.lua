local TECLA = Keyboard.KEY_K
local grabando = false
local esperando = false

-- Apretar K: empieza a grabar
Events.OnKeyStartPressed.Add(function(key)
    if key ~= TECLA or grabando or esperando then return end
    local player = getPlayer()
    if not player then return end
    if VozGemini_empezarGrabacion() then
        grabando = true
        player:Say("(escuchando...)")
    end
end)

-- Soltar K: manda el audio a Gemini
Events.OnKeyPressed.Add(function(key)
    if key ~= TECLA or not grabando then return end
    grabando = false
    local player = getPlayer()
    if VozGemini_enviarAGemini() then
        esperando = true
        if player then player:Say("(pensando...)") end
    elseif player then
        player:Say("(muy corto, mantén apretada la K)")
    end
end)

-- Cada tick revisa si ya llegó la respuesta
Events.OnTick.Add(function()
    if not esperando then return end
    local texto = VozGemini_obtenerRespuesta()
    if texto then
        esperando = false
        local player = getPlayer()
        if player then player:Say(texto) end
    end
end)