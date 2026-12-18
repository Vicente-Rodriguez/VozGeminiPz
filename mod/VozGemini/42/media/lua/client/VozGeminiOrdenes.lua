-- Órdenes: le puedes decir a un NPC (o a su grupo) "quédate aquí", "no vayas por ahí",
-- "yo me encargo de este zombie", "retrocede", "ven acá", "sígueme" o "ya puedes seguir".
-- Gemini entiende lo que le pides; el JUEGO decide si te hace caso, según la confianza
-- que te tiene: un consejo por su propia seguridad lo aceptan con poca confianza; que les
-- mandes a hacer cosas, solo si te conocen bien (o si son tus compañeros).
-- Para cumplirlas usamos las órdenes de A-Life (quedarse en un punto, seguirte), y mientras
-- dure la orden no salen a pelear contra zombies que no estén encima de ellos.
VozGeminiOrdenes = {}
local O = VozGeminiOrdenes

O.AJUSTES = {
    defensa      = 1.6,   -- un zombie más cerca que esto: se defiende igual (no se deja morder)
    radioGrupo   = 15,    -- "quédense todos": a los compañeros a esta distancia
    retroceso    = 7,     -- casillas que retrocede, alejándose de los zombies
}

-- Cada orden: cuánto dura, si es un consejo por su seguridad o un mandato, y qué hace
O.ORDENES = {
    quedate_aqui    = { ms = 60000,  tipo = "mandato", noPelear = true, que = "quedarte donde estás" },
    no_vayas        = { ms = 45000,  tipo = "consejo", noPelear = true, que = "evitar ir hacia allá" },
    yo_me_encargo   = { ms = 25000,  tipo = "consejo", noPelear = true, que = "dejarle los zombies a la persona" },
    retrocede       = { ms = 40000,  tipo = "consejo", noPelear = true, que = "retroceder, lejos del peligro" },
    ven_aca         = { ms = 40000,  tipo = "mandato", noPelear = false, que = "ir donde está la persona" },
    sigueme         = { ms = 180000, tipo = "mandato", noPelear = false, que = "seguir a la persona" },
    ayudame         = { ms = 120000, tipo = "ayuda",   noPelear = false, defender = true,
        que = "ir donde está la persona y pelear a su lado contra los zombies (cubrirla)" },
    puedes_seguir   = { ms = 0,      tipo = "libre",   que = "volver a lo tuyo" },
}

-- Confianza mínima (opinión de A-Life) para hacer caso
O.CONFIANZA = { consejo = 10, consejoConPeligro = 0, mandato = 30, sigueme = 40,
    ayuda = 15,             -- arriesgarse por ti peleando
    ayudaEnApuros = 5 }     -- ...menos si te están atacando de verdad (cualquiera con corazón ayuda)

local activas = {} -- uid -> { orden, hastaMs, noPelear, registro de A-Life }

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function dist(a, b)
    return math.sqrt((a:getX() - b:getX()) ^ 2 + (a:getY() - b:getY()) ^ 2)
end

local function D() return ProjectALife and ProjectALife.DecisionLoop end

-- Guarda TODOS los valores que devuelve una función (aunque alguno sea nil)
local function empacar(...)
    return { n = select("#", ...), ... }
end

-- Le pasa la orden a A-Life (silenciosa: la voz la pone Gemini)
local function darOrden(uid, record, orden)
    local d = D()
    if not d or type(d.setOrder) ~= "function" then return false end
    local ok, acepto = pcall(d.setOrder, uid, record.generation, orden)
    if ok and acepto == true then
        return d.orders and d.orders[uid] or true
    end
    return false
end

local function quitar(uid)
    local a = activas[uid]
    activas[uid] = nil
    if not a then return end
    pcall(function()
        local d = D()
        -- Solo borramos la orden si sigue siendo la nuestra (no la de otro sistema)
        if d and type(d.orders) == "table" and d.orders[uid] == a.registro then d.orders[uid] = nil end
    end)
end

-- ¿Cuánta confianza hace falta? Más si te tiene rabia acumulada
local function confianzaNecesaria(def, clave, hayZombies, uid, enApuros)
    local base
    if def.tipo == "consejo" then
        base = hayZombies and O.CONFIANZA.consejoConPeligro or O.CONFIANZA.consejo
    elseif def.tipo == "ayuda" then
        base = enApuros and O.CONFIANZA.ayudaEnApuros or O.CONFIANZA.ayuda
    else
        base = clave == "sigueme" and O.CONFIANZA.sigueme or O.CONFIANZA.mandato
    end
    local tension = VozGeminiConsecuencias and seguro(VozGeminiConsecuencias.tension, uid) or 0
    return base + (tension or 0) * 10
