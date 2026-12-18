-- Curar: los NPC pueden curarte a ti y a sus compañeros, como un médico de verdad.
-- Gemini decide si quiere ayudar (te lo pide, o ve a alguien mal); el juego decide si PUEDE:
-- que no haya peligro, que tenga con qué (sus vendas o las tuyas) y que no te odie.
-- Si está lejos, camina hasta el herido. Mientras cura, sobre su cabeza sale "Curando a ..."
-- y hace la animación de vendar del jugador (la de A-Life: brazo, pierna, cuerpo o cabeza).
-- Los médicos, enfermeros y doctores de A-Life además curan solos a sus compañeros heridos.
-- Si tienes una mordida y te venda, la ve... y reacciona.
VozGeminiCurar = {}
local C = VozGeminiCurar

C.AJUSTES = {
    distancia     = 1.8,     -- casillas: a esta distancia ya puede vendar
    acercarseMs   = 15000,   -- tiempo máximo para llegar hasta el herido
    demoraMs      = 5600,    -- lo que dura vendar (lo mismo que la animación)
    maxPartes     = 3,       -- cuántas heridas tuyas atiende de una vez
    cadaMs        = 60000,   -- no cura dos veces seguidas al mismo paciente
    opinionMin    = -10,     -- con menos que esto, a ti no te toca
    alejarse      = 3.5,     -- si el paciente se aleja más que esto mientras lo venda, se corta
    radioGrupo    = 12,      -- compañeros heridos que tiene en cuenta
    autoRadio     = 10,      -- un médico va solo a curar a compañeros a esta distancia
    autoCadaMs    = 90000,   -- y no más seguido que esto (por médico)
    vidaBaja      = 0.5,     -- menos de esta vida cuenta como "herido"
    curaMedico    = 0.2,     -- un médico además le devuelve esta parte de la vida
}

-- Lo que sirve para vendar, de mejor a peor
C.VENDAS = { "Base.AlcoholBandage", "Base.Bandage", "Base.AlcoholRippedSheets", "Base.RippedSheets", "Base.Bandaid" }
C.DESINFECTANTES = { "Base.Disinfectant", "Base.AlcoholWipes" }

local PARTES = {
    Hand_L = "la mano izquierda", Hand_R = "la mano derecha",
    ForeArm_L = "el antebrazo izquierdo", ForeArm_R = "el antebrazo derecho",
    UpperArm_L = "el brazo izquierdo", UpperArm_R = "el brazo derecho",
    Torso_Upper = "el pecho", Torso_Lower = "el abdomen", Head = "la cabeza", Neck = "el cuello",
    Groin = "la entrepierna", UpperLeg_L = "el muslo izquierdo", UpperLeg_R = "el muslo derecho",
    LowerLeg_L = "la pierna izquierda", LowerLeg_R = "la pierna derecha",
    Foot_L = "el pie izquierdo", Foot_R = "el pie derecho",
}
-- Animación de A-Life según dónde está la herida (son las de vendarse del jugador)
local POSE_JUGADOR = {
    Hand_L = "heal_arm", Hand_R = "heal_arm", ForeArm_L = "heal_arm", ForeArm_R = "heal_arm",
    UpperArm_L = "heal_arm", UpperArm_R = "heal_arm", Head = "heal_head", Neck = "heal_head",
    UpperLeg_L = "heal_bandage", UpperLeg_R = "heal_bandage", LowerLeg_L = "heal_bandage",
    LowerLeg_R = "heal_bandage", Foot_L = "heal_bandage", Foot_R = "heal_bandage",
}
-- Heridas de los NPC de A-Life (ALifeWounds)
local PARTES_NPC = { head = "la cabeza", torso = "el torso", arm_l = "el brazo izquierdo", arm_r = "el brazo derecho",
    leg_l = "la pierna izquierda", leg_r = "la pierna derecha" }
local POSE_NPC = { head = "heal_head", torso = "heal_body", arm_l = "heal_arm", arm_r = "heal_arm",
    leg_l = "heal_bandage", leg_r = "heal_bandage" }
local TIPOS_NPC = { scratch = "un rasguño", laceration = "un corte", deep = "una herida profunda", bite = "una MORDIDA",
    bullet = "una herida de bala", fracture = "un hueso roto", burn = "una quemadura", bruise = "un moretón" }

local trabajos = {}   -- uid del que cura -> lo que está haciendo
local atendidoMs = {} -- paciente -> última vez que lo curaron
local autoMs = {}     -- uid del médico -> última vez que fue solo a curar a alguien

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function llamar(o, metodo, ...)
    if o == nil or type(o[metodo]) ~= "function" then return nil end
    local args = { ... }
    local ok, r = pcall(function() return o[metodo](o, unpack(args)) end)
    if ok then return r end
    return nil
