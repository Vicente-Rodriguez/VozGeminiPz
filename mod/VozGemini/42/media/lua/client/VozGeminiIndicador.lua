-- Indicador en pantalla: arriba al centro, mientras grabas (rojo) y mientras el NPC piensa (amarillo).
-- El Client actualiza VozGeminiIndicador.modo y .nombre en cada tick.
require "ISUI/ISUIElement"

VozGeminiIndicador = { modo = nil, nombre = nil, tecla = "K" }
local I = VozGeminiIndicador

local Panel = ISUIElement:derive("VozGeminiIndicadorPanel")

local function T(clave, ...)
    if VozGeminiTexto then return VozGeminiTexto.t(clave, ...) end
    return clave
end

local ANCHO, ALTO = 460, 30

function Panel:new()
    local x = (getCore():getScreenWidth() - ANCHO) / 2
    local o = ISUIElement.new(self, x, 70, ANCHO, ALTO)
    o.anchorTop, o.anchorLeft = true, true
    return o
end

-- No queremos que tape clics del juego
function Panel:onMouseDown() return false end
function Panel:onMouseUp() return false end

function Panel:render()
    if not I.modo then return end
    -- Siempre centrado aunque cambie la resolución
    local x = (getCore():getScreenWidth() - ANCHO) / 2
    if self:getX() ~= x then self:setX(x) end

    local pulso = 0.55 + 0.45 * math.abs(math.sin(getTimestampMs() / 300))
    local r, g, b, texto
    if I.modo == "grabando" then
        r, g, b = 0.9, 0.15, 0.15
        texto = T("grabando", tostring(I.nombre or T("alguien")), I.tecla)
    else
        r, g, b = 0.95, 0.75, 0.2
        texto = T("pensando", tostring(I.nombre or T("el_npc")))
    end
    self:drawRect(0, 0, ANCHO, ALTO, 0.6, 0, 0, 0)
    self:drawRectBorder(0, 0, ANCHO, ALTO, 0.8, r, g, b)
    self:drawRect(10, ALTO / 2 - 5, 10, 10, pulso, r, g, b) -- punto que late
    self:drawTextCentre(texto, ANCHO / 2 + 8, (ALTO - getTextManager():getFontHeight(UIFont.Small)) / 2,
        1, 1, 1, 1, UIFont.Small)
end

Events.OnGameStart.Add(function()
    local panel = Panel:new()
    panel:initialise()
    panel:addToUIManager()
    pcall(function() panel.javaObject:setConsumeMouseEvents(false) end)
    pcall(function() panel:setAlwaysOnTop(true) end)
    I.panel = panel
end)
