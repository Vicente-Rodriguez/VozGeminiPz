-- Misiones: le pides trabajo a un NPC ("¿tienes una tarea para mí?") o él te pide un favor,
-- y la misión queda registrada en el tablero de tareas de A-Life, igual que las del mod base:
-- aparece en tu diario de misiones con sus pasos, te avisa en pantalla, marca a quien te la dio
-- (y el lugar en el mapa, si es una tarea de ir a algún sitio) y al entregarla te paga.
--
-- Dos tipos:
--   * "traer": Gemini elige QUÉ necesita (cigarros, comida, vendas, pilas...) y cuántos.
--     Creamos una tarea del tablero a la medida, con esos objetos.
--   * Tareas del mod base: despejar una casa, explorar un camino, revisar a un vecino...
--     (las de A-Life, con su lugar en el mapa).
VozGeminiMisiones = {}
local M = VozGeminiMisiones

M.AJUSTES = {
    horas         = 48,     -- horas de juego para cumplir una misión de "traer"
    maxCantidad   = 6,
    opinionMin    = -10,    -- con menos, no te confía nada
    guardarDefs   = 25,     -- cuántas misiones propias recordamos (para el diario y las partidas guardadas)
}

-- Lo que te pueden pedir que traigas. El juego revisa cuáles existen en esta versión.
-- { español, inglés, tipos de objeto (cualquiera sirve), recompensa típica }
M.COSAS = {
    cigarros      = { "cigarrillos", "cigarettes", { "Base.Cigarettes", "Base.CigarettePack", "Base.CigaretteSingle",
        "Base.CigarettesOne" }, "trade" },
    comida        = { "latas de comida", "canned food", { "Base.TinnedBeans", "Base.CannedChili", "Base.CannedCorn",
        "Base.CannedSardines", "Base.CannedPeas", "Base.TunaTin", "Base.CannedBolognese", "Base.CannedCarrots2",
        "Base.CannedPotato2", "Base.CannedTomato2", "Base.TinnedSoup" }, "medical" },
    agua          = { "litros de agua limpia", "litres of clean water", { "Base.WaterBottle" }, "food", agua = true },
    vendas        = { "vendas", "bandages", { "Base.Bandage", "Base.AlcoholBandage" }, "food" },
    medicinas     = { "medicinas (antibióticos o pastillas)", "medicine (antibiotics or pills)", { "Base.Antibiotics",
        "Base.Pills", "Base.PillsBeta", "Base.PillsVitamins", "Base.PillsAntiDep" }, "ammo" },
    desinfectante = { "desinfectante o toallitas con alcohol", "disinfectant or alcohol wipes", { "Base.Disinfectant",
        "Base.AlcoholWipes" }, "food" },
    alcohol       = { "botellas de alcohol", "bottles of booze", { "Base.WhiskeyFull", "Base.Wine", "Base.Wine2",
        "Base.BeerCan", "Base.BeerBottle", "Base.Vodka", "Base.Rum", "Base.Gin", "Base.Brandy", "Base.Tequila" }, "trade" },
    municion      = { "balas o cartuchos", "bullets or shells", { "Base.Bullets9mm", "Base.Bullets9mmBox", "Base.ShotgunShells",
        "Base.ShotgunShellsBox", "Base.Bullets45", "Base.Bullets45Box", "Base.Bullets38", "Base.Bullets38Box" }, "medical" },
    pilas         = { "pilas", "batteries", { "Base.Battery" }, "food" },
    tablas        = { "tablas", "planks", { "Base.Plank" }, "food" },
    clavos        = { "clavos (o cajas de clavos)", "nails (or nail boxes)", { "Base.Nails", "Base.NailsBox" }, "food" },
    herramientas  = { "herramientas (martillo, destornillador, sierra o llave)", "tools (hammer, screwdriver, saw or wrench)",
        { "Base.Hammer", "Base.Screwdriver", "Base.Saw", "Base.Wrench", "Base.Crowbar", "Base.PipeWrench" }, "ammo" },
    trapos        = { "trapos o sábanas limpias", "clean rags or sheets", { "Base.RippedSheets", "Base.Sheet" }, "food" },
    dulces        = { "dulces, chocolate o papas fritas", "sweets, chocolate or crisps", { "Base.Chocolate", "Base.Crisps",
        "Base.Crisps2", "Base.Crisps3", "Base.Crisps4", "Base.CandyPackage", "Base.Cookies", "Base.Lollipop" }, "trade" },
    fuego         = { "fósforos o encendedores", "matches or lighters", { "Base.Matches", "Base.Lighter",
        "Base.LighterDisposable" }, "food" },
    cafe          = { "café o té", "coffee or tea", { "Base.Coffee2", "Base.Teabag2", "Base.CoffeeBeans" }, "food" },
    leer          = { "libros o revistas", "books or magazines", { "Base.Book", "Base.Magazine", "Base.ComicBook",
        "Base.Newspaper" }, "food" },
}