end

local function texto(clave, ...)
    if VozGeminiTexto then return VozGeminiTexto.t(clave, ...) end
    return clave
end

local function dist(a, b)
    return math.sqrt((a:getX() - b:getX()) ^ 2 + (a:getY() - b:getY()) ^ 2)
end

local function nombreNPC(shell, record)
    return seguro(ProjectALife.Speech.nameOf, shell, record) or "alguien"
end

local function recordar(uid, hecho)
    if VozGeminiMemoria and uid then seguro(VozGeminiMemoria.recordar, uid, hecho) end
end

-- Hay zombies que pueden llegar hasta él (VozGeminiAlcance ya descarta los de afuera)
local function hayPeligro(shell)
    if not VozGeminiSituacion then return false end
    return (seguro(VozGeminiSituacion.zombies, shell) or 0) > 0
end

-- Texto sobre la cabeza ("Curando a Marta")
local function etiqueta(shell, t)
    if pcall(function() shell:setHaloNote(t, 130, 230, 130, 90) end) then return end
    pcall(function() shell:addLineChatElement(t, 0.5, 0.9, 0.5) end)
end

------------------------------------------------------------------------
-- Heridas del jugador
------------------------------------------------------------------------
local function tipoParte(parte)
    local tipo = llamar(parte, "getType")
    return tipo and seguro(BodyPartType.ToString, tipo) or ""
end

-- Las heridas del jugador, de la más urgente a la menos
function C.heridas(player)
    local lista = {}
    local cuerpo = player and llamar(player, "getBodyDamage")
    local partes = cuerpo and llamar(cuerpo, "getBodyParts")
    if not partes then return lista end
    for i = 0, partes:size() - 1 do
        local p = partes:get(i)
        local clave = tipoParte(p)
        local h = {
            parte = p, clave = clave, nombre = PARTES[clave] or "una parte del cuerpo",
            sangra = llamar(p, "bleeding") == true or (llamar(p, "getBleedingTime") or 0) > 0,
            mordida = llamar(p, "bitten") == true,
            profunda = llamar(p, "deepWounded") == true,
            corte = llamar(p, "isCut") == true,
            rasguno = llamar(p, "scratched") == true,
            vidrio = llamar(p, "haveGlass") == true,
            fractura = (llamar(p, "getFractureTime") or 0) > 0,
            vendada = llamar(p, "bandaged") == true,
            sucia = llamar(p, "isBandageDirty") == true,
        }
        h.herida = h.sangra or h.mordida or h.profunda or h.corte or h.rasguno or h.vidrio
        -- Urgencia: sangrado > mordida > herida profunda > corte > rasguño; ya vendada (limpia) no cuenta
        h.prioridad = (h.sangra and 50 or 0) + (h.mordida and 30 or 0) + (h.profunda and 20 or 0)
            + (h.vidrio and 15 or 0) + (h.corte and 10 or 0) + (h.rasguno and 5 or 0)
        if h.vendada and not h.sucia then h.prioridad = 0 end
        if h.herida or h.fractura then table.insert(lista, h) end
    end
    table.sort(lista, function(a, b) return a.prioridad > b.prioridad end)
    return lista
end

local function describir(h)
    local que = {}
    if h.mordida then table.insert(que, "una MORDIDA") end
    if h.profunda then table.insert(que, "una herida profunda") end
    if h.corte then table.insert(que, "un corte") end
    if h.rasguno and not h.mordida then table.insert(que, "un rasguño") end
    if h.vidrio then table.insert(que, "vidrio enterrado") end
    if h.fractura then table.insert(que, "un hueso roto") end
    local t = table.concat(que, " y ") .. " en " .. h.nombre
    if h.sangra then t = t .. " que sangra" end
    if h.vendada then t = t .. (h.sucia and " (con la venda sucia)" or " (ya vendada)") end
    return t
end

