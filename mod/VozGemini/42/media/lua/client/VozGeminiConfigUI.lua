-- Ventana para configurar la API key de Gemini dentro del juego (sin buscar archivos a mano).
-- Aparece sola si no hay key, al apretar la tecla de hablar sin key, o si la key deja de funcionar.
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISTextEntryBox"
require "ISUI/ISModalDialog"

VozGeminiConfigUI = ISPanel:derive("VozGeminiConfigUI")
local UI = VozGeminiConfigUI

local URL_KEY = "https://aistudio.google.com/api-keys"
local ANCHO, ALTO = 560, 400
local FUENTE = UIFont.Small

local function T(clave, ...)
    if VozGeminiTexto then return VozGeminiTexto.t(clave, ...) end
    return clave
end

-- Resultado de la prueba de la key: texto y color
local ESTADOS = {
    probando     = { "cfg_probando", 0.95, 0.85, 0.3 },
    ok           = { "cfg_ok", 0.4, 0.95, 0.4 },
    invalida     = { "cfg_invalida", 0.95, 0.35, 0.35 },
    cuota        = { "cfg_cuota", 0.95, 0.75, 0.3 },
    sin_internet = { "cfg_sin_internet", 0.95, 0.5, 0.3 },
}

-- Abre la página en el navegador normal (por Java); si no se puede, prueba con lo del juego
local function abrirPagina()
    if VozGemini_abrirNavegador and VozGemini_abrirNavegador(URL_KEY) then return true end
    local ok = pcall(openUrl, URL_KEY)
    if ok then return true end
    if isSteamOverlayEnabled and isSteamOverlayEnabled() then
        return pcall(activateSteamOverlayToWebPage, URL_KEY)
    end
    return false
end

-- Limpia lo pegado: sin espacios ni saltos de línea
local function limpiar(texto)
    return (string.gsub(tostring(texto or ""), "%s+", ""))
end

