local player = game.Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoid = character:WaitForChild("Humanoid")
local rootPart = character:WaitForChild("HumanoidRootPart")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")

-- Грабблинг переменные
local isLeftGrappling = false
local isRightGrappling = false
local leftGrapplePoint = nil
local rightGrapplePoint = nil
local leftGrappleObject = nil
local rightGrappleObject = nil
local leftGrappleOffset = nil
local rightGrappleOffset = nil

-- Физ. параметры
local grappleSpeed = 10
local pullAcceleration = 0.4
local maxVerticalPull = 30
local gravity = Vector3.new(0, -30, 0)
local delayBeforeLift = 1

local isJumpHeld = false
local isLeftHeld = false
local isRightHeld = false

-- Контроль траектории
local trajectoryControl = 2 -- Сила управления траекторией

-- Ссылки на боковые визуальные парты
local leftPart, rightPart

-- Определяем тип персонажа
local function getCharacterType()
    -- Проверяем, есть ли LowerTorso (R15) или Torso (R6)
    if character:FindFirstChild("LowerTorso") then
        return "R15"
    elseif character:FindFirstChild("Torso") then
        return "R6"
    else
        -- По умолчанию пробуем R15
        return "R15"
    end
end

local characterType = getCharacterType()

---------------------------------------------------------------------
--          Создание визуальных UPM-партов на поясе
---------------------------------------------------------------------
local function createGrappleParts()
    local torso
    
    if characterType == "R15" then
        torso = character:WaitForChild("LowerTorso")
    else -- R6
        torso = character:WaitForChild("Torso")
    end

    -- Левый блок
    leftPart = Instance.new("Part")
    leftPart.Name = "LeftGrapple"
    leftPart.Size = Vector3.new(1, 1, 4)
    leftPart.Color = Color3.new(0.1, 0.1, 0.1)
    leftPart.Transparency = 0.5
    leftPart.CanCollide = false
    leftPart.Anchored = false
    leftPart.Parent = character

    local leftWeld = Instance.new("Weld")
    leftWeld.Part0 = leftPart
    leftWeld.Part1 = torso
    
    if characterType == "R15" then
        leftWeld.C0 = CFrame.new(-1.5, 0, 0)
    else -- R6
        leftWeld.C0 = CFrame.new(-1.5, 0, 0)
    end
    
    leftWeld.Parent = leftPart

    -- Правый блок
    rightPart = Instance.new("Part")
    rightPart.Name = "RightGrapple"
    rightPart.Size = Vector3.new(1, 1, 4)
    rightPart.Color = Color3.new(0.1, 0.1, 0.1)
    rightPart.Transparency = 0.5
    rightPart.CanCollide = false
    rightPart.Anchored = false
    rightPart.Parent = character

    local rightWeld = Instance.new("Weld")
    rightWeld.Part0 = rightPart
    rightWeld.Part1 = torso
    
    if characterType == "R15" then
        rightWeld.C0 = CFrame.new(1.5, 0, 0)
    else -- R6
        rightWeld.C0 = CFrame.new(1.5, 0, 0)
    end
    
    rightWeld.Parent = rightPart
end

-- Вызываем создание партов
createGrappleParts()

---------------------------------------------------------------------
--          Роупы
---------------------------------------------------------------------
local leftRope = Instance.new("Part")
leftRope.Name = "LeftRope"
leftRope.Size = Vector3.new(0.2, 0.2, 1)
leftRope.Color = Color3.new(0.5, 0.5, 0.5)
leftRope.Anchored = true
leftRope.CanCollide = false
leftRope.Transparency = 1
leftRope.Parent = workspace

local rightRope = Instance.new("Part")
rightRope.Name = "RightRope"
rightRope.Size = Vector3.new(0.2, 0.2, 1)
rightRope.Color = Color3.new(0.5, 0.5, 0.5)
rightRope.Anchored = true
rightRope.CanCollide = false
rightRope.Transparency = 1
rightRope.Parent = workspace

---------------------------------------------------------------------
--          Звуки
---------------------------------------------------------------------
local grappleSound = Instance.new("Sound")
grappleSound.SoundId = "rbxassetid://85499836677246"
grappleSound.Volume = 1
grappleSound.Parent = rootPart

local pullSound = Instance.new("Sound")
pullSound.SoundId = "rbxassetid://88616029458431"
pullSound.Volume = 1
pullSound.Looped = true
pullSound.Parent = rootPart

---------------------------------------------------------------------
--          ФУНКЦИЯ ПОИСКА ТОЧКИ ЗАЦЕПА
---------------------------------------------------------------------
local function getGrapplePoint()
    local mouse = player:GetMouse()
    local origin = rootPart.Position
    local direction = (mouse.Hit.p - origin).Unit * 1000

    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {character}
    params.FilterType = Enum.RaycastFilterType.Exclude

    local result = workspace:Raycast(origin, direction, params)

    if not result then return nil, nil end
    if result.Position.Y < -10 then return nil, nil end
    
    -- Возвращаем точку и объект, в который попали
    return result.Position, result.Instance
end

