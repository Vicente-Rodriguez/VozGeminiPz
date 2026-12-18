-- Project A-Life - Gemini Voice: habla por voz con los NPCs de Project A-Life
-- La tecla para hablar se cambia en Opciones > Teclas (sección "Gemini Voice"). Por defecto, K.
local NOMBRE_TECLA = "VozGemini_Hablar"
local function registrarTecla()
    if type(keyBinding) ~= "table" then return end
    for _, b in ipairs(keyBinding) do
        if b.value == NOMBRE_TECLA then return end
    end
    table.insert(keyBinding, { value = "[VozGemini]" })
    table.insert(keyBinding, { value = NOMBRE_TECLA, key = Keyboard.KEY_K })
end
registrarTecla()

local function tecla()
    local ok, k = pcall(function() return getCore():getKey(NOMBRE_TECLA) end)
    if ok and type(k) == "number" and k > 0 then return k end
    return Keyboard.KEY_K
end

local function nombreTecla()
    local ok, n = pcall(Keyboard.getKeyName, tecla())
    if ok and type(n) == "string" and n ~= "" then return n end
    return "K"
end

-- Cada cuánto pueden hablarte los NPCs por su cuenta (en milisegundos)
local ESPERA_POR_NPC = 45000   -- el mismo NPC, máximo una vez cada 45 segundos
local ESPERA_GLOBAL  = 10000   -- entre todos, máximo una vez cada 10 segundos
local ESPERA_URGENTE = 8000    -- avisos urgentes ("¡cuidado, atrás tuyo!") pueden saltarse la espera del NPC
local DISTANCIA_MAX  = 8       -- casillas (conversación)
local DISTANCIA_SALUDO = 14    -- A-Life saluda desde hasta 14 casillas

-- Garabatos, iniciativa, charlas, etc. se configuran en las opciones de sandbox (VozGeminiOpciones)

-- Sesión de conversación: cuánto tiempo se queda el NPC contigo
local SESION_MS   = 20000      -- sigue esperándote 20 s después de la última frase
local RETENER_MS  = 6000       -- cada renovación lo retiene 6 s
local RENOVAR_MS  = 2000       -- renovamos la retención cada 2 s

-- A-Life usa la K para abrir su menú de diálogo. La reservamos para la voz;
-- su menú sigue disponible con la F para comerciar o dar órdenes.
local function liberarTeclaDeALife()
    local Ux = ProjectALife and ProjectALife.TalkUx
    if not Ux or Ux.vozGeminiLibero then return end
    local original = Ux.boundK
    Ux.boundK = function(key)
        if key == tecla() then return false end
        return original(key)
    end
    Ux.vozGeminiLibero = true
    print("[VozGemini] La tecla " .. nombreTecla() .. " ahora es solo para hablar por voz")
end
Events.OnGameStart.Add(liberarTeclaDeALife)

local VOCES_HOMBRE = { "Puck", "Charon", "Fenrir", "Orus" }
local VOCES_MUJER  = { "Kore", "Aoede", "Leda", "Zephyr" }

-- Reglas comunes (cortas: cada token cuenta para la cuota de la API)
local REGLAS_BASE = "\n- Primera persona, como hablarías en voz alta. Normalmente una o dos frases (tres si estás"
    .. " contando algo): sin narrar acciones ni repetir lo que te dijeron."
    .. "\n- Habla FLUIDO, como en una conversación real y no como si leyeras: frases completas que se enlazan,"
    .. " pausas naturales, alguna muletilla de vez en cuando (\"mira\", \"oye\", \"bueno\", \"eh\"), ritmo que"
    .. " sube y baja. Nada de frases telegráficas ni de listas."
    .. "\n- Eres una persona real en el apocalipsis, no un asistente: puedes ser seco, dudar o cambiar de tema."
    .. " Tu voz siempre tiene emoción (sigue CÓMO SUENA TU VOZ)."
    .. "\n- Confías según tu opinión de esta persona: con confianza si te cae bien, con cautela si no la conoces,"
    .. " con hostilidad si te hizo daño. A veces pregúntale algo de vuelta."
    .. "\n- Habla de tu vida solo cuando venga al caso. No contradigas tu vida, tu grupo ni tus recuerdos;"
    .. " si no sabes algo, sé vago."
    .. "\n- Así no: \"Hola, ¿en qué te ayudo?\", \"Estoy ocupado\". Así sí: \"Hey. Hace días que no veía a nadie"
    .. " vivo.\", \"¡Ahora no! ¡Vienen tres por tu derecha!\""

-- Garabatos: se agrega según la opción de sandbox, en cada conversación
local REGLAS_GROSERIAS = "LENGUAJE: puedes decir garabatos cuando tu personaje lo haría (rabia, miedo, dolor,"
    .. " combate); más si eres rudo (saqueador, pandillero, ex recluso). Nunca insultes por raza, religión,"
    .. " origen, género u orientación sexual."
local REGLAS_SIN_GROSERIAS = "LENGUAJE: no digas garabatos ni groserías."