------------------------------------------------------------------------
-- Heridas de un NPC de A-Life
------------------------------------------------------------------------
function C.heridasNPC(shell)
    local data = llamar(shell, "getModData") or {}
    local H, W = ProjectALife.Health, ProjectALife.Wounds
    local lista = H and seguro(H.injuriesOf, shell, data) or nil
    local horas = H and seguro(H.worldHours) or 0
    local r = {
        suelo = data.ProjectALifeInjured == "down",
        desangra = data.ProjectALifeBleedOutAtMs ~= nil,
        vida = seguro(ProjectALife.Companions.hpFraction, shell) or 1,
        partes = {}, primera = nil, mordida = false,
    }
    for _, inj in ipairs(type(lista) == "table" and lista or {}) do
        local tipo = W and type(W.kinds) == "table" and W.kinds[inj.k] or nil
        if tipo and tipo.bleed ~= nil and inj.b ~= true then
            r.primera = r.primera or inj
            if inj.k == "bite" then r.mordida = true end
            table.insert(r.partes, (TIPOS_NPC[inj.k] or "una herida") .. " en " .. (PARTES_NPC[inj.p] or "el cuerpo"))
            if W and seguro(W.bleeding, inj, horas) then r.desangra = true end
        end
    end
    r.necesita = r.suelo or r.desangra or #r.partes > 0 or r.vida < C.AJUSTES.vidaBaja
    return r
end

