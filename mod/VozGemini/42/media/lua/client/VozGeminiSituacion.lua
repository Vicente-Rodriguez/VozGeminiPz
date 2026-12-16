-- Describe lo que está pasando alrededor de un NPC en este momento,
-- para que Gemini actúe según la situación y no solo según quién es.
VozGeminiSituacion = {}
local S = VozGeminiSituacion

-- Ejecuta algo "con red de seguridad": si falla, devuelve nil
local function seguro(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

-- Los NPCs de A-Life usan cuerpos de zombie: los distinguimos por su ID
local function esZombieReal(z)
    if z:isDead() then return false end
    local uid = seguro(ProjectALife.Speech.variable, z, "ALifeUID")
    return uid == nil
end

-- Cuenta zombies a menos de 10 casillas, y los que lo están atacando
function S.zombies(shell)
    local lista = getCell():getZombieList()
    local cerca, atacando = 0, 0
    local x, y, piso = shell:getX(), shell:getY(), math.floor(shell:getZ())
    for i = 0, lista:size() - 1 do
        local z = lista:get(i)
        if z ~= shell and math.floor(z:getZ()) == piso then
            local d2 = (z:getX() - x) ^ 2 + (z:getY() - y) ^ 2
            if d2 <= 100 and esZombieReal(z) then
                cerca = cerca + 1
                if d2 <= 2.25 and z:getTarget() == shell then atacando = atacando + 1 end
            end
        end
    end
    return cerca, atacando
end

-- Estado del NPC según A-Life
function S.estadoNPC(npc, player, lineas)
    local shell = npc.shell
    local data = shell:getModData() or {}

    local vida = seguro(ProjectALife.Companions.hpFraction, shell) or 1
    if data.ProjectALifeInjured == "down" then
        table.insert(lineas, "Estás en el suelo, gravemente herido, casi sin poder moverte.")
    elseif data.ProjectALifeBleedOutAtMs ~= nil then
        table.insert(lineas, "Te estás desangrando.")
    elseif vida < 0.35 then
        table.insert(lineas, "Estás muy mal herido y con mucho dolor.")
    elseif vida < 0.7 or data.ProjectALifeInjured == "recovering" then
        table.insert(lineas, "Estás herido, pero puedes mantenerte en pie.")
    end

    local cerca, atacando = S.zombies(shell)
    if atacando > 0 then
        table.insert(lineas, "AHORA MISMO " .. atacando .. " zombie(s) te están atacando y tratando de morderte.")
    elseif cerca >= 5 then
        table.insert(lineas, "Hay una horda de unos " .. cerca .. " zombies muy cerca.")
    elseif cerca > 0 then
        table.insert(lineas, "Hay " .. cerca .. " zombie(s) cerca; podrían oírlos.")
    end

    if data.ProjectALifeCombatPhase ~= nil and data.ProjectALifeCombatPhase ~= "idle" then
        table.insert(lineas, "Estás en pleno combate.")
    elseif data.ProjectALifeDangerPosture == "threat" then
        table.insert(lineas, "Sientes una amenaza directa y estás listo para pelear.")
    elseif data.ProjectALifeDangerPosture == "alert" then
        table.insert(lineas, "Estás en alerta, algo no te da buena espina.")
    end

    if data.ProjectALifeWeaponHeld == true then
        table.insert(lineas, "Tienes tu arma en la mano.")
    end

    if seguro(ProjectALife.TalkPrompt.hostileHint, npc.record, player, shell) == true then
        table.insert(lineas, "Este desconocido es tu enemigo: no confías en él y estás dispuesto a pelear.")
    end
end

-- Lo que está haciendo el jugador
function S.estadoJugador(player, lineas, shell)
    local arma = player:getPrimaryHandItem()
    if arma and instanceof(arma, "HandWeapon") then
        local nombre = arma:getDisplayName()
        if arma:isRanged() and player:isAiming() then
            table.insert(lineas, "El desconocido te está APUNTANDO con un " .. nombre .. ".")
        else
            table.insert(lineas, "El desconocido lleva un " .. nombre .. " en la mano.")
        end
    end
    local cuerpo = player:getBodyDamage()
    if cuerpo:getNumPartsBleeding() > 0 then
        table.insert(lineas, "El desconocido está sangrando.")
    elseif cuerpo:getOverallBodyHealth() < 60 then
        table.insert(lineas, "El desconocido se ve herido.")
    end

    if shell then
        local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
        local metros = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
        if metros <= 1 then
            table.insert(lineas, "La persona está pegada a ti, a menos de un metro.")
        elseif metros <= 3 then
            table.insert(lineas, "La persona está cerca de ti, a unos " .. metros .. " metros.")
        else
            table.insert(lineas, "La persona está a unos " .. metros .. " metros de ti.")
        end
    end
end

-- Hora, clima y lugar
function S.ambiente(shell, lineas)
    local tiempo = getGameTime()
    local hora = tiempo:getHour()
    local momento = "de noche"
    if hora >= 5 and hora < 12 then momento = "de mañana"
    elseif hora >= 12 and hora < 20 then momento = "de tarde" end
    local dias = tiempo:getNightsSurvived()
    table.insert(lineas, "Es " .. momento .. ". Han pasado " .. dias .. " días desde que empezó el brote.")

    local clima = getClimateManager()
    if (seguro(clima.getRainIntensity, clima) or 0) > 0.1 then
        table.insert(lineas, "Está lloviendo.")
    end
    local temp = seguro(clima.getTemperature, clima)
    if temp and temp < 5 then
        table.insert(lineas, "Hace mucho frío.")
    end

    local cuadro = shell:getCurrentSquare()
    if cuadro then
        local pieza = cuadro:getRoom()
        if pieza then
            table.insert(lineas, "Están dentro de un edificio (" .. tostring(pieza:getName()) .. ").")
        elseif cuadro:isOutside() then
            table.insert(lineas, "Están al aire libre.")
        end
    end
end

-- Junta todo en un texto para Gemini
function     .. "\n- Mal: \"Hola, soy Mike. ¿En qué puedo ayudarte?\"  Bien: \"Hey. Hace días que no veía a nadie vivo por aquí.\""(npc, player)
    local lineas = {}
    seguro(S.estadoNPC, npc, player, lineas)
    seguro(S.estadoJugador, player, lineas, npc.shell)
    seguro(S.ambiente, npc.shell, lineas)

    local texto = "SITUACIÓN EN ESTE MOMENTO:\n- " .. table.concat(lineas, "\n- ")
    texto = texto .. "\n\nCÓMO ACTUAR:"
        .. "\n- La situación manda por sobre la conversación."
        .. "\n- Si te están atacando, te desangras o estás en el suelo: estás aterrado o con mucho dolor,"
        .. " hablas entrecortado, gritas o pides ayuda, y casi no le prestas atención a la pregunta."
        .. "\n- Si hay zombies cerca: hablas bajo, nervioso, y le pides que no haga ruido."
        .. "\n- Si te apuntan con un arma: tienes miedo o te pones a la defensiva."
        .. "\n- Si el desconocido es tu enemigo: eres agresivo y amenazante."
        .. "\n- Si todo está tranquilo: conversas normal, según tu personalidad."
    return texto
end