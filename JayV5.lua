--==================================================
-- JAY HUB | FLUENT MULTI-FEATURE HUB
-- ALL FEATURES HAVE ON/OFF TOGGLES
--==================================================

local Fluent = loadstring(game:HttpGet(
    "https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"
))()

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local Window = Fluent:CreateWindow({
    Title = "Jay Hub",
    SubTitle = "Multi Feature | Toggle Edition",
    TabWidth = 160,
    Size = UDim2.fromOffset(580, 460),
    Acrylic = true,
    Theme = "Dark",
    MinimizeKey = Enum.KeyCode.RightAlt
})

local Tabs = {
    Combat = Window:AddTab({
        Title = "Combat",
        Icon = "crosshair"
    }),

    Movement = Window:AddTab({
        Title = "Movement",
        Icon = "zap"
    }),

    Visuals = Window:AddTab({
        Title = "Visuals",
        Icon = "eye"
    }),

    World = Window:AddTab({
        Title = "World",
        Icon = "globe"
    }),

    SplitSecond = Window:AddTab({
        Title = "Split Second",
        Icon = "timer"
    }),

    Settings = Window:AddTab({
        Title = "Settings",
        Icon = "settings"
    })
}

--==================================================
-- FEATURE MANAGER
--==================================================

local ActiveFeatures = {}

local function SetFeature(name, enabled, source)

    if enabled then

        if ActiveFeatures[name] then
            return
        end

        local fn, err = loadstring(source)

        if not fn then
            Fluent:Notify({
                Title = name .. " Error",
                Content = tostring(err),
                Duration = 5
            })
            return
        end

        local success, cleanup = pcall(fn)

        if success then

            if type(cleanup) == "function" then
                ActiveFeatures[name] = cleanup
            else
                ActiveFeatures[name] = function() end
            end

            Fluent:Notify({
                Title = name,
                Content = "Enabled!",
                Duration = 3
            })

        else

            Fluent:Notify({
                Title = name .. " Error",
                Content = tostring(cleanup),
                Duration = 5
            })
        end

    else

        local cleanup = ActiveFeatures[name]

        if cleanup then

            ActiveFeatures[name] = nil

            local success, err = pcall(cleanup)

            Fluent:Notify({
                Title = name,
                Content = success and "Disabled!" or tostring(err),
                Duration = 3
            })
        end
    end
end

--==================================================
-- COMBAT: AIM ASSIST
--==================================================

-- shared FOV settings (read live by the features, set by the sliders)
local JayConfig = (getgenv and getgenv()) or _G
JayConfig.JayFOV = JayConfig.JayFOV or {Aim = 130, Snap = 130}
JayConfig.JayAutoShoot = false

