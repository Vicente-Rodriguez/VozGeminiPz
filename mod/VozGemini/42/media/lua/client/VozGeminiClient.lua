-- Voz Gemini: habla por voz con los NPCs de Project A-Life
local TECLA = Keyboard.KEY_K

-- Cada cuánto pueden hablarte los NPCs por su cuenta (en milisegundos)
local ESPERA_POR_NPC = 45000   -- el mismo NPC, máximo una vez cada 45 segundos
local ESPERA_GLOBAL  = 10000   -- entre todos, máximo una vez cada 10 segundos
local ESPERA_URGENTE = 4000    -- avisos urgentes ("¡cuidado, atrás tuyo!") pueden saltarse la espera del NPC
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
        if key == TECLA then return false end
        return original(key)
    end
    Ux.vozGeminiLibero = true
    print("[VozGemini] La tecla K ahora es solo para hablar por voz")
end
Events.OnGameStart.Add(liberarTeclaDeALife)

local VOCES_HOMBRE = { "Puck", "Charon", "Fenrir", "Orus" }
local VOCES_MUJER  = { "Kore", "Aoede", "Leda", "Zephyr" }

local REGLAS_BASE = "\n- Responde siempre en español, en primera persona, como hablaría tu personaje en voz alta."
    .. "\n- Eres una persona real en el apocalipsis, NO un asistente. Nunca digas cosas como"
    .. " \"¿en qué te puedo ayudar?\" o \"claro, con gusto\". Puedes ser seco, dudar o cambiar de tema."
    .. "\n- Una o dos frases cortas. No narres acciones ni describas lo que haces."
    .. "\n- No repitas la pregunta de la persona ni le resumas lo que dijo."
    .. "\n- Tu tono de voz SIEMPRE tiene emoción (miedo, rabia, cansancio, alivio, desconfianza, alegría):"
    .. " sigue la sección CÓMO SUENA TU VOZ AHORA."
    .. "\n- Si te nace, hazle una pregunta de vuelta (quién es, de dónde viene, si vio algo raro),"
    .. " como haría alguien curioso."
    .. "\n- Habla de tu vida y tu personalidad cuando venga al caso, pero sin contarle todo a un desconocido."
    .. "\n- Cuánto confías en esta persona depende de tu opinión de ella y de cómo te ha tratado:"
    .. " si te cae bien, hablas con confianza; si no la conoces, con cautela; si te hizo daño, con hostilidad."
    .. "\n- No inventes nada que contradiga lo que sabes de tu vida, tu grupo o tus recuerdos."
    .. " Si no sabes algo, responde de forma vaga o evasiva."
    .. "\n\nEJEMPLOS DE CÓMO HABLAR:"
    .. "\n- Mal: \"Hola, soy Mike. ¿En qué puedo ayudarte?\"  Bien: \"Hey. Hace días que no veía a nadie vivo por aquí.\""
    .. "\n- Mal: \"Estoy ocupado en este momento.\"  Bien: \"¡Ahora no! ¡Vienen tres por tu derecha!\""
    .. "\n- Mal: \"No tengo información sobre eso.\"  Bien: \"Ni idea. Y aunque supiera, no te conozco.\""
    .. "\n- Mal: \"Antes del brote yo era profesor.\"  Bien: \"Antes corregía pruebas... ahora cuento balas.\""

-- Garabatos: se agrega según la opción de sandbox, en cada conversación
local REGLAS_GROSERIAS = "LENGUAJE:"
    .. "\n- Puedes decir garabatos y groserías cuando tu personaje lo haría de verdad: con rabia, miedo,"
    .. " dolor o en combate. Mientras más rudo sea tu personaje (saqueador, pandillero, ex recluso),"
    .. " más groserías usa; alguien tranquilo o asustado usa pocas."
    .. "\n- Nunca insultes por raza, religión, origen, género u orientación sexual."
local REGLAS_SIN_GROSERIAS = "LENGUAJE:\n- No digas garabatos ni groserías, aunque estés enojado o asustado."

