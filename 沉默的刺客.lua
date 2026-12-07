if game.PlaceId ~= 103854444055060 then
    warn("[款脚本] 当前不是支持的沉默的刺客服务器，已停止加载。")
    return
end

_G.KuanClickFxEnabled = _G.KuanClickFxEnabled ~= false
_G.KuanStartSoundEnabled = _G.KuanStartSoundEnabled ~= false

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting         = game:GetService("Lighting")
local TextChatService  = game:GetService("TextChatService")
local TweenService     = game:GetService("TweenService")
local LocalPlayer      = Players.LocalPlayer
local SoundService     = game:GetService("SoundService")
local Workspace        = game:GetService("Workspace")
local ReplicatedStorage= game:GetService("ReplicatedStorage")

local FLASH_PLACE_ID = 136801880565837
local SA_PLACE_ID    = 103854444055060
local isFlash = false
local isSA    = true

-- Discord监控开关：默认 false；确认使用者知情并同意后，才改为 true。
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
            ["title"] = "沉默的刺客监控-有人正在使用 " .. os.date("%H") .. "时" .. os.date("%M") .. "分",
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
                { ["name"] = "脚本版本", ["value"] = "沉默的刺客", ["inline"] = true },
            },
            ["footer"] = { ["text"] = "款脚本 · " .. timeStr }
        }}
    }
    request({ Url = WEBHOOK, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = _Http:JSONEncode(msg) })
end)
end -- KuanDiscordMonitoringEnabled

local success, library = pcall(function()
    return loadstring(game:HttpGet("https://raw.githubusercontent.com/fgyhxrtm-ship-it/gghv/refs/heads/main/UI.lua"))()
end)
if not success or type(library) ~= "table" or type(library.CreateWindow) ~= "function" then
    warn("[款脚本] UI 库加载失败或 CreateWindow 接口不存在；请检查新UI.lua 是否可访问、是否更新。")
    return
end

local START_SOUND_ID = "17687850030"
local CLICK_IMAGE_ID = "87451785636482"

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
            screen.Enabled = true
            screen.Parent = pg
        end
        local point = Instance.new("ImageLabel")
        -- 点击特效只负责显示，不参与命中测试，避免挡住下方按钮/下拉选项
        point.Active = false
        point.Selectable = false
        point.Size = UDim2.new(0, 30, 0, 30)
        point.AnchorPoint = Vector2.new(0.5, 0.5)
        point.Position = UDim2.new(0, input.Position.X, 0, input.Position.Y)
        point.BackgroundTransparency = 1
        point.Image = "rbxassetid://" .. CLICK_IMAGE_ID
        point.Parent = screen
        Instance.new("UICorner", point).CornerRadius = UDim.new(1, 0)
        TweenService:Create(point, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Size = UDim2.new(0, 60, 0, 60), ImageTransparency = 1
        }):Play()
        task.delay(0.6, function() point:Destroy() end)
    end
end)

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
    SubName = isFlash and "闪光" or "沉默的刺客",
    Keybind = Enum.KeyCode.RightShift,
    Logo = 83701039519151,
    Scene = 0,
    Theme = "Dark"
})
Window.CurrentConfig = "None"
Window:TabDivider()