-- Tareas del mod base que te pueden dar (todas con su lugar en el mapa)
M.BASE = {
    despejar_casa  = { "clear_house", "despejar de zombies una casa cercana" },
    explorar       = { "scout_road", "explorar un camino y contar qué hay" },
    revisar_vecino = { "check_neighbor", "ir a ver cómo está un vecino" },
    mirador        = { "check_lookout", "subir a revisar un viejo mirador" },
    recuperar_caja = { "recover_crate", "recuperar una caja perdida en el camino" },
    alarma         = { "silence_alarm", "apagar una alarma que está atrayendo zombies" },
}

M.RECOMPENSAS = { comida = "food", medicinas = "medical", municion = "ammo", herramientas = "tools",
    intercambio = "trade", construccion = "build" }

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function es()
    return not VozGeminiTexto or VozGeminiTexto.idioma() == "es"
end

local function nombreNPC(npc)
    return npc.nombre or seguro(ProjectALife.Speech.nameOf, npc.shell, npc.record) or "alguien"
end

local function nombreObjeto(tipo)
    local n = seguro(getItemNameFromFullType, tipo)
    if type(n) == "string" and n ~= "" then return n end
    return (string.gsub(tipo, "^Base%.", ""))
end

local function existe(tipo)
    return seguro(function() return getScriptManager():FindItem(tipo) end) ~= nil
end

-- El tablero de A-Life (si el servidor de tareas no está, no hay misiones)
local function tablero()
    local B, D, R = ProjectALife and ProjectALife.TaskBoard, ProjectALife and ProjectALife.TaskBoardData,
        ProjectALife and ProjectALife.TaskBoardRules
    if not B or not D or not R or type(B.on) ~= "function" or not seguro(B.on) then return nil end
    return B, D, R, B.world
end

------------------------------------------------------------------------
-- Nuestras misiones de "traer" se guardan en la partida (para el diario y al volver a cargar)
------------------------------------------------------------------------
local function guardadas()
    local md = seguro(ModData.getOrCreate, "VozGeminiMisiones")
    if type(md) ~= "table" then return nil end
    md.defs = type(md.defs) == "table" and md.defs or {}
    md.orden = type(md.orden) == "table" and md.orden or {}
    md.siguiente = tonumber(md.siguiente) or 1
    return md
end

function M.registrar()
    local _, D = tablero()
    local md = guardadas()
    if not D or not md then return false end
    for id, def in pairs(md.defs) do
        if D.byId[id] == nil then D.byId[id] = def end
    end
    return true
end

local function guardarDef(def)
    local md = guardadas()
    local _, D = tablero()
    if not md or not D then return false end
    md.defs[def.id] = def
    table.insert(md.orden, def.id)
    -- Olvidamos las más viejas (pero nunca la que está activa)
    while #md.orden > M.AJUSTES.guardarDefs do
        local vieja = table.remove(md.orden, 1)
        md.defs[vieja] = nil
    end
    D.byId[def.id] = def
    return true
end