end

-- Aplica la orden a UN NPC. Devuelve "obedece" | "no_confia" | "hostil" | "no_puede", y el motivo
local function aplicar(npc, player, clave)
    local def = O.ORDENES[clave]
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    if not record then return "no_puede", "sin registro" end
    if def.tipo == "libre" then
        quitar(npc.uid)
        return "obedece", "libre"
    end
    if VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, { uid = npc.uid, shell = npc.shell, record = record }, player) then
        return "hostil", "es hostil"
    end
    local companero = type(record.memory) == "table" and record.memory.companion ~= nil
    local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
    local hayZombies = VozGeminiSituacion and (seguro(VozGeminiSituacion.zombies, npc.shell) or 0) > 0
    -- ¿La persona está en apuros? (zombies encima de ella)
    local enApuros = VozGeminiSituacion and (seguro(VozGeminiSituacion.zombies, player) or 0) > 0
    local necesita = confianzaNecesaria(def, clave, hayZombies, npc.uid, enApuros)
    if not companero and opinion < necesita then
        return "no_confia", "opinion " .. opinion .. " < " .. necesita
    end

    local ahora = getTimestampMs()
    local hasta = ahora + def.ms
    local z = math.floor(npc.shell:getZ())
    local orden
    if clave == "sigueme" or clave == "ayudame" then
        orden = { kind = "follow", player = player, untilMs = hasta, quiet = true, source = "player" }
    elseif clave == "ven_aca" then
        orden = { kind = "hold", anchor = { x = player:getX(), y = player:getY(), z = z }, untilMs = hasta,
            quiet = true, source = "player" }
    elseif clave == "retrocede" then
        -- Lejos de los zombies que tiene cerca; si no ve ninguno, hacia donde estás tú
        local cx, cy
        if VozGeminiSituacion then
            local ok, cuantos, _, x, y = pcall(VozGeminiSituacion.zombies, npc.shell)
            if ok and (cuantos or 0) > 0 then cx, cy = x, y end
        end
        local dx, dy
        if cx then dx, dy = npc.shell:getX() - cx, npc.shell:getY() - cy
        else dx, dy = player:getX() - npc.shell:getX(), player:getY() - npc.shell:getY() end
        local largo = math.sqrt(dx * dx + dy * dy)
        if largo < 0.1 then dx, dy, largo = 1, 0, 1 end
        orden = { kind = "hold", anchor = { x = npc.shell:getX() + dx / largo * O.AJUSTES.retroceso,
            y = npc.shell:getY() + dy / largo * O.AJUSTES.retroceso, z = z }, untilMs = hasta, quiet = true, source = "player" }
    else
        -- quedate_aqui, no_vayas, yo_me_encargo: se queda donde está
        orden = { kind = "hold", anchor = { x = npc.shell:getX(), y = npc.shell:getY(), z = z }, untilMs = hasta,
            quiet = true, source = "player" }
    end
    local registro = darOrden(npc.uid, record, orden)
    if not registro then return "no_puede", "A-Life no acepto la orden" end
    activas[npc.uid] = { orden = clave, hastaMs = hasta, noPelear = def.noPelear == true, defender = def.defender == true,
        registro = registro }
    return "obedece", (companero and "companero" or ("opinion " .. opinion))
end

local function nombreDe(npc)
    return npc.nombre or seguro(ProjectALife.Speech.nameOf, npc.shell, npc.record) or tostring(npc.uid)
end

