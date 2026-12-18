-- Ventana para configurar la API key de Gemini dentro del juego (sin buscar archivos a mano).
-- Aparece sola si no hay key, al apretar la tecla de hablar sin key, o si la key deja de funcionar.
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISTextEntryBox"

VozGeminiConfigUI = ISPanel:derive("VozGeminiConfigUI")
local UI = VozGeminiConfigUI

local URL_KEY = "https://aistudio.google.com/apikey"
local ANCHO, ALTO = 560, 300
local FUENTE = UIFont.Small

local ESTADOS = {
    probando     = { "Probando la key...", 0.95, 0.85, 0.3 },
    ok           = { "Funciona. Ya puedes hablar con los NPC (mantén la tecla de hablar).", 0.4, 0.95, 0.4 },
    invalida     = { "Esa key no funciona. Revisa que la hayas copiado completa.", 0.95, 0.35, 0.35 },
    cuota        = { "La key es válida, pero su cuota está al límite por ahora.", 0.95, 0.75, 0.3 },
    sin_internet = { "No se pudo conectar con Google. Revisa tu internet.", 0.95, 0.5, 0.3 },
}

local function abrirPagina()
    if isSteamOverlayEnabled and isSteamOverlayEnabled() then
        activateSteamOverlayToWebPage(URL_KEY)
    else
        openUrl(URL_KEY)
    end
end

function UI:new()
    local x = (getCore():getScreenWidth() - ANCHO) / 2
    local y = (getCore():getScreenHeight() - ALTO) / 2
    local o = ISPanel.new(self, x, y, ANCHO, ALTO)
    o.backgroundColor = { r = 0.08, g = 0.08, b = 0.08, a = 0.95 }
    o.borderColor = { r = 0.9, g = 0.75, b = 0.3, a = 0.8 }
    o.moveWithMouse = true
    return o
end

function UI:createChildren()
    ISPanel.createChildren(self)
    local m, y = 20, 16
    local alto = getTextManager():getFontHeight(FUENTE)

    local function texto(t, r, g, b, fuente)
        local l = ISLabel:new(m, y, alto, t, r or 1, g or 1, b or 1, 1, fuente or FUENTE, true)
        l:initialise()
        self:addChild(l)
        y = y + alto + 6
        return l
    end

    texto("Voz Gemini: conecta tu API key", 1, 0.85, 0.4, UIFont.Medium)
    y = y + 8
    texto("Para que los NPC hablen necesitas una API key de Gemini (gratis, con límites de uso).")
    texto("1. Presiona \"Conseguir key\": se abre Google AI Studio. Entra con tu cuenta de Google.")
    texto("2. Presiona \"Create API key\" y copia la key.")
    texto("3. Pégala aquí abajo con Ctrl+V y presiona \"Guardar y probar\".")
    y = y + 6

    self.entrada = ISTextEntryBox:new("", m, y, ANCHO - 2 * m, 26)
    self.entrada:initialise()
    self.entrada:instantiate()
    self.entrada:setMasked(true)
    self:addChild(self.entrada)
    y = y + 26 + 12

    local ancho = (ANCHO - 2 * m - 20) / 3
    local function boton(x, t, fn)
        local b = ISButton:new(x, y, ancho, 26, t, self, fn)
        b:initialise()
        b:instantiate()
        self:addChild(b)
        return b
    end
    boton(m, "Conseguir key", UI.onConseguir)
    boton(m + ancho + 10, "Guardar y probar", UI.onGuardar)
    self.botonCerrar = boton(m + 2 * (ancho + 10), "Cerrar", UI.onCerrar)
    y = y + 26 + 14

    self.estado = texto("", 1, 1, 1)
    texto("La key se guarda solo en tu PC (Zomboid/VozGemini/config.properties).", 0.6, 0.6, 0.6)
end

function UI:onConseguir()
    pcall(abrirPagina)
end

function UI:onGuardar()
    local key = self.entrada:getText()
    if not key or key == "" then
        self.estado:setName("Primero pega la key en el cuadro.")
        return
    end
    if VozGemini_guardarApiKey(key) then
        self.entrada:setText("")
    else
        self.estado:setName("No se pudo guardar la key en tu PC.")
    end
end

function UI:onCerrar()
    self:setVisible(false)
    self:removeFromUIManager()
    UI.instancia = nil
end

-- Muestra en vivo el resultado de la prueba
function UI:prerender()
    ISPanel.prerender(self)
    local e = ESTADOS[VozGemini_estadoApiKey() or ""]
    if e and self.estado then
        self.estado:setName(e[1])
        self.estado:setColor(e[2], e[3], e[4])
    end
end

-- Abre la ventana (una sola a la vez)
function VozGeminiConfigUI.abrir()
    if UI.instancia then return end
    local v = UI:new()
    v:initialise()
    v:addToUIManager()
    v:setAlwaysOnTop(true)
    UI.instancia = v
end

-- Al entrar a la partida: si no hay key, la pedimos
Events.OnGameStart.Add(function()
    if VozGemini_tieneApiKey and not VozGemini_tieneApiKey() then VozGeminiConfigUI.abrir() end
end)
