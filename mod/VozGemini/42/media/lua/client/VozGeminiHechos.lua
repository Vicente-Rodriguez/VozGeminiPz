-- Lo que HACES con un NPC también cuenta, no solo lo que le dices.
-- 1) Todo lo que A-Life anota (pelear a su lado, robarle, golpearlo, tratos, trabajos...) queda en su memoria,
--    así Gemini sabe POR QUÉ te quiere o te odia.
-- 2) Regalos: le pasas lo que tienes en la mano (comida, vendas, medicinas, armas...).
-- 3) Salvarle la vida: matar al zombie que lo está mordiendo.
VozGeminiHechos = {}
local H = VozGeminiHechos

H.REGALO_CADA_MS = 600000   -- los regalos suben su opinión como máximo una vez cada 10 min (por NPC)
H.SALVAR_CADA_MS = 600000
H.SALVAR_RADIO   = 2.5      -- el zombie que mataste estaba así de cerca del NPC

local ultimoRegalo, ultimoSalvado = {}, {}

-- Cómo lo recuerda el NPC (las acciones que anota A-Life)
local RECUERDOS = {
    gift         = "Me regaló comida o agua.",
    medicine     = "Me dio medicinas o vendas cuando las necesitaba.",
    help_fight   = "Peleó a mi lado contra los zombies.",
    saved        = "Me salvó la vida.",
    trade        = "Hizo un trato justo conmigo.",
    promise      = "Cumplió su palabra.",
    door_kind    = "Me trató bien cuando llegó a nuestra puerta.",
    threat_failed= "Me amenazó para conseguir algo (y no le funcionó).",
    rude         = "Fue grosero conmigo.",
    robbery      = "Me robó.",
    hit          = "Me golpeó a mí o a uno de los míos.",
    betrayal     = "Rompió un trato que teníamos.",
    party_task   = "Cumplió con un trabajo para nuestro grupo.",
    party_fail   = "Le falló a nuestro grupo en un trabajo.",
    party_desert = "Nos abandonó cuando más lo necesitábamos.",
}

local function seguro(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function recordar(uid, texto)
    if uid and VozGeminiMemoria then seguro(VozGeminiMemoria.recordar, tostring(uid), texto) end
end

-- ===== 1) Lo que anota A-Life pasa a la memoria =====

local function instalar()
    local opinion = ProjectALife and ProjectALife.NpcOpinion
    if not opinion or opinion.vozGeminiHechos then return end
    opinion.vozGeminiHechos = true

    local originalNote = opinion.note
    opinion.note = function(kind, ref, player, options)
        local r = { n = 0 }
        r = (function(...) return { n = select("#", ...), ... } end)(originalNote(kind, ref, player, options))
        if r[1] and RECUERDOS[kind] and player == getPlayer() then
            local record = seguro(opinion.recordOf, ref)
            if record then recordar(record.uid, RECUERDOS[kind]) end
        end
        return unpack(r, 1, r.n)
    end

    -- Mataste a uno de su grupo: todos los sobrevivientes lo recuerdan
    local originalKill = opinion.noteKill
    if type(originalKill) == "function" then
        opinion.noteKill = function(victim, killerKey, killer)
            local r = (function(...) return { n = select("#", ...), ... } end)(originalKill(victim, killerKey, killer))
            if r[1] and type(victim) == "table" and VozGeminiGrupo then
                local nombre = seguro(ProjectALife.Names.of, victim) or "uno de los nuestros"
                for _, m in ipairs(VozGeminiGrupo.miembros(victim)) do
                    recordar(m.uid, "Mató a " .. nombre .. ", de nuestro grupo.")
                end
            end
            return unpack(r, 1, r.n)
        end
    end
    print("[VozGemini] Los NPC recuerdan lo que haces con ellos")
end
Events.OnGameStart.Add(instalar)

-- ===== 2) Regalos =====

local function esMedicina(item)
    if seguro(item.isCanBandage, item) == true then return true end
    local tipo = string.lower(tostring(seguro(item.getType, item) or ""))
    for _, p in ipairs({ "bandage", "pill", "disinfect", "antibiotic", "suture", "splint", "medic", "alcoholwipes" }) do
        if string.find(tipo, p, 1, true) then return true end
    end
    return false
end

local function esComida(item)
    if instanceof(item, "Food") then return true end
    local cat = tostring(seguro(item.getCategory, item) or "")
    return cat == "Food" or string.find(string.lower(tostring(seguro(item.getType, item) or "")), "water", 1, true) ~= nil
