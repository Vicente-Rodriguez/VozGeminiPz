-- Calcula el volumen y la dirección de la voz según dónde está el NPC
VozGeminiSonido3D = {}
local S = VozGeminiSonido3D

S.CERCA = 3    -- hasta 3 casillas: volumen completo
S.LEJOS = 25   -- desde 25 casillas: ya no se escucha

local function volumenDelJuego()
    local ok, v = pcall(function() return getCore():getOptionSoundVolume() / 10 end)
    if ok and type(v) == "number" then return v end
    return 1
end

function S.calcular(shell, player)
    local dx = shell:getX() - player:getX()
    local dy = shell:getY() - player:getY()
    local distancia = math.sqrt(dx * dx + dy * dy)

    -- Volumen: completo cerca, baja suave, cero a lo lejos
    local vol
    if distancia <= S.CERCA then
        vol = 1
    elseif distancia >= S.LEJOS then
        vol = 0
    else
        local t = (distancia - S.CERCA) / (S.LEJOS - S.CERCA)
        vol = (1 - t) * (1 - t)
    end

    -- En otro piso se escucha apagado
    if math.floor(shell:getZ()) ~= math.floor(player:getZ()) then vol = vol * 0.5 end
    vol = vol * volumenDelJuego()

    -- Dirección: en la vista isométrica, "derecha en pantalla" es x - y
    local pan = (dx - dy) / 8
    if pan > 0.8 then pan = 0.8 elseif pan < -0.8 then pan = -0.8 end

    return vol, pan
end

function S.actualizar(shell)
    local player = getPlayer()
    if not shell or not player then return end
    local ok, vol, pan = pcall(S.calcular, shell, player)
    if ok then VozGemini_posicion(vol, pan) end
end