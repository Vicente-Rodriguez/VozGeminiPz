-- Puertas: estás afuera de un lugar donde hay NPC (una iglesia, una casa) y la puerta está cerrada.
-- Puedes hablarles a través de la puerta y pedirles que te abran. Gemini decide qué te dice,
-- pero SI ABREN lo decide el juego, según la confianza que te hayas ganado y el peligro del momento.
VozGeminiPuertas = {}
local P = VozGeminiPuertas

P.AJUSTES = {
    radioPuerta     = 3,       -- casillas: qué tan cerca de la puerta tienes que estar
    radioAdentro    = 25,      -- casillas: hasta dónde buscamos NPC adentro
    confianzaAbrir  = 20,      -- opinión mínima para que te abran
    confianzaArmado = 40,      -- con un arma en la mano, solo abren si te tienen esta confianza
    zombiesRadio    = 6,       -- con zombies así de cerca tuyo, no abren (se les meten)
    toleranciaMs    = 900000,  -- después de abrir, el grupo te tolera adentro 15 minutos
}

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function esPuerta(o)
    if instanceof(o, "IsoDoor") then return true end
    return instanceof(o, "IsoThumpable") and seguro(o.isDoor, o) == true
end

local function edificioDe(sq)
    return sq and seguro(sq.getBuilding, sq) or nil
end

-- ¿A qué edificio da esta puerta? (el lado de adentro puede ser cualquiera de los dos)
local function edificioDePuerta(puerta)
    return edificioDe(seguro(puerta.getSquare, puerta)) or edificioDe(seguro(puerta.getOppositeSquare, puerta))
end

-- La puerta cerrada más cercana al jugador (de un edificio dado, o de cualquiera)
function P.puertaCerca(player, edificio)
    local mejor, mejorD, mejorEd = nil, nil, nil
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    local r = P.AJUSTES.radioPuerta
    pcall(function()
        local cell = getCell()
        for dx = -r, r do
            for dy = -r, r do
                local sq = cell:getGridSquare(math.floor(px) + dx, math.floor(py) + dy, pz)
                local objetos = sq and sq:getObjects()
                if objetos then
                    for i = 0, objetos:size() - 1 do
                        local o = objetos:get(i)
                        if o and esPuerta(o) and seguro(o.IsOpen, o) ~= true then
                            local ed = edificioDePuerta(o)
                            if ed and (edificio == nil or ed == edificio) then
                                local d = (sq:getX() + 0.5 - px) ^ 2 + (sq:getY() + 0.5 - py) ^ 2
                                if mejorD == nil or d < mejorD then mejor, mejorD, mejorEd = o, d, ed end
                            end
                        end
                    end
                end
            end
        end
    end)
    return mejor, mejorEd
end

-- Estás afuera, frente a una puerta cerrada, y adentro hay NPC: devuelve el más cercano, la puerta y el edificio
function P.npcTrasPuerta(player)
    if not player or edificioDe(player:getCurrentSquare()) then return nil end -- tienes que estar afuera
    local puerta, edificio = P.puertaCerca(player)
    if not puerta then return nil end
    local mejor, mejorD = nil, nil
    local r2 = P.AJUSTES.radioAdentro * P.AJUSTES.radioAdentro
    pcall(function()
        local lista = getCell():getZombieList()
        for i = 0, lista:size() - 1 do
            local s = lista:get(i)
            if s and not s:isDead() and edificioDe(s:getCurrentSquare()) == edificio then
                local uid = seguro(ProjectALife.Speech.variable, s, "ALifeUID")
                if uid and tostring(uid) ~= "" then
                    local d = (s:getX() - player:getX()) ^ 2 + (s:getY() - player:getY()) ^ 2
                    if d <= r2 and (mejorD == nil or d < mejorD) then mejor, mejorD = { uid = tostring(uid), shell = s }, d end
                end
            end
        end
    end)
    if not mejor then return nil end
    mejor.record = seguro(ProjectALife.TalkMenu.recordFor, mejor.uid)
    if not mejor.record then return nil end
    return mejor, puerta, edificio
end