-- Gemini entendió que le diste una orden. El juego decide si te hace caso (y su grupo, si es para todos)
function O.ordenar(npc, player, clave, aTodos)
    clave = tostring(clave or "")
    local def = O.ORDENES[clave]
    if not npc or not player or not def then return "sin_efecto", "" end
    local resultado, motivo = aplicar(npc, player, clave)
    print("[VozGemini] Orden '" .. clave .. "' a " .. nombreDe(npc) .. ": " .. resultado .. " (" .. tostring(motivo) .. ")")

    -- "Quédense todos aquí": cada compañero decide por su cuenta, según lo que piensa de ti
    local siguen, noSiguen = {}, {}
    if aTodos == true or aTodos == "true" then
        local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
        for _, m in ipairs(VozGeminiGrupo and seguro(VozGeminiGrupo.miembros, record) or {}) do
            local shell = seguro(ProjectALife.Speech.findShell, m.uid)
            if shell and seguro(shell.isDead, shell) ~= true and dist(shell, npc.shell) <= O.AJUSTES.radioGrupo then
                local otro = { uid = m.uid, shell = shell, record = m }
                local r = aplicar(otro, player, clave)
                local nombre = nombreDe(otro)
                print("[VozGemini]   ... " .. nombre .. ": " .. r)
                table.insert(r == "obedece" and siguen or noSiguen, nombre)
            end
        end
    end

    local grupo = ""
    if #siguen > 0 then grupo = grupo .. " Tu gente también lo hace: " .. table.concat(siguen, ", ") .. "." end
    if #noSiguen > 0 then
        grupo = grupo .. " Pero " .. table.concat(noSiguen, ", ") .. (#noSiguen == 1 and " no le hace caso." or " no le hacen caso.")
    end

    if resultado == "obedece" then
        if def.tipo == "libre" then
            return "obedece", "(Le haces caso: vuelves a lo tuyo." .. grupo .. ")"
        end
        return "obedece", "(Le haces caso: vas a " .. def.que .. " por un rato." .. grupo
            .. " Díselo corto, con tu carácter.)"
    elseif resultado == "hostil" then
        return "hostil", "(Es tu enemiga: no recibes órdenes de ella. Díselo.)"
    elseif resultado == "no_confia" and def.tipo == "ayuda" then
        return "no_confia", "(NO vas a arriesgar tu vida por ella: no la conoces lo suficiente. Díselo a tu manera"
            .. " (o dile que se las arregle sola).)" .. grupo
    elseif resultado == "no_confia" then
        local linea = def.tipo == "consejo"
            and "(NO le haces caso: no la conoces lo suficiente como para fiarte de su consejo. Hazlo a tu manera"
                .. " y díselo, desconfiado.)"
            or "(NO le haces caso: no confías tanto en ella como para recibir órdenes suyas. Díselo a tu manera;"
                .. " quizá con más confianza, otro día.)"
        return "no_confia", linea .. grupo
    end
    return "no_puede", "(Ahora no puedes hacerlo. Díselo corto.)" .. grupo
end

-- Para las instrucciones de Gemini: ¿estás cumpliendo algo que te pidió?
function O.contexto(npc)
    local a = activas[npc.uid]
    if not a then return nil end
    local quedan = math.floor((a.hastaMs - getTimestampMs()) / 1000)
    if quedan <= 0 then return nil end
    return "Ahora mismo estás haciendo lo que te pidió la persona: " .. O.ORDENES[a.orden].que
        .. " (por unos " .. quedan .. " segundos más)."
end

-- ¿Este NPC te está ayudando a pelear? (para el valor ante hordas: cuentas como aliado)
function O.ayudando(uid)
    local a = activas[uid]
    return a ~= nil and a.defender == true and getTimestampMs() < a.hastaMs
end

function O.activa(uid)
    local a = activas[uid]
    return a and a.orden or nil
end

------------------------------------------------------------------------
-- Mientras dura la orden, no sale a pelear contra zombies (salvo que esté encima)
------------------------------------------------------------------------
local function instalar()
    local d = D()
    if not d or type(d.engagement) ~= "function" then return false end
    if d.VozGeminiOrdenes then return true end
    local original = d.engagement
    -- OJO: A-Life devuelve DOS cosas (la decisión y sus "facts"): siempre devolvemos todo lo que devuelve,
    -- cambiando solo la decisión. Si se pierden los facts, A-Life se cae (attempted index: mission of null).
    d.engagement = function(actor, shell, threat, threatKind, state, now)
        local r = empacar(original(actor, shell, threat, threatKind, state, now))
        local a = actor and activas[actor.uid]
        if a and threatKind == "zombie" and threat ~= nil and getTimestampMs() < a.hastaMs then
            if a.noPelear then
                -- No sale a pelear (salvo que el zombie esté encima)
                local ok, lejos = pcall(function() return dist(shell, threat) > O.AJUSTES.defensa end)
                if ok and lejos then r[1] = "bypass" end
            elseif a.defender and (r[1] == "watch" or r[1] == "bypass") then
                -- Le pediste ayuda: pelea en vez de mirar o esquivar (como un compañero de A-Life)
                r[1] = "defend"
            end
        end
        return unpack(r, 1, r.n)
    end
    d.VozGeminiOrdenes = true
    print("[VozGemini] Ordenes instaladas: los NPC te hacen caso segun su confianza.")
    return true
end

local function intentar()
    if instalar() then Events.OnTick.Remove(intentar) end
end
Events.OnTick.Add(intentar)

-- Las órdenes vencidas se borran (para que vuelvan a su vida normal)
local revisadoMs = 0
Events.OnTick.Add(function()
    local ahora = getTimestampMs()
    if ahora - revisadoMs < 1000 then return end
    revisadoMs = ahora
    for uid, a in pairs(activas) do
        if ahora >= a.hastaMs then quitar(uid) end
    end
end)