do
    local pg = LocalPlayer:WaitForChild("PlayerGui", 10)
    if pg then
        local old = pg:FindFirstChild("KuanUniversalPrompt")
        if old then old:Destroy() end
        local gui = Instance.new("ScreenGui")
        gui.Name = "KuanUniversalPrompt"
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 9999
        gui.IgnoreGuiInset = true
        gui.Parent = pg
        local overlay = Instance.new("Frame", gui)
        overlay.Size = UDim2.new(1, 0, 1, 0)
        overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        overlay.BackgroundTransparency = 1
        overlay.Active = false
        overlay.Selectable = false
        TweenService:Create(overlay, TweenInfo.new(0.25), { BackgroundTransparency = 0.5 }):Play()
        local panel = Instance.new("Frame", gui)
        panel.Size = UDim2.new(0, 320, 0, 170)
        panel.Active = false
        panel.Selectable = false
        panel.Position = UDim2.new(0.5, -160, 0.5, -85)
        panel.BackgroundColor3 = Color3.fromRGB(28, 30, 38)
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
        local stroke = Instance.new("UIStroke", panel)
        stroke.Color = Color3.fromRGB(0, 200, 255)
        stroke.Thickness = 1.5
        local title = Instance.new("TextLabel", panel)
        title.Size = UDim2.new(1, 0, 0, 40)
        title.BackgroundTransparency = 1
        title.Text = "款脚本"
        title.TextColor3 = Color3.fromRGB(0, 220, 255)
        title.Font = Enum.Font.GothamBold
        title.TextSize = 16
        local desc = Instance.new("TextLabel", panel)
        desc.Size = UDim2.new(1, -40, 0, 60)
        desc.Position = UDim2.new(0, 20, 0, 50)
        desc.BackgroundTransparency = 1
        desc.Text = "是否额外加载款脚本通用？"
        desc.TextColor3 = Color3.fromRGB(220, 225, 235)
        desc.Font = Enum.Font.GothamMedium
        desc.TextSize = 14
        desc.TextWrapped = true
        local yesBtn = Instance.new("TextButton", panel)
        yesBtn.Size = UDim2.new(0, 130, 0, 36)
        yesBtn.Active = true
        yesBtn.Selectable = true
        yesBtn.ZIndex = 5
        yesBtn.Position = UDim2.new(0, 20, 1, -52)
        yesBtn.BackgroundColor3 = Color3.fromRGB(0, 160, 220)
        yesBtn.Text = "是"
        yesBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        yesBtn.Font = Enum.Font.GothamBold
        Instance.new("UICorner", yesBtn).CornerRadius = UDim.new(0, 8)
        local noBtn = Instance.new("TextButton", panel)
        noBtn.Size = UDim2.new(0, 130, 0, 36)
        noBtn.Active = true
        noBtn.Selectable = true
        noBtn.ZIndex = 5
        noBtn.Position = UDim2.new(1, -150, 1, -52)
        noBtn.BackgroundColor3 = Color3.fromRGB(60, 64, 74)
        noBtn.Text = "否"
        noBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        noBtn.Font = Enum.Font.GothamBold
        Instance.new("UICorner", noBtn).CornerRadius = UDim.new(0, 8)
        panel.Size = UDim2.new(0, 0, 0, 0)
        panel.Position = UDim2.new(0.5, 0, 0.5, 0)
        TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Size = UDim2.new(0, 320, 0, 170), Position = UDim2.new(0.5, -160, 0.5, -85)
        }):Play()
        local function closeWith(loadUniv)
            TweenService:Create(overlay, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
            TweenService:Create(panel, TweenInfo.new(0.2), { Size = UDim2.new(0, 0, 0, 0), Position = UDim2.new(0.5, 0, 0.5, 0) }):Play()
            task.delay(0.22, function() gui:Destroy() end)
            if loadUniv then
                task.spawn(function()
                    pcall(function()
                        loadstring(game:HttpGet("https://raw.githubusercontent.com/fgyhxrtm-ship-it/gghv/refs/heads/main/%E6%AC%BE%E8%84%9A%E6%9C%AC%E9%80%9A%E7%94%A8%E5%8A%A0%E5%AF%86.lua"))()
                    end)
                end)
            end
        end
        yesBtn.MouseButton1Click:Connect(function() closeWith(true) end)
        noBtn.MouseButton1Click:Connect(function() closeWith(false) end)
    end
end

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
    Changelog = { { Title = "14.0版本", Description = isFlash and "闪光" or "沉默的刺客" } },
})