------------------------------------------------------------------------
-- Dar una misión
------------------------------------------------------------------------
local function defTraer(npc, que, cantidad, recompensa)
    local cosa = M.COSAS[que]
    if not cosa then return nil, "no_se_que" end
    local tipos = {}
    for _, t in ipairs(cosa[3]) do if existe(t) then table.insert(tipos, t) end end
    if #tipos == 0 then return nil, "no_existe" end
    local md = guardadas()
    if not md then return nil, "sin_datos" end
    local id = "vg_" .. tostring(md.siguiente)
    md.siguiente = md.siguiente + 1
    local nombre = nombreNPC(npc)
    local item = { t = tipos, n = cantidad }
    if cosa.agua then item.filled, item.water = true, true end
    local queTexto = es() and cosa[1] or cosa[2]
    local def = {
        id = id, vozgemini = true, glyph = "supply", family = "scavenge", giver = { "civ", "work", "law", "mil", "rescue", "out" },
        repMin = 0, hours = M.AJUSTES.horas, reward = M.RECOMPENSAS[recompensa or ""] or cosa[4] or "food",
        report = es() and "Aquí tienes lo que pediste" or "Here's what you asked for",
        title = es() and (cantidad .. " " .. queTexto .. " para " .. nombre) or (cantidad .. " " .. queTexto .. " for " .. nombre),
        summary = es() and (nombre .. " te pidió " .. cantidad .. " " .. queTexto .. ". Consíguelos y llévaselos.")
            or (nombre .. " asked you for " .. cantidad .. " " .. queTexto .. ". Find them and bring them back."),
        paths = {
            soft = { rep = 1, mult = 1.0, turn = { item },
                steps = { { k = "fetch", items = { item }, label = es() and ("Consigue " .. cantidad .. " " .. queTexto)
                    or ("Find " .. cantidad .. " " .. queTexto) } } },
        },
    }
    return def, nil, queTexto
end

local function textoRecompensa(job)
    local partes = {}
    for _, r in ipairs(job.reward or {}) do
        table.insert(partes, tostring(r[2] or 1) .. " " .. nombreObjeto(tostring(r[1])))
    end
    return table.concat(partes, ", ")
end

-- Gemini decidió darle una misión a la persona (ella la pidió, o le pidió un favor y aceptó)
function M.dar(npc, player, tipo, que, cantidad, recompensa)
    local B, D, R, W = tablero()
    if not B then return "no_disponible", "(Ahora no tienes ninguna tarea que dar. Dilo a tu manera.)" end
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    local nombre = nombreNPC(npc)
    if VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player) then
        return "hostil", "(Es tu enemiga: no le encargas nada.)"
    end
    local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
    if opinion < M.AJUSTES.opinionMin then
        return "no_confia", "(No le confiarías ni un recado: no le das ninguna tarea. Díselo a tu manera.)"
    end
    local entry = seguro(B.entry, player)
    if not entry then return "no_disponible", "(Ahora no tienes ninguna tarea que dar.)" end
    if type(entry.job) == "table" then
        local actual = D.byId[entry.job.id]
        local titulo = actual and actual.title or entry.job.id
        if entry.job.giver == npc.uid then
            return "ya_tiene", "(Ya le diste una tarea: " .. titulo .. ". Pregúntale cómo va, no le des otra.)"
        end
        return "ocupada", "(Ya está haciendo una tarea para otra persona: " .. titulo .. ". Dile que vuelva cuando la termine.)"
    end
    entry.offer = nil

    -- Armamos la definición: una de "traer" a la medida, o una del mod base
    tipo = tostring(tipo or "traer")
    local def, style, porQue, queTexto
    if tipo == "traer" or tipo == "" then
        cantidad = math.max(1, math.min(M.AJUSTES.maxCantidad, math.floor(tonumber(cantidad) or 2)))
        def, porQue, queTexto = defTraer(npc, tostring(que or ""), cantidad, recompensa)
        if not def then
            return "no_se_puede", "(Eso no se puede pedir así. Pide otra cosa concreta: " .. M.listaCosas() .. ".)"
        end
        style = "soft"
    else
        local base = M.BASE[tipo]
        def = base and D.byId[base[1]] or nil
        if not def then return "no_se_puede", "(Esa tarea no existe. Elige otra.)" end
        style = def.paths.soft and "soft" or seguro(R.styleList, def)[1]
    end

    local hours = W.hours()
    local anchor = W.pos(npc.shell) or W.pos(player)
    local job = def and anchor and seguro(R.build, def, style, { seedKey = npc.uid .. ":" .. math.floor(hours), anchor = anchor,
        hours = hours, giverUid = npc.uid, group = seguro(B.groupKey, record), faction = record and record.factionId, world = W })
    if not job then
        return "sin_lugar", "(No se te ocurre ningún lugar cerca para esa tarea. Ofrece otra cosa, por ejemplo que te traiga algo.)"
    end
    if def.vozgemini then guardarDef(def) end

    -- La registramos igual que A-Life cuando aceptas una tarea del tablero
    local path = def.paths[style]
    if path.carry ~= nil then seguro(W.give, player, path.carry) end
    job.giverPos = W.pos(npc.shell)
    entry.job, entry.offer = job, nil
    seguro(W.keepGiver, npc.uid, player, job.untilHours)
    seguro(B.markLive, player)
    B.metrics.accepted = (B.metrics.accepted or 0) + 1
    seguro(B.touch)
    seguro(B.toast, player, "new", def.title, seguro(B.stepText, job, def, 1, W.pos(player)) or "")
    seguro(W.sync, player)

    local premio = textoRecompensa(job)
    local que = def.vozgemini and (job.prog and def.paths.soft.steps[1].label) or (M.BASE[tipo] and M.BASE[tipo][2])
    if VozGeminiMemoria then
        seguro(VozGeminiMemoria.recordar, npc.uid, "Le encargué una tarea: " .. tostring(def.title) .. ".")
    end
    print("[VozGemini] " .. nombre .. " te dio una mision: " .. tostring(def.title) .. " (" .. def.id .. ")"
        .. (premio ~= "" and (", recompensa: " .. premio) or ""))
    return "dada", "(Le diste la tarea: " .. tostring(que or def.title) .. ". Ya quedó anotada en su diario de tareas"
        .. (def.vozgemini and "" or ", con el lugar marcado en su mapa") .. "." .. (premio ~= "" and (" A cambio le darás: "
        .. premio .. ".") or "") .. " Explícasela con tus palabras: qué necesitas y por qué, y qué le darás.)"