function C.describirNPC(r)
    local t = {}
    if r.suelo then table.insert(t, "está en el suelo, sin poder levantarse") end
    if r.desangra then table.insert(t, "se está desangrando") end
    if #r.partes > 0 then
        local primeras = {}
        for i = 1, math.min(#r.partes, 3) do primeras[i] = r.partes[i] end
        table.insert(t, "tiene " .. table.concat(primeras, ", ") .. " sin vendar")
    end
    if r.vida < C.AJUSTES.vidaBaja then table.insert(t, "tiene muy poca vida (" .. math.floor(r.vida * 100) .. "% de vida)") end
    return table.concat(t, "; ")
end

local function mismoGrupo(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    local ma, mb = type(a.memory) == "table" and a.memory or {}, type(b.memory) == "table" and b.memory or {}
    if ma.groupId ~= nil and ma.groupId == mb.groupId then return true end
    return a.factionId ~= nil and a.factionId == b.factionId
end

-- Compañeros heridos cerca de este NPC (los más graves primero)
function C.heridosCerca(npc, radio)
    local res = {}
    pcall(function()
        local lista = getCell():getZombieList()
        for i = 0, lista:size() - 1 do
            local s = lista:get(i)
            if s and s ~= npc.shell and not s:isDead() and dist(s, npc.shell) <= radio then
                local uid = seguro(ProjectALife.Speech.variable, s, "ALifeUID")
                if uid and tostring(uid) ~= "" then
                    uid = tostring(uid)
                    local rec = seguro(ProjectALife.ActorRegistry.read, uid)
                        or seguro(ProjectALife.TalkMenu.recordFor, uid)
                    if mismoGrupo(npc.record, rec) then
                        local h = C.heridasNPC(s)
                        if h.necesita then
                            table.insert(res, { tipo = "npc", uid = uid, shell = s, record = rec,
                                nombre = nombreNPC(s, rec), heridas = h, d = dist(s, npc.shell) })
                        end
                    end
                end
            end
        end
    end)
    local function gravedad(p)
        return (p.heridas.suelo and 100 or 0) + (p.heridas.desangra and 50 or 0) + #p.heridas.partes * 5
            + (1 - p.heridas.vida) * 20 - p.d
    end
    table.sort(res, function(a, b) return gravedad(a) > gravedad(b) end)
    return res
end

------------------------------------------------------------------------
-- Médicos, vendas y órdenes de A-Life
------------------------------------------------------------------------
-- ¿Es médico, enfermero o doctor?
function C.esMedico(record)
    local roles = ProjectALife and ProjectALife.DialogueRoles
    local datos = roles and seguro(roles.factsFor, record) or {}
    local t = string.lower(tostring(datos.role or "") .. " " .. tostring(datos.explicit or "") .. " "
        .. tostring(datos.name or ""))
    if type(datos.tags) == "table" then
        for _, tag in pairs(datos.tags) do t = t .. " " .. string.lower(tostring(tag)) end
    end
    for _, palabra in ipairs({ "medic", "doctor", "nurse", "paramedic", "surgeon", "corpsman" }) do
        if string.find(t, palabra, 1, true) then return true end
    end
    return false
end

-- Busca algo de una lista: primero en sus cosas, después en las tuyas (si te está curando a ti)
local function buscar(tipos, shell, player)
    local duenos = { { shell, "suya" } }
    if player then table.insert(duenos, { player, "tuya" }) end
    for _, d in ipairs(duenos) do
        local inv = llamar(d[1], "getInventory")
        if inv then
            for _, tipo in ipairs(tipos) do
                local item = llamar(inv, "getFirstTypeRecurse", tipo)
                if item then return item, d[2] end
            end
        end
    end
    return nil, nil
end

local function gastar(item)
    if not item then return end
    if instanceof(item, "DrainableComboItem") then
        if pcall(function() item:Use() end) then return end
    end
    pcall(function() item:getContainer():Remove(item) end)
end

-- Que A-Life lo lleve a un punto y se quede ahí (lo mismo que usa para sus rescates)
local function ordenar(medico, x, y, z, hastaMs)
    local D = ProjectALife.DecisionLoop
    if not D or type(D.setOrder) ~= "function" then return false end
    local ok, acepto = pcall(D.setOrder, medico.uid, medico.record and medico.record.generation, {
        kind = "hold", source = "leader", quiet = true,
        anchor = { x = x, y = y, z = math.floor(z) }, untilMs = hastaMs,
    })
    return ok and acepto == true
end

local function soltar(medico)
    pcall(function()
        local D = ProjectALife.DecisionLoop
        if D and type(D.orders) == "table" then D.orders[medico.uid] = nil end
    end)
end

local function cuerpoDe(p) return p.tipo == "jugador" and p.player or p.shell end
local function clavePaciente(p) return p.tipo == "jugador" and "jugador" or p.uid end

local function nombrePaciente(p)
    if p.tipo == "jugador" then return nil end
    return p.nombre
end

------------------------------------------------------------------------
-- Para las instrucciones de Gemini
------------------------------------------------------------------------
-- Qué heridas se te ven a ti
function C.contexto(npc, player)
    local lista = C.heridas(player)
    if #lista == 0 then return nil end
    local vistas = {}
    for i = 1, math.min(#lista, 3) do
        local h = lista[i]
        -- Una mordida vendada no se ve: solo la descubre si te cura
        if not (h.mordida and h.vendada) then
            local d = describir(h)
            -- La mordida la ve solo si está pegado a la persona
            if h.mordida and dist(npc.shell, player) > 2 then
                d = "una herida en " .. h.nombre .. (h.sangra and " que sangra" or "")
            end
            table.insert(vistas, d)
        end
    end
    if #vistas == 0 then return nil end
    return "Se le ven heridas a la persona: " .. table.concat(vistas, "; ") .. "."
        .. " Si quieres y te pide ayuda (o la ves mal), puedes curarla: llama a curar_herida."
end

-- Qué compañeros están heridos, y si eres el médico del grupo
function C.contextoGrupo(npc)
    local partes = {}
    local t = trabajos[npc.uid]
    if t then
        local quien = nombrePaciente(t.paciente) or "la persona que te habla"
        table.insert(partes, "AHORA MISMO estás " .. (t.fase == "acercarse" and "yendo a curar a " or "curando a ")
            .. quien .. ".")
    end
    local medico = C.esMedico(npc.record)
    if medico then table.insert(partes, "Eres el médico (o enfermero) de tu grupo: curar es lo tuyo.") end
    local heridos = C.heridosCerca(npc, C.AJUSTES.radioGrupo)
    if #heridos > 0 then
        local lista = {}
        for i = 1, math.min(#heridos, 3) do
            table.insert(lista, heridos[i].nombre .. " (" .. C.describirNPC(heridos[i].heridas) .. ")")
        end
        table.insert(partes, "Compañeros tuyos heridos cerca: " .. table.concat(lista, "; ") .. "."
            .. " Si decides curar a uno (o la persona te lo pide), llama a curar_herida con a_quien = su nombre.")
    end
    if #partes == 0 then return nil end
    return table.concat(partes, " ")
end

------------------------------------------------------------------------
-- Curar (trabajo en fases: acercarse -> curando -> listo)
------------------------------------------------------------------------
local function empezarAVendar(t)
    local ahora = getTimestampMs()
    local m, cuerpo = t.medico, cuerpoDe(t.paciente)
    t.fase, t.hastaMs = "curando", ahora + C.AJUSTES.demoraMs
    pcall(function() ProjectALife.Movement.stop(m.shell) end)
    ordenar(m, m.shell:getX(), m.shell:getY(), m.shell:getZ(), t.hastaMs + 2000) -- que se quede quieto
    seguro(ProjectALife.Speech.face, m.shell, cuerpo)
    -- La venda en la mano (si es suya), como en los rescates de A-Life
    if t.deQuien == "suya" and t.venda then
        if pcall(function() m.shell:setPrimaryHandItem(t.venda) end) then t.enMano = true end
    end
    local A = ProjectALife.Animations
    if A and type(A.apply) == "function" then
        local ok, aplicada = pcall(A.apply, m.shell, t.pose, true, C.AJUSTES.demoraMs)
        if not ok or aplicada ~= true then pcall(A.apply, m.shell, "heal_body", true, C.AJUSTES.demoraMs) end
    end
    if t.paciente.tipo == "jugador" then
        pcall(function() HaloTextHelper.addText(t.paciente.player, texto("curando"), HaloTextHelper.getColorGreen()) end)
    end
    t.etiquetaMs = 0
    print("[VozGemini] " .. m.nombre .. " empieza a curar a " .. (nombrePaciente(t.paciente) or "ti")
        .. " (animacion " .. tostring(t.pose) .. ")")
end

local function limpiarMano(t)
    if not t.enMano then return end
    pcall(function()
        if t.medico.shell:getPrimaryHandItem() == t.venda then t.medico.shell:setPrimaryHandItem(nil) end
    end)
    pcall(function() ProjectALife.Animations.refreshWeapon(t.medico.shell, false) end)
    t.enMano = false
end

local function cortar(t, motivo)
    trabajos[t.medico.uid] = nil
    limpiarMano(t)
    soltar(t.medico)
    etiqueta(t.medico.shell, texto("curar_cortado"))
    print("[VozGemini] " .. t.medico.nombre .. " deja de curar: " .. motivo)
end

-- Vendarte a ti
local function terminarJugador(t)
    local m, player = t.medico, t.paciente.player
    local cuerpo = llamar(player, "getBodyDamage")
    local vendadas, usoTuyas = 0, false
    for _, h in ipairs(t.atender) do
        local venda, deQuien = buscar(C.VENDAS, m.shell, player)
        if not venda then break end
        local desinf = buscar(C.DESINFECTANTES, m.shell, player)
        if desinf or t.esMedico then
            local poder = desinf and (llamar(desinf, "getAlcoholPower") or 4) or 2
            pcall(function() h.parte:setAlcoholLevel((h.parte:getAlcoholLevel() or 0) + poder) end)
            if desinf then gastar(desinf) end
        end
        if h.vidrio and t.esMedico then pcall(function() h.parte:setHaveGlass(false) end) end
        local poder = llamar(venda, "getBandagePower") or 2
        local alcohol = llamar(venda, "isAlcoholic") == true
        local tipo = (llamar(venda, "getModule") or "Base") .. "." .. (llamar(venda, "getType") or "Bandage")
        if pcall(function() cuerpo:SetBandaged(h.parte:getIndex(), true, poder, alcohol, tipo) end) then
            vendadas = vendadas + 1
            if deQuien == "tuya" then usoTuyas = true end
            if venda == t.venda then limpiarMano(t) end
            gastar(venda)
        end
    end
    if vendadas > 0 then
        pcall(function() HaloTextHelper.addText(player, texto("curado"), HaloTextHelper.getColorGreen()) end)
        recordar(m.uid, "Le curé las heridas" .. (usoTuyas and "" or " con mis vendas") .. ".")
    end
    return vendadas
end

-- Vendar a un compañero (heridas de A-Life)
local function terminarNPC(t)
    local m, p = t.medico, t.paciente
    local venda = t.venda
    if not venda or llamar(venda, "getContainer") == nil then venda = buscar(C.VENDAS, m.shell, nil) end
    if not venda then return 0 end
    local data = llamar(p.shell, "getModData") or {}
    local H, W = ProjectALife.Health, ProjectALife.Wounds
    local tapadas = 0
    local lista = H and seguro(H.injuriesOf, p.shell, data) or nil
    if type(lista) == "table" and W then
        tapadas = seguro(W.bandage, lista) or 0
        if t.esMedico then tapadas = tapadas + (seguro(W.splint, lista) or 0) end
        pcall(H.persistInjuries, data)
        pcall(H.applyInjuries, data, lista, seguro(H.worldHours) or 0)
    end
    data.ProjectALifeBleedOutAtMs = nil
    data.ProjectALifeWounds = nil
    -- Estaba en el suelo: lo levanta (como un rescate de A-Life)
    if data.ProjectALifeInjured == "down" and ProjectALife.Injury then
        pcall(ProjectALife.Injury.recover, p.shell, data, getTimestampMs(), "rescued", 0.35, true)
    end
    -- Un médico además le devuelve algo de vida
    if t.esMedico then
        pcall(function()
            local S = ProjectALife.ShellSimulation
            local max, vida = S.maximumFor(p.shell) or 0, S.trueHealth(p.shell) or 0
            if max > 0 and vida > 0 then S.setHealth(p.shell, math.min(max, vida + max * C.AJUSTES.curaMedico)) end
        end)
    end
    limpiarMano(t)
    gastar(venda)
    etiqueta(p.shell, texto("curado_npc"))
    recordar(m.uid, "Curé a " .. p.nombre .. ".")
    recordar(p.uid, m.nombre .. " me curó las heridas.")
    return math.max(tapadas, 1)
end

local function terminar(t)
    trabajos[t.medico.uid] = nil
    atendidoMs[clavePaciente(t.paciente)] = getTimestampMs()
    local n = t.paciente.tipo == "jugador" and terminarJugador(t) or terminarNPC(t)
    limpiarMano(t)
    soltar(t.medico)
    etiqueta(t.medico.shell, texto("curar_listo"))
    print("[VozGemini] " .. t.medico.nombre .. " termino de curar a " .. (nombrePaciente(t.paciente) or "ti")
        .. " (" .. n .. " herida(s)" .. (t.esMedico and ", como medico" or "") .. ")")
end

-- Arma el trabajo y lo pone en marcha. Devuelve true si pudo empezar
local function lanzar(medico, paciente, venda, deQuien, pose, atender)
    local ahora = getTimestampMs()
    medico.nombre = medico.nombre or nombreNPC(medico.shell, medico.record)
    local t = { medico = medico, paciente = paciente, venda = venda, deQuien = deQuien, pose = pose or "heal_body",
        atender = atender, esMedico = C.esMedico(medico.record), fase = "acercarse", desdeMs = ahora,
        ordenMs = 0, etiquetaMs = 0 }
    local cuerpo = cuerpoDe(paciente)
    if dist(medico.shell, cuerpo) <= C.AJUSTES.distancia then
        trabajos[medico.uid] = t
        empezarAVendar(t)
        return true, false
    end
    if not ordenar(medico, cuerpo:getX(), cuerpo:getY(), cuerpo:getZ(), ahora + C.AJUSTES.acercarseMs) then
        return false, true
    end
    t.ordenMs = ahora
    trabajos[medico.uid] = t
    print("[VozGemini] " .. medico.nombre .. " va a curar a " .. (nombrePaciente(paciente) or "ti")
        .. string.format(" (a %.1f casillas)", dist(medico.shell, cuerpo)))
    return true, true
end

-- ¿A quién quiere curar? "la_persona" (o nada) = a ti; si no, el compañero con ese nombre
local function elegirPaciente(npc, player, aQuien)
    local q = string.lower(tostring(aQuien or ""))
    if q == "" or q == "la_persona" or string.find(q, "persona", 1, true) or q == "jugador" then
        return { tipo = "jugador", player = player }
    end
    local heridos = C.heridosCerca(npc, C.AJUSTES.radioGrupo + 8)
    for _, h in ipairs(heridos) do
        local nombre = string.lower(h.nombre or "")
        if nombre ~= "" and (string.find(q, nombre, 1, true) or string.find(nombre, q, 1, true)) then return h end
    end
    -- No dijo un nombre que conozcamos: si hay un solo herido, es ese
    if #heridos == 1 and (string.find(q, "compa", 1, true) or string.find(q, "herid", 1, true)
            or string.find(q, "él", 1, true) or string.find(q, "ella", 1, true)) then
        return heridos[1]
    end
    return nil, heridos
end

-- Gemini decidió curar (a ti o a un compañero). El juego revisa si puede y lo pone en marcha.
function C.curar(npc, player, aQuien)
    if not npc or not player then return "sin_efecto", "" end
    npc.record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    npc.nombre = npc.nombre or nombreNPC(npc.shell, npc.record)
    local ahora = getTimestampMs()
    local function no(resultado, motivo, linea)
        print("[VozGemini] " .. npc.nombre .. " no cura: " .. motivo)
        return resultado, linea
    end

    if trabajos[npc.uid] then
        return "curando", "(Ya estás curando a " .. (nombrePaciente(trabajos[npc.uid].paciente) or "la persona") .. ".)"
    end
    local paciente, heridos = elegirPaciente(npc, player, aQuien)
    if not paciente then
        local nombres = {}
        for _, h in ipairs(heridos or {}) do table.insert(nombres, h.nombre) end
        return no("no_encontrado", "no encontro a " .. tostring(aQuien),
            "(No ves a nadie herido llamado así cerca." .. (#nombres > 0 and (" Los heridos que ves son: "
            .. table.concat(nombres, ", ") .. ".") or " No hay compañeros heridos cerca.") .. ")")
    end
    local esJugador = paciente.tipo == "jugador"

    if esJugador then
        if VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player) then
            return no("hostil", "es hostil", "(Es tu enemiga: no la vas a curar. Díselo.)")
        end
        local opinion = seguro(ProjectALife.NpcOpinion.valueOf, npc.record, player) or 0
        if opinion < C.AJUSTES.opinionMin then
            return no("no_confias", "mala opinion", "(No te cae bien: no vas a gastar tus cosas en ella. Niégate a tu manera.)")
        end
    end
    local porque = seguro(ProjectALife.Talk.busyWhy, npc.record, ahora)
    if porque == "fight" or porque == "flee" then
        return no("ocupado", "peleando", "(Estás peleando o huyendo: AHORA no puedes. Dilo corto.)")
    end
    if hayPeligro(npc.shell) or hayPeligro(cuerpoDe(paciente)) then
        return no("zombies", "zombies cerca", "(Hay zombies que pueden llegar: primero hay que estar a salvo, después curas.)")
    end
    if ahora - (atendidoMs[clavePaciente(paciente)] or -C.AJUSTES.cadaMs) < C.AJUSTES.cadaMs then
        return no("recien", "lo curaron hace poco", "(Lo acaban de curar; no hay más que hacer por ahora.)")
    end
    for _, otro in pairs(trabajos) do
        if clavePaciente(otro.paciente) == clavePaciente(paciente) then
            return no("ya_lo_curan", "ya lo cura otro", "(" .. otro.medico.nombre .. " ya lo está curando.)")
        end
    end

    -- ¿Qué hay que curar?
    local atender, pose, partes, mordida = {}, "heal_body", {}, nil
    if esJugador then
        local fracturas = false
        for _, h in ipairs(C.heridas(player)) do
            if h.prioridad > 0 and #atender < C.AJUSTES.maxPartes then table.insert(atender, h) end
            if h.fractura then fracturas = true end
        end
        if #atender == 0 then
            if fracturas then
                return no("fractura", "solo fractura", "(Tiene un hueso roto: eso necesita una tablilla, y aquí no"
                    .. " puedes entablillarlo. Dile que lo inmovilice y descanse.)")
            end
            return no("sin_heridas", "no tiene heridas", "(La miras bien y no tiene heridas abiertas que vendar."
                .. " Díselo; quizá solo está cansada o adolorida.)")
        end
        pose = POSE_JUGADOR[atender[1].clave] or "heal_body"
        for _, h in ipairs(atender) do
            table.insert(partes, describir(h))
            if h.mordida then mordida = h end
        end
    else
        if not paciente.heridas.necesita then
            return no("sin_heridas", paciente.nombre .. " no esta herido", "(" .. paciente.nombre .. " no está herido.)")
        end
        local primera = paciente.heridas.primera
        pose = primera and POSE_NPC[primera.p] or "heal_body"
    end

    -- ¿Con qué? Sus vendas (o las tuyas, si te cura a ti)
    local venda, deQuien = buscar(C.VENDAS, npc.shell, esJugador and player or nil)
    if not venda then
        return no("sin_vendas", "no hay vendas", esJugador
            and "(No tienes vendas, ni ella tampoco. No puedes vendarla: díselo, y que consiga vendas o trapos limpios.)"
            or "(No tienes vendas para curar a " .. paciente.nombre .. ". Díselo: hacen falta vendas o trapos limpios.)")
    end

    local ok, caminando = lanzar(npc, paciente, venda, deQuien, pose, atender)
    if not ok then
        return no("lejos", "no puede ir", esJugador and "(Está muy lejos y no puedes ir hasta ella ahora: pídele que se acerque.)"
            or "(No puedes llegar hasta " .. paciente.nombre .. " ahora.)")
    end

    local quien = esJugador and "la persona" or paciente.nombre
    local linea = "(" .. (caminando and ("Vas hacia " .. quien .. " para atender sus heridas")
        or ("Empiezas a curar a " .. quien)) .. (deQuien == "tuya" and ", con una de SUS propias vendas" or ", con tus vendas") .. ".)"
    if esJugador then
        linea = linea .. " (Le atiendes: " .. table.concat(partes, "; ") .. ".)"
        if mordida then
            linea = linea .. " (¡Al limpiarle la herida " .. (string.gsub("de " .. mordida.nombre, "^de el ", "del "))
                .. " te das cuenta de que ES UNA MORDIDA de zombie! Eso casi siempre significa que se va a infectar"
                .. " y convertir. Reacciona de verdad, según quién eres: miedo, pena, desconfianza, o pedirle que se"
                .. " aleje de tu grupo.)"
            recordar(npc.uid, "Le vi una mordida de zombie en " .. mordida.nombre .. ".")
        end
    else
        linea = linea .. " (" .. paciente.nombre .. " " .. C.describirNPC(paciente.heridas) .. ".)"
        if paciente.heridas.mordida then
            linea = linea .. " (Tiene una MORDIDA: lo vendas, pero sabes lo que eso puede significar.)"
        end
    end
    return (mordida and "mordida") or (caminando and "yendo") or "curando", linea
end

------------------------------------------------------------------------
-- Los médicos curan solos a sus compañeros (lo llama el director de reacciones)
-- Devuelve el paciente si empezó, para que diga algo en voz alta
------------------------------------------------------------------------
function C.automatico(npc)
    if not npc or not npc.record or trabajos[npc.uid] then return nil end
    local ahora = getTimestampMs()
    if ahora - (autoMs[npc.uid] or -C.AJUSTES.autoCadaMs) < C.AJUSTES.autoCadaMs then return nil end
    if not C.esMedico(npc.record) then return nil end
    -- Si le dijiste que se quedara quieto (u otra orden), no se va solo
    if VozGeminiOrdenes and VozGeminiOrdenes.activa(npc.uid) then return nil end
    if seguro(ProjectALife.Talk.busyWhy, npc.record, ahora) then return nil end
    if hayPeligro(npc.shell) then return nil end
    local venda = buscar(C.VENDAS, npc.shell, nil)
    if not venda then return nil end
    for _, p in ipairs(C.heridosCerca(npc, C.AJUSTES.autoRadio)) do
        local libre = ahora - (atendidoMs[p.uid] or -C.AJUSTES.cadaMs) >= C.AJUSTES.cadaMs
        for _, otro in pairs(trabajos) do
            if clavePaciente(otro.paciente) == p.uid then libre = false end
        end
        if libre and not hayPeligro(p.shell) then
            autoMs[npc.uid] = ahora
            local primera = p.heridas.primera
            if lanzar(npc, p, venda, "suya", primera and POSE_NPC[primera.p] or "heal_body", nil) then
                print("[VozGemini] " .. tostring(npc.nombre) .. " (medico) va solo a curar a " .. p.nombre)
                return p
            end
            return nil
        end
    end
    return nil
end

function C.estaCurando(uid)
    return trabajos[uid] ~= nil
end

------------------------------------------------------------------------
-- Cada tick: avanza los trabajos (llegar, vendar, terminar) y el letrero sobre la cabeza
------------------------------------------------------------------------
-- (el Lua de Project Zomboid no tiene "next": revisamos si hay algo con pairs)
local function hayTrabajos()
    for _ in pairs(trabajos) do return true end
    return false
end

Events.OnTick.Add(function()
    if not hayTrabajos() then return end
    local ahora = getTimestampMs()
    for _, t in pairs(trabajos) do
        local m, cuerpo = t.medico, cuerpoDe(t.paciente)
        local quien = nombrePaciente(t.paciente)
        if llamar(m.shell, "isDead") ~= false or llamar(cuerpo, "isDead") ~= false then
            cortar(t, "alguien murio")
        elseif hayPeligro(m.shell) then
            cortar(t, "llegaron zombies")
        elseif t.fase == "acercarse" then
            if dist(m.shell, cuerpo) <= C.AJUSTES.distancia then
                empezarAVendar(t)
            elseif ahora - t.desdeMs > C.AJUSTES.acercarseMs then
                cortar(t, "no alcanzo a llegar")
            else
                -- El paciente se movió: lo sigue
                if ahora - t.ordenMs > 1500 then
                    t.ordenMs = ahora
                    ordenar(m, cuerpo:getX(), cuerpo:getY(), cuerpo:getZ(), t.desdeMs + C.AJUSTES.acercarseMs)
                end
                if ahora - t.etiquetaMs > 900 then
                    t.etiquetaMs = ahora
                    etiqueta(m.shell, quien and texto("yendo_npc", quien) or texto("yendo_jugador"))
                end
            end
        elseif t.fase == "curando" then
            if dist(m.shell, cuerpo) > C.AJUSTES.alejarse then
                cortar(t, "el paciente se alejo")
            elseif ahora >= t.hastaMs then
                pcall(terminar, t)
                trabajos[m.uid] = nil
            elseif ahora - t.etiquetaMs > 900 then
                t.etiquetaMs = ahora
                etiqueta(m.shell, quien and texto("curando_npc", quien) or texto("curando_jugador"))
            end
        end
    end
end)
