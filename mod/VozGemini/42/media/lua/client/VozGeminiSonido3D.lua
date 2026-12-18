-- Calcula el volumen y la dirección de la voz según dónde está el NPC
VozGeminiSonido3D = {}
local S = VozGeminiSonido3D

S.CERCA = 5    -- hasta 5 casillas (distancia de conversación): volumen completo
S.LEJOS = 25   -- desde 25 casillas: ya no se escucha

local function volumenDelJuego()
    local ok, v = pcall(function() return getCore():getOptionSoundVolume() / 10 end)
    if ok and type(v) == "number" then return v end
    return 1
end

-- Cuántas paredes (o puertas y ventanas cerradas) hay entre el jugador y el NPC
-- Recorremos la línea entre los dos, casilla por casilla
local cache = { ms = 0, paredes = 0, shell = nil }
function S.paredesEntre(shell, player)
    local ahora = getTimestampMs()
    if cache.shell == shell and ahora - cache.ms < 250 then return cache.paredes end
    local paredes = 0
    pcall(function()
        local cell = getCell()
        local z = math.floor(player:getZ())
        local x0, y0 = player:getX(), player:getY()
        local x1, y1 = shell:getX(), shell:getY()
        local pasos = math.ceil(math.max(math.abs(x1 - x0), math.abs(y1 - y0)) * 2)
        local anterior = cell:getGridSquare(math.floor(x0), math.floor(y0), z)
        for i = 1, pasos do
            local t = i / pasos
            local sq = cell:getGridSquare(math.floor(x0 + (x1 - x0) * t), math.floor(y0 + (y1 - y0) * t), z)
            if sq and anterior and sq ~= anterior then
                if anterior:isBlockedTo(sq) then paredes = paredes + 1 end
                anterior = sq
            end
        end
    end)
    cache.ms, cache.paredes, cache.shell = ahora, paredes, shell
    return paredes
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

    -- Tapado: 0 = directo, 1 = detrás de varias paredes (se oye bajo y sin agudos)
    local tapado = 0
    if math.floor(shell:getZ()) ~= math.floor(player:getZ()) then
        tapado = 0.7 -- otro piso
    else
        local paredes = S.paredesEntre(shell, player)
        if paredes > 0 then tapado = math.min(1, 0.6 + 0.2 * (paredes - 1)) end
    end
    -- (el volumen general lo eliges en la configuración del mod: Ctrl + K)
    vol = vol * (1 - 0.45 * tapado)

    -- Dirección: en la vista isométrica, "derecha en pantalla" es x - y
    local pan = (dx - dy) / 8
    if pan > 0.8 then pan = 0.8 elseif pan < -0.8 then pan = -0.8 end

    return vol, pan, tapado
end

function S.actualizar(shell)
    local player = getPlayer()
    if not shell or not player then return end
    local ok, vol, pan, tapado = pcall(S.calcular, shell, player)
    if ok then VozGemini_posicion(vol, pan, tapado) end
end