-- Saca la key de lo que se pegó, aunque venga con espacios raros, comillas o texto alrededor.
-- Formatos: "AQ.Ab8R..." (las nuevas de AI Studio, desde mayo de 2026) o "AIza..." (las antiguas).
-- Llevan letras, números, -, _ y puntos (¡el punto de "AQ." es parte de la key!)
local LETRAS = "[A-Za-z0-9_%-%.]"
local function buscar(t, inicio)
    local desde = string.find(t, inicio, 1, true)
    if not desde then return nil end
    local k = string.match(t, LETRAS .. "+", desde)
    -- Pegada dos veces seguidas: nos quedamos con la primera
    local segunda = k and string.find(k, inicio, #inicio + 1, true)
    if segunda then k = string.sub(k, 1, segunda - 1) end
    if k and #k >= 30 then return k end
    return nil
end

local function extraerKey(texto)
    local t = tostring(texto or "")
    local k = buscar(t, "AQ.") or buscar(t, "AIza")
    if k then return k end
    -- Otras keys de Google (por si cambian el formato): un bloque largo de esos caracteres
    for bloque in string.gmatch(t, LETRAS .. "+") do
        if #bloque >= 30 then return bloque end
    end
    return nil
end

-- Si no se reconoce, dejamos una pista en el log (nunca la key: solo largo y caracteres raros)
local function diagnostico(texto)
    local t = tostring(texto or "")
    local raros = {}
    for i = 1, #t do
        local b = string.byte(t, i)
        if not string.match(string.sub(t, i, i), LETRAS) and #raros < 8 then table.insert(raros, tostring(b)) end
    end
    print("[VozGemini] Key pegada no reconocida: largo " .. #t .. ", empieza con AQ. o AIza: "
        .. tostring(string.sub(t, 1, 3) == "AQ." or string.sub(t, 1, 4) == "AIza")
        .. ", caracteres raros (codigos): " .. table.concat(raros, " "))
end

function UI:new()
    local x = (getCore():getScreenWidth() - ANCHO) / 2
    local y = (getCore():getScreenHeight() - ALTO) / 2
    local o = ISPanel.new(self, x, y, ANCHO, ALTO)
    o.backgroundColor = { r = 0.08, g = 0.08, b = 0.08, a = 0.95 }
    o.borderColor = { r = 0.9, g = 0.75, b = 0.3, a = 0.8 }
    o.moveWithMouse = true
    o.mensajeFijo = true -- al abrir no mostramos el resultado de pruebas anteriores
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

    texto(T("cfg_titulo"), 1, 0.85, 0.4, UIFont.Medium)
    y = y + 8
    texto(T("cfg_intro"))
    texto(T("cfg_paso1"))
    texto(T("cfg_paso2"))
    texto(T("cfg_paso3"))
    y = y + 6

    -- La key queda oculta (••••) por defecto; "Mostrar" la deja ver para revisarla.
    -- Siempre se guarda el texto real (getInternalText), esté oculta o no.
    self.entrada = ISTextEntryBox:new("", m, y, ANCHO - 2 * m - 180, 26)
    self.entrada:initialise()
    self.entrada:instantiate()
    self.entrada:setMasked(true)
    self:addChild(self.entrada)
    self.botonVer = ISButton:new(ANCHO - m - 170, y, 80, 26, T("cfg_mostrar"), self, UI.onVer)
    self.botonVer:initialise()
    self.botonVer:instantiate()
    self:addChild(self.botonVer)
    local pegar = ISButton:new(ANCHO - m - 80, y, 80, 26, T("cfg_pegar"), self, UI.onPegar)
    pegar:initialise()
    pegar:instantiate()
    self:addChild(pegar)
    y = y + 26 + 12

    local ancho = (ANCHO - 2 * m - 20) / 3
    local function boton(x, t, fn)
        local b = ISButton:new(x, y, ancho, 26, t, self, fn)
        b:initialise()
        b:instantiate()
        self:addChild(b)
        return b
    end
    boton(m, T("cfg_conseguir"), UI.onConseguir)
    boton(m + ancho + 10, T("cfg_guardar"), UI.onGuardar)
    self.botonCerrar = boton(m + 2 * (ancho + 10), T("cfg_cerrar"), UI.onCerrar)
    y = y + 26 + 14

    -- Volumen de las voces de los NPC: [-] 100% [+] [Probar]
    self.volumen = ISLabel:new(m, y + 4, alto, "", 1, 1, 1, 1, FUENTE, true)
    self.volumen:initialise()
    self:addChild(self.volumen)
    local function chico(x, ancho, t, fn)
        local b = ISButton:new(x, y, ancho, 24, t, self, fn)
        b:initialise()
        b:instantiate()
        self:addChild(b)
        return b
    end
    chico(ANCHO - m - 210, 36, "-", UI.onBajarVolumen)
    chico(ANCHO - m - 168, 36, "+", UI.onSubirVolumen)
    chico(ANCHO - m - 122, 122, T("cfg_probar"), UI.onProbarVolumen)
    y = y + 24 + 12

    self.estado = texto("", 1, 1, 1)
    -- Qué key está guardada (tapada): si alguna vez cambia sin que tú la cambies, lo vas a notar
    self.actual = texto("", 0.75, 0.75, 0.75)
    texto(T("cfg_privacidad"), 0.6, 0.6, 0.6)
    texto(T("cfg_atajo"), 0.6, 0.6, 0.6)
end

-- Volumen: de 10 en 10, entre 0% y 300%
local function cambiarVolumen(delta)
    if not VozGemini_volumen or not VozGemini_guardarVolumen then return end
    local v = math.floor((VozGemini_volumen() or 100) + delta + 0.5)
    VozGemini_guardarVolumen(math.max(0, math.min(300, v)))
end

function UI:onBajarVolumen() cambiarVolumen(-10) end
function UI:onSubirVolumen() cambiarVolumen(10) end
function UI:onProbarVolumen()
    if VozGemini_probarVolumen then VozGemini_probarVolumen() end
end

function UI:mensaje(clave, r, g, b)
    self.mensajeFijo = clave
    self.estado:setName(T(clave))
    self.estado:setColor(r or 1, g or 1, b or 1)
end

-- Antes de salir del juego, avisamos a dónde vamos (como hace Steam con los links externos)
function UI:onConseguir()
    local ancho, alto = 520, 250
    local x = (getCore():getScreenWidth() - ancho) / 2
    local y = (getCore():getScreenHeight() - alto) / 2
    local aviso = ISModalDialog:new(x, y, ancho, alto, T("cfg_salir", URL_KEY), true, self, UI.onConfirmarSalida)
    aviso:initialise()
    aviso:addToUIManager()
    aviso:setAlwaysOnTop(true)
    aviso:bringToTop()
end

function UI:onConfirmarSalida(boton)
    if not boton or boton.internal ~= "YES" then return end
    local ok, abrio = pcall(abrirPagina)
    if not (ok and abrio) then self:mensaje("cfg_navegador", 0.95, 0.75, 0.3) end
end

-- Mostrar u ocultar la key en el cuadro
function UI:onVer()
    local oculta = not self.entrada:isMasked()
    self.entrada:setMasked(oculta)
    self.botonVer:setTitle(oculta and T("cfg_mostrar") or T("cfg_ocultar"))
end

-- Pega lo que hay en el portapapeles (por si Ctrl+V no funciona en el cuadro)
function UI:onPegar()
    local ok, texto = pcall(function() return Clipboard.getClipboard() end)
    texto = ok and tostring(texto or "") or ""
    if limpiar(texto) == "" then
        self:mensaje("cfg_portapapeles", 0.95, 0.75, 0.3)
        return
    end
    -- Si dentro hay una key, ponemos solo la key; si no, lo que haya, para que se vea qué se copió
    self.entrada:setText(extraerKey(texto) or limpiar(texto))
    self.mensajeFijo = nil
end

function UI:onGuardar()
    -- getInternalText: el texto real (getText puede devolver otra cosa en cuadros ocultos)
    local pegado = self.entrada:getInternalText()
    if limpiar(pegado) == "" then
        self:mensaje("cfg_pega", 0.95, 0.75, 0.3)
        return
    end
    local key = extraerKey(pegado)
    if not key then
        diagnostico(pegado)
        self:mensaje("cfg_formato", 0.95, 0.35, 0.35)
        return
    end
    self.mensajeFijo = nil
    if VozGemini_guardarApiKey(key) then
        self.entrada:setText("")
        -- Después de guardar, vuelve a quedar oculta
        self.entrada:setMasked(true)
        self.botonVer:setTitle(T("cfg_mostrar"))
    else
        self:mensaje("cfg_no_guardo", 0.95, 0.35, 0.35)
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
    if self.volumen and VozGemini_volumen then
        self.volumen:setName(T("cfg_volumen", math.floor((VozGemini_volumen() or 100) + 0.5)))
    end
    if self.actual then
        local k = VozGemini_keyEnmascarada and VozGemini_keyEnmascarada() or ""
        self.actual:setName(k ~= "" and T("cfg_actual", k) or T("cfg_sin_actual"))
    end
    local e = ESTADOS[VozGemini_estadoApiKey() or ""]
    if e and self.estado and not self.mensajeFijo then
        self.estado:setName(T(e[1]))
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

-- Clic derecho en el mundo: "Gemini Voice: configuracion"
Events.OnFillWorldObjectContextMenu.Add(function(jugador, menu, objetos, prueba)
    if prueba then return end
    pcall(function() menu:addOption(T("cfg_menu"), nil, VozGeminiConfigUI.abrir) end)
end)

-- Al entrar a la partida: si no hay key, la pedimos
Events.OnGameStart.Add(function()
    if VozGemini_tieneApiKey and not VozGemini_tieneApiKey() then VozGeminiConfigUI.abrir() end
end)
