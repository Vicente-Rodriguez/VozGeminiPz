-- Valor: antes de pelear contra zombies, el NPC compara cuántos son contra cuántos son ellos.
-- Solo contra muchos zombies, retrocede y esquiva; en grupo se siente capaz y les hace frente.
-- Se engancha a la decisión de "¿estoy superado?" de A-Life (hordeCheck), que viene apagada por defecto.
VozGeminiValor = {}
local V = VozGeminiValor

V.AJUSTES = {
    radio = 7,              -- casillas alrededor del NPC donde cuenta zombies
    radioAliados = 10,      -- casillas donde cuenta compañeros
    porLuchador = 3,        -- zombies que puede manejar cada luchador
    minimo = 4,             -- con menos de esto nunca se retira (1 contra 3 se banca)
    calmaPor = 2,           -- deja de sentirse superado cuando bajan a esto por luchador
    cadaMs = 1000,          -- cada cuánto recalcula por NPC
    armaFuego = 1.8,        -- un arma de fuego vale casi por dos
    manos = 0.5,            -- sin arma vale la mitad
}

V.estados = {}   -- uid -> { estado, revisadoMs, zombies, fuerza, aliados, cercano }

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    return nil
end

-- Zombies vivos cerca, en el mismo piso (sin contar a los NPC, que por dentro también son zombies)
local function contarZombies(shell)
    local horda = ProjectALife.ModuleHordeRetreat
    local radio2 = V.AJUSTES.radio * V.AJUSTES.radio
    local cuenta, cercano, mejor = 0, nil, nil
    pcall(function()
        local sx, sy, sz = shell:getX(), shell:getY(), shell:getZ()
        local lista = getCell():getZombieList()
        for i = 0, lista:size() - 1 do
            local z = lista:get(i)
            if z ~= nil and z ~= shell and not z:isDead() and math.abs(z:getZ() - sz) < 1
                    and not (horda ~= nil and horda.npcBody(z)) then
                local dx, dy = z:getX() - sx, z:getY() - sy
                local d2 = dx * dx + dy * dy
                -- Los que están del otro lado de paredes y puertas cerradas no cuentan
                if d2 <= radio2 and (VozGeminiAlcance == nil or VozGeminiAlcance.puedeLlegar(z, shell)) then
                    cuenta = cuenta + 1
                    if mejor == nil or d2 < mejor then cercano, mejor = z, d2 end
                end
            end
        end
    end)
    return cuenta, cercano
end

-- Cuánto vale este NPC en una pelea: su arma y su vida
local function fuerzaPropia(actor, shell, now)
    local survival = ProjectALife.Survival
    local arma = 1
    local enMano = seguro(function() return shell:getPrimaryHandItem() end)
    if enMano == nil then
        arma = V.AJUSTES.manos
    elseif survival ~= nil and seguro(survival.hasFirearm, shell) == true
            and seguro(survival.dry, shell, now) ~= true then
        arma = V.AJUSTES.armaFuego
    end
    local vida = survival ~= nil and seguro(survival.healthRatio, actor, shell) or 1
    vida = math.max(0, math.min(1, tonumber(vida) or 1))
    return arma * (0.4 + 0.6 * vida)
end

-- Compañeros cerca: los de su grupo valen 1, los aliados 0.6; su dueño (el jugador) vale 1
local function aliados(actor, shell)
    local peso, cuantos = 0, 0
    local bravery = ProjectALife.Bravery
    if bravery ~= nil then
        local r = seguro(bravery.gather, actor, shell, V.AJUSTES.radioAliados)
        if type(r) == "table" then peso, cuantos = r.weight or 0, r.count or 0 end
    end
    local comp = ProjectALife.Companions
    local dueno = comp ~= nil and seguro(comp.ownerOf, actor) or nil
    -- Le pediste ayuda y aceptó: pelea contigo, así que cuentas como su aliado
    if dueno == nil and VozGeminiOrdenes and seguro(VozGeminiOrdenes.ayudando, actor.uid) then
        dueno = getPlayer and getPlayer() or nil
    end
    if dueno ~= nil then
        local d = seguro(comp.flatDistance, shell, dueno)
        if d ~= nil and d <= V.AJUSTES.radioAliados then
            peso, cuantos = peso + 1, cuantos + 1
        end
    end
    return peso, cuantos
end

