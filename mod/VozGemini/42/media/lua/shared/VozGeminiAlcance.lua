-- Alcance: ¿este zombie puede llegar hasta alguien, o hay paredes de por medio?
-- Si un NPC está adentro de una iglesia con las puertas cerradas, los zombies de afuera
-- no son un peligro inmediato. Sí lo son si están adentro con ellos, si hay una puerta
-- o ventana abierta entre medio, o si están golpeando para entrar.
VozGeminiAlcance = {}
local A = VozGeminiAlcance

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function edificio(o)
    local sq = seguro(o.getCurrentSquare, o)
    return sq and seguro(sq.getBuilding, sq) or nil
end

-- Cuántas paredes, puertas o ventanas cerradas hay en línea recta entre dos personajes
function A.paredesEntre(a, b)
    local paredes = 0
    pcall(function()
        local cell = getCell()
        local z = math.floor(a:getZ())
        local x0, y0, x1, y1 = a:getX(), a:getY(), b:getX(), b:getY()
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
    return paredes
end

-- ¿El zombie está golpeando una puerta, ventana o barricada para entrar?
function A.golpeando(z)
    return seguro(z.getThumpTarget, z) ~= nil
end

-- "peligro": puede llegar (adentro con ellos, o sin paredes entre medio)
-- "separado": hay paredes, puertas o ventanas cerradas de por medio
function A.alcance(z, quien)
    local edQuien = edificio(quien)
    if edQuien and edificio(z) == edQuien then return "peligro" end -- se metió: está adentro con ellos
    if A.paredesEntre(quien, z) == 0 then return "peligro" end       -- nada entre medio (o una puerta abierta)
    return "separado"
end

function A.puedeLlegar(z, quien)
    return A.alcance(z, quien) == "peligro"
end