end

------------------------------------------------------------------------
-- Entregar, abandonar, ver cómo va
------------------------------------------------------------------------
local function tuMision(npc, player)
    local B, D, R, W = tablero()
    if not B then return nil end
    local entry = seguro(B.entry, player)
    local job = entry and entry.job
    if type(job) ~= "table" then return nil, nil, nil, "ninguna" end
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    local def = D.byId[job.id]
    if not def then return nil, nil, nil, "ninguna" end
    if not (record and seguro(B.holder, job, record)) then return entry, job, def, "de_otro" end
    return entry, job, def, nil
end

function M.entregar(npc, player)
    local B, D, R, W = tablero()
    if not B then return "no_disponible", "(No le diste ninguna tarea.)" end
    local entry, job, def, problema = tuMision(npc, player)
    if problema == "ninguna" then return "ninguna", "(No le diste ninguna tarea a esta persona.)" end
    if problema == "de_otro" then
        return "de_otro", "(Esa tarea no es tuya: " .. tostring(def.title) .. ". Que se la entregue a quien se la dio.)"
    end
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    -- Que el tablero revise ya si cumplió (por ejemplo, si ya tiene las cosas en el inventario)
    if job.state == "active" then seguro(B.step, player, entry, job, W.hours()) end
    if entry.job ~= job then return "fallo", "(Esa tarea ya no corre: se venció o se perdió.)" end
    if job.state ~= "ready" then
        local paso = seguro(B.stepText, job, def, job.stage, W.pos(player)) or ""
        return "falta", "(Todavía no la termina. Le falta: " .. paso .. ". Díselo, sin enojarte salvo que seas así.)"
    end
    local listo, tomados
    if W.rowOn("quest_reward_on_complete") then
        listo, tomados = R.handIn(job, def, W, player)
        if not listo then
            if (tonumber(tomados) or 0) > 0 then
                seguro(B.toast, player, "updated", def.title, es() and "Entregaste una parte" or "Handed in part of it")
                seguro(B.touch)
                seguro(W.sync, player)
                return "parcial", "(Te entregó una parte, pero le falta. Recíbela y dile que traiga el resto.)"
            end
            return "falta", "(No trae lo que pediste. Díselo.)"
        end
    else
        listo = R.report(job, def, W, player)
        if not listo then return "falta", "(No trae lo que pediste. Díselo.)" end
    end
    local premio = textoRecompensa(job)
    seguro(B.reward, player, entry, job, def, record)
    if VozGeminiMemoria then
        seguro(VozGeminiMemoria.recordar, npc.uid, "Cumplió la tarea que le di: " .. tostring(def.title) .. ".")
    end
    print("[VozGemini] Mision cumplida para " .. nombreNPC(npc) .. ": " .. tostring(def.title))
    return "cumplida", "(¡Cumplió la tarea! Recibes lo que pediste y le das su recompensa" .. (premio ~= "" and (": "
        .. premio) or "") .. ". Agradéceselo según tu carácter; ahora confías más en ella.)"
