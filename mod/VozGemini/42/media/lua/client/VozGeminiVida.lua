-- Describe la vida del NPC según A-Life: qué hace, con quién está,
-- qué opina del jugador. Así Gemini no tiene que inventarlo.
VozGeminiVida = {}
local V = VozGeminiVida

local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Lo que A-Life dice que el NPC está haciendo, traducido
local ACTIVIDADES = {
    idle = "Estás descansando, sin mucho que hacer.",
    moving = "Vas de camino a otro lugar.",
    scavenging = "Estás buscando suministros por la zona.",
    search_building = "Estás registrando un edificio en busca de suministros.",
    search_container = "Estás revisando cajas y muebles en busca de algo útil.",
    scan_supplies = "Estás buscando suministros por la zona.",
    collect_supplies = "Estás juntando suministros.",
    search_body = "Estás revisando cadáveres en busca de algo útil.",
    warning = "Le estás advirtiendo a esta persona que no se acerque más.",
    alerted = "Escuchaste algo raro y estás en guardia.",
    investigate_clue = "Estás investigando algo sospechoso que viste.",
    search_last_known = "Estás buscando a alguien que viste hace poco.",
    warming = "Estás tratando de calentarte, tienes frío.",
    avoid_zombies = "Estás tratando de evitar a los zombies.",
    radio_call = "Estás hablando por radio con tu gente.",
    treat_groupmate = "Estás curando a un compañero herido.",
    recover_endurance = "Estás recuperando el aliento, agotado.",
    working = "Estás trabajando en tu base.",
    combat = "Estás peleando.",
    attacking = "Estás atacando.",
    fleeing = "Estás huyendo.",
    wait_for_scavenge_leader = "Estás esperando a tu líder, que fue a buscar suministros.",
    hold = "Estás vigilando, manteniendo tu posición.",
    visit_hold = "Estás de visita, esperando.",
    standoff_hold = "Estás en un enfrentamiento tenso, sin bajar la guardia.",
}

-- Busca compañeros cerca: mismo grupo (o misma facción si no tiene grupo)
function V.companeros(npc)
    local lista = getCell():getZombieList()
    local memoria = npc.record.memory or {}
    local miGrupo, miFaccion = memoria.groupId, npc.record.factionId
    local x, y = npc.shell:getX(), npc.shell:getY()
    local total, nombres = 0, {}
    for i = 0, lista:size() - 1 do
        local z = lista:get(i)
        if z ~= npc.shell and not z:isDead() then
            local d2 = (z:getX() - x) ^ 2 + (z:getY() - y) ^ 2
            if d2 <= 625 then -- 25 casillas
                local uid = seguro(ProjectALife.Speech.variable, z, "ALifeUID")
                local rec = uid and seguro(ProjectALife.TalkMenu.recordFor, tostring(uid))
                if rec then
                    local mismoGrupo
                    if miGrupo then
                        mismoGrupo = rec.memory and rec.memory.groupId == miGrupo
                    else
                        mismoGrupo = rec.factionId == miFaccion
                    end
                    if mismoGrupo then
                        total = total + 1
                        if #nombres < 3 then
                            local n = seguro(ProjectALife.Names.of, rec)
                                or seguro(ProjectALife.Speech.nameOf, z, rec)
                            if n then table.insert(nombres, n) end
                        end
                    end
                end
            end
        end
    end
    return total, nombres
end

function V.describir(npc, player)
    local l = {}
    local record = npc.record
    local memoria = record.memory or {}

    local faccion = seguro(ProjectALife.Catalog.faction, record.factionId)
    local desc = faccion and faccion.general and faccion.general.description
    if desc and desc ~= "" then
        table.insert(l, "Sobre tu facción: " .. desc)
    end

    local actividad = ACTIVIDADES[record.activity or ""]
    if actividad then table.insert(l, actividad) end

    local total, nombres = V.companeros(npc)
    if total == 0 then
        table.insert(l, "En este momento estás solo, no hay nadie de tu grupo cerca.")
    elseif #nombres > 0 then
        table.insert(l, "Estás con " .. total .. " compañero(s) de tu grupo cerca, entre ellos: "
            .. table.concat(nombres, ", ") .. ".")
    else
        table.insert(l, "Estás con " .. total .. " compañero(s) de tu grupo cerca.")
    end

    if memoria.companion ~= nil then
        table.insert(l, "Viajas junto a esta persona: es tu compañero de ruta.")
    end

    local opinion = seguro(ProjectALife.NpcOpinion.payload, record, player)
    if opinion then
        table.insert(l, "Lo que piensas de esta persona: " .. tostring(opinion.label)
            .. ". Motivo: " .. tostring(opinion.reason))
    end

    return "TU VIDA:\n- " .. table.concat(l, "\n- ")
end