---------------------------------------------------------------------
--           ОБНОВЛЕНИЕ ТОЧКИ ЦЕПЛЕНИЯ ДЛЯ ДВИЖУЩИХСЯ ОБЪЕКТОВ
---------------------------------------------------------------------
local function updateGrapplePointForMovingObject(grapplePoint, grappleObject, grappleOffset, isLeft)
    if not grappleObject or not grappleObject.Parent then
        return nil
    end
    
    -- Если объект имеет движущуюся часть (BasePart)
    if grappleObject:IsA("BasePart") then
        -- Вычисляем новую позицию точки относительно движущегося объекта
        local newPosition = grappleObject.CFrame:PointToWorldSpace(grappleOffset)
        
        -- Обновляем визуальную веревку
        local rope = isLeft and leftRope or rightRope
        local startPos = rootPart.Position
        local dist = (newPosition - startPos).Magnitude
        
        rope.Size = Vector3.new(0.2, 0.2, dist)
        rope.CFrame = CFrame.lookAt(startPos, newPosition) * CFrame.new(0, 0, -dist/2)
        rope.Transparency = 0.2
        
        return newPosition
    end
    
    return grapplePoint
end

---------------------------------------------------------------------
--           ЗАПУСК ГРАББЛИНГА
---------------------------------------------------------------------
local function startLeftGrapple()
    if isLeftGrappling then return end

    local point, object = getGrapplePoint()
    if not point then return end

    isLeftGrappling = true
    leftGrapplePoint = point
    leftGrappleObject = object
    
    -- Если цепляемся за объект, сохраняем относительное смещение
    if object and object:IsA("BasePart") then
        local objectCFrame = object.CFrame
        leftGrappleOffset = objectCFrame:PointToObjectSpace(point)
    end
    
    grappleSound:Play()
    pullSound:Play()

    task.wait(delayBeforeLift)
end

local function startRightGrapple()
    if isRightGrappling then return end

    local point, object = getGrapplePoint()
    if not point then return end

    isRightGrappling = true
    rightGrapplePoint = point
    rightGrappleObject = object
    
    -- Если цепляемся за объект, сохраняем относительное смещение
    if object and object:IsA("BasePart") then
        local objectCFrame = object.CFrame
        rightGrappleOffset = objectCFrame:PointToObjectSpace(point)
    end
    
    grappleSound:Play()
    pullSound:Play()

    task.wait(delayBeforeLift)
end

---------------------------------------------------------------------
--        ОСТАНОВКА ГРАББЛИНГА
---------------------------------------------------------------------
local function stopLeftGrapple()
    isLeftGrappling = false
    leftGrapplePoint = nil
    leftGrappleObject = nil
    leftGrappleOffset = nil
    pullSound:Stop()
end

local function stopRightGrapple()
    isRightGrappling = false
    rightGrapplePoint = nil
    rightGrappleObject = nil
    rightGrappleOffset = nil
    pullSound:Stop()
end

---------------------------------------------------------------------
--           ОБНОВЛЕНИЕ ВЕРЁВОК
---------------------------------------------------------------------
local function updateRopes()
    -- Обновляем левую веревку
    if isLeftGrappling and leftGrapplePoint then
        -- Если цепляемся за движущийся объект, обновляем точку
        if leftGrappleObject and leftGrappleOffset then
            leftGrapplePoint = updateGrapplePointForMovingObject(
                leftGrapplePoint, 
                leftGrappleObject, 
                leftGrappleOffset,
                true
            )
        end
        
        if leftGrapplePoint then
            local startPos = rootPart.Position
            local endPos = leftGrapplePoint
            local dist = (endPos - startPos).Magnitude

            leftRope.Size = Vector3.new(0.2, 0.2, dist)
            leftRope.CFrame = CFrame.lookAt(startPos, endPos) * CFrame.new(0, 0, -dist/2)
            leftRope.Transparency = 0.2
        end
    else
        leftRope.Transparency = 1
    end

    -- Обновляем правую веревку
    if isRightGrappling and rightGrapplePoint then
        -- Если цепляемся за движущийся объект, обновляем точку
        if rightGrappleObject and rightGrappleOffset then
            rightGrapplePoint = updateGrapplePointForMovingObject(
                rightGrapplePoint, 
                rightGrappleObject, 
                rightGrappleOffset,
                false
            )
        end
        
        if rightGrapplePoint then
            local startPos = rootPart.Position
            local endPos = rightGrapplePoint
            local dist = (endPos - startPos).Magnitude

            rightRope.Size = Vector3.new(0.2, 0.2, dist)
            rightRope.CFrame = CFrame.lookAt(startPos, endPos) * CFrame.new(0, 0, -dist/2)
            rightRope.Transparency = 0.2
        end
    else
        rightRope.Transparency = 1
    end
end