end

-- Le pasa al NPC lo que tienes en la mano. Devuelve resultado, línea para Gemini
-- Te da algo de su inventario (le pediste comida, vendas, balas...). Gemini decide si quiere;
-- el juego revisa si confía en ti lo suficiente y si de verdad lo tiene.
H.DAR_CADA_MS = 300000 -- no te regala cosas cada rato (por NPC)
H.CONFIANZA_DAR = { vendas = 0, desinfectante = 0, medicinas = 10, comida = 10, agua = 5, dulces = 5, cigarros = 5,
    fuego = 10, cafe = 5, leer = 0, trapos = 0, alcohol = 15, pilas = 15, tablas = 15, clavos = 15,
    herramientas = 25, municion = 30 }
local ultimoDar = {}

function H.darObjeto(npc, player, que, cantidad)
    if not npc or not player then return "sin_efecto", "" end
    que = tostring(que or "")
    local cosa = VozGeminiMisiones and VozGeminiMisiones.COSAS[que]
    if not cosa then return "no_se_que", "(No entendiste qué te pide. Pregúntale.)" end
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    if VozGeminiSituacion and seguro(VozGeminiSituacion.hostilidad, npc, player) then
        return "hostil", "(Es tu enemiga: no le das nada.)"
    end
    local companero = type(record.memory) == "table" and record.memory.companion ~= nil
    local opinion = seguro(ProjectALife.NpcOpinion.valueOf, record, player) or 0
    local herida = (seguro(function() return player:getBodyDamage():getNumPartsBleeding() end) or 0) > 0
    local necesita = H.CONFIANZA_DAR[que] or 15
    if herida and (que == "vendas" or que == "desinfectante" or que == "trapos") then necesita = -10 end
    if not companero and opinion < necesita then
        return "no_confia", "(No confías tanto en ella como para darle de lo tuyo, y menos " .. cosa[1]
            .. ". Niégate a tu manera; quizá a cambio de algo.)"
    end
    local ahora = getTimestampMs()
    if not companero and ahora - (ultimoDar[npc.uid] or -H.DAR_CADA_MS) < H.DAR_CADA_MS then
        return "ya_diste", "(Ya le diste algo hace poco: no eres una tienda. Díselo.)"
    end
    -- ¿Lo tiene?
    local inv = seguro(function() return npc.shell:getInventory() end)
    cantidad = math.max(1, math.min(3, math.floor(tonumber(cantidad) or 1)))
    local dados, nombre = 0, nil
    for _ = 1, cantidad do
        local item = nil
        for _, tipo in ipairs(cosa[3]) do
            item = inv and seguro(function() return inv:getFirstTypeRecurse(tipo) end)
            if item then break end
        end
        if not item then break end
        local ok = pcall(function()
            if npc.shell:getPrimaryHandItem() == item then npc.shell:setPrimaryHandItem(nil) end
            item:getContainer():Remove(item)
            player:getInventory():AddItem(item)
        end)
        if not ok then break end
        dados = dados + 1
        nombre = nombre or seguro(item.getDisplayName, item)
    end
    if dados == 0 then
        return "no_tiene", "(No tienes " .. cosa[1] .. " encima. Díselo; si sabes dónde conseguir, dile.)"
    end
    ultimoDar[npc.uid] = ahora
    local texto = dados .. " " .. tostring(nombre or cosa[1])
    recordar(npc.uid, "Le di " .. texto .. ".")
    pcall(function() HaloTextHelper.addText(player, "+ " .. texto, HaloTextHelper.getColorGreen()) end)
    print("[VozGemini] " .. tostring(npc.nombre or npc.uid) .. " te dio " .. texto .. " (opinion " .. opinion .. ")")
    return "dado", "(Le das " .. texto .. ": ya está en su inventario. Díselo con tu carácter (que lo cuide, que te"
        .. " debe una, o de buena gana).)"
end