local AimAssist = [==[

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("RunService")

local Player = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local Config = (getgenv and getgenv()) or _G
Config.JayFOV = Config.JayFOV or {Aim = 130, Snap = 130}

local FOV_RADIUS = Config.JayFOV.Aim
local MAX_DISTANCE = 750
local SMOOTHNESS = 0.90
local AIM_PART = "Head"

local Enabled = false
local HoldingAim = false
local CurrentTarget = nil

local Connections = {}

local GUI = Instance.new("ScreenGui")
GUI.Name = "JayAimAssist"
GUI.ResetOnSpawn = false
GUI.IgnoreGuiInset = true
GUI.Parent = Player:WaitForChild("PlayerGui")

-- FOV CIRCLE

local Circle = Instance.new("Frame")
Circle.Name = "FOVCircle"
Circle.Size = UDim2.fromOffset(
    FOV_RADIUS * 2,
    FOV_RADIUS * 2
)
Circle.AnchorPoint = Vector2.new(0.5, 0.5)
Circle.BackgroundTransparency = 1
Circle.Visible = false -- only shown while Q has the aim assist on
Circle.Parent = GUI

local Corner = Instance.new("UICorner")
Corner.CornerRadius = UDim.new(1, 0)
Corner.Parent = Circle

local Stroke = Instance.new("UIStroke")
Stroke.Color = Color3.fromRGB(255, 255, 255)
Stroke.Thickness = 1
Stroke.Parent = Circle

-- WALL CHECK COLOURS
local COLOR_IDLE = Color3.fromRGB(255, 255, 255) -- no target in the circle
local COLOR_CLEAR = Color3.fromRGB(0, 255, 0)    -- can hit them
local COLOR_BLOCKED = Color3.fromRGB(255, 0, 0)  -- something is in the way

-- TARGET FINDER

local function GetTarget()

    local Closest = nil
    local ShortestDistance = FOV_RADIUS

    local ViewportSize = Camera.ViewportSize
    local ScreenCenter = ViewportSize / 2

    local MyCharacter = Player.Character
    local MyRoot = MyCharacter
        and MyCharacter:FindFirstChild("HumanoidRootPart")

    if not MyRoot then
        return nil
    end

    for _, OtherPlayer in ipairs(Players:GetPlayers()) do

        if OtherPlayer ~= Player then

            local Character = OtherPlayer.Character

            local Humanoid = Character
                and Character:FindFirstChildOfClass("Humanoid")

            local Part = Character
                and Character:FindFirstChild(AIM_PART)

            local Root = Character
                and Character:FindFirstChild("HumanoidRootPart")

            if Humanoid and Humanoid.Health > 0
                and Part and Root then

                local WorldDistance =
                    (Root.Position - MyRoot.Position).Magnitude

                if WorldDistance <= MAX_DISTANCE then

                    local Position, Visible =
                        Camera:WorldToViewportPoint(Part.Position)

                    if Visible then

                        local Distance = (
                            Vector2.new(Position.X, Position.Y)
                            - ScreenCenter
                        ).Magnitude

                        if Distance < ShortestDistance then
                            ShortestDistance = Distance
                            Closest = Part
                        end
                    end
                end
            end
        end
    end

    return Closest
end

-- WALL CHECK
-- Casts from the camera to the target part. If the first solid thing hit
-- belongs to the target, they are clear; if it is anything else, blocked.
-- Invisible parts are skipped so they don't count as walls.

local function IsVisible(Part)

    local Character = Part and Part.Parent
    if not Character then return false end

    local Origin = Camera.CFrame.Position
    local Direction = Part.Position - Origin

    local Ignore = {}
    if Player.Character then
        Ignore[#Ignore + 1] = Player.Character
    end

    local Params = RaycastParams.new()
    Params.FilterType = Enum.RaycastFilterType.Exclude
    Params.IgnoreWater = true

    for _ = 1, 10 do

        Params.FilterDescendantsInstances = Ignore

        local Result = workspace:Raycast(Origin, Direction, Params)

        if not Result then
            return true
        end

        local Hit = Result.Instance

        if Hit:IsDescendantOf(Character) then
            return true
        end

        if Hit.Transparency >= 0.9 then
            Ignore[#Ignore + 1] = Hit
        else
            return false
        end
    end

    return false
end

-- INPUT

Connections[#Connections + 1] =
    UIS.InputBegan:Connect(function(Input, Processed)

        if Processed then return end

        if Input.KeyCode == Enum.KeyCode.Q then
            Enabled = not Enabled
            Circle.Visible = Enabled

            if not Enabled then
                HoldingAim = false
                CurrentTarget = nil
            end
        end

        if Input.UserInputType ==
            Enum.UserInputType.MouseButton2 then

            if Enabled and not HoldingAim then
                CurrentTarget = GetTarget()
                HoldingAim = true
            end
        end
    end)

Connections[#Connections + 1] =
    UIS.InputEnded:Connect(function(Input)

        if Input.UserInputType ==
            Enum.UserInputType.MouseButton2 then

            HoldingAim = false
            CurrentTarget = nil
        end
    end)

-- RENDER LOOP

Connections[#Connections + 1] =
    RS.RenderStepped:Connect(function()

        Camera = workspace.CurrentCamera

        if not Camera then return end

        -- live FOV slider
        local NewRadius = Config.JayFOV.Aim
        if NewRadius ~= FOV_RADIUS then
            FOV_RADIUS = NewRadius
            Circle.Size = UDim2.fromOffset(
                FOV_RADIUS * 2,
                FOV_RADIUS * 2
            )
        end

        -- ALIGN WITH SHIFT-LOCK CROSSHAIR
        local Center = Camera.ViewportSize / 2

        Circle.Position = UDim2.fromOffset(
            Center.X,
            Center.Y
        )

        -- WALL CHECK COLOUR
        if Enabled then

            local CheckPart = CurrentTarget
            if not (HoldingAim and CheckPart and CheckPart.Parent) then
                CheckPart = GetTarget()
            end

            if CheckPart then
                Stroke.Color = IsVisible(CheckPart)
                    and COLOR_CLEAR or COLOR_BLOCKED
            else
                Stroke.Color = COLOR_IDLE
            end
        end

        if not Enabled or not HoldingAim then
            return
        end

        local Target = CurrentTarget

        if Target and Target.Parent then

            local TargetCFrame = CFrame.lookAt(
                Camera.CFrame.Position,
                Target.Position
            )

            Camera.CFrame = Camera.CFrame:Lerp(
                TargetCFrame,
                SMOOTHNESS
            )
        else
            CurrentTarget = nil
            HoldingAim = false
        end
    end)

print("Aim Assist Enabled")

return function()

    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end

    GUI:Destroy()

    HoldingAim = false
    CurrentTarget = nil
end

]==]

Tabs.Combat:AddToggle("AimAssist", {
    Title = "Aim Assist",
    Description = "Q toggle | Hold right click to aim",
    Default = false,

    Callback = function(Value)
        SetFeature("Aim Assist", Value, AimAssist)
    end
})

Tabs.Combat:AddSlider("AimAssistFOV", {
    Title = "Aim Assist FOV",
    Description = "Size of the Aim Assist circle",
    Default = JayConfig.JayFOV.Aim,
    Min = 30,
    Max = 400,
    Rounding = 0,

    Callback = function(Value)
        JayConfig.JayFOV.Aim = Value
    end
})


--==================================================
-- COMBAT: SNAP AIMBOT (snaps on shoot)
--==================================================

local SnapAimbot = [==[

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("RunService")

local Player = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Mouse = Player:GetMouse()
local CAS = game:GetService("ContextActionService")

local Config = (getgenv and getgenv()) or _G
Config.JayFOV = Config.JayFOV or {Aim = 130, Snap = 130}

local FOV_RADIUS = Config.JayFOV.Snap
local MAX_DISTANCE = 750
local HOLD_TIME = 0.12     -- stay locked this long after a click so the shot lands
local WALL_CHECK = false   -- true = only snap to players you can actually hit

local Enabled = false   -- toggled with Q
local HoldingFire = false
local SnapTarget = nil
local SnapUntil = 0

local Connections = {}

local GUI = Instance.new("ScreenGui")
GUI.Name = "JaySnapAimbot"
GUI.ResetOnSpawn = false
GUI.IgnoreGuiInset = true
GUI.Parent = Player:WaitForChild("PlayerGui")

-- FOV CIRCLE

local Circle = Instance.new("Frame")
Circle.Name = "SnapFOVCircle"
Circle.Visible = false
Circle.Size = UDim2.fromOffset(FOV_RADIUS * 2, FOV_RADIUS * 2)
Circle.AnchorPoint = Vector2.new(0.5, 0.5)
Circle.BackgroundTransparency = 1
Circle.Parent = GUI

local Corner = Instance.new("UICorner")
Corner.CornerRadius = UDim.new(1, 0)
Corner.Parent = Circle

local Stroke = Instance.new("UIStroke")
Stroke.Color = Color3.fromRGB(255, 255, 255)
Stroke.Thickness = 1
Stroke.Parent = Circle

local COLOR_IDLE = Color3.fromRGB(255, 255, 255)
local COLOR_CLEAR = Color3.fromRGB(0, 255, 0)
local COLOR_BLOCKED = Color3.fromRGB(255, 0, 0)

-- highlights the player the shot is going to snap onto
local Highlight = Instance.new("Highlight")
Highlight.Name = "SnapTargetHighlight"
Highlight.FillTransparency = 0.6
Highlight.OutlineTransparency = 0
Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
Highlight.Adornee = nil
Highlight.Parent = GUI

-- BODY PARTS (R15 + R6), checked in this order. The first one that is
-- showing wins, so head > torso > arms > legs. If only an arm is sticking
-- out from behind a wall, that arm gets targeted.

local BODY_PARTS = {
    "Head",
    "UpperTorso", "Torso", "LowerTorso",
    "RightUpperArm", "LeftUpperArm", "RightLowerArm", "LeftLowerArm",
    "RightHand", "LeftHand", "Right Arm", "Left Arm",
    "RightUpperLeg", "LeftUpperLeg", "RightLowerLeg", "LeftLowerLeg",
    "RightFoot", "LeftFoot", "Right Leg", "Left Leg",
}

-- WALL CHECK
-- Casts from the camera to a point on the target. Reaching the target's own
-- character first means it is showing; hitting anything solid first means
-- it is blocked. Near-invisible parts are skipped so they don't count.

local function RayReaches(Character, WorldPoint)

    local Origin = Camera.CFrame.Position
    local Direction = WorldPoint - Origin

    local Ignore = {}
    if Player.Character then
        Ignore[#Ignore + 1] = Player.Character
    end

    local Params = RaycastParams.new()
    Params.FilterType = Enum.RaycastFilterType.Exclude
    Params.IgnoreWater = true

    for _ = 1, 10 do

        Params.FilterDescendantsInstances = Ignore

        local Result = workspace:Raycast(Origin, Direction, Params)

        if not Result then
            return true
        end

        local Hit = Result.Instance

        if Hit:IsDescendantOf(Character) then
            return true
        end

        if Hit.Transparency >= 0.9 then
            Ignore[#Ignore + 1] = Hit
        else
            return false
        end
    end

    return false
end

-- Tries the middle of a body part and 6 points around it, so a part that is
-- only half showing (or just its edge) still counts. Returns the offset
-- (in the part's own space) of a showing point, or nil if all are blocked.

local function VisibleOffset(Character, Part)

    local S = Part.Size * 0.4

    local Offsets = {
        Vector3.zero,
        Vector3.new(S.X, 0, 0), Vector3.new(-S.X, 0, 0),
        Vector3.new(0, S.Y, 0), Vector3.new(0, -S.Y, 0),
        Vector3.new(0, 0, S.Z), Vector3.new(0, 0, -S.Z),
    }

    for _, Offset in ipairs(Offsets) do
        if RayReaches(Character, Part.CFrame:PointToWorldSpace(Offset)) then
            return Offset
        end
    end

    return nil
end

-- Picks the best body part of ONE character.
-- MaxScreenDistance = only consider parts inside the circle (nil = anywhere)
-- Returns {Part, Offset, Visible, Character, Dist} or nil.

local function PickPart(Character, MaxScreenDistance)

    local Center = Camera.ViewportSize / 2
    local Blocked = nil

    for _, Name in ipairs(BODY_PARTS) do

        local Part = Character:FindFirstChild(Name)

        if Part and Part:IsA("BasePart") then

            local Dist = 0
            local Allowed = true

            if MaxScreenDistance then
                local Pos, OnScreen =
                    Camera:WorldToViewportPoint(Part.Position)
                Dist = (Vector2.new(Pos.X, Pos.Y) - Center).Magnitude
                Allowed = OnScreen and Dist <= MaxScreenDistance
            end

            if Allowed then

                local Offset = VisibleOffset(Character, Part)

                if Offset then
                    return {
                        Part = Part,
                        Offset = Offset,
                        Visible = true,
                        Character = Character,
                        Dist = Dist,
                    }
                end

                if not Blocked or Dist < Blocked.Dist then
                    Blocked = {
                        Part = Part,
                        Offset = Vector3.zero,
                        Visible = false,
                        Character = Character,
                        Dist = Dist,
                    }
                end
            end
        end
    end

    return Blocked
end

-- TARGET FINDER
-- Closest player to the crosshair that has any body part showing inside the
-- circle. If nobody is showing, returns the closest blocked one (red).

local function GetTarget()

    local BestVisible = nil
    local BestBlocked = nil

    local MyCharacter = Player.Character
    local MyRoot = MyCharacter
        and MyCharacter:FindFirstChild("HumanoidRootPart")

    if not MyRoot then
        return nil
    end

    for _, OtherPlayer in ipairs(Players:GetPlayers()) do

        if OtherPlayer ~= Player then

            local Character = OtherPlayer.Character

            local Humanoid = Character
                and Character:FindFirstChildOfClass("Humanoid")

            local Root = Character
                and Character:FindFirstChild("HumanoidRootPart")

            if Humanoid and Humanoid.Health > 0 and Root
                and (Root.Position - MyRoot.Position).Magnitude
                    <= MAX_DISTANCE then

                local Found = PickPart(Character, FOV_RADIUS)

                if Found then
                    if Found.Visible then
                        if not BestVisible
                            or Found.Dist < BestVisible.Dist then
                            BestVisible = Found
                        end
                    elseif not BestBlocked
                        or Found.Dist < BestBlocked.Dist then
                        BestBlocked = Found
                    end
                end
            end
        end
    end

    return BestVisible or BestBlocked
end

local function AimPoint(Target)
    return Target.Part.CFrame:PointToWorldSpace(Target.Offset)
end

local function SnapTo(Target)
    if Target and Target.Part and Target.Part.Parent and Camera then
        Camera.CFrame = CFrame.lookAt(
            Camera.CFrame.Position,
            AimPoint(Target)
        )
    end
end

-- SHOOT = SNAP (the snap happens BEFORE the game sees the click)
-- The click is caught with a very high priority ContextActionService
-- binding, so our code runs ahead of the game's own shoot handler. It
-- returns Pass, so the click still goes through to the game afterwards.

local function OnFire()

    if not Enabled then return end

    HoldingFire = true

    local Target = GetTarget()

    if Target and (Target.Visible or not WALL_CHECK) then
        SnapTarget = Target
        SnapUntil = os.clock() + HOLD_TIME
        SnapTo(Target)
    end
end

-- Q TOGGLE (same key as the Aim Assist)

Connections[#Connections + 1] = UIS.InputBegan:Connect(function(Input, Processed)

    if Processed then return end

    if Input.KeyCode == Enum.KeyCode.Q then

        Enabled = not Enabled
        Circle.Visible = Enabled

        if not Enabled then
            HoldingFire = false
            SnapTarget = nil
            Highlight.Adornee = nil
        end
    end
end)

local FIRE_ACTION = "JaySnapAimbotFire"

CAS:BindActionAtPriority(FIRE_ACTION, function(_, State)

    if State == Enum.UserInputState.Begin then
        OnFire()
    elseif State == Enum.UserInputState.End
        or State == Enum.UserInputState.Cancel then
        HoldingFire = false
    end

    return Enum.ContextActionResult.Pass
end, false, 10000, Enum.UserInputType.MouseButton1)

-- backup in case the binding is ever bypassed
Connections[#Connections + 1] = Mouse.Button1Down:Connect(OnFire)

Connections[#Connections + 1] = Mouse.Button1Up:Connect(function()
    HoldingFire = false
end)

-- RENDER LOOP

-- AUTO SHOOT (fires as soon as the circle goes green)

local VIM = game:GetService("VirtualInputManager")
local AUTO_SHOOT_DELAY = 0.12 -- seconds between automatic shots
local LastAutoShot = 0

local ClickFn = mouse1click or (getgenv and getgenv().mouse1click)

local function AutoShoot()

    if os.clock() - LastAutoShot < AUTO_SHOOT_DELAY then return end
    if UIS:GetFocusedTextBox() then return end

    LastAutoShot = os.clock()

    if ClickFn then
        pcall(ClickFn)
    else
        pcall(function()
            local Pos = UIS:GetMouseLocation()
            VIM:SendMouseButtonEvent(Pos.X, Pos.Y, 0, true, game, 0)
            VIM:SendMouseButtonEvent(Pos.X, Pos.Y, 0, false, game, 0)
        end)
    end
end

-- Bound just after the default camera update, so our camera snap is the
-- last write each frame and the camera script can't undo it.
local STEP_NAME = "JaySnapAimbotStep"

RS:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function()

    Camera = workspace.CurrentCamera
    if not Camera then return end

    -- live FOV slider
    local NewRadius = Config.JayFOV.Snap
    if NewRadius ~= FOV_RADIUS then
        FOV_RADIUS = NewRadius
        Circle.Size = UDim2.fromOffset(FOV_RADIUS * 2, FOV_RADIUS * 2)
    end

    local Center = Camera.ViewportSize / 2
    Circle.Position = UDim2.fromOffset(Center.X, Center.Y)

    if not Enabled then
        Highlight.Adornee = nil
        return
    end

    -- Which target are we looking at this frame?
    -- While locked on, keep re-checking that same player so we move to
    -- whichever part of them is showing right now.
    local Current = nil

    if SnapTarget then

        local Humanoid = SnapTarget.Character
            and SnapTarget.Character:FindFirstChildOfClass("Humanoid")

        if SnapTarget.Part.Parent and Humanoid and Humanoid.Health > 0
            and (HoldingFire or os.clock() < SnapUntil) then

            SnapTarget = PickPart(SnapTarget.Character, nil) or SnapTarget
            Current = SnapTarget
        else
            SnapTarget = nil
        end
    end

    if not Current then
        Current = GetTarget()
    end

    -- colour: green = something is showing, red = blocked, white = nobody
    if Current then
        local Colour = Current.Visible and COLOR_CLEAR or COLOR_BLOCKED
        Stroke.Color = Colour
        Highlight.Adornee = Current.Character
        Highlight.FillColor = Colour
        Highlight.OutlineColor = Colour

        if Colour == COLOR_CLEAR and Config.JayAutoShoot == true then
            AutoShoot()
        end
    else
        Stroke.Color = COLOR_IDLE
        Highlight.Adornee = nil
    end

    -- stay on the target while the shot goes off / while the button is held
    if SnapTarget then
        SnapTo(SnapTarget)
    end
end)

print("Snap Aimbot Enabled")

return function()

    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end

    pcall(function() CAS:UnbindAction(FIRE_ACTION) end)
    pcall(function() RS:UnbindFromRenderStep(STEP_NAME) end)

    GUI:Destroy()

    HoldingFire = false
    SnapTarget = nil
end

]==]

Tabs.Combat:AddToggle("SnapAimbot", {
    Title = "Aimbot (Snap on Shoot)",
    Description = "Q toggle | Left click snaps to the player in the FOV circle",
    Default = false,

    Callback = function(Value)
        SetFeature("Snap Aimbot", Value, SnapAimbot)
    end
})

Tabs.Combat:AddSlider("SnapAimbotFOV", {
    Title = "Snap Aimbot FOV",
    Description = "Size of the Snap Aimbot circle",
    Default = JayConfig.JayFOV.Snap,
    Min = 30,
    Max = 400,
    Rounding = 0,

    Callback = function(Value)
        JayConfig.JayFOV.Snap = Value
    end
})

Tabs.Combat:AddToggle("SnapAutoShoot", {
    Title = "Snap Auto Shoot",
    Description = "Fires automatically as soon as the Snap circle goes green",
    Default = false,

    Callback = function(Value)
        JayConfig.JayAutoShoot = Value
    end
})


--==================================================
-- COMBAT: ALWAYS HIT TO HEAD
-- Original hit-to-head logic, integrated with Jay Hub's
-- toggle system. The keybind toggles the same UI option.
--==================================================

local AlwaysHitToHead = [==[

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer

local m = math.huge
local cp = nil
local player = LP
local mouse = player:GetMouse()
local hold = nil
local con = {}
local enabled1 = true

table.insert(con, mouse.Button1Down:Connect(function()
    hold = true
end))

table.insert(con, mouse.Button1Up:Connect(function()
    hold = false
end))

-- Mobile support
local touchStarted = UIS.TouchStarted:Connect(function()
    hold = true
end)
table.insert(con, touchStarted)

local touchEnded = UIS.TouchEnded:Connect(function()
    hold = false
end)
table.insert(con, touchEnded)

task.spawn(function()
    while enabled1 do
        if not hold then task.wait(.1); continue end
        m = math.huge
        cp = nil
        if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then task.wait(.1); continue end
        for i, v in next, Players:GetPlayers() do
            if not v.Character or not v.Character:FindFirstChild("HumanoidRootPart") or v == LP then task.wait(.1); continue end
            local dis = (player.Character:FindFirstChild("HumanoidRootPart").Position - v.Character:FindFirstChild("HumanoidRootPart").Position).Magnitude
            if dis < m then
                m = dis
                cp = v.Character:FindFirstChild("Head")
            end
        end

        local Event = player.Character and player.Character:FindFirstChild("Fists") and player.Character.Fists:FindFirstChild("fistremote")
        local Event2 = player.Character and player.Character:FindFirstChild("Knife") and player.Character:FindFirstChild("Knife"):FindFirstChild("RemoteEvent")
        if not cp then task.wait(.1); continue end
        if Event then
            Event:FireServer("lmb")
            Event:FireServer("part", cp, cp.Position, Vector3.new(1, 0, 0))
        end
        if Event2 then
            Event2:FireServer("2", cp)
        end
        task.wait(.1)
    end
end)

return function()
    enabled1 = false
    for i, v in pairs(con) do
        if v then
            v:Disconnect()
        end
    end
    table.clear(con)
    hold = nil
end

]==]

local AlwaysHitToHeadEnabled = false

local AlwaysHitToHeadToggle = Tabs.Combat:AddToggle("AlwaysHitToHead", {
    Title = "OP Murd Knife",
    Description = "Hold left click or touch the screen; targets the nearest player's head",
    Default = false,

    Callback = function(Value)
        AlwaysHitToHeadEnabled = Value
        SetFeature("OP Murd Knife", Value, AlwaysHitToHead)
    end
})

local AlwaysHitToHeadKeybind = Tabs.Combat:AddKeybind("AlwaysHitToHeadKeybind", {
    Title = "OP Murd Knife Keybind",
    Description = "Can be used to crit with fists as well. Press to toggle; you can change this key.",
    Mode = "Toggle",
    Default = "F5"
})

AlwaysHitToHeadKeybind:OnClick(function()
    AlwaysHitToHeadToggle:SetValue(not AlwaysHitToHeadEnabled)
end)

--==================================================
-- MOVEMENT: INFINITE SPRINT
--==================================================

local InfiniteSprint = [==[

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("RunService")
local RepStorage = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer

local SPEED = 28
local NORMAL_SPEED = 16

-- the game's own animation player + sprint state
local AnimPlayer, Bus
pcall(function() AnimPlayer = require(RepStorage.Modules.AnimationPlayer) end)
pcall(function() Bus = require(RepStorage.Modules.SharedBus) end)

local Sprinting = false
local Track = nil
local Connections = {}

local function StopAnim()
    if Track and AnimPlayer then
        pcall(function() AnimPlayer.Stop(Track, 0.15) end)
    end
    Track = nil
end

local function StopSprint()
    Sprinting = false
    StopAnim()

    local Character = LP.Character
    local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
    if Humanoid then
        Humanoid.WalkSpeed = NORMAL_SPEED
    end
end

Connections[#Connections + 1] = UIS.InputBegan:Connect(function(Input, Processed)
    if Processed then return end
    if Input.KeyCode == Enum.KeyCode.LeftShift then
        Sprinting = true
    end
end)

Connections[#Connections + 1] = UIS.InputEnded:Connect(function(Input)
    if Input.KeyCode == Enum.KeyCode.LeftShift then
        StopSprint()
    end
end)

-- Keep speed, and keep the game's real SprintRun animation playing after
-- the game cancels its own sprint when stamina hits zero.
Connections[#Connections + 1] = RS.Heartbeat:Connect(function()
    if not Sprinting then return end

    local Character = LP.Character
    local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
    if not Humanoid then return end

    Humanoid.WalkSpeed = SPEED

    local GameSprinting = Bus and Bus.IsSprinting and Bus.IsSprinting() == true
    local Moving = Humanoid.MoveDirection.Magnitude > 0.05

    if GameSprinting then
        StopAnim() -- the game is already animating it
    elseif Moving and AnimPlayer then
        if not Track then
            pcall(function()
                Track = AnimPlayer.Play(Humanoid, "SprintRun", {
                    looped = true,
                    priority = Enum.AnimationPriority.Movement,
                })
            end)
        end
    else
        StopAnim()
    end
end)

Connections[#Connections + 1] = LP.CharacterAdded:Connect(function()
    Track = nil
end)

print("Infinite Sprint Enabled")

return function()
    StopSprint()
    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end
    table.clear(Connections)
end

]==]

local InfiniteSprintEnabled = false
local InfiniteSprintToggle = Tabs.Movement:AddToggle("InfiniteSprint", {
    Title = "Infinite Sprint",
    Description = "Hold Left Shift to sprint",
    Default = false,
    Callback = function(Value)
        InfiniteSprintEnabled = Value
        SetFeature("Infinite Sprint", Value, InfiniteSprint)
    end
})
local InfiniteSprintKeybind = Tabs.Movement:AddKeybind("InfiniteSprintKeybind", {
    Title = "Infinite Sprint Keybind", Description = "Toggle Infinite Sprint. Changeable key.",
    Mode = "Toggle", Default = "R"
})
InfiniteSprintKeybind:OnClick(function() InfiniteSprintToggle:SetValue(not InfiniteSprintEnabled) end)

--==================================================
-- MOVEMENT: ANTI RAGDOLL
--==================================================

local AntiRagdoll = [==[

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local Connections = {}
local Humanoids = {}

local function Setup(Character)

    local Humanoid = Character:WaitForChild("Humanoid")

    Humanoid:SetStateEnabled(
        Enum.HumanoidStateType.Ragdoll, false
    )

    Humanoid:SetStateEnabled(
        Enum.HumanoidStateType.FallingDown, false
    )

    Humanoids[#Humanoids + 1] = Humanoid

    Connections[#Connections + 1] =
        Humanoid.StateChanged:Connect(function(_, NewState)

            if NewState == Enum.HumanoidStateType.Ragdoll
            or NewState == Enum.HumanoidStateType.FallingDown
            or NewState == Enum.HumanoidStateType.PlatformStanding then

                Humanoid:ChangeState(
                    Enum.HumanoidStateType.GettingUp
                )
            end
        end)
end

if LP.Character then
    Setup(LP.Character)
end

Connections[#Connections + 1] =
    LP.CharacterAdded:Connect(Setup)

return function()

    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end

    for _, Humanoid in ipairs(Humanoids) do
        if Humanoid.Parent then
            Humanoid:SetStateEnabled(
                Enum.HumanoidStateType.Ragdoll, true
            )

            Humanoid:SetStateEnabled(
                Enum.HumanoidStateType.FallingDown, true
            )
        end
    end
end

]==]

-- Anti Ragdoll toggle and its changeable keybind

local AntiRagdollEnabled = false

local AntiRagdollToggle = Tabs.Movement:AddToggle("AntiRagdoll", {
    Title = "Anti Ragdoll",
    Description = "Prevent ragdoll and falling down",
    Default = false,

    Callback = function(Value)
        AntiRagdollEnabled = Value
        SetFeature("Anti Ragdoll", Value, AntiRagdoll)
    end
})

local AntiRagdollKeybind = Tabs.Movement:AddKeybind("AntiRagdollKeybind", {
    Title = "Anti Ragdoll Keybind",
    Description = "Press to toggle Anti Ragdoll. You can change this key.",
    Mode = "Toggle",
    Default = "V"
})

AntiRagdollKeybind:OnClick(function()
    AntiRagdollToggle:SetValue(not AntiRagdollEnabled)
end)

--==================================================
-- VISUALS: MINEFIELD DEBUG ESP
--==================================================

local MinefieldESP = [==[

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local GameFolder = Remotes and Remotes:FindFirstChild("Game")
local Remote = GameFolder and GameFolder:FindFirstChild("MinefieldMines")

local Connections = {}

local MarkerFolder = Instance.new("Folder")
MarkerFolder.Name = "JayMineDebug"
MarkerFolder.Parent = workspace

local CurrentLayout = nil
local Hidden = false

local function ClearMarkers()
    MarkerFolder:ClearAllChildren()
end

local function HighlightMines(Layout)

    ClearMarkers()

    if not Layout or not Layout.mines then
        return
    end

    for _, Mine in ipairs(Layout.mines) do

        local ID = Mine[1]
        local X = Mine[2]
        local Z = Mine[3]

        local Marker = Instance.new("Part")

        Marker.Name = "Mine_" .. tostring(ID)
        Marker.Shape = Enum.PartType.Ball
        Marker.Size = Vector3.new(2.5, 2.5, 2.5)

        Marker.Position = Vector3.new(
            X,
            Layout.floorY + 2,
            Z
        )

        Marker.Anchored = true
        Marker.CanCollide = false
        Marker.CanTouch = false
        Marker.CanQuery = false

        Marker.Material = Enum.Material.Neon
        Marker.Color = Color3.fromRGB(255, 0, 0)
        Marker.Parent = MarkerFolder

        local Highlight = Instance.new("Highlight")
        Highlight.Adornee = Marker
        Highlight.DepthMode =
            Enum.HighlightDepthMode.AlwaysOnTop

        Highlight.FillColor = Color3.fromRGB(255, 0, 0)
        Highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
        Highlight.Parent = Marker

        local Billboard = Instance.new("BillboardGui")
        Billboard.Adornee = Marker
        Billboard.Size = UDim2.fromOffset(100, 30)
        Billboard.AlwaysOnTop = true
        Billboard.Parent = Marker

        local Text = Instance.new("TextLabel")
        Text.Size = UDim2.fromScale(1, 1)
        Text.BackgroundTransparency = 1
        Text.Text = "MINE " .. tostring(ID)
        Text.TextColor3 = Color3.new(1, 1, 1)
        Text.TextStrokeTransparency = 0
        Text.TextScaled = true
        Text.Parent = Billboard
    end
end

if not Remote then
    warn("Minefield remote was not found")
else

    Connections[#Connections + 1] =
        Remote.OnClientEvent:Connect(function(Action, Data)

            if Action == "layout" then

                CurrentLayout = Data

                if Hidden then
                    HighlightMines(CurrentLayout)
                else
                    ClearMarkers()
                end

            elseif Action == "hidden" then

                Hidden = true
                HighlightMines(CurrentLayout)

            elseif Action == "clear" then

                Hidden = false
                CurrentLayout = nil
                ClearMarkers()
            end
        end)
end

return function()

    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end

    MarkerFolder:Destroy()
end

]==]

Tabs.Visuals:AddToggle("MinefieldESP", {
    Title = "Minefield Debug ESP",
    Description = "Authorized minefield debug markers",
    Default = false,

    Callback = function(Value)
        SetFeature("Minefield Debug ESP", Value, MinefieldESP)
    end
})

--==================================================
-- VISUALS: WHITE PLAYER ESP
--==================================================

local WhiteESP = [==[

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local Connections = {}
local Highlights = {}

local function HighlightCharacter(Player, Character)

    if Player == LocalPlayer then
        return
    end

    local Old = Character:FindFirstChild("WhiteESP")

    if Old then
        Old:Destroy()
    end

    local Highlight = Instance.new("Highlight")

    Highlight.Name = "WhiteESP"
    Highlight.Adornee = Character

    Highlight.FillTransparency = 1
    Highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    Highlight.OutlineTransparency = 0

    Highlight.DepthMode =
        Enum.HighlightDepthMode.AlwaysOnTop

    Highlight.Parent = Character

    Highlights[#Highlights + 1] = Highlight
end

local function SetupPlayer(Player)

    if Player.Character then
        HighlightCharacter(Player, Player.Character)
    end

    Connections[#Connections + 1] =
        Player.CharacterAdded:Connect(function(Character)
            HighlightCharacter(Player, Character)
        end)
end

for _, Player in ipairs(Players:GetPlayers()) do
    SetupPlayer(Player)
end

Connections[#Connections + 1] =
    Players.PlayerAdded:Connect(SetupPlayer)

return function()

    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end

    for _, Highlight in ipairs(Highlights) do
        if Highlight.Parent then
            Highlight:Destroy()
        end
    end
end

]==]


-- PLAYER ESP: WHITE OUTLINE, NAME, AND AVATAR-SCALED HEALTH BAR (3 separate toggles)
-- * The health bar is as tall as the avatar is on screen, so it stays
--   "true" to the avatar at any distance.
-- * The name and HP text keep the same readable size at any distance.
-- three independent switches, read live by the ESP loop
JayConfig.JayPlayerESP = {Outline = false, Name = false, Health = false}

local PlayerInfoESP = [==[
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

local Config = (getgenv and getgenv()) or _G

-- Roblox only draws 31 Highlights at once (across ALL features). Only the
-- closest players get an outline; everyone keeps their name + health bar.
-- To stop outlines flickering on/off when two players are almost the same
-- distance, a player must be inside the closest OUTLINE_JOIN to GET an
-- outline, but keeps it until they fall outside the closest OUTLINE_KEEP.
-- (OUTLINE_KEEP is the most that can ever be outlined, kept under 31.)
local OUTLINE_JOIN = 22
local OUTLINE_KEEP = 28
local GRACE = 0.3 -- seconds a player can briefly "disappear" (streaming,
                  -- respawn) before their outline is switched off

local BAR_WIDTH = 4        -- fixed thickness of the health bar
local MIN_BAR_HEIGHT = 14  -- so the bar is still visible very far away
local NAME_SIZE = 16       -- fixed text sizes (never change with distance)
local HP_SIZE = 12

-- if the hub was re-executed, shut the old copy down first
if Config.JayPlayerESPCleanup then
    pcall(Config.JayPlayerESPCleanup)
    Config.JayPlayerESPCleanup = nil
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Parent = PlayerGui
if gethui then
    local Success, Result = pcall(gethui)
    if Success and Result then
        Parent = Result
    end
end

for _, Place in ipairs({PlayerGui, Parent}) do
    for _, Name in ipairs({"JayPlayerESP", "JayPlayerInfoESP"}) do
        local Existing = Place:FindFirstChild(Name)
        if Existing then
            Existing:Destroy()
        end
    end
end

local Gui = Instance.new("ScreenGui")
Gui.Name = "JayPlayerESP"
Gui.IgnoreGuiInset = true
Gui.ResetOnSpawn = false
Gui.DisplayOrder = 50
Gui.Parent = Parent

local Entries = {}

local function MakeLabel(Size, Text, Alignment)
    local Label = Instance.new("TextLabel")
    Label.BackgroundTransparency = 1
    Label.TextColor3 = Color3.new(1, 1, 1)
    Label.TextStrokeTransparency = 0
    Label.Font = Enum.Font.SourceSansBold
    Label.TextSize = Size
    Label.Text = Text or ""
    Label.TextXAlignment = Alignment or Enum.TextXAlignment.Center
    Label.Visible = false
    Label.Parent = Gui
    return Label
end

local function HideEntry(E)
    E.Bar.Visible = false
    E.NameLabel.Visible = false
    E.HPLabel.Visible = false
    if E.Highlight then
        E.Highlight.Enabled = false
    end
end

local function Remove(Player)

    local E = Entries[Player]

    if E then
        for _, Object in ipairs({E.Bar, E.NameLabel, E.HPLabel, E.Highlight}) do
            if Object then
                Object:Destroy()
            end
        end
        Entries[Player] = nil
    end
end

local function Setup(Player)

    if Player == LocalPlayer then return end

    Remove(Player)

    -- clear outlines left behind by older versions of this feature
    local OldCharacter = Player.Character
    if OldCharacter then
        for _, Old in ipairs(OldCharacter:GetDescendants()) do
            if Old.Name == "JayPlayerInfoESP" or Old.Name == "JayPlayerNameESP"
                or Old.Name == "JayPlayerHealthESP"
                or Old.Name == "JayPlayerWhiteOutline" then
                Old:Destroy()
            end
        end
    end

    local E = {Player = Player}
    Entries[Player] = E

    E.NameLabel = MakeLabel(NAME_SIZE, Player.Name)
    E.HPLabel = MakeLabel(HP_SIZE, "", Enum.TextXAlignment.Right)

    E.Bar = Instance.new("Frame")
    E.Bar.Name = "HealthBarBack"
    E.Bar.BorderSizePixel = 0
    E.Bar.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
    E.Bar.Visible = false
    E.Bar.Parent = Gui

    E.Fill = Instance.new("Frame")
    E.Fill.Name = "HealthFill"
    E.Fill.AnchorPoint = Vector2.new(0, 1)
    E.Fill.Position = UDim2.new(0, 0, 1, 0)
    E.Fill.Size = UDim2.new(1, 0, 1, 0)
    E.Fill.BorderSizePixel = 0
    E.Fill.Parent = E.Bar
end

local function HealthColor(Ratio)

    local Red, Green

    if Ratio >= 0.5 then
        Red = 255 * (1 - (Ratio - 0.5) * 2)
        Green = 255
    elseif Ratio >= 0.25 then
        Red = 255
        Green = 128 + (Ratio - 0.25) * 508
    else
        Red = 255
        Green = Ratio / 0.25 * 128
    end

    return Color3.fromRGB(Red, Green, 0)
end

-- Real top and bottom of the avatar in world space (body parts only, so a
-- held tool doesn't stretch it). Uses each part's true vertical extent, so
-- it still works when the avatar is rotated or crouching.
local function AvatarExtents(Character)

    local Top, Bottom = -math.huge, math.huge

    for _, Part in ipairs(Character:GetChildren()) do

        if Part:IsA("BasePart") and Part.Name ~= "HumanoidRootPart" then

            local CF = Part.CFrame
            local Size = Part.Size

            local HalfY = math.abs(CF.RightVector.Y) * Size.X / 2
                + math.abs(CF.UpVector.Y) * Size.Y / 2
                + math.abs(CF.LookVector.Y) * Size.Z / 2

            if CF.Position.Y + HalfY > Top then
                Top = CF.Position.Y + HalfY
            end

            if CF.Position.Y - HalfY < Bottom then
                Bottom = CF.Position.Y - HalfY
            end
        end
    end

    return Top, Bottom
end

-- ONE loop for everyone
local Step = RunService.RenderStepped:Connect(function()

    local Camera = workspace.CurrentCamera
    if not Camera then return end

    -- the three switches (White Outline / Name / Health Bar)
    local Flags = Config.JayPlayerESP
    local WantText = Flags.Name or Flags.Health

    local CameraPosition = Camera.CFrame.Position
    local Drawable = {}

    for Player, E in pairs(Entries) do

        local Character = Player.Character
        local Root = Character and Character:FindFirstChild("HumanoidRootPart")
        local Humanoid = Character
            and Character:FindFirstChildOfClass("Humanoid")

        if Character and Root and Humanoid and Humanoid.Health > 0 then

            if Flags.Outline then

                -- (re)build the outline whenever the character changes
                if E.HighlightFor ~= Character or not E.Highlight
                    or not E.Highlight.Parent then

                    if E.Highlight then
                        E.Highlight:Destroy()
                    end

                    E.HighlightFor = Character

                    local Highlight = Instance.new("Highlight")
                    Highlight.Name = "JayPlayerWhiteOutline"
                    Highlight.Adornee = Character
                    Highlight.FillTransparency = 1
                    Highlight.OutlineColor = Color3.new(1, 1, 1)
                    Highlight.OutlineTransparency = 0
                    Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    Highlight.Parent = Character
                    E.Highlight = Highlight
                end

            elseif E.Highlight then

                -- outline switched off: remove it completely so it no longer
                -- counts toward Roblox's 31 highlight limit
                E.Highlight:Destroy()
                E.Highlight = nil
                E.HighlightFor = nil
                E.Outlined = false
            end

            E.Character = Character
            E.Root = Root
            E.Humanoid = Humanoid
            E.Distance = (Root.Position - CameraPosition).Magnitude
            E.LastSeen = os.clock()

            Drawable[#Drawable + 1] = E
        else
            -- hide the text right away, but keep the outline through short
            -- gaps so it doesn't blink when a character briefly loads/unloads
            E.Bar.Visible = false
            E.NameLabel.Visible = false
            E.HPLabel.Visible = false

            if E.Highlight and E.Highlight.Enabled
                and os.clock() - (E.LastSeen or 0) > GRACE then
                E.Highlight.Enabled = false
                E.Outlined = false
            end
        end
    end

    -- nearest players first, so the outline limit drops the far ones
    table.sort(Drawable, function(A, B)
        return A.Distance < B.Distance
    end)

    for Index, E in ipairs(Drawable) do

        -- WHITE OUTLINE (hysteresis = no flicker near the cutoff)
        if Flags.Outline and E.Highlight then

            local WantOutline
            if E.Outlined then
                WantOutline = Index <= OUTLINE_KEEP
            else
                WantOutline = Index <= OUTLINE_JOIN
            end

            if E.Highlight.Enabled ~= WantOutline then
                E.Highlight.Enabled = WantOutline
            end
            E.Outlined = WantOutline
        end

        -- NAME + HEALTH BAR (each has its own switch)
        if not WantText then

            E.Bar.Visible = false
            E.NameLabel.Visible = false
            E.HPLabel.Visible = false
        else

            local TopY, BottomY = AvatarExtents(E.Character)
            local RootPosition = E.Root.Position

            local TopPoint = Camera:WorldToViewportPoint(
                Vector3.new(RootPosition.X, TopY, RootPosition.Z)
            )
            local BottomPoint = Camera:WorldToViewportPoint(
                Vector3.new(RootPosition.X, BottomY, RootPosition.Z)
            )

            if TopPoint.Z <= 0 or BottomPoint.Z <= 0 then

                E.Bar.Visible = false
                E.NameLabel.Visible = false
                E.HPLabel.Visible = false
            else

                -- name: fixed size, just above the head
                if Flags.Name then
                    E.NameLabel.Position = UDim2.fromOffset(
                        TopPoint.X - 80, TopPoint.Y - NAME_SIZE - 6
                    )
                    E.NameLabel.Size = UDim2.fromOffset(160, NAME_SIZE + 4)
                end
                E.NameLabel.Visible = Flags.Name

                -- health bar: as tall as the avatar is on screen
                if Flags.Health then

                    local Humanoid = E.Humanoid
                    local Ratio = math.clamp(
                        Humanoid.Health / math.max(Humanoid.MaxHealth, 1), 0, 1
                    )

                    local Height = math.max(
                        BottomPoint.Y - TopPoint.Y, MIN_BAR_HEIGHT
                    )

                    local BarX = TopPoint.X - Height * 0.25 - BAR_WIDTH - 4

                    E.Fill.BackgroundColor3 = HealthColor(Ratio)
                    E.Bar.Position = UDim2.fromOffset(BarX, TopPoint.Y)
                    E.Bar.Size = UDim2.fromOffset(BAR_WIDTH, Height)
                    E.Fill.Size = UDim2.new(1, 0, Ratio, 0)

                    E.HPLabel.Position = UDim2.fromOffset(BarX - 40, TopPoint.Y - 2)
                    E.HPLabel.Size = UDim2.fromOffset(36, HP_SIZE + 4)
                    E.HPLabel.Text =
                        tostring(math.floor(Humanoid.Health + 0.5)) .. "HP"
                end

                E.Bar.Visible = Flags.Health
                E.HPLabel.Visible = Flags.Health
            end
        end
    end
end)

for _, P in ipairs(Players:GetPlayers()) do
    Setup(P)
end

local Added = Players.PlayerAdded:Connect(Setup)
local Removing = Players.PlayerRemoving:Connect(Remove)

local Closed = false

local function Shutdown()

    if Closed then return end
    Closed = true

    Step:Disconnect()
    Added:Disconnect()
    Removing:Disconnect()

    for P in pairs(Entries) do
        Remove(P)
    end

    Gui:Destroy()

    if Config.JayPlayerESPCleanup == Shutdown then
        Config.JayPlayerESPCleanup = nil
    end
end

Config.JayPlayerESPCleanup = Shutdown

return Shutdown
]==]

-- The ESP loop only runs while at least one of the three is switched on.
local function RefreshPlayerESP()
    local F = JayConfig.JayPlayerESP
    SetFeature("Player ESP", F.Outline or F.Name or F.Health, PlayerInfoESP)
end

Tabs.Visuals:AddToggle("PlayerOutlineESP", {
    Title = "White Outline ESP", Description = "White outline around other players",
    Default = false,
    Callback = function(Value)
        JayConfig.JayPlayerESP.Outline = Value
        RefreshPlayerESP()
    end
})

Tabs.Visuals:AddToggle("PlayerNameESP", {
    Title = "Name ESP", Description = "Show player names above their heads",
    Default = false,
    Callback = function(Value)
        JayConfig.JayPlayerESP.Name = Value
        RefreshPlayerESP()
    end
})

Tabs.Visuals:AddToggle("PlayerHealthESP", {
    Title = "Health Bar ESP", Description = "Show a health bar and HP number next to players",
    Default = false,
    Callback = function(Value)
        JayConfig.JayPlayerESP.Health = Value
        RefreshPlayerESP()
    end
})

-- Hide other players locally, with a configurable key toggle.
local HidePlayersEnabled = false
local HidePlayers = [==[
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Connections, Original = {}, {}
local function Hide(Character)
    for _, Object in ipairs(Character:GetDescendants()) do
        if Object:IsA("BasePart") then
            if Original[Object] == nil then Original[Object] = {Object, Object.LocalTransparencyModifier} end
            Object.LocalTransparencyModifier = 1
        elseif Object:IsA("Decal") or Object:IsA("Texture") then
            if Original[Object] == nil then Original[Object] = {Object, Object.Transparency} end
            Object.Transparency = 1
        end
    end
end
local function Setup(Player)
    if Player == LocalPlayer then return end
    local function Attach(Character)
        Hide(Character)
        Connections[#Connections+1] = Character.DescendantAdded:Connect(function(O)
            task.defer(function()
                if not O.Parent then return end
                if O:IsA("BasePart") then Original[O] = {O,O.LocalTransparencyModifier}; O.LocalTransparencyModifier = 1
                elseif O:IsA("Decal") or O:IsA("Texture") then Original[O] = {O,O.Transparency}; O.Transparency = 1 end
            end)
        end)
    end
    if Player.Character then Attach(Player.Character) end
    Connections[#Connections+1] = Player.CharacterAdded:Connect(Attach)
end
for _, P in ipairs(Players:GetPlayers()) do Setup(P) end
Connections[#Connections+1] = Players.PlayerAdded:Connect(Setup)
return function()
    for _, C in ipairs(Connections) do C:Disconnect() end
    for _, Data in pairs(Original) do
        local O, V = Data[1], Data[2]
        if O and O.Parent then
            if O:IsA("BasePart") then O.LocalTransparencyModifier = V else O.Transparency = V end
        end
    end
end
]==]
local HidePlayersToggle = Tabs.Visuals:AddToggle("HideOtherPlayers", {
    Title = "Hide Other Players", Description = "Hide everyone else on your screen",
    Default = false,
    Callback = function(Value)
        HidePlayersEnabled = Value
        SetFeature("Hide Other Players", Value, HidePlayers)
    end
})
local HidePlayersKeybind = Tabs.Visuals:AddKeybind("HideOtherPlayersKeybind", {
    Title = "Hide Other Players Keybind", Description = "Toggle hiding players. Changeable key.",
    Mode = "Toggle", Default = "Equals"
})
HidePlayersKeybind:OnClick(function() HidePlayersToggle:SetValue(not HidePlayersEnabled) end)


--==================================================
-- VISUALS: TEAM COLOR PLAYER ESP
--==================================================

local TeamColorESP = [==[

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local CoreGui = game:GetService("CoreGui")

local Parent = CoreGui
if gethui then
    local Success, Result = pcall(gethui)
    if Success and Result then
        Parent = Result
    end
end

local Container = Instance.new("Folder")
Container.Name = "JayHub_TeamColorESP"
Container.Parent = Parent

local PlayerConnections = {}

local function RemovePlayer(Player)
    local Data = PlayerConnections[Player]
    if Data then
        for _, Connection in ipairs(Data) do
            Connection:Disconnect()
        end
        PlayerConnections[Player] = nil
    end

    local Existing = Container:FindFirstChild(tostring(Player.UserId))
    if Existing then
        Existing:Destroy()
    end
end

local function SetupPlayer(Player)
    if Player == LocalPlayer then
        return
    end

    RemovePlayer(Player)

    local Connections = {}
    PlayerConnections[Player] = Connections

    local function CreateHighlight(Character)
        if not Character or not Character.Parent then
            return
        end

        local Existing = Container:FindFirstChild(tostring(Player.UserId))
        if Existing then
            Existing:Destroy()
        end

        local Highlight = Instance.new("Highlight")
        Highlight.Name = tostring(Player.UserId)
        Highlight.FillTransparency = 0.5
        Highlight.FillColor = Player.TeamColor.Color
        Highlight.OutlineColor = Player.TeamColor.Color
        Highlight.Adornee = Character
        Highlight.Parent = Container
    end

    Connections[#Connections + 1] =
        Player.CharacterAdded:Connect(CreateHighlight)

    if Player.Character and Player.Character.Parent then
        CreateHighlight(Player.Character)
    end

    Connections[#Connections + 1] =
        Player:GetPropertyChangedSignal("TeamColor"):Connect(function()
            local Highlight = Container:FindFirstChild(tostring(Player.UserId))
            if Highlight then
                Highlight.FillColor = Player.TeamColor.Color
                Highlight.OutlineColor = Player.TeamColor.Color
            end
        end)
end

for _, Player in ipairs(Players:GetPlayers()) do
    SetupPlayer(Player)
end

local AddedConnection = Players.PlayerAdded:Connect(SetupPlayer)
local RemovingConnection = Players.PlayerRemoving:Connect(RemovePlayer)

return function()
    AddedConnection:Disconnect()
    RemovingConnection:Disconnect()

    for Player in pairs(PlayerConnections) do
        RemovePlayer(Player)
    end

    Container:Destroy()
end

]==]

Tabs.Visuals:AddToggle("TeamColorESP", {
    Title = "Team Color ESP",
    Description = "Highlight other players using their team colours",
    Default = false,

    Callback = function(Value)
        SetFeature("Team Color ESP", Value, TeamColorESP)
    end
})

--==================================================
-- WORLD: AUTO PROXIMITY PROMPT
--==================================================

local AutoPrompt = [==[

local PPS = game:GetService("ProximityPromptService")

local Connections = {}
local OriginalDurations = {}

Connections[#Connections + 1] =
    PPS.PromptButtonHoldBegan:Connect(function(Prompt)

        if not Prompt or not Prompt.Parent then
            return
        end

        if OriginalDurations[Prompt] == nil then
            OriginalDurations[Prompt] = Prompt.HoldDuration
        end

        Prompt.HoldDuration = 0
    end)

return function()

    for _, Connection in ipairs(Connections) do
        Connection:Disconnect()
    end

    for Prompt, Duration in pairs(OriginalDurations) do

        if Prompt and Prompt.Parent then
            Prompt.HoldDuration = Duration
        end
    end

    table.clear(OriginalDurations)
end

]==]

Tabs.World:AddToggle("AutoPrompt", {
    Title = "Auto ProximityPrompt",
    Description = "Set prompt hold duration to zero",
    Default = false,

    Callback = function(Value)
        SetFeature("Auto ProximityPrompt", Value, AutoPrompt)
    end
})

--==================================================
-- SPLIT SECOND | ORIGINAL AUTO-STOPPER
-- Status box removed; F6 keybind removed.
-- Original clock/remote logic retained.
--==================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TimeClock = nil

local SS = {
    enabled = false,
    eps = 0.01,
    sys = nil,
    beginTick = nil,
    armed = false,
    canPress = false,
    fired = false,
    bias = 0.03,
    target = nil, targetSrc = "",
    fireValue = nil, fireTime = nil, lastOff = nil,
}

local toggle_SS_enabled = nil
local toggle_SS_t00 = nil
local toggle_SS_t1 = nil
local toggle_SS_t2 = nil
local SSwarden = nil
local SSremoteConn = nil
local SSWardenConn = nil

local function SSnow()
    local s = SS.sys
    if not s or type(s.r) ~= "number" or not SS.beginTick then return nil end
    local d = (os.clock() - SS.beginTick) - s.r
    return s.v + s.k * d + 0.5 * (s.j or 0) * d * d
end

local function SSfire(src)
    if not (SS.enabled and SS.armed and SS.canPress and not SS.fired) then return end
    if not TimeClock then return end
    SS.fired = true
    SS.fireValue = SSnow()
    SS.fireTime = workspace:GetServerTimeNow()
    TimeClock:FireServer("press", SS.fireTime)
    print(string.format("[SS] press sent | src=%s want=%.3f value=%.3f sent=%.3f",
        tostring(src), (tonumber(SS.target) or -1), (tonumber(SS.fireValue) or -1), SS.fireTime))
end

local function SSwant(raw, src)
    if SS.target then return end
    local t = tostring(raw):lower()
    if t:find("best so far", 1, true) then return end
    local n = t:match("at%s*(%d+%.%d?%d?)")
    if not n then
        for m in t:gmatch("(%d+%.%d?%d?)") do n = m end
    end
    if t:find("didn't", 1, true) or t:find("didnt", 1, true) then n = nil end
    n = tonumber(n)
    if n then
        SS.target = n
        SS.targetSrc = src
        print(string.format("[SS] want = %.2f via %s | raw: %s", n, tostring(src), tostring(raw):sub(1, 90)))
    end
end

local function SShandle(op, a2, a3, a4, a5, a6)
    if op == "clk" then
        -- replacement rule copied from the game: only accept a newer-or-equal system
        if type(a2) == "number" and type(a3) == "number" and type(a4) == "number"
            and SS.sys and SS.sys.r <= a2 then
            SS.sys = { r = a2, v = a3, k = a4, j = (type(a5) == "number" and a5 or 0) }
        end
    elseif op == "begin" then
        SS.beginTick = os.clock()
        SS.sys = { r = 0, v = 0, k = (type(a6) == "number" and a6 or 1), j = 0 }
        SS.canPress = (a3 == true)
        SS.armed = true
        SS.fired = false
        SS.fireValue = nil
        SS.fireTime = nil
        SS.target = (type(a2) == "number") and a2 or nil
        SS.targetSrc = "begin"
        if SS.target then
            print(string.format("[SS] begin | want=%.3f canPress=%s a4=%s a5=%s a6=%.3f",
                SS.target, tostring(SS.canPress), tostring(a4), tostring(a5), tostring(SS.sys.k)))
        else
            print(string.format("[SS] begin | a2=%s (no number, wire fallback stays) canPress=%s",
                tostring(a2), tostring(SS.canPress)))
        end
    elseif op == "camera" or op == "watch" then
        SS.armed = false
    elseif op == "clockstop" then
        if SS.target == nil then SSfire("clockstop") end
    elseif op == "warn" then
        SS.canPress = false
        print("[SS] warn | press rejected by the server")
    elseif op == "result" then
        if type(a3) == "number" then
            SS.lastOff = a3
            if type(a2) == "number" and type(SS.fireValue) == "number" then
                local measured = a2 - SS.fireValue
                SS.bias = SS.bias * 0.6 + measured * 0.4
                print(string.format("[SS] result | off=%.4f | server-mine=%.4f mirror=%.4f | bias=%.3f",
                    a3, a2, SS.fireValue, SS.bias))
            else
                print(string.format("[SS] result | off=%.4f", a3))
            end
        elseif a4 then
            print("[SS] result note | " .. tostring(a4))
        end
    elseif op == "panel" and type(a2) == "table" then
        print(string.format("[SS] panel | verdict=%s mine=%s theirs=%s word=%s",
            tostring(a2.verdict), tostring(a2.mine), tostring(a2.theirs), tostring(a2.boxWord)))
        SS.armed = false
    elseif op == "sub" or op == "notice" then
        SSwant(a2, op)
    end
end

local function SSwardenHandle(text)
    SSwant(text, "warden")
end

local function SSattach(clock)
    TimeClock = clock
    if SSremoteConn then
        SSremoteConn:Disconnect()
        SSremoteConn = nil
    end
    SSremoteConn = clock.OnClientEvent:Connect(SShandle)
    print("[SS] TimeClock remote hooked: " .. clock:GetFullName())
end

local function SSattachWarden(w)
    SSwarden = w
    if SSWardenConn then
        SSWardenConn:Disconnect()
        SSWardenConn = nil
    end
    SSWardenConn = w.OnClientEvent:Connect(SSwardenHandle)
    print("[SS] WardenAnnounce hooked: " .. w:GetFullName())
end

-- hunter: grabs the clock + warden remotes whenever they exist, re-hooks on recreation
task.spawn(function()
    local warned = 0
    while true do
        local ok, err = pcall(function()
            local remotes = ReplicatedStorage:FindFirstChild("Remotes")
            local gameFolder = remotes and remotes:FindFirstChild("Game")
            local clock = nil
            if gameFolder then
                clock = gameFolder:FindFirstChild("TimeClock")
                if not (clock and clock:IsA("RemoteEvent")) then
                    for _, obj in ipairs(remotes:GetDescendants()) do
                        if obj:IsA("RemoteEvent") and obj.Name:lower():find("clock") then
                            clock = obj
                            break
                        end
                    end
                end
            end
            if clock and clock ~= TimeClock then
                SSattach(clock)
            end
            local simonFolder = remotes and remotes:FindFirstChild("Simon")
            local warden = simonFolder and simonFolder:FindFirstChild("WardenAnnounce")
            if warden and warden ~= SSwarden then
                SSattachWarden(warden)
            end
        end)
        if not ok then
            print("[SS] hunter error: " .. tostring(err))
        end
        if not TimeClock then
            warned = warned + 1
            if warned % 20 == 1 then
                print("[SS] TimeClock remote not present yet (appears inside the Split Second loading zone)")
            end
        end
        task.wait(0.5)
    end
end)

-- live status box (restored to the top-right of the screen)
local SSsg = Instance.new("ScreenGui")
SSsg.Name = "SplitSecond_Status"
SSsg.ResetOnSpawn = false
SSsg.DisplayOrder = 95

local SSbox = Instance.new("TextLabel")
SSbox.AnchorPoint = Vector2.new(1, 0)
SSbox.Position = UDim2.new(1, -16, 0, 40)
SSbox.Size = UDim2.new(0, 252, 0, 134)
SSbox.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
SSbox.BackgroundTransparency = 0.45
SSbox.TextColor3 = Color3.fromRGB(235, 235, 235)
SSbox.Font = Enum.Font.Code
SSbox.TextSize = 14
SSbox.TextXAlignment = Enum.TextXAlignment.Left
SSbox.TextYAlignment = Enum.TextYAlignment.Top
SSbox.Visible = false
SSbox.Parent = SSsg

pcall(function()
    SSsg.Parent = game:GetService("CoreGui")
end)
if not SSsg.Parent then
    SSsg.Parent = game
end

local function SSstatus()
    local v = SSnow()
    local tol = SS.eps <= 0.0005 and "0.00 exact" or ("±" .. string.format("%.2f", SS.eps))
    local lines = {
        "[Split Second]",
        "tolerance: " .. tol,
        "want: " .. (SS.target ~= nil and string.format("%.2f (%s)", (tonumber(SS.target) or 0), SS.targetSrc) or "not seen yet"),
        "bias: " .. string.format("%.3f", SS.bias),
        "round: " .. (SS.canPress and "PRESS ALLOWED" or "trap - do not press"),
        "clock: " .. (v ~= nil and string.format("%.3f", v) or "--"),
    }
    if SS.fired then table.insert(lines, "fired - waiting result") end
    if SS.lastOff then table.insert(lines, string.format("last off: %.3f", SS.lastOff)) end
    return table.concat(lines, "\n")
end

local SSstatusAt = 0
local RS = game:GetService("RunService")

RS.RenderStepped:Connect(function(dt)
    if SS.enabled and SS.armed and SS.canPress and not SS.fired and SS.sys and SS.target then
        local v = SSnow()
        if v and v <= 60 then
            local k = SS.sys.k or 1
            local j = SS.sys.j or 0
            local aim = SS.target - SS.bias
            local nextV = v + k * dt + 0.5 * j * dt * dt
            local slack = (SS.eps <= 0.005) and 0.001 or 0.006
            if k >= 0 then
                if nextV >= aim - slack then
                    SSfire("display")
                end
            else
                if nextV <= aim + slack then
                    SSfire("display")
                end
            end
        end
    end

    local wantBox = SS.armed and SS.enabled
    if wantBox ~= SSbox.Visible then
        SSbox.Visible = wantBox
    end
    if wantBox and os.clock() - SSstatusAt > 0.15 then
        SSstatusAt = os.clock()
        SSbox.Text = SSstatus()
    end
end)

-- Split Second controls on Jay Hub's Fluent tab
toggle_SS_enabled = Tabs.SplitSecond:AddToggle("SplitSecondEnabled", {
    Title = "Split Second Auto-Stop",
    Description = "Enable or disable automatic stopping",
    Default = false,
    Callback = function(Value)
        SS.enabled = Value
    end,
})

toggle_SS_t00 = Tabs.SplitSecond:AddToggle("SplitSecondT00", {
    Title = "Tolerance: 0.00 (exact)",
    Default = false,
    Callback = function(Value)
        if Value then
            SS.eps = 0
            if toggle_SS_t1 then pcall(function() toggle_SS_t1:SetValue(false) end) end
            if toggle_SS_t2 then pcall(function() toggle_SS_t2:SetValue(false) end) end
            print("[SS] tolerance 0.00 (exact)")
        end
    end,
})

toggle_SS_t1 = Tabs.SplitSecond:AddToggle("SplitSecondT01", {
    Title = "Tolerance: 0.01",
    Default = true,
    Callback = function(Value)
        if Value then
            SS.eps = 0.01
            if toggle_SS_t00 then pcall(function() toggle_SS_t00:SetValue(false) end) end
            if toggle_SS_t2 then pcall(function() toggle_SS_t2:SetValue(false) end) end
            print("[SS] tolerance 0.01")
        end
    end,
})

toggle_SS_t2 = Tabs.SplitSecond:AddToggle("SplitSecondT02", {
    Title = "Tolerance: 0.02",
    Default = false,
    Callback = function(Value)
        if Value then
            SS.eps = 0.02
            if toggle_SS_t00 then pcall(function() toggle_SS_t00:SetValue(false) end) end
            if toggle_SS_t1 then pcall(function() toggle_SS_t1:SetValue(false) end) end
            print("[SS] tolerance 0.02")
        end
    end,
})

Tabs.SplitSecond:AddParagraph({
    Title = "How To Use: Split Second",
    Content = "Enable the auto-stop, then pick ONE tolerance (0.00 exact / 0.01 / 0.02). The press is attempted when the live clock reaches the wanted time. Trap rounds are blocked."
})

Tabs.SplitSecond:AddButton({
    Title = "Manual press (test)",
    Description = "Attempt a manual press during an eligible round",
    Callback = function()
        if SS.armed and SS.canPress and not SS.fired then
            SSfire("manual")
        else
            print("[SS] manual blocked | armed=" .. tostring(SS.armed) .. " canPress=" .. tostring(SS.canPress) .. " fired=" .. tostring(SS.fired))
        end
    end,
})

--==================================================
-- SETTINGS: SAVE / LOAD CONFIGURATIONS
--==================================================

-- Fluent's SaveManager stores configurations in the executor's
-- supported file system, so settings can be restored after rejoining.
local SaveManager = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/SaveManager.lua"
))()

SaveManager:SetLibrary(Fluent)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({})
SaveManager:SetFolder("JayHub")
SaveManager:BuildConfigSection(Tabs.Settings)

Tabs.Settings:AddParagraph({
    Title = "Saved Settings",
    Content = "Use the Configuration section above to create, save, load, and select an auto-load configuration. Your Fluent toggles, sliders, and keybinds are included."
})

-- Restore the configuration marked for auto-load, if one exists.
pcall(function()
    SaveManager:LoadAutoloadConfig()
end)

--==================================================
-- FINISH
--==================================================

Window:SelectTab(1)

Fluent:Notify({
    Title = "Jay Hub",
    Content = "Features and saved-settings support loaded successfully!",
    Duration = 5
})

print("Jay Hub Loaded!")