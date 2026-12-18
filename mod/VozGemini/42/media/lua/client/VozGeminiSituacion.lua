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

-- Dirección de un punto respecto a donde mira el jugador
local function direccionDesdeJugador(player, x, y)
    local dx, dy = x - player:getX(), y - player:getY()
    local largo = math.sqrt(dx * dx + dy * dy)
    if largo < 1 then return "aquí mismo, encima de ustedes" end
    dx, dy = dx / largo, dy / largo
    local fx, fy = 0, 1
    local frente = seguro(player.getForwardDirection, player)
    if frente then fx, fy = frente:getX(), frente:getY() end
    local adelante = fx * dx + fy * dy
    local lado = fx * dy - fy * dx
    if adelante > 0.7 then return "delante del jugador"
    elseif adelante < -0.7 then return "detrás del jugador"
    elseif lado > 0 then return "a la derecha del jugador"
    else return "a la izquierda del jugador" end
end

-- Cuenta zombies a menos de 10 casillas. Solo cuentan como peligro los que pueden llegar
-- hasta él (adentro con él, o sin paredes entre medio). Los que están del otro lado de las
-- paredes se cuentan aparte, y también los que están golpeando para entrar.
-- Devuelve: cerca (peligro), atacando, x e y del grupo, afuera (separados), golpeando
function S.zombies(shell)
    local lista = getCell():getZombieList()
    local cerca, atacando, sx, sy, afuera, golpean = 0, 0, 0, 0, 0, 0
    local x, y, piso = shell:getX(), shell:getY(), math.floor(shell:getZ())
    local alcance = VozGeminiAlcance
    for i = 0, lista:size() - 1 do
        local z = lista:get(i)
        if z ~= shell and math.floor(z:getZ()) == piso then
            local d2 = (z:getX() - x) ^ 2 + (z:getY() - y) ^ 2
            if d2 <= 100 and esZombieReal(z) then
                if alcance == nil or alcance.puedeLlegar(z, shell) then
                    cerca = cerca + 1
                    sx, sy = sx + z:getX(), sy + z:getY()
                    if d2 <= 2.25 and z:getTarget() == shell then atacando = atacando + 1 end
                else
                    afuera = afuera + 1
                    if alcance.golpeando(z) then golpean = golpean + 1 end
                end
            end
        end
    end
    if cerca > 0 then return cerca, atacando, sx / cerca, sy / cerca, afuera, golpean end
    return 0, 0, nil, nil, afuera, golpean
end

-- ¿Este NPC es enemigo del jugador? Devuelve "ataca", "hostil" o nil
function S.hostilidad(npc, player)
    local shell = npc.shell
    if seguro(shell.getTarget, shell) == player then return "ataca" end
    if seguro(ProjectALife.Relations.hostileToPlayer, npc.record, player) == true then return "hostil" end
    local postura = seguro(ProjectALife.Talk.stance, npc.record, player)
        or seguro(ProjectALife.Relations.playerStance, npc.record, player)
    if postura == "hostile" then return "hostil" end
    if seguro(ProjectALife.TalkPrompt.hostileHint, npc.record, player, shell) == true then return "hostil" end
    return nil
end

-- ¿Contra qué está peleando? Devuelve el tipo, el nombre de la facción (si es gente) y el objetivo
local function contraQuien(shell, player)
    local objetivo = seguro(shell.getTarget, shell)
    if not objetivo then return nil end
    if objetivo == player then return "jugador", nil, objetivo end
    local uid = seguro(ProjectALife.Speech.variable, objetivo, "ALifeUID")
    if uid then
        local rec = seguro(ProjectALife.TalkMenu.recordFor, tostring(uid))
        local faccion = rec and seguro(ProjectALife.Catalog.faction, rec.factionId)
        local nombre = faccion and faccion.general and faccion.general.name
        return "gente", nombre, objetivo
    end
    if instanceof(objetivo, "IsoZombie") then return "zombies", nil, objetivo end
    if instanceof(objetivo, "IsoPlayer") then return "otro sobreviviente", nil, objetivo end
    return nil
end

-- Lo que A-Life dice que el NPC está haciendo en concreto
local TAREAS = {
    fortify_opening = "Estás reforzando una entrada para que no entren zombies.",
    boarding_window = "Estás tapiando una ventana.",
    deposit_supplies = "Estás guardando los suministros que juntaron.",
    rest_after_scavenge = "Estás descansando después de salir a buscar suministros.",
    haven_arrived = "Acabas de llegar a tu refugio.",
    stand_ground = "Estás aguantando tu posición, no piensas retroceder.",
    sniper_hold = "Estás cubriendo la zona desde una posición elevada, como francotirador.",
    hold_pressure = "Estás presionando a un enemigo, sin dejarlo avanzar.",
    search_post = "Estás revisando un puesto.",
    standoff_hold = "Estás en un enfrentamiento tenso, sin bajar el arma.",
    standoff_post = "Estás en un enfrentamiento tenso, sin bajar el arma.",
    stack_hold = "Estás preparado con tu grupo para entrar a un edificio.",
    wait_for_scavenge_crew = "Estás esperando a que tu grupo vuelva de buscar suministros.",
    treat_groupmate = "Estás curando a un compañero herido.",
    radio_call = "Estás hablando por radio con tu gente.",
    warming = "Estás tratando de calentarte, tienes frío.",
}