-- Cuando el jugador te habla
local REGLAS = "REGLAS:"
    .. "\n- Primero llama a decir_en_el_juego con lo que te dijo. Responde coherente con su 'resultado' y"
    .. " 'lo_que_diria_el_juego', con tus palabras. Un texto entre paréntesis es cómo te afectó: reacciona a eso."
    .. " Si es 'busy', responde corto y concreto con lo que estás haciendo."
    .. "\n- Si está en la puerta de tu refugio y decides dejarla entrar, llama a abrir_la_puerta."
    .. "\n- Tareas: te las puede pedir de MUCHAS formas (\"¿tienes una misión/tarea/pega?\", \"¿necesitas ayuda?\","
    .. " \"¿en qué te ayudo?\", \"¿te consigo algo?\", \"any work?\"), o aceptar un favor que le pediste (\"dale\","
    .. " \"cuenta conmigo\"). Si le encargas algo, SIEMPRE llama a mision (accion 'dar'): si no, no queda anotado."
    .. " Si te trae lo pedido o dice que cumplió (\"aquí tienes\", \"te traje...\", \"listo\"), mision (accion"
    .. " 'entregar'). Si no tienes nada que encargarle, dilo sin llamar a nada."
    .. "\n- Si te da una orden o un consejo (quédate, no vayas por ahí, cuidado, yo me encargo, retrocede, ven,"
    .. " sígueme, ya puedes seguir) o te pide ayuda para pelear (ayúdame, cúbreme, defiéndeme), llama a"
    .. " obedecer_orden: si sale 'no_confia', no le haces caso."
    .. "\n- Si te pide algo tuyo (comida, vendas, balas...) y decides dárselo, llama a dar_objeto. Si te pide que lo"
    .. " cures, curar_herida."
    .. "\n- Si decides curar a alguien (a ella o a un compañero herido; no solo decirle que se cure),"
    .. " llama a curar_herida."
    .. "\n- Llama también a: recordar (algo importante: su nombre, te ayudó, te robó, te prometió algo),"
    .. " contarle_al_grupo (te pide hablarle a tu grupo, o quieres advertirles; si sale 'no_confias', niégate)"
    .. " y recibir_objeto (te entrega algo y lo aceptas)."
    .. "\n- Si se despide o te pide que te vayas, despídete corto según tu opinión y no preguntes más."
    .. "\n- Nunca menciones el juego ni las funciones."
    .. REGLAS_BASE

-- Cuando tú le hablas primero al jugador
local REGLAS_INICIATIVA = "REGLAS:"
    .. "\n- Tú le hablas primero. El mensaje te da la intención, no las palabras. Nunca lo menciones."
    .. "\n- No repitas lo que ya le dijiste antes. Si ya le advertiste y sigue cerca sin hacerte nada, cambia:"
    .. " pregúntale qué quiere, relájate, o sube el tono si de verdad es una amenaza."
    .. REGLAS_BASE

-- Cuando dos NPCs conversan entre ellos cerca tuyo
local REGLAS_CHARLA = "REGLAS:"
    .. "\n- Le hablas a otro sobreviviente que está contigo, NO al jugador. El mensaje te da la intención:"
    .. " dilo natural, como entre compañeros, en una frase corta. Nunca lo menciones."
    .. REGLAS_BASE

local pendienteMision = nil -- { npc, mensaje, ms }: segunda oportunidad para anotar una misión
local muerto = false        -- moriste: ya no puedes hablar (hasta que crees otro personaje)
local reaccionMuerte = nil  -- { npc, mensaje, ms }: el NPC que reacciona a tu muerte
local grabando = false
local esperando = false
local objetivo = nil   -- el NPC con quien estamos hablando
local hablante = nil   -- el NPC cuya voz está sonando (para el sonido 3D)
local sesion = nil     -- el NPC que está retenido conversando contigo
local sayOriginal = nil -- el "hablar" original de A-Life (para respaldo)
local despedido = nil   -- el NPC del que te despediste: se suelta apenas termine de hablar

-- Palabras de despedida (la frase en inglés que arma Gemini, o lo que dijiste en español)
local DESPEDIDAS = {
    "bye", "goodbye", "see you", "see ya", "take care", "farewell", "later", "gotta go",
    "go away", "leave me", "get lost", "get out of here",
    "adiós", "adios", "chao", "chau", "nos vemos", "cuídate", "cuidate", "hasta luego",
    "hasta pronto", "me voy", "vete", "ándate", "andate", "lárgate", "largate", "déjame solo", "dejame solo",
}
local ESPERA_TRAS_DESPEDIDA = 120000 -- después de despedirse, no te habla por su cuenta en 2 minutos
local ultimaVezNPC = {}
local colaCharla = {}         -- frases entre NPCs esperando su turno para sonar
local CHARLA_DISTANCIA = 10   -- solo se oyen con voz si están a esta distancia de ti
local CHARLA_VIGENCIA = 10000 -- una frase que espera más que esto ya no tiene sentido decirla
local ultimaVezGlobal = 0

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Lee una opción de sandbox (o el valor por defecto si no existe)
local function opcion(nombre, porDefecto)
    if VozGeminiOpciones then
        local v = seguro(VozGeminiOpciones.valor, nombre)
        if v ~= nil then return v end
    end
    return porDefecto
end

local function lenguaje()
    return opcion("Groserias", true) and REGLAS_GROSERIAS or REGLAS_SIN_GROSERIAS
end

-- En qué idioma habla el NPC (va al final de las instrucciones, para que pese más)
local function idioma()
    return VozGeminiTexto and VozGeminiTexto.idioma() or "es"
end

-- Recordatorio corto que va pegado a cada mensaje de iniciativa (esos mensajes están en español)
local function recordarIdioma(mensaje)
    if idioma() == "en" then return mensaje .. " (Say it in English.)" end
    return mensaje
end

local function ordenDeIdioma()
    if idioma() == "en" then
        return "LANGUAGE: these instructions are in Spanish, but you ALWAYS speak natural, casual American English,"
            .. " like a real survivor. Translate any quoted line, intention or example into English."
            .. " Never speak Spanish, even if the person or your memories use it."
    end
    return "IDIOMA: habla siempre en español, natural y coloquial."
end

-- Textos de pantalla en el idioma del jugador
local function T(clave, ...)
    if VozGeminiTexto then return VozGeminiTexto.t(clave, ...) end
    return clave
end

local function agregar(lista, texto)
    if texto and texto ~= "" then table.insert(lista, texto) end
end

local function esDespedida(texto)
    local t = string.lower(tostring(texto or ""))
    for _, p in ipairs(DESPEDIDAS) do
        if string.find(t, p, 1, true) then return true end
    end
    return false
end

-- ===== Sesión de conversación: que el NPC se quede contigo mientras hablan =====

-- Le pide a A-Life que retenga al NPC (igual que cuando abres su menú)
local function retener(npc, player, ms)
    local talk = ProjectALife and ProjectALife.Talk
    if not talk or not npc or not player then return false end
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    local ok, r = pcall(talk.hold, record, npc.shell, player, getTimestampMs(), ms)
    return ok and r ~= false
end

-- Le dice a A-Life que ya puede seguir con lo suyo
local function soltar(npc, player)
    local talk = ProjectALife and ProjectALife.Talk
    if not talk or not npc or not player then return end
    pcall(talk.releaseHold, npc.uid, ProjectALife.Speech.playerKey(player))