end

function M.abandonar(npc, player)
    local B = tablero()
    if not B then return "ninguna", "(No le diste ninguna tarea.)" end
    local entry, job, def, problema = tuMision(npc, player)
    if problema then return problema, "(No tiene ninguna tarea tuya.)" end
    seguro(B.fail, player, entry, job, "abandoned")
    if VozGeminiMemoria then
        seguro(VozGeminiMemoria.recordar, npc.uid, "Abandonó la tarea que le di: " .. tostring(def.title) .. ".")
    end
    return "abandonada", "(Abandonó la tarea que le diste. Reacciona según tu carácter: decepción, enojo o que no importa.)"
end

function M.estado(npc, player)
    local B, D, R, W = tablero()
    if not B then return "ninguna", "(No hay tareas.)" end
    local entry, job, def, problema = tuMision(npc, player)
    if problema == "ninguna" then return "ninguna", "(No le diste ninguna tarea.)" end
    if problema == "de_otro" then return "de_otro", "(Está haciendo una tarea para otra persona: " .. tostring(def.title) .. ".)" end
    if job.state == "active" then seguro(B.step, player, entry, job, W.hours()) end
    if job.state == "ready" then return "lista", "(Ya la terminó: que te la entregue.)" end
    local paso = seguro(B.stepText, job, def, job.stage, W.pos(player)) or ""
    local quedan = math.max(1, math.ceil((job.untilHours or 0) - W.hours()))
    return "en_curso", "(Tu tarea: " .. tostring(def.title) .. ". Le falta: " .. paso .. ". Le quedan unas " .. quedan .. " horas.)"
end

function M.ejecutar(npc, player, accion, tipo, que, cantidad, recompensa)
    accion = tostring(accion or "dar")
    if accion == "entregar" then return M.entregar(npc, player) end
    if accion == "abandonar" then return M.abandonar(npc, player) end
    if accion == "estado" then return M.estado(npc, player) end
    return M.dar(npc, player, tipo, que, cantidad, recompensa)
end

------------------------------------------------------------------------
-- Para las instrucciones de Gemini
------------------------------------------------------------------------
function M.listaCosas()
    local claves = {}
    for clave in pairs(M.COSAS) do table.insert(claves, clave) end
    table.sort(claves)
    return table.concat(claves, ", ")
end

function M.contexto(npc, player)
    local B, D, R, W = tablero()
    if not B then return nil end
    local entry, job, def, problema = tuMision(npc, player)
    if problema == nil and job then
        local como = job.state == "ready" and "ya la terminó y te la tiene que entregar"
            or ("aún no la termina; le falta: " .. tostring(seguro(B.stepText, job, def, job.stage, W.pos(player)) or ""))
        return "Le encargaste una tarea a esta persona: " .. tostring(def.title) .. " (" .. como .. ")."
            .. " Si te trae lo pedido o dice que ya lo hizo, llama a mision con accion 'entregar'."
    end
    if problema == "de_otro" and def then
        return "La persona está haciendo una tarea para otro sobreviviente: " .. tostring(def.title) .. "."
    end
    return "Si la persona te pide trabajo o una tarea, o tú le pides un favor y acepta, puedes encargarle una"
        .. " (llama a mision con accion 'dar'): traer algo que necesites de verdad (que_traer: " .. M.listaCosas()
        .. ") o una tarea (tipo: despejar_casa, explorar, revisar_vecino, mirador, recuperar_caja, alarma)."
end

-- ¿La persona ya tiene una tarea? (para que no le pidan favores encima)
function M.tieneMision(player)
    local B = tablero()
    local entry = B and seguro(B.peek, player)
    return entry ~= nil and type(entry.job) == "table"