-- Si está ocupado: en qué, contra qué y por dónde
function S.ocupacion(npc, player, lineas, cerca, cx, cy)
    local shell = npc.shell
    local por = seguro(ProjectALife.Talk.busyWhy, npc.record, getTimestampMs())
    local tipo, faccion, objetivo = contraQuien(shell, player)
    local donde = nil
    if objetivo then
        donde = direccionDesdeJugador(player, objetivo:getX(), objetivo:getY())
    elseif cx then
        donde = direccionDesdeJugador(player, cx, cy)
    end

    if por == "fight" then
        if tipo == "zombies" or (tipo == nil and cerca > 0) then
            table.insert(lineas, "ESTÁS OCUPADO PELEANDO: estás matando zombies"
                .. (cerca > 1 and (" (son unos " .. cerca .. ")") or "")
                .. (donde and (" que vienen " .. donde) or "") .. ".")
        elseif tipo == "gente" then
            table.insert(lineas, "ESTÁS OCUPADO PELEANDO contra gente"
                .. (faccion and (" de " .. faccion) or " de otro grupo")
                .. (donde and (" que está " .. donde) or "") .. ".")
        elseif tipo ~= "jugador" then
            table.insert(lineas, "ESTÁS OCUPADO PELEANDO" .. (donde and (", la amenaza está " .. donde) or "") .. ".")
        end
    elseif por == "flee" then
        table.insert(lineas, "ESTÁS HUYENDO" .. (tipo == "zombies" and " de zombies" or "")
            .. (donde and (" que vienen " .. donde) or "") .. ". Quieres salir de aquí ya.")
    elseif por == "breath" then
        table.insert(lineas, "Estás agotado, recuperando el aliento después de pelear.")
    end

    local tarea = TAREAS[npc.record.intent or ""]
    if tarea then table.insert(lineas, tarea) end

    local data = shell:getModData() or {}
    if data.ProjectALifeSiteId ~= nil then
        table.insert(lineas, "Este lugar es un puesto de tu grupo: lo están vigilando y defendiendo.")
    end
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

    local cerca, atacando, cx, cy, afuera, golpean = S.zombies(shell)
    afuera, golpean = afuera or 0, golpean or 0
    local adentro = seguro(function() return shell:getCurrentSquare():getBuilding() end) ~= nil
    if atacando > 0 then
        table.insert(lineas, "AHORA MISMO " .. atacando .. " zombie(s) te están atacando y tratando de morderte.")
    elseif cerca > 0 and adentro then
        table.insert(lineas, "¡Hay " .. cerca .. " zombie(s) ADENTRO, en el mismo lugar que ustedes, o una"
            .. " puerta o ventana abierta por donde pueden llegar! Es un peligro real.")
    elseif cerca >= 5 then
        table.insert(lineas, "Hay una horda de unos " .. cerca .. " zombies muy cerca.")
    elseif cerca > 0 then
        table.insert(lineas, "Hay " .. cerca .. " zombie(s) cerca; podrían oírlos.")
    end
    if golpean > 0 then
        table.insert(lineas, golpean .. " zombie(s) están golpeando la puerta o las paredes para entrar."
            .. " Por ahora aguantan, pero da miedo.")
    elseif afuera > 0 and cerca == 0 then
        -- Del otro lado de las paredes: no es para alarmarse
        table.insert(lineas, "Afuera rondan " .. afuera .. " zombie(s), pero hay paredes y puertas cerradas"
            .. " entre ustedes: aquí están A SALVO. No es un peligro ahora; no lo menciones salvo que venga al"
            .. " caso, y si lo haces, con calma (solo bajar la voz o no hacer ruido).")
    end

    seguro(S.ocupacion, npc, player, lineas, cerca, cx, cy)

    -- Valor (VozGeminiValor, lado servidor): ¿son demasiados o están en grupo?
    local valor = data.VozGeminiValor
    if type(valor) == "table" and (valor.zombies or 0) > 0 then
        local ellos = (valor.aliados or 0) + 1
        if valor.estado == "superado" then
            table.insert(lineas, "Son " .. valor.zombies .. " zombies y ustedes solo " .. ellos
                .. ": son DEMASIADOS. Estás retrocediendo para no morir; quieres salir de ahí, no pelear.")
        elseif valor.estado == "confiado" then
            table.insert(lineas, "Hay " .. valor.zombies .. " zombies, pero están en grupo (" .. ellos
                .. "): se sienten capaces de hacerles frente.")
        end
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

    if seguro(ProjectALife.Standoff.talking, npc.record, player) == true then
        table.insert(lineas, "LE ESTÁS APUNTANDO CON TU ARMA a esta persona: le ordenas que no se mueva."
            .. " Si se acerca, te amenaza o hace algo raro, disparas.")
    end

    local hostilidad = S.hostilidad(npc, player)
    if hostilidad == "ataca" then
        table.insert(lineas, "ESTÁS PELEANDO CONTRA ESTA PERSONA: la persigues para matarla. Es tu enemiga.")
    elseif hostilidad == "hostil" then
        table.insert(lineas, "Esta persona es tu enemiga: la odias, no confías en ella y estás dispuesto a matarla.")
    end