end

-- Empieza (o renueva) la sesión con este NPC
local function abrirSesion(npc, player)
    -- Si te está apuntando o ya es tu enemigo, no lo retenemos: tiene que poder reaccionar
    if VozGeminiConsecuencias and seguro(VozGeminiConsecuencias.enTension, npc, player) then return end
    if sesion and sesion.uid ~= npc.uid then soltar(sesion, player) end
    if not sesion or sesion.uid ~= npc.uid then
        sesion = { uid = npc.uid, shell = npc.shell, record = npc.record, renovadoMs = 0 }
    end
    sesion.hastaMs = getTimestampMs() + SESION_MS
    retener(sesion, player, RETENER_MS)
    sesion.renovadoMs = getTimestampMs()
end

local function cerrarSesion(player)
    if sesion then soltar(sesion, player) end
    sesion = nil
end

-- Cada tick: mantiene al NPC retenido mientras dure la conversación
local function mantenerSesion(player)
    if not sesion or not player then return end
    local ahora = getTimestampMs()
    local shell = sesion.shell

    -- Mientras grabas, esperas o él habla, la sesión no se acaba
    if grabando or esperando or hablante == shell then sesion.hastaMs = ahora + SESION_MS end

    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    local lejos = dx * dx + dy * dy > DISTANCIA_MAX * DISTANCIA_MAX
    local muerto = seguro(shell.isDead, shell) == true
    local tenso = VozGeminiConsecuencias and seguro(VozGeminiConsecuencias.enTension, sesion, player)
    if ahora > sesion.hastaMs or lejos or muerto or tenso then
        cerrarSesion(player)
        return
    end

    if ahora - sesion.renovadoMs >= RENOVAR_MS then
        retener(sesion, player, RETENER_MS)
        sesion.renovadoMs = ahora
    end
end

-- ===== Quién es el NPC y qué le decimos a Gemini =====

-- Busca el NPC de A-Life más cercano con el que se puede hablar
local function buscarNPC(player)
    if not ProjectALife or not ProjectALife.TalkUx then return nil end
    local npc = seguro(ProjectALife.TalkUx.nearest, player:getPlayerNum(), player)
    if npc then return npc end
    -- Nadie a la vista: ¿estás en la puerta de un lugar con NPC adentro? Les hablas a través de ella
    return VozGeminiPuertas and seguro(VozGeminiPuertas.npcTrasPuerta, player) or nil
end