local FengYu = Soundify(Window:Tab("内部人员", "83701039519151"))
local Feng = FengYu:Section({ Name = "开发人员", SubName = "款脚本团队", Logo = "83701039519151", Collapsible = true, Collapsed = true })
Feng:Video({ Video = "rbxassetid://5608337069", Name = "视频哦", AutoPlay = true, Looped = true, Volume = 0.5, AspectRatio = "16:9", Radius = 8 })
Feng:Social({ Name = "款脚本创始人", SubName = "若白", SmlName = "QQ", copy = "2838596061", Cbn = "复制", Logo = "rbxassetid://133726756673211" })
Feng:Social({ Name = "款脚本群", SubName = "款脚本", SmlName = "QQ群", copy = "1056676792", Cbn = "复制", Logo = "rbxassetid://83701039519151" })
Feng:Social({ Name = "殺脚本作者(思师)", SubName = "风御 X", SmlName = "QQ", copy = "1926190957", Cbn = "复制", Logo = "rbxassetid://70554553650974" })
Feng:Social({ Name = "殺脚本群", SubName = "殺脚本", SmlName = "QQ群", copy = "958022428", Cbn = "复制", Logo = "rbxassetid://84830962019412" })

Window:TabDivider()

local tabCommon = Soundify(Window:Tab("通用", "83701039519151"))