---------------------------------------------------------------------
--          ФИЗИКА ПРИТЯЖЕНИЯ С УПРАВЛЕНИЕМ ТРАЕКТОРИЕЙ
---------------------------------------------------------------------
local function applyGrappleForce(point, isLeft)
    local dir = (point - rootPart.Position).Unit
    local vertical = math.min(dir.Y * grappleSpeed, maxVerticalPull)
    local horizontal = Vector3.new(dir.X, 0, dir.Z) * grappleSpeed
    
    -- Базовое притяжение
    local force = (horizontal + Vector3.new(0, vertical, 0)) * pullAcceleration
    
    -- Управление траекторией с помощью A/D
    local trajectoryForce = Vector3.new(0, 0, 0)
    
    -- Вычисляем боковое направление (перпендикулярно направлению к точке)
    local forward = dir
    local right = Vector3.new(-forward.Z, 0, forward.X).Unit
    
    -- Применяем управление траекторией
    if isLeftHeld and isRightHeld then
        -- Если нажаты обе кнопки - нейтрально
    elseif isLeftHeld then
        trajectoryForce = -right * trajectoryControl
    elseif isRightHeld then
        trajectoryForce = right * trajectoryControl
    end
    
    -- Добавляем управление траекторией к общей силе
    force = force + trajectoryForce
    
    -- Проверяем, чтобы отклонение не было слишком большим
    local forceMagnitude = force.Magnitude
    if forceMagnitude > grappleSpeed * 1.5 then
        force = force.Unit * grappleSpeed * 1.5
    end
    
    if isJumpHeld then
        local mouse = player:GetMouse()
        local md = (mouse.Hit.p - rootPart.Position).Unit
        force = md * grappleSpeed * 1.2
    end

    rootPart.Velocity = rootPart.Velocity + gravity * runService.Heartbeat:Wait() + force
end

---------------------------------------------------------------------
--            ОСНОВНОЙ ЦИКЛ
---------------------------------------------------------------------
runService.Heartbeat:Connect(function()
    updateRopes()

    if isLeftGrappling and leftGrapplePoint then
        applyGrappleForce(leftGrapplePoint, true)
    end

    if isRightGrappling and rightGrapplePoint then
        applyGrappleForce(rightGrapplePoint, false)
    end
end)

---------------------------------------------------------------------
--          ВВОД
---------------------------------------------------------------------
userInputService.InputBegan:Connect(function(i, gp)
    if gp then return end

    if i.KeyCode == Enum.KeyCode.Z then
        startLeftGrapple()
    elseif i.KeyCode == Enum.KeyCode.E then
        startRightGrapple()
    elseif i.KeyCode == Enum.KeyCode.Space then
        isJumpHeld = true
    elseif i.KeyCode == Enum.KeyCode.A then
        isLeftHeld = true
    elseif i.KeyCode == Enum.KeyCode.D then
        isRightHeld = true
    end
end)

userInputService.InputEnded:Connect(function(i)
    if i.KeyCode == Enum.KeyCode.Z then
        stopLeftGrapple()
    elseif i.KeyCode == Enum.KeyCode.E then
        stopRightGrapple()
    elseif i.KeyCode == Enum.KeyCode.Space then
        isJumpHeld = false
    elseif i.KeyCode == Enum.KeyCode.A then
        isLeftHeld = false
    elseif i.KeyCode == Enum.KeyCode.D then
        isRightHeld = false
    end
end)

---------------------------------------------------------------------
--          ПЕРЕЗАГРУЗКА ПЕРСОНАЖА
---------------------------------------------------------------------
player.CharacterAdded:Connect(function(newChar)
    character = newChar
    humanoid = character:WaitForChild("Humanoid")
    rootPart = character:WaitForChild("HumanoidRootPart")
    
    -- Перенос звуков на нового персонажа
    grappleSound.Parent = rootPart
    pullSound.Parent = rootPart
    
    -- Обновляем тип персонажа
    characterType = getCharacterType()
    
    -- Пересоздание визуальных партов
    createGrappleParts()
    
    -- Перезагружаем веревки
    if leftRope and leftRope.Parent then
        leftRope:Destroy()
    end
    if rightRope and rightRope.Parent then
        rightRope:Destroy()
    end
    
    leftRope = Instance.new("Part")
    leftRope.Name = "LeftRope"
    leftRope.Size = Vector3.new(0.2, 0.2, 1)
    leftRope.Color = Color3.new(0.5, 0.5, 0.5)
    leftRope.Anchored = true
    leftRope.CanCollide = false
    leftRope.Transparency = 1
    leftRope.Parent = workspace

    rightRope = Instance.new("Part")
    rightRope.Name = "RightRope"
    rightRope.Size = Vector3.new(0.2, 0.2, 1)
    rightRope.Color = Color3.new(0.5, 0.5, 0.5)
    rightRope.Anchored = true
    rightRope.CanCollide = false
    rightRope.Transparency = 1
    rightRope.Parent = workspace
    
    -- Сбрасываем все состояния грабблинга
    isLeftGrappling = false
    isRightGrappling = false
    leftGrapplePoint = nil
    rightGrapplePoint = nil
    leftGrappleObject = nil
    rightGrappleObject = nil
    leftGrappleOffset = nil
    rightGrappleOffset = nil
    isJumpHeld = false
    isLeftHeld = false
    isRightHeld = false
    pullSound:Stop()
end)