-- Cuando el jugador te habla
local REGLAS = "REGLAS:"
    .. "\n- Antes de responder, llama a la función decir_en_el_juego con lo que te dijo la persona."
    .. "\n- La función te devuelve 'resultado' y 'lo_que_diria_el_juego': es lo que tu personaje decidió"
    .. " según el juego (aceptar, negarse, presentarse, enojarse, ignorar...). Tu respuesta DEBE ser coherente"
    .. " con eso, dicha con tus propias palabras. Nunca menciones el juego ni la función."
    .. "\n- Si el resultado es 'busy', estás demasiado ocupado para conversar: responde corto y concreto"
    .. " con lo que estás haciendo según tu SITUACIÓN (contra qué peleas, por dónde, qué defiendes)."
    .. "\n- Si 'lo_que_diria_el_juego' empieza con un texto entre paréntesis (por ejemplo, que te insultó o"
    .. " te amenazó), es cómo te afectó lo que te dijo: reacciona a eso con tu personalidad (enojo, miedo, desprecio)."
    .. "\n- Si pasa algo importante (te dice su nombre, te ayuda, te roba, te promete algo), llama también a la"
    .. " función recordar para no olvidarlo nunca."
    .. "\n- Si la persona se despide o te pide que te vayas, la conversación TERMINA: despídete en pocas palabras"
    .. " según tu opinión de ella (\"Cuídate allá afuera\", \"Sí, sí, ándate\") y no le hagas más preguntas."
    .. REGLAS_BASE

-- Cuando tú le hablas primero al jugador
local REGLAS_INICIATIVA = "REGLAS:"
    .. "\n- Tú empiezas a hablarle a esta persona. El mensaje te dice la intención, no las palabras exactas."
    .. "\n- Mira tus conversaciones anteriores con ella: NO repitas lo mismo que ya le dijiste."
    .. " Si ya le advertiste y sigue cerca sin hacerte nada, cambia: pregúntale qué quiere, relájate un poco,"
    .. " o sube el tono si de verdad te parece una amenaza."
    .. "\n- Nunca menciones el juego ni el mensaje."
    .. REGLAS_BASE

-- Cuando dos NPCs conversan entre ellos cerca tuyo
local REGLAS_CHARLA = "REGLAS:"
    .. "\n- Estás conversando con otro sobreviviente que está contigo, NO con el jugador."
    .. "\n- El mensaje te dice la intención; dilo con tus palabras, natural, como entre compañeros."
    .. "\n- Una sola frase corta. Nunca menciones el juego ni el mensaje."
    .. REGLAS_BASE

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
    return seguro(ProjectALife.TalkUx.nearest, player:getPlayerNum(), player)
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
    -- La dirección de voz va al final: lo último que lee el modelo es lo que más respeta
    if VozGeminiEmocion then agregar(partes, seguro(VozGeminiEmocion.describir, npc, player)) end
    local texto = table.concat(partes, "\n\n")
    print("[VozGemini] Instrucciones para " .. npc.nombre .. ":\n" .. texto)
    return texto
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
    local player = getPlayer()
    if player then player:Say(texto) end
end

-- ===== El NPC te habla primero =====