end

-- Lo que está haciendo el jugador, y a qué distancia está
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
-- Qué hacer según la situación: elige UNA regla
local COMO_ACTUAR = {
    dolor     = "Te muerden, te desangras o estás en el suelo: aterrado o con dolor, hablas entrecortado,"
        .. " gritas o pides ayuda, y casi no prestas atención a la pregunta.",
    furia     = "Es tu enemiga: háblale DIRECTO a ella con rabia, amenázala, insúltala u ordénale que se rinda."
        .. " No le tienes miedo.",
    apuntando = "Le estás apuntando: tenso y cortante, das órdenes (manos arriba, no te muevas, qué quieres)."
        .. " Si obedece y habla con calma, puedes bajar un poco la tensión.",
    miedo     = "Estás en desventaja o con miedo: piensas en salir de ahí, no en conversar.",
    agitado   = "Estás ocupado: di en concreto qué haces, contra qué y por dónde (que vienen zombies por su"
        .. " derecha, que te ayude o se aparte). NUNCA digas solo 'estoy ocupado'.",
    susurro   = "Hay zombies cerca: hablas bajo, nervioso, y le pides que no haga ruido.",
    teApuntan = "Te apuntan con un arma y no eres su enemigo: tienes miedo o te pones a la defensiva.",
}

function S.comoActuar(npc, player)
    local emocion = VozGeminiEmocion and seguro(VozGeminiEmocion.emocion, npc, player) or nil
    if COMO_ACTUAR[emocion] then return COMO_ACTUAR[emocion] end
    if seguro(player.isAiming, player) == true then return COMO_ACTUAR.teApuntan end
    return nil -- tranquilo: conversa normal según su personalidad (no hace falta decirlo)
end

function S.describir(npc, player)
    local lineas = {}
    seguro(S.estadoNPC, npc, player, lineas)
    seguro(S.estadoJugador, player, lineas, npc.shell)
    seguro(S.ambiente, npc.shell, lineas)
    -- ¿Está de duelo? (murió un compañero)
    if VozGeminiDuelo then
        local duelo = seguro(VozGeminiDuelo.contexto, npc)
        if duelo then table.insert(lineas, duelo) end
    end
    -- Tareas: ¿le encargaste algo? ¿está haciendo una para otro?
    if VozGeminiMisiones then
        local mision = seguro(VozGeminiMisiones.contexto, npc, player)
        if mision then table.insert(lineas, mision) end
    end
    -- ¿Estás cumpliendo una orden de la persona?
    if VozGeminiOrdenes then
        local orden = seguro(VozGeminiOrdenes.contexto, npc)
        if orden then table.insert(lineas, orden) end
    end
    -- ¿La persona está herida? Qué heridas se le ven
    if VozGeminiCurar then
        local heridas = seguro(VozGeminiCurar.contexto, npc, player)
        if heridas then table.insert(lineas, heridas) end
        local grupo = seguro(VozGeminiCurar.contextoGrupo, npc)
        if grupo then table.insert(lineas, grupo) end
    end
    -- ¿La persona está afuera, en la puerta de tu refugio?
    if VozGeminiPuertas then
        local puerta = seguro(VozGeminiPuertas.contexto, npc, player)
        if puerta then table.insert(lineas, puerta) end
    end

    local texto = "SITUACIÓN EN ESTE MOMENTO:\n- " .. table.concat(lineas, "\n- ")
    -- Solo la regla que aplica ahora (mandar todas gasta cuota y confunde)
    local como = S.comoActuar(npc, player)
    if como then texto = texto .. "\n\nCÓMO ACTUAR: la situación manda por sobre la conversación. " .. como end
    return texto
end