function H.recibirObjeto(npc, player)
    if not npc or not player then return "sin_efecto", "" end
    local item = player:getPrimaryHandItem() or player:getSecondaryHandItem()
    if not item then
        return "no_tiene_nada", "(La persona no tiene nada en las manos para darte. Díselo: que te lo muestre.)"
    end
    local nombreObjeto = seguro(item.getDisplayName, item) or "algo"

    -- Lo sacamos de tus manos y tu inventario, y lo ponemos en el del NPC
    local ok = pcall(function()
        if player:getPrimaryHandItem() == item then player:setPrimaryHandItem(nil) end
        if player:getSecondaryHandItem() == item then player:setSecondaryHandItem(nil) end
        item:getContainer():Remove(item)
        npc.shell:getInventory():AddItem(item)
    end)
    if not ok then
        return "sin_efecto", "(No alcanzaste a recibirlo. Pídele que lo intente de nuevo.)"
    end

    local tipo = esMedicina(item) and "medicine" or "gift"
    local record = seguro(ProjectALife.ActorRegistry.read, npc.uid) or npc.record
    local ahora = getTimestampMs()
    local cuenta = ahora - (ultimoRegalo[npc.uid] or -H.REGALO_CADA_MS) >= H.REGALO_CADA_MS
    if cuenta then
        ultimoRegalo[npc.uid] = ahora
        -- Lo registra A-Life (opinión, y su grupo se entera); la memoria la anota el envoltorio de arriba
        seguro(ProjectALife.NpcOpinion.note, tipo, record, player)
    end
    recordar(npc.uid, "Me regaló: " .. nombreObjeto .. ".")
    print("[VozGemini] Le diste " .. nombreObjeto .. " a " .. tostring(npc.nombre or npc.uid)
        .. (cuenta and " (sube su opinion)" or " (ya le habias regalado hace poco)"))

    local extra = ""
    if tipo == "medicine" then
        extra = " Son cosas para curarte: si estás herido, te alivia mucho."
    elseif esComida(item) then
        extra = " Es algo de comer o beber, y eso vale oro."
    end
    return "recibido", "(Te dio " .. nombreObjeto .. " y ahora lo tienes tú." .. extra
        .. (cuenta and " Te cae mejor por esto." or "") .. ")"
end

-- ===== 3) Salvarle la vida =====

local function enPeligro(shell, zombie)
    local data = seguro(shell.getModData, shell) or {}
    local horda = ProjectALife.HordeRelations
    if horda and (seguro(horda.mouthsOn, shell) or 0) > 0 then return true end
    local mordida = tonumber(data.ProjectALifeLastBiteAtMs)
    if mordida and getTimestampMs() - mordida < 3000 then return true end
    if data.ProjectALifeInjured == "down" or data.ProjectALifeBleedOutAtMs ~= nil then return true end
    return seguro(zombie.getTarget, zombie) == shell
end

Events.OnZombieDead.Add(function(zombie)
    pcall(function()
        local player = getPlayer()
        if not player or zombie:getAttackedBy() ~= player then return end
        if seguro(ProjectALife.Speech.variable, zombie, "ALifeUID") then return end -- era un NPC
        local r2 = H.SALVAR_RADIO * H.SALVAR_RADIO
        local lista = getCell():getZombieList()
        for i = 0, lista:size() - 1 do
            local s = lista:get(i)
            if s ~= zombie and not s:isDead() then
                local uid = seguro(ProjectALife.Speech.variable, s, "ALifeUID")
                local d2 = (s:getX() - zombie:getX()) ^ 2 + (s:getY() - zombie:getY()) ^ 2
                if uid and d2 <= r2 and enPeligro(s, zombie) then
                    uid = tostring(uid)
                    local ahora = getTimestampMs()
                    if ahora - (ultimoSalvado[uid] or -H.SALVAR_CADA_MS) >= H.SALVAR_CADA_MS then
                        ultimoSalvado[uid] = ahora
                        local record = seguro(ProjectALife.TalkMenu.recordFor, uid)
                        if record then
                            seguro(ProjectALife.NpcOpinion.note, "saved", record, player)
                            print("[VozGemini] Le salvaste la vida a " .. uid)
                            -- Reacciona al tiro: te lo agradece a su manera
                            if VozGeminiReacciones then
                                seguro(VozGeminiReacciones.forzar, { uid = uid, shell = s, record = record },
                                    "le salvaste la vida",
                                    "Esta persona te acaba de SALVAR LA VIDA: mató al zombie que te estaba atacando."
                                    .. " Reacciona en UNA frase, con la emoción del momento (alivio, sorpresa, gratitud"
                                    .. " a tu manera, aunque seas desconfiado o rudo).")
                            end
                        end
                    end
                end
            end
        end
    end)
end)