end

------------------------------------------------------------------------
-- Intención: ¿lo que dijo la persona es pedir trabajo, aceptar un favor o entregar algo?
-- No hay "palabra mágica": esto es solo una red de seguridad por si Gemini respondió sin
-- anotar la misión (Gemini entiende cualquier forma de decirlo; aquí cubrimos las comunes).
------------------------------------------------------------------------
local TILDES = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n",
    ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ñ"] = "n", ["¿"] = " ", ["¡"] = " " }

function M.normalizar(texto)
    local t = tostring(texto or "")
    for con, sin in pairs(TILDES) do t = string.gsub(t, con, sin) end
    t = string.lower(t)
    t = string.gsub(t, "[%p]", " ")
    return " " .. string.gsub(t, "%s+", " ") .. " "
end

local function contiene(t, lista)
    for _, frase in ipairs(lista) do
        if string.find(t, " " .. frase .. " ", 1, true) then return frase end
    end
    return nil
end

-- Pedir trabajo / ofrecer ayuda (español de varios países + inglés)
M.PEDIR = {
    "mision", "misiones", "tarea", "tareas", "encargo", "encargos", "mandado", "mandados",
    "tienes trabajo", "tienen trabajo", "hay trabajo", "algun trabajo", "un trabajo", "busco trabajo", "necesito trabajo",
    "dame trabajo", "trabajo para mi", "un trabajito", "algun trabajito", "tienes algo para mi", "algo para mi",
    "pega", "peguita", "chamba", "chambita", "laburo", "curro", "changa", "camello", "jale",
    "algo que hacer", "algo para hacer", "algo que pueda hacer", "algo en que ayudar", "algo en que te ayude",
    "en que te ayudo", "en que te puedo ayudar", "en que puedo ayudar", "en que les ayudo", "en que les puedo ayudar",
    "te puedo ayudar", "les puedo ayudar", "puedo ayudarte", "puedo ayudarles", "puedo ayudar", "quieres que te ayude",
    "necesitas ayuda", "necesitan ayuda", "necesitas una mano", "necesitan una mano", "te echo una mano",
    "necesitas algo", "necesitan algo", "te hace falta algo", "les hace falta algo", "te falta algo", "les falta algo",
    "te consigo algo", "les consigo algo", "te traigo algo", "les traigo algo", "quieres que te traiga",
    "quieres que te consiga", "te hago un favor", "necesitas un favor", "algun favor", "algun encargo",
    "como me gano", "como puedo ganarme", "como te ayudo", "como les ayudo",
    "quest", "quests", "mission", "missions", "a job", "any job", "any jobs", "got a job", "a task", "any task",
    "any tasks", "errand", "errands", "any work", "anything for me",
    "need help", "need a hand", "need anything", "can i help", "how can i help", "anything i can do",
    "help you with", "lend a hand", "got work", "got any work",
}
-- Aceptar (después de que te pidió un favor)
M.ACEPTAR = {
    "si", "sip", "dale", "ok", "okey", "oka", "bueno", "claro", "de acuerdo", "cuenta conmigo", "lo hago", "yo lo hago",
    "yo me encargo", "trato hecho", "va", "vale", "ya po", "ya", "acepto", "por supuesto", "obvio", "hecho", "listo",
    "sure", "yes", "yeah", "deal", "okay", "i will", "i ll do it", "on it", "fine", "no problem", "count me in",
}
-- Entregar lo pedido
M.ENTREGAR = {
    "aqui tienes", "aqui tiene", "aqui esta", "aqui estan", "toma", "tome", "te traje", "les traje", "traje",
    "lo traje", "los traje", "las traje", "ya lo tengo", "ya los tengo", "ya las tengo", "lo consegui", "los consegui",
    "las consegui", "consegui", "listo", "cumpli", "termine", "ya termine", "hecho", "ya esta", "mision cumplida",
    "tarea cumplida", "encargo cumplido", "lo que me pediste", "lo que pediste", "tu encargo", "tus cosas",
    "here you go", "here it is", "here they are", "brought", "got it", "got them", "done", "finished", "all done",
    "mission complete", "job done", "what you asked",
}
-- ¿La respuesta del NPC encarga algo? ¿o dice que no tiene nada?
M.ENCARGA = {
    "trae", "traeme", "traigas", "traigan", "traerme", "consigue", "consigueme", "consigas", "conseguirme", "busca",
    "buscame", "busques", "necesito", "necesitamos", "nos falta", "me falta", "hace falta", "nos hace falta", "revisa",
    "revises", "despeja", "despejes", "limpia", "limpies", "ve a", "anda a", "vayas", "apaga", "recupera",
    "bring", "get me", "find", "need", "fetch", "clear", "check", "go to", "look for",
}
M.NIEGA = {
    "no tengo nada", "nada por ahora", "no necesito nada", "no hay nada", "nada que hacer", "no tengo trabajo",
    "no tengo tareas", "nothing", "no work", "not right now", "nothing for you",
}