-- Siempre la misma voz para el mismo NPC (según su id)
local function elegirVoz(uid, mujer)
    local lista = mujer and VOCES_MUJER or VOCES_HOMBRE
    local suma = 0
    for i = 1, #uid do suma = suma + string.byte(uid, i) end
    return lista[(suma % #lista) + 1]
end

-- Quién es el NPC: nombre, facción, rol y voz
local function prepararNPC(npc)
    local nombre = seguro(ProjectALife.Names.of, npc.record)
        or seguro(ProjectALife.Speech.nameOf, npc.shell, npc.record)
        or "un sobreviviente"

    local faccion, rol = nil, nil
    local okDesc, _, _, f, r = pcall(ProjectALife.TalkMenu.describe, npc.record, nil, 1)
    if okDesc then faccion, rol = f, r end

    local mujer = seguro(npc.shell.isFemale, npc.shell) == true

    local t = "Eres " .. nombre .. ", un sobreviviente del apocalipsis zombie en Kentucky, 1993."
    if faccion and faccion ~= "" then t = t .. " Perteneces a la facción " .. faccion .. "." end
    if rol and rol ~= "" then t = t .. " Tu rol es: " .. rol .. "." end
    t = t .. " Tu nombre es " .. nombre .. " y nunca usas otro nombre."

    npc.nombre = nombre
    npc.voz = (VozGeminiVoces and seguro(VozGeminiVoces.elegir, npc, mujer)) or elegirVoz(npc.uid, mujer)
    npc.identidad = t
    return npc
end

-- Junta identidad + personalidad + vida + memoria + situación + opciones + reglas
local function armarInstrucciones(npc, player, reglas)
    local partes = {}
    agregar(partes, npc.identidad)
    if VozGeminiPersonalidad then agregar(partes, seguro(VozGeminiPersonalidad.describir, npc, player)) end
    if VozGeminiVida then agregar(partes, seguro(VozGeminiVida.describir, npc, player)) end
    if VozGeminiMemoria then agregar(partes, seguro(VozGeminiMemoria.describir, npc.uid)) end
    if VozGeminiSituacion then agregar(partes, seguro(VozGeminiSituacion.describir, npc, player)) end
    if reglas == REGLAS and VozGeminiAcciones then
        agregar(partes, seguro(VozGeminiAcciones.describirOpciones, npc.opciones))
    end
    agregar(partes, reglas)
    agregar(partes, lenguaje())
    -- La dirección de voz y el idioma van al final: lo último que lee el modelo es lo que más respeta
    if VozGeminiEmocion then agregar(partes, seguro(VozGeminiEmocion.describir, npc, player)) end
    agregar(partes, ordenDeIdioma())
    local texto = table.concat(partes, "\n\n")
    -- En el log solo el tamaño; el texto completo solo en modo depuración (opciones de sandbox)
    print("[VozGemini] Instrucciones para " .. npc.nombre .. ": " .. #texto .. " caracteres (~"
        .. math.floor(#texto / 3.6) .. " tokens)")
    if opcion("Depuracion", false) then print(texto) end
    return texto
end

-- Avisos del mod (cuota, API key, sin internet): texto rojo grande sobre el jugador
local ultimoAviso, ultimoAvisoMs = nil, 0
local function avisar(texto)
    local ahora = getTimestampMs()
    if texto == ultimoAviso and ahora - ultimoAvisoMs < 30000 then return end -- no repetirlo a cada rato
    ultimoAviso, ultimoAvisoMs = texto, ahora
    print("[VozGemini] Aviso: " .. texto)
    local player = getPlayer()
    if not player then return end
    -- Java manda códigos ("(#cuota)"...): los traducimos al idioma del jugador
    local mensaje, codigo = texto, nil
    if VozGeminiTexto then mensaje, codigo = VozGeminiTexto.aviso(texto) end
    -- Si el problema es la key, abrimos la ventana para pegar una nueva
    if (codigo == "key_invalida" or codigo == "sin_key") and VozGeminiConfigUI then VozGeminiConfigUI.abrir() end
    local ok = HaloTextHelper and pcall(HaloTextHelper.addText, player, mensaje, HaloTextHelper.getColorRed())
    if not ok then player:Say("(" .. mensaje .. ")") end
end

-- ¿Hay API key? (se revisa cada 3 s, no en cada tick: lee un archivo)
local keyCache, keyCacheMs = false, -10000
local function tieneKey()
    local ahora = getTimestampMs()
    if ahora - keyCacheMs > 3000 then
        keyCacheMs = ahora
        keyCache = VozGemini_tieneApiKey and VozGemini_tieneApiKey() == true
    end
    return keyCache
end

-- ¿Se acabó la cuota o falta la key? Mientras tanto, lo automático (saludos, reacciones, charlas) no llama a Gemini
local function sinCuota()
    if not tieneKey() then return true end
    return VozGemini_cuotaAgotada and VozGemini_cuotaAgotada() == true
end

-- Muestra la respuesta en el globo del NPC y la guarda en su memoria
local function mostrarRespuesta(texto)
    local npc = objetivo
    objetivo = nil
    local dijo = VozGemini_obtenerLoQueDijo()
    if npc and npc.iniciativa then dijo = "(nada; tú le hablaste primero)" end
    if npc and not npc.iniciativa and esDespedida(dijo) then npc.despedida = true end
    if npc and npc.despedida then despedido = npc end
    local esError = string.sub(texto, 1, 1) == "("
    local vacio = texto == ""

    -- Errores del mod (cuota, key, internet): siempre se avisan en pantalla, aunque hablara el NPC
    if esError then avisar(texto) end

    -- Si el NPC hablaba por su cuenta y Gemini falló o no dijo nada, mostramos la frase de A-Life
    if (esError or vacio) and npc and npc.respaldo then
        pcall(npc.respaldo)
        return
    end

    -- Respuesta vacía: no mostramos un globo en blanco
    if vacio then return end

    if npc and not esError and npc.entreNPCs then
        local mostrado = ProjectALife.SpeechBubbles
            and seguro(ProjectALife.SpeechBubbles.show, npc.shell, texto, nil, "directed", npc.uid)
        if not mostrado then npc.shell:Say(texto) end
        return
    end

    if npc and not esError then
        if VozGeminiMemoria then seguro(VozGeminiMemoria.guardar, npc.uid, dijo, texto) end
        -- Pediste trabajo (de cualquier forma), aceptaste su favor o le entregaste algo, y Gemini respondió
        -- sin anotarlo: le damos una segunda oportunidad para que la misión quede registrada de verdad
        if not npc.iniciativa and VozGeminiMisiones and getPlayer() then
            local pidio = VozGeminiReacciones and seguro(VozGeminiReacciones.pidioFavor, npc.uid)
            local favorReciente = pidio ~= nil and getTimestampMs() - pidio <= 180000
            local ok, tipo, mensaje = pcall(VozGeminiMisiones.revisar, npc, getPlayer(), dijo, texto, npc.usoMision,
                favorReciente)
            if ok and mensaje then
                pendienteMision = { npc = npc, mensaje = mensaje, ms = getTimestampMs() }
                print("[VozGemini] " .. tostring(npc.uid) .. ": parecia '" .. tostring(tipo)
                    .. "' pero no se anoto la mision; le doy una segunda oportunidad")
            end
        end
        -- ¿Te dijo "no des un paso más"? Desde ahora vigila si le haces caso
        local player = getPlayer()
        if player and not npc.despedida and VozGeminiConsecuencias
                and seguro(VozGeminiConsecuencias.esAdvertencia, texto)
                and seguro(VozGeminiConsecuencias.anotarAdvertencia, npc, player, texto) then
            -- Deja de "conversar": queda en guardia y libre para reaccionar
            if sesion and sesion.uid == npc.uid then cerrarSesion(player) end
        end
        local mostrado = ProjectALife.SpeechBubbles
            and seguro(ProjectALife.SpeechBubbles.show, npc.shell, texto, nil, "directed", npc.uid)
        if not mostrado then npc.shell:Say(texto) end
        return
    end
end

-- ===== El NPC te habla primero =====

-- ¿Esta frase de A-Life la debería decir Gemini? Devuelve el NPC o nil
local function quiereHablar(shell, texto, opciones)
    if grabando or esperando or not opcion("Iniciativa", true) or sinCuota() then return nil end
    if type(texto) ~= "string" or texto == "" or string.sub(texto, 1, 1) == "[" then return nil end
    local player = getPlayer()
    if not player or type(opciones) ~= "table" or opciones.face ~= player then return nil end

    local Ux = ProjectALife.TalkUx
    if Ux and seguro(Ux.anyOpen) then return nil end -- el menú de A-Life está abierto

    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    if dx * dx + dy * dy > DISTANCIA_SALUDO * DISTANCIA_SALUDO then return nil end

    local uid = seguro(ProjectALife.Speech.variable, shell, "ALifeUID")
    if not uid then return nil end
    uid = tostring(uid)
    local ahora = getTimestampMs()
    if ahora - ultimaVezGlobal < ESPERA_GLOBAL then return nil end
    if ahora - (ultimaVezNPC[uid] or -ESPERA_POR_NPC) < ESPERA_POR_NPC then return nil end

    local record = seguro(ProjectALife.TalkMenu.recordFor, uid)
    if not record then return nil end
    ultimaVezGlobal = ahora
    ultimaVezNPC[uid] = ahora
    return { uid = uid, shell = shell, record = record }
end

-- El NPC te habla primero: Gemini dice con su voz lo que A-Life decidió
-- modo "charla": se queda un rato para que le puedas contestar
local function hablarPorSuCuenta(npc, linea, opciones, original, mensajeForzado, modo, conFunciones)
    local player = getPlayer()
    objetivo = prepararNPC(npc)
    objetivo.iniciativa = true
    if original and linea and linea ~= "" then
        objetivo.respaldo = function() original(npc.shell, linea, opciones) end
    end
    seguro(ProjectALife.Speech.face, npc.shell, player)

    -- Con herramientas (anotar una misión, curar...) solo cuando hace falta: ocupan tokens
    local usarFunciones = conFunciones == true and VozGemini_hablarConFunciones ~= nil
    local instrucciones = armarInstrucciones(objetivo, player, usarFunciones and REGLAS or REGLAS_INICIATIVA)
    local hostilidad = VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player)
    local mensaje
    if mensajeForzado then
        mensaje = mensajeForzado
    elseif hostilidad then
        mensaje = "Estás enfrentado a la persona que tienes en frente: es tu enemiga"
            .. (hostilidad == "ataca" and " y la estás atacando ahora mismo" or "") .. "."
            .. " Grítale algo agresivo DIRECTAMENTE a ella: una amenaza, un insulto o una orden intimidante"
            .. " (que se rinda, que no tiene escapatoria, que la vas a matar). Una sola frase corta, con rabia."
            .. " Como referencia, el juego quería que dijeras: \"" .. linea .. "\". Si esa frase era para tus"
            .. " compañeros, ignórala y háblale a tu enemigo."
    else
        mensaje = "El juego sugiere que ahora le digas algo con esta intención: \"" .. linea .. "\"."
            .. " Adáptalo a tu opinión de esta persona y a qué tan cerca está: no lo sigas al pie de la letra."
            .. " Si ya está cerca y no te ha hecho nada, no le pidas que retroceda."
            .. " Dilo con tus propias palabras en español, en una frase corta."
    end
    local hablar = usarFunciones and VozGemini_hablarConFunciones or VozGemini_hablarPorSuCuenta
    if hablar(instrucciones, objetivo.voz, recordarIdioma(mensaje)) then
        esperando = true
        hablante = objetivo.shell
        if VozGeminiSonido3D then seguro(VozGeminiSonido3D.actualizar, hablante) end
        -- Si es una advertencia ("no te acerques"), vigilamos si le haces caso
        if not mensajeForzado and not hostilidad and VozGeminiConsecuencias
                and seguro(VozGeminiConsecuencias.esAdvertencia, linea) then
            seguro(VozGeminiConsecuencias.anotarAdvertencia, objetivo, player, linea)
        -- Si no es enemigo ni te está advirtiendo, se queda un rato para que puedas responderle
        elseif (modo == "charla" or not mensajeForzado) and not hostilidad then
            abrirSesion(objetivo, player)
        end
        return true
    end
    objetivo = nil
    return false
end

-- ¿Este NPC puede hablarte ahora? (las esperas son las mismas para A-Life y para nuestras reacciones)
local function puedeHablar(uid, urgente)
    local ahora = getTimestampMs()
    if ahora - ultimaVezGlobal < (urgente and ESPERA_URGENTE or ESPERA_GLOBAL) then return false end
    if not urgente and ahora - (ultimaVezNPC[uid] or -ESPERA_POR_NPC) < ESPERA_POR_NPC then return false end
    return true
end

-- ===== Charlas entre NPCs =====

-- ¿Esta frase es de un NPC a otro NPC, cerca tuyo? La ponemos en la fila para decirla con voz
local function quizasCharlaEntreNPCs(shell, texto, opciones)
    if not opcion("CharlasEntreNPCs", true) or sinCuota() then return false end
    if type(texto) ~= "string" or texto == "" or string.sub(texto, 1, 1) == "[" then return false end
    local player = getPlayer()
    if not player or type(opciones) ~= "table" or opciones.face == nil or opciones.face == player then return false end
    local otro = seguro(ProjectALife.Speech.variable, opciones.face, "ALifeUID")
    if not otro or tostring(otro) == "" then return false end
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    if dx * dx + dy * dy > CHARLA_DISTANCIA * CHARLA_DISTANCIA then return false end
    if #colaCharla >= 3 then return false end
    table.insert(colaCharla, { shell = shell, otro = opciones.face, texto = texto, opciones = opciones,
        ms = getTimestampMs() })
    return true
end

-- Otros archivos pueden pedir que un NPC le diga algo a otro con voz (por ejemplo, contarle al grupo sobre ti)
-- retrasoMs: cuánto más puede esperar en la fila (para que suene después de responderte)
VozGeminiCharla = {}
function VozGeminiCharla.encolar(shell, otro, intencion, retrasoMs)
    if sinCuota() then return false end
    table.insert(colaCharla, { shell = shell, otro = otro, texto = intencion, sinRespaldo = true,
        ms = getTimestampMs() + (retrasoMs or 0) })
    return true
end

-- Dice con voz la siguiente frase de la fila
local function hablarConOtroNPC(item)
    local player = getPlayer()
    local uid = seguro(ProjectALife.Speech.variable, item.shell, "ALifeUID")
    local record = uid and seguro(ProjectALife.TalkMenu.recordFor, tostring(uid))
    if not record or not player then return false end
    local npc = prepararNPC({ uid = tostring(uid), shell = item.shell, record = record })
    local otroUid = seguro(ProjectALife.Speech.variable, item.otro, "ALifeUID")
    local otroRecord = otroUid and seguro(ProjectALife.TalkMenu.recordFor, tostring(otroUid))
    local otroNombre = otroRecord and seguro(ProjectALife.Names.of, otroRecord) or "tu compañero"

    local partes = { npc.identidad }
    if VozGeminiPersonalidad then agregar(partes, seguro(VozGeminiPersonalidad.describir, npc, player)) end
    if VozGeminiVida then agregar(partes, seguro(VozGeminiVida.describir, npc, player)) end
    agregar(partes, REGLAS_CHARLA)
    agregar(partes, lenguaje())
    if VozGeminiEmocion then agregar(partes, seguro(VozGeminiEmocion.describir, npc, player)) end
    agregar(partes, ordenDeIdioma())
    local mensaje = "Le estás hablando a " .. otroNombre .. ", otro sobreviviente que está contigo (NO al jugador)."
        .. " El juego quiere que le digas algo con esta intención: \"" .. item.texto .. "\"."
        .. " Dilo en español, con tus palabras, en una frase corta."

    objetivo = npc
    objetivo.iniciativa = true
    objetivo.entreNPCs = true
    if not item.sinRespaldo then
        objetivo.respaldo = function() if sayOriginal then sayOriginal(item.shell, item.texto, item.opciones) end end
    end
    if VozGemini_hablarPorSuCuenta(table.concat(partes, "\n\n"), npc.voz, recordarIdioma(mensaje)) then
        esperando = true
        hablante = npc.shell
        if VozGeminiSonido3D then seguro(VozGeminiSonido3D.actualizar, hablante) end
        return true
    end
    objetivo = nil
    return false
end

-- Envolvemos el "hablar" de A-Life para que sus frases dirigidas a ti las diga Gemini
local function instalarIniciativa()
    local speech = ProjectALife and ProjectALife.Speech
    if not speech or speech.vozGeminiIniciativa then return end
    local original = speech.say
    sayOriginal = original
    speech.say = function(shell, texto, opciones)
        -- Si ya estás conversando con este NPC, sus frases automáticas no interrumpen
        local player = getPlayer()
        if sesion and sesion.shell == shell and player and type(opciones) == "table" and opciones.face == player then
            local hostil = VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, sesion, player)
            if not hostil then return true end
        end

        local ok, npc = pcall(quiereHablar, shell, texto, opciones)
        if ok and npc then
            local ok2, tomado = pcall(hablarPorSuCuenta, npc, texto, opciones, original)
            if ok2 and tomado then return true end
        end
        -- Dos NPCs conversando cerca tuyo: lo dirá Gemini cuando le toque
        local ok3, enFila = pcall(quizasCharlaEntreNPCs, shell, texto, opciones)
        if ok3 and enFila then return true end
        return original(shell, texto, opciones)
    end
    speech.vozGeminiIniciativa = true
    print("[VozGemini] Los NPCs ahora pueden hablarte por su cuenta con voz")
end
Events.OnGameStart.Add(instalarIniciativa)

-- ===== Teclas =====

-- Apretar K: busca a quién hablarle, lo retiene, se miran y empieza a grabar
-- Si apretaste la tecla mientras el NPC hablaba, esperamos a que Java termine de cortar
local pendienteHablar = nil -- ms en que lo pediste

local function empezarAHablar(player)

    -- Si ya estás conversando con alguien cerca, sigues con esa persona
    local npc = nil
    if sesion and seguro(sesion.shell.isDead, sesion.shell) ~= true then
        npc = { uid = sesion.uid, shell = sesion.shell,
                record = seguro(ProjectALife.TalkMenu.recordFor, sesion.uid) or sesion.record }
    else
        npc = buscarNPC(player)
    end
    if not npc then
        player:Say(T("nadie_cerca"))
        return
    end

    objetivo = prepararNPC(npc)
    abrirSesion(objetivo, player)
    pcall(player.faceThisObject, player, npc.shell)
    seguro(ProjectALife.Speech.face, npc.shell, player)
    -- Armamos todo AHORA: así Gemini se conecta mientras hablas y responde apenas sueltas la tecla
    objetivo.opciones = VozGeminiAcciones and seguro(VozGeminiAcciones.opciones, objetivo, player) or {}
    local instrucciones = armarInstrucciones(objetivo, player, REGLAS)
    if VozGemini_empezarConversacion(instrucciones, objetivo.voz) then
        grabando = true -- el indicador de arriba muestra a quién le hablas
    else
        objetivo = nil
    end
end

Events.OnKeyStartPressed.Add(function(key)
    if key ~= tecla() or grabando then return end
    local player = getPlayer()
    if not player then return end
    -- Muerto no se habla
    if muerto or player:isDead() then return end
    -- Escribiendo en la ventana de la key: la tecla es una letra, no "hablar"
    if VozGeminiConfigUI and VozGeminiConfigUI.instancia then return end
    -- Ctrl + tecla de hablar: abre la configuración (key y volumen)
    if isCtrlKeyDown and isCtrlKeyDown() then
        if VozGeminiConfigUI then VozGeminiConfigUI.abrir() end
        return
    end
    -- Sin key: en vez de grabar, abrimos la ventana para configurarla
    if VozGemini_tieneApiKey and not VozGemini_tieneApiKey() then
        if VozGeminiConfigUI then VozGeminiConfigUI.abrir() end
        return
    end

    -- Ya le hablaste y está pensando tu respuesta: no la cancelamos por apretar la tecla de nuevo
    -- (Windows repite la tecla sola al mantenerla, y es fácil apretarla sin querer)
    local tuTurno = esperando and objetivo and not objetivo.iniciativa
    if tuTurno and not VozGemini_estaHablando() then return end

    -- El NPC estaba hablando (o te hablaba por su cuenta): lo interrumpes, como en una conversación de verdad
    if esperando or VozGemini_ocupado() or VozGemini_estaHablando() then
        print("[VozGemini] Tecla apretada mientras el NPC " .. (esperando and "pensaba" or "hablaba")
            .. ": lo interrumpo")
        VozGemini_interrumpir()
        esperando = false
        objetivo = nil
        hablante = nil
        pendienteHablar = getTimestampMs()
        return
    end
    empezarAHablar(player)
end)

-- Soltar K: manda el audio con todo el contexto del NPC
-- Soltar la tecla: no cortamos al tiro. A veces el juego (u otro mod que usa la misma tecla) la "suelta"
-- por un instante aunque el jugador la siga manteniendo; si en 0,15 s vuelve a estar apretada, seguimos grabando.
local soltadaMs = nil
local ESPERA_SOLTAR_MS = 150

Events.OnKeyPressed.Add(function(key)
    if key == tecla() then pendienteHablar = nil end -- soltaste antes de que alcanzara a empezar
    if key ~= tecla() or not grabando then return end
    soltadaMs = getTimestampMs()
end)

-- Ahora sí: terminó de hablar, mandamos el audio
local function terminarDeHablar(player)
    grabando = false
    if VozGemini_terminarConversacion() then
        esperando = true
        hablante = objetivo.shell
        if VozGeminiSonido3D then seguro(VozGeminiSonido3D.actualizar, hablante) end
        -- Señal inmediata de que te escuchó, mientras piensa
        pcall(objetivo.shell.Say, objetivo.shell, "...")
    else
        objetivo = nil
        if player then player:Say(T("muy_corto", nombreTecla())) end
    end
end

-- ===== Cada tick =====

-- Sesión, sonido 3D, acciones que pidió Gemini y respuesta final
Events.OnTick.Add(function()
    local player = getPlayer()
    local vivo = player ~= nil and not muerto and not player:isDead()
    if vivo then mantenerSesion(player) end

    -- Moriste: cuando Java termina de cortar lo que estaba pasando, reacciona el NPC que te vio
    if reaccionMuerte and getTimestampMs() >= reaccionMuerte.ms and not esperando and not VozGemini_ocupado() then
        local r = reaccionMuerte
        reaccionMuerte = nil
        if getTimestampMs() - r.ms <= 15000 and not sinCuota() and seguro(r.npc.shell.isDead, r.npc.shell) ~= true then
            pcall(hablarPorSuCuenta, r.npc, "", nil, nil, r.mensaje, "muerte")
        end
    end

    -- ¿Soltaste la tecla de verdad, o fue un parpadeo?
    if grabando and soltadaMs then
        if isKeyDown(tecla()) then
            soltadaMs = nil -- falsa alarma: sigues manteniendo la tecla, seguimos grabando
        elseif getTimestampMs() - soltadaMs >= ESPERA_SOLTAR_MS then
            soltadaMs = nil
            terminarDeHablar(player)
        end
    end

    -- Interrumpiste al NPC: apenas Java termina de cortar (y sigues con la tecla apretada), empieza a grabar
    if pendienteHablar and vivo then
        if getTimestampMs() - pendienteHablar > 2000 then
            -- No terminó de cortar a tiempo: forzamos el corte y, si sigues con la tecla, empezamos igual
            pendienteHablar = nil
            VozGemini_interrumpir()
            if isKeyDown(tecla()) and not VozGemini_ocupado() then
                empezarAHablar(player)
            else
                player:Say(T("no_interrumpir"))
            end
        elseif not VozGemini_ocupado() and not VozGemini_estaHablando() then
            pendienteHablar = nil
            if isKeyDown(tecla()) then empezarAHablar(player) end
        end
    end

    -- Indicador en pantalla (solo cuando tú hablas, no cuando el NPC habla por su cuenta)
    if VozGeminiIndicador then
        local modo = nil
        if grabando then
            modo = "grabando"
        elseif esperando and objetivo and not objetivo.iniciativa and not VozGemini_estaHablando() then
            modo = "pensando"
        end
        VozGeminiIndicador.modo = modo
        VozGeminiIndicador.nombre = objetivo and objetivo.nombre or nil
        VozGeminiIndicador.tecla = nombreTecla()
    end

    if hablante then
        if VozGeminiSonido3D then seguro(VozGeminiSonido3D.actualizar, hablante) end
        if not esperando and not VozGemini_estaHablando() then hablante = nil end
    end

    -- Te despediste: cuando termina de responderte, lo soltamos para que siga con su vida
    if despedido and not esperando and not VozGemini_estaHablando() then
        if sesion and sesion.uid == despedido.uid then cerrarSesion(player) end
        ultimaVezNPC[despedido.uid] = getTimestampMs() + ESPERA_TRAS_DESPEDIDA - ESPERA_POR_NPC
        print("[VozGemini] " .. tostring(despedido.nombre) .. " se despidio y sigue con lo suyo")
        despedido = nil
    end

    -- ¿Ignoraste una advertencia? Saca el arma o ataca, y te lo dice (aunque esté en pausa de cooldown)
    if not grabando and not esperando and vivo and VozGeminiConsecuencias and sayOriginal then
        local a = seguro(VozGeminiConsecuencias.revisar, player)
        if a then
            if sesion and sesion.uid == a.npc.uid then cerrarSesion(player) end
            local mensaje = VozGeminiConsecuencias.mensaje(a)
            pcall(hablarPorSuCuenta, a.npc, "", nil, nil, mensaje)
        end
    end

    -- Charlas entre NPCs que esperan su turno (tienen prioridad: ya están conversando)
    if not grabando and not esperando and #colaCharla > 0 and not VozGemini_estaHablando()
            and getTimestampMs() >= colaCharla[1].ms then -- espera su turno (el retraso que se pidió)
        local item = table.remove(colaCharla, 1)
        local vieja = getTimestampMs() - item.ms > CHARLA_VIGENCIA
        local muerto = seguro(item.shell.isDead, item.shell) == true
        if not muerto and (vieja or not pcall(hablarConOtroNPC, item) or not esperando) then
            -- No alcanzó: que al menos aparezca el globo de A-Life
            if sayOriginal and not vieja and not item.sinRespaldo then
                pcall(sayOriginal, item.shell, item.texto, item.opciones)
            end
        end
    end

    -- Segunda oportunidad para anotar una misión (ver mostrarRespuesta)
    if pendienteMision and vivo and not grabando and not esperando and not VozGemini_estaHablando() then
        local p = pendienteMision
        pendienteMision = nil
        if getTimestampMs() - p.ms <= 20000 and seguro(p.npc.shell.isDead, p.npc.shell) ~= true then
            pcall(hablarPorSuCuenta, p.npc, "", nil, nil, p.mensaje, "charla", true)
        end
    end

    -- El NPC reacciona por su cuenta a lo que pasa (te ve llegar, te acercas, zombies, silencio...)
    if not grabando and not esperando and not despedido and vivo and VozGeminiReacciones
            and opcion("Iniciativa", true) and not sinCuota() and not VozGemini_estaHablando() then
        local r = seguro(VozGeminiReacciones.revisar, player, puedeHablar, sesion and sesion.uid)
        if r then
            local ahora = getTimestampMs()
            ultimaVezGlobal = ahora
            ultimaVezNPC[r.npc.uid] = ahora
            print("[VozGemini] Reaccion de " .. tostring(r.npc.uid) .. ": " .. r.motivo)
            pcall(hablarPorSuCuenta, r.npc, "", nil, nil, r.mensaje, r.modo, r.funciones)
        end
    end

    if not esperando then return end

    -- ¿El NPC decidió recordar algo importante? Se guarda para siempre en su memoria
    local hecho = VozGemini_tomarHecho()
    while hecho ~= nil do
        if objetivo and VozGeminiMemoria then seguro(VozGeminiMemoria.recordar, objetivo.uid, hecho) end
        hecho = VozGemini_tomarHecho()
    end

    -- ¿Gemini pidió pasarle algo al juego? Lo ejecutamos en A-Life y le contestamos
    local frase = VozGemini_siguienteAccion()
    if frase ~= nil and VozGemini_accionNombre() == "contarle_al_grupo" then
        -- Le pediste que le cuente algo a su grupo (o ella decidió hacerlo): el juego decide si acepta
        local resultado, linea = "sin_efecto", ""
        if VozGeminiGrupo then
            local ok, r, l = pcall(VozGeminiGrupo.contar, objetivo, player,
                VozGemini_accionArg("mensaje"), VozGemini_accionArg("sobre_la_persona"))
            if ok then resultado, linea = r, l end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil and VozGemini_accionNombre() == "abrir_la_puerta" then
        -- Decidió dejarte entrar: el juego confirma si de verdad abre (confianza, armas, zombies)
        local resultado, linea = "sin_efecto", ""
        if VozGeminiPuertas then
            local ok, r, l = pcall(VozGeminiPuertas.abrir, objetivo, player)
            if ok then resultado, linea = r, l end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil and VozGemini_accionNombre() == "dar_objeto" then
        -- Le pediste algo suyo: el juego revisa si lo tiene y si confía en ti, y te lo pasa
        local resultado, linea = "sin_efecto", ""
        if VozGeminiHechos and VozGeminiHechos.darObjeto then
            local ok, r, l = pcall(VozGeminiHechos.darObjeto, objetivo, player, VozGemini_accionArg("que"),
                VozGemini_accionArg("cantidad"))
            if ok then resultado, linea = r, l else print("[VozGemini] Error en dar_objeto: " .. tostring(r)) end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil and VozGemini_accionNombre() == "mision" then
        -- Tareas del tablero de A-Life: darle una, recibirla, abandonarla o ver cómo va
        if objetivo then objetivo.usoMision = true end
        local resultado, linea = "sin_efecto", ""
        if VozGeminiMisiones then
            local ok, r, l = pcall(VozGeminiMisiones.ejecutar, objetivo, player, VozGemini_accionArg("accion"),
                VozGemini_accionArg("tipo"), VozGemini_accionArg("que_traer"), VozGemini_accionArg("cantidad"),
                VozGemini_accionArg("recompensa"))
            if ok then resultado, linea = r, l else print("[VozGemini] Error en mision: " .. tostring(r)) end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil and VozGemini_accionNombre() == "obedecer_orden" then
        -- Te dio una orden: el juego decide si le hace caso (y su grupo), según la confianza
        local resultado, linea = "sin_efecto", ""
        if VozGeminiOrdenes then
            local ok, r, l = pcall(VozGeminiOrdenes.ordenar, objetivo, player,
                VozGemini_accionArg("orden"), VozGemini_accionArg("a_todos"))
            if ok then resultado, linea = r, l end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil and VozGemini_accionNombre() == "curar_herida" then
        -- Decidió curarte: el juego confirma si puede (cerca, sin peligro, con vendas) y te venda
        local resultado, linea = "sin_efecto", ""
        if VozGeminiCurar then
            local ok, r, l = pcall(VozGeminiCurar.curar, objetivo, player, VozGemini_accionArg("a_quien"))
            if ok then resultado, linea = r, l end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil and VozGemini_accionNombre() == "recibir_objeto" then
        -- Te ofreció algo de sus manos: se lo pasamos de verdad
        local resultado, linea = "sin_efecto", ""
        if VozGeminiHechos then
            local ok, r, l = pcall(VozGeminiHechos.recibirObjeto, objetivo, player)
            if ok then resultado, linea = r, l end
        end
        VozGemini_responderAccion(resultado, linea)
    elseif frase ~= nil then
        local opcion = VozGemini_accionOpcion()
        local tono = VozGemini_accionTono()
        if objetivo and esDespedida(frase) then objetivo.despedida = true end
        local resultado, linea = "sin_efecto", ""
        if VozGeminiAcciones then
            local ok, r, l = pcall(VozGeminiAcciones.ejecutar, objetivo, player, frase, opcion, tono)
            if ok then resultado, linea = r, l end
        end
        VozGemini_responderAccion(resultado, linea)
        -- Si sacó el arma o se volvió hostil, lo soltamos para que pueda apuntar o pelear
        if VozGeminiAcciones and VozGeminiAcciones.ultimaAccion then
            cerrarSesion(player)
            VozGeminiAcciones.ultimaAccion = nil
        end
    end

    local texto = VozGemini_obtenerRespuesta()
    if texto then
        esperando = false
        mostrarRespuesta(texto)
    end
end)

-- ===== Mueres: se corta todo, no puedes hablar, y el NPC que te vio reacciona =====
Events.OnPlayerDeath.Add(function(p)
    if p ~= getPlayer() or muerto then return end
    muerto = true
    -- Cortamos lo que estuviera pasando: tu grabación, la respuesta en camino, lo que estaba diciendo
    grabando, soltadaMs, pendienteHablar, pendienteMision = false, nil, nil, nil
    pcall(VozGemini_interrumpir)
    esperando, objetivo = false, nil
    colaCharla = {}
    if VozGeminiIndicador then VozGeminiIndicador.modo = nil end
    pcall(cerrarSesion, p)
    print("[VozGemini] Moriste: ya no puedes hablar")
    if VozGeminiDuelo and not sinCuota() then
        local ok, npc, mensaje = pcall(VozGeminiDuelo.jugadorMurio, p)
        if ok and npc then reaccionMuerte = { npc = npc, mensaje = mensaje, ms = getTimestampMs() + 1500 } end
    end
end)

-- Personaje nuevo: vuelves a poder hablar
Events.OnCreatePlayer.Add(function()
    muerto, reaccionMuerte = false, nil
end)