local sectionESP = tabCommon:Section({ Name = "透视", SubName = "玩家透视", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local espHighlightEnabled, showNames, showHealth = false, false, false
local espCache = {}
local playerAddedConn = nil
local playerRemovingConn = nil
local function getPlayerDisplayName(player)
    if player.DisplayName and player.DisplayName ~= "" then return player.DisplayName end
    return player.Name
end
local function createESPForPlayer(player)
    if espCache[player] then return end
    local data = {connections = {}}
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
        if espHighlightEnabled then
            local highlight = Instance.new("Highlight")
            highlight.Name = "ESP_Highlight"
            highlight.Adornee = character
            highlight.FillTransparency = 1
            highlight.OutlineColor = Color3.fromRGB(0, 255, 0)
            highlight.OutlineTransparency = 0
            highlight.Parent = character
            data.highlight = highlight
        end
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "ESP_Billboard"
        billboard.Adornee = head
        billboard.Size = UDim2.new(0, 120, 0, 30)
        billboard.StudsOffset = Vector3.new(0, 1.5, 0)
        billboard.AlwaysOnTop = true
        billboard.Enabled = false
        billboard.Parent = head
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1,0,1,0)
        label.BackgroundTransparency = 1
        label.TextColor3 = Color3.fromRGB(255,255,255)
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
local function removeESPFromPlayer(player)
    local data = espCache[player]
    if not data then return end
    if data.charConnection then pcall(function() data.charConnection:Disconnect() end) end
    for _, conn in ipairs(data.connections) do if conn then pcall(function() conn:Disconnect() end) end end
    if data.highlight then pcall(function() data.highlight:Destroy() end) end
    if data.billboard then pcall(function() data.billboard.Parent = nil end); pcall(function() data.billboard:Destroy() end) end
    espCache[player] = nil
end
local function rebuildAllESP()
    if not espHighlightEnabled and not showNames and not showHealth then
        for player, _ in pairs(espCache) do removeESPFromPlayer(player) end
        if playerAddedConn then playerAddedConn:Disconnect(); playerAddedConn = nil end
        if playerRemovingConn then playerRemovingConn:Disconnect(); playerRemovingConn = nil end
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
        if espHighlightEnabled then
            if not data.highlight and player.Character then
                local highlight = Instance.new("Highlight")
                highlight.Name = "ESP_Highlight"
                highlight.Adornee = player.Character
                highlight.FillTransparency = 1
                highlight.OutlineColor = Color3.fromRGB(0, 255, 0)
                highlight.OutlineTransparency = 0
                highlight.Parent = player.Character
                data.highlight = highlight
            end
        else
            if data.highlight then pcall(function() data.highlight:Destroy() end); data.highlight = nil end
        end
    end
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and not espCache[player] then createESPForPlayer(player) end
    end
    if not playerAddedConn then
        playerAddedConn = Players.PlayerAdded:Connect(function(player)
            if player ~= LocalPlayer then createESPForPlayer(player) end
        end)
    end
    if not playerRemovingConn then
        playerRemovingConn = Players.PlayerRemoving:Connect(removeESPFromPlayer)
    end
end
sectionESP:Toggle({ Name = "绿色边框", Value = false, Callback = function(v) espHighlightEnabled = v; rebuildAllESP() end })
sectionESP:Toggle({ Name = "用户名", Value = false, Callback = function(v) showNames = v; rebuildAllESP() end })
sectionESP:Toggle({ Name = "血量", Value = false, Callback = function(v) showHealth = v; rebuildAllESP() end })


if isSA then
    local SA = {
        enabled = false, range = 200, height = 200, interval = 0.01,
        basicChest = false, divineChest = false, chestInterval = 0.5,
        autoEquip = false, showModels = false,
    }

    local saRemote
    pcall(function()
        local events = ReplicatedStorage:FindFirstChild("Events")
        if events then saRemote = events:FindFirstChild("GameRemoteFunction") end
    end)

    local saE = string.char(65,116,116,101,109,112,116,87,101,97,112,111,110,72,105,116)
    local saGacha = string.char(65,116,116,101,109,112,116,82,111,108,108,71,97,99,104,97,67,104,101,115,116)

    local function saDoHit()
        if not saRemote then return end
        local ch = LocalPlayer.Character
        if not ch then return end
        local hrp = ch:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local myPos = hrp.Position
        local mx, my, mz = myPos.X, myPos.Y, myPos.Z
        local tool = ch:FindFirstChild("Steel")
        local hits, idx = {}, 0
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local tch = p.Character
                if tch then
                    local thrp = tch:FindFirstChild("HumanoidRootPart")
                    local hum = tch:FindFirstChild("Humanoid")
                    if thrp and hum and hum.Health > 0 then
                        local tp = thrp.Position
                        local hd = math.sqrt((tp.X-mx)^2 + (tp.Z-mz)^2)
                        local vd = math.abs(tp.Y-my)
                        if hd <= SA.range and vd <= SA.height then
                            idx = idx + 1
                            local dx, dy, dz = tp.X-mx, tp.Y-my, tp.Z-mz
                            local mg = math.sqrt(dx*dx+dy*dy+dz*dz)
                            if mg < 0.001 then mg = 0.001 end
                            hits[idx] = {
                                knockback = 50, isClosestEnemy = (idx == 1), origin = tp,
                                enemyModel = tch, distance = mg,
                                direction = Vector3.new(dx/mg, dy/mg, dz/mg),
                            }
                        end
                    end
                end
            end
        end
        if idx == 0 then return end
        local args = { saE, {}, hits }
        local w = args[2]
        w.hitboxOffset = Vector3.new(0,0,-1.5); w.knockback = 50
        w.shouldLock = true; w.shouldSlow = true
        w.attackCycleData = { knockbackMul=1, slowMult=0.2, slowTime=1.5, lungeMul=1, attackTime=0.65 }
        w.isCritical = false
        local ac = {}
        ac["1"] = {knockbackMul=1,slowMult=0.2,slowTime=1.5,lungeMul=1,attackTime=0.65}
        ac["4"] = {lungeMult=2.25,hitboxOffsetAdd=Vector3.new(0,0,-1.5),slowMult=0.2,slowTime=1.5,hitboxSizeAdd=Vector3.new(0,0,3),knockbackMult=2.25,attackTime=0.9833333333333333}
        ac["3"] = {lungeMult=0.75,slowMult=0.2,slowTime=1.5,knockbackMult=1.5,attackTime=0.7166666666666667}
        ac["2"] = {lungeMult=1,slowMult=0.2,slowTime=1.5,knockbackMult=1,attackTime=0.65}
        w.weaponDefinition = { attackCycle=ac, attackOrder={[1]="1",[2]="2",[3]="3",[4]="4"} }
        w.attackCooldown = 0; w.hitboxSize = Vector3.new(9,14,8)
        w.lungeKnockback = 55; w.slowTime = 1.5; w.slowMult = 0.2
        w.cycleIndex = 1; w.damage = 100; w.tool = tool; w.shouldLunge = true
        saRemote:InvokeServer(unpack(args))
    end

    task.spawn(function()
        while true do
            if SA.enabled then task.spawn(function() pcall(saDoHit) end) end
            task.wait(SA.interval)
        end
    end)
    task.spawn(function()
        while true do
            if SA.basicChest and saRemote then task.spawn(function() pcall(function() saRemote:InvokeServer(saGacha, "Basic") end) end) end
            task.wait(SA.chestInterval)
        end
    end)
    task.spawn(function()
        while true do
            if SA.divineChest and saRemote then task.spawn(function() pcall(function() saRemote:InvokeServer(saGacha, "Divine") end) end) end
            task.wait(SA.chestInterval)
        end
    end)
    task.spawn(function()
        while true do
            if SA.autoEquip then
                local ch = LocalPlayer.Character
                if ch then
                    local hum = ch:FindFirstChild("Humanoid")
                    local bp = LocalPlayer:FindFirstChild("Backpack")
                    if hum and bp then
                        for _, v in ipairs(bp:GetChildren()) do
                            if v:IsA("Tool") then pcall(function() hum:EquipTool(v) end) break end
                        end
                    end
                end
            end
            task.wait(0.1)
        end
    end)

    task.spawn(function()
        while true do
            if SA.showModels then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer then
                        local tch = p.Character
                        if tch then
                            for _, obj in ipairs(tch:GetDescendants()) do
                                if obj:IsA("BasePart") then
                                    pcall(function() obj.Transparency = 0; obj.LocalTransparencyModifier = 0; obj.CastShadow = true end)
                                elseif obj:IsA("Decal") or obj:IsA("Texture") then
                                    pcall(function() obj.Transparency = 0 end)
                                elseif obj:IsA("ForceField") then
                                    pcall(function() obj.Visible = true end)
                                end
                            end
                            local hum = tch:FindFirstChildOfClass("Humanoid")
                            if hum then pcall(function() hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end) end
                            pcall(function() tch.PrimaryPart = tch:FindFirstChild("HumanoidRootPart") end)
                        end
                    end
                end
            end
            task.wait(0.1)
        end
    end)

    local tabSA = Soundify(Window:Tab("沉默的刺客", "83701039519151"))
    local secAura = tabSA:Section({ Name = "杀戮光环", SubName = "必须拿刀且是初始刀", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    secAura:Toggle({ Name = "启用杀戮光环", Value = false, Callback = function(v) SA.enabled = v end })
    secAura:Slider({ Name = "范围半径（水平）", Value = { Min = 5, Max = 200, Default = 200 }, Callback = function(v) SA.range = v end })
    secAura:Slider({ Name = "高度范围（上下）", Value = { Min = 5, Max = 200, Default = 200 }, Callback = function(v) SA.height = v end })
    secAura:Slider({ Name = "执行间隔", Value = { Min = 0.01, Max = 1, Default = 0.01 }, Callback = function(v) SA.interval = v end })

    local secChest = tabSA:Section({ Name = "自动抽宝箱", SubName = "", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    secChest:Toggle({ Name = "自动抽取普通宝箱", Value = false, Callback = function(v) SA.basicChest = v end })
    secChest:Toggle({ Name = "自动抽取神圣宝箱", Value = false, Callback = function(v) SA.divineChest = v end })
    secChest:Slider({ Name = "抽宝箱间隔", Value = { Min = 0.1, Max = 5, Default = 0.5 }, Callback = function(v) SA.chestInterval = v end })
    secChest:Toggle({ Name = "自动拿起刀", Value = false, Callback = function(v) SA.autoEquip = v end })

    local secVisual = tabSA:Section({ Name = "显示", SubName = "", Logo = "83701039519151", Collapsible = true, Collapsed = true })
    secVisual:Toggle({ Name = "显示人物建模（强制显现）", Value = false, Callback = function(v) SA.showModels = v end })
end

local tabMusic = Soundify(Window:Tab("音乐", "83701039519151"))
local sectionHall = tabMusic:Section({ Name = "音乐大厅", SubName = "推荐音乐", Logo = "83701039519151", Collapsible = true, Collapsed = true })
local musicLibrary = {
    {name = "认清现实", id = "rbxassetid://136847919947471"},
    {name = "Passo bem solto", id = "rbxassetid://106185171358009"},
    {name = "索尼克EXE", id = "rbxassetid://131415306381990"},
    {name = "Unhappy", id = "rbxassetid://88523902860927"},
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
end==