-- Calcula el estado: "superado" (son demasiados), "confiado" (en grupo y pueden) o "normal"
function V.evaluar(actor, shell, now)
    if type(actor) ~= "table" or actor.uid == nil or shell == nil then return nil end
    local e = V.estados[actor.uid] or { estado = "normal", revisadoMs = 0 }
    V.estados[actor.uid] = e
    if now - e.revisadoMs < V.AJUSTES.cadaMs then return e end
    e.revisadoMs = now

    -- Opciones de sandbox: se puede apagar, y ajustar cuántos zombies aguanta cada uno
    local op = VozGeminiOpciones
    if op and op.valor("ValorAnteHordas") == false then
        e.estado = "normal"
        return e
    end
    local porLuchador = (op and tonumber(op.valor("ZombiesPorLuchador"))) or V.AJUSTES.porLuchador
    local calmaPor = math.max(1, porLuchador - 1)

    local zombies, cercano = contarZombies(shell)
    local peso, cuantos = aliados(actor, shell)
    local fuerza = fuerzaPropia(actor, shell, now) + peso
    local antes = e.estado

    if zombies >= V.AJUSTES.minimo and zombies > fuerza * porLuchador then
        e.estado = "superado"
    elseif antes == "superado" and zombies > fuerza * calmaPor and zombies >= V.AJUSTES.minimo then
        e.estado = "superado"   -- no vuelve a pelear apenas cae uno: espera a que de verdad bajen
    elseif cuantos >= 1 and zombies > 0 then
        e.estado = "confiado"
    else
        e.estado = "normal"
    end
    e.zombies, e.fuerza, e.aliados, e.cercano = zombies, fuerza, cuantos, cercano

    -- Para la voz: el cliente lee esto y el NPC habla acorde (en partida individual es el mismo objeto)
    pcall(function()
        shell:getModData().VozGeminiValor = { estado = e.estado, zombies = zombies, aliados = cuantos }
    end)
    if e.estado ~= antes then
        print(string.format("[VozGemini] Valor: %s | %d zombies contra %d (fuerza %.1f) -> %s",
            tostring(actor.uid), zombies, cuantos + 1, fuerza, e.estado))
    end
    return e
end

-- ¿Debe retroceder ahora? Devuelve el estado de retirada de A-Life o nil
local function quizasRetirarse(actor, shell, context, now)
    if type(actor) ~= "table" or actor.lifecycle == "dead" then return nil end
    local e = V.evaluar(actor, shell, now)
    if e == nil or e.estado ~= "superado" or e.cercano == nil then return nil end
    -- Agarrado y mordiendo: ya no hay cómo arrancar, pelea
    local miedo = ProjectALife.ModuleFear
    if miedo ~= nil and seguro(miedo.bitten, shell) == true then return nil end
    local loop = ProjectALife.DecisionLoop
    local actual = loop ~= nil and type(loop.states) == "table" and loop.states[actor.uid] or nil
    if type(actual) == "table" and actual.kind == "retreat" then return nil end
    return context.startRetreat(actor, shell, e.cercano, "zombie", now, "horde")
end

local function instalar()
    local loop = ProjectALife and ProjectALife.DecisionLoop
    local registro = ProjectALife and ProjectALife.ModuleRegistry
    if loop == nil or registro == nil or type(loop.hordeCheck) ~= "function" then return false end
    if loop.VozGeminiValor then return true end
    loop.VozGeminiValor = true

    -- 1) Antes de elegir pelea: hordeCheck. Le pasamos la función de retirada que ya usa A-Life.
    local originalHorda = loop.hordeCheck
    local retirada = nil
    loop.hordeCheck = function(actor, shell, threat, threatKind, now)
        local r = { n = 0 }
        r = (function(...) return { n = select("#", ...), ... } end)(originalHorda(actor, shell, threat, threatKind, now))
        if r[1] ~= nil then return unpack(r, 1, r.n) end
        if threatKind ~= "zombie" or retirada == nil then return nil end
        local ok, res = pcall(quizasRetirarse, actor, shell, { startRetreat = retirada }, now)
        if ok then return res end
        return nil
    end

    -- startRetreat es local en A-Life: lo capturamos del contexto que A-Life pasa a sus módulos de respuesta.
    -- (No registramos un módulo propio porque los perfiles de A-Life bloquean los que no conocen.)
    local originalEvaluar = registro.evaluate
    registro.evaluate = function(kind, actor, shell, context, only)
        if kind == "response" and type(context) == "table" then
            if type(context.startRetreat) == "function" then retirada = context.startRetreat end
            -- Al decidir pelear contra un zombie: primero mira si son demasiados
            if only == nil and context.threatKind == "zombie" and retirada ~= nil then
                local now = tonumber(context.now) or getTimestampMs()
                local ok, res = pcall(quizasRetirarse, actor, shell, context, now)
                if ok and res ~= nil then return res, "vozGeminiValor" end
            end
        end
        return originalEvaluar(kind, actor, shell, context, only)
    end

    -- 2) En plena pelea: A-Life revisa el miedo cada segundo
    local originalPelea = loop.fearInCombat
    if type(originalPelea) == "function" then
        loop.fearInCombat = function(actor, shell, state, now)
            if retirada ~= nil and type(state) == "table" and state.threatKind == "zombie" then
                local ok, res = pcall(quizasRetirarse, actor, shell, { startRetreat = retirada }, now)
                if ok and res ~= nil then return res end
            end
            return originalPelea(actor, shell, state, now)
        end
    end

    -- 3) En grupo y con ventaja: el miedo de A-Life no los hace huir
    local miedo = registro.get and registro.get("fear")
    if miedo ~= nil and type(miedo.evaluate) == "function" then
        local originalMiedo = miedo.evaluate
        miedo.evaluate = function(actor, shell, context)
            local now = type(context) == "table" and tonumber(context.now) or getTimestampMs()
            local ok, e = pcall(V.evaluar, actor, shell, now)
            if ok and e ~= nil and e.estado == "confiado" then return nil end
            return originalMiedo(actor, shell, context)
        end
    end

    print("[VozGemini] Valor instalado: los NPC miden la horda antes de pelear.")
    return true
end

-- A-Life puede cargar después que nosotros: probamos en cada tick hasta que esté listo
local function intentar()
    if instalar() then Events.OnTick.Remove(intentar) end
end
Events.OnTick.Add(intentar)