-- tipo: "pedir" | "aceptar" | "entregar" | nil
function M.intencion(dijo, pidioFavor, tieneMisionSuya)
    local t = M.normalizar(dijo)
    if tieneMisionSuya and contiene(t, M.ENTREGAR) then return "entregar" end
    if contiene(t, M.PEDIR) then return "pedir" end
    if pidioFavor and contiene(t, M.ACEPTAR) then return "aceptar" end
    return nil
end

function M.respuestaEncarga(respuesta)
    local t = M.normalizar(respuesta)
    if contiene(t, M.NIEGA) then return false end
    return contiene(t, M.ENCARGA) ~= nil
end

-- ¿La persona tiene una misión de este NPC?
function M.misionDe(npc, player)
    local _, job, _, problema = tuMision(npc, player)
    return job ~= nil and problema == nil
end

-- Después de que el NPC respondió: si la persona pidió trabajo (o aceptó un favor, o entregó algo)
-- y Gemini NO usó la herramienta, devuelve el mensaje para darle una segunda oportunidad.
function M.revisar(npc, player, dijo, respuesta, usoMision, pidioFavor)
    if usoMision or not npc or not player then return nil end
    local suya = M.misionDe(npc, player)
    local tipo = M.intencion(dijo, pidioFavor, suya)
    if not tipo then return nil end
    if tipo == "entregar" then
        return tipo, "Hace un momento la persona te dijo: \"" .. tostring(dijo) .. "\". Te está entregando (o"
            .. " diciendo que cumplió) la tarea que le diste. Llama AHORA a mision con accion 'entregar' y reacciona"
            .. " en UNA frase corta según el resultado (no repitas lo que ya dijiste)."
    end
    if M.tieneMision(player) then return nil end
    if not M.respuestaEncarga(respuesta) then return nil end
    return tipo, "Hace un momento la persona te dijo: \"" .. tostring(dijo) .. "\", y tú le respondiste: \""
        .. tostring(respuesta) .. "\". Si en esa respuesta le encargaste algo concreto (o"
        .. " aceptó tu favor), no quedó anotado: llama AHORA a mision (accion 'dar') con exactamente eso (qué y"
        .. " cuántos, o qué tarea) y confírmalo en UNA frase muy corta, sin repetir la explicación (por ejemplo:"
        .. " \"Anótalo, te espero aquí.\"). Si no le encargaste nada, no llames a nada y di solo \"Bueno.\"."
end

------------------------------------------------------------------------
-- Al cargar la partida: volvemos a registrar nuestras misiones en el tablero,
-- antes de que A-Life las revise (si no, las daría por perdidas)
------------------------------------------------------------------------
local function instalar()
    local B = tablero()
    if not B then return false end
    M.registrar()
    if B.VozGeminiMisiones then return true end
    local paso = B.step
    B.step = function(player, entry, job, hours)
        if type(job) == "table" and type(job.id) == "string" and string.sub(job.id, 1, 3) == "vg_"
                and ProjectALife.TaskBoardData.byId[job.id] == nil then
            M.registrar()
        end
        return paso(player, entry, job, hours)
    end
    B.VozGeminiMisiones = true
    print("[VozGemini] Misiones instaladas: los NPC pueden darte tareas (tablero de A-Life).")
    return true
end

local function intentar()
    if instalar() then Events.OnTick.Remove(intentar) end
end
Events.OnTick.Add(intentar)
if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() pcall(M.registrar) end) end
