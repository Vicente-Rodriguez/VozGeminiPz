-- Textos que ve el jugador, en español e inglés.
-- El idioma sale de la opción de sandbox "Idioma" (Automático / Español / English).
-- En Automático se usa el idioma del juego: español si el juego está en español, inglés en cualquier otro caso.
VozGeminiTexto = {}
local X = VozGeminiTexto

-- Los textos en pantalla van sin tildes: el juego no siempre las muestra bien en los textos de mods
local TEXTOS = {
    es = {
        nadie_cerca     = "(no hay nadie cerca para hablar)",
        muy_corto       = "(muy corto, manten apretada la %s mientras hablas)",
        no_interrumpir  = "(no se pudo interrumpir, intenta de nuevo)",
        grabando        = "Grabando: le hablas a %s  (suelta %s)",
        pensando        = "%s esta pensando...",
        curando         = "Te estan curando...",
        curado          = "Te vendaron las heridas",
        curando_npc     = "Curando a %s",
        curando_jugador = "Curando",
        yendo_npc       = "Va a curar a %s",
        yendo_jugador   = "Va a curarte",
        curado_npc      = "Vendado",
        curar_listo     = "Listo",
        curar_cortado   = "Curacion interrumpida",
        alguien         = "alguien",
        el_npc          = "El NPC",
        -- Avisos (vienen de Java como códigos)
        cuota           = "Cuota de Gemini al limite. Espera un rato o revisa tu plan en aistudio.google.com",
        key_invalida    = "Tu API key de Gemini no funciona. Pega una nueva en la ventana de configuracion.",
        sin_key         = "Falta tu API key de Gemini: aprieta la tecla de hablar para configurarla.",
        lento           = "Gemini tardo demasiado en responder.",
        sin_internet    = "No hay conexion con Gemini. Revisa tu internet.",
        error           = "Error con Gemini: %s",
        -- Ventana de la API key
        cfg_titulo      = "Gemini Voice: configuracion",
        cfg_intro       = "Para que los NPC hablen necesitas una API key de Gemini (gratis, con limites de uso).",
        cfg_paso1       = "1. Presiona \"Conseguir key\": se abre Google AI Studio. Entra con tu cuenta de Google.",
        cfg_paso2       = "2. Presiona \"Create API key\" y copia la key.",
        cfg_paso3       = "3. Vuelve aqui, presiona \"Pegar\" (o Ctrl+V) y luego \"Guardar y probar\".",
        cfg_pegar       = "Pegar",
        cfg_mostrar     = "Mostrar",
        cfg_ocultar     = "Ocultar",
        cfg_actual      = "Key guardada ahora: %s",
        cfg_sin_actual  = "Todavia no hay una key guardada.",
        cfg_formato     = "Eso no parece una API key de Gemini: empiezan con AQ. (o AIza, las antiguas).",
        cfg_portapapeles= "El portapapeles esta vacio: copia la key en la pagina primero.",
        cfg_navegador   = "Abre esta pagina en tu navegador: aistudio.google.com/api-keys",
        cfg_salir       = "Vas a salir del juego para abrir esta pagina en tu navegador:\n\n%s\n\n"
            .. "Es la pagina oficial de Google para crear tu API key.\n"
            .. "Revisa que la direccion empiece con https://aistudio.google.com\n"
            .. "y nunca compartas tu key con nadie.\n\nAbrir la pagina?",
        cfg_conseguir   = "Conseguir key",
        cfg_guardar     = "Guardar y probar",
        cfg_cerrar      = "Cerrar",
        cfg_volumen     = "Volumen de las voces: %d%%",
        cfg_probar      = "Probar",
        cfg_atajo       = "Ctrl + K (o clic derecho > Gemini Voice) abre esta ventana.",
        cfg_menu        = "Gemini Voice: configuracion",
        cfg_pega        = "Primero pega la key en el cuadro.",
        cfg_no_guardo   = "No se pudo guardar la key en tu PC.",
        cfg_privacidad  = "La key se guarda solo en tu PC (Zomboid/VozGemini/config.properties).",
        cfg_probando    = "Probando la key...",
        cfg_ok          = "Funciona. Ya puedes hablar con los NPC (manten la tecla de hablar).",
        cfg_invalida    = "Esa key no funciona. Revisa que la hayas copiado completa.",
        cfg_cuota       = "La key es valida, pero su cuota esta al limite por ahora.",
        cfg_sin_internet= "No se pudo conectar con Google. Revisa tu internet.",
    },
    en = {
        nadie_cerca     = "(no one nearby to talk to)",
        muy_corto       = "(too short, hold %s while you talk)",
        no_interrumpir  = "(couldn't interrupt, try again)",
        grabando        = "Recording: talking to %s  (release %s)",
        pensando        = "%s is thinking...",
        curando         = "Getting patched up...",
        curado          = "Your wounds were bandaged",
        curando_npc     = "Treating %s",
        curando_jugador = "Treating",
        yendo_npc       = "Going to treat %s",
        yendo_jugador   = "Coming to treat you",
        curado_npc      = "Bandaged",
        curar_listo     = "Done",
        curar_cortado   = "Treatment interrupted",
        alguien         = "someone",
        el_npc          = "The NPC",
        cuota           = "Gemini quota reached. Wait a while or check your plan at aistudio.google.com",
        key_invalida    = "Your Gemini API key doesn't work. Paste a new one in the setup window.",
        sin_key         = "Your Gemini API key is missing: press the talk key to set it up.",
        lento           = "Gemini took too long to answer.",
        sin_internet    = "Can't reach Gemini. Check your internet connection.",
        error           = "Gemini error: %s",
        cfg_titulo      = "Gemini Voice: settings",
        cfg_intro       = "NPCs need a Gemini API key to talk (free, with usage limits).",
        cfg_paso1       = "1. Press \"Get key\": Google AI Studio opens. Sign in with your Google account.",
        cfg_paso2       = "2. Press \"Create API key\" and copy the key.",
        cfg_paso3       = "3. Come back here, press \"Paste\" (or Ctrl+V), then \"Save and test\".",
        cfg_pegar       = "Paste",
        cfg_mostrar     = "Show",
        cfg_ocultar     = "Hide",
        cfg_actual      = "Key saved now: %s",
        cfg_sin_actual  = "No key saved yet.",
        cfg_formato     = "That doesn't look like a Gemini API key: they start with AQ. (or AIza, older ones).",
        cfg_portapapeles= "The clipboard is empty: copy the key on the page first.",
        cfg_navegador   = "Open this page in your browser: aistudio.google.com/api-keys",
        cfg_salir       = "You are leaving the game to open this page in your browser:\n\n%s\n\n"
            .. "It is Google's official page to create your API key.\n"
            .. "Check that the address starts with https://aistudio.google.com\n"
            .. "and never share your key with anyone.\n\nOpen the page?",
        cfg_conseguir   = "Get key",
        cfg_guardar     = "Save and test",
        cfg_cerrar      = "Close",
        cfg_volumen     = "NPC voice volume: %d%%",
        cfg_probar      = "Test",
        cfg_atajo       = "Ctrl + K (or right click > Gemini Voice) opens this window.",
        cfg_menu        = "Gemini Voice: settings",
        cfg_pega        = "Paste the key in the box first.",
        cfg_no_guardo   = "Couldn't save the key on your PC.",
        cfg_privacidad  = "The key is stored only on your PC (Zomboid/VozGemini/config.properties).",
        cfg_probando    = "Testing the key...",
        cfg_ok          = "It works. You can talk to NPCs now (hold the talk key).",
        cfg_invalida    = "That key doesn't work. Make sure you copied all of it.",
        cfg_cuota       = "The key is valid, but its quota is maxed out for now.",
        cfg_sin_internet= "Couldn't reach Google. Check your internet connection.",
    },
}

-- "es" o "en"
function X.idioma()
    local op = VozGeminiOpciones and VozGeminiOpciones.valor("Idioma") or 1
    if op == 2 then return "es" end
    if op == 3 then return "en" end
    local ok, codigo = pcall(function() return Translator.getLanguage():name() end)
    if ok and (codigo == "ES" or codigo == "AR") then return "es" end
    return "en"
end

-- Texto en el idioma actual (con formato %s si se pasan valores)
function X.t(clave, ...)
    local s = TEXTOS[X.idioma()][clave] or TEXTOS.es[clave] or clave
    if select("#", ...) > 0 then s = string.format(s, ...) end
    return s
end

-- Java manda los avisos como códigos: "(#cuota)", "(#error) detalle"...
-- Devuelve el texto traducido y el código
function X.aviso(texto)
    local codigo, detalle = string.match(tostring(texto), "^%(#([%w_]+)%)%s*(.*)$")
    if not codigo then return (string.gsub(tostring(texto), "^%((.*)%)$", "%1")), nil end
    if codigo == "error" then return X.t("error", detalle), codigo end
    return X.t(codigo), codigo
end