-- ¿Esta frase de A-Life la debería decir Gemini? Devuelve el NPC o nil
local function quiereHablar(shell, texto, opciones)
    if grabando or esperando or not opcion("Iniciativa", true) then return nil end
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
local function hablarPorSuCuenta(npc, linea, opciones, original, mensajeForzado, modo)
    local player = getPlayer()
    objetivo = prepararNPC(npc)
    objetivo.iniciativa = true
    if original and linea and linea ~= "" then
        objetivo.respaldo = function() original(npc.shell, linea, opciones) end
    end
    seguro(ProjectALife.Speech.face, npc.shell, player)

    local instrucciones = armarInstrucciones(objetivo, player, REGLAS_INICIATIVA)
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
    if VozGemini_hablarPorSuCuenta(instrucciones, objetivo.voz, mensaje) then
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
    if not opcion("CharlasEntreNPCs", true) then return false end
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
    local mensaje = "Le estás hablando a " .. otroNombre .. ", otro sobreviviente que está contigo (NO al jugador)."
        .. " El juego quiere que le digas algo con esta intención: \"" .. item.texto .. "\"."
        .. " Dilo en español, con tus palabras, en una frase corta."

    objetivo = npc
    objetivo.iniciativa = true
    objetivo.entreNPCs = true
    objetivo.respaldo = function() if sayOriginal then sayOriginal(item.shell, item.texto, item.opciones) end end
    if VozGemini_hablarPorSuCuenta(table.concat(partes, "\n\n"), npc.voz, mensaje) then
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
Events.OnKeyStartPressed.Add(function(key)
    if key ~= TECLA or grabando or esperando then return end
    local player = getPlayer()
    if not player then return end

    -- Si ya estás conversando con alguien cerca, sigues con esa persona
    local npc = nil
    if sesion and seguro(sesion.shell.isDead, sesion.shell) ~= true then
        npc = { uid = sesion.uid, shell = sesion.shell,
                record = seguro(ProjectALife.TalkMenu.recordFor, sesion.uid) or sesion.record }
    else
        npc = buscarNPC(player)
    end
    if not npc then
        player:Say("(no hay nadie cerca para hablar)")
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
        grabando = true
        player:Say("(hablándole a " .. objetivo.nombre .. ")")
    else
        objetivo = nil
    end
end)

-- Soltar K: manda el audio con todo el contexto del NPC
Events.OnKeyPressed.Add(function(key)
    if key ~= TECLA or not grabando then return end
    grabando = false
    local player = getPlayer()
    if VozGemini_terminarConversacion() then
        esperando = true
        hablante = objetivo.shell
        if VozGeminiSonido3D then seguro(VozGeminiSonido3D.actualizar, hablante) end
        -- Señal inmediata de que te escuchó, mientras piensa
        pcall(objetivo.shell.Say, objetivo.shell, "...")
    else
        objetivo = nil
        if player then player:Say("(muy corto, mantén apretada la K)") end
    end
end)

-- ===== Cada tick =====

-- Sesión, sonido 3D, acciones que pidió Gemini y respuesta final
Events.OnTick.Add(function()
    local player = getPlayer()
    mantenerSesion(player)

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
    if not grabando and not esperando and player and VozGeminiConsecuencias and sayOriginal then
        local a = seguro(VozGeminiConsecuencias.revisar, player)
        if a then
            if sesion and sesion.uid == a.npc.uid then cerrarSesion(player) end
            local mensaje = VozGeminiConsecuencias.mensaje(a)
            pcall(hablarPorSuCuenta, a.npc, "", nil, nil, mensaje)
        end
    end

    -- Charlas entre NPCs que esperan su turno (tienen prioridad: ya están conversando)
    if not grabando and not esperando and #colaCharla > 0 and not VozGemini_estaHablando() then
        local item = table.remove(colaCharla, 1)
        local vieja = getTimestampMs() - item.ms > CHARLA_VIGENCIA
        local muerto = seguro(item.shell.isDead, item.shell) == true
        if not muerto and (vieja or not pcall(hablarConOtroNPC, item) or not esperando) then
            -- No alcanzó: que al menos aparezca el globo de A-Life
            if sayOriginal and not vieja then pcall(sayOriginal, item.shell, item.texto, item.opciones) end
        end
    end

    -- El NPC reacciona por su cuenta a lo que pasa (te ve llegar, te acercas, zombies, silencio...)
    if not grabando and not esperando and not despedido and player and VozGeminiReacciones
            and opcion("Iniciativa", true) and not VozGemini_estaHablando() then
        local r = seguro(VozGeminiReacciones.revisar, player, puedeHablar, sesion and sesion.uid)
        if r then
            local ahora = getTimestampMs()
            ultimaVezGlobal = ahora
            ultimaVezNPC[r.npc.uid] = ahora
            print("[VozGemini] Reaccion de " .. tostring(r.npc.uid) .. ": " .. r.motivo)
            pcall(hablarPorSuCuenta, r.npc, "", nil, nil, r.mensaje, r.modo)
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
    if frase ~= nil then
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