-- Para las instrucciones de Gemini: ¿la persona está afuera de tu refugio, frente a la puerta?
function P.contexto(npc, player)
    local edificio = edificioDe(npc.shell:getCurrentSquare())
    if not edificio or edificioDe(player:getCurrentSquare()) == edificio then return nil end
    local puerta = P.puertaCerca(player, edificio)
    if not puerta then return nil end
    local llave = seguro(puerta.isLockedByKey, puerta) == true or seguro(puerta.isLocked, puerta) == true
    return "La persona está AFUERA del lugar donde están ustedes, frente a la puerta "
        .. (llave and "cerrada con llave" or "cerrada") .. ", hablándote a través de ella. Quiere entrar o hablar."
        .. " Tú decides si le abres: puedes ponerle condiciones (que diga quién es, que baje el arma, si está"
        .. " mordida, qué trae). Si decides dejarla entrar, llama a abrir_la_puerta."
end

-- ¿Hay zombies cerca del jugador? (si abren, se les meten)
local function zombiesCerca(player)
    local r2 = P.AJUSTES.zombiesRadio * P.AJUSTES.zombiesRadio
    local hay = false
    pcall(function()
        local lista = getCell():getZombieList()
        for i = 0, lista:size() - 1 do
            local z = lista:get(i)
            if z and not z:isDead() and not seguro(ProjectALife.Speech.variable, z, "ALifeUID")
                    and (z:getX() - player:getX()) ^ 2 + (z:getY() - player:getY()) ^ 2 <= r2 then
                hay = true
                return
            end
        end
    end)
    return hay
end

local function armado(player)
    local item = player:getPrimaryHandItem()
    return item ~= nil and instanceof(item, "HandWeapon") and seguro(item.getFullType, item) ~= "Base.BareHands"
end

-- El NPC decidió abrirte (Gemini llamó a abrir_la_puerta). Devuelve resultado, línea para Gemini
function P.abrir(npc, player)
    if not npc or not player then return "sin_efecto", "" end
    local edificio = edificioDe(npc.shell:getCurrentSquare())
    local puerta = edificio and P.puertaCerca(player, edificio)
    if not puerta then
        return "sin_puerta", "(No hay una puerta cerrada entre ustedes: la persona no está en tu puerta.)"
    end
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
    local companero = type(record.memory) == "table" and record.memory.companion ~= nil
    local hostil = seguro(ProjectALife.Relations.hostileToPlayer, record, player) == true

    local function no(resultado, motivo, linea)
        print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " no abre la puerta: " .. motivo
            .. " (opinion " .. opinion .. ")")
        return resultado, linea
    end
    if hostil then
        return no("hostil", "es hostil", "(Es tu enemiga: JAMÁS le abrirías. Díselo.)")
    end
    if zombiesCerca(player) then
        return no("zombies", "zombies cerca", "(Hay zombies cerca de la persona: si abres, se meten todos. No abres;"
            .. " dile que se deshaga de ellos primero.)")
    end
    if not companero and armado(player) and opinion < P.AJUSTES.confianzaArmado then
        return no("arma", "jugador armado", "(La persona tiene un arma en la mano y no la conoces tanto. No abres"
            .. " hasta que la guarde: pídeselo.)")
    end
    if not companero and opinion < P.AJUSTES.confianzaAbrir then
        return no("no_confias", "poca confianza", "(Todavía NO confías lo suficiente para dejarla entrar. Niégate a"
            .. " tu manera; puedes decirle qué tendría que hacer para ganarse tu confianza.)")
    end

    -- Abren: sin llave, puerta abierta, y todo el grupo la tolera adentro un rato
    local puertas = ProjectALife.DoorPolicy
    if puertas and type(puertas.unlock) == "function" then seguro(puertas.unlock, puerta) end
    pcall(function() puerta:setLockedByKey(false) end)
    pcall(function() puerta:setIsLocked(false) end)
    pcall(function() if not puerta:IsOpen() then puerta:ToggleDoor(player) end end)
    local clave = seguro(ProjectALife.Speech.playerKey, player)
    if clave then
        seguro(ProjectALife.Talk.tolerate, record, clave, getTimestampMs() + P.AJUSTES.toleranciaMs)
    end
    if VozGeminiGrupo and VozGeminiMemoria then
        local nombre = npc.nombre or "alguien del grupo"
        local recordar = VozGeminiMemoria.recordar
        seguro(recordar, npc.uid, "Le abrí la puerta de nuestro refugio.")
        for _, m in ipairs(VozGeminiGrupo.miembros(record) or {}) do
            seguro(recordar, m.uid, nombre .. " le abrió la puerta de nuestro refugio.")
        end
    end
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " te abre la puerta (opinion " .. opinion .. ")")
    return "abierta", "(Le abres la puerta y la dejas pasar. Tu grupo la va a tolerar adentro por un rato.)"
end
