local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local rawTask = task
local rawInstance = Instance

local Lifecycle = {
    Dead = false,
    Destroyed = false,
    Connections = {},
    Hooks = {},
    Threads = setmetatable({}, { __mode = "k" }),
    Objects = setmetatable({}, { __mode = "k" }),
}

function Lifecycle.Track(connection)
    if connection == nil then return nil end
    if Lifecycle.Dead then
        pcall(function() connection:Disconnect() end)
        return connection
    end
    local list = Lifecycle.Connections
    list[#list + 1] = connection
    return connection
end

function Lifecycle.TrackThread(thread)
    if thread == nil then return nil end
    if Lifecycle.Dead then
        pcall(function() rawTask.cancel(thread) end)
        return thread
    end
    Lifecycle.Threads[thread] = true
    return thread
end

function Lifecycle.TrackObject(object)
    if object == nil then return nil end
    if Lifecycle.Dead then
        pcall(function() object:Destroy() end)
        return object
    end
    Lifecycle.Objects[object] = true
    return object
end

function Lifecycle.OnDestroy(fn)
    if type(fn) ~= "function" then return end
    if Lifecycle.Dead then pcall(fn) return end
    table.insert(Lifecycle.Hooks, fn)
end

function Lifecycle.Reset()
    Lifecycle.Dead = false
    Lifecycle.Destroyed = false
    Lifecycle.Connections = {}
    Lifecycle.Hooks = {}
    Lifecycle.Threads = setmetatable({}, { __mode = "k" })
    Lifecycle.Objects = setmetatable({}, { __mode = "k" })
end

function Lifecycle.Kill()
    if Lifecycle.Destroyed then return end
    Lifecycle.Destroyed = true
    Lifecycle.Dead = true

    local hooks = Lifecycle.Hooks
    Lifecycle.Hooks = {}
    for index = #hooks, 1, -1 do pcall(hooks[index]) end

    local threads = Lifecycle.Threads
    Lifecycle.Threads = setmetatable({}, { __mode = "k" })
    local currentThread = coroutine.running()
    for thread in pairs(threads) do
        pcall(function()
            if thread ~= currentThread and coroutine.status(thread) ~= "dead" then
                rawTask.cancel(thread)
            end
        end)
    end

    local connections = Lifecycle.Connections
    Lifecycle.Connections = {}
    for _, connection in ipairs(connections) do
        pcall(function() connection:Disconnect() end)
    end

    local objects = Lifecycle.Objects
    Lifecycle.Objects = setmetatable({}, { __mode = "k" })
    local roots = {}
    for object in pairs(objects) do roots[#roots + 1] = object end
    for _, object in ipairs(roots) do
        pcall(function()
            if object.Parent then object:Destroy() end
        end)
    end
    for _, object in ipairs(roots) do
        pcall(function() object:Destroy() end)
    end

    pcall(function()
        UserInputService.MouseIconEnabled = true
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
    end)
end

local TaskProxy = setmetatable({}, {
    __index = function(_, key)
        if key == "spawn" then
            return function(fn, ...)
                if type(fn) ~= "function" or Lifecycle.Dead then return nil end
                return Lifecycle.TrackThread(rawTask.spawn(function(...)
                    if Lifecycle.Dead then return end
                    return fn(...)
                end, ...))
            end
        elseif key == "delay" then
            return function(duration, fn, ...)
                if Lifecycle.Dead then return nil end
                if type(fn) == "function" then
                    return Lifecycle.TrackThread(rawTask.delay(duration, function(...)
                        if Lifecycle.Dead then return end
                        return fn(...)
                    end, ...))
                end
                return Lifecycle.TrackThread(rawTask.delay(duration, fn))
            end
        elseif key == "defer" then
            return function(fn, ...)
                if type(fn) ~= "function" or Lifecycle.Dead then return nil end
                return Lifecycle.TrackThread(rawTask.defer(function(...)
                    if Lifecycle.Dead then return end
                    return fn(...)
                end, ...))
            end
        end
        return rawTask[key]
    end,
})
local task = TaskProxy

local InstanceProxy = setmetatable({}, {
    __index = function(_, key)
        if key == "new" then
            return function(className, parent)
                local object = rawInstance.new(className, parent)
                if Lifecycle.Dead then
                    pcall(function() object:Destroy() end)
                else
                    Lifecycle.Objects[object] = true
                end
                return object
            end
        end
        return rawInstance[key]
    end,
})
local Instance = InstanceProxy

local defer = (task and task.defer) or function(fn)
    if type(fn) ~= "function" then return end
    task.spawn(function()
        task.wait()
        local ok, err = pcall(fn)
        if not ok then warn("[defer]", err) end
    end)
end

local DepthOfFieldEffect = Instance.new("DepthOfFieldEffect")
DepthOfFieldEffect.Name = "FengBlurDOF"
DepthOfFieldEffect.Enabled = false

local function safeDisconnect(conn) if conn then pcall(conn.Disconnect, conn) end end

local Animation = {}
do
    local _RunService = RunService
    local _state = setmetatable({}, {__mode = "k"})
    function Animation.Apply(theme, root, shineEnabled)
        if not root then return end
        local st = _state[root]
        if st and st.conn then safeDisconnect(st.conn) end
        st = {conn = nil}; _state[root] = st
        if not theme or not shineEnabled or not theme.ShineEnabled or not theme.Shine then return end
        local cfg = theme.Shine
        local speed = cfg.Speed or 0.5
        local rotSpeed = cfg.RotationSpeed or 25
        local colorSeq = cfg.ColorSequence
        local doStroke = theme.StrokeShine and theme.StrokeDark and theme.Accent
        st.conn = Lifecycle.Track(_RunService.RenderStepped:Connect(function(dt)
            for _, obj in ipairs(root:GetDescendants()) do
                if obj:IsA("UIGradient") then
                    local t = (obj:GetAttribute("_t") or 0) + dt * speed
                    obj:SetAttribute("_t", t)
                    obj.Rotation = (t * rotSpeed) % 360
                    obj.Offset = Vector2.new(math.sin(t * 0.6) * 0.18, obj.Offset.Y)
                    if colorSeq then obj.Color = colorSeq end
                elseif doStroke and obj:IsA("UIStroke") then
                    local t = (obj:GetAttribute("_t") or 0) + dt * speed
                    obj:SetAttribute("_t", t)
                    local pulse = (math.sin(t) + 1) / 2
                    obj.Thickness = 1.25 + pulse * 1.25
                    obj.Color = theme.StrokeDark:Lerp(theme.Accent, pulse)
                end
            end
        end))
        return st.conn
    end
end

local Themes = {
    Dark = { Main=Color3.fromRGB(13,13,13), Top=Color3.fromRGB(28,28,30), Text=Color3.fromRGB(240,240,245), Accent=Color3.fromRGB(80,140,255), Stroke=Color3.fromRGB(45,45,48), SubText=Color3.fromRGB(160,160,170), Element=Color3.fromRGB(45,45,50), Hover=Color3.fromRGB(60,60,70), ShineEnabled=true, Shine={Speed=0.4,RotationSpeed=20,ColorSequence=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(40,40,40)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(105,105,105)),ColorSequenceKeypoint.new(1,Color3.fromRGB(40,40,40))})}, StrokeShine=true, StrokeDark=Color3.fromRGB(40,40,40) },
}
local CurrentTheme = Themes.Dark

local SapphireStyle = {
    WindowTransparency = 0.06,
    SurfaceTransparency = 0.30,
    StrokeTransparency = 0.55,
    Radius = 12,
    GradientRotation = 45,
    Background = Color3.fromRGB(6, 6, 9),
    BackgroundAlt = Color3.fromRGB(36, 38, 46),
    Surface = Color3.fromRGB(12, 12, 16),
    Elevated = Color3.fromRGB(24, 25, 32),
    Stroke = Color3.fromRGB(88, 92, 110),
    Divider = Color3.fromRGB(52, 54, 66),
}

local Registry = {}
local ConfigObjects = {}
local ThemeListeners = {}
local function clamp(v, min, max) return math.max(min, math.min(max, v)) end
local function AddToRegistry(obj, prop, key)
    local val = CurrentTheme[key] or Themes.Dark[key] or Color3.new(1,1,1)
    table.insert(Registry, {Object = obj, Property = prop, Type = key})
    obj[prop] = val
end
local function Tween(obj, props, time)
    TweenService:Create(obj, TweenInfo.new(time or 0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props):Play()
end

local function SerializeValue(v)
    if typeof(v) == "Color3" then
        return { __t = "Color3", hex = v:ToHex() }
    elseif type(v) == "table" then
        local o = {}
        for k, val in pairs(v) do o[k] = SerializeValue(val) end
        return o
    end
    return v
end

local function DeserializeValue(v)
    if type(v) == "table" then
        if v.__t == "Color3" and type(v.hex) == "string" then
            local ok, c = pcall(Color3.fromHex, v.hex)
            return ok and c or Color3.new(1, 1, 1)
        end
        local o = {}
        for k, val in pairs(v) do o[k] = DeserializeValue(val) end
        return o
    end
    return v
end

local ConfigIdCounter = 0
local function NewConfigId(prefix, name)
    ConfigIdCounter = ConfigIdCounter + 1
    return tostring(prefix) .. "::" .. tostring(name or "") .. "::" .. tostring(ConfigIdCounter)
end

local TextGradient = {
    Enabled = true, Time = 0, Accumulator = 0, Paused = false,
    Labels = {}, Objects = {}, Hooks = {}, Skipped = {},
    LabelSet = {}, ObjectSet = {}, SkippedSet = {},
    Accent = nil, Sequence = nil, Root = nil,
}

function TextGradient:_ColorSequence()
    local Accent = CurrentTheme.Accent or Color3.fromRGB(80, 140, 255)
    if TextGradient.Accent == Accent and TextGradient.Sequence ~= nil then
        return TextGradient.Sequence
    end
    TextGradient.Accent = Accent
    TextGradient.Sequence = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Accent:Lerp(Color3.new(1, 1, 1), 0.2)),
        ColorSequenceKeypoint.new(0.55, Color3.new(1, 1, 1)),
        ColorSequenceKeypoint.new(1, Accent:Lerp(Color3.new(1, 1, 1), 0.35)),
    })
    return TextGradient.Sequence
end

function TextGradient:Skip(Label)
    if not Label then return end
    TextGradient.SkippedSet[Label] = true
    local g = Label:FindFirstChild("FengTextGrad")
    if g then g:Destroy() end
    if TextGradient.LabelSet[Label] then
        TextGradient.LabelSet[Label] = nil
        local Index = table.find(TextGradient.Labels, Label)
        if Index then table.remove(TextGradient.Labels, Index) end
    end
end

function TextGradient:IsSkipped(Label)
    return Label ~= nil and TextGradient.SkippedSet[Label] == true
end

function TextGradient:_Apply(Label)
    if not Label or not Label.Parent then return nil end
    if TextGradient.SkippedSet[Label] then return nil end
    local Gradient = Label:FindFirstChild("FengTextGrad")
    if not TextGradient.Enabled then
        if Gradient then Gradient:Destroy() end
        return nil
    end
    if not Gradient then
        Gradient = Instance.new("UIGradient")
        Gradient.Name = "FengTextGrad"
        Gradient.Parent = Label
    end
    Gradient.Rotation = 0
    Gradient.Color = TextGradient:_ColorSequence()
    local SweepX = ((TextGradient.Time * 0.9) % 2) - 1
    Gradient.Offset = Vector2.new(SweepX, 0)
    if not TextGradient.ObjectSet[Gradient] then
        TextGradient.ObjectSet[Gradient] = true
        table.insert(TextGradient.Objects, Gradient)
    end
    return Gradient
end

function TextGradient:Add(Label)
    if not Label then return Label end
    if TextGradient.SkippedSet[Label] then return Label end
    if TextGradient.LabelSet[Label] then
        TextGradient:_Apply(Label)
        return Label
    end
    TextGradient.LabelSet[Label] = true
    table.insert(TextGradient.Labels, Label)
    TextGradient:_Apply(Label)
    return Label
end

function TextGradient:RefreshAll()
    table.clear(TextGradient.Objects)
    table.clear(TextGradient.ObjectSet)
    local Kept = {}
    for i = 1, #TextGradient.Labels do
        local Label = TextGradient.Labels[i]
        if Label and Label.Parent then
            Kept[#Kept + 1] = Label
        elseif Label then
            TextGradient.LabelSet[Label] = nil
        end
    end
    TextGradient.Labels = Kept
    for i = 1, #Kept do TextGradient:_Apply(Kept[i]) end
end

function TextGradient:SetEnabled(Enabled)
    TextGradient.Enabled = Enabled == true
    if not TextGradient.Enabled then TextGradient.Accumulator = 0 end
    TextGradient:RefreshAll()
end

function TextGradient:SetPaused(Paused)
    TextGradient.Paused = Paused == true
    if TextGradient.Paused then TextGradient.Accumulator = 0 end
end

function TextGradient:Animate(dt)
    if not TextGradient.Enabled or TextGradient.Paused then return end
    local Root = TextGradient.Root
    if Root ~= nil and Root.Parent == nil then
        TextGradient.Paused = true
        return
    end
    TextGradient.Accumulator = TextGradient.Accumulator + (dt or 0)
    if TextGradient.Accumulator < (1 / 30) then return end
    local ResolvedDt = TextGradient.Accumulator
    TextGradient.Accumulator = 0
    TextGradient.Time = TextGradient.Time + ResolvedDt
    local SweepX = ((TextGradient.Time * 0.9) % 2) - 1
    local Offset = Vector2.new(SweepX, 0)
    local Objects = TextGradient.Objects
    for Index = #Objects, 1, -1 do
        local Gradient = Objects[Index]
        if Gradient and Gradient.Parent then
            Gradient.Rotation = 0
            Gradient.Offset = Offset
        else
            if Gradient then TextGradient.ObjectSet[Gradient] = nil end
            table.remove(Objects, Index)
        end
    end
end

function TextGradient:AttachHook(root)
    if not root then return end
    if TextGradient.Root == nil then TextGradient.Root = root end
    local Pending, Scheduled = {}, false
    local function Flush()
        Scheduled = false
        local Batch = Pending
        Pending = {}
        for i = 1, #Batch do
            local Object = Batch[i]
            if Object and Object.Parent then TextGradient:Add(Object) end
        end
    end
    local function Enqueue(Object)
        table.insert(Pending, Object)
        if not Scheduled then
            Scheduled = true
            task.defer(Flush)
        end
    end
    local conn = Lifecycle.Track(root.DescendantAdded:Connect(function(Object)
        if Object:IsA("TextLabel") or Object:IsA("TextBox") or Object:IsA("TextButton") then
            Enqueue(Object)
        end
    end))
    table.insert(TextGradient.Hooks, conn)
    task.spawn(function()
        for _, Object in ipairs(root:GetDescendants()) do
            if Object:IsA("TextLabel") or Object:IsA("TextBox") or Object:IsA("TextButton") then
                TextGradient:Add(Object)
            end
        end
    end)
end

Lifecycle.Track(RunService.RenderStepped:Connect(function(dt) TextGradient:Animate(dt) end))

local StatsGraph = {}
do
    local BarCount = 15
    local Kits = {}

    local function DrawGraph(g, mode)
        local cols, vals = g.cols, g.vals
        local count = #cols
        local sum, peak = 0, 0
        for i = 2, count do
            local v = vals[cols[i]] or 0
            sum = sum + v
            if v > peak then peak = v end
        end
        local avg = sum / math.max(1, count - 1)
        local top = math.max(g.floor, peak * 1.15)
        g.avg.Text = "平均 " .. math.floor(avg + 0.5)
        local avgPos = UDim2.new(0, 0, 1 - clamp(avg / top, 0.06, 1), -2)
        if mode == "tween" then
            Tween(g.avgLine, { Position = avgPos }, 0.5)
        else
            g.avgLine.Position = avgPos
        end

        for i = 1, count do
            local col = cols[i]
            local slot = i - 2
            local h = clamp((vals[col] or 0) / top, 0.06, 1)
            local fade = slot < 0 and 1 or 0.8 - 0.7 * (slot / (BarCount - 1))
            local pos = UDim2.new(slot / BarCount, 1, 1, -2)
            local size = UDim2.new(1 / BarCount, -1, h, 0)
            if mode == "tween" then
                if i == count then
                    col.Position = UDim2.new(1, 1, 1, -2)
                    col.Size = UDim2.new(1 / BarCount, -1, 0.06, 0)
                    col.BackgroundTransparency = 1
                end
                Tween(col, { Position = pos, Size = size, BackgroundTransparency = fade }, 0.55)
            elseif mode == "intro" then
                col.Position = pos
                col.BackgroundTransparency = fade
                col.Size = UDim2.new(1 / BarCount, -1, 0.06, 0)
                task.delay((i - 1) * 0.03, function()
                    if col.Parent then
                        TweenService:Create(col,
                            TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
                            { Size = size }):Play()
                    end
                end)
            else
                col.Position = pos
                col.Size = size
                col.BackgroundTransparency = fade
            end
        end
    end

    function StatsGraph.Push(key, value, text, show)
        local list = Kits[key]
        if not list then return end
        for index = #list, 1, -1 do
            local g = list[index]
            if not g.value.Parent then
                table.remove(list, index)
            else
                g.value.Text = tostring(text or value)
                local col = table.remove(g.cols, 1)
                if col then
                    g.vals[col] = value
                    g.cols[#g.cols + 1] = col
                end
                if show then
                    local mode = g.dirty and "intro" or "tween"
                    g.dirty = false
                    DrawGraph(g, mode)
                else
                    g.dirty = true
                end
            end
        end
    end

    function StatsGraph.Intro()
        for _, list in pairs(Kits) do
            for _, g in ipairs(list) do
                if g.value.Parent then
                    g.dirty = false
                    DrawGraph(g, "intro")
                end
            end
        end
    end

    function StatsGraph.Build(parent, title, layout, key, floor)
        local card = Instance.new("Frame")
        card.Name = "Stats_" .. tostring(key)
        card.Size = UDim2.new(1 / 3, -6, 1, 0)
        card.LayoutOrder = layout or 1
        card.BorderSizePixel = 0
        card.BackgroundTransparency = 0.3
        card.Parent = parent
        AddToRegistry(card, "BackgroundColor3", "Top")
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
        local stroke = Instance.new("UIStroke")
        stroke.Transparency = 0.68
        stroke.Parent = card
        AddToRegistry(stroke, "Color", "Stroke")
        Lifecycle.Track(card.MouseEnter:Connect(function() Tween(stroke, { Transparency = 0.5 }, 0.2) end))
        Lifecycle.Track(card.MouseLeave:Connect(function() Tween(stroke, { Transparency = 0.68 }, 0.25) end))

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.BorderSizePixel = 0
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = title
        titleLbl.TextSize = 11
        titleLbl.TextTransparency = 0.12
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextYAlignment = Enum.TextYAlignment.Center
        titleLbl.Size = UDim2.new(0.62, 0, 0, 13)
        titleLbl.Position = UDim2.fromOffset(11, 8)
        titleLbl.Parent = card
        AddToRegistry(titleLbl, "TextColor3", "SubText")
        TextGradient:Skip(titleLbl)

        local avgLbl = Instance.new("TextLabel")
        avgLbl.BackgroundTransparency = 1
        avgLbl.BorderSizePixel = 0
        avgLbl.Font = Enum.Font.GothamMedium
        avgLbl.Text = "平均 0"
        avgLbl.TextSize = 10
        avgLbl.TextTransparency = 0.28
        avgLbl.TextXAlignment = Enum.TextXAlignment.Right
        avgLbl.TextYAlignment = Enum.TextYAlignment.Center
        avgLbl.AnchorPoint = Vector2.new(1, 0)
        avgLbl.Size = UDim2.fromOffset(60, 13)
        avgLbl.Position = UDim2.new(1, -22, 0, 8)
        avgLbl.Parent = card
        AddToRegistry(avgLbl, "TextColor3", "SubText")
        TextGradient:Skip(avgLbl)

        local dot = Instance.new("Frame")
        dot.BorderSizePixel = 0
        dot.AnchorPoint = Vector2.new(1, 0)
        dot.Size = UDim2.fromOffset(5, 5)
        dot.Position = UDim2.new(1, -11, 0, 12)
        dot.Parent = card
        AddToRegistry(dot, "BackgroundColor3", "Text")
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
        TweenService:Create(dot,
            TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { BackgroundTransparency = 0.8 }):Play()

        local value = Instance.new("TextLabel")
        value.BackgroundTransparency = 1
        value.BorderSizePixel = 0
        value.Font = Enum.Font.GothamBold
        value.Text = "0"
        value.TextSize = 17
        value.TextXAlignment = Enum.TextXAlignment.Left
        value.TextYAlignment = Enum.TextYAlignment.Center
        value.TextTruncate = Enum.TextTruncate.AtEnd
        value.Size = UDim2.new(1, -22, 0, 22)
        value.Position = UDim2.fromOffset(11, 22)
        value.Parent = card
        AddToRegistry(value, "TextColor3", "Text")
        TextGradient:Skip(value)

        local holder = Instance.new("Frame")
        holder.BackgroundTransparency = 1
        holder.BorderSizePixel = 0
        holder.ClipsDescendants = true
        holder.Size = UDim2.new(1, -22, 1, -54)
        holder.Position = UDim2.fromOffset(11, 46)
        holder.Parent = card

        local base = Instance.new("Frame")
        base.BorderSizePixel = 0
        base.ZIndex = 2
        base.BackgroundTransparency = 0.88
        base.Size = UDim2.new(1, 0, 0, 1)
        base.Position = UDim2.new(0, 0, 1, -1)
        base.Parent = holder
        AddToRegistry(base, "BackgroundColor3", "Text")

        local avgLine = Instance.new("Frame")
        avgLine.BorderSizePixel = 0
        avgLine.ZIndex = 3
        avgLine.BackgroundTransparency = 0.78
        avgLine.Size = UDim2.new(1, 0, 0, 1)
        avgLine.Position = UDim2.new(0, 0, 1, -8)
        avgLine.Parent = holder
        AddToRegistry(avgLine, "BackgroundColor3", "Text")

        local kit = { cols = {}, vals = {}, value = value, avg = avgLbl, avgLine = avgLine, floor = floor or 60, dirty = true }
        for i = 1, BarCount + 1 do
            local bar = Instance.new("Frame")
            bar.BorderSizePixel = 0
            bar.AnchorPoint = Vector2.new(0, 1)
            bar.Size = UDim2.new(1 / BarCount, -1, 0.06, 0)
            bar.Position = UDim2.new((i - 2) / BarCount, 1, 1, -2)
            bar.BackgroundTransparency = 1
            bar.Parent = holder
            AddToRegistry(bar, "BackgroundColor3", "Text")
            Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3)
            local grad = Instance.new("UIGradient")
            grad.Rotation = 90
            grad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 0.55),
            })
            grad.Parent = bar
            kit.cols[i] = bar
            kit.vals[bar] = 0
        end

        local list = Kits[key]
        if not list then
            list = {}
            Kits[key] = list
        end
        list[#list + 1] = kit
        DrawGraph(kit, "snap")
        return card
    end
end

local Playtime = { Seconds = 0, Views = {} }
do
    local PLAYTIME_FILE = "款脚本_Playtime.txt"
    local SECRET_SALT = 8492019
    local LastActivity = os.clock()
    local UserId = LocalPlayer and LocalPlayer.UserId or 0

    local function HashIntegrity(val)
        local num = tonumber(val) or 0
        local h = (num * 31 + SECRET_SALT + UserId) % 999999937
        return string.format("%08x", math.floor(h))
    end

    local function Format(sec)
        return string.format("%d小时 %d分 %d秒",
            math.floor(sec / 3600), math.floor((sec % 3600) / 60), math.floor(sec % 60))
    end

    local function Paint()
        for i = #Playtime.Views, 1, -1 do
            local v = Playtime.Views[i]
            if not v.Label or not v.Label.Parent then
                table.remove(Playtime.Views, i)
            else
                local ratio = clamp(Playtime.Seconds / 36000, 0, 1)
                v.Label.Text = Format(Playtime.Seconds)
                if v.Bar and v.Bar.Parent then
                    v.Bar.Size = UDim2.new(ratio, 0, 1, 0)
                end
                if v.Hint and v.Hint.Parent then
                    v.Hint.Text = string.format("10小时成就 · %.1f%%", ratio * 100)
                end
            end
        end
    end

    function Playtime.Format(sec) return Format(sec or Playtime.Seconds) end

    function Playtime.Bind(label, bar, hint)
        table.insert(Playtime.Views, { Label = label, Bar = bar, Hint = hint })
        local ratio = clamp(Playtime.Seconds / 36000, 0, 1)
        if label then label.Text = Format(Playtime.Seconds) end
        if bar then bar.Size = UDim2.new(ratio, 0, 1, 0) end
        if hint then hint.Text = string.format("10小时成就 · %.1f%%", ratio * 100) end
        return label
    end

    local function LoadPlaytimeData()
        if isfile and readfile and isfile(PLAYTIME_FILE) then
            pcall(function()
                local raw = readfile(PLAYTIME_FILE)
                local parts = string.split(raw, "||")
                if #parts == 2 then
                    local sec = tonumber(parts[1]) or 0
                    if parts[2] == HashIntegrity(sec) then
                        Playtime.Seconds = sec
                    end
                end
            end)
        end
    end

    function Playtime.Save()
        if writefile then
            local sec = math.floor(Playtime.Seconds)
            local playContent = tostring(sec) .. "||" .. HashIntegrity(sec)
            pcall(writefile, PLAYTIME_FILE, playContent)
        end
    end

    function Playtime.Touch() LastActivity = os.clock() end

    LoadPlaytimeData()

    Lifecycle.Track(UserInputService.InputBegan:Connect(function() Playtime.Touch() end))
    Lifecycle.Track(UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            Playtime.Touch()
        end
    end))
    Playtime.Touch()

    task.spawn(function()
        local saveTimer = 0
        while true do
            task.wait(1)
            if (os.clock() - LastActivity) <= 1800 then
                Playtime.Seconds = Playtime.Seconds + 1
            end
            saveTimer = saveTimer + 1
            if saveTimer >= 15 then
                saveTimer = 0
                Playtime.Save()
            end
            Paint()
        end
    end)
    Playtime.Save()
end

local FengUI = {}
FengUI.TextGradient = TextGradient

function FengUI:SetTheme(name)
    if Themes[name] then
        CurrentTheme = Themes[name]
        for i = 1, #Registry do
            local r = Registry[i]
            local obj = r.Object
            if obj then
                local Target = CurrentTheme[r.Type]
                if Target ~= nil and obj[r.Property] ~= Target then
                    Tween(obj, {[r.Property] = Target})
                end
            end
        end
        pcall(function()
            for i = 1, #ThemeListeners do ThemeListeners[i]() end
        end)
        TextGradient:RefreshAll()
    end
end

function FengUI:SaveConfig(name, folder)
    name   = tostring(name or "config")
    folder = tostring(folder or "款脚本配置")
    local ok, err = pcall(function()
        if not isfolder(folder) then makefolder(folder) end
        local data = {}
        for id, obj in pairs(ConfigObjects) do
            if obj then
                local v
                if type(obj.Get) == "function" then
                    local ok2, got = pcall(obj.Get)
                    if ok2 then v = got end
                else
                    v = obj.Value
                end
                if v ~= nil then
                    data[id] = SerializeValue(v)
                end
            end
        end
        local encoded = HttpService:JSONEncode(data)
        writefile(folder.."/"..name..".json", encoded)
    end)
    if not ok then warn("SaveConfig error:", err) end
    return ok
end

function FengUI:LoadConfig(path)
    if type(path) ~= "string" then return false end
    if not pcall(isfile, path) then return false end
    if not isfile(path) then return false end

    local ok, raw = pcall(readfile, path)
    if not ok or not raw then return false end

    local ok2, decoded = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not ok2 or type(decoded) ~= "table" then return false end

    FengUI._loading = true
    for id, rawVal in pairs(decoded) do
        local obj = ConfigObjects[id]
        if obj and type(obj.Set) == "function" then
            local value = DeserializeValue(rawVal)
            pcall(function() obj.Set(value) end)
        end
    end
    FengUI._loading = false
    return true
end

local MediaManager = {Folder = "FengMediaCache"}
function MediaManager:SetFolder(f) self.Folder = f end
function MediaManager:_init(sub)
    pcall(function()
        if not isfolder(self.Folder) then makefolder(self.Folder) end
        local p = self.Folder.."/"..sub
        if not isfolder(p) then makefolder(p) end
    end)
end
function MediaManager:_rname(ext)
    local s = "abcdefghijklmnopqrstuvwxyz0123456789"
    local n = ""
    for _=1,12 do local i=math.random(1,#s) n=n..s:sub(i,i) end
    return n.."."..ext
end
function MediaManager:Audio(src, noDownload)
    if type(src) ~= "string" or src == "" then return "" end
    if src:match("^rbxassetid://") or src:match("^rbxasset://") then return src end
    if src:match("^%d+$") then return "rbxassetid://"..src end
    if not src:match("^https?://") then return "" end
    local ext = (src:match("%.(%a+)%??[^/]*$") or "mp3"):lower()
    if not ({mp3=1,ogg=1,wav=1,flac=1})[ext] then ext = "mp3" end
    self:_init("audio")
    local dir = self.Folder.."/audio"
    local mapPath = dir.."/_map.json"
    local hs = HttpService
    local map = {}
    pcall(function() if isfile(mapPath) then local ok,d = pcall(hs.JSONDecode, hs, readfile(mapPath)); if ok and type(d) == "table" then map = d end end end)
    local key = tostring(#src).."_"..src:sub(1,40):gsub("[^%w]","")
    if map[key] then
        local cp = dir.."/"..map[key]
        if isfile(cp) then local ok,a = pcall(getcustomasset, cp); if ok and a and a ~= "" then return a end end
        map[key] = nil
    end
    if noDownload then return nil end
    local fname = self:_rname(ext)
    local path = dir.."/"..fname
    local body = nil
    local reqOk = pcall(function()
        local req = (syn and syn.request) or http_request or request
        local r = req({Url=src, Method="GET", Headers={["User-Agent"]="Roblox/WinInet"}})
        if r and r.Body and #r.Body > 128 then
            local peek = r.Body:sub(1,15):lower()
            if peek:find("<!doctype") or peek:find("<html") then return end
            body = r.Body; writefile(path, body)
        end
    end)
    if reqOk and body and isfile(path) then
        local ok2,a = pcall(getcustomasset, path)
        if ok2 and a and a ~= "" then
            map[key] = fname
            pcall(function() local ok3,enc = pcall(hs.JSONEncode, hs, map); if ok3 then writefile(mapPath, enc) end end)
            return a
        end
    end
    return ""
end
function MediaManager:Video(src)
    if type(src) ~= "string" or src == "" then return "" end
    if src:match("^rbxassetid://") or src:match("^rbxasset://") then return src end
    if src:match("^%d+$") then return "rbxassetid://"..src end
    if not src:match("^https?://") then return "" end
    local ext = (src:match("%.(%a+)%??[^/]*$") or "webm"):lower()
    if not ({webm=1,mp4=1,ogg=1,mov=1})[ext] then ext = "webm" end
    if ext == "mp4" or ext == "mov" then ext = "webm" end
    self:_init("videos")
    local dir = self.Folder.."/videos"
    local mapPath = dir.."/_map.json"
    local hs = HttpService
    local map = {}
    pcall(function() if isfile(mapPath) then local ok,d = pcall(hs.JSONDecode, hs, readfile(mapPath)); if ok and type(d) == "table" then map = d end end end)
    local key = tostring(#src).."_"..src:sub(1,40):gsub("[^%w]","")
    if map[key] then
        local cp = dir.."/"..map[key]
        if isfile(cp) then local ok,a = pcall(getcustomasset, cp); if ok and a and a ~= "" then return a end end
        map[key] = nil
    end
    local fname = self:_rname(ext)
    local path = dir.."/"..fname
    local body = nil
    local reqOk = pcall(function()
        local req = (syn and syn.request) or http_request or request
        local r = req({Url=src, Method="GET", Headers={["User-Agent"]="Roblox/WinInet"}})
        if r and r.Body and #r.Body > 512 then
            local peek = r.Body:sub(1,15):lower()
            if peek:find("<!doctype") or peek:find("<html") then return end
            body = r.Body; writefile(path, body)
        end
    end)
    if reqOk and body and isfile(path) then
        local ok2,a = pcall(getcustomasset, path)
        if ok2 and a and a ~= "" then
            map[key] = fname
            pcall(function() local ok3,enc = pcall(hs.JSONEncode, hs, map); if ok3 then writefile(mapPath, enc) end end)
            return a
        end
    end
    return ""
end
function MediaManager:Image(src)
    if type(src) ~= "string" or src == "" then return "" end
    if src:match("^rbxassetid://") or src:match("^rbxasset://") then return src end
    if src:match("^%d+$") then return "rbxassetid://"..src end
    if not src:match("^https?://") then return "" end
    local ext = (src:match("%.(%a+)%??[^/]*$") or "png"):lower()
    if not ({png=1,jpg=1,jpeg=1,webp=1,gif=1})[ext] then ext = "png" end
    self:_init("images")
    local dir = self.Folder.."/images"
    local mapPath = dir.."/_map.json"
    local hs = HttpService
    local map = {}
    pcall(function() if isfile(mapPath) then local ok,d = pcall(hs.JSONDecode, hs, readfile(mapPath)); if ok and type(d) == "table" then map = d end end end)
    local key = tostring(#src).."_"..src:sub(1,40):gsub("[^%w]","")
    if map[key] then
        local cp = dir.."/"..map[key]
        if isfile(cp) then local ok,a = pcall(getcustomasset, cp); if ok and a and a ~= "" then return a end end
        map[key] = nil
    end
    local fname = self:_rname(ext)
    local path = dir.."/"..fname
    local body = nil
    local reqOk = pcall(function()
        local req = (syn and syn.request) or http_request or request
        local r = req({Url=src, Method="GET", Headers={["User-Agent"]="Roblox/WinInet"}})
        if r and r.Body and #r.Body > 128 then
            local peek = r.Body:sub(1,15):lower()
            if peek:find("<!doctype") or peek:find("<html") then return end
            body = r.Body; writefile(path, body)
        end
    end)
    if reqOk and body and isfile(path) then
        local ok2,a = pcall(getcustomasset, path)
        if ok2 and a and a ~= "" then
            map[key] = fname
            pcall(function() local ok3,enc = pcall(hs.JSONEncode, hs, map); if ok3 then writefile(mapPath, enc) end end)
            return a
        end
    end
    return ""
end

local function createLockOverlay(parent, defaultTitle)
    local cornerRadius = UDim.new(0, 8)
    for _, child in ipairs(parent:GetChildren()) do
        if child:IsA("UICorner") then cornerRadius = child.CornerRadius; break end
    end
    local lockFrame = Instance.new("TextButton")
    lockFrame.Size = UDim2.new(1, 0, 1, 0)
    lockFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    lockFrame.BackgroundTransparency = 0.6
    lockFrame.Text = ""; lockFrame.AutoButtonColor = false
    lockFrame.Active = true; lockFrame.Visible = false; lockFrame.ZIndex = 10
    lockFrame.Parent = parent
    local corner = Instance.new("UICorner")
    corner.CornerRadius = cornerRadius; corner.Parent = lockFrame
    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 1, 0)
    container.BackgroundTransparency = 1; container.Parent = lockFrame
    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 8); layout.Parent = container
    local lockIcon = Instance.new("ImageLabel")
    lockIcon.Size = UDim2.new(0, 18, 0, 18)
    lockIcon.BackgroundTransparency = 1
    lockIcon.Image = "rbxassetid://12060512624"
    lockIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    lockIcon.ImageTransparency = 0.1; lockIcon.Parent = container
    local lockLabel = Instance.new("TextLabel")
    lockLabel.Size = UDim2.new(0, 0, 0, 20)
    lockLabel.BackgroundTransparency = 1
    lockLabel.Font = Enum.Font.GothamBold
    lockLabel.Text = defaultTitle or "已锁定"
    lockLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    lockLabel.TextTransparency = 0.2; lockLabel.TextSize = 14
    lockLabel.AutomaticSize = Enum.AutomaticSize.X
    lockLabel.Parent = container
    TextGradient:Skip(lockLabel)
    return lockFrame, lockLabel
end

local function formatIconAsset(asset, default)
    if asset == nil or asset == "" then return default end
    if type(asset) == "number" then
        return "rbxassetid://" .. tostring(asset)
    elseif type(asset) == "string" then
        if tonumber(asset) then
            return "rbxassetid://" .. asset
        elseif asset:match("^rbxassetid://") or asset:match("^rbxasset://") or asset:match("^http") then
            return asset
        else
            return "rbxassetid://" .. asset
        end
    end
    return default
end

local CHESSBOARD_IMAGE = "http://www.roblox.com/asset/?id=14204231522"

local function createSectionBuilder(parent, contentContainer, elementWidth, windowCount, window)
    local win = window
    local padding = parent:FindFirstChild("SectionPadding")
    if not padding then
        padding = Instance.new("UIPadding")
        padding.Name = "SectionPadding"
        padding.PaddingLeft = UDim.new(0.04, 0); padding.Parent = parent
    end
    local child = {}

    local function miRow(parentFrame, height)
        height = height or 42
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, height)
        row.BackgroundTransparency = 1; row.BorderSizePixel = 0
        row.ClipsDescendants = false; row.Parent = parentFrame
        local line = Instance.new("Frame")
        line.Size = UDim2.new(1, -20, 0, 1)
        line.Position = UDim2.new(0, 10, 1, -1)
        line.BackgroundColor3 = CurrentTheme.Stroke
        line.BackgroundTransparency = 0.65; line.BorderSizePixel = 0
        line.Parent = row
        AddToRegistry(line, "BackgroundColor3", "Stroke")
        return row
    end

    local function miIcon(parentFrame, asset, size, x, y)
        size = size or 18
        local icon = Instance.new("ImageLabel")
        icon.Size = UDim2.new(0, size, 0, size)
        icon.Position = UDim2.new(0, x or 15, 0, y or 12)
        icon.BackgroundTransparency = 1; icon.BorderSizePixel = 0
        icon.ImageColor3 = CurrentTheme.Text
        icon.ImageTransparency = 0.25
        icon.ScaleType = Enum.ScaleType.Fit
        if type(asset) == "number" then icon.Image = "rbxassetid://"..tostring(asset)
        elseif type(asset) == "string" and asset ~= "" then
            if tonumber(asset) then icon.Image = "rbxassetid://"..asset
            elseif asset:match("^rbxassetid://") or asset:match("^http") or asset:match("^rbxasset://") then icon.Image = asset
            else icon.Image = "rbxassetid://"..asset end
        end
        icon.Parent = parentFrame
        AddToRegistry(icon, "ImageColor3", "Text")
        return icon
    end

    local function miLabel(parentFrame, text, x, y, w, size)
        local lbl = Instance.new("TextLabel")
        lbl.Text = text or ""
        lbl.Position = UDim2.new(0, x or 15, 0, y or 12)
        lbl.Size = w or UDim2.new(1, -30, 0, 18)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = size or 13
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.Parent = parentFrame
        AddToRegistry(lbl, "TextColor3", "Text")
        return lbl
    end

    local function safeConfig(config)
        if type(config) ~= "table" then
            return { Name = tostring(config or "") }
        end
        return config
    end

    child.Button = function(_, config)
        config = safeConfig(config)
        local btnText = config.Name or config.Text or ""
        local callback = config.Callback or function() end
        local parent = config.Parent or contentHolder
        local Tile = miRow(parent, 42)
        local TitleLbl = miLabel(Tile, btnText, 15, 12, UDim2.new(1, -30, 0, 18), 13)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        local ClickBtn = Instance.new("TextButton")
        ClickBtn.Size = UDim2.new(1, 0, 1, 0)
        ClickBtn.BackgroundTransparency = 1; ClickBtn.Text = ""
        ClickBtn.AutoButtonColor = false; ClickBtn.Parent = Tile
        ClickBtn.Active = not locked
        local function updateLock(state) locked = state; lockFrame.Visible = state; ClickBtn.Active = not state end
        Lifecycle.Track(ClickBtn.MouseEnter:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 0.65}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseLeave:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 1}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseButton1Down:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 0.45}, 0.08) end end))
        Lifecycle.Track(ClickBtn.MouseButton1Up:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 0.65}, 0.08) end end))
        Lifecycle.Track(ClickBtn.MouseButton1Click:Connect(function() if not locked then callback() end end))
        local self = {}
        function self.UpdateText(t) TitleLbl.Text = t end
        function self.SetVisible(v) Tile.Visible = v end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        return self
    end

    child.Toggle = function(_, config)
        config = safeConfig(config)
        local toggleText = config.Name or ""
        local Enabled = config.Value or false
        local callback = config.Callback or function() end
        local controlId = NewConfigId("Toggle", toggleText)
        local parent = config.Parent or contentHolder
        local Tile = miRow(parent, 42)
        local TitleLbl = miLabel(Tile, toggleText, 15, 12, UDim2.new(1, -75, 0, 18), 13)
        local Switch = Instance.new("Frame")
        Switch.Size = UDim2.new(0, 30, 0, 18)
        Switch.Position = UDim2.new(1, -41, 0.5, -9)
        Switch.BackgroundColor3 = Enabled and CurrentTheme.Accent or Color3.fromRGB(10, 13, 21)
        Switch.BorderSizePixel = 0; Switch.Parent = Tile
        Instance.new("UICorner", Switch).CornerRadius = UDim.new(1, 0)
        local SwStroke = Instance.new("UIStroke")
        SwStroke.Thickness = 1
        SwStroke.Transparency = Enabled and 1 or 0.65
        SwStroke.Color = CurrentTheme.Stroke; SwStroke.Parent = Switch
        table.insert(ThemeListeners, function() SwStroke.Color = CurrentTheme.Stroke; if not Enabled then SwStroke.Transparency = 0.65 end end)
        local Dot = Instance.new("Frame")
        Dot.Size = UDim2.new(0, 16, 0, 16)
        Dot.Position = Enabled and UDim2.new(1, -17, 0.5, -8) or UDim2.new(0, 1, 0.5, -8)
        Dot.BackgroundColor3 = Color3.new(1, 1, 1); Dot.BorderSizePixel = 0
        Dot.Parent = Switch
        Instance.new("UICorner", Dot).CornerRadius = UDim.new(1, 0)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        local ClickBtn = Instance.new("TextButton")
        ClickBtn.Size = UDim2.new(1, 0, 1, 0)
        ClickBtn.BackgroundTransparency = 1; ClickBtn.Text = ""
        ClickBtn.AutoButtonColor = false; ClickBtn.Parent = Tile
        ClickBtn.Active = not locked
        local function updateLock(state) locked = state; lockFrame.Visible = state; ClickBtn.Active = not state end
        local function ApplyUI(v)
            Enabled = v
            if Enabled then
                Tween(Switch, {BackgroundColor3 = CurrentTheme.Accent}, 0.18)
                Tween(SwStroke, {Transparency = 1}, 0.18)
                Tween(Dot, {Position = UDim2.new(1, -17, 0.5, -8)}, 0.18)
            else
                Tween(Switch, {BackgroundColor3 = Color3.fromRGB(10, 13, 21)}, 0.18)
                Tween(SwStroke, {Transparency = 0.65}, 0.18)
                Tween(Dot, {Position = UDim2.new(0, 1, 0.5, -8)}, 0.18)
            end
        end
        ConfigObjects[controlId] = {
            Type = "Toggle",
            Value = Enabled,
            Get = function() return Enabled end,
            Set = function(v)
                if locked then return end
                v = v == true
                ApplyUI(v)
                ConfigObjects[controlId].Value = v
                callback(v)
            end,
        }
        Lifecycle.Track(ClickBtn.MouseEnter:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 0.65}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseLeave:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 1}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseButton1Click:Connect(function() if locked then return end; ApplyUI(not Enabled); ConfigObjects[controlId].Value = Enabled; callback(Enabled) end))
        local self = {}
        function self.GetValue() return Enabled end
        function self.SetValue(v) if not locked then ConfigObjects[controlId].Set(v) end end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        function self.SetVisible(v) Tile.Visible = v end
        return self
    end

    child.Slider = function(_, config)
        config = safeConfig(config)
        local sliderText = config.Name or ""
        local valueTable = config.Value or {}
        local min = valueTable.Min
        local max = valueTable.Max
        local default = valueTable.Default
        local callback = config.Callback or function() end
        local unlimited = (min == nil and max == nil)
        min = tonumber(min); max = tonumber(max)
        local Rounding = config.Rounding or 0
        local Val = tonumber(default) or (min or 0)
        local controlId = NewConfigId("Slider", sliderText)
        local parent = config.Parent or contentHolder
        local Tile = miRow(parent, 42)
        local rowH = 22
        local TitleLbl = miLabel(Tile, sliderText, 15, 0, UDim2.new(0, 90, 0, rowH), 13)
        TitleLbl.Position = UDim2.new(0, 15, 0.5, -rowH/2)
        local numW = unlimited and 72 or 52
        local ValueFrame = Instance.new("Frame")
        ValueFrame.Size = UDim2.new(0, numW, 0, rowH)
        ValueFrame.Position = UDim2.new(1, -(numW + 10), 0.5, -rowH/2)
        ValueFrame.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
        ValueFrame.BackgroundTransparency = 0; ValueFrame.BorderSizePixel = 0
        ValueFrame.ClipsDescendants = true; ValueFrame.Parent = Tile
        Instance.new("UICorner", ValueFrame).CornerRadius = UDim.new(0, 4)
        local ValueStroke = Instance.new("UIStroke")
        ValueStroke.Thickness = 1; ValueStroke.Transparency = 0.65
        ValueStroke.Color = CurrentTheme.Stroke; ValueStroke.Parent = ValueFrame
        table.insert(ThemeListeners, function() ValueStroke.Color = CurrentTheme.Stroke end)
        local ValueLabel = Instance.new("TextBox")
        ValueLabel.Text = tostring(Val)
        ValueLabel.Size = UDim2.new(1, 0, 1, 0)
        ValueLabel.BackgroundTransparency = 1
        ValueLabel.Font = Enum.Font.GothamBold
        ValueLabel.TextSize = 12
        ValueLabel.TextColor3 = CurrentTheme.Text
        ValueLabel.TextXAlignment = Enum.TextXAlignment.Center
        ValueLabel.TextYAlignment = Enum.TextYAlignment.Center
        ValueLabel.ClearTextOnFocus = false
        ValueLabel.Parent = ValueFrame
        AddToRegistry(ValueLabel, "TextColor3", "Text")
        TextGradient:Skip(ValueLabel)
        Lifecycle.Track(ValueLabel.Focused:Connect(function() Tween(ValueStroke, {Transparency = 0.2}, 0.15) end))
        local trackLeft = 15 + 90 + 12
        local trackRight = numW + 10 + 10
        local Track, Fill, Knob, Bar
        if not unlimited then
            Track = Instance.new("Frame")
            Track.Size = UDim2.new(1, -(trackLeft + trackRight), 0, 6)
            Track.Position = UDim2.new(0, trackLeft, 0.5, -3)
            Track.BackgroundColor3 = CurrentTheme.Stroke
            Track.BorderSizePixel = 0; Track.Parent = Tile
            Instance.new("UICorner", Track).CornerRadius = UDim.new(1, 0)
            AddToRegistry(Track, "BackgroundColor3", "Stroke")
            local initP = (min and max and max ~= min) and ((Val - min) / (max - min)) or 0
            Fill = Instance.new("Frame")
            Fill.Size = UDim2.new(initP, 0, 1, 0)
            Fill.BackgroundColor3 = CurrentTheme.Accent
            Fill.BorderSizePixel = 0; Fill.Parent = Track
            Instance.new("UICorner", Fill).CornerRadius = UDim.new(1, 0)
            AddToRegistry(Fill, "BackgroundColor3", "Accent")
            Knob = Instance.new("Frame")
            Knob.Size = UDim2.new(0, 12, 0, 12)
            Knob.AnchorPoint = Vector2.new(0.5, 0.5)
            Knob.Position = UDim2.new(initP, 0, 0.5, 0)
            Knob.BackgroundColor3 = Color3.new(1, 1, 1)
            Knob.BorderSizePixel = 0; Knob.ZIndex = 3; Knob.Parent = Track
            Instance.new("UICorner", Knob).CornerRadius = UDim.new(1, 0)
            Bar = Instance.new("TextButton")
            Bar.Size = UDim2.new(1, 0, 0, 20)
            Bar.Position = UDim2.new(0, 0, 0.5, -10)
            Bar.BackgroundTransparency = 1; Bar.Text = ""
            Bar.ZIndex = 4; Bar.Parent = Track
        end
        local dragging = false
        local function Round(n, decimals)
            local factor = 10^decimals
            return math.floor(n * factor + 0.5) / factor
        end
        local function UpdateSlider(val)
            if unlimited then
                Val = tonumber(val) or Val
                ValueLabel.Text = tostring(Val)
                if ConfigObjects[controlId] then ConfigObjects[controlId].Value = Val end
                callback(Val)
                return
            end
            val = math.clamp(val, min, max)
            val = Round(val, Rounding)
            local ratio = (val - min) / (max - min)
            TweenService:Create(Fill, TweenInfo.new(0.1, Enum.EasingStyle.Linear), {Size = UDim2.new(ratio, 0, 1, 0)}):Play()
            TweenService:Create(Knob, TweenInfo.new(0.1, Enum.EasingStyle.Linear), {Position = UDim2.new(ratio, 0, 0.5, 0)}):Play()
            ValueLabel.Text = tostring(val)
            Val = val
            if ConfigObjects[controlId] then ConfigObjects[controlId].Value = val end
            callback(val)
            return val
        end
        local function GetValueFromInput(input)
            if unlimited or not Track then return Val end
            local absX = Track.AbsolutePosition.X
            local absW = Track.AbsoluteSize.X
            local ratio = math.clamp((input.Position.X - absX) / absW, 0, 1)
            return ratio * (max - min) + min
        end
        if Bar then
            Lifecycle.Track(Bar.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    dragging = true
                    UpdateSlider(GetValueFromInput(input))
                end
            end))
            Lifecycle.Track(Bar.InputEnded:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    dragging = false
                end
            end))
            Lifecycle.Track(UserInputService.InputChanged:Connect(function(input)
                if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                    UpdateSlider(GetValueFromInput(input))
                end
            end))
        end
        Lifecycle.Track(ValueLabel.FocusLost:Connect(function()
            Tween(ValueStroke, {Transparency = 0.65}, 0.15)
            local typed = tonumber(ValueLabel.Text)
            if typed then UpdateSlider(typed) else ValueLabel.Text = tostring(Val) end
        end))
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        if Bar then Bar.Active = not locked end
        ValueLabel.Active = not locked
        local function updateLock(state)
            locked = state
            lockFrame.Visible = state
            if Bar then Bar.Active = not state end
            ValueLabel.Active = not state
        end
        ConfigObjects[controlId] = {
            Type = "Slider",
            Value = Val,
            Get = function() return Val end,
            Set = function(v)
                if locked then return end
                local n = tonumber(v)
                if n then UpdateSlider(n) end
            end,
        }
        table.insert(ThemeListeners, function()
            if Fill then Fill.BackgroundColor3 = CurrentTheme.Accent end
            if Track then Track.BackgroundColor3 = CurrentTheme.Stroke end
            ValueLabel.TextColor3 = CurrentTheme.Text
        end)
        UpdateSlider(Val)
        local self = {}
        function self.GetValue() return Val end
        function self.SetValue(v) if not locked then ConfigObjects[controlId].Set(v) end end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        function self.SetVisible(v) Tile.Visible = v end
        return self
    end

    child.Dropdown = function(_, config)
        config = safeConfig(config)
        local dropText = config.Name or ""
        local options = config.Values or {}
        local selectedValue = config.Value
        local multi = config.Multi == true
        local callback = config.Callback or function() end
        local controlId = NewConfigId("Dropdown", dropText)
        local parent = config.Parent or contentHolder
        local selected = multi and {} or nil
        local function initSelected()
            if multi then
                if type(selectedValue) == "table" then
                    selected = {}
                    for _, v in ipairs(selectedValue) do if table.find(options, v) then table.insert(selected, v) end end
                else selected = {} end
            else
                if selectedValue and table.find(options, selectedValue) then selected = selectedValue else selected = options[1] or "" end
            end
        end
        initSelected()
        local Dropped = false
        local Btn = miRow(parent, 42)
        local Lbl = miLabel(Btn, "", 15, 12, UDim2.new(1, -50, 0, 18), 13)
        local Icon = Instance.new("ImageLabel")
        Icon.Image = "rbxassetid://18865373378"
        Icon.Size = UDim2.new(0, 20, 0, 20)
        Icon.Position = UDim2.new(1, -30, 0.5, -10)
        Icon.BackgroundTransparency = 1; Icon.Parent = Btn
        AddToRegistry(Icon, "ImageColor3", "Accent")
        local ClickBtn = Instance.new("TextButton")
        ClickBtn.Size = UDim2.new(1, 0, 1, 0)
        ClickBtn.BackgroundTransparency = 1; ClickBtn.Text = ""
        ClickBtn.AutoButtonColor = false; ClickBtn.Parent = Btn
        local Container = Instance.new("Frame")
        Container.Size = UDim2.new(1, 0, 0, 0)
        Container.Visible = false; Container.ClipsDescendants = true
        Container.ZIndex = 10
        Container.BackgroundColor3 = CurrentTheme.Main
        Container.BackgroundTransparency = 0.05
        Container.Parent = parent
        Instance.new("UICorner", Container).CornerRadius = UDim.new(0, 8)
        local List = Instance.new("UIListLayout")
        List.SortOrder = Enum.SortOrder.LayoutOrder; List.Parent = Container
        local function updateLabel()
            if multi then
                if #selected == 0 then Lbl.Text = dropText..": (无)"
                else Lbl.Text = dropText..": "..table.concat(selected, ", ") end
            else
                Lbl.Text = dropText..": "..tostring(selected)
            end
        end
        updateLabel()
        local optionButtons = {}
        local function rebuildOptions(optList)
            for _, c in ipairs(Container:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
            optionButtons = {}
            for _, opt in ipairs(optList) do
                local O = Instance.new("TextButton")
                O.Size = UDim2.new(1, 0, 0, 34)
                O.Text = ""; O.BackgroundTransparency = 1
                O.AutoButtonColor = false; O.Parent = Container
                local check = Instance.new("Frame")
                check.Size = UDim2.new(0, 16, 0, 16)
                check.Position = UDim2.new(0, 10, 0.5, -8)
                check.BackgroundColor3 = CurrentTheme.Accent
                check.BackgroundTransparency = 1
                check.ZIndex = 1; check.Parent = O
                Instance.new("UICorner", check).CornerRadius = UDim.new(0, 4)
                local checkMark = Instance.new("ImageLabel")
                checkMark.Size = UDim2.new(0, 12, 0, 12)
                checkMark.Position = UDim2.new(0.5, 0, 0.5, 0)
                checkMark.AnchorPoint = Vector2.new(0.5, 0.5)
                checkMark.BackgroundTransparency = 1
                checkMark.Image = "rbxassetid://16633109272"
                checkMark.ImageTransparency = 1; checkMark.Parent = check
                AddToRegistry(checkMark, "ImageColor3", "Accent")
                local label = Instance.new("TextLabel")
                label.Size = UDim2.new(1, -40, 1, 0)
                label.Position = UDim2.new(0, 36, 0, 0)
                label.BackgroundTransparency = 1
                label.Font = Enum.Font.GothamMedium
                label.Text = opt; label.TextSize = 12
                label.TextXAlignment = Enum.TextXAlignment.Left
                label.Parent = O
                AddToRegistry(label, "TextColor3", "Text")
                Lifecycle.Track(O.MouseEnter:Connect(function() Tween(O, {BackgroundTransparency = 0.1}, 0.15) end))
                Lifecycle.Track(O.MouseLeave:Connect(function() Tween(O, {BackgroundTransparency = 1}, 0.15) end))
                local optData = { button = O, label = label, check = check, checkMark = checkMark, value = opt, selected = false }
                table.insert(optionButtons, optData)
                Lifecycle.Track(O.MouseButton1Click:Connect(function()
                    if locked then return end
                    if multi then
                        local idx = table.find(selected, opt)
                        if idx then table.remove(selected, idx); optData.selected = false
                        else table.insert(selected, opt); optData.selected = true end
                        optData.check.BackgroundTransparency = optData.selected and 0 or 1
                        optData.checkMark.ImageTransparency = optData.selected and 0 or 1
                        updateLabel()
                        if ConfigObjects[controlId] then ConfigObjects[controlId].Value = selected end
                        callback(selected)
                    else
                        selected = opt
                        for _, d in ipairs(optionButtons) do
                            d.selected = (d.value == opt)
                            d.check.BackgroundTransparency = d.selected and 0 or 1
                            d.checkMark.ImageTransparency = d.selected and 0 or 1
                        end
                        updateLabel()
                        if ConfigObjects[controlId] then ConfigObjects[controlId].Value = selected end
                        callback(selected)
                        Dropped = false
                        Tween(Container, {Size = UDim2.new(1, 0, 0, 0)}, 0.28)
                        Tween(Icon, {Rotation = 0}, 0.28)
                        task.wait(0.3)
                        Container.Visible = false
                    end
                end))
            end
            for _, d in ipairs(optionButtons) do
                if multi then d.selected = table.find(selected, d.value) ~= nil else d.selected = (d.value == selected) end
                d.check.BackgroundTransparency = d.selected and 0 or 1
                d.checkMark.ImageTransparency = d.selected and 0 or 1
            end
            if Dropped then
                local targetHeight = #optionButtons * 34
                Tween(Container, {Size = UDim2.new(1, 0, 0, targetHeight)}, 0.2)
            end
        end
        rebuildOptions(options)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Btn, lockedText)
        lockFrame.Visible = locked
        ClickBtn.Active = not locked
        local function updateLock(state)
            locked = state; lockFrame.Visible = state; ClickBtn.Active = not state
            if state then Dropped = false; Container.Visible = false; Tween(Container, {Size = UDim2.new(1, 0, 0, 0)}, 0.1) end
        end
        Lifecycle.Track(ClickBtn.MouseEnter:Connect(function() if not locked then Tween(Btn, {BackgroundTransparency = 0.65}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseLeave:Connect(function() if not locked then Tween(Btn, {BackgroundTransparency = 1}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseButton1Click:Connect(function()
            if locked then return end
            Dropped = not Dropped
            if Dropped then
                Container.Visible = true
                local targetHeight = #optionButtons * 34
                Tween(Container, {Size = UDim2.new(1, 0, 0, targetHeight)}, 0.32)
                Tween(Icon, {Rotation = 180}, 0.32)
            else
                Tween(Container, {Size = UDim2.new(1, 0, 0, 0)}, 0.28)
                Tween(Icon, {Rotation = 0}, 0.28)
                task.wait(0.3)
                Container.Visible = false
            end
        end))
        local function isMouseOver(frame)
            if not frame then return false end
            local m = LocalPlayer:GetMouse()
            local ap, as = frame.AbsolutePosition, frame.AbsoluteSize
            return m.X >= ap.X and m.X <= ap.X + as.X and m.Y >= ap.Y and m.Y <= ap.Y + as.Y
        end
        local globalClickConn
        globalClickConn = Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                if Dropped and not locked then
                    if not isMouseOver(Container) and not isMouseOver(Btn) then
                        Dropped = false
                        Tween(Container, {Size = UDim2.new(1, 0, 0, 0)}, 0.28)
                        Tween(Icon, {Rotation = 0}, 0.28)
                        task.wait(0.3)
                        Container.Visible = false
                    end
                end
            end
        end))
        ConfigObjects[controlId] = {
            Type = "Dropdown",
            Value = multi and selected or selected,
            Get = function()
                if multi then
                    local copy = {}
                    for _, v in ipairs(selected) do copy[v] = true end
                    return copy
                end
                return selected
            end,
            Set = function(val)
                if locked then return end
                if multi then
                    if type(val) == "table" then
                        selected = {}
                        for k, v in pairs(val) do
                            if v == true and type(k) == "string" then
                                if table.find(options, k) then table.insert(selected, k) end
                            elseif v ~= true and v ~= false then
                                if table.find(options, v) then table.insert(selected, v) end
                            end
                        end
                    else selected = {} end
                else
                    if val and table.find(options, val) then selected = val else selected = options[1] or "" end
                end
                for _, d in ipairs(optionButtons) do
                    if multi then d.selected = table.find(selected, d.value) ~= nil else d.selected = (d.value == selected) end
                    d.check.BackgroundTransparency = d.selected and 0 or 1
                    d.checkMark.ImageTransparency = d.selected and 0 or 1
                end
                updateLabel()
                ConfigObjects[controlId].Value = multi and selected or selected
                callback(selected)
            end,
            Refresh = function(newOptions)
                if locked then return end
                options = newOptions or {}
                selected = multi and {} or (options[1] or "")
                rebuildOptions(options)
                updateLabel()
            end
        }
        local self = {}
        function self.GetValue() return selected end
        function self.SetValue(val) if not locked then ConfigObjects[controlId].Set(val) end end
        function self.Refresh(newOptions) if not locked and ConfigObjects[controlId].Refresh then ConfigObjects[controlId].Refresh(newOptions) end end
        function self.SetVisible(state) Btn.Visible = state end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        table.insert(WindowCleanup or {}, function() safeDisconnect(globalClickConn) end)
        return self
    end

    child.Keybind = function(_, config)
        config = safeConfig(config)
        local keyText = config.Name or ""
        local defaultKey = config.Default or Enum.KeyCode.M
        local mode = config.Mode or "Toggle"
        local callback = config.Callback or function() end
        local controlId = NewConfigId("Keybind", keyText)
        local parent = config.Parent or contentHolder
        local state = { Key = defaultKey.Name, Mode = mode, Toggled = false, IsWaiting = false }
        local Tile = miRow(parent, 42)
        local TitleLbl = miLabel(Tile, keyText, 15, 12, UDim2.new(0.6, 0, 0, 18), 13)
        local KeyBtn = Instance.new("TextButton")
        KeyBtn.Size = UDim2.new(0, 0, 0, 30)
        KeyBtn.Position = UDim2.new(1, -10, 0.5, 0)
        KeyBtn.AnchorPoint = Vector2.new(1, 0.5)
        KeyBtn.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
        KeyBtn.BackgroundTransparency = 0; KeyBtn.Text = ""
        KeyBtn.AutoButtonColor = false; KeyBtn.Parent = Tile
        KeyBtn.AutomaticSize = Enum.AutomaticSize.X
        Instance.new("UICorner", KeyBtn).CornerRadius = UDim.new(0, 5)
        local keyStroke = Instance.new("UIStroke")
        keyStroke.Thickness = 1; keyStroke.Transparency = 0.65
        keyStroke.Color = CurrentTheme.Stroke; keyStroke.Parent = KeyBtn
        table.insert(ThemeListeners, function() keyStroke.Color = CurrentTheme.Stroke end)
        local innerLayout = Instance.new("UIListLayout")
        innerLayout.FillDirection = Enum.FillDirection.Horizontal
        innerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        innerLayout.Padding = UDim.new(0, 4)
        innerLayout.SortOrder = Enum.SortOrder.LayoutOrder
        innerLayout.Parent = KeyBtn
        local keyPadding = Instance.new("UIPadding")
        keyPadding.PaddingLeft = UDim.new(0, 7); keyPadding.PaddingRight = UDim.new(0, 8)
        keyPadding.Parent = KeyBtn
        local mouseIco = Instance.new("ImageLabel")
        mouseIco.Size = UDim2.fromOffset(13, 13)
        mouseIco.BackgroundTransparency = 1
        mouseIco.Image = "rbxassetid://10734898592"
        mouseIco.ImageTransparency = 0.35
        mouseIco.LayoutOrder = 1; mouseIco.Parent = KeyBtn
        AddToRegistry(mouseIco, "ImageColor3", "Text")
        local KeyLabel = Instance.new("TextLabel")
        KeyLabel.Text = state.Key
        KeyLabel.Size = UDim2.new(0, 0, 0, 14)
        KeyLabel.BackgroundTransparency = 1
        KeyLabel.Font = Enum.Font.GothamMedium
        KeyLabel.TextSize = 13
        KeyLabel.TextColor3 = CurrentTheme.Text
        KeyLabel.AutomaticSize = Enum.AutomaticSize.X
        KeyLabel.LayoutOrder = 2; KeyLabel.Parent = KeyBtn
        AddToRegistry(KeyLabel, "TextColor3", "Text")
        TextGradient:Skip(KeyLabel)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        KeyBtn.Active = not locked
        local function updateLock(st) locked = st; lockFrame.Visible = st; KeyBtn.Active = not st end
        ConfigObjects[controlId] = {
            Type = "Keybind",
            Value = { Key = state.Key, Mode = state.Mode },
            Get = function() return { Key = state.Key, Mode = state.Mode } end,
            Set = function(val)
                if locked then return end
                if type(val) == "table" then
                    state.Key = val.Key or state.Key
                    state.Mode = val.Mode or state.Mode
                    KeyLabel.Text = state.Key
                    ConfigObjects[controlId].Value = { Key = state.Key, Mode = state.Mode }
                elseif type(val) == "string" then
                    state.Key = val; KeyLabel.Text = val
                    ConfigObjects[controlId].Value = { Key = val, Mode = state.Mode }
                end
            end
        }
        local function updateKeyDisplay(newKey)
            if locked then return end
            state.Key = newKey; KeyLabel.Text = newKey
            ConfigObjects[controlId].Value = { Key = newKey, Mode = state.Mode }
        end
        Lifecycle.Track(KeyBtn.MouseButton1Click:Connect(function()
            if locked or state.IsWaiting then return end
            state.IsWaiting = true; KeyLabel.Text = "..."
            local input = UserInputService.InputBegan:Wait()
            state.IsWaiting = false
            local newKey = nil
            if input.UserInputType == Enum.UserInputType.Keyboard then
                if input.KeyCode.Name ~= "Unknown" then newKey = input.KeyCode.Name end
            elseif input.UserInputType == Enum.UserInputType.MouseButton1 then newKey = "MouseLeft"
            elseif input.UserInputType == Enum.UserInputType.MouseButton2 then newKey = "MouseRight" end
            if newKey then updateKeyDisplay(newKey) else KeyLabel.Text = state.Key end
        end))
        local inputConn, inputEndConn
        inputConn = Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe or locked or state.IsWaiting then return end
            if UserInputService:GetFocusedTextBox() then return end
            local key = state.Key
            if state.Mode == "Toggle" then
                if key == "MouseLeft" and input.UserInputType == Enum.UserInputType.MouseButton1 then state.Toggled = not state.Toggled; pcall(callback, state.Toggled)
                elseif key == "MouseRight" and input.UserInputType == Enum.UserInputType.MouseButton2 then state.Toggled = not state.Toggled; pcall(callback, state.Toggled)
                elseif input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == key then state.Toggled = not state.Toggled; pcall(callback, state.Toggled) end
            elseif state.Mode == "Hold" then
                if key == "MouseLeft" and input.UserInputType == Enum.UserInputType.MouseButton1 then pcall(callback, true)
                elseif key == "MouseRight" and input.UserInputType == Enum.UserInputType.MouseButton2 then pcall(callback, true)
                elseif input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == key then pcall(callback, true) end
            end
        end))
        inputEndConn = Lifecycle.Track(UserInputService.InputEnded:Connect(function(input, gpe)
            if gpe or locked or state.IsWaiting then return end
            if state.Mode == "Hold" then
                local key = state.Key
                if key == "MouseLeft" and input.UserInputType == Enum.UserInputType.MouseButton1 then pcall(callback, false)
                elseif key == "MouseRight" and input.UserInputType == Enum.UserInputType.MouseButton2 then pcall(callback, false)
                elseif input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == key then pcall(callback, false) end
            end
        end))
        local self = {}
        function self.SetValue(val, newMode) if not locked then ConfigObjects[controlId].Set(val, newMode) end end
        function self.GetValue() return { Key = state.Key, Mode = state.Mode } end
        function self.GetState() return state.Toggled end
        function self.SetMode(newMode) if not locked then state.Mode = newMode; ConfigObjects[controlId].Value = { Key = state.Key, Mode = state.Mode } end end
        function self.Destroy() safeDisconnect(inputConn); safeDisconnect(inputEndConn); Tile:Destroy(); ConfigObjects[controlId] = nil end
        function self.SetVisible(vis) Tile.Visible = vis end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        return self
    end

    child.Input = function(_, config)
        config = safeConfig(config)
        local inputText = config.Name or ""
        local default = config.Value or ""
        local callback = config.Callback or function() end
        local options = config or {}
        local placeholder = options.Placeholder or ""
        local finished = options.Finished == true
        local numeric = options.Numeric == true
        local maxLength = options.MaxLength or options.CharacterLimit
        local acceptedChars = options.AcceptedCharacters
        local onChanged = options.OnChanged
        local controlId = NewConfigId("Input", inputText)
        local parent = config.Parent or contentHolder
        local Tile = miRow(parent, 42)
        local NameLbl = miLabel(Tile, inputText, 15, 12, UDim2.new(0.6, 0, 0, 18), 13)
        local BoxContainer = Instance.new("Frame")
        BoxContainer.Size = UDim2.new(0.3, 0, 0, 28)
        BoxContainer.Position = UDim2.new(0.7, -10, 0.5, -14)
        BoxContainer.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
        BoxContainer.BackgroundTransparency = 0
        BoxContainer.ClipsDescendants = true; BoxContainer.BorderSizePixel = 0
        BoxContainer.Parent = Tile
        Instance.new("UICorner", BoxContainer).CornerRadius = UDim.new(0, 6)
        local boxStroke = Instance.new("UIStroke")
        boxStroke.Thickness = 1; boxStroke.Transparency = 0.65
        boxStroke.Color = CurrentTheme.Stroke; boxStroke.Parent = BoxContainer
        table.insert(ThemeListeners, function() boxStroke.Color = CurrentTheme.Stroke end)
        local InputBox = Instance.new("TextBox")
        InputBox.Text = tostring(default)
        InputBox.PlaceholderText = placeholder
        InputBox.Size = UDim2.new(1, -10, 1, 0)
        InputBox.Position = UDim2.new(0, 5, 0, 0)
        InputBox.Font = Enum.Font.GothamBold
        InputBox.TextSize = 13
        InputBox.TextXAlignment = Enum.TextXAlignment.Left
        InputBox.ClearTextOnFocus = false
        InputBox.BackgroundTransparency = 1
        InputBox.Parent = BoxContainer
        AddToRegistry(InputBox, "TextColor3", "Accent")
        TextGradient:Skip(InputBox)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        InputBox.Active = not locked
        local function filterText(text)
            if maxLength then text = text:sub(1, maxLength) end
            if numeric then
                local filtered = text:gsub("[^%d%-]", "")
                if filtered:match("^-") then filtered = "-"..filtered:gsub("-", "") else filtered = filtered:gsub("-", "") end
                return filtered
            end
            if type(acceptedChars) == "function" then return acceptedChars(text)
            elseif acceptedChars == "Alphabetic" then return text:gsub("[^a-zA-Z]", "")
            elseif acceptedChars == "AlphaNumeric" then return text:gsub("[^a-zA-Z0-9]", "") end
            return text
        end
        local function updateValue()
            if locked then return end
            local filtered = filterText(InputBox.Text)
            if filtered ~= InputBox.Text then InputBox.Text = filtered end
            if ConfigObjects[controlId] then ConfigObjects[controlId].Value = filtered end
            if callback then pcall(callback, filtered) end
            if onChanged then pcall(onChanged, filtered) end
        end
        Lifecycle.Track(InputBox.Focused:Connect(function() if not locked then Tween(boxStroke, {Transparency = 0.2}, 0.15) end end))
        Lifecycle.Track(InputBox.FocusLost:Connect(function()
            Tween(boxStroke, {Transparency = 0.65}, 0.15)
            if finished then updateValue() end
        end))
        if not finished then
            Lifecycle.Track(InputBox:GetPropertyChangedSignal("Text"):Connect(function()
                if locked then return end
                local raw = InputBox.Text
                local filtered = filterText(raw)
                if filtered ~= raw then InputBox.Text = filtered end
                if ConfigObjects[controlId] then ConfigObjects[controlId].Value = InputBox.Text end
                if callback then pcall(callback, InputBox.Text) end
                if onChanged then pcall(onChanged, InputBox.Text) end
            end))
        end
        local function updateLock(st) locked = st; lockFrame.Visible = st; InputBox.Active = not st end
        ConfigObjects[controlId] = {
            Type = "Input",
            Value = InputBox.Text,
            Get = function() return InputBox.Text end,
            Set = function(val)
                if locked then return end
                local filtered = filterText(tostring(val))
                InputBox.Text = filtered
                ConfigObjects[controlId].Value = filtered
                if callback then pcall(callback, filtered) end
            end
        }
        local self = {}
        function self.UpdateText(newText) if not locked then local f = filterText(tostring(newText)); InputBox.Text = f; ConfigObjects[controlId].Value = f end end
        function self.GetText() return InputBox.Text end
        function self.SetVisible(state) Tile.Visible = state end
        function self.UpdatePlaceholder(p) InputBox.PlaceholderText = p end
        function self.SetValue(val) self.UpdateText(val) end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        return self
    end

    child.Textbox = function(_, config)
        config = safeConfig(config)
        local boxText = config.Name or ""
        local placeholder = config.Placeholder or ""
        local callback = config.Callback or function() end
        local controlId = NewConfigId("Textbox", boxText)
        local parent = config.Parent or contentHolder
        local Frame = Instance.new("Frame")
        Frame.Size = UDim2.new(1, 0, 0, 70)
        Frame.BackgroundTransparency = 1; Frame.BorderSizePixel = 0
        Frame.Parent = parent
        local Lbl = miLabel(Frame, boxText, 15, 10, UDim2.new(1, -30, 0, 20), 13)
        local Box = Instance.new("TextBox")
        Box.Size = UDim2.new(1, -30, 0, 28)
        Box.Position = UDim2.new(0, 15, 0, 35)
        Box.Text = ""; Box.PlaceholderText = placeholder
        Box.Font = Enum.Font.GothamMedium
        Box.TextSize = 12; Box.Parent = Frame
        Box.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
        Box.BackgroundTransparency = 0; Box.BorderSizePixel = 0
        Instance.new("UICorner", Box).CornerRadius = UDim.new(0, 6)
        AddToRegistry(Box, "TextColor3", "Text")
        TextGradient:Skip(Box)
        local BoxStroke = Instance.new("UIStroke")
        BoxStroke.Thickness = 1; BoxStroke.Transparency = 0.65
        BoxStroke.Color = CurrentTheme.Stroke; BoxStroke.Parent = Box
        table.insert(ThemeListeners, function() BoxStroke.Color = CurrentTheme.Stroke end)
        Lifecycle.Track(Box.Focused:Connect(function() Tween(BoxStroke, {Transparency = 0.2}, 0.15) end))
        Lifecycle.Track(Box.FocusLost:Connect(function()
            if locked then return end
            Tween(BoxStroke, {Transparency = 0.65}, 0.15)
            ConfigObjects[controlId].Value = Box.Text
            callback(Box.Text)
        end))
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Frame, lockedText)
        lockFrame.Visible = locked
        Box.Active = not locked
        local function updateLock(st) locked = st; lockFrame.Visible = st; Box.Active = not st end
        ConfigObjects[controlId] = {
            Type = "Textbox",
            Value = "",
            Get = function() return Box.Text end,
            Set = function(val)
                if locked then return end
                Box.Text = tostring(val or "")
                ConfigObjects[controlId].Value = Box.Text
                callback(Box.Text)
            end,
        }
        local self = {}
        function self.SetValue(v) if not locked then ConfigObjects[controlId].Set(v) end end
        function self.GetValue() return Box.Text end
        function self.SetVisible(state) Frame.Visible = state end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        return self
    end

    child.Label = function(_, config)
        config = safeConfig(config)
        local labelText = config.Name or ""
        local parent = config.Parent or contentHolder
        local Tile = miRow(parent, 42)
        local TextLabel = miLabel(Tile, labelText, 15, 12, UDim2.new(1, -30, 0, 18), 13)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        local function updateLock(st) locked = st; lockFrame.Visible = st end
        local self = {}
        function self.UpdateText(newText) TextLabel.Text = newText end
        function self.SetVisible(state) Tile.Visible = state end
        function self.Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        return self
    end

    child.Image = function(_, config)
        config = safeConfig(config)
        local title = config.Name or "图片"
        local subtitle = config.SubName or ""
        local description = config.Description or {}
        if type(description) == "string" then description = { description } end
        local iconAsset = config.Icon or config.ImageLink or ""
        local iconColor = config.IconColor or CurrentTheme.Text
        local callback = config.Callback or function() end
        local parent = config.Parent or contentHolder
        local function formatIcon(asset)
            if type(asset) == "number" then return "rbxassetid://"..tostring(asset)
            elseif type(asset) == "string" then
                if tonumber(asset) then return "rbxassetid://"..asset
                elseif asset:match("^rbxassetid://") then return asset
                elseif asset:match("^http") then return asset
                else return "rbxassetid://"..asset end
            end
            return "rbxassetid://78229538488090"
        end
        local imageFrame = Instance.new("Frame")
        imageFrame.Size = UDim2.new(1, 0, 0, 0)
        imageFrame.AutomaticSize = Enum.AutomaticSize.Y
        imageFrame.BackgroundTransparency = 1; imageFrame.BorderSizePixel = 0
        imageFrame.Parent = parent
        local padding = Instance.new("UIPadding")
        padding.PaddingLeft = UDim.new(0, 12); padding.PaddingRight = UDim.new(0, 12)
        padding.PaddingTop = UDim.new(0, 12); padding.PaddingBottom = UDim.new(0, 12)
        padding.Parent = imageFrame
        local horizontal = Instance.new("Frame")
        horizontal.Size = UDim2.new(1, 0, 1, 0)
        horizontal.BackgroundTransparency = 1; horizontal.Parent = imageFrame
        local iconImg = Instance.new("ImageLabel")
        iconImg.Size = UDim2.new(0, 80, 0, 80)
        iconImg.Position = UDim2.new(0, 0, 0, 0)
        iconImg.BackgroundTransparency = 1
        iconImg.Image = formatIcon(iconAsset)
        iconImg.ImageColor3 = iconColor; iconImg.Parent = horizontal
        Instance.new("UICorner", iconImg).CornerRadius = UDim.new(0, 12)
        local textContainer = Instance.new("Frame")
        textContainer.Size = UDim2.new(1, -92, 1, 0)
        textContainer.Position = UDim2.new(0, 92, 0, 0)
        textContainer.BackgroundTransparency = 1
        textContainer.AutomaticSize = Enum.AutomaticSize.Y
        textContainer.Parent = horizontal
        local textLayout = Instance.new("UIListLayout")
        textLayout.Padding = UDim.new(0, 6)
        textLayout.SortOrder = Enum.SortOrder.LayoutOrder
        textLayout.Parent = textContainer
        local titleLabel = Instance.new("TextLabel")
        titleLabel.Size = UDim2.new(1, 0, 0, 0)
        titleLabel.AutomaticSize = Enum.AutomaticSize.Y
        titleLabel.BackgroundTransparency = 1
        titleLabel.Font = Enum.Font.GothamBold
        titleLabel.Text = title; titleLabel.TextSize = 15
        titleLabel.TextXAlignment = Enum.TextXAlignment.Left
        titleLabel.TextWrapped = true; titleLabel.Parent = textContainer
        AddToRegistry(titleLabel, "TextColor3", "Text")
        if subtitle ~= "" then
            local subtitleLabel = Instance.new("TextLabel")
            subtitleLabel.Size = UDim2.new(1, 0, 0, 0)
            subtitleLabel.AutomaticSize = Enum.AutomaticSize.Y
            subtitleLabel.BackgroundTransparency = 1
            subtitleLabel.Font = Enum.Font.Gotham
            subtitleLabel.Text = subtitle; subtitleLabel.TextSize = 12
            subtitleLabel.TextTransparency = 0.5
            subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
            subtitleLabel.TextWrapped = true
            subtitleLabel.Parent = textContainer
            AddToRegistry(subtitleLabel, "TextColor3", "Text")
        end
        for _, line in ipairs(description) do
            local descLabel = Instance.new("TextLabel")
            descLabel.Size = UDim2.new(1, 0, 0, 0)
            descLabel.AutomaticSize = Enum.AutomaticSize.Y
            descLabel.BackgroundTransparency = 1
            descLabel.Font = Enum.Font.Gotham
            descLabel.Text = line; descLabel.TextSize = 12
            descLabel.TextTransparency = 0.3
            descLabel.TextXAlignment = Enum.TextXAlignment.Left
            descLabel.TextWrapped = true
            descLabel.Parent = textContainer
            AddToRegistry(descLabel, "TextColor3", "Text")
        end
        local clickBtn = Instance.new("TextButton")
        clickBtn.Size = UDim2.new(1, 0, 1, 0)
        clickBtn.BackgroundTransparency = 1; clickBtn.Text = ""
        clickBtn.Parent = imageFrame
        Lifecycle.Track(clickBtn.MouseButton1Click:Connect(callback))
        local self = {}
        function self.UpdateTitle(newTitle) titleLabel.Text = newTitle end
        function self.SetIcon(newIcon, newColor)
            iconImg.Image = formatIcon(newIcon)
            if newColor then iconImg.ImageColor3 = newColor end
        end
        function self.SetVisible(state) imageFrame.Visible = state end
        return self
    end

    child.Divider = function(_, config)
        config = safeConfig(config)
        local parent    = config.Parent or contentHolder
        local labelText = tostring(config.Text or config.Name or "")

        local container = Instance.new("Frame")
        container.Size              = UDim2.new(1, 0, 0, 10)
        container.BackgroundTransparency = 1
        container.BorderSizePixel   = 0
        container.Parent            = parent

        do
            local siblings = parent:GetChildren()
            for i, sib in ipairs(siblings) do
                if sib == container then
                    if i > 1 then
                        local prev = siblings[i - 1]
                        for _, c in ipairs(prev:GetChildren()) do
                            if c:IsA("Frame")
                                and c.Size.Y.Offset == 1
                                and c.Position.Y.Scale == 1
                                and c.BackgroundTransparency < 1 then
                                c.Visible = false
                            end
                        end
                    end
                    break
                end
            end
        end

        local leftLine = Instance.new("Frame")
        leftLine.AnchorPoint          = Vector2.new(0, 0.5)
        leftLine.BackgroundColor3     = CurrentTheme.Stroke
        leftLine.BackgroundTransparency = 0.650
        leftLine.BorderSizePixel      = 0
        leftLine.Position             = UDim2.new(0, 10, 0.5, 0)
        leftLine.Size                 = UDim2.new(0.5, -20, 0, 1)
        leftLine.Parent               = container
        AddToRegistry(leftLine, "BackgroundColor3", "Stroke")

        local textLabel = Instance.new("TextLabel")
        textLabel.AnchorPoint          = Vector2.new(0.5, 0.5)
        textLabel.BackgroundTransparency = 1.000
        textLabel.BorderSizePixel      = 0
        textLabel.Position             = UDim2.fromScale(0.5, 0.5)
        textLabel.Size                 = UDim2.new(0, 0, 0, 10)
        textLabel.Font                 = Enum.Font.GothamMedium
        textLabel.Text                 = labelText
        textLabel.TextColor3           = CurrentTheme.Text
        textLabel.TextSize             = 10.000
        textLabel.TextTransparency     = 0.500
        textLabel.Parent               = container
        AddToRegistry(textLabel, "TextColor3", "Text")

        local rightLine = Instance.new("Frame")
        rightLine.AnchorPoint          = Vector2.new(1, 0.5)
        rightLine.BackgroundColor3     = CurrentTheme.Stroke
        rightLine.BackgroundTransparency = 0.650
        rightLine.BorderSizePixel      = 0
        rightLine.Position             = UDim2.new(1, -10, 0.5, 0)
        rightLine.Size                 = UDim2.new(0.5, -20, 0, 1)
        rightLine.Parent               = container
        AddToRegistry(rightLine, "BackgroundColor3", "Stroke")

        local function UpdateDivider()
            local Text = textLabel.Text

            if Text == "" then
                textLabel.Visible = false
                leftLine.Size     = UDim2.new(1, -20, 0, 1)
                rightLine.Visible = false
                return
            end

            textLabel.Visible = true
            rightLine.Visible = true

            local MaxTextWidth = math.max(40, container.AbsoluteSize.X - 70)
            local TextWidth = math.min(
                TextService:GetTextSize(
                    Text,
                    textLabel.TextSize,
                    textLabel.Font,
                    Vector2.new(math.huge, math.huge)
                ).X + 16,
                MaxTextWidth
            )

            textLabel.Size = UDim2.new(0, TextWidth, 0, 10)
            leftLine.Size  = UDim2.new(0.5, -(TextWidth / 2) - 12, 0, 1)
            rightLine.Size = UDim2.new(0.5, -(TextWidth / 2) - 12, 0, 1)
        end

        UpdateDivider()
        Lifecycle.Track(container:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateDivider))

        local self = {}
        function self.SetVisible(state) container.Visible = state end
        function self.SetText(newText)
            textLabel.Text = tostring(newText or "")
            UpdateDivider()
            return self
        end
        function self.GetText() return textLabel.Text end
        function self.UpdateText(newText)
            textLabel.Text = tostring(newText or "")
            UpdateDivider()
            return self
        end
        function self.Destroy() container:Destroy() end
        return self
    end

    child.Space = function(_, config)
        config = safeConfig(config)
        local height = (config and config.Height) or 8
        local parent = config and config.Parent or contentHolder
        local sp = Instance.new("Frame")
        sp.Size = UDim2.new(1, 0, 0, height)
        sp.BackgroundTransparency = 1; sp.BorderSizePixel = 0
        sp.Parent = parent
        local self = {}
        function self.SetHeight(h) height = h; sp.Size = UDim2.new(1, 0, 0, height) end
        function self.SetVisible(state) sp.Visible = state end
        function self.Destroy() sp:Destroy() end
        return self
    end

    child.Checkbox = function(_, config)
        config = safeConfig(config)
        local title = config.Name or ""
        local default = config.Default or false
        local callback = config.Callback or function() end
        local controlId = NewConfigId("Checkbox", title)
        local parent = config.Parent or contentHolder
        local Tile = miRow(parent, 42)
        local TitleLbl = miLabel(Tile, title, 15, 12, UDim2.new(1, -60, 0, 18), 13)
        local box = Instance.new("Frame")
        box.Size = UDim2.fromOffset(20, 20)
        box.AnchorPoint = Vector2.new(1, 0.5)
        box.Position = UDim2.new(1, -12, 0.5, 0)
        box.BackgroundColor3 = default and CurrentTheme.Accent or Color3.fromRGB(26, 28, 36)
        box.BorderSizePixel = 0; box.Parent = Tile
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 5)
        local boxStroke = Instance.new("UIStroke")
        boxStroke.Thickness = 1.4
        boxStroke.Transparency = default and 1 or 0.4
        boxStroke.Color = default and CurrentTheme.Accent or CurrentTheme.Stroke
        boxStroke.Parent = box
        local check = Instance.new("ImageLabel")
        check.Size = UDim2.fromOffset(14, 14)
        check.AnchorPoint = Vector2.new(0.5, 0.5)
        check.Position = UDim2.new(0.5, 0, 0.5, 0)
        check.BackgroundTransparency = 1
        check.Image = "rbxassetid://10709790644"
        check.ImageColor3 = Color3.new(1, 1, 1)
        check.ImageTransparency = default and 0 or 1
        check.Parent = box
        local h = { Value = default, Callback = callback, Type = "Checkbox" }
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        local ClickBtn = Instance.new("TextButton")
        ClickBtn.Size = UDim2.new(1, 0, 1, 0)
        ClickBtn.BackgroundTransparency = 1; ClickBtn.Text = ""
        ClickBtn.AutoButtonColor = false; ClickBtn.Parent = Tile
        ClickBtn.Active = not locked
        local function updateLock(st) locked = st; lockFrame.Visible = st; ClickBtn.Active = not st end
        local function updateColors()
            if h.Value then
                box.BackgroundColor3 = CurrentTheme.Accent
                boxStroke.Color = CurrentTheme.Accent
                boxStroke.Transparency = 1
                check.ImageTransparency = 0
            else
                box.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
                boxStroke.Color = CurrentTheme.Stroke
                boxStroke.Transparency = 0.4
                check.ImageTransparency = 1
            end
        end
        table.insert(ThemeListeners, updateColors)
        function h:SetValue(val)
            if locked then return end
            val = not (not val)
            h.Value = val; updateColors()
            if ConfigObjects[controlId] then ConfigObjects[controlId].Value = val end
            pcall(callback, val); pcall(h.Changed, val)
        end
        function h:OnChanged(_, cb) h.Changed = cb; cb(h.Value) end
        function h:GetValue() return h.Value end
        function h:SetVisible(vis) Tile.Visible = vis end
        function h:Destroy() Tile:Destroy(); ConfigObjects[controlId] = nil end
        function h:Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function h:Unlock() updateLock(false) end
        function h:IsLocked() return locked end
        Lifecycle.Track(ClickBtn.MouseEnter:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 0.65}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseLeave:Connect(function() if not locked then Tween(Tile, {BackgroundTransparency = 1}, 0.15) end end))
        Lifecycle.Track(ClickBtn.MouseButton1Click:Connect(function() if not locked then h:SetValue(not h.Value) end end))
        h:SetValue(default)
        ConfigObjects[controlId] = {
            Type = "Checkbox",
            Value = h.Value,
            Get = function() return h.Value end,
            Set = function(val) h:SetValue(val) end,
        }
        return h
    end

    child.Colorpicker = function(_, config)
        config = safeConfig(config)
        local cpTitle       = config.Name or config.Title or "Colorpicker"
        local defaultColor  = config.Default or config.Value or Color3.fromRGB(255, 255, 255)
        local callback      = config.Callback or function() end
        local transCfg      = config.Transparency
        local hasTransparency = (transCfg ~= nil)
        local controlId     = NewConfigId("Colorpicker", cpTitle)
        local parent        = config.Parent or contentHolder

        local state = { Default = defaultColor, Transparency = transCfg, Hue = 0, Sat = 0, Vib = 0 }
        state.Hue, state.Sat, state.Vib = Color3.toHSV(defaultColor)

        local Tile = miRow(parent, 42)
        local TitleLbl = miLabel(Tile, cpTitle, 15, 12, UDim2.new(1, -70, 0, 18), 13)

        local PreviewWrap = Instance.new("Frame")
        PreviewWrap.Size = UDim2.fromOffset(40, 26)
        PreviewWrap.Position = UDim2.new(1, -50, 0.5, -13)
        PreviewWrap.BackgroundTransparency = 1
        PreviewWrap.BorderSizePixel = 0
        PreviewWrap.Parent = Tile
        Instance.new("UICorner", PreviewWrap).CornerRadius = UDim.new(0, 6)

        local PreviewChecker = Instance.new("ImageLabel")
        PreviewChecker.Size = UDim2.fromScale(1, 1)
        PreviewChecker.BackgroundTransparency = 1
        PreviewChecker.Image = CHESSBOARD_IMAGE
        PreviewChecker.ImageTransparency = 0.35
        PreviewChecker.ScaleType = Enum.ScaleType.Tile
        PreviewChecker.TileSize = UDim2.fromOffset(10, 10)
        PreviewChecker.ZIndex = 1
        PreviewChecker.Parent = PreviewWrap
        Instance.new("UICorner", PreviewChecker).CornerRadius = UDim.new(0, 6)

        local PreviewBtn = Instance.new("TextButton")
        PreviewBtn.Size = UDim2.fromScale(1, 1)
        PreviewBtn.BackgroundColor3 = state.Default
        PreviewBtn.BackgroundTransparency = hasTransparency and state.Transparency or 0
        PreviewBtn.BorderSizePixel = 0
        PreviewBtn.Text = ""
        PreviewBtn.AutoButtonColor = false
        PreviewBtn.ZIndex = 2
        PreviewBtn.Parent = PreviewWrap
        Instance.new("UICorner", PreviewBtn).CornerRadius = UDim.new(0, 6)

        local previewStroke = Instance.new("UIStroke")
        previewStroke.Thickness = 1.5
        previewStroke.Color = CurrentTheme.Stroke
        previewStroke.Transparency = 0.3
        previewStroke.Parent = PreviewBtn
        table.insert(ThemeListeners, function() previewStroke.Color = CurrentTheme.Stroke end)

        local locked      = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(Tile, lockedText)
        lockFrame.Visible = locked
        PreviewBtn.Active = not locked

        local dialogOpen = false
        local function OpenColorpicker()
            if locked or dialogOpen then return end
            local sg = parent
            while sg and not sg:IsA("ScreenGui") do sg = sg.Parent end
            if not sg then return end
            dialogOpen = true

            local W = { Hue = state.Hue, Sat = state.Sat, Vib = state.Vib, Transparency = state.Transparency or 0 }
            local function CurColor() return Color3.fromHSV(W.Hue, W.Sat, W.Vib) end
            local TextPadding = 10

            local Overlay = Instance.new("Frame")
            Overlay.Size = UDim2.fromScale(1, 1)
            Overlay.BackgroundColor3 = Color3.new(0, 0, 0)
            Overlay.BackgroundTransparency = 1
            Overlay.ZIndex = 500
            Overlay.Active = true
            Overlay.Parent = sg

            local MainContainer = Instance.new("ImageLabel")
            MainContainer.Image = "rbxassetid://8992230677"
            MainContainer.ScaleType = Enum.ScaleType.Slice
            MainContainer.SliceCenter = Rect.new(99, 99, 99, 99)
            MainContainer.ImageTransparency = 1
            MainContainer.ImageColor3 = CurrentTheme.Main
            MainContainer.BackgroundTransparency = 1
            MainContainer.AnchorPoint = Vector2.new(0.5, 0.5)
            MainContainer.Position = UDim2.new(0.5, 0, 0.5, 0)
            MainContainer.AutomaticSize = Enum.AutomaticSize.XY
            MainContainer.Visible = false
            MainContainer.ZIndex = 501
            MainContainer.Parent = Overlay
            Instance.new("UICorner", MainContainer).CornerRadius = UDim.new(0, 26)

            local Main = Instance.new("Frame")
            Main.Size = UDim2.new(0, 280, 0, 0)
            Main.AutomaticSize = Enum.AutomaticSize.Y
            Main.BackgroundTransparency = 1
            Main.Visible = false
            Main.ZIndex = 502
            Main.Parent = MainContainer

            local Title = Instance.new("TextLabel")
            Title.Text = cpTitle
            Title.TextSize = 20
            local fontOk = pcall(function()
                Title.FontFace = Font.new("rbxassetid://12187365364", Enum.FontWeight.SemiBold)
            end)
            if not fontOk then Title.Font = Enum.Font.GothamBold end
            Title.TextXAlignment = Enum.TextXAlignment.Left
            Title.Size = UDim2.new(1, 0, 0, 0)
            Title.AutomaticSize = Enum.AutomaticSize.Y
            Title.TextColor3 = CurrentTheme.Text
            Title.BackgroundTransparency = 1
            Title.Parent = Main
            AddToRegistry(Title, "TextColor3", "Text")
            local titlePad = Instance.new("UIPadding")
            titlePad.PaddingTop    = UDim.new(0, TextPadding / 2)
            titlePad.PaddingLeft   = UDim.new(0, TextPadding / 2)
            titlePad.PaddingRight  = UDim.new(0, TextPadding / 2)
            titlePad.PaddingBottom = UDim.new(0, TextPadding / 2)
            titlePad.Parent = Title

            local SatVibMap = Instance.new("ImageLabel")
            SatVibMap.Size = UDim2.fromOffset(160, 158)
            SatVibMap.Position = UDim2.fromOffset(0, 40 + TextPadding)
            SatVibMap.Image = "rbxassetid://4155801252"
            SatVibMap.BackgroundColor3 = Color3.fromHSV(W.Hue, 1, 1)
            SatVibMap.BackgroundTransparency = 0
            SatVibMap.ZIndex = 3
            SatVibMap.Parent = Main
            Instance.new("UICorner", SatVibMap).CornerRadius = UDim.new(0, 8)

            local SatVibDot = Instance.new("Frame")
            SatVibDot.Size = UDim2.fromOffset(14, 14)
            SatVibDot.AnchorPoint = Vector2.new(0.5, 0.5)
            SatVibDot.Position = UDim2.new(W.Sat, 0, 1 - W.Vib, 0)
            SatVibDot.BackgroundColor3 = CurColor()
            SatVibDot.BorderSizePixel = 0
            SatVibDot.ZIndex = 4
            SatVibDot.Parent = SatVibMap
            Instance.new("UICorner", SatVibDot).CornerRadius = UDim.new(1, 0)
            local dotStroke = Instance.new("UIStroke")
            dotStroke.Thickness = 2
            dotStroke.Transparency = 0.1
            dotStroke.Color = CurrentTheme.Text
            dotStroke.Parent = SatVibDot
            table.insert(ThemeListeners, function() dotStroke.Color = CurrentTheme.Text end)

            local HueSlider = Instance.new("Frame")
            HueSlider.Size = UDim2.fromOffset(6, 192)
            HueSlider.Position = UDim2.fromOffset(180, 40 + TextPadding)
            HueSlider.BackgroundTransparency = 1
            HueSlider.Parent = Main

            local HueBar = Instance.new("Frame")
            HueBar.Size = UDim2.fromScale(1, 1)
            HueBar.BorderSizePixel = 0
            HueBar.Parent = HueSlider
            Instance.new("UICorner", HueBar).CornerRadius = UDim.new(1, 0)
            local hueKeys = {}
            for i = 0, 10 do
                table.insert(hueKeys, ColorSequenceKeypoint.new(i / 10, Color3.fromHSV(i / 10, 1, 1)))
            end
            local hueGrad = Instance.new("UIGradient")
            hueGrad.Color = ColorSequence.new(hueKeys)
            hueGrad.Rotation = 90
            hueGrad.Parent = HueBar

            local HueGrip = Instance.new("Frame")
            HueGrip.Size = UDim2.fromOffset(14, 14)
            HueGrip.AnchorPoint = Vector2.new(0.5, 0.5)
            HueGrip.Position = UDim2.new(0.5, 0, W.Hue, 0)
            HueGrip.BackgroundColor3 = Color3.fromHSV(W.Hue, 1, 1)
            HueGrip.BorderSizePixel = 0
            HueGrip.ZIndex = 3
            HueGrip.Parent = HueSlider
            Instance.new("UICorner", HueGrip).CornerRadius = UDim.new(1, 0)
            local hueGripStroke = Instance.new("UIStroke")
            hueGripStroke.Thickness = 2
            hueGripStroke.Transparency = 0.1
            hueGripStroke.Color = CurrentTheme.Text
            hueGripStroke.Parent = HueGrip
            table.insert(ThemeListeners, function() hueGripStroke.Color = CurrentTheme.Text end)

            local AlphaSlider, AlphaGrip, AlphaBar
            if hasTransparency then
                AlphaSlider = Instance.new("Frame")
                AlphaSlider.Size = UDim2.fromOffset(6, 192)
                AlphaSlider.Position = UDim2.fromOffset(210, 40 + TextPadding)
                AlphaSlider.BackgroundTransparency = 1
                AlphaSlider.Parent = Main

                local Checker = Instance.new("Frame")
                Checker.Size = UDim2.fromScale(1, 1)
                Checker.BackgroundColor3 = Color3.new(1, 1, 1)
                Checker.BorderSizePixel = 0
                Checker.Parent = AlphaSlider
                Instance.new("UICorner", Checker).CornerRadius = UDim.new(1, 0)

                local CheckerImg = Instance.new("ImageLabel")
                CheckerImg.Size = UDim2.fromScale(1, 1)
                CheckerImg.BackgroundTransparency = 1
                CheckerImg.Image = CHESSBOARD_IMAGE
                CheckerImg.ImageTransparency = 0.35
                CheckerImg.ScaleType = Enum.ScaleType.Tile
                CheckerImg.TileSize = UDim2.fromOffset(10, 10)
                CheckerImg.Parent = Checker
                Instance.new("UICorner", CheckerImg).CornerRadius = UDim.new(1, 0)

                AlphaBar = Instance.new("Frame")
                AlphaBar.Size = UDim2.fromScale(1, 1)
                AlphaBar.BackgroundColor3 = CurColor()
                AlphaBar.BackgroundTransparency = W.Transparency
                AlphaBar.BorderSizePixel = 0
                AlphaBar.ZIndex = 2
                AlphaBar.Parent = AlphaSlider
                Instance.new("UICorner", AlphaBar).CornerRadius = UDim.new(1, 0)
                local alphaGrad = Instance.new("UIGradient")
                alphaGrad.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0),
                    NumberSequenceKeypoint.new(1, 1),
                })
                alphaGrad.Rotation = 270
                alphaGrad.Parent = AlphaBar

                AlphaGrip = Instance.new("Frame")
                AlphaGrip.Size = UDim2.fromOffset(14, 14)
                AlphaGrip.AnchorPoint = Vector2.new(0.5, 0.5)
                AlphaGrip.Position = UDim2.new(0.5, 0, 1 - W.Transparency, 0)
                AlphaGrip.BackgroundColor3 = CurColor()
                AlphaGrip.BorderSizePixel = 0
                AlphaGrip.ZIndex = 3
                AlphaGrip.Parent = AlphaSlider
                Instance.new("UICorner", AlphaGrip).CornerRadius = UDim.new(1, 0)
                local alphaGripStroke = Instance.new("UIStroke")
                alphaGripStroke.Thickness = 2
                alphaGripStroke.Transparency = 0.1
                alphaGripStroke.Color = CurrentTheme.Text
                alphaGripStroke.Parent = AlphaGrip
                table.insert(ThemeListeners, function() alphaGripStroke.Color = CurrentTheme.Text end)
            end

            local Preview1 = Instance.new("Frame")
            Preview1.Size = UDim2.fromOffset(75, 24)
            Preview1.Position = UDim2.fromOffset(0, 208 + TextPadding)
            Preview1.BackgroundTransparency = 1
            Preview1.BorderSizePixel = 0
            Preview1.Parent = Main
            Instance.new("UICorner", Preview1).CornerRadius = UDim.new(0, 8)

            local P1Checker = Instance.new("ImageLabel")
            P1Checker.Size = UDim2.fromScale(1, 1)
            P1Checker.BackgroundTransparency = 1
            P1Checker.Image = CHESSBOARD_IMAGE
            P1Checker.ImageTransparency = 0.35
            P1Checker.ScaleType = Enum.ScaleType.Tile
            P1Checker.TileSize = UDim2.fromOffset(10, 10)
            P1Checker.ZIndex = 1
            P1Checker.Parent = Preview1
            Instance.new("UICorner", P1Checker).CornerRadius = UDim.new(0, 8)

            local P1Color = Instance.new("Frame")
            P1Color.Size = UDim2.fromScale(1, 1)
            P1Color.BackgroundColor3 = CurColor()
            P1Color.BackgroundTransparency = hasTransparency and W.Transparency or 0
            P1Color.BorderSizePixel = 0
            P1Color.ZIndex = 2
            P1Color.Parent = Preview1
            Instance.new("UICorner", P1Color).CornerRadius = UDim.new(0, 8)

            local Preview2 = Instance.new("Frame")
            Preview2.Size = UDim2.fromOffset(75, 24)
            Preview2.Position = UDim2.fromOffset(85, 208 + TextPadding)
            Preview2.BackgroundColor3 = CurColor()
            Preview2.BackgroundTransparency = 0
            Preview2.BorderSizePixel = 0
            Preview2.Parent = Main
            Instance.new("UICorner", Preview2).CornerRadius = UDim.new(0, 8)

            local InputsFrame = Instance.new("Frame")
            InputsFrame.AutomaticSize = Enum.AutomaticSize.XY
            InputsFrame.Size = UDim2.new(0, 0, 0, 0)
            InputsFrame.Position = UDim2.fromOffset(hasTransparency and 240 or 210, 40 + TextPadding)
            InputsFrame.BackgroundTransparency = 1
            InputsFrame.Parent = Main
            local inputsList = Instance.new("UIListLayout")
            inputsList.FillDirection = Enum.FillDirection.Vertical
            inputsList.Padding = UDim.new(0, 4)
            inputsList.Parent = InputsFrame

            local function CreateNewInput(labelText, defaultText)
                local holder = Instance.new("Frame")
                holder.Size = UDim2.fromOffset(150, 42)
                holder.BackgroundTransparency = 1
                holder.Parent = InputsFrame

                local scale = Instance.new("UIScale")
                scale.Scale = 0.85
                scale.Parent = holder

                local box = Instance.new("Frame")
                box.Size = UDim2.fromScale(1, 1)
                box.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
                box.BorderSizePixel = 0
                box.Parent = holder
                Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)

                local boxStroke = Instance.new("UIStroke")
                boxStroke.Thickness = 1
                boxStroke.Transparency = 0.65
                boxStroke.Color = CurrentTheme.Stroke
                boxStroke.Parent = box
                table.insert(ThemeListeners, function() boxStroke.Color = CurrentTheme.Stroke end)

                local tb = Instance.new("TextBox")
                tb.Size = UDim2.new(1, -20, 1, 0)
                tb.Position = UDim2.new(0, 10, 0, 0)
                tb.BackgroundTransparency = 1
                tb.Font = Enum.Font.GothamBold
                tb.TextSize = 14
                tb.TextColor3 = CurrentTheme.Text
                tb.TextXAlignment = Enum.TextXAlignment.Left
                tb.ClearTextOnFocus = false
                tb.Text = tostring(defaultText)
                tb.Parent = box
                AddToRegistry(tb, "TextColor3", "Text")
                TextGradient:Skip(tb)

                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.fromOffset(30, 20)
                lbl.Position = UDim2.new(1, -40, 0.5, -10)
                lbl.BackgroundTransparency = 1
                lbl.Font = Enum.Font.GothamMedium
                lbl.TextSize = 12
                lbl.Text = labelText
                lbl.TextColor3 = CurrentTheme.Text
                lbl.TextTransparency = 0.4
                lbl.TextXAlignment = Enum.TextXAlignment.Right
                lbl.Parent = box
                AddToRegistry(lbl, "TextColor3", "Text")
                TextGradient:Skip(lbl)

                return tb
            end

            local c0 = CurColor()
            local HexInput = CreateNewInput("Hex", "#" .. c0:ToHex())
            local RInput  = CreateNewInput("R",  math.floor(c0.R * 255 + 0.5))
            local GInput  = CreateNewInput("G",  math.floor(c0.G * 255 + 0.5))
            local BInput  = CreateNewInput("B",  math.floor(c0.B * 255 + 0.5))
            local AlphaInput
            if hasTransparency then
                AlphaInput = CreateNewInput("A", math.floor((1 - W.Transparency) * 100 + 0.5))
            end

            local InputsX = hasTransparency and 240 or 210
            local InputsVisualRight = InputsX + 150 * 0.85

            local ButtonsFrame = Instance.new("Frame")
            ButtonsFrame.Size = UDim2.new(0, InputsVisualRight, 0, 40)
            ButtonsFrame.Position = UDim2.fromOffset(0, 254 + TextPadding)
            ButtonsFrame.BackgroundTransparency = 1
            ButtonsFrame.Parent = Main

            local suppressInput = false
            local function SyncUI()
                local cur = CurColor()
                SatVibMap.BackgroundColor3 = Color3.fromHSV(W.Hue, 1, 1)
                SatVibDot.Position = UDim2.new(W.Sat, 0, 1 - W.Vib, 0)
                SatVibDot.BackgroundColor3 = cur
                HueGrip.Position = UDim2.new(0.5, 0, W.Hue, 0)
                HueGrip.BackgroundColor3 = Color3.fromHSV(W.Hue, 1, 1)
                if AlphaBar then
                    AlphaBar.BackgroundColor3 = cur
                    AlphaBar.BackgroundTransparency = W.Transparency
                end
                if AlphaGrip then
                    AlphaGrip.Position = UDim2.new(0.5, 0, 1 - W.Transparency, 0)
                    AlphaGrip.BackgroundColor3 = cur
                end
                P1Color.BackgroundColor3 = cur
                P1Color.BackgroundTransparency = hasTransparency and W.Transparency or 0
                Preview2.BackgroundColor3 = cur
                PreviewBtn.BackgroundColor3 = cur
                PreviewBtn.BackgroundTransparency = hasTransparency and W.Transparency or 0

                if not suppressInput then
                    suppressInput = true
                    HexInput.Text = "#" .. cur:ToHex()
                    RInput.Text = tostring(math.floor(cur.R * 255 + 0.5))
                    GInput.Text = tostring(math.floor(cur.G * 255 + 0.5))
                    BInput.Text = tostring(math.floor(cur.B * 255 + 0.5))
                    if AlphaInput then
                        AlphaInput.Text = tostring(math.floor((1 - W.Transparency) * 100 + 0.5))
                    end
                    suppressInput = false
                end
            end

            local Mouse = Players.LocalPlayer:GetMouse()

            local function UpdateFromMap()
                local apX = SatVibMap.AbsolutePosition.X
                local apW = apX + SatVibMap.AbsoluteSize.X
                local mx  = math.clamp(Mouse.X, apX, apW)

                local apY = SatVibMap.AbsolutePosition.Y
                local apH = apY + SatVibMap.AbsoluteSize.Y
                local my  = math.clamp(Mouse.Y, apY, apH)

                W.Sat = (mx - apX) / (apW - apX)
                W.Vib = 1 - ((my - apY) / (apH - apY))
                SyncUI()
            end

            local function UpdateFromHue()
                local apY = HueSlider.AbsolutePosition.Y
                local apH = apY + HueSlider.AbsoluteSize.Y
                local my  = math.clamp(Mouse.Y, apY, apH)
                W.Hue = (my - apY) / (apH - apY)
                SyncUI()
            end

            local function UpdateFromAlpha()
                if not AlphaSlider then return end
                local apY = AlphaSlider.AbsolutePosition.Y
                local apH = apY + AlphaSlider.AbsoluteSize.Y
                local my  = math.clamp(Mouse.Y, apY, apH)
                W.Transparency = 1 - ((my - apY) / (apH - apY))
                SyncUI()
            end

            Lifecycle.Track(SatVibMap.InputBegan:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                    while UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                        UpdateFromMap()
                        RunService.RenderStepped:Wait()
                    end
                end
            end))

            Lifecycle.Track(HueSlider.InputBegan:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                    while UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                        UpdateFromHue()
                        RunService.RenderStepped:Wait()
                    end
                end
            end))

            if AlphaSlider then
                Lifecycle.Track(AlphaSlider.InputBegan:Connect(function(inp)
                    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                        while UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                            UpdateFromAlpha()
                            RunService.RenderStepped:Wait()
                        end
                    end
                end))
            end

            local function ApplyFromRGB()
                if suppressInput then return end
                local r = math.clamp(tonumber(RInput.Text) or 0, 0, 255)
                local g = math.clamp(tonumber(GInput.Text) or 0, 0, 255)
                local b = math.clamp(tonumber(BInput.Text) or 0, 0, 255)
                W.Hue, W.Sat, W.Vib = Color3.toHSV(Color3.fromRGB(r, g, b))
                SyncUI()
            end
            Lifecycle.Track(HexInput.FocusLost:Connect(function()
                if suppressInput then return end
                local txt = HexInput.Text:gsub("#", "")
                local ok, col = pcall(Color3.fromHex, txt)
                if ok and typeof(col) == "Color3" then
                    W.Hue, W.Sat, W.Vib = Color3.toHSV(col)
                    SyncUI()
                end
            end))
            Lifecycle.Track(RInput.FocusLost:Connect(ApplyFromRGB))
            Lifecycle.Track(GInput.FocusLost:Connect(ApplyFromRGB))
            Lifecycle.Track(BInput.FocusLost:Connect(ApplyFromRGB))
            if AlphaInput then
                Lifecycle.Track(AlphaInput.FocusLost:Connect(function()
                    if suppressInput then return end
                    local a = math.clamp(tonumber(AlphaInput.Text) or 0, 0, 100)
                    W.Transparency = 1 - a / 100
                    SyncUI()
                end))
            end

            local function CloseDialog()
                dialogOpen = false
                Tween(Main, {BackgroundTransparency = 1}, 0.1)
                Tween(MainContainer, {ImageTransparency = 1}, 0.12)
                Tween(Overlay, {BackgroundTransparency = 1}, 0.12)
                task.delay(0.16, function() Overlay:Destroy() end)
            end

            local function MakeDialogButton(text, isPrimary, onClick, side)
                local btn = Instance.new("TextButton")
                btn.Size = UDim2.fromOffset(100, 40)
                btn.BackgroundColor3 = isPrimary and CurrentTheme.Accent or Color3.fromRGB(26, 28, 36)
                btn.BorderSizePixel = 0
                btn.Text = text
                btn.Font = Enum.Font.GothamBold
                btn.TextSize = 14
                btn.TextColor3 = Color3.new(1, 1, 1)
                btn.AutoButtonColor = false
                if side == "right" then
                    btn.AnchorPoint = Vector2.new(1, 0)
                    btn.Position = UDim2.new(1, 0, 0, 0)
                else
                    btn.AnchorPoint = Vector2.new(0, 0)
                    btn.Position = UDim2.new(0, 0, 0, 0)
                end
                btn.Parent = ButtonsFrame
                Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)
                if not isPrimary then
                    local s = Instance.new("UIStroke")
                    s.Color = CurrentTheme.Stroke
                    s.Thickness = 1
                    s.Transparency = 0.5
                    s.Parent = btn
                    table.insert(ThemeListeners, function() s.Color = CurrentTheme.Stroke end)
                end
                Lifecycle.Track(btn.MouseEnter:Connect(function() Tween(btn, {BackgroundTransparency = 0.15}, 0.12) end))
                Lifecycle.Track(btn.MouseLeave:Connect(function() Tween(btn, {BackgroundTransparency = 0}, 0.12) end))
                Lifecycle.Track(btn.MouseButton1Click:Connect(onClick))
                return btn
            end

            MakeDialogButton("取消", false, function()
                CloseDialog()
            end, "left")

            MakeDialogButton("确认", true, function()
                local cur = CurColor()
                state.Default = cur
                state.Hue, state.Sat, state.Vib = W.Hue, W.Sat, W.Vib
                if hasTransparency then state.Transparency = W.Transparency end
                PreviewBtn.BackgroundColor3 = cur
                PreviewBtn.BackgroundTransparency = hasTransparency and state.Transparency or 0
                ConfigObjects[controlId].Value = { Color = cur, Transparency = state.Transparency }
                pcall(callback, cur, state.Transparency)
                CloseDialog()
            end, "right")

            Tween(Overlay, {BackgroundTransparency = 0.35}, 0.15)
            MainContainer.Visible = true
            Tween(MainContainer, {ImageTransparency = 0}, 0.15)
            task.spawn(function()
                task.wait(0.05)
                Main.Visible = true
            end)
        end

        Lifecycle.Track(PreviewBtn.MouseButton1Click:Connect(OpenColorpicker))

        ConfigObjects[controlId] = {
            Type = "Colorpicker",
            Value = { Color = state.Default, Transparency = state.Transparency },
            Get = function()
                return { Color = state.Default, Transparency = state.Transparency }
            end,
            Set = function(val)
                if locked then return end
                if type(val) == "table" and val.Color then
                    state.Default = val.Color
                    state.Hue, state.Sat, state.Vib = Color3.toHSV(val.Color)
                    if val.Transparency ~= nil then state.Transparency = val.Transparency end
                elseif typeof(val) == "Color3" then
                    state.Default = val
                    state.Hue, state.Sat, state.Vib = Color3.toHSV(val)
                end
                PreviewBtn.BackgroundColor3 = state.Default
                PreviewBtn.BackgroundTransparency = hasTransparency and state.Transparency or 0
                ConfigObjects[controlId].Value = { Color = state.Default, Transparency = state.Transparency }
                pcall(callback, state.Default, state.Transparency)
            end,
        }

        local self = {}
        function self.GetValue() return state.Default, state.Transparency end
        function self.SetValue(col, tr)
            if locked then return end
            if col then
                state.Default = col
                state.Hue, state.Sat, state.Vib = Color3.toHSV(col)
            end
            if tr ~= nil then state.Transparency = tr end
            PreviewBtn.BackgroundColor3 = state.Default
            PreviewBtn.BackgroundTransparency = hasTransparency and state.Transparency or 0
            ConfigObjects[controlId].Value = { Color = state.Default, Transparency = state.Transparency }
            pcall(callback, state.Default, state.Transparency)
        end
        function self.SetVisible(v) Tile.Visible = v end
        function self.Lock(title)
            locked = true; lockFrame.Visible = true; PreviewBtn.Active = false
            if title then lockLabel.Text = title; lockedText = title end
        end
        function self.Unlock() locked = false; lockFrame.Visible = false; PreviewBtn.Active = true end
        function self.IsLocked() return locked end
        function self.Destroy() Tile:Destroy(); ConfigObjects[controlId] = nil end
        return self
    end

    child.ProgressBar = function(_, config)
        config = safeConfig(config)
        local name = config.Name or ""
        local valueConfig = config.Value or {}
        local min = valueConfig.Min or 0
        local max = valueConfig.Max or 100
        local default = valueConfig.Default or min
        local showPercent = config.ShowPercent ~= false
        local callback = config.Callback or function() end
        local controlId = NewConfigId("ProgressBar", name)
        local parent = config.Parent or contentHolder
        local containerHeight = (name ~= "" and 46 or 26)
        local wrap = Instance.new("Frame")
        wrap.Size = UDim2.new(1, 0, 0, containerHeight)
        wrap.BackgroundTransparency = 1; wrap.BorderSizePixel = 0
        wrap.Parent = parent
        local titleLbl = nil
        if name ~= "" then
            titleLbl = Instance.new("TextLabel")
            titleLbl.Size = UDim2.new(1, -50, 0, 16)
            titleLbl.Position = UDim2.new(0, 15, 0, 10)
            titleLbl.BackgroundTransparency = 1
            titleLbl.Font = Enum.Font.GothamMedium
            titleLbl.Text = name; titleLbl.TextSize = 14
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.Parent = wrap
            AddToRegistry(titleLbl, "TextColor3", "Text")
        end
        local pctLbl = nil
        if showPercent then
            pctLbl = Instance.new("TextLabel")
            pctLbl.Size = UDim2.new(0, 50, 0, 16)
            pctLbl.Position = UDim2.new(1, -50, 0, 10)
            pctLbl.BackgroundTransparency = 1
            pctLbl.Font = Enum.Font.Gotham
            pctLbl.Text = "0%"; pctLbl.TextSize = 13
            pctLbl.TextXAlignment = Enum.TextXAlignment.Right
            pctLbl.TextTransparency = 0.5; pctLbl.Parent = wrap
            AddToRegistry(pctLbl, "TextColor3", "Text")
            TextGradient:Skip(pctLbl)
        end
        local rail = Instance.new("Frame")
        rail.Size = UDim2.new(1, -30, 0, 8)
        rail.Position = UDim2.new(0, 15, 1, -14)
        rail.BackgroundColor3 = CurrentTheme.Stroke
        rail.BackgroundTransparency = 0.4; rail.BorderSizePixel = 0
        rail.Parent = wrap
        Instance.new("UICorner", rail).CornerRadius = UDim.new(1, 0)
        AddToRegistry(rail, "BackgroundColor3", "Stroke")
        local fill = Instance.new("Frame")
        fill.Size = UDim2.fromScale(0, 1)
        fill.BackgroundColor3 = CurrentTheme.Accent
        fill.BorderSizePixel = 0; fill.Parent = rail
        Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
        AddToRegistry(fill, "BackgroundColor3", "Accent")
        local h = { Value = math.clamp(default, min, max), Min = min, Max = max, Type = "ProgressBar", Frame = wrap }
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(wrap, lockedText)
        lockFrame.Visible = locked
        local function updateLock(st) locked = st; lockFrame.Visible = st end
        function h:SetTitle(s) if titleLbl then titleLbl.Text = tostring(s or "") end end
        function h:SetValue(val)
            if locked then return end
            val = math.clamp(tonumber(val) or h.Min, h.Min, h.Max)
            h.Value = val
            local alpha = (h.Max > h.Min) and (val - h.Min) / (h.Max - h.Min) or 0
            Tween(fill, {Size = UDim2.fromScale(alpha, 1)}, 0.2)
            if pctLbl then pctLbl.Text = math.floor(alpha * 100).."%" end
            if callback then pcall(callback, val) end
            if ConfigObjects[controlId] then ConfigObjects[controlId].Value = val end
        end
        function h:Destroy() wrap:Destroy(); ConfigObjects[controlId] = nil end
        function h:SetVisible(state) wrap.Visible = state end
        function h:Lock(title) updateLock(true); if title then lockLabel.Text = title; lockedText = title end end
        function h:Unlock() updateLock(false) end
        function h:IsLocked() return locked end
        h:SetValue(default)
        ConfigObjects[controlId] = {
            Type = "ProgressBar",
            Value = h.Value,
            Get = function() return h.Value end,
            Set = function(val) h:SetValue(val) end,
        }
        return h
    end

    child.CodeBlock = function(_, config)
        config = safeConfig(config)

        local codeName    = config.Name or "Code"
        local codeText    = tostring(config.Code or "")
        local richText    = config.RichText == true
        local copyEnabled = config.Copy ~= false
        local copyText    = config.CopyText or "Copy"
        local locked      = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local parent      = config.Parent or contentHolder
        local controlId   = NewConfigId("CodeBlock", codeName)

        local CodeFrame   = Instance.new("Frame")
        local UICorner    = Instance.new("UICorner")
        local CodeLabel   = Instance.new("TextLabel")
        local CodeCorner  = Instance.new("UICorner")
        local CodePadding = Instance.new("UIPadding")
        local CopyButton  = Instance.new("Frame")
        local CopyCorner  = Instance.new("UICorner")
        local CopyStroke  = Instance.new("UIStroke")
        local CopyIcon    = Instance.new("ImageLabel")
        local LineFrame   = Instance.new("Frame")

        CodeFrame.Name = "CodeBlock_Frame"
        CodeFrame.Parent = parent
        CodeFrame.BackgroundColor3 = CurrentTheme.Main
        CodeFrame.BackgroundTransparency = 1.000
        CodeFrame.BorderSizePixel = 0
        CodeFrame.ClipsDescendants = true
        CodeFrame.Size = UDim2.new(1, 0, 0, 60)
        AddToRegistry(CodeFrame, "BackgroundColor3", "Main")

        UICorner.CornerRadius = UDim.new(0, 10)
        UICorner.Parent = CodeFrame

        CodeLabel.Name = "CodeBlock_Label"
        CodeLabel.Parent = CodeFrame
        CodeLabel.BackgroundColor3 = Color3.fromRGB(18, 19, 25)
        CodeLabel.BackgroundTransparency = 0.150
        CodeLabel.BorderSizePixel = 0
        CodeLabel.Position = UDim2.new(0, 10, 0, 7)
        CodeLabel.Size = UDim2.new(1, -20, 0, 40)
        CodeLabel.Font = Enum.Font.Code
        CodeLabel.RichText = richText
        CodeLabel.Text = codeText
        CodeLabel.TextColor3 = CurrentTheme.Text
        CodeLabel.TextSize = 12.000
        CodeLabel.TextTransparency = 0.200
        CodeLabel.TextWrapped = true
        CodeLabel.TextXAlignment = Enum.TextXAlignment.Left
        CodeLabel.TextYAlignment = Enum.TextYAlignment.Top
        AddToRegistry(CodeLabel, "TextColor3", "Text")
        TextGradient:Skip(CodeLabel)

        CodeCorner.CornerRadius = UDim.new(0, 5)
        CodeCorner.Parent = CodeLabel

        CodePadding.PaddingTop    = UDim.new(0, 7)
        CodePadding.PaddingBottom = UDim.new(0, 7)
        CodePadding.PaddingLeft   = UDim.new(0, 7)
        CodePadding.PaddingRight  = UDim.new(0, copyEnabled and 35 or 7)
        CodePadding.Parent = CodeLabel

        CopyButton.Name = "CodeBlock_CopyButton"
        CopyButton.Parent = CodeFrame
        CopyButton.AnchorPoint = Vector2.new(1, 0)
        CopyButton.BackgroundColor3 = CurrentTheme.Element or Color3.fromRGB(26, 28, 36)
        CopyButton.BackgroundTransparency = copyEnabled and 0.100 or 1
        CopyButton.BorderSizePixel = 0
        CopyButton.ClipsDescendants = true
        CopyButton.Position = UDim2.new(1, -16, 0, 13)
        CopyButton.Size = UDim2.new(0, 24, 0, 24)
        CopyButton.Visible = copyEnabled
        CopyButton.ZIndex = 12
        AddToRegistry(CopyButton, "BackgroundColor3", "Element")

        CopyCorner.CornerRadius = UDim.new(0, 5)
        CopyCorner.Parent = CopyButton

        CopyStroke.Transparency = 0.650
        CopyStroke.Color = CurrentTheme.Stroke
        CopyStroke.Parent = CopyButton
        table.insert(ThemeListeners, function() CopyStroke.Color = CurrentTheme.Stroke end)

        CopyIcon.Name = "CodeBlock_CopyIcon"
        CopyIcon.Parent = CopyButton
        CopyIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        CopyIcon.BackgroundTransparency = 1
        CopyIcon.BorderSizePixel = 0
        CopyIcon.Position = UDim2.fromScale(0.5, 0.5)
        CopyIcon.Size = UDim2.new(0, 15, 0, 15)
        CopyIcon.ZIndex = 13
        CopyIcon.Image = "rbxassetid://103287906385313"
        CopyIcon.ImageColor3 = CurrentTheme.Text
        CopyIcon.ImageTransparency = 0.250
        CopyIcon.ScaleType = Enum.ScaleType.Fit
        AddToRegistry(CopyIcon, "ImageColor3", "Text")

        LineFrame.Name = "CodeBlock_Line"
        LineFrame.Parent = CodeFrame
        LineFrame.AnchorPoint = Vector2.new(0.5, 1)
        LineFrame.BackgroundColor3 = CurrentTheme.Stroke
        LineFrame.BackgroundTransparency = 0.650
        LineFrame.BorderSizePixel = 0
        LineFrame.Position = UDim2.new(0.5, 0, 1, 0)
        LineFrame.Size = UDim2.new(1, -20, 0, 1)
        AddToRegistry(LineFrame, "BackgroundColor3", "Stroke")

        local function UpdateCodeSize()
            if not CodeFrame.Parent then return end
            local Width = math.max(120, CodeFrame.AbsoluteSize.X - 32)
            local Size = TextService:GetTextSize(
                CodeLabel.Text, CodeLabel.TextSize, CodeLabel.Font,
                Vector2.new(Width, math.huge)
            )
            local Height = math.max(40, Size.Y + 14)
            CodeLabel.Size = UDim2.new(1, -20, 0, Height)
            CodeFrame.Size = UDim2.new(1, 0, 0, Height + 15)
        end

        local function GetClipboardWriter()
            return setclipboard or toclipboard or set_clipboard or (syn and syn.write_clipboard) or nil
        end

        local ICON_COPY  = "rbxassetid://103287906385313"
        local ICON_CHECK = "rbxassetid://10709790644"

        local function Copy()
            local Writer = GetClipboardWriter()
            if not Writer then
                CopyIcon.Image = ICON_COPY
                return false
            end
            local Success = pcall(function() Writer(codeText) end)
            CopyIcon.Image = Success and ICON_CHECK or ICON_COPY
            task.delay(0.85, function()
                if CopyIcon and CopyIcon.Parent then
                    CopyIcon.Image = ICON_COPY
                end
            end)
            return Success
        end

        local CopyInput = Instance.new("TextButton")
        CopyInput.Name = "CodeBlock_CopyInput"
        CopyInput.Size = UDim2.fromScale(1, 1)
        CopyInput.BackgroundTransparency = 1
        CopyInput.Text = ""
        CopyInput.AutoButtonColor = false
        CopyInput.Parent = CopyButton
        Lifecycle.Track(CopyInput.MouseButton1Click:Connect(Copy))

        Lifecycle.Track(CopyInput.MouseEnter:Connect(function()
            Tween(CopyButton, { BackgroundTransparency = 0 }, 0.175)
            Tween(CopyIcon, { ImageTransparency = 0 }, 0.175)
        end))
        Lifecycle.Track(CopyInput.MouseLeave:Connect(function()
            Tween(CopyButton, { BackgroundTransparency = 0.100 }, 0.175)
            Tween(CopyIcon, { ImageTransparency = 0.250 }, 0.175)
        end))

        local lockFrame, lockLabel = createLockOverlay(CodeFrame, lockedText)
        lockFrame.Visible = locked
        local function updateLock(state)
            locked = state
            lockFrame.Visible = state
        end

        task.defer(UpdateCodeSize)
        Lifecycle.Track(CodeFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateCodeSize))

        ConfigObjects[controlId] = {
            Type = "CodeBlock",
            Value = codeText,
            Get = function() return codeText end,
            Set = function(v)
                if locked then return end
                codeText = tostring(v or "")
                CodeLabel.Text = codeText
                UpdateCodeSize()
            end,
        }

        local self = {}
        function self:Copy()
            return Copy()
        end
        function self:SetCode(code)
            codeText = tostring(code or "")
            CodeLabel.Text = codeText
            ConfigObjects[controlId].Value = codeText
            UpdateCodeSize()
            return self
        end
        function self:GetCode()
            return codeText
        end
        function self:SetRichText(value)
            richText = value == true
            CodeLabel.RichText = richText
            UpdateCodeSize()
            return self
        end
        function self:SetVisible(value)
            CodeFrame.Visible = value ~= false
            return self
        end
        function self:SetCopyEnabled(value)
            copyEnabled = value == true
            CopyButton.Visible = copyEnabled
            CodePadding.PaddingRight = UDim.new(0, copyEnabled and 35 or 7)
            return self
        end
        function self:SetCopyText(value)
            copyText = tostring(value or "Copy")
            return self
        end
        function self:Lock(title)
            updateLock(true)
            if title then lockLabel.Text = title; lockedText = title end
            return self
        end
        function self:Unlock()
            updateLock(false)
            return self
        end
        function self:IsLocked()
            return locked
        end
        function self:Destroy()
            CodeFrame:Destroy()
            ConfigObjects[controlId] = nil
        end
        return self
    end

    child.UserFrame = function(_, config)
        config = safeConfig(config)
        local name         = config.Name    or "用户"
        local profile      = config.Profile or ""
        local expires      = config.Expires or ""
        local parent       = config.Parent  or contentHolder
        local buttonIcon   = config.ButtonIcon
        local names        = config.Names        or { "输入框 1", "输入框 2" }
        local placeholders = config.Placeholders or { "", "" }
        local defaults     = config.Defaults     or { "", "" }
        local onChanged    = config.OnChanged

        local TOP_H = 60
        local ROW_H = 42
        local GAP   = 4
        local EXPANDED_H = GAP + ROW_H + GAP + ROW_H + GAP

        local UserFrame = Instance.new("Frame")
        UserFrame.Size = UDim2.new(1, 0, 0, TOP_H)
        UserFrame.BackgroundTransparency = 1
        UserFrame.BorderSizePixel = 0
        UserFrame.ClipsDescendants = true
        UserFrame.Parent = parent

        local TopBar = Instance.new("Frame")
        TopBar.Size = UDim2.new(1, 0, 0, TOP_H)
        TopBar.BackgroundTransparency = 1
        TopBar.BorderSizePixel = 0
        TopBar.Parent = UserFrame

        local LogoImage = Instance.new("ImageLabel")
        LogoImage.Size = UDim2.fromOffset(45, 45)
        LogoImage.Position = UDim2.fromOffset(10, 7)
        LogoImage.BackgroundTransparency = 1
        LogoImage.Image = (profile ~= "" and profile) or "rbxasset://textures/ui/clb_robux_20@3x.png"
        LogoImage.Parent = TopBar
        Instance.new("UICorner", LogoImage).CornerRadius = UDim.new(1, 0)

        local UserLabel = Instance.new("TextLabel")
        UserLabel.Size = UDim2.new(1, -110, 0, 15)
        UserLabel.Position = UDim2.new(0, 65, 0, 12)
        UserLabel.BackgroundTransparency = 1
        UserLabel.Font = Enum.Font.GothamMedium
        UserLabel.Text = name
        UserLabel.TextColor3 = CurrentTheme.Text
        UserLabel.TextSize = 13
        UserLabel.TextTransparency = 0.2
        UserLabel.TextXAlignment = Enum.TextXAlignment.Left
        UserLabel.TextTruncate = Enum.TextTruncate.AtEnd
        UserLabel.Parent = TopBar
        AddToRegistry(UserLabel, "TextColor3", "Text")

        local UserStatusLabel = Instance.new("TextLabel")
        UserStatusLabel.Size = UDim2.new(1, -110, 0, 15)
        UserStatusLabel.Position = UDim2.new(0, 65, 0, 27)
        UserStatusLabel.BackgroundTransparency = 1
        UserStatusLabel.Font = Enum.Font.GothamMedium
        UserStatusLabel.Text = expires
        UserStatusLabel.TextColor3 = CurrentTheme.Text
        UserStatusLabel.TextSize = 13
        UserStatusLabel.TextTransparency = 0.2
        UserStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
        UserStatusLabel.TextTruncate = Enum.TextTruncate.AtEnd
        UserStatusLabel.Parent = TopBar
        AddToRegistry(UserStatusLabel, "TextColor3", "Text")
        TextGradient:Skip(UserStatusLabel)

        local Btn, BtnIcon = nil, nil
        if buttonIcon and tostring(buttonIcon) ~= "" then
            Btn = Instance.new("TextButton")
            Btn.Size = UDim2.new(0, 26, 0, 26)
            Btn.Position = UDim2.new(1, -10, 0, 17)
            Btn.AnchorPoint = Vector2.new(1, 0)
            Btn.BackgroundTransparency = 1
            Btn.Text = ""
            Btn.AutoButtonColor = false
            Btn.Parent = TopBar

            BtnIcon = Instance.new("ImageLabel")
            BtnIcon.Size = UDim2.new(1, -2, 1, -2)
            BtnIcon.Position = UDim2.new(0.5, 0, 0.5, 0)
            BtnIcon.AnchorPoint = Vector2.new(0.5, 0.5)
            BtnIcon.BackgroundTransparency = 1
            BtnIcon.Image = "rbxassetid://" .. tostring(buttonIcon)
            BtnIcon.ImageColor3 = CurrentTheme.Text
            BtnIcon.ImageTransparency = 0.4
            BtnIcon.ScaleType = Enum.ScaleType.Fit
            BtnIcon.Parent = Btn
            AddToRegistry(BtnIcon, "ImageColor3", "Text")

            Lifecycle.Track(Btn.MouseEnter:Connect(function() Tween(BtnIcon, {ImageTransparency = 0.1}, 0.15) end))
            Lifecycle.Track(Btn.MouseLeave:Connect(function() Tween(BtnIcon, {ImageTransparency = 0.4}, 0.15) end))
        end

        local Expanded = Instance.new("Frame")
        Expanded.Size = UDim2.new(1, 0, 0, 0)
        Expanded.Position = UDim2.new(0, 0, 0, TOP_H)
        Expanded.BackgroundTransparency = 1
        Expanded.BorderSizePixel = 0
        Expanded.ClipsDescendants = true
        Expanded.Parent = UserFrame

        local Boxes = {}
        for i = 1, 2 do
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, 0, 0, ROW_H)
            Row.Position = UDim2.new(0, 0, 0, GAP + (i - 1) * (ROW_H + GAP))
            Row.BackgroundTransparency = 1
            Row.BorderSizePixel = 0
            Row.Parent = Expanded

            local Line = Instance.new("Frame")
            Line.Size = UDim2.new(1, -20, 0, 1)
            Line.Position = UDim2.new(0, 10, 1, -1)
            Line.BackgroundColor3 = CurrentTheme.Stroke
            Line.BackgroundTransparency = 0.65
            Line.BorderSizePixel = 0
            Line.Parent = Row
            AddToRegistry(Line, "BackgroundColor3", "Stroke")

            local NameLbl = Instance.new("TextLabel")
            NameLbl.Size = UDim2.new(0.6, 0, 0, 18)
            NameLbl.Position = UDim2.new(0, 15, 0, 12)
            NameLbl.BackgroundTransparency = 1
            NameLbl.Font = Enum.Font.GothamMedium
            NameLbl.TextSize = 13
            NameLbl.Text = names[i] or ("输入框 " .. i)
            NameLbl.TextXAlignment = Enum.TextXAlignment.Left
            NameLbl.TextTruncate = Enum.TextTruncate.AtEnd
            NameLbl.Parent = Row
            AddToRegistry(NameLbl, "TextColor3", "Text")

            local BoxContainer = Instance.new("Frame")
            BoxContainer.Size = UDim2.new(0.3, 0, 0, 28)
            BoxContainer.Position = UDim2.new(0.7, -10, 0.5, -14)
            BoxContainer.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
            BoxContainer.BackgroundTransparency = 0
            BoxContainer.ClipsDescendants = true
            BoxContainer.BorderSizePixel = 0
            BoxContainer.Parent = Row
            Instance.new("UICorner", BoxContainer).CornerRadius = UDim.new(0, 6)

            local boxStroke = Instance.new("UIStroke")
            boxStroke.Thickness = 1
            boxStroke.Transparency = 0.65
            boxStroke.Color = CurrentTheme.Stroke
            boxStroke.Parent = BoxContainer
            table.insert(ThemeListeners, function() boxStroke.Color = CurrentTheme.Stroke end)

            local Box = Instance.new("TextBox")
            Box.Text = defaults[i] or ""
            Box.PlaceholderText = placeholders[i] or ""
            Box.Size = UDim2.new(1, -10, 1, 0)
            Box.Position = UDim2.new(0, 5, 0, 0)
            Box.Font = Enum.Font.GothamBold
            Box.TextSize = 13
            Box.TextXAlignment = Enum.TextXAlignment.Left
            Box.ClearTextOnFocus = false
            Box.BackgroundTransparency = 1
            Box.TextColor3 = CurrentTheme.Accent
            Box.Parent = BoxContainer
            AddToRegistry(Box, "TextColor3", "Accent")
            TextGradient:Skip(Box)

            Lifecycle.Track(Box.Focused:Connect(function() Tween(boxStroke, {Transparency = 0.2}, 0.15) end))
            Lifecycle.Track(Box.FocusLost:Connect(function() Tween(boxStroke, {Transparency = 0.65}, 0.15) end))

            Lifecycle.Track(Box:GetPropertyChangedSignal("Text"):Connect(function()
                local txt = Box.Text
                if i == 1 then
                    UserLabel.Text = txt
                elseif i == 2 then
                    UserStatusLabel.Text = txt
                end
                if onChanged then pcall(onChanged, i, txt) end
            end))

            Boxes[i] = Box
        end

        local opened = false
        local function toggle()
            opened = not opened
            local targetH = opened and EXPANDED_H or 0
            Tween(Expanded, {Size = UDim2.new(1, 0, 0, targetH)}, 0.28)
            Tween(UserFrame, {Size = UDim2.new(1, 0, 0, TOP_H + targetH)}, 0.28)
            if BtnIcon then
                Tween(BtnIcon, {Rotation = opened and 180 or 0}, 0.28)
            end
        end

        if Btn then Lifecycle.Track(Btn.MouseButton1Click:Connect(toggle)) end

        local self = {}
        function self:SetUsername(n)
            local t = tostring(n or "")
            if Boxes[2] then Boxes[2].Text = t end
            UserStatusLabel.Text = t
        end
        function self:SetExpires(e)
            local t = tostring(e or "")
            if Boxes[1] then Boxes[1].Text = t end
            UserLabel.Text = t
        end
        function self:SetProfile(p) LogoImage.Image = p or "rbxasset://textures/ui/clb_robux_20@3x.png" end
        function self:SetVisible(v) UserFrame.Visible = v ~= false end
        function self:GetValue(idx) return Boxes[idx] and Boxes[idx].Text or "" end
        function self:SetValue(idx, text) if Boxes[idx] then Boxes[idx].Text = tostring(text or "") end end
        function self:GetOpened() return opened end
        function self:SetOpened(v)
            v = v == true
            if v ~= opened then toggle() end
        end
        return self
    end

    child.Video = function(_, config)
        config = safeConfig(config)
        local opts = config or {}
        local parent = opts.Parent or contentHolder
        if not parent then return end
        local radius = opts.Radius or 8
        local src = opts.Video or ""
        local looped = opts.Looped ~= false
        local vol = opts.Volume or 0
        local auto = opts.AutoPlay ~= false
        local aspect = opts.AspectRatio or "16:9"
        local function resolveMedia(s)
            if type(s) ~= "string" or s == "" then return "" end
            if s:match("^rbxassetid://") or s:match("^rbxasset://") then return s end
            if s:match("^%d+$") then return "rbxassetid://"..s end
            if s:match("^https?://") then return MediaManager:Video(s) end
            return ""
        end
        local function applyIcon(imgLabel, iconName)
            if not imgLabel then return end
            local imageMap = {play="rbxassetid://10734923549", pause="rbxassetid://10734919336", stop="rbxassetid://10734972621", volume="rbxassetid://10747376008", external="rbxassetid://10747366266"}
            imgLabel.Image = imageMap[iconName] or ""
        end
        local function parseRatio(r)
            if type(r) == "number" then return r end
            if type(r) == "string" then
                local rw, rh = r:match("(%d+):(%d+)")
                if rw and rh and tonumber(rh) ~= 0 then return tonumber(rw)/tonumber(rh) end
            end
            return 16/9
        end
        local ratioNum = parseRatio(aspect)
        local wrap = Instance.new("Frame")
        wrap.Size = UDim2.new(1,-16,0,180)
        wrap.BackgroundColor3 = CurrentTheme.Main
        wrap.BackgroundTransparency = 0.6
        wrap.BorderSizePixel = 0; wrap.ClipsDescendants = true
        wrap.Parent = parent
        AddToRegistry(wrap, "BackgroundColor3", "Main")
        local function recalcAspect()
            local w = wrap.AbsoluteSize.X
            if w > 0 and ratioNum and ratioNum > 0 then
                wrap.Size = UDim2.new(1,-16,0,math.floor(w/ratioNum))
            end
        end
        Lifecycle.Track(wrap:GetPropertyChangedSignal("AbsoluteSize"):Connect(recalcAspect))
        defer(recalcAspect)
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0,radius); corner.Parent = wrap
        local resolved = resolveMedia(src)
        local hasVideo = (resolved ~= "")
        local vid = nil
        if hasVideo then
            local vfOk, vf = pcall(Instance.new, "VideoFrame")
            if vfOk and vf then
                vid = vf
                vid.Size = UDim2.fromScale(1,1)
                vid.BackgroundTransparency = 1
                vid.Looped = looped; vid.Volume = vol
                vid.ZIndex = 1; vid.Video = resolved; vid.Parent = wrap
                local vidCorner = Instance.new("UICorner")
                vidCorner.CornerRadius = UDim.new(0,radius); vidCorner.Parent = vid
            else
                hasVideo = false
            end
        end
        local placeholder = Instance.new("Frame")
        placeholder.Size = UDim2.fromScale(1,1)
        placeholder.BackgroundTransparency = 1
        placeholder.Visible = not hasVideo
        placeholder.ZIndex = 2; placeholder.Parent = wrap
        local phImg = Instance.new("ImageLabel")
        phImg.Size = UDim2.fromOffset(32,32)
        phImg.Position = UDim2.new(0.5,0,0.5,-14)
        phImg.AnchorPoint = Vector2.new(0.5,0.5)
        phImg.BackgroundTransparency = 1
        phImg.ImageTransparency = 0.4
        phImg.ZIndex = 3; phImg.Parent = placeholder
        AddToRegistry(phImg, "ImageColor3", "SubText")
        applyIcon(phImg, "play")
        local phText = Instance.new("TextLabel")
        phText.Size = UDim2.new(1,0,0,16)
        phText.Position = UDim2.new(0,0,0.5,20)
        phText.AnchorPoint = Vector2.new(0,0)
        phText.BackgroundTransparency = 1
        phText.Text = "视频不可用"
        phText.TextSize = 11
        phText.Font = Enum.Font.GothamMedium
        phText.TextTransparency = 0.5
        phText.ZIndex = 3; phText.Parent = placeholder
        AddToRegistry(phText, "TextColor3", "SubText")
        if not hasVideo then
            local mod = {Frame=wrap, Type="Video", VideoFrame=nil}
            function mod:Destroy() wrap:Destroy() end
            function mod:SetVideo(s) end
            function mod:SetVolume(v) end
            function mod:Play() end
            function mod:Pause() end
            function mod:Stop() end
            function mod:SetAspectRatio(r) end
            return mod
        end
        local cgOk, overlay = pcall(Instance.new, "CanvasGroup")
        if not cgOk or not overlay then
            if vid then vid:Destroy() vid = nil end
            placeholder.Visible = true
            local mod = {Frame=wrap, Type="Video", VideoFrame=nil}
            function mod:Destroy() wrap:Destroy() end
            function mod:SetVideo(s) end
            function mod:SetVolume(v) end
            function mod:Play() end
            function mod:Pause() end
            function mod:Stop() end
            function mod:SetAspectRatio(r) end
            return mod
        end
        overlay.Size = UDim2.new(1,0,0,54)
        overlay.Position = UDim2.new(0,0,1,0)
        overlay.AnchorPoint = Vector2.new(0,1)
        overlay.BackgroundTransparency = 1
        overlay.GroupTransparency = 1
        overlay.ZIndex = 5; overlay.Parent = wrap
        local gradFr = Instance.new("Frame")
        gradFr.Size = UDim2.fromScale(1,1)
        gradFr.BackgroundColor3 = Color3.fromRGB(0,0,0)
        gradFr.BackgroundTransparency = 0
        gradFr.BorderSizePixel = 0
        gradFr.ZIndex = 5; gradFr.Parent = overlay
        local grad = Instance.new("UIGradient")
        grad.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,0.3), NumberSequenceKeypoint.new(1,1)})
        grad.Rotation = 90; grad.Parent = gradFr
        local seekRow = Instance.new("Frame")
        seekRow.Size = UDim2.new(1,-12,0,16)
        seekRow.Position = UDim2.new(0,6,0,4)
        seekRow.BackgroundTransparency = 1
        seekRow.ZIndex = 6; seekRow.Parent = overlay
        local timeCur = Instance.new("TextLabel")
        timeCur.Size = UDim2.fromOffset(36,16)
        timeCur.BackgroundTransparency = 1
        timeCur.Text = "0:00"; timeCur.TextSize = 10
        timeCur.Font = Enum.Font.GothamMedium
        timeCur.TextColor3 = Color3.fromRGB(220,220,220)
        timeCur.ZIndex = 7; timeCur.Parent = seekRow
        TextGradient:Skip(timeCur)
        local seekContainer = Instance.new("Frame")
        seekContainer.Size = UDim2.new(1,-84,0,16)
        seekContainer.Position = UDim2.fromOffset(40,0)
        seekContainer.BackgroundTransparency = 1
        seekContainer.ZIndex = 6; seekContainer.Parent = seekRow
        local seekRail = Instance.new("TextButton")
        seekRail.Size = UDim2.new(1,0,0,5)
        seekRail.Position = UDim2.new(0,0,0.5,-2)
        seekRail.BackgroundColor3 = Color3.fromRGB(80,80,90)
        seekRail.BorderSizePixel = 0
        seekRail.ZIndex = 7; seekRail.Text = ""
        seekRail.AutoButtonColor = false; seekRail.Parent = seekContainer
        Instance.new("UICorner", seekRail).CornerRadius = UDim.new(1,0)
        local seekFill = Instance.new("Frame")
        seekFill.Size = UDim2.new(0,0,1,0)
        seekFill.BackgroundColor3 = CurrentTheme.Accent
        seekFill.BorderSizePixel = 0
        seekFill.ZIndex = 8; seekFill.Parent = seekRail
        Instance.new("UICorner", seekFill).CornerRadius = UDim.new(1,0)
        local seekKnob = Instance.new("Frame")
        seekKnob.Size = UDim2.fromOffset(12,12)
        seekKnob.Position = UDim2.new(0,0,0.5,0)
        seekKnob.AnchorPoint = Vector2.new(0.5,0.5)
        seekKnob.BackgroundColor3 = Color3.fromRGB(255,255,255)
        seekKnob.BorderSizePixel = 0
        seekKnob.ZIndex = 9; seekKnob.Parent = seekRail
        Instance.new("UICorner", seekKnob).CornerRadius = UDim.new(1,0)
        local timeDur = Instance.new("TextLabel")
        timeDur.Size = UDim2.fromOffset(36,16)
        timeDur.Position = UDim2.new(1,-36,0,0)
        timeDur.BackgroundTransparency = 1
        timeDur.Text = "0:00"; timeDur.TextSize = 10
        timeDur.Font = Enum.Font.GothamMedium
        timeDur.TextColor3 = Color3.fromRGB(160,160,170)
        timeDur.ZIndex = 7; timeDur.Parent = seekRow
        TextGradient:Skip(timeDur)
        local ctrlRow = Instance.new("Frame")
        ctrlRow.Size = UDim2.new(1,-12,0,26)
        ctrlRow.Position = UDim2.new(0,6,0,24)
        ctrlRow.BackgroundTransparency = 1
        ctrlRow.ZIndex = 6; ctrlRow.Parent = overlay
        local function ctrlBtn(iconName, cb)
            local btn = Instance.new("TextButton")
            btn.Size = UDim2.fromOffset(22,22)
            btn.BackgroundTransparency = 1; btn.Text = ""
            btn.ZIndex = 7; btn.AutoButtonColor = false; btn.Parent = ctrlRow
            local ic = Instance.new("ImageLabel")
            ic.Size = UDim2.fromOffset(16,16)
            ic.Position = UDim2.new(0.5,0,0.5,0)
            ic.AnchorPoint = Vector2.new(0.5,0.5)
            ic.BackgroundTransparency = 1; ic.ZIndex = 8; ic.Parent = btn
            AddToRegistry(ic, "ImageColor3", "Text")
            applyIcon(ic, iconName)
            Lifecycle.Track(btn.MouseButton1Click:Connect(function() pcall(cb) end))
            return btn, ic
        end
        local playing = auto
        local playBtn, playIco = ctrlBtn("play", function() end)
        local pauseBtn, pauseIco = ctrlBtn("pause", function() end)
        local stopBtn, stopIco = ctrlBtn("stop", function() end)
        local volIco = Instance.new("ImageLabel")
        volIco.Size = UDim2.fromOffset(14,14)
        volIco.Position = UDim2.fromOffset(68,4)
        volIco.BackgroundTransparency = 1; volIco.ZIndex = 7; volIco.Parent = ctrlRow
        AddToRegistry(volIco, "ImageColor3", "SubText")
        applyIcon(volIco, "volume")
        local volLbl = Instance.new("TextLabel")
        volLbl.Size = UDim2.fromOffset(32,22)
        volLbl.Position = UDim2.fromOffset(84,0)
        volLbl.BackgroundTransparency = 1
        volLbl.Text = tostring(math.floor(vol*100)).."%"
        volLbl.TextSize = 10
        volLbl.Font = Enum.Font.Gotham
        volLbl.ZIndex = 7; volLbl.Parent = ctrlRow
        AddToRegistry(volLbl, "TextColor3", "SubText")
        TextGradient:Skip(volLbl)
        local btnLayout = Instance.new("UIListLayout")
        btnLayout.FillDirection = Enum.FillDirection.Horizontal
        btnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        btnLayout.Padding = UDim.new(0,2); btnLayout.Parent = ctrlRow
        local ctrlVisible = false
        local fadeTimer = 0
        local function showOverlay()
            ctrlVisible = true; fadeTimer = 3
            Tween(overlay, {GroupTransparency=0}, 0.18)
        end
        local function hideOverlay()
            ctrlVisible = false
            Tween(overlay, {GroupTransparency=1}, 0.3)
        end
        local vidClickBtn = Instance.new("TextButton")
        vidClickBtn.Size = UDim2.fromScale(1,1)
        vidClickBtn.BackgroundTransparency = 1
        vidClickBtn.Text = ""; vidClickBtn.ZIndex = 4
        vidClickBtn.AutoButtonColor = false; vidClickBtn.Parent = wrap
        Lifecycle.Track(vidClickBtn.MouseButton1Click:Connect(function()
            if ctrlVisible then fadeTimer = 3 else showOverlay() end
        end))
        local function resetFade() fadeTimer = 3 end
        Lifecycle.Track(playBtn.MouseButton1Click:Connect(function()
            if vid then pcall(function() vid:Play() end) end
            playing = true; playBtn.Visible = false; pauseBtn.Visible = true; resetFade()
        end))
        Lifecycle.Track(pauseBtn.MouseButton1Click:Connect(function()
            if vid then pcall(function() vid:Pause() end) end
            playing = false; playBtn.Visible = true; pauseBtn.Visible = false; resetFade()
        end))
        Lifecycle.Track(stopBtn.MouseButton1Click:Connect(function()
            if vid then pcall(function() vid:Stop() end) end
            playing = false; playBtn.Visible = true; pauseBtn.Visible = false; resetFade()
        end))
        pauseBtn.Visible = auto; playBtn.Visible = not auto
        local seeking = false
        local function vidSeek(posX)
            resetFade()
            local rx = seekRail.AbsolutePosition.X
            local rw = seekRail.AbsoluteSize.X
            local pct = math.clamp((posX-rx)/rw,0,1)
            seekFill.Size = UDim2.new(pct,0,1,0)
            seekKnob.Position = UDim2.new(pct,0,0.5,0)
            if vid and vid.TimeLength and vid.TimeLength>0 then
                pcall(function() vid.TimePosition = vid.TimeLength * pct end)
            end
        end
        Lifecycle.Track(seekRail.InputBegan:Connect(function(inp)
            if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then
                seeking = true
                vidSeek(inp.Position.X)
                resetFade()
                Lifecycle.Track(inp.Changed:Connect(function()
                    if inp.UserInputState==Enum.UserInputState.End then seeking = false end
                end))
            end
        end))
        Lifecycle.Track(UserInputService.InputChanged:Connect(function(inp)
            if seeking and (inp.UserInputType==Enum.UserInputType.MouseMovement or inp.UserInputType==Enum.UserInputType.Touch) then
                vidSeek(inp.Position.X)
            end
        end))
        local function fmtTime(s) s = math.max(0, math.floor(s or 0)); return string.format("%d:%02d", math.floor(s/60), s%60) end
        local hbConn = Lifecycle.Track(RunService.Heartbeat:Connect(function(dt)
            if not wrap.Parent then return end
            if ctrlVisible then
                fadeTimer = fadeTimer - dt
                if fadeTimer <= 0 and not seeking then hideOverlay() end
            end
            if not vid then return end
            local dur = vid.TimeLength or 0
            local pos = 0; pcall(function() pos = vid.TimePosition end)
            if dur > 0 and not seeking then
                local pct = math.clamp(pos/dur,0,1)
                seekFill.Size = UDim2.new(pct,0,1,0)
                seekKnob.Position = UDim2.new(pct,0,0.5,0)
            end
            timeCur.Text = fmtTime(pos)
            timeDur.Text = fmtTime(dur)
        end))
        if auto and hasVideo then
            task.spawn(function()
                task.wait(0.08)
                if vid and vid.Parent then
                    pcall(function() vid:Play() end)
                    playing = true
                    pauseBtn.Visible = true
                    playBtn.Visible = false
                end
            end)
        end
        local mod = {Frame=wrap, Type="Video", VideoFrame=vid}
        function mod:Play() if vid then pcall(function() vid:Play() end); playing=true; playBtn.Visible=false; pauseBtn.Visible=true end end
        function mod:Pause() if vid then pcall(function() vid:Pause() end); playing=false; playBtn.Visible=true; pauseBtn.Visible=false end end
        function mod:Stop() if vid then pcall(function() vid:Stop() end); playing=false; playBtn.Visible=true; pauseBtn.Visible=false end end
        function mod:SetVideo(s) if vid then local r=resolveMedia(s); if r~="" then vid.Video=r; placeholder.Visible=false else placeholder.Visible=true end end end
        function mod:SetVolume(v) if vid then vid.Volume=math.clamp(v,0,1) end; volLbl.Text=tostring(math.floor(math.clamp(v,0,1)*100)).."%" end
        function mod:SetAspectRatio(r) ratioNum=parseRatio(r); recalcAspect() end
        function mod:Destroy() safeDisconnect(hbConn); wrap:Destroy() end
        return mod
    end

    child.Audio = function(_, config)
        config = safeConfig(config)
        local opts = config or {}
        local parent = opts.Parent or contentHolder
        if not parent then return end
        local title = opts.Name or opts.Title or "音频"
        local subtitle = opts.SubName or opts.SubTitle or ""
        local src = opts.Audio or opts.Sound or ""
        local vol = (opts.Volume ~= nil) and math.clamp(opts.Volume, 0, 10) or 0.5
        local looped = opts.Looped ~= false
        local auto = opts.AutoPlay ~= false
        local playOutside = opts.PlayOutsideWindow == true
        local function resolve(s, noDownload)
            local mm = MediaManager
            if mm then return mm:Audio(s, noDownload) end
            if type(s) ~= "string" or s == "" then return "" end
            if s:match("^rbxassetid://") or s:match("^rbxasset://") then return s end
            if s:match("^%d+$") then return "rbxassetid://"..s end
            return ""
        end
        local isHttp = type(src) == "string" and src:match("^https?://")
        local resolved = isHttp and resolve(src, true) or resolve(src, false)
        local pendingDownload = isHttp and (not resolved or resolved == "")
        local hasAudio = (resolved ~= nil and resolved ~= "") or pendingDownload
        local snd = nil
        local function initSound(resolvedId)
            local s2 = Instance.new("Sound")
            s2.Name = "FengAudio"
            pcall(function() s2.SoundId = resolvedId end)
            s2.Volume = vol; s2.Looped = looped
            if playOutside then s2.RollOffMaxDistance = 10000; s2.Parent = game:GetService("SoundService")
            else s2.Parent = workspace end
            return s2
        end
        if hasAudio and not pendingDownload then snd = initSound(resolved) end
        local wrapHeight = 112
        local colX = 40
        local wrap = Instance.new("Frame")
        wrap.Size = UDim2.new(1, -16, 0, wrapHeight)
        wrap.BackgroundColor3 = CurrentTheme.Top
        wrap.BackgroundTransparency = 0.6
        wrap.BorderSizePixel = 0
        wrap.Parent = parent
        Instance.new("UICorner", wrap).CornerRadius = UDim.new(0, 8)
        AddToRegistry(wrap, "BackgroundColor3", "Top")

        local audioIcon = Instance.new("ImageLabel")
        audioIcon.Size = UDim2.fromOffset(20, 20)

        audioIcon.Position = UDim2.fromOffset(12, subtitle ~= "" and 15 or 7)
        audioIcon.AnchorPoint = Vector2.new(0, 0)
        audioIcon.BackgroundTransparency = 1
        audioIcon.Image = "rbxassetid://10747376008"
        audioIcon.ScaleType = Enum.ScaleType.Fit
        audioIcon.ZIndex = 2; audioIcon.Parent = wrap
        AddToRegistry(audioIcon, "ImageColor3", hasAudio and "Accent" or "SubText")

        local statusLbl = Instance.new("TextLabel")
        statusLbl.Size = UDim2.new(1, -136, 0, 18)
        statusLbl.Position = UDim2.fromOffset(colX, 8)
        statusLbl.BackgroundTransparency = 1
        statusLbl.Text = (title ~= "" and title) or (hasAudio and "音频" or "无音频源")
        statusLbl.TextSize = 14
        statusLbl.Font = Enum.Font.GothamBold
        statusLbl.TextXAlignment = Enum.TextXAlignment.Left
        statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
        statusLbl.ZIndex = 2; statusLbl.Parent = wrap
        AddToRegistry(statusLbl, "TextColor3", "Text")

        if subtitle ~= "" then
            local subtitleLbl = Instance.new("TextLabel")
            subtitleLbl.Size = UDim2.new(1, -136, 0, 14)
            subtitleLbl.Position = UDim2.fromOffset(colX, 28)
            subtitleLbl.BackgroundTransparency = 1
            subtitleLbl.Text = subtitle
            subtitleLbl.TextSize = 10
            subtitleLbl.Font = Enum.Font.Gotham
            subtitleLbl.TextXAlignment = Enum.TextXAlignment.Left
            subtitleLbl.TextTruncate = Enum.TextTruncate.AtEnd
            subtitleLbl.ZIndex = 2; subtitleLbl.Parent = wrap
            AddToRegistry(subtitleLbl, "TextColor3", "SubText")
        end

        local controls = Instance.new("Frame")
        controls.Name = "TransportRow"
        controls.Size = UDim2.fromOffset(50, 28)
        controls.AnchorPoint = Vector2.new(1, 0)
        controls.Position = UDim2.new(1, -14, 0, 8)
        controls.BackgroundTransparency = 1
        controls.ZIndex = 6
        controls.Visible = hasAudio
        controls.Parent = wrap
        local ctrlLayout = Instance.new("UIListLayout")
        ctrlLayout.FillDirection = Enum.FillDirection.Horizontal
        ctrlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        ctrlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        ctrlLayout.Padding = UDim.new(0, 2)
        ctrlLayout.SortOrder = Enum.SortOrder.LayoutOrder
        ctrlLayout.Parent = controls

        local function ctrlBtn(iconId, cb, order)
            local btn = Instance.new("TextButton")
            btn.Size = UDim2.fromOffset(24, 28)
            btn.BackgroundTransparency = 1
            btn.Text = ""
            btn.AutoButtonColor = false
            btn.LayoutOrder = order or 1
            btn.ZIndex = 3; btn.Parent = controls
            local ic = Instance.new("ImageLabel")
            ic.Size = UDim2.fromOffset(16, 16)
            ic.Position = UDim2.new(0.5, 0, 0.5, 0)
            ic.AnchorPoint = Vector2.new(0.5, 0.5)
            ic.BackgroundTransparency = 1
            ic.Image = iconId
            ic.ZIndex = 4; ic.Parent = btn
            AddToRegistry(ic, "ImageColor3", "Text")
            Lifecycle.Track(btn.MouseButton1Click:Connect(function() pcall(cb) end))
            return btn
        end

        local playing = false
        local playBtn, pauseBtn
        local volFill, volPct, applyVolume, volConn
        if hasAudio then
            local _downloading = false
            local function hookSound(s)
                if not s or not s.Parent then return end
                if s:GetAttribute("FengAudioHooked") then return end
                s:SetAttribute("FengAudioHooked", true)
                Lifecycle.Track(s.Ended:Connect(function()
                    if s.Looped then return end
                    playing = false
                    pcall(function() s.TimePosition = 0 end)
                    if playBtn then playBtn.Visible = true end
                    if pauseBtn then pauseBtn.Visible = false end
                end))
            end
            local function _doPlay()
                if not snd then return end
                if snd.TimeLength and snd.TimeLength > 0 and (snd.TimePosition or 0) >= snd.TimeLength - 0.05 then
                    pcall(function() snd.TimePosition = 0 end)
                end
                pcall(function() snd:Play() end)
                playing = true
                if playBtn then playBtn.Visible = false end
                if pauseBtn then pauseBtn.Visible = true end
            end
            local function _doPause()
                if snd then pcall(function() snd:Pause() end) end
                playing = false
                if playBtn then playBtn.Visible = true end
                if pauseBtn then pauseBtn.Visible = false end
            end
            local function _triggerPlay()
                if _downloading then return end
                if snd then _doPlay(); return end
                if pendingDownload then
                    _downloading = true
                    task.spawn(function()
                        local got = resolve(src, false)
                        _downloading = false
                        if got and got ~= "" then
                            pendingDownload = false
                            snd = initSound(got)
                            hookSound(snd)
                            _doPlay()
                        end
                    end)
                end
            end

            local loopBtn = Instance.new("TextButton")
            loopBtn.Size = UDim2.fromOffset(24, 28)
            loopBtn.BackgroundTransparency = 1
            loopBtn.BorderSizePixel = 0
            loopBtn.AutoButtonColor = false
            loopBtn.Text = ""
            loopBtn.LayoutOrder = 2
            loopBtn.ZIndex = 6; loopBtn.Parent = controls
            local loopIcon = Instance.new("ImageLabel")
            loopIcon.Size = UDim2.fromOffset(18, 18)
            loopIcon.Position = UDim2.fromScale(0.5, 0.5)
            loopIcon.AnchorPoint = Vector2.new(0.5, 0.5)
            loopIcon.BackgroundTransparency = 1
            loopIcon.Active = false
            loopIcon.Image = "rbxassetid://127077202039990"
            loopIcon.ZIndex = 7; loopIcon.Parent = loopBtn
            AddToRegistry(loopIcon, "ImageColor3", "SubText")
            local function syncLoopVisual()
                loopBtn:SetAttribute("Active", looped)
                loopIcon.ImageColor3 = looped and CurrentTheme.Accent or CurrentTheme.SubText
            end
            Lifecycle.Track(loopBtn.MouseEnter:Connect(function() Tween(loopIcon, { ImageColor3 = CurrentTheme.Text }, 0.1) end))
            Lifecycle.Track(loopBtn.MouseLeave:Connect(function()
                if not loopBtn:GetAttribute("Active") then
                    Tween(loopIcon, { ImageColor3 = CurrentTheme.SubText }, 0.1)
                end
            end))
            Lifecycle.Track(loopBtn.MouseButton1Click:Connect(function()
                looped = not looped
                if snd then
                    pcall(function() snd.Looped = looped end)
                    if not looped and snd.TimeLength and snd.TimeLength > 0 and (snd.TimePosition or 0) >= snd.TimeLength - 0.05 then
                        pcall(function() snd.TimePosition = 0 end)
                        playing = false
                        if playBtn then playBtn.Visible = true end
                        if pauseBtn then pauseBtn.Visible = false end
                    end
                end
                syncLoopVisual()
            end))
            syncLoopVisual()

            hookSound(snd)
            playBtn = ctrlBtn("rbxassetid://10734923549", _triggerPlay, 1)
            pauseBtn = ctrlBtn("rbxassetid://10734919336", _doPause, 1)
            pauseBtn.Visible = false

            local VolGroup = Instance.new("Frame")
            VolGroup.Name = "VolumeGroup"
            VolGroup.Size = UDim2.fromOffset(130, 18)
            VolGroup.AnchorPoint = Vector2.new(1, 0)
            VolGroup.Position = UDim2.new(1, -14, 0, 42)
            VolGroup.BackgroundTransparency = 1
            VolGroup.ZIndex = 3; VolGroup.Parent = wrap

            local SpeakerHolder = Instance.new("Frame")
            SpeakerHolder.AnchorPoint = Vector2.new(0, 0.5)
            SpeakerHolder.Position = UDim2.fromScale(0, 0.5)
            SpeakerHolder.Size = UDim2.fromOffset(16, 16)
            SpeakerHolder.BackgroundTransparency = 1
            SpeakerHolder.ZIndex = 4; SpeakerHolder.Parent = VolGroup

            local SpkBox = Instance.new("Frame")
            SpkBox.Position = UDim2.fromOffset(1, 5)
            SpkBox.Size = UDim2.fromOffset(5, 7)
            SpkBox.BorderSizePixel = 0
            SpkBox.ZIndex = 4; SpkBox.Parent = SpeakerHolder
            Instance.new("UICorner", SpkBox).CornerRadius = UDim.new(0, 1)

            local SpkCone = Instance.new("Frame")
            SpkCone.Position = UDim2.fromOffset(5, 2)
            SpkCone.Size = UDim2.fromOffset(5, 12)
            SpkCone.BorderSizePixel = 0
            SpkCone.ZIndex = 4; SpkCone.Parent = SpeakerHolder
            Instance.new("UICorner", SpkCone).CornerRadius = UDim.new(0, 2)

            local SpkWave1 = Instance.new("Frame")
            SpkWave1.Position = UDim2.fromOffset(12, 5)
            SpkWave1.Size = UDim2.fromOffset(2, 7)
            SpkWave1.BorderSizePixel = 0
            SpkWave1.ZIndex = 4; SpkWave1.Parent = SpeakerHolder
            Instance.new("UICorner", SpkWave1).CornerRadius = UDim.new(1, 0)

            local SpkWave2 = Instance.new("Frame")
            SpkWave2.Position = UDim2.fromOffset(15, 2)
            SpkWave2.Size = UDim2.fromOffset(2, 12)
            SpkWave2.BorderSizePixel = 0
            SpkWave2.ZIndex = 4; SpkWave2.Parent = SpeakerHolder
            Instance.new("UICorner", SpkWave2).CornerRadius = UDim.new(1, 0)

            local function updateSpeaker(v)
                local activeCol = Color3.fromRGB(175, 180, 192)
                if v <= 0 then activeCol = Color3.fromRGB(235, 90, 100) end
                SpkBox.BackgroundColor3 = activeCol
                SpkCone.BackgroundColor3 = activeCol
                SpkWave1.Visible = v > 0.05
                SpkWave2.Visible = v > 0.65
            end

            local volHit = Instance.new("TextButton")
            volHit.AnchorPoint = Vector2.new(0, 0.5)
            volHit.Position = UDim2.new(0, 22, 0.5, 0)
            volHit.Size = UDim2.fromOffset(80, 18)
            volHit.BackgroundTransparency = 1
            volHit.Text = ""
            volHit.AutoButtonColor = false
            volHit.ZIndex = 3; volHit.Parent = VolGroup

            local volTrack = Instance.new("Frame")
            volTrack.AnchorPoint = Vector2.new(0, 0.5)
            volTrack.Position = UDim2.fromScale(0, 0.5)
            volTrack.Size = UDim2.new(1, 0, 0, 4)
            volTrack.BorderSizePixel = 0
            volTrack.Parent = volHit
            Instance.new("UICorner", volTrack).CornerRadius = UDim.new(1, 0)
            AddToRegistry(volTrack, "BackgroundColor3", "Element")

            volFill = Instance.new("Frame")
            volFill.Size = UDim2.new(math.clamp(vol, 0, 1), 0, 1, 0)
            volFill.BorderSizePixel = 0
            volFill.Parent = volTrack
            Instance.new("UICorner", volFill).CornerRadius = UDim.new(1, 0)
            AddToRegistry(volFill, "BackgroundColor3", "Accent")

            volPct = Instance.new("TextLabel")
            volPct.AnchorPoint = Vector2.new(0, 0.5)
            volPct.Position = UDim2.new(1, -26, 0.5, 0)
            volPct.Size = UDim2.fromOffset(26, 18)
            volPct.BackgroundTransparency = 1
            volPct.Text = tostring(math.floor(math.clamp(vol, 0, 1) * 100 + 0.5)) .. "%"
            volPct.TextSize = 10
            volPct.Font = Enum.Font.Gotham
            volPct.TextXAlignment = Enum.TextXAlignment.Right
            volPct.ZIndex = 3; volPct.Parent = VolGroup
            AddToRegistry(volPct, "TextColor3", "SubText")
            TextGradient:Skip(volPct)
            updateSpeaker(math.clamp(vol, 0, 1))

            local volDragging = false
            local function volFracAt(x)
                local rw = volTrack.AbsoluteSize.X
                if rw <= 0 then return 0 end
                return math.clamp((x - volTrack.AbsolutePosition.X) / rw, 0, 1)
            end
            applyVolume = function(frac)
                local f = math.clamp(frac, 0, 1)
                vol = f
                if snd then pcall(function() snd.Volume = f end) end
                volFill.Size = UDim2.new(f, 0, 1, 0)
                volPct.Text = tostring(math.floor(f * 100 + 0.5)) .. "%"
                updateSpeaker(f)
            end
            Lifecycle.Track(volHit.InputBegan:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                    volDragging = true
                    applyVolume(volFracAt(inp.Position.X))
                end
            end))
            Lifecycle.Track(volHit.InputEnded:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                    volDragging = false
                end
            end))
            volConn = Lifecycle.Track(UserInputService.InputChanged:Connect(function(inp)
                if not volDragging then return end
                if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
                    applyVolume(volFracAt(inp.Position.X))
                end
            end))

            if auto and snd then _doPlay() end
        end

        local seekTop = 68
        local seekHit = Instance.new("TextButton")
        seekHit.Name = "SeekHit"
        seekHit.Size = UDim2.new(1, -24, 0, 14)
        seekHit.Position = UDim2.fromOffset(12, seekTop)
        seekHit.BackgroundTransparency = 1
        seekHit.Text = ""
        seekHit.AutoButtonColor = false
        seekHit.Visible = hasAudio
        seekHit.Parent = wrap

        local seekTrack = Instance.new("Frame")
        seekTrack.AnchorPoint = Vector2.new(0, 0.5)
        seekTrack.Position = UDim2.fromScale(0, 0.5)
        seekTrack.Size = UDim2.new(1, 0, 0, 3)
        seekTrack.BackgroundColor3 = CurrentTheme.Element
        seekTrack.BorderSizePixel = 0
        seekTrack.Parent = seekHit
        Instance.new("UICorner", seekTrack).CornerRadius = UDim.new(1, 0)
        AddToRegistry(seekTrack, "BackgroundColor3", "Element")

        local seekFill = Instance.new("Frame")
        seekFill.Size = UDim2.fromScale(0, 1)
        seekFill.BackgroundColor3 = CurrentTheme.Accent
        seekFill.BorderSizePixel = 0
        seekFill.Parent = seekTrack
        Instance.new("UICorner", seekFill).CornerRadius = UDim.new(1, 0)
        AddToRegistry(seekFill, "BackgroundColor3", "Accent")

        local seekKnob = Instance.new("Frame")
        seekKnob.AnchorPoint = Vector2.new(0.5, 0.5)
        seekKnob.Position = UDim2.fromScale(0, 0.5)
        seekKnob.Size = UDim2.fromOffset(0, 0)
        seekKnob.BackgroundColor3 = CurrentTheme.Text
        seekKnob.BorderSizePixel = 0
        seekKnob.Visible = false
        seekKnob.ZIndex = 5
        seekKnob.Parent = seekTrack
        Instance.new("UICorner", seekKnob).CornerRadius = UDim.new(1, 0)
        AddToRegistry(seekKnob, "BackgroundColor3", "Text")

        local hoverTip = Instance.new("TextLabel")
        hoverTip.AnchorPoint = Vector2.new(0.5, 1)
        hoverTip.Position = UDim2.new(0, 0, 0, -2)
        hoverTip.Size = UDim2.fromOffset(36, 14)
        hoverTip.BackgroundColor3 = CurrentTheme.Element
        hoverTip.BorderSizePixel = 0
        hoverTip.Text = "0:00"
        hoverTip.TextSize = 8
        hoverTip.Font = Enum.Font.GothamBold
        hoverTip.ZIndex = 8
        hoverTip.Visible = false
        hoverTip.Parent = seekHit
        Instance.new("UICorner", hoverTip).CornerRadius = UDim.new(0, 4)
        AddToRegistry(hoverTip, "BackgroundColor3", "Element")
        AddToRegistry(hoverTip, "TextColor3", "Text")
        local tipStroke = Instance.new("UIStroke")
        tipStroke.Thickness = 1
        tipStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        tipStroke.Parent = hoverTip
        AddToRegistry(tipStroke, "Color", "Stroke")

        local timeNow = Instance.new("TextLabel")
        timeNow.Size = UDim2.fromOffset(44, 12)
        timeNow.Position = UDim2.fromOffset(12, seekTop + 16)
        timeNow.BackgroundTransparency = 1
        timeNow.Text = "0:00"
        timeNow.TextSize = 9
        timeNow.Font = Enum.Font.Gotham
        timeNow.TextXAlignment = Enum.TextXAlignment.Left
        timeNow.Parent = wrap
        AddToRegistry(timeNow, "TextColor3", "SubText")
        TextGradient:Skip(timeNow)

        local timeEnd = Instance.new("TextLabel")
        timeEnd.Size = UDim2.fromOffset(44, 12)
        timeEnd.AnchorPoint = Vector2.new(1, 0)
        timeEnd.Position = UDim2.new(1, -12, 0, seekTop + 16)
        timeEnd.BackgroundTransparency = 1
        timeEnd.Text = "0:00"
        timeEnd.TextSize = 9
        timeEnd.Font = Enum.Font.Gotham
        timeEnd.TextXAlignment = Enum.TextXAlignment.Right
        timeEnd.Parent = wrap
        AddToRegistry(timeEnd, "TextColor3", "SubText")
        TextGradient:Skip(timeEnd)

        local function fmtTime(s) s = math.max(0, math.floor(s or 0)); return string.format("%d:%02d", math.floor(s/60), s%60) end
        local dragging = false
        local hovering = false
        local function fracAt(x)
            local rw = seekTrack.AbsoluteSize.X
            if rw <= 0 then return 0 end
            return math.clamp((x - seekTrack.AbsolutePosition.X) / rw, 0, 1)
        end
        local function durAt() if snd and snd.TimeLength then return snd.TimeLength or 0 end; return 0 end
        local function moveTip(frac)
            hoverTip.Position = UDim2.new(frac, 0, 0, -2)
            hoverTip.Text = fmtTime(frac * durAt())
        end
        local function seekTo(x)
            local frac = fracAt(x)
            if snd and snd.TimeLength and snd.TimeLength > 0 then
                pcall(function() snd.TimePosition = frac * snd.TimeLength end)
            end
            seekFill.Size = UDim2.new(frac, 0, 1, 0)
            seekKnob.Position = UDim2.new(frac, 0, 0.5, 0)
            moveTip(frac)
        end
        Lifecycle.Track(seekHit.MouseEnter:Connect(function()
            hovering = true
            hoverTip.Visible = true
            seekKnob.Visible = true
            Tween(seekTrack, { Size = UDim2.new(1, 0, 0, 5) }, 0.1)
            Tween(seekKnob, { Size = UDim2.fromOffset(10, 10) }, 0.14)
        end))
        Lifecycle.Track(seekHit.MouseLeave:Connect(function()
            hovering = false
            if dragging then return end
            hoverTip.Visible = false
            Tween(seekTrack, { Size = UDim2.new(1, 0, 0, 3) }, 0.1)
            Tween(seekKnob, { Size = UDim2.fromOffset(0, 0) }, 0.12)
            task.delay(0.12, function()
                if not dragging and not hovering then
                    seekKnob.Visible = false
                    seekKnob.Size = UDim2.fromOffset(0, 0)
                end
            end)
        end))
        Lifecycle.Track(seekHit.MouseMoved:Connect(function(x, y)
            if dragging then return end
            moveTip(fracAt(x))
        end))
        Lifecycle.Track(seekHit.InputBegan:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                seekKnob.Visible = true
                seekTo(inp.Position.X)
            end
        end))
        Lifecycle.Track(seekHit.InputEnded:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = false
                if not hovering then
                    hoverTip.Visible = false
                    Tween(seekTrack, { Size = UDim2.new(1, 0, 0, 3) }, 0.1)
                    Tween(seekKnob, { Size = UDim2.fromOffset(0, 0) }, 0.12)
                    task.delay(0.12, function()
                        if not dragging and not hovering then seekKnob.Visible = false end
                    end)
                end
            end
        end))
        local inputChangedConn = Lifecycle.Track(UserInputService.InputChanged:Connect(function(inp)
            if not dragging then return end
            if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
                seekTo(inp.Position.X)
            end
        end))
        local hbConn = Lifecycle.Track(RunService.Heartbeat:Connect(function()
            if not wrap.Parent then return end
            local dur = durAt()
            local pos = 0
            if snd then pcall(function() pos = snd.TimePosition or 0 end) end
            timeNow.Text = fmtTime(pos)
            timeEnd.Text = fmtTime(dur)
            if not dragging then
                local pct = dur > 0 and math.clamp(pos / dur, 0, 1) or 0
                seekFill.Size = UDim2.new(pct, 0, 1, 0)
                seekKnob.Position = UDim2.new(pct, 0, 0.5, 0)
            end
        end))

        local mod = { Frame = wrap, Type = "Audio", Sound = snd }
        function mod:Play() if snd then pcall(function() snd:Play() end) end; playing = true; if playBtn then playBtn.Visible = false end; if pauseBtn then pauseBtn.Visible = true end end
        function mod:Pause() if snd then pcall(function() snd:Pause() end) end; playing = false; if playBtn then playBtn.Visible = true end; if pauseBtn then pauseBtn.Visible = false end end
        function mod:Stop() if snd then pcall(function() snd:Stop() end) end; playing = false; if playBtn then playBtn.Visible = true end; if pauseBtn then pauseBtn.Visible = false end end
        function mod:SetVolume(v)
            local nv = math.clamp(v, 0, 1)
            vol = nv
            if applyVolume then applyVolume(nv)
            elseif snd then snd.Volume = nv end
        end
        function mod:Destroy()
            safeDisconnect(hbConn); safeDisconnect(inputChangedConn); safeDisconnect(volConn)
            if snd then pcall(function() snd:Stop(); snd:Destroy() end) end
            wrap:Destroy()
        end
        return mod
    end

    child.Social = function(_, config)
        config = safeConfig(config)
        local parent = config.Parent or contentHolder
        if not parent then return end
        local displayName = tostring(config.Name or config.DisplayName or "")
        local subName = tostring(config.SubName or config.Subtitle or "")
        local platform = tostring(config.SmlName or config.Platform or "")
        local avatarSrc = config.Logo or config.Avatar or ""
        local copyText = tostring(config.copy or "")
        local buttonText = tostring(config.Cbn or "复制")
        if displayName == "" then displayName = "用户" end
        local wrap = Instance.new("Frame")
        wrap.Size = UDim2.new(1, 0, 0, 64)
        wrap.BackgroundTransparency = 1; wrap.BorderSizePixel = 0
        wrap.Parent = parent
        local avatarBg = Instance.new("Frame")
        avatarBg.Size = UDim2.fromOffset(42, 42)
        avatarBg.Position = UDim2.new(0, 11, 0.5, 0)
        avatarBg.AnchorPoint = Vector2.new(0, 0.5)
        avatarBg.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
        avatarBg.BorderSizePixel = 0; avatarBg.Parent = wrap
        avatarBg.ClipsDescendants = true
        Instance.new("UICorner", avatarBg).CornerRadius = UDim.new(1, 0)
        local avatarImg = Instance.new("ImageLabel")
        avatarImg.Size = UDim2.fromScale(1, 1)
        avatarImg.BackgroundTransparency = 1; avatarImg.Parent = avatarBg
        Instance.new("UICorner", avatarImg).CornerRadius = UDim.new(1, 0)
        local nameLbl = Instance.new("TextLabel")
        nameLbl.Text = displayName
        nameLbl.Font = Enum.Font.GothamBold
        nameLbl.TextSize = 13
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
        nameLbl.BackgroundTransparency = 1
        nameLbl.Size = UDim2.new(1, -140, 0, 16)
        nameLbl.Position = UDim2.new(0, 62, 0, 9)
        nameLbl.Parent = wrap
        AddToRegistry(nameLbl, "TextColor3", "Text")
        if subName ~= "" then
            local subNameLbl = Instance.new("TextLabel")
            subNameLbl.Text = subName
            subNameLbl.Font = Enum.Font.Gotham
            subNameLbl.TextSize = 11
            subNameLbl.TextXAlignment = Enum.TextXAlignment.Left
            subNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
            subNameLbl.BackgroundTransparency = 1
            subNameLbl.Size = UDim2.new(1, -140, 0, 13)
            subNameLbl.Position = UDim2.new(0, 62, 0, 27)
            subNameLbl.Parent = wrap
            AddToRegistry(subNameLbl, "TextColor3", "SubText")
            TextGradient:Skip(subNameLbl)
        end
        if platform ~= "" then
            local platformLbl = Instance.new("TextLabel")
            platformLbl.Text = platform
            platformLbl.Font = Enum.Font.Gotham
            platformLbl.TextSize = 10
            platformLbl.TextTransparency = 0.3
            platformLbl.TextXAlignment = Enum.TextXAlignment.Left
            platformLbl.BackgroundTransparency = 1
            platformLbl.Size = UDim2.new(1, -140, 0, 12)
            platformLbl.Position = UDim2.new(0, 62, 0, subName ~= "" and 42 or 27)
            platformLbl.Parent = wrap
            AddToRegistry(platformLbl, "TextColor3", "SubText")
            TextGradient:Skip(platformLbl)
        end
        if copyText ~= "" then
            local copyBtn = Instance.new("TextButton")
            copyBtn.Text = buttonText
            copyBtn.Size = UDim2.fromOffset(52, 26)
            copyBtn.Position = UDim2.new(1, -11, 0.5, 0)
            copyBtn.AnchorPoint = Vector2.new(1, 0.5)
            copyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            copyBtn.Font = Enum.Font.GothamMedium
            copyBtn.TextSize = 12
            copyBtn.BackgroundColor3 = Color3.fromRGB(39, 40, 49)
            copyBtn.BorderSizePixel = 0; copyBtn.Parent = wrap
            Instance.new("UICorner", copyBtn).CornerRadius = UDim.new(0, 8)
            Lifecycle.Track(copyBtn.MouseButton1Click:Connect(function()
                pcall(function() toclipboard(copyText) end)
            end))
        end
        task.spawn(function()
            local imgUrl = nil
            if avatarSrc ~= "" then
                if avatarSrc:match("^rbxassetid://") or avatarSrc:match("^rbxasset://") or avatarSrc:match("^http") then
                    imgUrl = avatarSrc
                elseif tonumber(avatarSrc) then
                    imgUrl = "rbxassetid://"..avatarSrc
                end
            end
            if imgUrl and imgUrl ~= "" then
                local ok, asset = pcall(function() return MediaManager:Image(imgUrl) end)
                if ok and asset and asset ~= "" then avatarImg.Image = asset end
            end
        end)
        local mod = { Frame = wrap, Type = "Social" }
        function mod:SetName(n) displayName = tostring(n or ""); nameLbl.Text = displayName end
        function mod:Destroy() wrap:Destroy() end
        return mod
    end

    child.Paragraph = function(_, config)
        config = safeConfig(config)
        local title = config.Name or ""
        local content = config.Content or ""
        local parent = config.Parent or contentHolder
        local frame = Instance.new("Frame")
        frame.Size = UDim2.new(1, 0, 0, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.BackgroundTransparency = 1; frame.BorderSizePixel = 0
        frame.Parent = parent
        local labelHolder = Instance.new("Frame")
        labelHolder.Size = UDim2.new(1, -20, 0, 0)
        labelHolder.Position = UDim2.new(0, 10, 0, 0)
        labelHolder.BackgroundTransparency = 1
        labelHolder.AutomaticSize = Enum.AutomaticSize.Y
        labelHolder.Parent = frame
        local holderLayout = Instance.new("UIListLayout")
        holderLayout.SortOrder = Enum.SortOrder.LayoutOrder
        holderLayout.Parent = labelHolder
        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0, 13); padding.PaddingBottom = UDim.new(0, 13)
        padding.Parent = labelHolder
        local titleLabel = Instance.new("TextLabel")
        titleLabel.Size = UDim2.new(1, 0, 0, 14)
        titleLabel.BackgroundTransparency = 1
        titleLabel.Font = Enum.Font.GothamMedium
        titleLabel.Text = title; titleLabel.TextSize = 13
        titleLabel.TextXAlignment = Enum.TextXAlignment.Left
        titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
        titleLabel.RichText = true; titleLabel.Parent = labelHolder
        AddToRegistry(titleLabel, "TextColor3", "Text")
        local contentLabel = Instance.new("TextLabel")
        contentLabel.Size = UDim2.new(1, 0, 0, 14)
        contentLabel.BackgroundTransparency = 1
        contentLabel.Font = Enum.Font.Gotham
        contentLabel.Text = content; contentLabel.TextSize = 12
        contentLabel.TextXAlignment = Enum.TextXAlignment.Left
        contentLabel.TextWrapped = true
        contentLabel.AutomaticSize = Enum.AutomaticSize.Y
        contentLabel.RichText = true; contentLabel.Parent = labelHolder
        AddToRegistry(contentLabel, "TextColor3", "SubText")
        TextGradient:Skip(contentLabel)
        local locked = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local lockFrame, lockLabel = createLockOverlay(frame, lockedText)
        lockFrame.Visible = locked
        local function updateLock(st) locked = st; lockFrame.Visible = st end
        local self = {}
        function self.SetName(n) titleLabel.Text = n end
        function self.SetContent(c) contentLabel.Text = c end
        function self.SetVisible(state) frame.Visible = state end
        function self.Destroy() frame:Destroy() end
        function self.Lock(t) updateLock(true); if t then lockLabel.Text = t; lockedText = t end end
        function self.Unlock() updateLock(false) end
        function self.IsLocked() return locked end
        return self
    end

    child.Viewport = function(_, config)
        config = safeConfig(config)
        local opts = config or {}
        local parent = opts.Parent or contentHolder
        if not parent then return end
        local UIS = UserInputService
        local height = opts.Height or 200
        local focused = (opts.Focused ~= false)
        local interactive = (opts.Interactive ~= false)
        local camera = opts.Camera or Instance.new("Camera")
        local obj = opts.Object
        local aspectRatio = opts.AspectRatio
        local radius = opts.Radius or 8
        assert(obj, "Viewport - Missing Object")
        local function parseRatio(r)
            if type(r) == "number" then return r end
            if type(r) == "string" then
                local w, h = r:match("(%d+):(%d+)")
                if w and h and tonumber(h) ~= 0 then return tonumber(w)/tonumber(h) end
            end
            return nil
        end
        local wrap = Instance.new("Frame")
        wrap.Name = "ViewportHolder"
        wrap.Size = UDim2.new(1,-16,0,height)
        wrap.BackgroundTransparency = 0.92
        wrap.BackgroundColor3 = CurrentTheme.Main
        wrap.BorderSizePixel = 0; wrap.ClipsDescendants = true
        wrap.Parent = parent
        AddToRegistry(wrap, "BackgroundColor3", "Main")
        local wrapStroke = Instance.new("UIStroke")
        wrapStroke.Thickness = 1
        wrapStroke.Color = CurrentTheme.Stroke
        wrapStroke.Transparency = 0.6
        wrapStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        wrapStroke.Parent = wrap
        table.insert(ThemeListeners, function() wrapStroke.Color = CurrentTheme.Stroke end)
        local wrapCorner = Instance.new("UICorner")
        wrapCorner.CornerRadius = UDim.new(0,radius); wrapCorner.Parent = wrap
        local ratioNum = parseRatio(aspectRatio)
        local function recalcAspect()
            if not ratioNum or ratioNum <= 0 then return end
            local w = wrap.AbsoluteSize.X
            if w > 0 then wrap.Size = UDim2.new(1,-16,0,math.floor(w/ratioNum)) end
        end
        Lifecycle.Track(wrap:GetPropertyChangedSignal("AbsoluteSize"):Connect(recalcAspect))
        defer(recalcAspect)
        local bg = Instance.new("ImageLabel")
        bg.Size = UDim2.fromScale(1,1)
        bg.BackgroundTransparency = 0.1
        bg.BorderSizePixel = 0
        bg.Image = ""; bg.BackgroundColor3 = Color3.fromRGB(15,15,20)
        bg.Parent = wrap
        local bgCorner = Instance.new("UICorner")
        bgCorner.CornerRadius = UDim.new(0,radius); bgCorner.Parent = bg
        AddToRegistry(bg, "BackgroundColor3", "Main")
        local vp = Instance.new("ViewportFrame")
        vp.Name = "Viewport"
        vp.Size = UDim2.fromScale(1,1)
        vp.BackgroundTransparency = 1
        vp.CurrentCamera = camera
        vp.Active = interactive; vp.Parent = wrap
        obj.Parent = vp
        local Dragging = false
        local Pinching = false
        local LastMousePos = nil
        local ScrollFrameRef = nil
        local function findScrollFrame(inst)
            while inst do
                if inst:IsA("ScrollingFrame") then return inst end
                inst = inst.Parent
            end
            return nil
        end
        ScrollFrameRef = findScrollFrame(wrap)
        local function isMouseInViewport(pos)
            local ap = vp.AbsolutePosition
            local as = vp.AbsoluteSize
            return pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y
        end
        local function focusCamera()
            local mpos = obj:GetPivot().Position
            local size = obj:IsA("BasePart") and obj.Size or select(2, obj:GetBoundingBox(0))
            local ext = math.max(size.X, size.Y, size.Z)
            camera.CFrame = CFrame.new(mpos + Vector3.new(0, ext/2, ext*2), mpos)
        end
        if focused then defer(focusCamera) end
        Lifecycle.Track(vp.MouseEnter:Connect(function()
            if interactive and ScrollFrameRef then ScrollFrameRef.ScrollingEnabled = false end
        end))
        Lifecycle.Track(vp.InputEnded:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
                if ScrollFrameRef then ScrollFrameRef.ScrollingEnabled = true end
            end
        end))
        Lifecycle.Track(vp.InputBegan:Connect(function(inp)
            if interactive then
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or (inp.UserInputType == Enum.UserInputType.Touch and not Pinching) then
                    Dragging = true; LastMousePos = inp.Position
                end
            end
        end))
        Lifecycle.Track(UIS.InputEnded:Connect(function(inp)
            if interactive then
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                    Dragging = false
                end
            end
        end))
        Lifecycle.Track(UIS.InputChanged:Connect(function(inp)
            if interactive and Dragging and not Pinching then
                if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
                    local delta = inp.Position - LastMousePos
                    LastMousePos = inp.Position
                    local pos = obj:GetPivot().Position
                    local ry = CFrame.fromAxisAngle(Vector3.new(0,1,0), -delta.X*0.02)
                    camera.CFrame = CFrame.new(pos) * ry * CFrame.new(-pos) * camera.CFrame
                    local rx = CFrame.fromAxisAngle(camera.CFrame.RightVector, -delta.Y*0.02)
                    local pitched = CFrame.new(pos) * rx * CFrame.new(-pos) * camera.CFrame
                    if pitched.UpVector.Y > 0.1 then camera.CFrame = pitched end
                end
            end
        end))
        Lifecycle.Track(vp.InputChanged:Connect(function(inp)
            if interactive then
                if inp.UserInputType == Enum.UserInputType.MouseWheel then
                    if not isMouseInViewport(UIS:GetMouseLocation()) then return end
                    local zoom = inp.Position.Z * 2
                    camera.CFrame = camera.CFrame + camera.CFrame.LookVector * zoom
                end
            end
        end))
        local self = {
            Frame = wrap, Type = "Viewport", Object = obj, Camera = camera,
            Interactive = interactive, Height = height, Focused = focused, Value = nil
        }
        function self:SetObject(newObj, clone)
            if clone then newObj = newObj:Clone() end
            if self.Object then self.Object:Destroy() end
            self.Object = newObj; self.Object.Parent = vp
            if self.Focused then focusCamera() end
        end
        function self:SetHeight(h) self.Height = h; wrap.Size = UDim2.new(1,-16,0,h) end
        function self:SetAspectRatio(ratio) ratioNum = parseRatio(ratio); if ratioNum then recalcAspect() else wrap.Size = UDim2.new(1,-16,0,self.Height) end end
        function self:Focus() if self.Object then focusCamera() end end
        function self:SetCamera(cam) self.Camera = cam; vp.CurrentCamera = cam end
        function self:SetInteractive(val) self.Interactive = val; vp.Active = val end
        function self:SetValue(dist)
            local ok, mpos = pcall(function() return self.Object:GetPivot().Position end)
            if not ok then return end
            local dir = (self.Camera.CFrame.Position - mpos)
            if dir.Magnitude < 1e-4 then dir = Vector3.new(0,0,1) end
            dir = dir.Unit
            self.Camera.CFrame = CFrame.new(mpos + dir * dist, mpos)
            self.Value = dist
        end
        function self:Destroy() wrap:Destroy() end
        return self
    end

    child.Tabbox = function(_, config)
        if type(config) == "string" then config = { Name = config } end
        config = config or {}
        local tabboxName = config.Name or "Tabbox"
        local parent = config.Parent or contentContainer or parent
        if not parent then return nil end

        local tabboxObj = { Tabs = {}, ActiveTab = nil }

        local tabboxFrame = Instance.new("Frame")
        tabboxFrame.Name = "TabboxFrame"
        tabboxFrame.Size = UDim2.new(1, -5, 0, 0)
        tabboxFrame.BackgroundColor3 = CurrentTheme.Main
        tabboxFrame.BackgroundTransparency = 0.5
        tabboxFrame.BorderSizePixel = 0
        tabboxFrame.ClipsDescendants = true
        tabboxFrame.Parent = parent
        Instance.new("UICorner", tabboxFrame).CornerRadius = UDim.new(0, 10)
        AddToRegistry(tabboxFrame, "BackgroundColor3", "Main")

        local tabboxStroke = Instance.new("UIStroke")
        tabboxStroke.Thickness = 1
        tabboxStroke.Transparency = 0.65
        tabboxStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        tabboxStroke.Parent = tabboxFrame
        AddToRegistry(tabboxStroke, "Color", "Stroke")

        local titleLbl = Instance.new("TextLabel")
        titleLbl.Name = "TabboxTitle"
        titleLbl.Size = UDim2.new(1, -20, 0, 15)
        titleLbl.Position = UDim2.new(0, 10, 0, 5)
        titleLbl.BackgroundTransparency = 1
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.TextSize = 11
        titleLbl.Text = tabboxName
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextTransparency = 0.5
        titleLbl.Parent = tabboxFrame
        AddToRegistry(titleLbl, "TextColor3", "Text")
        TextGradient:Skip(titleLbl)

        local buttonHolder = Instance.new("Frame")
        buttonHolder.Name = "TabboxButtons"
        buttonHolder.Size = UDim2.new(1, -16, 0, 26)
        buttonHolder.Position = UDim2.new(0, 8, 0, 24)
        buttonHolder.BackgroundTransparency = 1
        buttonHolder.Parent = tabboxFrame
        local buttonLayout = Instance.new("UIListLayout")
        buttonLayout.FillDirection = Enum.FillDirection.Horizontal
        buttonLayout.SortOrder = Enum.SortOrder.LayoutOrder
        buttonLayout.Padding = UDim.new(0, 5)
        buttonLayout.Parent = buttonHolder

        local contentWrap = Instance.new("Frame")
        contentWrap.Name = "TabboxContent"
        contentWrap.Size = UDim2.new(1, -10, 0, 0)
        contentWrap.Position = UDim2.new(0, 5, 0, 56)
        contentWrap.BackgroundTransparency = 1
        contentWrap.Parent = tabboxFrame

        local HEADER_H = 56

        local function refreshHeight()
            local contentH = 0
            if tabboxObj.ActiveTab and tabboxObj.ActiveTab.ContentLayout then
                contentH = tabboxObj.ActiveTab.ContentLayout.AbsoluteContentSize.Y
            end
            local totalH = HEADER_H + contentH + 8
            TweenService:Create(tabboxFrame, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
                Size = UDim2.new(1, -5, 0, totalH)
            }):Play()
            contentWrap.Size = UDim2.new(1, -10, 0, contentH)
        end

        tabboxObj.AddTab = function(_, tabConfig)
            if type(tabConfig) == "string" then tabConfig = { Name = tabConfig } end
            tabConfig = tabConfig or {}
            local tabName = tabConfig.Name or "Tab"

            local subTab = { Name = tabName, Icon = tabConfig.Icon }

            local btn = Instance.new("TextButton")
            btn.Name = "SubTabButton"
            btn.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
            btn.BackgroundTransparency = 1
            btn.Text = ""
            btn.AutoButtonColor = false
            btn.Parent = buttonHolder
            Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

            local btnStroke = Instance.new("UIStroke")
            btnStroke.Thickness = 1
            btnStroke.Transparency = 1
            btnStroke.Color = CurrentTheme.Stroke
            btnStroke.Parent = btn
            table.insert(ThemeListeners, function() btnStroke.Color = CurrentTheme.Stroke end)

            local btnLabel = Instance.new("TextLabel")
            btnLabel.Size = UDim2.new(1, 0, 1, 0)
            btnLabel.BackgroundTransparency = 1
            btnLabel.Font = Enum.Font.GothamMedium
            btnLabel.Text = tabName
            btnLabel.TextSize = 11
            btnLabel.TextTransparency = 0.5
            btnLabel.Parent = btn
            AddToRegistry(btnLabel, "TextColor3", "Text")

            local txtSize = TextService:GetTextSize(tabName, 11, Enum.Font.GothamMedium, Vector2.new(math.huge, math.huge))
            btn.Size = UDim2.new(0, txtSize.X + 24, 1, 0)

            local contentFrame = Instance.new("Frame")
            contentFrame.Name = "SubTabContent"
            contentFrame.Size = UDim2.new(1, 0, 0, 0)
            contentFrame.AutomaticSize = Enum.AutomaticSize.Y
            contentFrame.BackgroundTransparency = 1
            contentFrame.Visible = false
            contentFrame.Parent = contentWrap

            local contentList = Instance.new("UIListLayout")
            contentList.Padding = UDim.new(0, 0)
            contentList.SortOrder = Enum.SortOrder.LayoutOrder
            contentList.HorizontalAlignment = Enum.HorizontalAlignment.Center
            contentList.Parent = contentFrame

            subTab.ContentLayout = contentList
            subTab.ContentFrame = contentFrame

            local function setActive(active)
                if active then
                    btn.BackgroundTransparency = 0.5
                    btnStroke.Transparency = 0.65
                    btnLabel.TextTransparency = 0
                    contentFrame.Visible = true
                else
                    btn.BackgroundTransparency = 1
                    btnStroke.Transparency = 1
                    btnLabel.TextTransparency = 0.5
                    contentFrame.Visible = false
                end
            end
            subTab.SetActive = setActive

            Lifecycle.Track(btn.MouseButton1Click:Connect(function()
                tabboxObj.ActiveTab = subTab
                for _, t in ipairs(tabboxObj.Tabs) do
                    t:SetActive(t == subTab)
                end
                refreshHeight()
            end))

            table.insert(tabboxObj.Tabs, subTab)

            if not tabboxObj.ActiveTab then
                tabboxObj.ActiveTab = subTab
                setActive(true)
            else
                setActive(false)
            end

            Lifecycle.Track(contentList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
                if tabboxObj.ActiveTab == subTab then
                    refreshHeight()
                end
            end))

            local subBuilder = createSectionBuilder(contentFrame, contentFrame, elementWidth, windowCount, win)
            return setmetatable({}, {
                __index = function(_, key)
                    local fn = subBuilder[key]
                    if key == "Section" then
                        return function(self, cfg) return fn(subBuilder, cfg) end
                    end
                    if type(fn) == "function" then
                        return function(self, cfg)
                            cfg = cfg or {}
                            if type(cfg) == "table" and cfg.Parent == nil then
                                cfg.Parent = contentFrame
                            end
                            return fn(subBuilder, cfg)
                        end
                    end
                    return fn
                end
            })
        end

        tabboxObj.SetVisible = function(_, vis) tabboxFrame.Visible = vis end
        tabboxObj.Destroy = function(_) tabboxFrame:Destroy() end

        refreshHeight()
        return tabboxObj
    end

    child.AddCenterTabbox = function(self, name)
        return self:Tabbox({ Name = name })
    end

    local functions = {}
    for k, v in pairs(child) do functions[k] = v end

    local function createSection(_, config)
        if type(config) == "string" then config = { Name = config }
        elseif type(config) ~= "table" then config = {} end

        local tabEntries = {}
        for i = 1, #config do
            local entry = config[i]
            if type(entry) == "table" and entry.Key ~= nil then
                table.insert(tabEntries, entry)
            end
        end
        local hasTabs = #tabEntries > 0

        local sectionTitle    = config.Name or config.Title or ""
        local sectionSubtitle = config.SubName or config.Subtitle or ""
        local sectionIcon     = config.Logo or config.Icon or nil
        local collapsible     = config.Collapsible == true
        local collapsed       = collapsible and (config.Collapsed == false)
        local locked      = config.Locked == true
        local lockedText = config.TextLocked or config.LockMessage or "已锁定"
        local hasTitle    = (sectionTitle ~= "")
        local hasSubtitle = (sectionSubtitle ~= "")
        local hasIcon     = (sectionIcon ~= nil)
        local hasHeader   = hasTitle or hasSubtitle or hasIcon
        local HEADER_LEFT = 12
        local ARROW_W     = collapsible and 26 or 0
        local ICON_SIZE = hasSubtitle and 40 or 32
        local TITLE_SIZE = 15
        local TITLE_H    = 20
        local SUB_SIZE = 12
        local SUB_H    = 16
        local SUB_GAP  = 2
        local HEADER_H
        if hasHeader then HEADER_H = hasSubtitle and 56 or 44 else HEADER_H = 4 end
        local COLLAPSED_H
        if hasSubtitle then COLLAPSED_H = 50
        elseif hasHeader then COLLAPSED_H = 40
        else COLLAPSED_H = collapsible and 40 or 4 end
        local CONTENT_TOP = hasHeader and (HEADER_H + 4) or 4
        local ICON_TOP       = math.floor((COLLAPSED_H - ICON_SIZE) / 2)
        local TEXT_BLOCK_H   = hasSubtitle and (TITLE_H + SUB_GAP + SUB_H) or TITLE_H
        local TEXT_BLOCK_TOP = math.floor((COLLAPSED_H - TEXT_BLOCK_H) / 2)
        local TITLE_TOP      = TEXT_BLOCK_TOP
        local SUB_TOP        = TEXT_BLOCK_TOP + TITLE_H + SUB_GAP
        local ARROW_TOP      = math.floor((COLLAPSED_H - 18) / 2)
        local MIUI_TWEEN = TweenInfo.new(0.3, Enum.EasingStyle.Quart)

        local sectionFrame = Instance.new("Frame")
        sectionFrame.Size = UDim2.new(1, -5, 0, 0)
        sectionFrame.AnchorPoint = Vector2.new(0, 0)
        sectionFrame.Position = UDim2.new(0, 0, 0, 0)
        sectionFrame.BackgroundTransparency = 1
        sectionFrame.ClipsDescendants = true; sectionFrame.Parent = parent

        local contentContainer = Instance.new("Frame")
        contentContainer.Size = UDim2.new(1, -5, 0, 0)
        contentContainer.Position = UDim2.new(0, 0, 0, 0)
        contentContainer.AnchorPoint = Vector2.new(0, 0)
        contentContainer.BackgroundTransparency = 0.5
        contentContainer.ClipsDescendants = true
        contentContainer.Parent = sectionFrame
        AddToRegistry(contentContainer, "BackgroundColor3", "Main")

        local contentStroke = Instance.new("UIStroke")
        contentStroke.Thickness = 1; contentStroke.Transparency = 0.65
        contentStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        contentStroke.Parent = contentContainer
        AddToRegistry(contentStroke, "Color", "Stroke")

        local contentCorner = Instance.new("UICorner")
        contentCorner.CornerRadius = UDim.new(0, 10); contentCorner.Parent = contentContainer

        local iconLabel = nil
        local iconGap = 0
        if hasIcon then
            iconLabel = Instance.new("ImageLabel")
            iconLabel.Size = UDim2.new(0, ICON_SIZE, 0, ICON_SIZE)
            iconLabel.Position = UDim2.new(0, HEADER_LEFT, 0, ICON_TOP)
            iconLabel.BackgroundTransparency = 1
            iconLabel.ImageColor3 = Color3.new(1, 1, 1)
            if tonumber(sectionIcon) then iconLabel.Image = "rbxassetid://"..tostring(sectionIcon)
            else iconLabel.Image = tostring(sectionIcon) end
            Instance.new("UICorner", iconLabel).CornerRadius = UDim.new(0, 8)
            iconLabel.Parent = contentContainer
            AddToRegistry(iconLabel, "ImageColor3", "Text")
            iconGap = ICON_SIZE + 10
        end

        local titleLabel = nil
        if hasTitle then
            titleLabel = Instance.new("TextLabel")
            titleLabel.Size = UDim2.new(1, -(HEADER_LEFT * 2 + iconGap + ARROW_W), 0, TITLE_H)
            titleLabel.Position = UDim2.new(0, HEADER_LEFT + iconGap, 0, TITLE_TOP)
            titleLabel.BackgroundTransparency = 1
            titleLabel.Font = Enum.Font.GothamBold
            titleLabel.Text = sectionTitle; titleLabel.TextSize = TITLE_SIZE
            titleLabel.TextXAlignment = Enum.TextXAlignment.Left
            titleLabel.TextYAlignment = Enum.TextYAlignment.Center
            titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
            titleLabel.TextColor3 = CurrentTheme.Accent
            titleLabel.Parent = contentContainer
            AddToRegistry(titleLabel, "TextColor3", "Accent")
        end

        local subtitleLabel = nil
        if hasSubtitle then
            subtitleLabel = Instance.new("TextLabel")
            subtitleLabel.Size = UDim2.new(1, -(HEADER_LEFT * 2 + iconGap + ARROW_W), 0, SUB_H)
            subtitleLabel.Position = UDim2.new(0, HEADER_LEFT + iconGap, 0, SUB_TOP)
            subtitleLabel.BackgroundTransparency = 1
            subtitleLabel.Font = Enum.Font.Gotham
            subtitleLabel.Text = sectionSubtitle; subtitleLabel.TextSize = SUB_SIZE
            subtitleLabel.TextTransparency = 0.4
            subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
            subtitleLabel.TextYAlignment = Enum.TextYAlignment.Center
            subtitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
            subtitleLabel.Parent = contentContainer
            AddToRegistry(subtitleLabel, "TextColor3", "SubText")
            TextGradient:Skip(subtitleLabel)
        end

        local collapseArrow = nil
        if collapsible then
            collapseArrow = Instance.new("ImageLabel")
            collapseArrow.Size = UDim2.new(0, 18, 0, 18)
            collapseArrow.AnchorPoint = Vector2.new(1, 0.5)
            collapseArrow.Position = UDim2.new(1, -10, 0, ARROW_TOP + 9)
            collapseArrow.BackgroundTransparency = 1
            collapseArrow.Image = "rbxassetid://122444883127455"
            collapseArrow.ImageColor3 = CurrentTheme.Text
            collapseArrow.ImageTransparency = 0.35
            collapseArrow.ScaleType = Enum.ScaleType.Fit
            collapseArrow.Rotation = collapsed and 180 or 0
            collapseArrow.Parent = contentContainer
            AddToRegistry(collapseArrow, "ImageColor3", "Text")
        end

        local contentHolder = Instance.new("Frame")
        contentHolder.Size = UDim2.new(1, -13, 0, 0)
        contentHolder.Position = UDim2.new(0, 8, 0, CONTENT_TOP)
        contentHolder.AnchorPoint = Vector2.new(0, 0)
        contentHolder.BackgroundTransparency = 1
        contentHolder.AutomaticSize = Enum.AutomaticSize.None
        contentHolder.ClipsDescendants = false
        contentHolder.Parent = contentContainer
        local contentLayout = Instance.new("UIListLayout")
        contentLayout.Padding = UDim.new(0, 0)
        contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
        contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        contentLayout.Parent = contentHolder

        local bottomPadding = Instance.new("Frame")
        bottomPadding.Size = UDim2.new(1, 0, 0, 4)
        bottomPadding.BackgroundTransparency = 1
        bottomPadding.LayoutOrder = 9999
        bottomPadding.Parent = contentHolder

        contentContainer.Visible = true; contentHolder.Visible = true

        local lockFrame, lockLabel = createLockOverlay(sectionFrame, lockedText)
        lockFrame.Size = UDim2.new(1, -5, 1, 0)
        lockFrame.Position = UDim2.new(0, 0, 0, 0)
        lockFrame.AnchorPoint = Vector2.new(0, 0)
        local _lockCorner = lockFrame:FindFirstChildOfClass("UICorner")
        if _lockCorner and contentCorner then
            _lockCorner.CornerRadius = contentCorner.CornerRadius
        end
        lockFrame.ZIndex = 200; lockFrame.Visible = locked

        local collapsedState = collapsed
        local function getContentHeight() return contentLayout.AbsoluteContentSize.Y or 0 end
        local function getTargetHeight()
            if collapsedState then return COLLAPSED_H end
            return getContentHeight() + CONTENT_TOP + 4
        end
        local function updateHeight(instant)
            local targetH = getTargetHeight()
            if instant then
                contentContainer.Size = UDim2.new(1, -5, 0, targetH)
                sectionFrame.Size = UDim2.new(1, -5, 0, targetH)
            else
                TweenService:Create(contentContainer, MIUI_TWEEN, {Size = UDim2.new(1, -5, 0, targetH)}):Play()
                TweenService:Create(sectionFrame, MIUI_TWEEN, {Size = UDim2.new(1, -5, 0, targetH)}):Play()
            end
        end
        Lifecycle.Track(contentLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            if not collapsedState then updateHeight(false) end
        end))
        Lifecycle.Track(contentHolder.ChildAdded:Connect(function()
            task.wait(0.05)
            if not collapsedState then updateHeight(false) end
        end))
        Lifecycle.Track(contentHolder.ChildRemoved:Connect(function()
            task.wait(0.05)
            if not collapsedState then updateHeight(false) end
        end))
        if collapsedState then contentHolder.Visible = false end
        defer(function() updateHeight(true) end)

        local function setCollapsed(state, instant)
            if not collapsible then return end
            state = state == true
            if collapsedState == state then return end
            collapsedState = state
            if collapseArrow then
                TweenService:Create(collapseArrow, MIUI_TWEEN, { Rotation = state and 180 or 0 }):Play()
            end
            contentHolder.Visible = not state
            updateHeight(instant)
        end

        if collapsible then
            local headBtn = Instance.new("TextButton")
            headBtn.Size = UDim2.new(1, 0, 0, HEADER_H)
            headBtn.Position = UDim2.new(0, 0, 0, 0)
            headBtn.BackgroundTransparency = 1
            headBtn.Text = ""; headBtn.ZIndex = 5
            headBtn.AutoButtonColor = false
            headBtn.Parent = contentContainer
            Lifecycle.Track(headBtn.MouseButton1Click:Connect(function()
                if locked then return end
                setCollapsed(not collapsedState, false)
            end))
        end

        local tabBuilders = {}
        if hasTabs then
            local tabBar = Instance.new("Frame")
            tabBar.Name = "SectionTabBar"
            tabBar.Size = UDim2.new(1, 0, 0, 28)
            tabBar.BackgroundTransparency = 1
            tabBar.Parent = contentHolder
            local tabBarLayout = Instance.new("UIListLayout")
            tabBarLayout.FillDirection = Enum.FillDirection.Horizontal
            tabBarLayout.VerticalAlignment = Enum.VerticalAlignment.Center
            tabBarLayout.SortOrder = Enum.SortOrder.LayoutOrder
            tabBarLayout.Padding = UDim.new(0, 5)
            tabBarLayout.Parent = tabBar

            local tabSpacer = Instance.new("Frame")
            tabSpacer.Name = "TabSpacer"
            tabSpacer.Size = UDim2.new(1, 0, 0, 5)
            tabSpacer.BackgroundTransparency = 1
            tabSpacer.Parent = contentHolder

            local tabContentWrap = Instance.new("Frame")
            tabContentWrap.Name = "SectionTabContentWrap"
            tabContentWrap.Size = UDim2.new(1, 0, 0, 0)
            tabContentWrap.BackgroundTransparency = 1
            tabContentWrap.Parent = contentHolder

            local tabDataMap = {}
            local activeTabKey = nil
            local tabCount = #tabEntries
            local widthScale = 1 / math.max(tabCount, 1)

            local function refreshTabWrapHeight()
                if activeTabKey and tabDataMap[activeTabKey] then
                    local h = tabDataMap[activeTabKey].layout.AbsoluteContentSize.Y
                    tabContentWrap.Size = UDim2.new(1, 0, 0, h)
                end
            end

            local function switchTab(key)
                if activeTabKey == key then return end
                activeTabKey = key
                for k, data in pairs(tabDataMap) do
                    local active = (k == key)
                    data.frame.Visible = active
                    Tween(data.btn, {
                        BackgroundTransparency = active and 0.150 or 1,
                        BackgroundColor3 = CurrentTheme.Top,
                    }, 0.18)
                    Tween(data.stroke, {
                        Transparency = active and 0.650 or 1,
                    }, 0.18)
                    if data.icon then
                        Tween(data.icon, {
                            ImageColor3 = active and CurrentTheme.Accent or Color3.fromRGB(223, 223, 223),
                            ImageTransparency = active and 0 or 0.5,
                        }, 0.18)
                    end
                    if data.label then
                        Tween(data.label, {
                            TextColor3 = Color3.fromRGB(255, 255, 255),
                            TextTransparency = active and 0 or 0.5,
                        }, 0.18)
                    end
                end
                refreshTabWrapHeight()
            end

            for _, entry in ipairs(tabEntries) do
                local key            = tostring(entry.Key)
                local tabName        = entry.Name or key
                local tabIcon        = entry.Icon
                local tabLocked     = entry.Locked == true
                local tabLockedText = entry.TextLocked
                                   or entry.LockMessage
                                   or "已锁定"

                local btn = Instance.new("TextButton")
                btn.Name = "SectionTab_"..key
                btn.BackgroundColor3 = CurrentTheme.Top
                btn.BackgroundTransparency = 1
                btn.Text = ""
                btn.AutoButtonColor = false
                btn.Size = UDim2.new(widthScale, -4, 1, 0)
                btn.Parent = tabBar
                Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

                local btnStroke = Instance.new("UIStroke")
                btnStroke.Thickness = 1
                btnStroke.Transparency = 1
                btnStroke.Color = CurrentTheme.Stroke
                btnStroke.Parent = btn
                table.insert(ThemeListeners, function() btnStroke.Color = CurrentTheme.Stroke end)

                local iconLabel = nil
                if tabIcon and tostring(tabIcon) ~= "" then
                    iconLabel = Instance.new("ImageLabel")
                    iconLabel.AnchorPoint = Vector2.new(0, 0.5)
                    iconLabel.Position = UDim2.new(0, 7, 0.5, 0)
                    iconLabel.Size = UDim2.new(0, 18, 0, 18)
                    iconLabel.BackgroundTransparency = 1
                    iconLabel.ImageColor3 = Color3.fromRGB(223, 223, 223)
                    iconLabel.ImageTransparency = 0.5
                    iconLabel.ScaleType = Enum.ScaleType.Fit
                    if tonumber(tabIcon) then
                        iconLabel.Image = "rbxassetid://"..tostring(tabIcon)
                    else
                        iconLabel.Image = tostring(tabIcon)
                    end

                    local uiScale = Instance.new("UIScale")
                    uiScale.Name = "ModernIconScale"
                    uiScale.Scale = 0.82
                    uiScale.Parent = iconLabel

                    iconLabel.Parent = btn
                end

                local textLbl = Instance.new("TextLabel")
                textLbl.Name = "TabText"
                textLbl.AnchorPoint = Vector2.new(0, 0.5)
                textLbl.Position = UDim2.new(0, 29, 0.5, 0)
                textLbl.Size = UDim2.new(1, -34, 0, 15)
                textLbl.BackgroundTransparency = 1
                textLbl.Font = Enum.Font.GothamMedium
                textLbl.Text = tabName
                textLbl.TextSize = 11
                textLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
                textLbl.TextTransparency = 0.5
                textLbl.TextXAlignment = Enum.TextXAlignment.Left
                textLbl.TextTruncate = Enum.TextTruncate.AtEnd
                textLbl.Parent = btn

                if tabLocked then
                    local tabLockFrame, tabLockLabel = createLockOverlay(btn, tabLockedText)
                    tabLockFrame.Visible = true
                    tabLockFrame.ZIndex = 5
                    if tabLockLabel then
                        tabLockLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
                    end
                end

                local tabFrame = Instance.new("Frame")
                tabFrame.Name = "TabContent_"..key
                tabFrame.Size = UDim2.new(1, 0, 0, 0)
                tabFrame.AutomaticSize = Enum.AutomaticSize.Y
                tabFrame.BackgroundTransparency = 1
                tabFrame.Visible = false
                tabFrame.Parent = tabContentWrap
                local tabLayout = Instance.new("UIListLayout")
                tabLayout.Padding = UDim.new(0, 0)
                tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
                tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
                tabLayout.Parent = tabFrame

                tabDataMap[key] = {
                    frame = tabFrame, layout = tabLayout,
                    btn = btn, stroke = btnStroke,
                    icon = iconLabel, label = textLbl,
                    locked = tabLocked,
                }

                local subBuilder = createSectionBuilder(tabFrame, tabFrame, elementWidth, windowCount, win)
                tabBuilders[key] = setmetatable({}, {
                    __index = function(_, k)
                        local fn = subBuilder[k]
                        if k == "Section" then
                            return function(self, cfg) return fn(subBuilder, cfg) end
                        end
                        if type(fn) == "function" then
                            return function(self, cfg)
                                cfg = cfg or {}
                                if type(cfg) == "table" and cfg.Parent == nil then
                                    cfg.Parent = tabFrame
                                end
                                return fn(subBuilder, cfg)
                            end
                        end
                        return fn
                    end
                })

                Lifecycle.Track(btn.MouseButton1Click:Connect(function()
                    if locked or tabLocked then return end
                    switchTab(key)
                end))

                Lifecycle.Track(tabLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
                    if activeTabKey == key then refreshTabWrapHeight() end
                end))
            end

            if tabEntries[1] then
                local firstKey = tostring(tabEntries[1].Key)
                local firstData = tabDataMap[firstKey]
                if firstData and not firstData.locked then
                    activeTabKey = nil
                    switchTab(firstKey)
                else
                    for _, entry in ipairs(tabEntries) do
                        local k = tostring(entry.Key)
                        local d = tabDataMap[k]
                        if d and not d.locked then
                            activeTabKey = nil
                            switchTab(k)
                            break
                        end
                    end
                end
            end
        end

        local sectionObj = {}
        for methodName, methodFn in pairs(child) do
            sectionObj[methodName] = function(_, cfg)
                cfg = cfg or {}
                cfg.Parent = contentHolder
                return methodFn(_, cfg)
            end
        end
        sectionObj.SetVisible = function(_, vis) sectionFrame.Visible = vis end
        sectionObj.SetTitle = function(_, text)
            if titleLabel then titleLabel.Text = text or ""; titleLabel.Visible = (text ~= nil and text ~= "") end
        end
        sectionObj.SetSubtitle = function(_, text)
            if subtitleLabel then subtitleLabel.Text = text or ""; subtitleLabel.Visible = (text ~= nil and text ~= "") end
        end
        sectionObj.SetCollapsed = function(_, state) setCollapsed(state, false); return sectionObj end
        sectionObj.ToggleCollapsed = function(_) setCollapsed(not collapsedState, false); return sectionObj end
        sectionObj.GetCollapsed = function(_) return collapsedState end
        sectionObj.SetCollapsible = function(_, state) collapsible = state == true; return sectionObj end
        sectionObj.IsCollapsible = function(_) return collapsible end
        sectionObj.SetLocked = function(_, state) locked = state == true; lockFrame.Visible = locked; return sectionObj end
        sectionObj.SetTextLocked = function(_, text) lockedText = text or "已锁定"; lockLabel.Text = lockedText; return sectionObj end
        sectionObj.SetMessage = function(_, text) lockedText = text or "已锁定"; lockLabel.Text = lockedText; return sectionObj end
        sectionObj.GetLocked = function(_) return locked end
        sectionObj.Lock = function(_, text)
            if text then lockedText = text; lockLabel.Text = lockedText end
            locked = true; lockFrame.Visible = true
            return sectionObj
        end
        sectionObj.Unlock = function(_) locked = false; lockFrame.Visible = false; return sectionObj end

        if hasTabs then
            return setmetatable({}, {
                __index = function(_, key)
                    if sectionObj[key] ~= nil then
                        return sectionObj[key]
                    end
                    if tabBuilders[key] ~= nil then
                        return tabBuilders[key]
                    end
                    return nil
                end
            })
        end

        return sectionObj
    end

    functions.Section = createSection
    return functions
end

local function BuildColorPresetDropdown(scroll, page, mainFrame, gradient)
    local rgb = Color3.fromRGB
    local PALETTES = {
        {
            Name = "默认",
            Accent = rgb(78, 132, 255), Background = rgb(6, 6, 9), BackgroundAlt = rgb(36, 38, 46),
            Surface = rgb(12, 12, 16), Elevated = rgb(24, 25, 32), Hover = rgb(33, 34, 43),
            Stroke = rgb(88, 92, 110), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
        {
            Name = "白黑",
            Accent = rgb(222, 222, 228), Background = rgb(5, 5, 6), BackgroundAlt = rgb(48, 48, 52),
            Surface = rgb(11, 11, 12), Elevated = rgb(24, 24, 27), Hover = rgb(34, 34, 38),
            Stroke = rgb(92, 92, 100), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
        {
            Name = "紫色",
            Accent = rgb(146, 112, 255), Background = rgb(8, 7, 14), BackgroundAlt = rgb(34, 26, 58),
            Surface = rgb(14, 12, 24), Elevated = rgb(27, 23, 44), Hover = rgb(37, 32, 58),
            Stroke = rgb(96, 84, 140), Text = rgb(236, 232, 248), SubText = rgb(160, 152, 186),
        },
        {
            Name = "青色",
            Accent = rgb(38, 192, 232), Background = rgb(4, 8, 11), BackgroundAlt = rgb(16, 36, 48),
            Surface = rgb(9, 15, 20), Elevated = rgb(19, 30, 39), Hover = rgb(26, 40, 52),
            Stroke = rgb(70, 104, 124), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
        {
            Name = "翡翠绿",
            Accent = rgb(62, 204, 134), Background = rgb(5, 9, 8), BackgroundAlt = rgb(18, 40, 31),
            Surface = rgb(9, 15, 13), Elevated = rgb(19, 30, 26), Hover = rgb(26, 40, 35),
            Stroke = rgb(70, 112, 96), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
        {
            Name = "橙色",
            Accent = rgb(246, 172, 52), Background = rgb(10, 8, 5), BackgroundAlt = rgb(42, 31, 16),
            Surface = rgb(16, 13, 9), Elevated = rgb(31, 26, 19), Hover = rgb(42, 35, 25),
            Stroke = rgb(118, 98, 66), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
        {
            Name = "红色",
            Accent = rgb(232, 62, 82), Background = rgb(10, 6, 7), BackgroundAlt = rgb(44, 18, 23),
            Surface = rgb(16, 10, 12), Elevated = rgb(32, 20, 24), Hover = rgb(44, 28, 33),
            Stroke = rgb(122, 72, 82), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
        {
            Name = "猛男高富帅",
            Accent = rgb(242, 112, 172), Background = rgb(10, 6, 9), BackgroundAlt = rgb(44, 20, 36),
            Surface = rgb(16, 10, 15), Elevated = rgb(32, 20, 30), Hover = rgb(44, 28, 41),
            Stroke = rgb(122, 76, 108), Text = rgb(232, 233, 240), SubText = rgb(152, 154, 168),
        },
    }

    local ROW_H, PAD = 30, 4
    local MENU_W = 190

    local Tile = Instance.new("Frame")
    Tile.Size = UDim2.new(1, -24, 0, 42)
    Tile.Position = UDim2.new(0, 12, 0, 174)
    Tile.BackgroundTransparency = 1
    Tile.BorderSizePixel = 0
    Tile.ZIndex = 103
    Tile.Parent = scroll

    local Line = Instance.new("Frame")
    Line.Size = UDim2.new(1, -20, 0, 1)
    Line.Position = UDim2.new(0, 10, 1, -1)
    Line.BackgroundColor3 = CurrentTheme.Stroke
    Line.BackgroundTransparency = 0.65
    Line.BorderSizePixel = 0
    Line.ZIndex = 103
    Line.Parent = Tile
    AddToRegistry(Line, "BackgroundColor3", "Stroke")

    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(1, -130, 0, 18)
    Label.Position = UDim2.new(0, 15, 0.5, -9)
    Label.BackgroundTransparency = 1
    Label.Font = Enum.Font.GothamMedium
    Label.Text = "颜色预设"
    Label.TextSize = 13
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.TextTruncate = Enum.TextTruncate.AtEnd
    Label.TextColor3 = CurrentTheme.Text
    Label.ZIndex = 103
    Label.Parent = Tile
    AddToRegistry(Label, "TextColor3", "Text")

    local Btn = Instance.new("TextButton")
    Btn.Size = UDim2.new(0, 100, 0, 26)
    Btn.Position = UDim2.new(1, -15, 0.5, 0)
    Btn.AnchorPoint = Vector2.new(1, 0.5)
    Btn.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
    Btn.Text = ""
    Btn.AutoButtonColor = false
    Btn.ZIndex = 103
    Btn.Parent = Tile
    Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 5)

    local BtnStroke = Instance.new("UIStroke")
    BtnStroke.Thickness = 1
    BtnStroke.Transparency = 0.65
    BtnStroke.Color = CurrentTheme.Stroke
    BtnStroke.Parent = Btn
    table.insert(ThemeListeners, function() BtnStroke.Color = CurrentTheme.Stroke end)

    local ValueLbl = Instance.new("TextLabel")
    ValueLbl.Size = UDim2.new(1, -22, 1, 0)
    ValueLbl.BackgroundTransparency = 1
    ValueLbl.Font = Enum.Font.GothamBold
    ValueLbl.TextSize = 12
    ValueLbl.TextXAlignment = Enum.TextXAlignment.Left
    ValueLbl.Position = UDim2.new(0, 8, 0, 0)
    ValueLbl.TextColor3 = CurrentTheme.Text
    ValueLbl.ZIndex = 104
    ValueLbl.Parent = Btn
    AddToRegistry(ValueLbl, "TextColor3", "Text")
    TextGradient:Skip(ValueLbl)

    local Chevron = Instance.new("ImageLabel")
    Chevron.Size = UDim2.new(0, 14, 0, 14)
    Chevron.Position = UDim2.new(1, -18, 0.5, -7)
    Chevron.BackgroundTransparency = 1
    Chevron.Image = "rbxassetid://18865373378"
    Chevron.ImageColor3 = CurrentTheme.Accent
    Chevron.ZIndex = 105
    Chevron.Parent = Btn
    AddToRegistry(Chevron, "ImageColor3", "Accent")

    local Menu = Instance.new("Frame")
    Menu.Size = UDim2.new(0, MENU_W, 0, #PALETTES * ROW_H + PAD * 2)
    Menu.BackgroundColor3 = CurrentTheme.Main
    Menu.BackgroundTransparency = 0.02
    Menu.BorderSizePixel = 0
    Menu.ClipsDescendants = true
    Menu.Visible = false
    Menu.ZIndex = 220
    Menu.Parent = page

    local MenuCorner = Instance.new("UICorner", Menu)
    MenuCorner.CornerRadius = UDim.new(0, 8)

    local MenuStroke = Instance.new("UIStroke", Menu)
    MenuStroke.Thickness = 1
    MenuStroke.Transparency = 0.35
    MenuStroke.Color = CurrentTheme.Stroke
    table.insert(ThemeListeners, function()
        Menu.BackgroundColor3 = CurrentTheme.Main
        MenuStroke.Color = CurrentTheme.Stroke
    end)

    local Layout = Instance.new("UIListLayout")
    Layout.Padding = UDim.new(0, 0)
    Layout.SortOrder = Enum.SortOrder.LayoutOrder
    Layout.Parent = Menu

    local Padding = Instance.new("UIPadding")
    Padding.PaddingTop = UDim.new(0, PAD)
    Padding.PaddingBottom = UDim.new(0, PAD)
    Padding.PaddingLeft = UDim.new(0, PAD)
    Padding.PaddingRight = UDim.new(0, PAD)
    Padding.Parent = Menu

    local Swatches = {}
    local Selected = PALETTES[1].Name

    local function ApplyPalette(p)
        Selected = p.Name
        ValueLbl.Text = p.Name

        CurrentTheme.Accent   = p.Accent
        CurrentTheme.Main     = p.Surface
        CurrentTheme.Top      = p.BackgroundAlt
        CurrentTheme.Text     = p.Text
        CurrentTheme.SubText  = p.SubText
        CurrentTheme.Stroke   = p.Stroke
        CurrentTheme.Element  = p.Elevated
        CurrentTheme.Hover    = p.Hover

        for _, entry in ipairs(Registry) do
            local val = CurrentTheme[entry.Type]
            if val and typeof(val) == "Color3" and entry.Object then
                Tween(entry.Object, { [entry.Property] = val }, 0.25)
            end
        end

        if gradient then
            gradient.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, p.BackgroundAlt),
                ColorSequenceKeypoint.new(0.55, p.Background),
                ColorSequenceKeypoint.new(1, p.Background),
            })
        end
        if mainFrame then
            mainFrame.BackgroundColor3 = Color3.new(1, 1, 1)
        end

        pcall(function()
            for i = 1, #ThemeListeners do ThemeListeners[i]() end
        end)
        TextGradient:RefreshAll()

        for _, sw in ipairs(Swatches) do
            sw.Check.Visible = sw.Name == p.Name
        end
    end

    for index, p in ipairs(PALETTES) do
        local Row = Instance.new("TextButton")
        Row.Size = UDim2.new(1, 0, 0, ROW_H)
        Row.BackgroundTransparency = 0.6
        Row.BackgroundColor3 = CurrentTheme.Main
        Row.Text = ""
        Row.AutoButtonColor = false
        Row.LayoutOrder = index
        Row.ZIndex = 221
        Row.Parent = Menu
        Instance.new("UICorner", Row).CornerRadius = UDim.new(0, 5)

        local Swatch = Instance.new("Frame")
        Swatch.Size = UDim2.new(0, 12, 0, 12)
        Swatch.Position = UDim2.new(0, 10, 0.5, -6)
        Swatch.BackgroundColor3 = p.Accent
        Swatch.BorderSizePixel = 0
        Swatch.ZIndex = 222
        Swatch.Parent = Row
        Instance.new("UICorner", Swatch).CornerRadius = UDim.new(0, 3)

        local NameLbl = Instance.new("TextLabel")
        NameLbl.Size = UDim2.new(1, -50, 1, 0)
        NameLbl.Position = UDim2.new(0, 30, 0, 0)
        NameLbl.BackgroundTransparency = 1
        NameLbl.Font = Enum.Font.GothamMedium
        NameLbl.Text = p.Name
        NameLbl.TextSize = 12
        NameLbl.TextXAlignment = Enum.TextXAlignment.Left
        NameLbl.TextColor3 = CurrentTheme.Text
        NameLbl.ZIndex = 222
        NameLbl.Parent = Row
        AddToRegistry(NameLbl, "TextColor3", "Text")
        TextGradient:Skip(NameLbl)

        local Check = Instance.new("ImageLabel")
        Check.Size = UDim2.new(0, 12, 0, 12)
        Check.Position = UDim2.new(1, -20, 0.5, -6)
        Check.BackgroundTransparency = 1
        Check.Image = "rbxassetid://18865373378"
        Check.ImageColor3 = p.Accent
        Check.Visible = false
        Check.ZIndex = 222
        Check.Parent = Row

        Swatches[#Swatches + 1] = { Name = p.Name, Check = Check }

        Lifecycle.Track(Row.MouseEnter:Connect(function() Tween(Row, { BackgroundTransparency = 0.2 }, 0.12) end))
        Lifecycle.Track(Row.MouseLeave:Connect(function() Tween(Row, { BackgroundTransparency = 0.6 }, 0.12) end))
        Lifecycle.Track(Row.MouseButton1Click:Connect(function()
            ApplyPalette(p)
            Menu.Visible = false
            Chevron.Rotation = 0
        end))
    end

    local function PositionMenu()
        local pageAbs = page.AbsolutePosition
        local btnAbs = Btn.AbsolutePosition
        local pageH = page.AbsoluteSize.Y
        local x = btnAbs.X - pageAbs.X - (MENU_W - Btn.AbsoluteSize.X)
        x = math.max(4, math.min(x, page.AbsoluteSize.X - MENU_W - 4))
        local y = btnAbs.Y - pageAbs.Y + Btn.AbsoluteSize.Y + 6
        if y + Menu.AbsoluteSize.Y > pageH - 4 then
            y = btnAbs.Y - pageAbs.Y - Menu.AbsoluteSize.Y - 6
        end
        y = math.max(4, y)
        Menu.Position = UDim2.new(0, x, 0, y)
    end

    Lifecycle.Track(Btn.MouseEnter:Connect(function() Tween(Tile, { BackgroundTransparency = 0.65 }, 0.15) end))
    Lifecycle.Track(Btn.MouseLeave:Connect(function() Tween(Tile, { BackgroundTransparency = 1 }, 0.15) end))
    Lifecycle.Track(Btn.MouseButton1Click:Connect(function()
        if Menu.Visible then
            Menu.Visible = false
            Chevron.Rotation = 0
            return
        end
        PositionMenu()
        Menu.Visible = true
        Chevron.Rotation = 180
    end))

    Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe or not Menu.Visible then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local px, py = input.Position.X, input.Position.Y
        local function inside(obj)
            local ap, sz = obj.AbsolutePosition, obj.AbsoluteSize
            return px >= ap.X and px <= ap.X + sz.X and py >= ap.Y and py <= ap.Y + sz.Y
        end
        if inside(Menu) or inside(Btn) then return end
        Menu.Visible = false
        Chevron.Rotation = 0
    end))

    Selected = PALETTES[1].Name
    ValueLbl.Text = Selected
    for _, sw in ipairs(Swatches) do sw.Check.Visible = (sw.Name == Selected) end
end

local FRAME_STYLE_OPTIONS = {
    "Clean Rounded",
    "Sharp Tactical",
    "Double Frame",
    "Corner Brackets",
    "Tech Segments",
    "Glass Outline",
    "Botanical Garden",
    "Royal Baroque",
    "Off",
}

local FRAME_STYLE_LABELS = {
    ["Clean Rounded"] = "圆润洁净",
    ["Sharp Tactical"] = "锐利战术",
    ["Double Frame"] = "双层边框",
    ["Corner Brackets"] = "边角括线",
    ["Tech Segments"] = "科技分段",
    ["Glass Outline"] = "玻璃描边",
    ["Botanical Garden"] = "坟墓花园",
    ["Royal Baroque"] = "皇家礼炮边框",
    ["Off"] = "关闭",
}

local FRAME_STYLE_ALIASES = {}
for styleKey, styleLabel in pairs(FRAME_STYLE_LABELS) do
    FRAME_STYLE_ALIASES[styleLabel] = styleKey
end

local function FrameStyleLabel(style)
    return FRAME_STYLE_LABELS[style] or tostring(style or "")
end

local FrameStyleState = {
    Value = "Off",          
    Strength = 1,
    Apply = nil,
    ShadowOn = false,   
    ShadowSpec = nil,   
    Outset = 0,         
}

local SHADOW_BASE_THICKNESS = { 6, 5, 4, 3 }

local function MakeShadowSpec(scale, alpha)
    local spec = {}
    for index, thickness in ipairs(SHADOW_BASE_THICKNESS) do
        spec[index] = { Thickness = thickness * (scale or 1), Transparency = alpha or 0.9 }
    end
    return spec
end

local FRAME_DECOR_OUTSET_SCALE = 1.0

local function BorderOutset()
    local spec = FrameStyleState.ShadowSpec
    local maxThickness = 0
    if spec then
        for _, entry in ipairs(spec) do
            local thickness = tonumber(entry.Thickness) or 0
            if thickness > maxThickness then maxThickness = thickness end
        end
    end
    return maxThickness * FRAME_DECOR_OUTSET_SCALE
end

local function RefreshWindowShadow(strokes, visible, instant)
    if not strokes then return end
    local spec = FrameStyleState.ShadowSpec
    for index, stroke in ipairs(strokes) do
        if stroke then
            local entry = spec and spec[index] or nil
            if entry and entry.Thickness then stroke.Thickness = entry.Thickness end
            if entry and entry.Color then stroke.Color = entry.Color end
            local alpha = entry and entry.Transparency or 0.9
            local target = visible and alpha or 1
            if instant then
                stroke.Transparency = target
            else
                Tween(stroke, { Transparency = target }, 0.3)
            end
        end
    end
end

local function BuildFrameStyleSystem(MainFrame, ScreenGui, windowShadowStrokes)
    if not MainFrame or not ScreenGui then return end

    local ShadowStrokes = windowShadowStrokes or {}

    local FS = FrameStyleState
    local BaseRadius = SapphireStyle.Radius or 12
    local FALLBACK_ACCENT = Color3.fromRGB(80, 140, 255)

    local function accentColor()
        return CurrentTheme.Accent or FALLBACK_ACCENT
    end

    local function newGui(className, props)
        local obj = Instance.new(className)
        local parent = nil
        for key, value in pairs(props or {}) do
            if key == "Parent" then parent = value else obj[key] = value end
        end
        if parent then obj.Parent = parent end
        return obj
    end

    local function corner(obj, radius)
        local uiCorner = Instance.new("UICorner")
        uiCorner.CornerRadius = UDim.new(0, radius)
        uiCorner.Parent = obj
        return uiCorner
    end

    local function setRadius(obj, radius)
        if not obj then return end
        local uiCorner = obj:FindFirstChildOfClass("UICorner")
        if uiCorner then uiCorner.CornerRadius = UDim.new(0, radius) end
    end

    local Root = newGui("Frame", {
        Name = "FengFrameStyleRoot",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = false,
        Active = false,
        Visible = true,
        ZIndex = 900,
        Parent = ScreenGui,
    })

    local MainScale = MainFrame:FindFirstChild("FitScale")
    local RootScale = newGui("UIScale", { Parent = Root, Scale = 1 })

    local function newAccentStroke(thickness, transparency)
        local stroke = Instance.new("UIStroke")
        stroke.Color = accentColor()
        stroke.Thickness = thickness
        stroke.Transparency = transparency
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = MainFrame
        return stroke
    end
    local glowSharp = newAccentStroke(1, 1)
    local glowMid = newAccentStroke(1, 1)
    local glowOuter = newAccentStroke(1, 1)
    local mainStroke = newAccentStroke(1, 0.30)

    local segments = {}
    local function makeSegment(name)
        local segment = newGui("Frame", {
            Parent = Root,
            Name = name,
            BackgroundColor3 = accentColor(),
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            Visible = false,
            Active = false,
            ZIndex = 902,
        })
        corner(segment, 3)
        segments[name] = segment
        return segment
    end
    for _, name in ipairs({
        "TopLeftHorizontal", "TopLeftVertical",
        "TopRightHorizontal", "TopRightVertical",
        "BottomLeftHorizontal", "BottomLeftVertical",
        "BottomRightHorizontal", "BottomRightVertical",
        "TopCenter", "BottomCenter", "LeftCenter", "RightCenter",
    }) do
        makeSegment(name)
    end

    local cornerArcs = {}
    for _, def in ipairs({
        { Name = "TopLeft", Anchor = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), SignX = 0, SignY = 0 },
        { Name = "TopRight", Anchor = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), SignX = -1, SignY = 0 },
        { Name = "BottomLeft", Anchor = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), SignX = 0, SignY = -1 },
        { Name = "BottomRight", Anchor = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), SignX = -1, SignY = -1 },
    }) do
        local clip = newGui("Frame", {
            Parent = Root,
            Name = "FengArcClip" .. def.Name,
            AnchorPoint = def.Anchor,
            Position = def.Position,
            Size = UDim2.new(0, 12, 0, 12),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Visible = false,
            Active = false,
            ZIndex = 900,
        })
        local ring = newGui("Frame", {
            Parent = clip,
            Name = "Ring",
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(0, 24, 0, 24),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Visible = true,
            Active = false,
            ZIndex = 900,
        })
        local ringCorner = newGui("UICorner", { Parent = ring, CornerRadius = UDim.new(0, 12) })
        local ringStroke = newGui("UIStroke", {
            Parent = ring,
            Color = accentColor(),
            Thickness = 3,
            Transparency = 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        cornerArcs[def.Name] = {
            Clip = clip,
            Ring = ring,
            Corner = ringCorner,
            Stroke = ringStroke,
            SignX = def.SignX,
            SignY = def.SignY,
        }
    end

    local innerFrame = newGui("Frame", {
        Parent = Root,
        Name = "FengInnerFrame",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, -12, 1, -12),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        Active = false,
        ZIndex = 901,
    })
    local innerCorner = corner(innerFrame, 14)
    local innerStroke = newGui("UIStroke", {
        Parent = innerFrame,
        Color = accentColor(),
        Thickness = 1,
        Transparency = 0.40,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })

    local ornament = {
        Assets = {},

        Ids = {
            ["Botanical Garden"] = 74175820853754,
            ["Royal Baroque"] = 79280254837043,
        },
    }

    local function resolveFrameAsset(style)
        local cached = ornament.Assets[style]
        if cached ~= nil then
            return cached or nil
        end
        local id = ornament.Ids[style]
        if not id then
            ornament.Assets[style] = false
            return nil
        end
        local asset = "rbxassetid://" .. tostring(id)
        ornament.Assets[style] = asset
        return asset
    end

    local ornamentGlow = newGui("ImageLabel", {
        Parent = Root,
        Name = "FengOrnamentFrameGlow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 28, 1, 28),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Image = "",
        ImageColor3 = accentColor(),
        ImageTransparency = 0.78,
        ScaleType = Enum.ScaleType.Stretch,
        Visible = false,
        Active = false,
        ZIndex = 900,
    })
    local ornamentMain = newGui("ImageLabel", {
        Parent = Root,
        Name = "FengOrnamentFrameMain",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 12, 1, 12),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Image = "",
        ImageColor3 = accentColor(),
        ImageTransparency = 0.02,
        ScaleType = Enum.ScaleType.Stretch,
        Visible = false,
        Active = false,
        ZIndex = 905,
    })

    local function hideSegments()
        for _, segment in pairs(segments) do
            segment.Visible = false
        end
        for _, arc in pairs(cornerArcs) do
            arc.Clip.Visible = false
        end
    end

    local function placeSegment(name, position, size, anchorPoint, color, transparency)
        local segment = segments[name]
        if not segment then return end
        segment.AnchorPoint = anchorPoint or Vector2.zero
        segment.Position = position
        segment.Size = size
        segment.BackgroundColor3 = color
        segment.BackgroundTransparency = transparency or 0
        segment.Visible = true
    end

    local allowedStyles = {}
    for _, name in ipairs(FRAME_STYLE_OPTIONS) do
        allowedStyles[name] = true
    end
    local legacyMap = {
        ["Neon Pulse"] = "Clean Rounded",
        ["Soft Breathing"] = "Glass Outline",
        ["Soft Glow"] = "Glass Outline",
        ["Comet Sweep"] = "Tech Segments",
        ["Rainbow Pulse"] = "Tech Segments",
        ["Electric Flicker"] = "Corner Brackets",
        ["Static"] = "Double Frame",
        ["Quantum Dots"] = "Clean Rounded",
        ["Neon Flow"] = "Clean Rounded",
        ["Star Drift"] = "Clean Rounded",
    }

    local function normalizeStyle(value)
        if type(value) == "table" then value = value[1] end
        value = tostring(value or "Off")
        value = FRAME_STYLE_ALIASES[value] or legacyMap[value] or value
        if allowedStyles[value] then return value end
        return "Off"
    end

    local function configureCornerArcs(color, transparency, thickness, radius)
        for _, arc in pairs(cornerArcs) do
            local arcRadius = math.max(1, radius)
            arc.Clip.Size = UDim2.new(0, arcRadius, 0, arcRadius)
            arc.Ring.Size = UDim2.new(0, arcRadius * 2, 0, arcRadius * 2)
            arc.Ring.Position = UDim2.new(0, arc.SignX * arcRadius, 0, arc.SignY * arcRadius)
            arc.Corner.CornerRadius = UDim.new(0, arcRadius)
            arc.Stroke.Color = color
            arc.Stroke.Thickness = thickness or 3
            arc.Stroke.Transparency = transparency or 0
            arc.Clip.Visible = true
        end
    end

    local function configureCornerBrackets(color, horizontalLength, verticalLength, thickness, transparency, radius)
        local thicknessValue = thickness or 3
        local outset = BorderOutset()
        local arc = math.max(0, radius or 0) + outset

        local outward = -thicknessValue * 0.5
        local inward = thicknessValue * 0.5
        local h = UDim2.new(0, horizontalLength, 0, thicknessValue)
        local v = UDim2.new(0, thicknessValue, 0, verticalLength)
        placeSegment("TopLeftHorizontal", UDim2.new(0, arc, 0, outward), h, Vector2.new(0, 0), color, transparency)
        placeSegment("TopLeftVertical", UDim2.new(0, outward, 0, arc), v, Vector2.new(0, 0), color, transparency)
        placeSegment("TopRightHorizontal", UDim2.new(1, -arc, 0, outward), h, Vector2.new(1, 0), color, transparency)
        placeSegment("TopRightVertical", UDim2.new(1, inward, 0, arc), v, Vector2.new(1, 0), color, transparency)
        placeSegment("BottomLeftHorizontal", UDim2.new(0, arc, 1, inward), h, Vector2.new(0, 1), color, transparency)
        placeSegment("BottomLeftVertical", UDim2.new(0, outward, 1, -arc), v, Vector2.new(0, 1), color, transparency)
        placeSegment("BottomRightHorizontal", UDim2.new(1, -arc, 1, inward), h, Vector2.new(1, 1), color, transparency)
        placeSegment("BottomRightVertical", UDim2.new(1, inward, 1, -arc), v, Vector2.new(1, 1), color, transparency)
        configureCornerArcs(color, transparency, thicknessValue, arc)
    end

    local function applyStyle(requestedStyle)
        local style = normalizeStyle(requestedStyle)
        local accent = accentColor()
        local strength = math.clamp(tonumber(FS.Strength) or 1, 0.65, 1.60)
        local bright = accent:Lerp(Color3.fromRGB(255, 255, 255), 0.30)

        FS.Value = style
        hideSegments()
        innerFrame.Visible = false
        ornamentMain.Visible = false
        ornamentGlow.Visible = false
        ornamentMain.Image = ""
        ornamentGlow.Image = ""

        glowSharp.Color = accent
        glowMid.Color = accent
        glowOuter.Color = accent
        mainStroke.Color = accent
        innerStroke.Color = bright

        glowSharp.Thickness = 1
        glowMid.Thickness = 1
        glowOuter.Thickness = 1
        glowSharp.Transparency = 1
        glowMid.Transparency = 1
        glowOuter.Transparency = 1
        mainStroke.Thickness = 1
        mainStroke.Transparency = 0.30

        local radius = BaseRadius
        local innerInset = 6
        local innerRadius = math.max(2, radius - 4)
        FS.ShadowSpec = MakeShadowSpec(1, 0.9)

        if style == "Botanical Garden" then
            radius = 22
            FS.ShadowSpec = MakeShadowSpec(1.25, 0.50)
            innerInset = 8
            innerRadius = math.max(2, radius - innerInset)
            mainStroke.Thickness = 0.9 * strength
            mainStroke.Transparency = 0.48
            local asset = resolveFrameAsset(style)
            if asset then
                ornamentMain.Image = asset
                ornamentGlow.Image = asset
                ornamentMain.ImageColor3 = accent
                ornamentGlow.ImageColor3 = bright
                ornamentMain.ImageTransparency = math.clamp(0.10 - (strength - 1) * 0.07, 0.01, 0.18)
                ornamentGlow.ImageTransparency = math.clamp(0.84 - (strength - 1) * 0.08, 0.68, 0.90)
                ornamentMain.Size = UDim2.new(1, 74 * strength, 1, 48 * strength)
                ornamentGlow.Size = UDim2.new(1, 86 * strength, 1, 60 * strength)
                ornamentMain.Visible = true
                ornamentGlow.Visible = true
            else
                configureCornerBrackets(accent, 112, 72, math.max(3, 4 * strength), 0.02, radius)
            end
        elseif style == "Royal Baroque" then
            radius = 14
            FS.ShadowSpec = MakeShadowSpec(1.0, 0.55)
            innerInset = 8
            innerRadius = math.max(2, radius - innerInset)
            mainStroke.Thickness = 0.8 * strength
            mainStroke.Transparency = 0.62
            local asset = resolveFrameAsset(style)
            if asset then
                ornamentMain.Image = asset
                ornamentGlow.Image = asset
                ornamentMain.ImageColor3 = accent
                ornamentGlow.ImageColor3 = bright
                ornamentMain.ImageTransparency = math.clamp(0.04 - (strength - 1) * 0.03, 0, 0.10)
                ornamentGlow.ImageTransparency = math.clamp(0.72 - (strength - 1) * 0.08, 0.54, 0.82)
                ornamentMain.Size = UDim2.new(1, 34 * strength, 1, 30 * strength)
                ornamentGlow.Size = UDim2.new(1, 44 * strength, 1, 40 * strength)
                ornamentMain.Visible = true
                ornamentGlow.Visible = true
            else
                innerFrame.Visible = true
                innerFrame.Size = UDim2.new(1, -2 * innerInset, 1, -2 * innerInset)
                innerStroke.Thickness = 1.8 * strength
                innerStroke.Transparency = 0.16
                configureCornerBrackets(bright, 118, 74, math.max(3, 5 * strength), 0, radius)
            end
        elseif style == "Off" then

            radius = BaseRadius
            FS.ShadowSpec = MakeShadowSpec(1, 0.9)
            mainStroke.Transparency = 1
        elseif style == "Clean Rounded" then
            radius = 20
            FS.ShadowSpec = MakeShadowSpec(1.15, 0.55)
            innerInset = 8
            innerRadius = math.max(2, radius - innerInset)
            glowSharp.Thickness = 2.0 * strength
            glowSharp.Transparency = 0.04
            glowMid.Thickness = 6.5 * strength
            glowMid.Transparency = 0.78
            glowOuter.Thickness = 14 * strength
            glowOuter.Transparency = 0.93
            mainStroke.Thickness = 1.4 * strength
            mainStroke.Transparency = 0.10
        elseif style == "Sharp Tactical" then
            radius = 4
            FS.ShadowSpec = MakeShadowSpec(0.75, 0.78)
            innerInset = 5
            innerRadius = math.max(1, radius - innerInset)
            glowSharp.Thickness = 3.0 * strength
            glowSharp.Transparency = 0.02
            mainStroke.Thickness = 1.2 * strength
            mainStroke.Transparency = 0.08
            configureCornerBrackets(bright, 44, 34, math.max(3, 4 * strength), 0.02, radius)
        elseif style == "Double Frame" then
            radius = 14
            FS.ShadowSpec = MakeShadowSpec(0.9, 0.60)
            innerInset = math.max(4, math.floor(radius * 0.5))
            innerRadius = math.max(2, radius - innerInset)
            glowSharp.Thickness = 2.0 * strength
            glowSharp.Transparency = 0.04
            mainStroke.Thickness = 1.2 * strength
            mainStroke.Transparency = 0.10
            innerFrame.Visible = true
            innerFrame.Size = UDim2.new(1, -2 * innerInset, 1, -2 * innerInset)
            innerStroke.Thickness = 1.5 * strength
            innerStroke.Transparency = 0.20
        elseif style == "Corner Brackets" then
            radius = 12
            FS.ShadowSpec = MakeShadowSpec(0.8, 0.50)
            innerInset = 6
            innerRadius = math.max(2, radius - innerInset)
            mainStroke.Thickness = 0.8 * strength
            mainStroke.Transparency = 0.64
            configureCornerBrackets(accent, 86, 58, math.max(3, 4 * strength), 0, radius)
        elseif style == "Tech Segments" then
            radius = 8
            FS.ShadowSpec = MakeShadowSpec(0.7, 0.55)
            innerInset = 5
            innerRadius = math.max(2, radius - innerInset)
            local segmentThickness = math.max(2, 3 * strength)
            mainStroke.Thickness = 0.8 * strength
            mainStroke.Transparency = 0.68
            configureCornerBrackets(accent, 132, 28, segmentThickness, 0.04, radius)
            placeSegment("TopCenter", UDim2.new(0.5, 0, 0, -segmentThickness * 0.5), UDim2.new(0, 92, 0, segmentThickness), Vector2.new(0.5, 0), bright, 0.05)
            placeSegment("BottomCenter", UDim2.new(0.5, 0, 1, segmentThickness * 0.5), UDim2.new(0, 174, 0, segmentThickness), Vector2.new(0.5, 1), accent, 0.06)
            placeSegment("LeftCenter", UDim2.new(0, -segmentThickness * 0.5, 0.5, 0), UDim2.new(0, segmentThickness, 0, 132), Vector2.new(0, 0.5), bright, 0.10)
            placeSegment("RightCenter", UDim2.new(1, segmentThickness * 0.5, 0.5, 0), UDim2.new(0, segmentThickness, 0, 188), Vector2.new(1, 0.5), accent, 0.04)
        elseif style == "Glass Outline" then
            radius = 26
            FS.ShadowSpec = MakeShadowSpec(1.3, 0.35)
            innerInset = 5
            innerRadius = math.max(2, radius - innerInset)
            glowSharp.Thickness = 1.1 * strength
            glowSharp.Transparency = 0.12
            glowMid.Thickness = 9 * strength
            glowMid.Transparency = 0.78
            glowOuter.Thickness = 24 * strength
            glowOuter.Transparency = 0.94
            mainStroke.Thickness = 1.0 * strength
            mainStroke.Transparency = 0.18
            innerFrame.Visible = true
            innerFrame.Size = UDim2.new(1, -2 * innerInset, 1, -2 * innerInset)
            innerStroke.Thickness = 0.8 * strength
            innerStroke.Transparency = 0.66
        end

        FS.Outset = BorderOutset()

        setRadius(MainFrame, radius)
        if innerCorner then

            innerCorner.CornerRadius = UDim.new(0, math.max(2, innerRadius + (FS.Outset or 0)))
        end
        for _, segment in pairs(segments) do
            local segmentCorner = segment:FindFirstChildOfClass("UICorner")
            if segmentCorner then
                segmentCorner.CornerRadius = UDim.new(0, style == "Sharp Tactical" and 1 or 2)
            end
        end

        RefreshWindowShadow(ShadowStrokes, FS.ShadowOn, true)
        return style
    end

    local function applyStyleSafe(requestedStyle)
        local ok, result = pcall(applyStyle, requestedStyle)
        if ok then return result end
        warn("[边框风格] 该样式已被关闭:", tostring(result))
        pcall(function()
            hideSegments()
            ornamentMain.Visible = false
            ornamentMain.Image = ""
            ornamentGlow.Visible = false
            ornamentGlow.Image = ""
            innerFrame.Visible = false
            local fallback = accentColor()
            glowSharp.Color = fallback
            glowSharp.Thickness = 2
            glowSharp.Transparency = 0.08
            glowMid.Thickness = 1
            glowMid.Transparency = 1
            glowOuter.Thickness = 1
            glowOuter.Transparency = 1
            mainStroke.Color = fallback
            mainStroke.Thickness = 1
            mainStroke.Transparency = 1
            setRadius(MainFrame, BaseRadius)
        end)
        FS.Value = "Off"
        FS.ShadowSpec = MakeShadowSpec(1, 0.9)
        FS.Outset = BorderOutset()
        RefreshWindowShadow(ShadowStrokes, FS.ShadowOn, true)
        return "Off"
    end

    table.insert(ThemeListeners, function()
        pcall(applyStyleSafe, FS.Value)
    end)

    Lifecycle.Track(RunService.RenderStepped:Connect(function()
        if not Root or not Root.Parent then return end
        if not MainFrame or not MainFrame.Parent then
            Root.Visible = false
            return
        end
        Root.Visible = MainFrame.Visible
        Root.AnchorPoint = MainFrame.AnchorPoint

        local alpha = 0
        pcall(function() alpha = FS.Outset or 0 end)
        if type(alpha) ~= "number" then alpha = 0 end
        local anchor = MainFrame.AnchorPoint
        local position = MainFrame.Position
        local size = MainFrame.Size
        Root.Position = UDim2.new(
            position.X.Scale,
            position.X.Offset + alpha * (2 * anchor.X - 1),
            position.Y.Scale,
            position.Y.Offset + alpha * (2 * anchor.Y - 1)
        )
        Root.Size = UDim2.new(
            size.X.Scale,
            size.X.Offset + 2 * alpha,
            size.Y.Scale,
            size.Y.Offset + 2 * alpha
        )
        if MainScale then
            RootScale.Scale = MainScale.Scale
        end
    end))

    FS.Apply = applyStyleSafe
    applyStyleSafe(FS.Value)
    return applyStyleSafe
end

local function BuildFrameStyleDropdown(scroll, page, mainFrame)
    local ROW_H, PAD = 24, 4
    local MENU_W = 190
    local ROW_Y = 216

    local Tile = Instance.new("Frame")
    Tile.Size = UDim2.new(1, -24, 0, 42)
    Tile.Position = UDim2.new(0, 12, 0, ROW_Y)
    Tile.BackgroundTransparency = 1
    Tile.BorderSizePixel = 0
    Tile.ZIndex = 103
    Tile.Parent = scroll

    local Line = Instance.new("Frame")
    Line.Size = UDim2.new(1, -20, 0, 1)
    Line.Position = UDim2.new(0, 10, 1, -1)
    Line.BackgroundColor3 = CurrentTheme.Stroke
    Line.BackgroundTransparency = 0.65
    Line.BorderSizePixel = 0
    Line.ZIndex = 103
    Line.Parent = Tile
    AddToRegistry(Line, "BackgroundColor3", "Stroke")

    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(1, -130, 0, 18)
    Label.Position = UDim2.new(0, 15, 0.5, -9)
    Label.BackgroundTransparency = 1
    Label.Font = Enum.Font.GothamMedium
    Label.Text = "边框风格"
    Label.TextSize = 13
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.TextTruncate = Enum.TextTruncate.AtEnd
    Label.TextColor3 = CurrentTheme.Text
    Label.ZIndex = 103
    Label.Parent = Tile
    AddToRegistry(Label, "TextColor3", "Text")

    local Btn = Instance.new("TextButton")
    Btn.Size = UDim2.new(0, 100, 0, 26)
    Btn.Position = UDim2.new(1, -15, 0.5, 0)
    Btn.AnchorPoint = Vector2.new(1, 0.5)
    Btn.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
    Btn.Text = ""
    Btn.AutoButtonColor = false
    Btn.ZIndex = 103
    Btn.Parent = Tile
    Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 5)

    local BtnStroke = Instance.new("UIStroke")
    BtnStroke.Thickness = 1
    BtnStroke.Transparency = 0.65
    BtnStroke.Color = CurrentTheme.Stroke
    BtnStroke.Parent = Btn
    table.insert(ThemeListeners, function() BtnStroke.Color = CurrentTheme.Stroke end)

    local ValueLbl = Instance.new("TextLabel")
    ValueLbl.Size = UDim2.new(1, -22, 1, 0)
    ValueLbl.BackgroundTransparency = 1
    ValueLbl.Font = Enum.Font.GothamBold
    ValueLbl.TextSize = 11
    ValueLbl.TextXAlignment = Enum.TextXAlignment.Left
    ValueLbl.Position = UDim2.new(0, 8, 0, 0)
    ValueLbl.TextColor3 = CurrentTheme.Text
    ValueLbl.TextTruncate = Enum.TextTruncate.AtEnd
    ValueLbl.ZIndex = 104
    ValueLbl.Parent = Btn
    AddToRegistry(ValueLbl, "TextColor3", "Text")
    TextGradient:Skip(ValueLbl)

    local Chevron = Instance.new("ImageLabel")
    Chevron.Size = UDim2.new(0, 14, 0, 14)
    Chevron.Position = UDim2.new(1, -18, 0.5, -7)
    Chevron.BackgroundTransparency = 1
    Chevron.Image = "rbxassetid://18865373378"
    Chevron.ImageColor3 = CurrentTheme.Accent
    Chevron.ZIndex = 105
    Chevron.Parent = Btn
    AddToRegistry(Chevron, "ImageColor3", "Accent")

    local MenuHolder = mainFrame or page
    local Menu = Instance.new("Frame")
    Menu.Size = UDim2.new(0, MENU_W, 0, #FRAME_STYLE_OPTIONS * ROW_H + PAD * 2)
    Menu.BackgroundColor3 = CurrentTheme.Main
    Menu.BackgroundTransparency = 0.02
    Menu.BorderSizePixel = 0
    Menu.ClipsDescendants = true
    Menu.Visible = false
    Menu.ZIndex = 220
    Menu.Parent = MenuHolder

    Instance.new("UICorner", Menu).CornerRadius = UDim.new(0, 8)

    local MenuStroke = Instance.new("UIStroke", Menu)
    MenuStroke.Thickness = 1
    MenuStroke.Transparency = 0.35
    MenuStroke.Color = CurrentTheme.Stroke
    table.insert(ThemeListeners, function()
        Menu.BackgroundColor3 = CurrentTheme.Main
        MenuStroke.Color = CurrentTheme.Stroke
    end)

    local Layout = Instance.new("UIListLayout")
    Layout.Padding = UDim.new(0, 0)
    Layout.SortOrder = Enum.SortOrder.LayoutOrder
    Layout.Parent = Menu

    local Padding = Instance.new("UIPadding")
    Padding.PaddingTop = UDim.new(0, PAD)
    Padding.PaddingBottom = UDim.new(0, PAD)
    Padding.PaddingLeft = UDim.new(0, PAD)
    Padding.PaddingRight = UDim.new(0, PAD)
    Padding.Parent = Menu

    local Checks = {}

    local function SetStyle(style)
        FrameStyleState.Value = style
        ValueLbl.Text = FrameStyleLabel(style)
        if FrameStyleState.Apply then pcall(FrameStyleState.Apply, style) end
        for _, item in ipairs(Checks) do
            item.Check.Visible = item.Name == style
        end
    end

    for index, styleName in ipairs(FRAME_STYLE_OPTIONS) do
        local Row = Instance.new("TextButton")
        Row.Size = UDim2.new(1, 0, 0, ROW_H)
        Row.BackgroundTransparency = 0.6
        Row.BackgroundColor3 = CurrentTheme.Main
        Row.Text = ""
        Row.AutoButtonColor = false
        Row.LayoutOrder = index
        Row.ZIndex = 221
        Row.Parent = Menu
        Instance.new("UICorner", Row).CornerRadius = UDim.new(0, 5)

        local NameLbl = Instance.new("TextLabel")
        NameLbl.Size = UDim2.new(1, -40, 1, 0)
        NameLbl.Position = UDim2.new(0, 10, 0, 0)
        NameLbl.BackgroundTransparency = 1
        NameLbl.Font = Enum.Font.GothamMedium
        NameLbl.Text = FrameStyleLabel(styleName)
        NameLbl.TextSize = 12
        NameLbl.TextXAlignment = Enum.TextXAlignment.Left
        NameLbl.TextTruncate = Enum.TextTruncate.AtEnd
        NameLbl.TextColor3 = CurrentTheme.Text
        NameLbl.ZIndex = 222
        NameLbl.Parent = Row
        AddToRegistry(NameLbl, "TextColor3", "Text")
        TextGradient:Skip(NameLbl)

        local Check = Instance.new("ImageLabel")
        Check.Size = UDim2.new(0, 12, 0, 12)
        Check.Position = UDim2.new(1, -20, 0.5, -6)
        Check.BackgroundTransparency = 1
        Check.Image = "rbxassetid://18865373378"
        Check.ImageColor3 = CurrentTheme.Accent
        Check.Visible = false
        Check.ZIndex = 222
        Check.Parent = Row
        AddToRegistry(Check, "ImageColor3", "Accent")

        Checks[#Checks + 1] = { Name = styleName, Check = Check }

        Lifecycle.Track(Row.MouseEnter:Connect(function() Tween(Row, { BackgroundTransparency = 0.2 }, 0.12) end))
        Lifecycle.Track(Row.MouseLeave:Connect(function() Tween(Row, { BackgroundTransparency = 0.6 }, 0.12) end))
        Lifecycle.Track(Row.MouseButton1Click:Connect(function()
            SetStyle(styleName)
            Menu.Visible = false
            Chevron.Rotation = 0
        end))
    end

    local function PositionMenu()
        local holderPos = MenuHolder.AbsolutePosition
        local holderSize = MenuHolder.AbsoluteSize
        local btnAbs = Btn.AbsolutePosition
        local btnSize = Btn.AbsoluteSize
        local menuH = Menu.AbsoluteSize.Y
        if menuH <= 0 then menuH = #FRAME_STYLE_OPTIONS * ROW_H + PAD * 2 end
        local x = btnAbs.X - holderPos.X - (MENU_W - btnSize.X)
        x = math.max(4, math.min(x, holderSize.X - MENU_W - 4))
        local y = btnAbs.Y - holderPos.Y + btnSize.Y + 6
        if y + menuH > holderSize.Y - 4 then
            y = btnAbs.Y - holderPos.Y - menuH - 6
        end
        y = math.max(4, y)
        Menu.Position = UDim2.new(0, x, 0, y)
    end

    Lifecycle.Track(Btn.MouseEnter:Connect(function() Tween(Tile, { BackgroundTransparency = 0.65 }, 0.15) end))
    Lifecycle.Track(Btn.MouseLeave:Connect(function() Tween(Tile, { BackgroundTransparency = 1 }, 0.15) end))
    Lifecycle.Track(Btn.MouseButton1Click:Connect(function()
        if Menu.Visible then
            Menu.Visible = false
            Chevron.Rotation = 0
            return
        end
        PositionMenu()
        Menu.Visible = true
        Chevron.Rotation = 180
    end))

    Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe or not Menu.Visible then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local px, py = input.Position.X, input.Position.Y
        local function inside(obj)
            local ap, sz = obj.AbsolutePosition, obj.AbsoluteSize
            return px >= ap.X and px <= ap.X + sz.X and py >= ap.Y and py <= ap.Y + sz.Y
        end
        if inside(Menu) or inside(Btn) then return end
        Menu.Visible = false
        Chevron.Rotation = 0
    end))

    if page then
        Lifecycle.Track(page:GetPropertyChangedSignal("Visible"):Connect(function()
            if not page.Visible then
                Menu.Visible = false
                Chevron.Rotation = 0
            end
        end))
    end

    ValueLbl.Text = FrameStyleLabel(FrameStyleState.Value)
    for _, item in ipairs(Checks) do
        item.Check.Visible = item.Name == FrameStyleState.Value
    end
end

local function BuildConfigMenu(MainFrame, RightHeader, ScreenGui, Window)
    local BUILDER_ICONS_PATH =
        "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json"

    local ICON_FONT_REGULAR = Font.new(
        BUILDER_ICONS_PATH,
        Enum.FontWeight.Regular,
        Enum.FontStyle.Normal
    )
    local ICON_FONT_BOLD = Font.new(
        BUILDER_ICONS_PATH,
        Enum.FontWeight.Bold,
        Enum.FontStyle.Normal
    )

    local function SetIconMode(Label, IconName)
        if not Label or not IconName or IconName == "" then
            if Label then Label.Text = "" end
            return
        end
        IconName = tostring(IconName)
        local useBold = string.lower(string.sub(IconName, -5)) == "-bold"
        if useBold then
            Label.Text = IconName:sub(1, -6)
            Label.FontFace = ICON_FONT_BOLD
        else
            Label.Text = IconName
            Label.FontFace = ICON_FONT_REGULAR
        end
        Label:SetAttribute("FengIconFont", true)
    end

    local CONFIG_DIR          = "款脚本配置"
    local DEFAULT_CONFIG_NAME = "默认配置"
    local MENU_WIDTH          = 220
    local MENU_INITIAL_HEIGHT = 110
    local TWEEN_SPEED         = 0.175

    local function EnsureConfigDir()
        pcall(function()
            if not isfolder(CONFIG_DIR) then
                makefolder(CONFIG_DIR)
            end
        end)
    end

    local function ConfigPath(name)
        return CONFIG_DIR .. "/" .. tostring(name) .. ".json"
    end

    local function ConfigExists(name)
        local ok, r = pcall(isfile, ConfigPath(name))
        return ok and r == true
    end

    local function ListAllConfigs()
        local out = {}
        pcall(function()
            if not isfolder(CONFIG_DIR) then return end
            for _, path in ipairs(listfiles(CONFIG_DIR)) do
                local n = path:match("([^/\\]+)%.json$")
                if n and #n > 0 then
                    table.insert(out, n)
                end
            end
        end)
        return out
    end

    local function SerializeConfig()
        local raw = {}
        for id, obj in pairs(ConfigObjects) do
            if obj then
                local v
                if type(obj.Get) == "function" then
                    local ok2, got = pcall(obj.Get)
                    if ok2 then v = got end
                else
                    v = obj.Value
                end
                if v ~= nil then
                    raw[id] = v
                end
            end
        end
        local wrapped = SerializeValue(raw)
        local ok, encoded = pcall(function()
            return HttpService:JSONEncode(wrapped)
        end)
        return ok and encoded or nil
    end

    local function WriteConfig(name, overwrite)
        name = tostring(name or DEFAULT_CONFIG_NAME)
        name = string.sub(name, 1, 24)
        if name == "" then return false end
        if name:find("/", 1, true) or name:find("\\", 1, true) then
            return false
        end

        EnsureConfigDir()

        if ConfigExists(name) and not overwrite then
            return false
        end

        local data = SerializeConfig()
        if not data then return false end

        local ok = pcall(writefile, ConfigPath(name), data)
        return ok
    end

    local function ReadConfig(name)
        if not ConfigExists(name) then return false end

        local ok, raw = pcall(readfile, ConfigPath(name))
        if not ok or not raw then return false end

        local ok2, decoded = pcall(function()
            return HttpService:JSONDecode(raw)
        end)
        if not ok2 or type(decoded) ~= "table" then
            return false
        end

        local data = DeserializeValue(decoded)

        for id, value in pairs(data) do
            local obj = ConfigObjects[id]
            if obj and type(obj.Set) == "function" then
                pcall(function() obj.Set(value) end)
            end
        end
        return true
    end

    local function DeleteConfig(name)
        if name == DEFAULT_CONFIG_NAME then return false end
        if type(delfile) ~= "function" then return false end
        return pcall(delfile, ConfigPath(name))
    end

    local ConfigFrame = Instance.new("Frame")
    ConfigFrame.Name                 = "ConfigFrame"
    ConfigFrame.AnchorPoint          = Vector2.new(0, 0.5)
    ConfigFrame.BackgroundColor3     = Color3.fromRGB(13, 17, 22)
    ConfigFrame.BackgroundTransparency = 0.750
    ConfigFrame.BorderSizePixel      = 0
    ConfigFrame.Position             = UDim2.new(0, 10, 0.5, 0)
    ConfigFrame.Size                 = UDim2.new(0, 115, 0, 30)
    ConfigFrame.ZIndex               = 9
    ConfigFrame.Parent               = RightHeader
    AddToRegistry(ConfigFrame, "BackgroundColor3", "Top")

    local cfgFrameCorner = Instance.new("UICorner")
    cfgFrameCorner.CornerRadius = UDim.new(0, 4)
    cfgFrameCorner.Parent       = ConfigFrame

    local cfgFrameStroke = Instance.new("UIStroke")
    cfgFrameStroke.Transparency = 0.650
    cfgFrameStroke.Color        = CurrentTheme.Stroke
    cfgFrameStroke.Parent       = ConfigFrame
    table.insert(ThemeListeners, function()
        cfgFrameStroke.Color = CurrentTheme.Stroke
    end)

    local ConfigIcon = Instance.new("TextLabel")
    ConfigIcon.Name                 = "ConfigIcon"
    ConfigIcon.AnchorPoint          = Vector2.new(0, 0.5)
    ConfigIcon.BackgroundTransparency = 1
    ConfigIcon.BorderSizePixel      = 0
    ConfigIcon.Position             = UDim2.new(0, 2, 0.5, 0)
    ConfigIcon.Size                 = UDim2.new(0, 25, 0, 25)
    ConfigIcon.ZIndex               = 9
    ConfigIcon.TextColor3           = Color3.fromRGB(223, 223, 223)
    ConfigIcon.TextTransparency     = 0.250
    ConfigIcon.TextSize             = 20
    ConfigIcon.Parent               = ConfigFrame
    SetIconMode(ConfigIcon, "pencil-square")

    local ConfigLine = Instance.new("Frame")
    ConfigLine.Name                 = "ConfigLine"
    ConfigLine.BackgroundColor3     = CurrentTheme.Stroke
    ConfigLine.BackgroundTransparency = 0.650
    ConfigLine.BorderSizePixel      = 0
    ConfigLine.Position             = UDim2.new(0, 30, 0, 0)
    ConfigLine.Size                 = UDim2.new(0, 1, 1, 0)
    ConfigLine.Parent               = ConfigFrame
    AddToRegistry(ConfigLine, "BackgroundColor3", "Stroke")

    local ConfigName = Instance.new("TextLabel")
    ConfigName.Name                 = "ConfigName"
    ConfigName.AnchorPoint          = Vector2.new(0, 0.5)
    ConfigName.BackgroundTransparency = 1
    ConfigName.BorderSizePixel      = 0
    ConfigName.Position             = UDim2.new(0, 40, 0.5, 0)
    ConfigName.Size                 = UDim2.new(1, -67, 0, 15)
    ConfigName.ZIndex               = 9
    ConfigName.Font                 = Enum.Font.GothamMedium
    ConfigName.Text                 = DEFAULT_CONFIG_NAME
    ConfigName.TextColor3           = CurrentTheme.Text
    ConfigName.TextSize             = 12
    ConfigName.TextTransparency     = 0.350
    ConfigName.TextXAlignment       = Enum.TextXAlignment.Left
    ConfigName.TextTruncate         = Enum.TextTruncate.AtEnd
    ConfigName.Parent               = ConfigFrame
    AddToRegistry(ConfigName, "TextColor3", "Text")
    TextGradient:Skip(ConfigName)

    local ConfigBthIcon = Instance.new("TextLabel")
    ConfigBthIcon.Name              = "ConfigBthIcon"
    ConfigBthIcon.AnchorPoint       = Vector2.new(1, 0.5)
    ConfigBthIcon.BackgroundTransparency = 1
    ConfigBthIcon.BorderSizePixel   = 0
    ConfigBthIcon.Position          = UDim2.new(1, -2, 0.5, 0)
    ConfigBthIcon.Size              = UDim2.new(0, 25, 0, 25)
    ConfigBthIcon.ZIndex            = 9
    ConfigBthIcon.TextColor3        = Color3.fromRGB(223, 223, 223)
    ConfigBthIcon.TextTransparency  = 0.250
    ConfigBthIcon.TextSize          = 20
    ConfigBthIcon.Parent            = ConfigFrame
    SetIconMode(ConfigBthIcon, "chevron-small-down")

    local ConfigMenu = Instance.new("Frame")
    ConfigMenu.Name                 = "ConfigMenu"
    ConfigMenu.AnchorPoint          = Vector2.new(0.5, 0)
    ConfigMenu.BackgroundColor3     = Color3.fromRGB(20, 22, 27)
    ConfigMenu.BackgroundTransparency = 0.035
    ConfigMenu.BorderSizePixel      = 0
    ConfigMenu.ClipsDescendants     = true
    ConfigMenu.Position             = UDim2.new(255, 255, 255, 255)
    ConfigMenu.Size                 = UDim2.new(0, MENU_WIDTH, 0, MENU_INITIAL_HEIGHT)
    ConfigMenu.ZIndex               = 151
    ConfigMenu.Visible              = false
    ConfigMenu.Parent               = ScreenGui

    local cfgMenuCorner = Instance.new("UICorner")
    cfgMenuCorner.CornerRadius = UDim.new(0, 10)
    cfgMenuCorner.Parent       = ConfigMenu

    local cfgMenuLayout = Instance.new("UIListLayout")
    cfgMenuLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    cfgMenuLayout.SortOrder           = Enum.SortOrder.LayoutOrder
    cfgMenuLayout.Padding             = UDim.new(0, 4)
    cfgMenuLayout.Parent              = ConfigMenu

    local cfgMenuStroke = Instance.new("UIStroke")
    cfgMenuStroke.Transparency = 0.650
    cfgMenuStroke.Color        = CurrentTheme.Stroke
    cfgMenuStroke.Parent       = ConfigMenu
    table.insert(ThemeListeners, function()
        cfgMenuStroke.Color = CurrentTheme.Stroke
    end)

    local cfgShadowStrokes = {}
    for _, thick in ipairs({6, 5, 4, 3}) do
        local s = Instance.new("UIStroke")
        s.Thickness         = thick
        s.Color             = Color3.new(0, 0, 0)
        s.Transparency      = 1
        s.ApplyStrokeMode   = Enum.ApplyStrokeMode.Border
        s.Parent            = ConfigMenu
        table.insert(cfgShadowStrokes, s)
    end

    local function SetCfgShadow(visible)
        for _, s in ipairs(cfgShadowStrokes) do
            Tween(s, { Transparency = visible and 0.9 or 1 }, 0.175)
        end
    end

    local InputFrame = Instance.new("Frame")
    InputFrame.Name                 = "InputFrame"
    InputFrame.BackgroundTransparency = 1
    InputFrame.BorderSizePixel      = 0
    InputFrame.Size                 = UDim2.new(1, 0, 0, 30)
    InputFrame.ZIndex               = 154
    InputFrame.LayoutOrder          = 0
    InputFrame.Parent               = ConfigMenu

    local BasedLabel = Instance.new("TextLabel")
    BasedLabel.Name                 = "BasedLabel"
    BasedLabel.BackgroundTransparency = 1
    BasedLabel.BorderSizePixel      = 0
    BasedLabel.Position             = UDim2.new(0, 11, 0, 6)
    BasedLabel.Size                 = UDim2.new(0, 60, 0, 15)
    BasedLabel.ZIndex               = 154
    BasedLabel.Font                 = Enum.Font.GothamMedium
    BasedLabel.Text                 = "配置列表"
    BasedLabel.TextColor3           = Color3.fromRGB(255, 255, 255)
    BasedLabel.TextSize             = 13
    BasedLabel.TextTransparency     = 0.200
    BasedLabel.TextXAlignment       = Enum.TextXAlignment.Left
    BasedLabel.Parent               = InputFrame
    AddToRegistry(BasedLabel, "TextColor3", "Text")
    TextGradient:Skip(BasedLabel)

    local LineFrame_Config = Instance.new("Frame")
    LineFrame_Config.Name                  = "LineFrame"
    LineFrame_Config.AnchorPoint           = Vector2.new(0.5, 1)
    LineFrame_Config.BackgroundColor3      = CurrentTheme.Stroke
    LineFrame_Config.BackgroundTransparency = 0.650
    LineFrame_Config.BorderSizePixel       = 0
    LineFrame_Config.Position              = UDim2.new(0.5, 0, 1, 0)
    LineFrame_Config.Size                  = UDim2.new(1, -20, 0, 1)
    LineFrame_Config.ZIndex                = 154
    LineFrame_Config.Parent                = InputFrame
    AddToRegistry(LineFrame_Config, "BackgroundColor3", "Stroke")

    local BasedHandler = Instance.new("Frame")
    BasedHandler.Name               = "BasedHandler"
    BasedHandler.AnchorPoint        = Vector2.new(1, 0)
    BasedHandler.BackgroundTransparency = 1
    BasedHandler.BorderSizePixel    = 0
    BasedHandler.Position           = UDim2.new(1, -11, 0, 2)
    BasedHandler.Size               = UDim2.new(0, 130, 0, 25)
    BasedHandler.ZIndex             = 154
    BasedHandler.Parent             = InputFrame

    local BasedLayout = Instance.new("UIListLayout")
    BasedLayout.FillDirection        = Enum.FillDirection.Horizontal
    BasedLayout.HorizontalAlignment  = Enum.HorizontalAlignment.Right
    BasedLayout.SortOrder            = Enum.SortOrder.LayoutOrder
    BasedLayout.VerticalAlignment    = Enum.VerticalAlignment.Center
    BasedLayout.Padding              = UDim.new(0, 5)
    BasedLayout.Parent               = BasedHandler

    local TextInput = Instance.new("Frame")
    TextInput.Name              = "TextInput"
    TextInput.BackgroundColor3  = Color3.fromRGB(26, 28, 36)
    TextInput.BorderSizePixel   = 0
    TextInput.ClipsDescendants  = true
    TextInput.Size              = UDim2.new(0, 100, 0, 18)
    TextInput.ZIndex            = 154
    TextInput.LayoutOrder       = 1
    TextInput.Parent            = BasedHandler
    Instance.new("UICorner", TextInput).CornerRadius = UDim.new(0, 4)

    local TextInputStroke = Instance.new("UIStroke")
    TextInputStroke.Transparency = 0.650
    TextInputStroke.Color        = CurrentTheme.Stroke
    TextInputStroke.Parent       = TextInput
    table.insert(ThemeListeners, function()
        TextInputStroke.Color = CurrentTheme.Stroke
    end)

    local TextBox = Instance.new("TextBox")
    TextBox.AnchorPoint           = Vector2.new(0, 0.5)
    TextBox.BackgroundTransparency = 1
    TextBox.BorderSizePixel       = 0
    TextBox.Position              = UDim2.new(0, 5, 0.5, 0)
    TextBox.Size                  = UDim2.new(1, -5, 0, 17)
    TextBox.ZIndex                = 154
    TextBox.ClearTextOnFocus      = false
    TextBox.Font                  = Enum.Font.GothamMedium
    TextBox.PlaceholderText       = "配置名称 ..."
    TextBox.Text                  = ""
    TextBox.TextColor3            = Color3.fromRGB(255, 255, 255)
    TextBox.TextSize              = 11
    TextBox.TextTransparency      = 0.350
    TextBox.TextXAlignment        = Enum.TextXAlignment.Left
    TextBox.Parent                = TextInput
    TextGradient:Skip(TextBox)

    local AddBtn = Instance.new("Frame")
    AddBtn.Name               = "AddConfigBtn"
    AddBtn.BackgroundColor3   = Color3.fromRGB(39, 40, 49)
    AddBtn.BackgroundTransparency = 1
    AddBtn.BorderSizePixel    = 0
    AddBtn.ClipsDescendants   = true
    AddBtn.Size               = UDim2.new(0, 20, 0, 18)
    AddBtn.ZIndex             = 153
    AddBtn.LayoutOrder        = 2
    AddBtn.Parent             = BasedHandler
    Instance.new("UICorner", AddBtn).CornerRadius = UDim.new(0, 4)

    local AddIcon = Instance.new("TextLabel")
    AddIcon.Name               = "AddIcon"
    AddIcon.AnchorPoint        = Vector2.new(0.5, 0.5)
    AddIcon.BackgroundTransparency = 1
    AddIcon.BorderSizePixel    = 0
    AddIcon.Position           = UDim2.new(0.5, 0, 0.5, 0)
    AddIcon.Size               = UDim2.new(1, 0, 1, 0)
    AddIcon.ZIndex             = 153
    AddIcon.TextColor3         = Color3.fromRGB(223, 223, 223)
    AddIcon.TextTransparency   = 0.350
    AddIcon.TextSize           = 15
    AddIcon.Parent             = AddBtn
    SetIconMode(AddIcon, "plus-large")

    local RefreshConfigList
    local CloseMenu
    local OpenMenu
    local isOpen = false
    local outsideConn_cfg
    local selectedConfigName = DEFAULT_CONFIG_NAME

    local function MakeSymbolButton(parent, iconName, hoverColor, callback, layoutOrder)
        local btn = Instance.new("TextButton")
        btn.BackgroundColor3    = Color3.fromRGB(39, 40, 49)
        btn.BackgroundTransparency = 1
        btn.BorderSizePixel     = 0
        btn.ClipsDescendants    = true
        btn.Size                = UDim2.new(0, 20, 0, 18)
        btn.ZIndex              = 153
        btn.Text                = ""
        btn.AutoButtonColor     = false
        btn.LayoutOrder         = layoutOrder or 1
        btn.Parent              = parent
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        local icon = Instance.new("TextLabel")
        icon.AnchorPoint        = Vector2.new(0.5, 0.5)
        icon.BackgroundTransparency = 1
        icon.BorderSizePixel    = 0
        icon.Position           = UDim2.new(0.5, 0, 0.5, 0)
        icon.Size               = UDim2.new(1, 0, 1, 0)
        icon.ZIndex             = 154
        icon.TextColor3         = Color3.fromRGB(223, 223, 223)
        icon.TextTransparency   = 0.400
        icon.TextSize           = 15
        icon.Parent             = btn
        SetIconMode(icon, iconName)

        Lifecycle.Track(btn.MouseEnter:Connect(function()
            Tween(icon, { TextColor3 = hoverColor, TextTransparency = 0.200 }, TWEEN_SPEED)
        end))
        Lifecycle.Track(btn.MouseLeave:Connect(function()
            Tween(icon, { TextColor3 = Color3.fromRGB(223, 223, 223), TextTransparency = 0.400 }, TWEEN_SPEED)
        end))
        Lifecycle.Track(btn.MouseButton1Click:Connect(callback))

        return btn, icon
    end

    local function RenderConfigItem(name, order)
        local item = Instance.new("Frame")
        item.Name              = "ConfigItem"
        item.BackgroundColor3  = Color3.fromRGB(21, 20, 27)
        item.BackgroundTransparency = 0
        item.BorderSizePixel   = 0
        item.Size              = UDim2.new(1, -10, 0, 30)
        item.ZIndex            = 153
        item.LayoutOrder       = order
        item.Parent            = ConfigMenu
        item:SetAttribute("ConfigItem", true)
        Instance.new("UICorner", item).CornerRadius = UDim.new(0, 5)

        local itemStroke = Instance.new("UIStroke")
        itemStroke.Transparency = 0.500
        itemStroke.Color        = CurrentTheme.Stroke
        itemStroke.Parent       = item
        table.insert(ThemeListeners, function()
            itemStroke.Color = CurrentTheme.Stroke
        end)

        local itemLabel = Instance.new("TextLabel")
        itemLabel.Name              = "ConfigNameLbl"
        itemLabel.BackgroundTransparency = 1
        itemLabel.BorderSizePixel   = 0
        itemLabel.Position          = UDim2.new(0, 11, 0, 7)
        itemLabel.Size              = UDim2.new(1, -95, 0, 15)
        itemLabel.ZIndex            = 153
        itemLabel.Font              = Enum.Font.GothamMedium
        itemLabel.Text              = name
        itemLabel.TextColor3        = Color3.fromRGB(255, 255, 255)
        itemLabel.TextSize          = 13
        itemLabel.TextTransparency  = 0.200
        itemLabel.TextXAlignment    = Enum.TextXAlignment.Left
        itemLabel.TextTruncate      = Enum.TextTruncate.AtEnd
        itemLabel.Parent            = item

        local btnHolder = Instance.new("Frame")
        btnHolder.AnchorPoint       = Vector2.new(1, 0)
        btnHolder.BackgroundTransparency = 1
        btnHolder.BorderSizePixel   = 0
        btnHolder.Position          = UDim2.new(1, -11, 0, 2)
        btnHolder.Size              = UDim2.new(0, 80, 0, 25)
        btnHolder.ZIndex            = 153
        btnHolder.Parent            = item

        local btnLayout = Instance.new("UIListLayout")
        btnLayout.FillDirection        = Enum.FillDirection.Horizontal
        btnLayout.HorizontalAlignment  = Enum.HorizontalAlignment.Right
        btnLayout.SortOrder            = Enum.SortOrder.LayoutOrder
        btnLayout.VerticalAlignment    = Enum.VerticalAlignment.Center
        btnLayout.Padding              = UDim.new(0, 5)
        btnLayout.Parent               = btnHolder

        MakeSymbolButton(
            btnHolder, "trash-can",
            Color3.fromRGB(223, 125, 125),
            function()
                if name == DEFAULT_CONFIG_NAME then return end
                DeleteConfig(name)
                if RefreshConfigList then RefreshConfigList() end
            end,
            1
        )

        MakeSymbolButton(
            btnHolder, "pencil-square",
            CurrentTheme.Accent,
            function()
                if WriteConfig(name, true) then
                    selectedConfigName = name
                    ConfigName.Text = name
                    if RefreshConfigList then RefreshConfigList() end
                end
            end,
            2
        )

        MakeSymbolButton(
            btnHolder, "arrow-right-from-portrait-rectangle",
            CurrentTheme.Accent,
            function()
                if ReadConfig(name) then
                    selectedConfigName = name
                    ConfigName.Text = name
                    if RefreshConfigList then RefreshConfigList() end
                end
            end,
            3
        )

        Lifecycle.Track(item.MouseEnter:Connect(function()
            Tween(itemStroke, { Transparency = 0.250 }, TWEEN_SPEED)
        end))
        Lifecycle.Track(item.MouseLeave:Connect(function()
            Tween(itemStroke, { Transparency = 0.500 }, TWEEN_SPEED)
        end))

        return item
    end

    RefreshConfigList = function()
        for _, child in ipairs(ConfigMenu:GetChildren()) do
            if child:GetAttribute("ConfigItem") then
                child:Destroy()
            end
        end

        local names = ListAllConfigs()
        table.sort(names)

        local defaultIdx = table.find(names, DEFAULT_CONFIG_NAME)
        if defaultIdx and defaultIdx > 1 then
            table.remove(names, defaultIdx)
            table.insert(names, 1, DEFAULT_CONFIG_NAME)
        end

        for i, name in ipairs(names) do
            RenderConfigItem(name, i)
        end
    end

    local function ApplyMenuRender(open)
        if open then
            local absPos  = ConfigFrame.AbsolutePosition
            ConfigMenu.Position = UDim2.fromOffset(absPos.X + 110, absPos.Y + 96)
            ConfigMenu.Visible  = true

            local targetH = cfgMenuLayout.AbsoluteContentSize.Y + 5
            Tween(ConfigMenu, {
                BackgroundTransparency = 0.035,
                Position = UDim2.fromOffset(absPos.X + 110, absPos.Y + 95),
                Size = UDim2.new(0, MENU_WIDTH, 0, targetH),
            }, TWEEN_SPEED)

            Tween(cfgMenuStroke,  { Transparency = 0.650 }, TWEEN_SPEED)
            Tween(BasedLabel,     { TextTransparency = 0.200 }, TWEEN_SPEED)
            Tween(TextInputStroke,{ Transparency = 0.650 }, TWEEN_SPEED)
            Tween(LineFrame_Config, { BackgroundTransparency = 0.650 }, TWEEN_SPEED)
            Tween(TextInput,      { BackgroundTransparency = 0 }, TWEEN_SPEED)
            Tween(TextBox,        { TextTransparency = 0.350 }, TWEEN_SPEED)
            Tween(AddIcon,        { TextTransparency = 0.350 }, TWEEN_SPEED)
            Tween(ConfigBthIcon,  { Rotation = 180 }, TWEEN_SPEED)
            SetCfgShadow(true)
        else
            Tween(ConfigBthIcon, { Rotation = 0 }, TWEEN_SPEED)
            Tween(ConfigMenu, {
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(
                    ConfigFrame.AbsolutePosition.X + 110,
                    ConfigFrame.AbsolutePosition.Y + 96
                ),
            }, TWEEN_SPEED)
            Tween(cfgMenuStroke,  { Transparency = 1 }, TWEEN_SPEED)
            Tween(BasedLabel,     { TextTransparency = 1 }, TWEEN_SPEED)
            Tween(TextInputStroke,{ Transparency = 1 }, TWEEN_SPEED)
            Tween(LineFrame_Config, { BackgroundTransparency = 1 }, TWEEN_SPEED)
            Tween(TextInput,      { BackgroundTransparency = 1 }, TWEEN_SPEED)
            Tween(TextBox,        { TextTransparency = 1 }, TWEEN_SPEED)
            Tween(AddIcon,        { TextTransparency = 1 }, TWEEN_SPEED)
            SetCfgShadow(false)

            task.delay(0.20, function()
                if not isOpen then
                    ConfigMenu.Visible = false
                end
            end)
        end
    end

    OpenMenu = function()
        if isOpen then return end
        isOpen = true

        RefreshConfigList()
        ApplyMenuRender(true)

        if outsideConn_cfg then
            outsideConn_cfg:Disconnect()
            outsideConn_cfg = nil
        end
        local configMouse = LocalPlayer:GetMouse()
        outsideConn_cfg = Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                local function Inside(frame)
                    if not frame or not frame.Parent then return false end
                    local ap, sz = frame.AbsolutePosition, frame.AbsoluteSize
                    return configMouse.X >= ap.X and configMouse.X <= ap.X + sz.X
                       and configMouse.Y >= ap.Y and configMouse.Y <= ap.Y + sz.Y
                end

                if not Inside(ConfigMenu) and not Inside(ConfigFrame) then
                    if outsideConn_cfg then
                        outsideConn_cfg:Disconnect()
                        outsideConn_cfg = nil
                    end
                    isOpen = false
                    ApplyMenuRender(false)
                end
            end
        end))
    end

    CloseMenu = function()
        if outsideConn_cfg then
            outsideConn_cfg:Disconnect()
            outsideConn_cfg = nil
        end
        if not isOpen then return end
        isOpen = false
        ApplyMenuRender(false)
    end

    local OpenButton = Instance.new("TextButton")
    OpenButton.Name              = "OpenButton"
    OpenButton.AnchorPoint       = Vector2.new(0, 0.5)
    OpenButton.BackgroundTransparency = 1
    OpenButton.BorderSizePixel   = 0
    OpenButton.Position          = UDim2.new(0, 31, 0.5, 0)
    OpenButton.Size              = UDim2.new(1, -31, 1, 0)
    OpenButton.ZIndex            = 10
    OpenButton.Text              = ""
    OpenButton.AutoButtonColor   = false
    OpenButton.Parent            = ConfigFrame

    Lifecycle.Track(OpenButton.MouseButton1Click:Connect(function()
        if isOpen then
            CloseMenu()
        else
            OpenMenu()
        end
    end))

    local SaveIconInput = Instance.new("TextButton")
    SaveIconInput.Name              = "SaveIconInput"
    SaveIconInput.AnchorPoint       = Vector2.new(0, 0.5)
    SaveIconInput.BackgroundTransparency = 1
    SaveIconInput.BorderSizePixel   = 0
    SaveIconInput.Position          = UDim2.new(0, 0, 0.5, 0)
    SaveIconInput.Size              = UDim2.new(0, 31, 1, 0)
    SaveIconInput.ZIndex            = 11
    SaveIconInput.Text              = ""
    SaveIconInput.AutoButtonColor   = false
    SaveIconInput.Parent            = ConfigFrame

    Lifecycle.Track(SaveIconInput.MouseEnter:Connect(function()
        Tween(ConfigIcon, { TextTransparency = 0.100 }, TWEEN_SPEED)
    end))
    Lifecycle.Track(SaveIconInput.MouseLeave:Connect(function()
        Tween(ConfigIcon, { TextTransparency = 0.250 }, TWEEN_SPEED)
    end))
    Lifecycle.Track(SaveIconInput.MouseButton1Click:Connect(function()
        if WriteConfig(selectedConfigName or DEFAULT_CONFIG_NAME, true) then
            RefreshConfigList()
        end
    end))

    local AddBtnInput = Instance.new("TextButton")
    AddBtnInput.Size              = UDim2.new(1, 0, 1, 0)
    AddBtnInput.BackgroundTransparency = 1
    AddBtnInput.Text              = ""
    AddBtnInput.AutoButtonColor   = false
    AddBtnInput.ZIndex            = 155
    AddBtnInput.Parent            = AddBtn

    Lifecycle.Track(AddBtnInput.MouseEnter:Connect(function()
        Tween(AddIcon, { TextTransparency = 0.100 }, TWEEN_SPEED)
    end))
    Lifecycle.Track(AddBtnInput.MouseLeave:Connect(function()
        Tween(AddIcon, { TextTransparency = 0.350 }, TWEEN_SPEED)
    end))
    Lifecycle.Track(AddBtnInput.MouseButton1Click:Connect(function()
        local cfgName = TextBox.Text
        if not cfgName or not cfgName:byte() then return end
        if cfgName:find("/", 1, true) or cfgName:find("\\", 1, true) then return end
        cfgName = string.sub(cfgName, 1, 24)

        if WriteConfig(cfgName, true) then
            TextBox.Text       = ""
            selectedConfigName = cfgName
            ConfigName.Text    = cfgName
            RefreshConfigList()
        end
    end))

    Lifecycle.Track(cfgMenuLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        if not isOpen then return end
        local targetH = cfgMenuLayout.AbsoluteContentSize.Y + 5
        Tween(ConfigMenu, { Size = UDim2.new(0, MENU_WIDTH, 0, targetH) }, TWEEN_SPEED)
    end))

    Lifecycle.Track(MainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
        if not MainFrame.Visible then
            CloseMenu()
        end
    end))

    task.spawn(function()
        task.wait(0.35)
        EnsureConfigDir()
        if not ConfigExists(DEFAULT_CONFIG_NAME) then
            WriteConfig(DEFAULT_CONFIG_NAME, true)
        end
        RefreshConfigList()
    end)

    Window._configFrameRef = ConfigFrame
end
function FengUI:CreateWindow(Config)
    ConfigIdCounter = 0

    if Lifecycle.Destroyed then Lifecycle.Reset() end

    local Window = {}
    local Title = Config.Name or "FengYu"
    local Subtitle = Config.SubName
    local Keybind = Config.Keybind
    if type(Keybind) == "string" then
        Keybind = Enum.KeyCode[Keybind] or Keybind
    end
    local IconAsset = Config.Logo or Config.Icon
    local SceneId = Config.Scene

    local CardMode = Config.Card == true
    local PageService, HomePage, HomeContent, HomeList
    local PageContainer, PageContent, PageList, updatePageCanvas
    local CardReturnBtn

    if Config.Theme then
        if type(Config.Theme) == "string" then
            if Themes[Config.Theme] then CurrentTheme = Themes[Config.Theme] end
        elseif type(Config.Theme) == "table" then
            local t = Config.Theme
            local function toC3(v)
                if type(v) == "table" then return Color3.fromRGB(v[1] or 0, v[2] or 0, v[3] or 0)
                elseif type(v) == "userdata" then return v
                else return Color3.new(0,0,0) end
            end
            local customTheme = {}
            for k, v in pairs(CurrentTheme) do customTheme[k] = v end
            if t.Main then customTheme.Main = toC3(t.Main) end
            if t.Top then customTheme.Top = toC3(t.Top) end
            if t.Text then customTheme.Text = toC3(t.Text) end
            if t.Accent then customTheme.Accent = toC3(t.Accent) end
            if t.Stroke then customTheme.Stroke = toC3(t.Stroke) end
            if t.SubText then customTheme.SubText = toC3(t.SubText) end
            if t.Element then customTheme.Element = toC3(t.Element) end
            if t.Hover then customTheme.Hover = toC3(t.Hover) end
            if t.ShineEnabled ~= nil then customTheme.ShineEnabled = t.ShineEnabled end
            if t.Shine then customTheme.Shine = t.Shine end
            if t.StrokeShine ~= nil then customTheme.StrokeShine = t.StrokeShine end
            if t.StrokeDark then customTheme.StrokeDark = toC3(t.StrokeDark) end
            local customName = t.Name or "Custom"
            Themes[customName] = customTheme
            CurrentTheme = customTheme
        end
    end

    local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "FengYu-Bento"
ScreenGui.Parent = CoreGui
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

ScreenGui.DisplayOrder = 2147000000

pcall(function() ScreenGui.IgnoreGuiInset = true end)
pcall(function()
    ScreenGui.ScreenInsets = Enum.ScreenInsets.None
end)
    if syn and syn.protect_gui then syn.protect_gui(ScreenGui) elseif gethui then ScreenGui.Parent = gethui() end

    Lifecycle.Track(ScreenGui.Destroying:Connect(function()
        Lifecycle.Kill()
    end))

    do
        local _hub = rawget(_G, "HubState")
        if type(_hub) == "table" then _hub.MainHubScreenGui = ScreenGui end
    end

    TextGradient:AttachHook(ScreenGui)

    local FengTagConnections = {}
    local FengTag = (function()
        local FengTag = {}

        local FengTag = {}
        do
            local STYLES    = {Premium = true, Compact = true, Minimal = true, Glass = true, Neon = true, Tactical = true}
            local MOVEMENTS = {Off = true, Float = true, Bounce = true, Sway = true}
            local EFFECTS   = {Off = true, Pulse = true, Scan = true, Sparkle = true}

            local state = {
                Style = "Premium", Movement = "Float", Effect = "Off",
                ShowAvatar = true, ShowStatus = true, ShowTitle = true, ShowUsername = true,
                Visible = true, OthersVisible = true, Height = 3.45, Scale = 1, Glow = 1.15,
                Title = "款脚本用户",
                StatusWord = "脚本成员",
            }

            local function normalizeStyle(v)
                v = tostring(v or "Premium")
                return STYLES[v] and v or "Premium"
            end
            local function normalizeMovement(v)
                v = tostring(v or "Float")
                return MOVEMENTS[v] and v or "Float"
            end
            local function normalizeEffect(v)
                v = tostring(v or "Off")
                if v == "Shimmer" then v = "Sparkle" end
                return EFFECTS[v] and v or "Off"
            end

            local function clampNum(v, min, max, fallback)
                local n = tonumber(v)
                if not n then n = fallback end
                return math.max(min, math.min(max, n))
            end

            local function getAccent()
                local a = CurrentTheme and CurrentTheme.Accent
                if typeof(a) == "Color3" then return a end
                return Color3.fromRGB(0, 209, 255)
            end
            FengTag.GetAccent = getAccent

            local function accentTextColor(accent)
                if typeof(accent) ~= "Color3" then return Color3.fromRGB(3, 10, 18) end
                local l = accent.R * 0.299 + accent.G * 0.587 + accent.B * 0.114
                return l >= 0.66 and Color3.fromRGB(3, 10, 18) or Color3.fromRGB(247, 252, 255)
            end

            local function make(className, name, parent)
                local o = Instance.new(className)
                o.Name = name
                o.BorderSizePixel = 0
                if parent then o.Parent = parent end
                return o
            end
            local function addCorner(obj, radius)
                local c = Instance.new("UICorner")
                c.CornerRadius = UDim.new(0, radius)
                c.Parent = obj
                return c
            end
            local function setRadius(obj, radius)
                if not obj then return end
                local c = obj:FindFirstChildOfClass("UICorner")
                if c then c.CornerRadius = UDim.new(0, radius) end
            end
            local function addStroke(obj, name, color, thickness, transparency)
                local s = Instance.new("UIStroke")
                s.Name = name
                s.Color = color
                s.Thickness = thickness
                s.Transparency = transparency
                pcall(function() s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end)
                s.Parent = obj
                return s
            end

            local function buildCard(host)
                local refs = {Host = host, Kind = "preview", Phase = 0}

                local holder = make("Frame", "DistanceScaleRoot", host)
                holder.AnchorPoint = Vector2.new(0.5, 0.5)
                holder.Position = UDim2.fromScale(0.5, 0.5)
                holder.Size = UDim2.fromScale(1, 1)
                holder.BackgroundTransparency = 1
                holder.ClipsDescendants = false
                local distanceScale = Instance.new("UIScale")
                distanceScale.Name = "DistanceScale"
                distanceScale.Scale = clampNum(state.Scale, 0.78, 1.22, 1)
                distanceScale.Parent = holder
                refs.Holder = holder
                refs.Scale  = distanceScale

                local glowFrame = make("Frame", "SoftGlowFrame", holder)
                glowFrame.AnchorPoint = Vector2.new(0.5, 0.5)
                glowFrame.Position = UDim2.fromScale(0.5, 0.5)
                glowFrame.Size = UDim2.new(1, 6, 1, 6)
                glowFrame.BackgroundTransparency = 1
                addCorner(glowFrame, 13)
                addStroke(glowFrame, "SoftGlow", getAccent(), 4, 0.78)
                refs.GlowFrame = glowFrame

                local card = make("Frame", "Card", holder)
                card.Size = UDim2.fromScale(1, 1)
                card.BackgroundColor3 = Color3.fromRGB(5, 10, 18)
                card.BackgroundTransparency = 0.025
                card.ClipsDescendants = true
                addCorner(card, 12)
                refs.Card = card

                local backdrop = Instance.new("ImageLabel")
                backdrop.Name = "CardBackdrop"
                backdrop.Size = UDim2.fromScale(1, 1)
                backdrop.Position = UDim2.fromScale(0, 0)
                backdrop.BackgroundTransparency = 1
                backdrop.BorderSizePixel = 0
                backdrop.Image = ""
                backdrop.ImageTransparency = 1
                backdrop.ScaleType = Enum.ScaleType.Crop
                addCorner(backdrop, 12)
                backdrop.Parent = card
                refs.CardBackdrop = backdrop

                refs.CardStroke = addStroke(card, "CardStroke", getAccent(), 1.35, 0.10)

                local gradient = Instance.new("UIGradient")
                gradient.Name = "CardGradient"
                gradient.Rotation = 12
                gradient.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 17, 29)),
                    ColorSequenceKeypoint.new(0.52, Color3.fromRGB(5, 11, 20)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 6, 12)),
                })
                gradient.Parent = card
                refs.Gradient = gradient

                local rail = make("Frame", "AccentRail", card)
                rail.Position = UDim2.fromOffset(0, 7)
                rail.Size = UDim2.fromOffset(3, 46)
                rail.BackgroundColor3 = getAccent()
                addCorner(rail, 0)
                rail:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
                refs.Rail = rail

                local topLine = make("Frame", "TopLine", card)
                topLine.Position = UDim2.fromOffset(14, 0)
                topLine.Size = UDim2.new(1, -28, 0, 1)
                topLine.BackgroundColor3 = getAccent()
                topLine.BackgroundTransparency = 0.18
                refs.TopLine = topLine

                local profileShell = make("Frame", "ProfileShell", card)
                profileShell.Position = UDim2.fromOffset(11, 8)
                profileShell.Size = UDim2.fromOffset(44, 44)
                profileShell.BackgroundColor3 = Color3.fromRGB(8, 17, 29)
                profileShell.ClipsDescendants = false
                profileShell.ZIndex = 4
                addCorner(profileShell, 0)
                profileShell:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
                refs.ProfileShell = profileShell

                refs.ProfileGlow = addStroke(profileShell, "ProfileGlow", getAccent(), 4, 0.82)

                local profileImage = make("ImageLabel", "ProfileImage", profileShell)
                profileImage.Position = UDim2.fromOffset(2, 2)
                profileImage.Size = UDim2.new(1, -4, 1, -4)
                profileImage.BackgroundTransparency = 1
                profileImage.BackgroundColor3 = Color3.fromRGB(12, 25, 42)
                profileImage.Image = ""
                profileImage.ScaleType = Enum.ScaleType.Crop
                profileImage.ZIndex = 5
                addCorner(profileImage, 0)
                profileImage:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
                refs.Image = profileImage

                refs.ProfileRing = addStroke(profileImage, "ProfileRing", getAccent(), 1.5, 0.06)

                local fallback = make("TextLabel", "ProfileFallback", profileImage)
                fallback.Size = UDim2.fromScale(1, 1)
                fallback.BackgroundTransparency = 1
                fallback.Text = ""
                fallback.TextColor3 = Color3.fromRGB(235, 248, 255)
                fallback.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
                fallback.TextStrokeTransparency = 0.68
                fallback.Font = Enum.Font.GothamBlack
                fallback.TextSize = 18
                fallback.ZIndex = 6
                refs.Fallback = fallback

                local chip = make("Frame", "HubChip", profileShell)
                chip.AnchorPoint = Vector2.new(1, 1)
                chip.Position = UDim2.new(1, 2, 1, 2)
                chip.Size = UDim2.fromOffset(15, 15)
                chip.BackgroundColor3 = getAccent()
                chip.ZIndex = 7
                addCorner(chip, 0)
                chip:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
                local chipStroke = addStroke(chip, "MiniBadgeBorder", Color3.fromRGB(4, 10, 18), 2, 0)
                chipStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                refs.Chip = chip

                local chipText = make("TextLabel", "HubChipText", chip)
                chipText.Size = UDim2.fromScale(1, 1)
                chipText.BackgroundTransparency = 1
                chipText.Text = "F"
                chipText.TextColor3 = accentTextColor(getAccent())
                chipText.Font = Enum.Font.GothamBlack
                chipText.TextSize = 8
                chipText.ZIndex = 8
                refs.ChipText = chipText

                local title = make("TextLabel", "TagTitle", card)
                title.Position = UDim2.fromOffset(65, 7)
                title.Size = UDim2.new(1, -103, 0, 10)
                title.BackgroundTransparency = 1
                title.Text = state.Title
                title.TextColor3 = getAccent()
                title.Font = Enum.Font.GothamBold
                title.TextSize = 8
                title.TextXAlignment = Enum.TextXAlignment.Left
                title.TextYAlignment = Enum.TextYAlignment.Center
                title.TextTruncate = Enum.TextTruncate.AtEnd
                title.ZIndex = 3
                refs.Title = title

                local label = make("TextLabel", "Label", card)
                label.Position = UDim2.fromOffset(65, 18)
                label.Size = UDim2.new(1, -101, 0, 19)
                label.BackgroundTransparency = 1
                label.Text = "Feng User"
                label.TextColor3 = Color3.fromRGB(244, 250, 255)
                label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
                label.TextStrokeTransparency = 0.78
                label.Font = Enum.Font.GothamBold
                label.TextSize = 13
                label.TextXAlignment = Enum.TextXAlignment.Left
                label.TextYAlignment = Enum.TextYAlignment.Center
                label.TextTruncate = Enum.TextTruncate.AtEnd
                label.ZIndex = 3
                refs.Label = label

                local sub = make("TextLabel", "SubLabel", card)
                sub.Position = UDim2.fromOffset(65, 38)
                sub.Size = UDim2.new(1, -102, 0, 12)
                sub.BackgroundTransparency = 1
                sub.Text = "@user"
                sub.TextColor3 = Color3.fromRGB(206, 226, 240)
                sub.Font = Enum.Font.GothamMedium
                sub.TextSize = 8
                sub.TextXAlignment = Enum.TextXAlignment.Left
                sub.TextYAlignment = Enum.TextYAlignment.Center
                sub.TextTruncate = Enum.TextTruncate.AtEnd
                sub.ZIndex = 3
                refs.Sub = sub

                local statusShell = make("Frame", "StatusShell", card)
                statusShell.AnchorPoint = Vector2.new(1, 0.5)
                statusShell.Position = UDim2.new(1, -12, 0.5, 0)
                statusShell.Size = UDim2.fromOffset(17, 17)
                statusShell.BackgroundColor3 = Color3.fromRGB(7, 15, 24)
                statusShell.BackgroundTransparency = 0.10
                statusShell.ZIndex = 4
                addCorner(statusShell, 0)
                statusShell:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
                refs.StatusShell = statusShell

                refs.StatusRing = addStroke(statusShell, "StatusRing", getAccent(), 1, 0.42)

                local statusDot = make("Frame", "StatusDot", statusShell)
                statusDot.AnchorPoint = Vector2.new(0.5, 0.5)
                statusDot.Position = UDim2.fromScale(0.5, 0.5)
                statusDot.Size = UDim2.fromOffset(7, 7)
                statusDot.BackgroundColor3 = Color3.fromRGB(79, 255, 166)
                addCorner(statusDot, 0)
                statusDot:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
                refs.StatusDot = statusDot

                local dotGlow = addStroke(statusDot, "OnlineGlow", Color3.fromRGB(79, 255, 166), 3, 0.72)
                dotGlow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                refs.DotGlow = dotGlow

                return refs
            end

            local function ensureSweep(card)
                if not card then return nil end
                local sweep = card:FindFirstChild("DesignSweep")
                if sweep and sweep:IsA("Frame") then return sweep end
                sweep = make("Frame", "DesignSweep", card)
                sweep.AnchorPoint = Vector2.new(0.5, 0.5)
                sweep.Position = UDim2.new(-0.25, 0, 0.5, 0)
                sweep.Size = UDim2.new(0, 46, 1.6, 0)
                sweep.BackgroundColor3 = getAccent()
                sweep.BackgroundTransparency = 0.86
                sweep.Rotation = 16
                sweep.Visible = false
                sweep.ZIndex = 2
                local g = Instance.new("UIGradient")
                g.Name = "DesignSweepGradient"
                g.Rotation = 0
                g.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.50, 0.12),
                    NumberSequenceKeypoint.new(1, 1),
                })
                g.Parent = sweep
                return sweep
            end

            local function baseGlowForStyle(style)
                if style == "Glass" then return 0.76, 3.8 end
                if style == "Minimal" then return 0.74, 3.6 end
                if style == "Compact" then return 0.70, 4.2 end
                if style == "Neon" then return 0.46, 6.4 end
                if style == "Tactical" then return 0.60, 4.9 end
                return 0.57, 5.3
            end

            local function resolvedGlow()
                return math.clamp(clampNum(state.Glow, 0.55, 1.75, 1.15), 0.55, 1.75)
            end

            local tagListeners = {}
            local function fireChanged()
                for _, fn in ipairs(tagListeners) do pcall(fn) end
            end
            function FengTag.OnChange(fn)
                if type(fn) == "function" then table.insert(tagListeners, fn) end
            end

            local applyAccent

            local rankStyleProvider = nil

            function FengTag.SetRankStyleProvider(provider)
                rankStyleProvider = (type(provider) == "function") and provider or nil
            end

            local function applyRankStyle(refs, player)
                if not refs or not player then return end
                local style
                if rankStyleProvider then
                    local ok, res = pcall(rankStyleProvider, player)
                    if ok and type(res) == "table" then style = res end
                end
                pcall(function()
                    local who = tostring(player.Name or "user")
                    local titleText = (style and style.Title and style.Title ~= "" and style.Title) or tostring(state.Title or "")
                    if refs.Title then refs.Title.Text = titleText end
                    local statusWord = (style and style.Status and style.Status ~= "" and style.Status) or tostring(state.StatusWord or "")
                    if refs.Sub then refs.Sub.Text = "@" .. who .. (statusWord ~= "" and ("  •  " .. statusWord) or "") end
                    if not style then
                        if refs.CardBackdrop then
                            refs.CardBackdrop.Image = ""
                            refs.CardBackdrop.ImageTransparency = 1
                        end
                        return
                    end
                    local accent = style.Accent or style.TextColor
                    if accent then applyAccent(refs, accent) end
                    if style.StrokeColor and refs.CardStroke then refs.CardStroke.Color = style.StrokeColor end
                    if style.TextColor and refs.Title then refs.Title.TextColor3 = style.TextColor end

                    if style.NameColor and refs.Label then refs.Label.TextColor3 = style.NameColor end
                    if style.SubColor and refs.Sub then refs.Sub.TextColor3 = style.SubColor end

                    local backdrop = refs.CardBackdrop
                    if backdrop then
                        local bg = type(style.BgImage) == "string" and style.BgImage or ""
                        if bg ~= "" then
                            if backdrop.Image ~= bg then backdrop.Image = bg end
                            backdrop.ImageTransparency = 0.08
                        else
                            backdrop.Image = ""
                            backdrop.ImageTransparency = 1
                        end
                    end
                    if style.Title and style.Title ~= "" and refs.Title then
                        refs.Title.Text = style.Title
                    end
                    local g1, g2 = style.Gradient1, style.Gradient2
                    if g1 and g2 and refs.Title then
                        local gradient = refs.Title:FindFirstChildOfClass("UIGradient")
                        if not gradient then
                            gradient = Instance.new("UIGradient")
                            gradient.Parent = refs.Title
                        end
                        gradient.Rotation = 0
                        gradient.Color = ColorSequence.new(g1, g2)
                    end
                end)
            end

            applyAccent = function(refs, accent)
                if not refs then return end
                local isColor = (typeof(accent) == "Color3")
                if not isColor and type(accent) == "table" and accent.R and accent.G and accent.B then
                    isColor = true
                end
                accent = isColor and accent or getAccent()
                local card = refs.Card
                local cardStroke = refs.CardStroke
                local softGlow = refs.GlowFrame and refs.GlowFrame:FindFirstChild("SoftGlow") or nil
                local rail = refs.Rail
                local topLine = refs.TopLine
                local profileRing = refs.ProfileRing
                local profileGlow = refs.ProfileGlow
                local chip = refs.Chip
                local chipText = refs.ChipText
                local title = refs.Title
                local sub = refs.Sub
                local statusRing = refs.StatusRing
                local gradient = refs.Gradient
                local sweep = refs.Card and refs.Card:FindFirstChild("DesignSweep") or nil

                pcall(function()
                    if card then card.BackgroundColor3 = Color3.fromRGB(5, 10, 18):Lerp(accent, 0.035) end
                    if cardStroke and cardStroke:IsA("UIStroke") then cardStroke.Color = accent end
                    if softGlow and softGlow:IsA("UIStroke") then softGlow.Color = accent end
                    if rail then rail.BackgroundColor3 = accent end
                    if topLine then topLine.BackgroundColor3 = accent end
                    if profileRing and profileRing:IsA("UIStroke") then profileRing.Color = accent end
                    if profileGlow and profileGlow:IsA("UIStroke") then profileGlow.Color = accent end
                    if chip then chip.BackgroundColor3 = accent end
                    if chipText then chipText.TextColor3 = accentTextColor(accent) end
                    if title then title.TextColor3 = accent:Lerp(Color3.fromRGB(245, 252, 255), 0.20) end
                    if sub then sub.TextColor3 = accent:Lerp(Color3.fromRGB(206, 226, 240), 0.36) end
                    if statusRing and statusRing:IsA("UIStroke") then statusRing.Color = accent end
                    if sweep then sweep.BackgroundColor3 = accent end
                    if gradient and gradient:IsA("UIGradient") then
                        gradient.Color = ColorSequence.new({
                            ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 17, 29):Lerp(accent, 0.10)),
                            ColorSequenceKeypoint.new(0.52, Color3.fromRGB(5, 11, 20):Lerp(accent, 0.035)),
                            ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 6, 12)),
                        })
                    end
                end)
            end

            local function visibleForPlayer(player)
                if player == Players.LocalPlayer then
                    return state.Visible ~= false
                end
                return state.OthersVisible ~= false
            end

            local function applyDesign(refs)
                if not refs or not refs.Host then return end
                local style    = normalizeStyle(state.Style)
                local movement = normalizeMovement(state.Movement)
                local effect   = normalizeEffect(state.Effect)
                local showAvatar   = state.ShowAvatar ~= false
                local showStatus   = state.ShowStatus ~= false
                local showTitle    = state.ShowTitle ~= false
                local showUsername = state.ShowUsername ~= false
                local visible      = state.Visible ~= false
                if refs.Kind == "billboard" then visible = visibleForPlayer(refs.Player) end
                local height   = clampNum(state.Height, 2.7, 4.6, 3.45)
                local userScale = clampNum(state.Scale, 0.78, 1.22, 1)
                local glowStrength = resolvedGlow()

                local card = refs.Card
                local glowFrame = refs.GlowFrame
                local cardStroke = refs.CardStroke
                local profileShell = refs.ProfileShell
                local profileImage = refs.Image
                local titleLabel = refs.Title
                local nameLabel = refs.Label
                local subLabel = refs.Sub
                local statusShell = refs.StatusShell
                local sweep = ensureSweep(card)

                local width, heightPx = 258, 60
                local radius = 12
                local profileRadius = 999
                local textLeft = showAvatar and 65 or 14
                local titleY, nameY, subY = 7, 18, 38
                local nameHeight = 19
                local nameSize, titleSize, subSize = 13, 8, 8
                local profileX, profileY, profileSize = 11, 8, 44
                local statusInset, statusSize = 12, 17
                local cardTransparency = 0.025
                local railVisible, topVisible = true, true
                local titleVisible, subVisible = showTitle, showUsername
                local strokeThickness, strokeTransparency = 1.35, 0.10
                local profileTransparency = 0
                local statusTransparency = 0.10
                local gradientRotation = 12

                if style == "Compact" then
                    width, heightPx = 224, 48
                    radius = 10
                    textLeft = showAvatar and 51 or 12
                    titleY, nameY, subY = 5, 14, 31
                    nameHeight = 17
                    nameSize, titleSize, subSize = 12, 7, 7
                    profileX, profileY, profileSize = 9, 7, 34
                    statusInset, statusSize = 10, 15
                    cardTransparency = 0.04
                    strokeThickness, strokeTransparency = 1.15, 0.18
                elseif style == "Minimal" then
                    width, heightPx = 190, 36
                    radius = 9
                    textLeft = showAvatar and 43 or 12
                    titleY, nameY, subY = 0, 0, 0
                    nameHeight = 36
                    nameSize, titleSize, subSize = 12, 7, 7
                    profileX, profileY, profileSize = 7, 4, 28
                    statusInset, statusSize = 9, 12
                    cardTransparency = 0.07
                    railVisible, topVisible = true, false
                    titleVisible, subVisible = false, false
                    strokeThickness, strokeTransparency = 1.0, 0.24
                    gradientRotation = 0
                elseif style == "Glass" then
                    width, heightPx = 258, 60
                    radius = 14
                    cardTransparency = 0.18
                    railVisible, topVisible = false, true
                    strokeThickness, strokeTransparency = 1.1, 0.27
                    profileTransparency = 0.24
                    statusTransparency = 0.22
                    gradientRotation = 112
                elseif style == "Neon" then
                    width, heightPx = 252, 58
                    radius = 18
                    textLeft = showAvatar and 62 or 15
                    profileX, profileY, profileSize = 10, 8, 42
                    statusInset, statusSize = 12, 18
                    cardTransparency = 0.015
                    railVisible, topVisible = false, true
                    strokeThickness, strokeTransparency = 2.0, 0.02
                    profileTransparency = 0.04
                    statusTransparency = 0.04
                    gradientRotation = 28
                elseif style == "Tactical" then
                    width, heightPx = 244, 54
                    radius = 4
                    profileRadius = 7
                    textLeft = showAvatar and 58 or 13
                    titleY, nameY, subY = 6, 16, 35
                    profileX, profileY, profileSize = 9, 8, 38
                    statusInset, statusSize = 10, 15
                    cardTransparency = 0.01
                    railVisible, topVisible = true, true
                    strokeThickness, strokeTransparency = 1.55, 0.06
                    gradientRotation = 0
                end

                local rightReserve = showStatus and (statusSize + statusInset + 8) or 12
                local textWidth = math.max(50, width - textLeft - rightReserve)
                local glowTransparency, glowThickness = baseGlowForStyle(style)
                glowTransparency = math.clamp(glowTransparency - (glowStrength - 1) * 0.22, 0.24, 0.94)
                glowThickness = glowThickness * glowStrength

                state.Style = style
                state.Movement = movement
                state.Effect = effect
                state.Height = height
                state.Scale = userScale

                pcall(function()
                    refs.Host.Size = UDim2.fromOffset(width, heightPx)
                    refs.Host.Enabled = visible
                    refs.Host.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
                end)
                pcall(function() refs.Host:SetAttribute("FengTagUserScale", userScale) end)
                if refs.Scale then refs.Scale.Scale = userScale end
                pcall(function()
                    if card then
                        card.BackgroundTransparency = cardTransparency
                        card.ClipsDescendants = true
                        setRadius(card, radius)
                    end
                    if glowFrame then
                        glowFrame.Size = UDim2.new(1, 6, 1, 6)
                        setRadius(glowFrame, radius + 1)
                    end
                    local softGlow = glowFrame and glowFrame:FindFirstChild("SoftGlow") or nil
                    if softGlow and softGlow:IsA("UIStroke") then
                        softGlow.Transparency = glowTransparency
                        softGlow.Thickness = glowThickness
                    end
                    if cardStroke and cardStroke:IsA("UIStroke") then
                        cardStroke.Thickness = strokeThickness
                        cardStroke.Transparency = strokeTransparency
                    end
                    if refs.Gradient then refs.Gradient.Rotation = gradientRotation end
                    if refs.Rail then
                        refs.Rail.Visible = railVisible
                        refs.Rail.Position = UDim2.fromOffset(0, 7)
                        refs.Rail.Size = UDim2.fromOffset(
                            style == "Minimal" and 2 or 3,
                            (style == "Premium" or style == "Glass") and 46
                                or (style == "Compact" and 34) or 22
                        )
                    end
                    if refs.TopLine then
                        refs.TopLine.Visible = topVisible
                        refs.TopLine.Position = UDim2.fromOffset(14, 0)
                        refs.TopLine.Size = UDim2.new(1, -28, 0, 1)
                    end
                    if profileShell then
                        profileShell.Visible = showAvatar
                        profileShell.Position = UDim2.fromOffset(profileX, profileY)
                        profileShell.Size = UDim2.fromOffset(profileSize, profileSize)
                        profileShell.BackgroundTransparency = profileTransparency
                        profileShell.ClipsDescendants = false
                        setRadius(profileShell, profileRadius)
                        profileShell.ZIndex = 4
                    end
                    if profileImage then
                        profileImage.Visible = showAvatar
                        profileImage.ZIndex = 5
                        setRadius(profileImage, profileRadius)
                    end
                    if refs.Fallback then refs.Fallback.ZIndex = 6 end
                    if refs.Chip then refs.Chip.ZIndex = 7 end
                    if refs.ChipText then refs.ChipText.ZIndex = 8 end
                    if titleLabel then
                        titleLabel.Visible = titleVisible
                        titleLabel.Position = UDim2.fromOffset(textLeft, titleY)
                        titleLabel.Size = UDim2.fromOffset(textWidth, 10)
                        titleLabel.TextSize = titleSize
                        titleLabel.ZIndex = 3
                    end
                    if nameLabel then
                        nameLabel.Position = UDim2.fromOffset(textLeft, nameY)
                        nameLabel.Size = UDim2.fromOffset(textWidth, nameHeight)
                        nameLabel.TextSize = nameSize
                        nameLabel.TextYAlignment = Enum.TextYAlignment.Center
                        nameLabel.ZIndex = 3
                    end
                    if subLabel then
                        subLabel.Visible = subVisible
                        subLabel.Position = UDim2.fromOffset(textLeft, subY)
                        subLabel.Size = UDim2.fromOffset(textWidth, 12)
                        subLabel.TextSize = subSize
                        subLabel.ZIndex = 3
                    end
                    if statusShell then
                        statusShell.Visible = showStatus
                        statusShell.Position = UDim2.new(1, -statusInset, 0.5, 0)
                        statusShell.Size = UDim2.fromOffset(statusSize, statusSize)
                        statusShell.BackgroundTransparency = statusTransparency
                        statusShell.ZIndex = 4
                    end
                    if sweep then
                        sweep.Visible = visible and (effect == "Scan" or effect == "Sparkle")
                        if effect == "Sparkle" then
                            sweep.Size = UDim2.fromOffset(18, 18)
                            sweep.Position = UDim2.fromScale(0.5, 0.5)
                            sweep.Rotation = 45
                            sweep.BackgroundTransparency = 0.18
                        else
                            sweep.Size = UDim2.new(0, 66, 1.8, 0)
                            sweep.Position = UDim2.new(-0.22, 0, 0.5, 0)
                            sweep.Rotation = 16
                            sweep.BackgroundTransparency = 0.50
                        end
                        sweep.ZIndex = 2
                    end
                end)
            end

            local function applyIdentity(refs, info)
                if not refs or type(info) ~= "table" then return end
                if refs.Title    then refs.Title.Text = tostring(state.Title or "") end
                if refs.Label    then refs.Label.Text = tostring(info.DisplayName or info.Name or "Feng User") end
                if refs.Sub then
                    local statusWord = tostring(state.StatusWord or "")
                    refs.Sub.Text = "@" .. tostring(info.Name or "user") .. (statusWord ~= "" and ("  •  " .. statusWord) or "")
                end
                if refs.Fallback then
                    refs.Fallback.Text = ""
                end
                if refs.ChipText then
                    refs.ChipText.Text = string.upper(string.sub(tostring(info.Name or "F"), 1, 1))
                end
                if refs.Image and type(info.Image) == "string" then
                    refs.Image.Image = info.Image
                end
            end

            local function animateRefs(refs, now, accent, dt)
                if not refs or not refs.Holder or not refs.Holder.Parent then return end
                local style    = normalizeStyle(state.Style)
                local movement = normalizeMovement(state.Movement)
                local effect   = normalizeEffect(state.Effect)
                local visible  = state.Visible ~= false
                if refs.Kind == "billboard" then visible = visibleForPlayer(refs.Player) end
                local phase    = tonumber(refs.Phase) or 0
                local height   = clampNum(state.Height, 2.7, 4.6, 3.45)
                local userScale = clampNum(state.Scale, 0.78, 1.22, 1)
                local glowStrength = resolvedGlow()
                local baseT, baseTh = baseGlowForStyle(style)
                baseT = math.clamp(baseT - (glowStrength - 1) * 0.22, 0.24, 0.94)
                baseTh = baseTh * glowStrength

                local x, y = 0, 0
                if movement == "Float" then
                    y = math.sin(now * 2.35 + phase) * 0.15
                elseif movement == "Bounce" then
                    y = math.abs(math.sin(now * 3.8 + phase)) * 0.26
                elseif movement == "Sway" then
                    x = math.sin(now * 2.05 + phase) * 0.10
                    y = math.sin(now * 4.10 + phase) * 0.035
                end

                if refs.Kind == "billboard" then
                    pcall(function()
                        if refs.Host.Enabled ~= visible then refs.Host.Enabled = visible end
                        if visible then refs.Host.StudsOffsetWorldSpace = Vector3.new(x, height + y, 0) end
                    end)
                else
                    local px = 54
                    refs.Holder.Position = UDim2.new(0.5, x * px, 0.5, y * px)
                end

                if not visible then return end

                local targetScale = userScale
                if refs.Kind == "billboard" then
                    local ok, adornee = pcall(function() return refs.Host.Adornee end)
                    local cam = workspace.CurrentCamera
                    if ok and adornee and adornee:IsA("BasePart") and cam then
                        local delta = cam.CFrame.Position - adornee.Position
                        local distance = math.sqrt(delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z)
                        targetScale = math.clamp(28 / math.max(distance, 28), 0.12, 1) * userScale
                    end
                end
                if refs.Scale and refs.Scale:IsA("UIScale") then
                    local current = tonumber(refs.Scale.Scale) or 1
                    local alpha = 1 - math.exp(-12 * math.max(dt or 0.016, 0.001))
                    local nextScale = current + (targetScale - current) * alpha
                    if math.abs(nextScale - current) > 0.0005 then refs.Scale.Scale = nextScale end
                end

                local card = refs.Card
                if card then
                    local targetRotation = 0
                    if movement == "Bounce" then
                        targetRotation = math.sin(now * 3.8 + phase) * 0.75
                    elseif movement == "Sway" then
                        targetRotation = math.sin(now * 2.05 + phase) * 1.55
                    end
                    if math.abs((tonumber(card.Rotation) or 0) - targetRotation) > 0.01 then
                        card.Rotation = targetRotation
                    end
                end

                local sweep = card and card:FindFirstChild("DesignSweep") or nil
                if effect == "Pulse" then
                    local pulse = (math.sin(now * 3.6 + phase * 0.08) + 1) * 0.5
                    local softGlow = refs.GlowFrame and refs.GlowFrame:FindFirstChild("SoftGlow") or nil
                    local cardStroke = refs.CardStroke
                    local profileGlow = refs.ProfileGlow
                    local topLine = refs.TopLine
                    local statusDot = refs.StatusDot
                    if sweep then sweep.Visible = false end
                    if softGlow then
                        softGlow.Transparency = math.clamp(0.20 + (1 - pulse) * 0.34, 0, 1)
                        softGlow.Thickness = baseTh + pulse * 3.4
                    end
                    if cardStroke then
                        cardStroke.Transparency = math.clamp(0.01 + (1 - pulse) * 0.20, 0, 1)
                        cardStroke.Thickness = 1.3 + pulse * 1.25
                    end
                    if profileGlow then
                        profileGlow.Transparency = math.clamp(0.28 + (1 - pulse) * 0.34, 0, 1)
                        profileGlow.Thickness = 4.2 + pulse * 2.6 * glowStrength
                    end
                    if topLine then
                        topLine.BackgroundTransparency = math.clamp(0.02 + (1 - pulse) * 0.44, 0, 1)
                    end
                    if statusDot then
                        statusDot.BackgroundColor3 = accent:Lerp(Color3.fromRGB(255, 255, 255), pulse * 0.48)
                    end
                elseif effect == "Scan" then
                    if sweep then
                        sweep.Visible = true
                        local p = (now * 0.48 + phase * 0.025) % 1
                        sweep.Size = UDim2.new(0, 66, 1.8, 0)
                        sweep.Position = UDim2.new(-0.22 + p * 1.44, 0, 0.5, 0)
                        sweep.Rotation = 16
                        sweep.BackgroundTransparency = 0.34 + math.abs(p - 0.5) * 0.30
                    end
                elseif effect == "Sparkle" then
                    if sweep then
                        sweep.Visible = true
                        local p = (now * 0.92 + phase * 0.07) % 1
                        local angle = p * math.pi * 2
                        local size = 14 + ((math.sin(now * 6.8 + phase) + 1) * 0.5) * 9
                        sweep.Size = UDim2.fromOffset(size, size)
                        sweep.Position = UDim2.new(
                            0.50 + math.cos(angle) * 0.34, 0,
                            0.50 + math.sin(angle * 2) * 0.23, 0
                        )
                        sweep.Rotation = 45 + (now * 105 + phase * 9) % 360
                        sweep.BackgroundTransparency = 0.08 + math.abs(math.sin(angle * 1.5)) * 0.40
                    end
                elseif sweep then
                    sweep.Visible = false
                end
            end

            local billboards = {}
            local previews = {}
            local overlayParent = nil
            local function getOverlayParent()
                if overlayParent and overlayParent.Parent then return overlayParent end
                local parent = nil
                pcall(function()
                    if type(gethui) == "function" then
                        local hui = gethui()
                        if hui and typeof(hui) == "Instance" and hui.Parent then parent = hui end
                    end
                end)
                if not parent then
                    pcall(function()
                        if ScreenGui and ScreenGui.Parent then parent = ScreenGui.Parent end
                    end)
                end
                if not parent then
                    pcall(function() if CoreGui and CoreGui.Parent then parent = CoreGui end end)
                end
                overlayParent = parent
                return parent
            end

            local PEER_TTL      = 22
            local PEER_BEAT_GAP = 9
            local PEER_POLL_GAP = 2
            local peers      = setmetatable({}, {__mode = "k"})

            local known      = setmetatable({}, {__mode = "k"})
            local handlers   = {}
            local createTag  

            local function httpFn()
                local fn
                pcall(function()
                    fn = (syn and syn.request) or (http and http.request) or http_request or request
                end)
                return type(fn) == "function" and fn or nil
            end

            local function httpFetch(opts)
                local fn = httpFn()
                if not fn then return nil, 0 end
                local ok, res = pcall(fn, opts)
                if not ok or type(res) ~= "table" then return nil, 0 end
                local body = res.Body or res.body
                local code = tonumber(res.StatusCode or res.Status) or 0
                return (type(body) == "string" and body or nil), code
            end

            function FengTag.HttpGet(url)
                if not httpFn() then
                    for _ = 1, 5 do
                        task.wait(0.4)
                        if httpFn() then break end
                    end
                    if not httpFn() then return nil end
                end
                local body, code = httpFetch({
                    Url = url,
                    Method = "GET",
                    Headers = {
                        ["Cache-Control"] = "no-store, no-cache, must-revalidate",
                        ["Pragma"] = "no-cache",
                    },
                })
                if type(body) ~= "string" then return nil end
                if code >= 400 then return nil end
                if #body == 0 then return nil end
                return body
            end

            local function safeSegment(value, fallback)
                local text = string.gsub(tostring(value or ""), "[^%w%-_]", "")
                if text == "" then text = tostring(fallback or "0") end
                return text
            end

            local okPlace, placeId = pcall(function() return game.PlaceId end)
            local okJob, jobId = pcall(function() return game.JobId end)
            local LOCAL_ENDPOINT  = "https://ntfy.sh/fengyuhub-" .. safeSegment(okPlace and placeId or 0) .. "-" .. safeSegment(okJob and jobId or "", "shared")

            local function httpPost(endpoint, payload)
                local body = httpFetch({
                    Url = endpoint,
                    Method = "POST",
                    Body = tostring(payload or ""),
                    Headers = {["Content-Type"] = "text/plain"},
                })
                return body ~= nil
            end

            local function isHubUser(player)
                if player == nil then return false end
                if player == Players.LocalPlayer then return true end
                if known[player] then return true end
                local stamp = peers[player]
                if type(stamp) ~= "number" then return false end
                if os.clock() - stamp > PEER_TTL then
                    peers[player] = nil
                    return false
                end
                return true
            end

            local function markHubUser(player)
                if not player or not player.Parent then return end
                if player == Players.LocalPlayer then return end
                local firstSeen = peers[player] == nil
                peers[player] = os.clock()
                known[player] = true
                if firstSeen then
                    task.defer(function()
                        if isHubUser(player) then pcall(FengTag.Reconcile, player, true) end
                    end)
                end
            end

            function FengTag.OnSignal(callback)
                if type(callback) == "function" then
                    handlers[#handlers + 1] = callback
                end
            end

            local function dispatch(message)
                for _, fn in ipairs(handlers) do
                    pcall(fn, message)
                end
            end

            local outbox = {}
            local function flushOutbox()
                if #outbox == 0 then return end
                if not httpFn() then return end
                for index = #outbox, 1, -1 do
                    if httpPost(LOCAL_ENDPOINT, outbox[index]) then
                        table.remove(outbox, index)
                    end
                end
            end

            function FengTag.SendSignal(payload)
                payload = tostring(payload or "")
                if payload == "" then return false end
                if httpPost(LOCAL_ENDPOINT, payload) then return true end
                if #outbox < 40 then outbox[#outbox + 1] = payload end
                return true
            end

            local function readMessages(body, onMessage)
                if type(body) ~= "string" then return 0 end
                local count = 0
                for line in string.gmatch(body, "[^\r\n]+") do
                    local msg = string.match(line, '"message":"([^"]*)"')
                    local id  = string.match(line, '"id":"([^"]+)"')
                    if msg and (id or string.find(line, "message", 1, true)) then
                        count = count + 1
                        pcall(onMessage, msg, id)
                    end
                end
                return count
            end

            local function poll(endpoint, state, onMessage)
                local since = state.id and tostring(state.id) or "30s"
                local body = httpFetch({
                    Url = endpoint .. "/json?poll=1&since=" .. since,
                    Method = "GET",
                })
                if type(body) ~= "string" then return false end
                readMessages(body, function(message, id)
                    if id then state.id = id end
                    onMessage(message)
                end)
                return true
            end

            local function onLocalMessage(message)
                local uid = string.match(message, "^u(%d+)$")
                if uid then
                    local player = Players:GetPlayerByUserId(tonumber(uid))
                    if player and player ~= Players.LocalPlayer then markHubUser(player) end
                    return
                end
                dispatch(message)
            end

            local function startPresence()
                task.spawn(function()
                local localState  = {}
                local lastBeat = -999
                while true do
                    pcall(function()

                        if not httpFn() then return end
                        local now = os.clock()
                        if now - lastBeat >= PEER_BEAT_GAP then
                            local lp = Players.LocalPlayer
                            local sent = false
                            if lp then
                                local uid = "u" .. tostring(lp.UserId)
                                sent = httpPost(LOCAL_ENDPOINT, uid)
                            end
                            lastBeat = sent and now or (now - (PEER_BEAT_GAP - 4))
                        end
                        pcall(flushOutbox)
                        pcall(poll, LOCAL_ENDPOINT, localState, onLocalMessage)
                    end)
                    task.wait(PEER_POLL_GAP)
                end
                end)
            end

            local bootReady = false

            local function destroyTag(player)
                local entry = billboards[player]
                billboards[player] = nil
                if entry then
                    pcall(function() entry.Gui:Destroy() end)
                end
            end

            local function headShotOf(player)
                return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=150&h=150"
            end

            createTag = function(player)
                if not isHubUser(player) then destroyTag(player) return end
                destroyTag(player)
                local character = player and player.Character
                local head = character and character:FindFirstChild("Head")
                if head and not head:IsA("BasePart") then head = nil end
                if not head then

                    task.delay(0.4, function() if known[player] then FengTag.Reconcile(player, true) end end)
                    return
                end
                local parent = getOverlayParent()
                if not parent then
                    task.delay(0.5, function() if known[player] then FengTag.Reconcile(player, true) end end)
                    return
                end

                local gui = Instance.new("BillboardGui")
                gui.Name = "__FengYuUserOverheadTag__"
                gui.Adornee = head
                gui.Size = UDim2.fromOffset(258, 60)
                gui.StudsOffsetWorldSpace = Vector3.new(0, clampNum(state.Height, 2.7, 4.6, 3.45), 0)
                gui.AlwaysOnTop = true
                gui.LightInfluence = 0
                gui.MaxDistance = 1000
                gui.ResetOnSpawn = false
                pcall(function() gui:SetAttribute("FengTagOverlay", true) end)
                local ok = pcall(function() gui.Parent = parent end)
                if not ok or not gui.Parent then
                    pcall(function() gui.Parent = CoreGui end)
                end
                if not gui.Parent then
                    pcall(function() gui:Destroy() end)
                    return
                end

                local refs = buildCard(gui)
                refs.Kind    = "billboard"
                refs.Player  = player
                refs.Phase   = (tonumber(player.UserId) or 0) % 11
                applyIdentity(refs, {
                    Name        = player.Name,
                    DisplayName = player.DisplayName,
                    Image       = headShotOf(player),
                })
                applyAccent(refs, getAccent())
                applyDesign(refs)
                applyRankStyle(refs, player)

                billboards[player] = {Gui = gui, Refs = refs, Character = character, Head = head}
            end

            local bound = setmetatable({}, {__mode = "k"})
            local lastSweep = 0

            local function headOf(player)
                local character = player and player.Character
                if not character then return nil end
                local head = character:FindFirstChild("Head")
                if head and head:IsA("BasePart") then return head end
                return nil
            end

            local function tagValid(player)
                local entry = billboards[player]
                if not entry or not entry.Gui or not entry.Gui.Parent then return false end
                local head = headOf(player)
                if not head then return false end
                return entry.Gui.Adornee == head
            end

            function FengTag.Reconcile(player, force)
                if not bootReady then return end
                if not player then return end
                if not player.Parent then
                    destroyTag(player)
                    bound[player] = nil
                    return
                end
                if not bound[player] then
                    bound[player] = true
                    player.CharacterAdded:Connect(function(character)
                        task.delay(0.2, function()
                            if player.Character == character then FengTag.Reconcile(player, true) end
                        end)
                        task.delay(1.0, function()
                            if player.Character == character then FengTag.Reconcile(player, true) end
                        end)
                    end)
                    if player.CharacterRemoving then
                        player.CharacterRemoving:Connect(function()
                            destroyTag(player)
                        end)
                    end
                end
                if not isHubUser(player) then destroyTag(player) return end
                if not player.Character or not headOf(player) then destroyTag(player) return end
                if force or not tagValid(player) then
                    destroyTag(player)
                    createTag(player)
                end
            end

            local function sweep(now)
                if now - lastSweep < 1 then return end
                lastSweep = now
                for _, player in ipairs(Players:GetPlayers()) do
                    FengTag.Reconcile(player)
                end
                for player in pairs(billboards) do
                    if not player.Parent then
                        destroyTag(player)
                        known[player] = nil
                        peers[player] = nil
                    end
                end
            end

            Players.PlayerAdded:Connect(function(player)
                FengTag.Reconcile(player, true)
                task.delay(0.3, function()
                    local lp = Players.LocalPlayer
                    if lp then pcall(httpPost, LOCAL_ENDPOINT, "u" .. tostring(lp.UserId)) end
                end)
            end)
            Players.PlayerRemoving:Connect(function(player)
                bound[player] = nil
                known[player] = nil
                peers[player] = nil
                destroyTag(player)
            end)

            function FengTag.SetTitleText(text)
                state.Title = tostring(text or "")
                pcall(FengTag.ApplyAll)
            end

            function FengTag.SetStatusWord(text)
                state.StatusWord = tostring(text or "")
                pcall(FengTag.ApplyAll)
            end

            function FengTag.RefreshRankStyles()
                for player, entry in pairs(billboards) do
                    if entry and entry.Refs then applyRankStyle(entry.Refs, player) end
                end
            end

            function FengTag.ApplyAll()
                for player, entry in pairs(billboards) do
                    if entry and entry.Gui and entry.Gui.Parent then
                        applyIdentity(entry.Refs, {
                            Name        = player.Name,
                            DisplayName = player.DisplayName,
                            Image       = headShotOf(player),
                        })
                        applyAccent(entry.Refs, getAccent())
                        applyDesign(entry.Refs)
                        applyRankStyle(entry.Refs, player)
                        local enabled = visibleForPlayer(player)
                        if entry.Gui.Enabled ~= enabled then
                            entry.Gui.Enabled = enabled
                        end
                    else
                        destroyTag(player)
                    end
                end
                for host, refs in pairs(previews) do
                    if host and host.Parent then
                        applyAccent(refs, getAccent())
                        applyDesign(refs)
                    else
                        previews[host] = nil
                    end
                end
                fireChanged()
            end

            function FengTag.Set(options)
                if type(options) ~= "table" then return end
                if options.Style ~= nil then state.Style = normalizeStyle(options.Style) end
                if options.Movement ~= nil then state.Movement = normalizeMovement(options.Movement) end
                if options.Effect ~= nil then state.Effect = normalizeEffect(options.Effect) end
                if options.ShowAvatar ~= nil then state.ShowAvatar = options.ShowAvatar == true end
                if options.ShowStatus ~= nil then state.ShowStatus = options.ShowStatus == true end
                if options.ShowTitle ~= nil then state.ShowTitle = options.ShowTitle == true end
                if options.ShowUsername ~= nil then state.ShowUsername = options.ShowUsername == true end
                if options.Visible ~= nil then state.Visible = options.Visible == true end
                if options.OthersVisible ~= nil then state.OthersVisible = options.OthersVisible == true end
                if options.Height ~= nil then state.Height = clampNum(options.Height, 2.7, 4.6, 3.45) end
                if options.Scale ~= nil then state.Scale = clampNum(options.Scale, 0.78, 1.22, 1) end
                if options.Glow ~= nil then state.Glow = clampNum(options.Glow, 0.55, 1.75, 1.15) end
                if options.Title ~= nil then state.Title = tostring(options.Title) end
                FengTag.ApplyAll()
            end

            function FengTag.Get()
                return {
                    Style = normalizeStyle(state.Style),
                    Movement = normalizeMovement(state.Movement),
                    Effect = normalizeEffect(state.Effect),
                    ShowAvatar = state.ShowAvatar ~= false,
                    ShowStatus = state.ShowStatus ~= false,
                    ShowTitle = state.ShowTitle ~= false,
                    ShowUsername = state.ShowUsername ~= false,
                    Visible = state.Visible ~= false,
                    OthersVisible = state.OthersVisible ~= false,
                    Height = clampNum(state.Height, 2.7, 4.6, 3.45),
                    Scale = clampNum(state.Scale, 0.78, 1.22, 1),
                    Glow = resolvedGlow(),
                    Title = state.Title,
                    Status = state.StatusWord,
                }
            end

            function FengTag.EnsureTags()
                for _, player in ipairs(Players:GetPlayers()) do
                    FengTag.Reconcile(player)
                end
                pcall(FengTag.ApplyAll)
            end
            table.insert(ThemeListeners, function() pcall(FengTag.EnsureTags) end)

            local lastFrameTime = 0
            local function onFrame()
                local now = os.clock()
                local dt = math.max(now - lastFrameTime, 0.001)
                lastFrameTime = now
                sweep(now)
                local accent = getAccent()
                for player, entry in pairs(billboards) do
                    if entry and entry.Gui and entry.Gui.Parent then
                        local enabled = visibleForPlayer(player)
                        if entry.Gui.Enabled ~= enabled then
                            entry.Gui.Enabled = enabled
                        end
                        animateRefs(entry.Refs, now, accent, dt)
                    else
                        destroyTag(player)
                    end
                end
                for host, refs in pairs(previews) do
                    if host and host.Parent then
                        animateRefs(refs, now, accent, dt)
                    else
                        previews[host] = nil
                    end
                end
            end
            function FengTag.Boot()
                if bootReady then return end
                bootReady = true
                startPresence()
                for _, player in ipairs(Players:GetPlayers()) do
                    FengTag.Reconcile(player, player == Players.LocalPlayer)
                end
            end

            table.insert(FengTagConnections, RunService.RenderStepped:Connect(onFrame))
        end
        return FengTag
    end)()

    local Notification = Instance.new("Frame")
    local NotificationLayout = Instance.new("UIListLayout")

    Notification.Name = "Notification"
    Notification.Parent = ScreenGui
    Notification.AnchorPoint = Vector2.new(1, 0)
    Notification.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    Notification.BackgroundTransparency = 1.000
    Notification.BorderColor3 = Color3.fromRGB(0, 0, 0)
    Notification.BorderSizePixel = 0
    Notification.Position = UDim2.new(1, -25, 0, 25)
    Notification.Size = UDim2.new(0, 25, 0, 25)
    Notification.ZIndex = 500

    NotificationLayout.Parent = Notification
    NotificationLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    NotificationLayout.SortOrder = Enum.SortOrder.LayoutOrder
    NotificationLayout.Padding = UDim.new(0, 0)

    local Notifier = {}

    function Notifier.new(Config)
        Config = Config or {}
        local CustomIcon = Config.Icon

        if Config.Name == nil then Config.Name = "款脚本温馨提示" end
        if Config.Content == nil then Config.Content = "你个废物会不会用通知" end
        if Config.Logo == nil then Config.Logo = "rbxasset://textures/ui/VerifiedBadgeNameIcon.png" end
        if Config.Icon == nil then Config.Icon = CustomIcon end
        if Config.Duration == nil then Config.Duration = 5 end

        local IconSource = Config.Icon or Config.Logo
        local IconId = formatIconAsset(IconSource, "rbxassetid://83701039519151")
        local IsImageIcon = IconId ~= ""

        local ContainerFrame = Instance.new("Frame")
        local NotifyFrame = Instance.new("Frame")
        local UICorner = Instance.new("UICorner")
        local UIStroke = Instance.new("UIStroke")
        local LogoImage = Instance.new("ImageLabel")
        local LogoIcon = Instance.new("ImageLabel")
        local UICorner_2 = Instance.new("UICorner")
        local NotifyName = Instance.new("TextLabel")
        local NotifyContent = Instance.new("TextLabel")

        local shadowStrokes = {}
        for _, thick in ipairs({6, 5, 4, 3}) do
            local s = Instance.new("UIStroke")
            s.Thickness = thick
            s.Color = Color3.new(0, 0, 0)
            s.Transparency = 1
            s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            s.Parent = NotifyFrame
            table.insert(shadowStrokes, s)
        end
        local function SetShadow(visible)
            for _, s in ipairs(shadowStrokes) do
                Tween(s, { Transparency = visible and 0.9 or 1 }, 0.175)
            end
        end
        SetShadow(true)

        ContainerFrame.Name = "Notification_Container"
        ContainerFrame.Parent = Notification
        ContainerFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        ContainerFrame.BackgroundTransparency = 1.000
        ContainerFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
        ContainerFrame.BorderSizePixel = 0
        ContainerFrame.Size = UDim2.new(0, 0, 0, 100)

        NotifyFrame.Name = "Notification_Frame"
        NotifyFrame.Parent = ContainerFrame
        NotifyFrame.AnchorPoint = Vector2.new(1, 0)
        NotifyFrame.BackgroundColor3 = CurrentTheme.Top
        NotifyFrame.BackgroundTransparency = 0.075
        NotifyFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
        NotifyFrame.BorderSizePixel = 0
        NotifyFrame.ClipsDescendants = true
        NotifyFrame.Position = UDim2.new(0, 750, 0, 0)
        NotifyFrame.Size = UDim2.new(0, 220, 0, 55)
        NotifyFrame.ZIndex = 130

        UICorner.CornerRadius = UDim.new(0, 10)
        UICorner.Parent = NotifyFrame

        UIStroke.Transparency = 0.650
        UIStroke.Color = CurrentTheme.Stroke
        UIStroke.Parent = NotifyFrame
        table.insert(ThemeListeners, function() UIStroke.Color = CurrentTheme.Stroke end)

        LogoImage.Name = "Notification_LogoImage"
        LogoImage.Parent = NotifyFrame
        LogoImage.AnchorPoint = Vector2.new(0, 0.5)
        LogoImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        LogoImage.BackgroundTransparency = 1.000
        LogoImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
        LogoImage.BorderSizePixel = 0
        LogoImage.Position = UDim2.new(0, 10, 0.5, 0)
        LogoImage.Size = UDim2.new(0, 35, 0, 35)
        LogoImage.ZIndex = 131
        LogoImage.Image = IsImageIcon and IconId or ""
        LogoImage.ImageColor3 = CurrentTheme.Text
        LogoImage.ImageTransparency = IsImageIcon and 0 or 1
        AddToRegistry(LogoImage, "ImageColor3", "Text")

        UICorner_2.CornerRadius = UDim.new(0, 7)
        UICorner_2.Parent = LogoImage

        LogoIcon.Name = "Notification_LogoIcon"
        LogoIcon.Parent = NotifyFrame
        LogoIcon.AnchorPoint = Vector2.new(0, 0.5)
        LogoIcon.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        LogoIcon.BackgroundTransparency = 1.000
        LogoIcon.BorderColor3 = Color3.fromRGB(0, 0, 0)
        LogoIcon.BorderSizePixel = 0
        LogoIcon.Position = UDim2.new(0, 10, 0.5, 0)
        LogoIcon.Size = UDim2.new(0, 35, 0, 35)
        LogoIcon.ZIndex = 131
        LogoIcon.Image = (not IsImageIcon) and IconId or ""
        LogoIcon.ImageColor3 = CurrentTheme.Text
        LogoIcon.ImageTransparency = IsImageIcon and 1 or 0.150
        LogoIcon.ScaleType = Enum.ScaleType.Fit
        AddToRegistry(LogoIcon, "ImageColor3", "Text")

        NotifyName.Name = "Notification_NotifyName"
        NotifyName.Parent = NotifyFrame
        NotifyName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        NotifyName.BackgroundTransparency = 1.000
        NotifyName.BorderColor3 = Color3.fromRGB(0, 0, 0)
        NotifyName.BorderSizePixel = 0
        NotifyName.Position = UDim2.new(0, 50, 0, 7)
        NotifyName.Size = UDim2.new(0, 200, 0, 20)
        NotifyName.ZIndex = 132
        NotifyName.Font = Enum.Font.GothamBold
        NotifyName.Text = Config.Name
        NotifyName.TextColor3 = CurrentTheme.Text
        NotifyName.TextSize = 17.000
        NotifyName.TextXAlignment = Enum.TextXAlignment.Left
        AddToRegistry(NotifyName, "TextColor3", "Text")
        TextGradient:Add(NotifyName)

        NotifyContent.Name = "Notification_NotifyContent"
        NotifyContent.Parent = NotifyFrame
        NotifyContent.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        NotifyContent.BackgroundTransparency = 1.000
        NotifyContent.BorderColor3 = Color3.fromRGB(0, 0, 0)
        NotifyContent.BorderSizePixel = 0
        NotifyContent.Position = UDim2.new(0, 50, 0, 28)
        NotifyContent.Size = UDim2.new(0, 200, 0, 15)
        NotifyContent.ZIndex = 132
        NotifyContent.Font = Enum.Font.GothamBold
        NotifyContent.Text = Config.Content
        NotifyContent.TextColor3 = CurrentTheme.Text
        NotifyContent.TextSize = 12.000
        NotifyContent.TextTransparency = 0.650
        NotifyContent.TextXAlignment = Enum.TextXAlignment.Left
        AddToRegistry(NotifyContent, "TextColor3", "Text")
        TextGradient:Skip(NotifyContent)

        local Size1 = TextService:GetTextSize(NotifyName.Text, NotifyName.TextSize, NotifyName.Font, Vector2.new(math.huge, math.huge))
        local Size2 = TextService:GetTextSize(NotifyContent.Text, NotifyContent.TextSize, NotifyContent.Font, Vector2.new(math.huge, math.huge))

        local MainSize = math.max(Size1.X, Size2.X)

        NotifyFrame.Size = UDim2.new(0, MainSize + 65, 0, 55)

        Tween(NotifyFrame, { Position = UDim2.new(1, 0, 0, 0) }, 0.5)

        ContainerFrame.Size = UDim2.new(0, 0, 0, 65)

        task.delay(Config.Duration or 5, function()
            SetShadow(false)

            Tween(NotifyFrame, { BackgroundTransparency = 1 }, 0.175)
            Tween(UIStroke, { Transparency = 1 }, 0.175)
            Tween(LogoImage, { ImageTransparency = 1 }, 0.175)
            Tween(LogoIcon, { ImageTransparency = 1 }, 0.175)
            Tween(NotifyName, { TextTransparency = 1 }, 0.175)
            Tween(NotifyContent, { TextTransparency = 1 }, 0.175)

            task.wait(0.125)

            Tween(ContainerFrame, { Size = UDim2.new(0, 0, 0, 0) }, 0.175)

            task.wait(0.125)

            ContainerFrame:Destroy()
        end)

        return NotifyFrame
    end

    FengUI.__NotificationCache = Notifier

    local FINAL_WIDTH = 500
    local FINAL_HEIGHT = 299

    local MainFrame = Instance.new("Frame")
    MainFrame.Size = UDim2.new(0, 0, 0, 0)
    MainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
    MainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    MainFrame.ClipsDescendants = true
    MainFrame.BorderSizePixel = 0
    MainFrame.Active = true

    MainFrame.BackgroundColor3 = Color3.new(1, 1, 1)
    MainFrame.BackgroundTransparency = SapphireStyle.WindowTransparency
    MainFrame.Visible = false
    MainFrame.Parent = ScreenGui

    Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, SapphireStyle.Radius)

    local WindowGradient = Instance.new("UIGradient")
    WindowGradient.Rotation = SapphireStyle.GradientRotation
    WindowGradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, SapphireStyle.BackgroundAlt),  
        ColorSequenceKeypoint.new(0.55, SapphireStyle.Background), 
        ColorSequenceKeypoint.new(1, SapphireStyle.Background),    
    })
    WindowGradient.Parent = MainFrame

    local shadowStrokes = {}
    for _, thick in ipairs({6, 5, 4, 3}) do
        local stroke = Instance.new("UIStroke")
        stroke.Thickness = thick
        stroke.Color = Color3.new(0, 0, 0)
        stroke.Transparency = 1
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = MainFrame
        table.insert(shadowStrokes, stroke)
    end

local WindowScale = Instance.new("NumberValue")
WindowScale.Name = "MinimizeMultiplier"
WindowScale.Value = 1
local FitScale = Instance.new("UIScale")
FitScale.Name = "FitScale"
FitScale.Scale = 1
FitScale.Parent = MainFrame
Lifecycle.Track(WindowScale.Changed:Connect(function()
    FitScale.Scale = math.max(WindowScale.Value, 0.001)
end))

    local function setShadowVisible(visible, instant)
        FrameStyleState.ShadowOn = visible and true or false
        RefreshWindowShadow(shadowStrokes, FrameStyleState.ShadowOn, instant)
    end

    setShadowVisible(false, true)

    FrameStyleState.Apply = BuildFrameStyleSystem(MainFrame, ScreenGui, shadowStrokes)

    local Resizer = Instance.new("TextButton")
    Resizer.Parent = MainFrame
    Resizer.BackgroundTransparency = 0.8
    Resizer.BackgroundColor3 = Color3.new(1, 1, 1)
    Resizer.Position = UDim2.new(1, 5, 1, 5)
    Resizer.Size = UDim2.new(0, 24, 0, 24)
    Resizer.AnchorPoint = Vector2.new(1, 1)
    Resizer.Text = ""; Resizer.ZIndex = 30; Resizer.Visible = false
    local isResizing = false
    local resizeStart = Vector2.new(0, 0)
    local startSize = UDim2.new(0, 0, 0, 0)
    Lifecycle.Track(Resizer.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            isResizing = true; resizeStart = input.Position; startSize = MainFrame.Size
        end
    end))
    Lifecycle.Track(UserInputService.InputChanged:Connect(function(input)
        if isResizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - resizeStart
            MainFrame.Size = UDim2.new(0, math.max(400, startSize.X.Offset + delta.X), 0, math.max(250, startSize.Y.Offset + delta.Y))
        end
    end))
    Lifecycle.Track(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then isResizing = false end
    end))

    local LeftMenuFrame = Instance.new("Frame")
    LeftMenuFrame.Size = UDim2.new(0, 150, 1, 0)
    LeftMenuFrame.BackgroundTransparency = 1
    LeftMenuFrame.Parent = MainFrame

    local HeadFrame = Instance.new("Frame")
    HeadFrame.Size = UDim2.new(1, 0, 0, 50)
    HeadFrame.BackgroundTransparency = 1
    HeadFrame.Parent = LeftMenuFrame

    local LogoImage = Instance.new("ImageLabel")
    LogoImage.AnchorPoint = Vector2.new(0, 0.5)
    LogoImage.Position    = UDim2.new(0, 10, 0.5, 0)
    LogoImage.Size        = UDim2.new(0, 35, 0, 35)
    LogoImage.BackgroundTransparency = 1
    LogoImage.Image = formatIconAsset(IconAsset, "rbxassetid://15809300461")
    LogoImage.Parent = HeadFrame
    AddToRegistry(LogoImage, "ImageColor3", "Text")
    Instance.new("UICorner", LogoImage).CornerRadius = UDim.new(0, 7)

    local WindowName = Instance.new("TextLabel")
    WindowName.Size = UDim2.new(1, -65, 0, 25)
    WindowName.Position = UDim2.new(0, 55, 0, 4)
    WindowName.BackgroundTransparency = 1
    WindowName.Font = Enum.Font.GothamBold
    WindowName.Text = Title; WindowName.TextSize = 18
    WindowName.TextXAlignment = Enum.TextXAlignment.Left
    WindowName.Parent = HeadFrame
    AddToRegistry(WindowName, "TextColor3", "Text")

    local WindowContent = Instance.new("TextLabel")
    WindowContent.Size = UDim2.new(1, -65, 0, 15)
    WindowContent.Position = UDim2.new(0, 55, 0, 25)
    WindowContent.BackgroundTransparency = 1
    WindowContent.Font = Enum.Font.GothamMedium
    WindowContent.Text = Subtitle or ""; WindowContent.TextSize = 9
    WindowContent.TextTransparency = 0.65
    WindowContent.TextXAlignment = Enum.TextXAlignment.Left
    WindowContent.Parent = HeadFrame
    AddToRegistry(WindowContent, "TextColor3", "SubText")
    TextGradient:Skip(WindowContent)

    local LineFrame = Instance.new("Frame")
    LineFrame.Size = UDim2.new(1, -10, 0, 1)
    LineFrame.Position = UDim2.new(0.5, 0, 1, 0)
    LineFrame.AnchorPoint = Vector2.new(0.5, 1)
    LineFrame.BackgroundTransparency = 0.65
    LineFrame.BorderSizePixel = 0; LineFrame.Parent = HeadFrame
    AddToRegistry(LineFrame, "BackgroundColor3", "Stroke")

    local LeftScrollingFrame = Instance.new("ScrollingFrame")
    LeftScrollingFrame.Size = UDim2.new(1, -10, 1, -100)
    LeftScrollingFrame.Position = UDim2.new(0.5, 0, 0, 50)
    LeftScrollingFrame.AnchorPoint = Vector2.new(0.5, 0)
    LeftScrollingFrame.BackgroundTransparency = 1
    LeftScrollingFrame.ScrollBarThickness = 0
    LeftScrollingFrame.Parent = LeftMenuFrame
    local TabList = Instance.new("UIListLayout")
    TabList.HorizontalAlignment = Enum.HorizontalAlignment.Center
    TabList.SortOrder = Enum.SortOrder.LayoutOrder
    TabList.Padding = UDim.new(0, 0)
    TabList.Parent = LeftScrollingFrame
    local function updateTabCanvas()
        LeftScrollingFrame.CanvasSize = UDim2.new(0, 0, 0, TabList.AbsoluteContentSize.Y + 10)
    end
    Lifecycle.Track(TabList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateTabCanvas))
    task.spawn(updateTabCanvas)

    local BottomFrame = Instance.new("Frame")
    BottomFrame.Size = UDim2.new(1, 0, 0, 50)
    BottomFrame.Position = UDim2.new(0, 0, 1, 0)
    BottomFrame.AnchorPoint = Vector2.new(0, 1)
    BottomFrame.BackgroundTransparency = 1
    BottomFrame.Parent = LeftMenuFrame

    local LineFrame_2 = Instance.new("Frame")
    LineFrame_2.Size = UDim2.new(1, -10, 0, 1)
    LineFrame_2.Position = UDim2.new(0.5, 0, 0, 0)
    LineFrame_2.AnchorPoint = Vector2.new(0.5, 0)
    LineFrame_2.BackgroundTransparency = 0.65
    LineFrame_2.BorderSizePixel = 0
    LineFrame_2.Parent = BottomFrame
    AddToRegistry(LineFrame_2, "BackgroundColor3", "Stroke")

    local AccountProfile = Instance.new("ImageLabel")
    local OriginalAccountProfileImage = Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
    AccountProfile.Size = UDim2.new(0, 35, 0, 35)
    AccountProfile.Position = UDim2.new(0, 10, 0.5, -17.5)
    AccountProfile.BackgroundTransparency = 1
    AccountProfile.Image = OriginalAccountProfileImage
    AccountProfile.Parent = BottomFrame
    Instance.new("UICorner", AccountProfile).CornerRadius = UDim.new(1, 0)

    local AccountName = Instance.new("TextLabel")
    AccountName.Size = UDim2.new(0, 100, 0, 25)
    AccountName.Position = UDim2.new(0, 55, 0, 5)
    AccountName.BackgroundTransparency = 1
    AccountName.Font = Enum.Font.GothamBold
    AccountName.Text = LocalPlayer.DisplayName
    AccountName.TextSize = 14
    AccountName.TextXAlignment = Enum.TextXAlignment.Left
    AccountName.TextTruncate = Enum.TextTruncate.SplitWord
    AccountName.Parent = BottomFrame
    AddToRegistry(AccountName, "TextColor3", "Text")

    local ExpireLabel = Instance.new("TextLabel")
    ExpireLabel.Size = UDim2.new(0, 120, 0, 15)
    ExpireLabel.Position = UDim2.new(0, 55, 0, 25)
    ExpireLabel.BackgroundTransparency = 1
    ExpireLabel.Font = Enum.Font.GothamMedium
    ExpireLabel.Text = LocalPlayer.Name
    ExpireLabel.TextSize = 10
    ExpireLabel.TextTransparency = 0.65
    ExpireLabel.TextXAlignment = Enum.TextXAlignment.Left
    ExpireLabel.Parent = BottomFrame
    AddToRegistry(ExpireLabel, "TextColor3", "SubText")
    TextGradient:Skip(ExpireLabel)

    local UserSettingButton = Instance.new("TextLabel")
    UserSettingButton.Size = UDim2.new(0, 25, 0, 25)
    UserSettingButton.Position = UDim2.new(1, -7, 0.5, 0)
    UserSettingButton.AnchorPoint = Vector2.new(1, 0.5)
    UserSettingButton.BackgroundTransparency = 1
    local ffOk = pcall(function()
        UserSettingButton.FontFace = Font.new(
            "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json",
            Enum.FontWeight.Regular, Enum.FontStyle.Normal
        )
    end)
    if not ffOk then UserSettingButton.Font = Enum.Font.GothamBold end
    UserSettingButton.Text = "chevron-large-right"
    UserSettingButton.TextSize = 20
    UserSettingButton.TextColor3 = CurrentTheme.Text
    UserSettingButton.TextTransparency = 0.5
    UserSettingButton.TextXAlignment = Enum.TextXAlignment.Center
    UserSettingButton.TextYAlignment = Enum.TextYAlignment.Center
    UserSettingButton.Parent = BottomFrame
    AddToRegistry(UserSettingButton, "TextColor3", "Text")
    TextGradient:Skip(UserSettingButton)

    local PlayerCardArrowIcon = Instance.new("ImageLabel")
    PlayerCardArrowIcon.Name = "PlayerCardArrowIcon"
    PlayerCardArrowIcon.Size = UDim2.new(0, 20, 0, 20)
    PlayerCardArrowIcon.Position = UDim2.new(1, -9.5, 0.5, 0)
    PlayerCardArrowIcon.AnchorPoint = Vector2.new(1, 0.5)
    PlayerCardArrowIcon.BackgroundTransparency = 1
    PlayerCardArrowIcon.Image = "rbxassetid://12966849577"
    PlayerCardArrowIcon.ImageColor3 = CurrentTheme.Text
    PlayerCardArrowIcon.ImageTransparency = 0.5
    PlayerCardArrowIcon.Visible = false
    PlayerCardArrowIcon.Parent = BottomFrame
    AddToRegistry(PlayerCardArrowIcon, "ImageColor3", "Text")

    local BottomClick = Instance.new("TextButton")
    BottomClick.Size = UDim2.new(1, 0, 1, 0)
    BottomClick.BackgroundTransparency = 1
    BottomClick.Text = ""; BottomClick.AutoButtonColor = false
    BottomClick.Parent = BottomFrame

    local SettingsTitleBar = (function()
        local bar = Instance.new("Frame")
        bar.Name = "SettingsTitleBar"
        bar.Size = UDim2.new(1, 0, 0, 50)
        bar.BackgroundTransparency = 1
        bar.Visible = false
        bar.ZIndex = 110
        bar.Parent = HeadFrame

        local iconFrame = Instance.new("Frame")
        iconFrame.Name = "SettingsTitleIconFrame"
        iconFrame.Size = UDim2.new(0, 32, 0, 32)
        iconFrame.Position = UDim2.new(0, 10, 0.5, 0)
        iconFrame.AnchorPoint = Vector2.new(0, 0.5)
        iconFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        iconFrame.BorderSizePixel = 0
        iconFrame.ZIndex = 110
        iconFrame.Parent = bar
        Instance.new("UICorner", iconFrame).CornerRadius = UDim.new(0, 8)

        local icon = Instance.new("ImageLabel")
        icon.Size = UDim2.new(0, 28, 0, 28)
        icon.Position = UDim2.new(0.5, 0, 0.5, 0)
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        icon.BackgroundTransparency = 1
        icon.Image = "rbxassetid://83701039519151"
        icon.ImageColor3 = Color3.fromRGB(255, 255, 255)
        icon.ZIndex = 111
        icon.Parent = iconFrame

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -55, 0, 26)
        label.Position = UDim2.new(0, 55, 0, 5)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamBold
        label.Text = "设置面板"
        label.TextSize = 18
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.ZIndex = 110
        label.Parent = bar
        AddToRegistry(label, "TextColor3", "Text")
        return bar
    end)()

    local SettingsBox = Instance.new("ScrollingFrame")
    SettingsBox.Name = "SidebarSettingsNav"
    SettingsBox.Size = UDim2.new(1, -10, 1, -100)
    SettingsBox.Position = UDim2.new(0.5, 0, 0, 50)
    SettingsBox.AnchorPoint = Vector2.new(0.5, 0)
    SettingsBox.BackgroundTransparency = 1
    SettingsBox.BorderSizePixel = 0
    SettingsBox.ClipsDescendants = true
    SettingsBox.ScrollBarThickness = 0
    SettingsBox.ScrollingEnabled = true
    SettingsBox.AutomaticCanvasSize = Enum.AutomaticSize.Y
    SettingsBox.CanvasSize = UDim2.new(0, 0, 0, 0)
    SettingsBox.Visible = false
    SettingsBox.ZIndex = 101
    SettingsBox.Parent = LeftMenuFrame
    do
        local list = Instance.new("UIListLayout")
        list.HorizontalAlignment = Enum.HorizontalAlignment.Center
        list.SortOrder = Enum.SortOrder.LayoutOrder
        list.Padding = UDim.new(0, 3)
        list.Parent = SettingsBox

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 8)
        pad.PaddingBottom = UDim.new(0, 8)
        pad.Parent = SettingsBox
    end

    local SettingsPanel = Instance.new("Frame")
    SettingsPanel.Name = "SettingsSidebarBackdrop"
    SettingsPanel.Size = UDim2.new(1, 0, 1, 0)
    SettingsPanel.AnchorPoint = Vector2.new(0, 0)
    SettingsPanel.Position = UDim2.new(0, 0, 0, 0)
    SettingsPanel.BackgroundTransparency = 1
    SettingsPanel.BorderSizePixel = 0
    SettingsPanel.Visible = false
    SettingsPanel.ZIndex = 100
    SettingsPanel.Parent = MainFrame

    local SettingsContent = Instance.new("Frame")
    SettingsContent.Name = "SettingsRightContent"
    SettingsContent.Size = UDim2.new(1, 0, 1, 0)
    SettingsContent.Position = UDim2.new(0, 0, 0, 0)
    SettingsContent.BackgroundTransparency = 1
    SettingsContent.BorderSizePixel = 0
    SettingsContent.ZIndex = 102
    SettingsContent.Parent = SettingsPanel

    local navButtonIndex = 0

    local function MakeNavBtn(text, iconAsset)
        navButtonIndex = navButtonIndex + 1
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -10, 0, 25)
        btn.LayoutOrder = navButtonIndex
        btn.BackgroundTransparency = 1
        btn.Text = "       " .. text
        btn.Font = Enum.Font.Gotham
        btn.TextSize = 14
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.TextColor3 = Color3.fromRGB(101, 101, 101)
        btn.AutoButtonColor = false
        btn.ZIndex = 102
        btn.Parent = SettingsBox
        local ic = Instance.new("ImageLabel")
        ic.Size = UDim2.new(0, 15, 0, 15)
        ic.Position = UDim2.new(0, 0, 0.24, 0)
        ic.BackgroundTransparency = 1
        ic.Image = iconAsset
        ic.ImageColor3 = Color3.fromRGB(101, 101, 101)
        ic.ZIndex = 103
        ic.Parent = btn
        return btn, ic
    end

    local AdminBtn, AdminIcon        = MakeNavBtn("管理员菜单", "")

    AdminIcon.Visible = false
    local AdminBars = {}
    for i = 1, 3 do
        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 11, 0, 2)
        bar.Position = UDim2.new(0, 1, 0, 4 + (i - 1) * 4)
        bar.BackgroundColor3 = Color3.fromRGB(101, 101, 101)
        bar.BorderSizePixel = 0
        bar.ZIndex = 103
        bar.Parent = AdminBtn
        AdminBars[i] = bar
    end
    local VIPBtn, VIPIcon            = MakeNavBtn("VIP菜单",      "rbxassetid://103453584946761")
    VIPBtn.Visible = false
    local PlayerBtn, PlayerIcon     = MakeNavBtn("玩家卡片",    "rbxassetid://134669175143859")
    local SettingsBtn, SettingsIcon = MakeNavBtn("UI设置",   "rbxassetid://10734910187")
    local CustBtn, CustIcon          = MakeNavBtn("特效设置", "rbxassetid://12974219084")
    local TitleBtn, TitleIcon        = MakeNavBtn("头衔设置", "rbxassetid://18979524646")
    Window.NavRadarBtn, Window.NavRadarIcon = MakeNavBtn("爸爸的雷达", "rbxassetid://16900752016")
    local PlayerPage = Instance.new("Frame")
    PlayerPage.Size = UDim2.new(1, -151, 1, 0)
    PlayerPage.Position = UDim2.new(0, 151, 0, 0)
    PlayerPage.BackgroundTransparency = 1
    PlayerPage.Visible = false
    PlayerPage.ZIndex = 102
    PlayerPage.Parent = SettingsContent

    local PTitle = Instance.new("TextLabel")
    PTitle.Size = UDim2.new(1, -24, 0, 24)
    PTitle.Position = UDim2.new(0, 12, 0, 8)
    PTitle.BackgroundTransparency = 1
    PTitle.Font = Enum.Font.Gotham
    PTitle.Text = "玩家卡片"
    PTitle.TextSize = 20
    PTitle.TextXAlignment = Enum.TextXAlignment.Left
    PTitle.TextColor3 = CurrentTheme.Text
    PTitle.ZIndex = 103
    PTitle.Parent = PlayerPage
    AddToRegistry(PTitle, "TextColor3", "Text")

    local PDesc = Instance.new("TextLabel")
    PDesc.Size = UDim2.new(1, -24, 0, 16)
    PDesc.Position = UDim2.new(0, 12, 0, 28)
    PDesc.BackgroundTransparency = 1
    PDesc.Font = Enum.Font.Gotham
    PDesc.Text = "修改左下角显示的名字与头像"
    PDesc.TextSize = 12
    PDesc.TextWrapped = true
    PDesc.TextTransparency = 0.6
    PDesc.TextXAlignment = Enum.TextXAlignment.Left
    PDesc.TextColor3 = CurrentTheme.Text
    PDesc.ZIndex = 103
    PDesc.Parent = PlayerPage
    AddToRegistry(PDesc, "TextColor3", "SubText")
    TextGradient:Skip(PDesc)

    local PlayerHeaderDivider = Instance.new("Frame")
    PlayerHeaderDivider.Size = UDim2.new(1, -24, 0, 1)
    PlayerHeaderDivider.Position = UDim2.new(0, 12, 0, 49)
    PlayerHeaderDivider.BackgroundColor3 = CurrentTheme.Stroke
    PlayerHeaderDivider.BackgroundTransparency = 0.55
    PlayerHeaderDivider.BorderSizePixel = 0
    PlayerHeaderDivider.ZIndex = 103
    PlayerHeaderDivider.Parent = PlayerPage
    AddToRegistry(PlayerHeaderDivider, "BackgroundColor3", "Stroke")

    local PlayerClip = Instance.new("Frame")
    PlayerClip.Name = "PlayerContentClip"
    PlayerClip.Size = UDim2.new(1, 0, 1, -49)
    PlayerClip.Position = UDim2.new(0, 0, 0, 49)
    PlayerClip.BackgroundTransparency = 1
    PlayerClip.BorderSizePixel = 0
    PlayerClip.ClipsDescendants = true
    PlayerClip.ZIndex = 103
    PlayerClip.Parent = PlayerPage

    local PlayerScroll = Instance.new("ScrollingFrame")
    PlayerScroll.Size = UDim2.new(1, -24, 1, -10)
    PlayerScroll.Position = UDim2.new(0, 12, 0, 10)
    PlayerScroll.BackgroundTransparency = 1
    PlayerScroll.BorderSizePixel = 0
    PlayerScroll.ClipsDescendants = true
    PlayerScroll.ScrollBarThickness = 3
    PlayerScroll.ScrollBarImageColor3 = CurrentTheme.Accent
    PlayerScroll.ScrollingDirection = Enum.ScrollingDirection.Y
    PlayerScroll.ScrollingEnabled = true
    PlayerScroll.Active = true
    PlayerScroll.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
    PlayerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    PlayerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    PlayerScroll.ZIndex = 103
    PlayerScroll.Parent = PlayerClip

    local PlayerCardHolder = Instance.new("Frame")
    PlayerCardHolder.Name = "CenteredPlayerCardHolder"
    PlayerCardHolder.Size = UDim2.new(0, 320, 0, 0)
    PlayerCardHolder.Position = UDim2.new(0.5, 0, 0, 0)
    PlayerCardHolder.AnchorPoint = Vector2.new(0.5, 0)
    PlayerCardHolder.AutomaticSize = Enum.AutomaticSize.Y
    PlayerCardHolder.BackgroundTransparency = 1
    PlayerCardHolder.BorderSizePixel = 0
    PlayerCardHolder.Parent = PlayerScroll

    local playerBuilder = createSectionBuilder(PlayerCardHolder, PlayerCardHolder, 320, 1, Window)
    Window._playerCard = playerBuilder:UserFrame({
        Name    = LocalPlayer.DisplayName,
        Profile = Players:GetUserThumbnailAsync(LocalPlayer.UserId,
            Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150),
        Expires = LocalPlayer.Name,
        ButtonIcon = 9405931578,
        Names        = { "副名字", "名字" },
        Placeholders = { "输入副名字", "输入名字" },
        Defaults     = { LocalPlayer.DisplayName, LocalPlayer.Name },
        OnChanged = function(idx, text)
            if idx == 1 then
                AccountName.Text = (text ~= "" and text) or LocalPlayer.DisplayName
            elseif idx == 2 then
                ExpireLabel.Text = (text ~= "" and text) or LocalPlayer.Name
            end
        end,
        Parent = PlayerCardHolder,
    })

    local SettingsPage = Instance.new("Frame")
    SettingsPage.Size = UDim2.new(1, -151, 1, 0)
    SettingsPage.Position = UDim2.new(0, 151, 0, 0)
    SettingsPage.BackgroundTransparency = 1
    SettingsPage.Visible = false
    SettingsPage.ZIndex = 102
    SettingsPage.Parent = SettingsContent

    local STitle = Instance.new("TextLabel")
    STitle.Size = UDim2.new(1, -24, 0, 24)
    STitle.Position = UDim2.new(0, 12, 0, 8)
    STitle.BackgroundTransparency = 1
    STitle.Font = Enum.Font.Gotham
    STitle.Text = "UI设置"
    STitle.TextSize = 20
    STitle.TextXAlignment = Enum.TextXAlignment.Left
    STitle.TextColor3 = CurrentTheme.Text
    STitle.ZIndex = 103
    STitle.Parent = SettingsPage
    AddToRegistry(STitle, "TextColor3", "Text")

    local SDesc = Instance.new("TextLabel")
    SDesc.Size = UDim2.new(1, -24, 0, 16)
    SDesc.Position = UDim2.new(0, 12, 0, 28)
    SDesc.BackgroundTransparency = 1
    SDesc.Font = Enum.Font.Gotham
    SDesc.Text = "只有几个基础设置"
    SDesc.TextSize = 12
    SDesc.TextWrapped = true
    SDesc.TextTransparency = 0.6
    SDesc.TextXAlignment = Enum.TextXAlignment.Left
    SDesc.TextColor3 = CurrentTheme.Text
    SDesc.ZIndex = 103
    SDesc.Parent = SettingsPage
    AddToRegistry(SDesc, "TextColor3", "SubText")
    TextGradient:Skip(SDesc)

    local SettingsHeaderDivider = Instance.new("Frame")
    SettingsHeaderDivider.Size = UDim2.new(1, -24, 0, 1)
    SettingsHeaderDivider.Position = UDim2.new(0, 12, 0, 49)
    SettingsHeaderDivider.BackgroundColor3 = CurrentTheme.Stroke
    SettingsHeaderDivider.BackgroundTransparency = 0.55
    SettingsHeaderDivider.BorderSizePixel = 0
    SettingsHeaderDivider.ZIndex = 103
    SettingsHeaderDivider.Parent = SettingsPage
    AddToRegistry(SettingsHeaderDivider, "BackgroundColor3", "Stroke")

    local SettingsClip = Instance.new("Frame")
    SettingsClip.Name = "UISettingsContentClip"
    SettingsClip.Size = UDim2.new(1, 0, 1, -49)
    SettingsClip.Position = UDim2.new(0, 0, 0, 49)
    SettingsClip.BackgroundTransparency = 1
    SettingsClip.BorderSizePixel = 0
    SettingsClip.ClipsDescendants = true
    SettingsClip.ZIndex = 103
    SettingsClip.Parent = SettingsPage

    local SettingsScroll = Instance.new("ScrollingFrame")
    SettingsScroll.Name = "UISettingsScroll"
    SettingsScroll.Size = UDim2.new(1, -24, 1, -10)
    SettingsScroll.Position = UDim2.new(0, 12, 0, 10)
    SettingsScroll.BackgroundTransparency = 1
    SettingsScroll.BorderSizePixel = 0
    SettingsScroll.ScrollBarThickness = 3
    SettingsScroll.ScrollBarImageColor3 = CurrentTheme.Accent
    SettingsScroll.ScrollingDirection = Enum.ScrollingDirection.Y
    SettingsScroll.ScrollingEnabled = true
    SettingsScroll.Active = true
    SettingsScroll.ClipsDescendants = true
    SettingsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    SettingsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    SettingsScroll.ZIndex = 103
    SettingsScroll.Parent = SettingsClip

    local function MakeKeybind(parent, label, defaultValue, callback, yOffset)
        local Tile = Instance.new("Frame")
        Tile.Size = UDim2.new(1, -24, 0, 42)
        Tile.Position = UDim2.new(0, 12, 0, yOffset)
        Tile.BackgroundTransparency = 1
        Tile.BorderSizePixel = 0
        Tile.ZIndex = 103
        Tile.Parent = parent

        local Line = Instance.new("Frame")
        Line.Size = UDim2.new(1, -20, 0, 1)
        Line.Position = UDim2.new(0, 10, 1, -1)
        Line.BackgroundColor3 = CurrentTheme.Stroke
        Line.BackgroundTransparency = 0.65
        Line.BorderSizePixel = 0
        Line.ZIndex = 103
        Line.Parent = Tile
        AddToRegistry(Line, "BackgroundColor3", "Stroke")

        local Lbl = Instance.new("TextLabel")
        Lbl.Size = UDim2.new(1, -130, 0, 18)
        Lbl.Position = UDim2.new(0, 15, 0.5, -9)
        Lbl.BackgroundTransparency = 1
        Lbl.Font = Enum.Font.GothamMedium
        Lbl.Text = label
        Lbl.TextSize = 13
        Lbl.TextXAlignment = Enum.TextXAlignment.Left
        Lbl.TextTruncate = Enum.TextTruncate.AtEnd
        Lbl.TextColor3 = CurrentTheme.Text
        Lbl.ZIndex = 103
        Lbl.Parent = Tile
        AddToRegistry(Lbl, "TextColor3", "Text")

        local KeyBtn = Instance.new("TextButton")
        KeyBtn.Size = UDim2.new(0, 100, 0, 26)
        KeyBtn.Position = UDim2.new(1, -15, 0.5, 0)
        KeyBtn.AnchorPoint = Vector2.new(1, 0.5)
        KeyBtn.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
        KeyBtn.Text = ""
        KeyBtn.AutoButtonColor = false
        KeyBtn.ZIndex = 103
        KeyBtn.Parent = Tile
        Instance.new("UICorner", KeyBtn).CornerRadius = UDim.new(0, 5)

        local KeyStroke = Instance.new("UIStroke")
        KeyStroke.Thickness = 1
        KeyStroke.Transparency = 0.65
        KeyStroke.Color = CurrentTheme.Stroke
        KeyStroke.Parent = KeyBtn
        table.insert(ThemeListeners, function() KeyStroke.Color = CurrentTheme.Stroke end)

        local KeyLbl = Instance.new("TextLabel")
        KeyLbl.Size = UDim2.new(1, 0, 1, 0)
        KeyLbl.BackgroundTransparency = 1
        KeyLbl.Font = Enum.Font.GothamBold
        KeyLbl.TextSize = 12
        KeyLbl.TextColor3 = CurrentTheme.Text
        KeyLbl.ZIndex = 104
        KeyLbl.Parent = KeyBtn
        AddToRegistry(KeyLbl, "TextColor3", "Text")
        TextGradient:Skip(KeyLbl)

        local state = { Value = defaultValue, IsWaiting = false }
        local function Refresh()
            if state.Value and state.Value.Name then
                KeyLbl.Text = state.Value.Name
            else
                KeyLbl.Text = "无"
            end
        end
        Refresh()

        local inputConn
        Lifecycle.Track(KeyBtn.MouseEnter:Connect(function() Tween(Tile, {BackgroundTransparency = 0.65}, 0.15) end))
        Lifecycle.Track(KeyBtn.MouseLeave:Connect(function() Tween(Tile, {BackgroundTransparency = 1}, 0.15) end))
        Lifecycle.Track(KeyBtn.MouseButton1Click:Connect(function()
            if state.IsWaiting then return end
            state.IsWaiting = true
            KeyLbl.Text = "..."
            if inputConn then inputConn:Disconnect(); inputConn = nil end
            inputConn = Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
                if gpe then return end
                state.IsWaiting = false
                if inputConn then inputConn:Disconnect(); inputConn = nil end
                if input.UserInputType == Enum.UserInputType.Keyboard
                    and input.KeyCode.Name ~= "Unknown" then
                    state.Value = input.KeyCode
                    Refresh()
                    if callback then pcall(callback, input.KeyCode) end
                else
                    Refresh()
                end
            end))
        end))

        return state
    end

    local function MakeToggle(parent, label, defaultValue, callback, yOffset)
        local Tile = Instance.new("Frame")
        Tile.Size = UDim2.new(1, -24, 0, 42)
        Tile.Position = UDim2.new(0, 12, 0, yOffset)
        Tile.BackgroundTransparency = 1
        Tile.BorderSizePixel = 0
        Tile.ZIndex = 103
        Tile.Parent = parent

        local Line = Instance.new("Frame")
        Line.Size = UDim2.new(1, -20, 0, 1)
        Line.Position = UDim2.new(0, 10, 1, -1)
        Line.BackgroundColor3 = CurrentTheme.Stroke
        Line.BackgroundTransparency = 0.65
        Line.BorderSizePixel = 0
        Line.ZIndex = 103
        Line.Parent = Tile
        AddToRegistry(Line, "BackgroundColor3", "Stroke")

        local Lbl = Instance.new("TextLabel")
        Lbl.Size = UDim2.new(1, -75, 0, 18)
        Lbl.Position = UDim2.new(0, 15, 0.5, -9)
        Lbl.BackgroundTransparency = 1
        Lbl.Font = Enum.Font.GothamMedium
        Lbl.Text = label
        Lbl.TextSize = 13
        Lbl.TextXAlignment = Enum.TextXAlignment.Left
        Lbl.TextTruncate = Enum.TextTruncate.AtEnd
        Lbl.TextColor3 = CurrentTheme.Text
        Lbl.ZIndex = 103
        Lbl.Parent = Tile
        AddToRegistry(Lbl, "TextColor3", "Text")

        local Switch = Instance.new("Frame")
        Switch.Size = UDim2.new(0, 30, 0, 18)
        Switch.Position = UDim2.new(1, -41, 0.5, -9)
        Switch.BackgroundColor3 = defaultValue and CurrentTheme.Accent or Color3.fromRGB(10, 13, 21)
        Switch.BorderSizePixel = 0
        Switch.ZIndex = 103
        Switch.Parent = Tile
        Instance.new("UICorner", Switch).CornerRadius = UDim.new(1, 0)

        local SwStroke = Instance.new("UIStroke")
        SwStroke.Thickness = 1
        SwStroke.Transparency = defaultValue and 1 or 0.65
        SwStroke.Color = CurrentTheme.Stroke
        SwStroke.Parent = Switch

        local Dot = Instance.new("Frame")
        Dot.Size = UDim2.new(0, 16, 0, 16)
        Dot.Position = defaultValue and UDim2.new(1, -17, 0.5, -8) or UDim2.new(0, 1, 0.5, -8)
        Dot.BackgroundColor3 = Color3.new(1, 1, 1)
        Dot.BorderSizePixel = 0
        Dot.ZIndex = 104
        Dot.Parent = Switch
        Instance.new("UICorner", Dot).CornerRadius = UDim.new(1, 0)

        local state = { Value = defaultValue }

        table.insert(ThemeListeners, function()
            SwStroke.Color = CurrentTheme.Stroke
            if not state.Value then SwStroke.Transparency = 0.65 end
        end)

        local ClickBtn = Instance.new("TextButton")
        ClickBtn.Size = UDim2.new(1, 0, 1, 0)
        ClickBtn.BackgroundTransparency = 1
        ClickBtn.Text = ""
        ClickBtn.AutoButtonColor = false
        ClickBtn.ZIndex = 104
        ClickBtn.Parent = Tile

        local function ApplyUI(v)
            state.Value = v
            if v then
                Tween(Switch, {BackgroundColor3 = CurrentTheme.Accent}, 0.18)
                Tween(SwStroke, {Transparency = 1}, 0.18)
                Tween(Dot, {Position = UDim2.new(1, -17, 0.5, -8)}, 0.18)
            else
                Tween(Switch, {BackgroundColor3 = Color3.fromRGB(10, 13, 21)}, 0.18)
                Tween(SwStroke, {Transparency = 0.65}, 0.18)
                Tween(Dot, {Position = UDim2.new(0, 1, 0.5, -8)}, 0.18)
            end
        end

        Lifecycle.Track(ClickBtn.MouseEnter:Connect(function() Tween(Tile, {BackgroundTransparency = 0.65}, 0.15) end))
        Lifecycle.Track(ClickBtn.MouseLeave:Connect(function() Tween(Tile, {BackgroundTransparency = 1}, 0.15) end))

        Lifecycle.Track(ClickBtn.MouseButton1Click:Connect(function()
            ApplyUI(not state.Value)
            pcall(callback, state.Value)
        end))

        return state
    end

    local CompactSidebarState = { Value = false }
    local ApplyCompactSidebar

    MakeKeybind(SettingsScroll, "菜单绑定键", Keybind, function(KeyCode)
        Keybind = KeyCode
    end, 6)

    MakeToggle(SettingsScroll, "文字渐变", true, function(enabled)
        TextGradient:SetEnabled(enabled)
    end, 48)

    MakeToggle(SettingsScroll, "自定义光标", false, function(enabled)
        FengUI:SetCustomCursor(enabled)
    end, 90)

    MakeToggle(SettingsScroll, "紧凑侧栏", false, function(enabled)
        CompactSidebarState.Value = enabled
        if ApplyCompactSidebar then ApplyCompactSidebar(enabled, false) end
    end, 132)

    BuildColorPresetDropdown(SettingsScroll, SettingsPage, MainFrame, WindowGradient)

    BuildFrameStyleDropdown(SettingsScroll, SettingsPage, MainFrame)

    -- ===== 从新UI移植：背景切换、点击贴图、启动音效 =====
    if _G.KuanClickFxEnabled == nil then _G.KuanClickFxEnabled = true end
    if _G.KuanStartSoundEnabled == nil then _G.KuanStartSoundEnabled = true end

    local bgImage = Instance.new("ImageLabel")
    bgImage.Size = UDim2.new(1, 0, 1, 0)
    bgImage.BackgroundTransparency = 1
    bgImage.ZIndex = 0
    bgImage.Parent = MainFrame
    Instance.new("UICorner", bgImage).CornerRadius = UDim.new(0, SapphireStyle.Radius)

    local bgOptions = {
        ["默认背景"]     = "",
        ["猫羽雫背景"]   = "https://raw.githubusercontent.com/fgyhxrtm-ship-it/super-duper-octo-spork/refs/heads/main/mmexport1792866121556.webp",
        ["约翰多背景"]   = "https://raw.githubusercontent.com/fgyhxrtm-ship-it/super-duper-octo-spork/refs/heads/main/image_download_1792867023409.jpg",
        ["忧郁背景"]     = "https://raw.githubusercontent.com/fgyhxrtm-ship-it/super-duper-octo-spork/refs/heads/main/image_download_1792866652682%20(1).jpg",
    }

    -- 1. 背景图下拉框，放在原有设置的最下面 (Y=306)
    local bgFrame = Instance.new("Frame")
    bgFrame.Size = UDim2.new(1, -24, 0, 42)
    bgFrame.Position = UDim2.new(0, 12, 0, 258)
    bgFrame.BackgroundTransparency = 1
    bgFrame.Parent = SettingsScroll

    local bgLabel = Instance.new("TextLabel")
    bgLabel.Size = UDim2.new(1, -130, 0, 18)
    bgLabel.Position = UDim2.new(0, 15, 0.5, -9)
    bgLabel.BackgroundTransparency = 1
    bgLabel.Font = Enum.Font.GothamMedium
    bgLabel.Text = "切换背景图"
    bgLabel.TextSize = 13
    bgLabel.TextXAlignment = Enum.TextXAlignment.Left
    bgLabel.TextColor3 = CurrentTheme.Text
    bgLabel.Parent = bgFrame

    local bgBtn = Instance.new("TextButton")
    bgBtn.Size = UDim2.new(0, 100, 0, 26)
    bgBtn.Position = UDim2.new(1, -15, 0.5, 0)
    bgBtn.AnchorPoint = Vector2.new(1, 0.5)
    bgBtn.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
    bgBtn.Text = ""
    bgBtn.AutoButtonColor = false
    bgBtn.Parent = bgFrame
    Instance.new("UICorner", bgBtn).CornerRadius = UDim.new(0, 5)

    local bgValueLbl = Instance.new("TextLabel")
    bgValueLbl.Size = UDim2.new(1, -10, 1, 0)
    bgValueLbl.Position = UDim2.new(0, 8, 0, 0)
    bgValueLbl.BackgroundTransparency = 1
    bgValueLbl.Font = Enum.Font.GothamBold
    bgValueLbl.TextSize = 11
    bgValueLbl.TextXAlignment = Enum.TextXAlignment.Left
    bgValueLbl.TextColor3 = CurrentTheme.Text
    bgValueLbl.Text = "默认背景"
    bgValueLbl.Parent = bgBtn

    local menu = Instance.new("Frame")
    menu.Size = UDim2.new(0, 190, 0, 4 * 30 + 8)
    menu.BackgroundColor3 = CurrentTheme.Main
    menu.BorderSizePixel = 0
    menu.Visible = false
    menu.ZIndex = 220
    menu.Parent = MainFrame
    Instance.new("UICorner", menu).CornerRadius = UDim.new(0, 8)
    local list = Instance.new("UIListLayout")
    list.Parent = menu

    local isOpen = false
    local options = {"默认背景", "猫羽雫背景", "约翰多背景", "忧郁背景"}
    for _, opt in ipairs(options) do
        local row = Instance.new("TextButton")
        row.Size = UDim2.new(1, 0, 0, 30)
        row.BackgroundTransparency = 0.6
        row.BackgroundColor3 = CurrentTheme.Main
        row.Text = ""
        row.Parent = menu
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -20, 1, 0)
        lbl.Position = UDim2.new(0, 10, 0, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamMedium
        lbl.Text = opt
        lbl.TextSize = 12
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextColor3 = CurrentTheme.Text
        lbl.Parent = row
        row.MouseButton1Click:Connect(function()
            bgValueLbl.Text = opt
            menu.Visible = false
            isOpen = false
            local url = bgOptions[opt]
            if not url or url == "" then
                bgImage.Visible = false
                WindowGradient.Enabled = true
            else
                WindowGradient.Enabled = false
                task.spawn(function()
                    local asset = MediaManager:Image(url)
                    if asset and asset ~= "" then
                        bgImage.Visible = true
                        bgImage.Image = asset
                    else
                        bgImage.Visible = false
                        WindowGradient.Enabled = true
                    end
                end)
            end
        end)
    end

    bgBtn.MouseButton1Click:Connect(function()
        if isOpen then
            menu.Visible = false
            isOpen = false
        else
            local abs = bgBtn.AbsolutePosition
            menu.Position = UDim2.fromOffset(abs.X - 90, abs.Y + 30)
            menu.Visible = true
            isOpen = true
        end
    end)

    -- 2. 两个开关，排在背景图下面
    MakeToggle(SettingsScroll, "点击屏幕贴图", _G.KuanClickFxEnabled, function(enabled)
        _G.KuanClickFxEnabled = enabled
    end, 300)

    MakeToggle(SettingsScroll, "启动音效", _G.KuanStartSoundEnabled, function(enabled)
        _G.KuanStartSoundEnabled = enabled
    end, 342)

    -- 点击贴图与启动音效功能接线
    -- 可替换为自己的 Roblox 图片资源 ID
    local KUAN_CLICK_IMAGE = "rbxassetid://6031094678"
    local KUAN_START_SOUND = "rbxasset://sounds/electronicpingshort.wav"
    local KUAN_CLICK_SIZE = 76
    local KUAN_CLICK_LIFETIME = 0.42
    local clickFxGui = Instance.new("ScreenGui")
    clickFxGui.Name = "KuanClickEffectGui"
    clickFxGui.IgnoreGuiInset = true
    clickFxGui.ResetOnSpawn = false
    clickFxGui.DisplayOrder = 100000
    clickFxGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    pcall(function() clickFxGui.Parent = CoreGui end)
    if not clickFxGui.Parent then
        clickFxGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end

    local function playKuanSound(soundId, volume, speed)
        local sound = Instance.new("Sound")
        sound.SoundId = soundId
        sound.Volume = volume or 0.45
        sound.PlaybackSpeed = speed or 1
        sound.Parent = game:GetService("SoundService")
        sound:Play()
        task.delay(3, function()
            if sound and sound.Parent then sound:Destroy() end
        end)
    end

    local function showKuanClickImage(position)
        if not _G.KuanClickFxEnabled then return end
        local image = Instance.new("ImageLabel")
        image.Name = "KuanClickImage"
        image.AnchorPoint = Vector2.new(0.5, 0.5)
        image.Position = UDim2.fromOffset(position.X, position.Y)
        image.Size = UDim2.fromOffset(KUAN_CLICK_SIZE, KUAN_CLICK_SIZE)
        image.BackgroundTransparency = 1
        image.Image = KUAN_CLICK_IMAGE
        image.ImageTransparency = 0.08
        image.ZIndex = 10
        image.Parent = clickFxGui
        local tween = TweenService:Create(image,
            TweenInfo.new(KUAN_CLICK_LIFETIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            {Size = UDim2.fromOffset(KUAN_CLICK_SIZE * 1.75, KUAN_CLICK_SIZE * 1.75),
             ImageTransparency = 1, Rotation = 35})
        tween:Play()
        tween.Completed:Connect(function()
            if image then image:Destroy() end
        end)
    end

    UserInputService.InputBegan:Connect(function(input, processed)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            showKuanClickImage(input.Position)
        end
    end)

    if _G.KuanStartSoundEnabled then
        task.delay(0.25, function()
            if clickFxGui and clickFxGui.Parent then
                playKuanSound(KUAN_START_SOUND, 0.45, 1)
            end
        end)
    end
    -- ===== 移植功能结束 =====

    local CustPage = Instance.new("Frame")
    CustPage.Size = UDim2.new(1, -151, 1, 0)
    CustPage.Position = UDim2.new(0, 151, 0, 0)
    CustPage.BackgroundTransparency = 1
    CustPage.Visible = false
    CustPage.ZIndex = 102
    CustPage.Parent = SettingsContent

    local DESIGN_ACCENT = CurrentTheme.Accent or Color3.fromRGB(80, 140, 255)
    local DESIGN_PANEL = Color3.fromRGB(5, 11, 20)
    local DESIGN_CARD = Color3.fromRGB(9, 17, 29)
    local DESIGN_HOVER = Color3.fromRGB(16, 29, 45)
    local DESIGN_LINE = Color3.fromRGB(28, 42, 58)

    local CustTitle = Instance.new("TextLabel")
    CustTitle.Size = UDim2.new(1, -24, 0, 24)
    CustTitle.Position = UDim2.new(0, 12, 0, 8)
    CustTitle.BackgroundTransparency = 1
    CustTitle.Font = Enum.Font.Gotham
    CustTitle.Text = "特效设置"
    CustTitle.TextSize = 20
    CustTitle.TextXAlignment = Enum.TextXAlignment.Left
    CustTitle.TextColor3 = CurrentTheme.Text
    CustTitle.ZIndex = 103
    CustTitle.Parent = CustPage
    AddToRegistry(CustTitle, "TextColor3", "Text")

    local CustDesc = Instance.new("TextLabel")
    CustDesc.Size = UDim2.new(1, -24, 0, 16)
    CustDesc.Position = UDim2.new(0, 12, 0, 28)
    CustDesc.BackgroundTransparency = 1
    CustDesc.Font = Enum.Font.Gotham
    CustDesc.Text = "选择视觉效果"
    CustDesc.TextSize = 12
    CustDesc.TextWrapped = true
    CustDesc.TextTransparency = 0.6
    CustDesc.TextXAlignment = Enum.TextXAlignment.Left
    CustDesc.TextColor3 = CurrentTheme.Text
    CustDesc.ZIndex = 103
    CustDesc.Parent = CustPage
    AddToRegistry(CustDesc, "TextColor3", "SubText")
    TextGradient:Skip(CustDesc)

    local CustHeaderDivider = Instance.new("Frame")
    CustHeaderDivider.Size = UDim2.new(1, -24, 0, 1)
    CustHeaderDivider.Position = UDim2.new(0, 12, 0, 49)
    CustHeaderDivider.BackgroundColor3 = CurrentTheme.Stroke
    CustHeaderDivider.BackgroundTransparency = 0.55
    CustHeaderDivider.BorderSizePixel = 0
    CustHeaderDivider.ZIndex = 103
    CustHeaderDivider.Parent = CustPage
    AddToRegistry(CustHeaderDivider, "BackgroundColor3", "Stroke")

local fireImage = "rbxassetid://79479663112923"
local function fireNoise(seed) return (math.sin(seed * 12.9898 + 78.233) * 43758.5453) % 1 end
local function fireGradient(object, colors, rotation)
    local g = Instance.new("UIGradient")
    g.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, colors[1]),
        ColorSequenceKeypoint.new(0.5, colors[2]),
        ColorSequenceKeypoint.new(1, colors[3]),
    })
    g.Rotation = rotation or 90
    g.Parent = object
    return g
end
local function loadFireAsset()
    local customAsset = getcustomasset or getsynasset
    if type(customAsset) ~= "function" or type(writefile) ~= "function" then return end
    local function valid(body)
        return type(body) == "string" and #body == 1172326
            and body:sub(1, 8) == "\137PNG\13\10\26\10"
            and body:sub(13, 16) == "IHDR" and body:sub(-8, -5) == "IEND"
    end
    if type(isfile) == "function" and type(readfile) == "function" then
        local ok, body = pcall(function()
            if isfile(fireAssetFile) then return readfile(fireAssetFile) end
        end)
        if ok and valid(body) then
            local registered, uri = pcall(customAsset, fireAssetFile)
            if registered and type(uri) == "string" and uri ~= "" then fireImage = uri end
        end
    end
    if fireImage == "" then
        for attempt = 1, 2 do
            if not ScreenGui.Parent then return end
            local ok, body = pcall(function() return game:HttpGet(fireAssetUrl) end)
            if ok and valid(body) then
                local wrote = pcall(writefile, fireAssetFile, body)
                if wrote then
                    local registered, uri = pcall(customAsset, fireAssetFile)
                    if registered and type(uri) == "string" and uri ~= "" then
                        fireImage = uri
                        break
                    end
                end
            end
            if attempt == 1 then task.wait(0.6) end
        end
    end
end
task.spawn(loadFireAsset)

    local CustClip = Instance.new("Frame")
    CustClip.Name = "EffectContentClip"
    CustClip.Size = UDim2.new(1, 0, 1, -49)
    CustClip.Position = UDim2.new(0, 0, 0, 49)
    CustClip.BackgroundTransparency = 1
    CustClip.BorderSizePixel = 0
    CustClip.ClipsDescendants = true
    CustClip.ZIndex = 103
    CustClip.Parent = CustPage

    local FxHolder = Instance.new("ScrollingFrame")
    FxHolder.Name = "EffectCardHolder"
    FxHolder.Size = UDim2.new(1, -24, 1, -10)
    FxHolder.Position = UDim2.new(0, 12, 0, 10)
    FxHolder.BackgroundTransparency = 1
    FxHolder.BorderSizePixel = 0
    FxHolder.ClipsDescendants = true
    FxHolder.ScrollBarThickness = 3
    FxHolder.ScrollBarImageColor3 = DESIGN_ACCENT
    FxHolder.ScrollingDirection = Enum.ScrollingDirection.Y
    FxHolder.ScrollingEnabled = true
    FxHolder.Active = true
    FxHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
    FxHolder.CanvasSize = UDim2.new(0, 0, 0, 0)
    FxHolder.ZIndex = 103
    FxHolder.Parent = CustClip

    local FxGridContainer = Instance.new("Frame")
    FxGridContainer.Name = "CenteredEffectGrid"
    FxGridContainer.Size = UDim2.new(1, 0, 0, 0)
    FxGridContainer.Position = UDim2.new(0, 0, 0, 0)
    FxGridContainer.AnchorPoint = Vector2.new(0, 0)
    FxGridContainer.AutomaticSize = Enum.AutomaticSize.Y
    FxGridContainer.BackgroundTransparency = 1
    FxGridContainer.BorderSizePixel = 0
    FxGridContainer.Parent = FxHolder

    local FxGrid = Instance.new("UIGridLayout")
    FxGrid.CellSize = UDim2.new(1/3, -6, 0, 88)
    FxGrid.CellPadding = UDim2.new(0, 8, 0, 8)
    FxGrid.FillDirection = Enum.FillDirection.Horizontal
    FxGrid.FillDirectionMaxCells = 3
    FxGrid.SortOrder = Enum.SortOrder.LayoutOrder
    FxGrid.Parent = FxGridContainer
    Lifecycle.Track(FxGrid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        local contentHeight = FxGrid.AbsoluteContentSize.Y + 8
        FxGridContainer.Size = UDim2.new(1, 0, 0, contentHeight)
        FxHolder.CanvasSize = UDim2.new(0, 0, 0, contentHeight)
    end))
    local FxPreviewItems = {}
    local FxPreviewColors = {
        matrix = Color3.fromRGB(45, 255, 135), rain = Color3.fromRGB(105, 190, 255),
        sakura = Color3.fromRGB(255, 135, 190), stars = Color3.fromRGB(175, 150, 255),
        snow = Color3.fromRGB(220, 245, 255), glitch = Color3.fromRGB(255, 70, 145),
        fire = Color3.fromRGB(50, 150, 255),
    }
    local FxGlyphs = {"ア", "カ", "サ", "タ", "ナ", "ハ", "マ", "ヤ", "0", "1", "7", "#", "%"}
    local FxSparkles = {"✦", "✧", "★", "✺", "✶"}
    local function CreateFxViewport(parent, key)

        local viewport = Instance.new("Frame")
        viewport.Name = "LiveEffectPreview"
        viewport.Size = UDim2.new(1, -12, 0, 54)
        viewport.Position = UDim2.new(0, 6, 0, 6)
        viewport.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
        viewport.BorderSizePixel = 0
        viewport.ClipsDescendants = true
        viewport.Active = false
        viewport.ZIndex = 105
        viewport.Parent = parent
        Instance.new("UICorner", viewport).CornerRadius = UDim.new(0, 7)
        local outline = Instance.new("UIStroke")
        outline.Color = FxPreviewColors[key] or DESIGN_ACCENT
        outline.Transparency = 0.4
        outline.Thickness = 1
        outline.Parent = viewport
        table.insert(FxPreviewItems, {Frame = viewport, Key = key, Timer = 0, SpawnTimer = 0})
        return viewport
    end
    local function addPreviewParticle(item, kind)
    local frame = item.Frame
    if not frame or not frame.Parent then return end
    local key = item.Key
    local w, h = frame.AbsoluteSize.X, frame.AbsoluteSize.Y
    if w < 20 or h < 20 then return end
    local particleClass = (kind == "glyph" or kind == "spark") and "TextLabel" or "Frame"
    local particle = Instance.new(particleClass)
    particle.BorderSizePixel = 0
    particle.BackgroundTransparency = 1
    particle.ZIndex = 107
    if kind == "glyph" then
        particle.Size = UDim2.fromOffset(10, 13)
        particle.Font = Enum.Font.Code
        particle.TextSize = 10
        particle.Text = FxGlyphs[math.random(#FxGlyphs)]
        particle.TextColor3 = math.random() < 0.25 and Color3.fromRGB(220,255,220) or FxPreviewColors[key]
        particle.TextTransparency = math.random(5, 35) / 100
    elseif kind == "spark" then
        local n = math.random(10, 16)
        particle.Size = UDim2.fromOffset(n, n)
        particle.Font = Enum.Font.SourceSansBold
        particle.TextSize = n
        particle.Text = FxSparkles[math.random(#FxSparkles)]
        particle.TextColor3 = ({Color3.fromRGB(255,223,128), Color3.fromRGB(255,255,255), FxPreviewColors[key]})[math.random(3)]
        particle.TextTransparency = 0.1
    else
        local color = FxPreviewColors[key] or Color3.fromRGB(255,255,255) 
        if key == "rain" then
            particle.Size = UDim2.fromOffset(2, math.random(9, 16))
            particle.BackgroundColor3 = Color3.fromRGB(195, 225, 255)
            particle.BackgroundTransparency = 0.25
            particle.Rotation = -22
        elseif key == "sakura" then
            particle.Size = UDim2.fromOffset(math.random(6, 9), math.random(4, 7))
            particle.BackgroundColor3 = ({Color3.fromRGB(255,183,197), Color3.fromRGB(255,209,220), Color3.fromRGB(248,200,220)})[math.random(3)]
            particle.BackgroundTransparency = 0.12
            Instance.new("UICorner", particle).CornerRadius = UDim.new(0.6, 0)
        elseif key == "snow" then
            local n = math.random(2, 4)
            particle.Size = UDim2.fromOffset(n, n)
            particle.BackgroundColor3 = Color3.fromRGB(245, 250, 255)
            particle.BackgroundTransparency = 0.12
            Instance.new("UICorner", particle).CornerRadius = UDim.new(1, 0)
        elseif key == "fire" then

            local n = math.random(4, 10)
            particle.Size = UDim2.fromOffset(n, n * 1.5)
            particle.BackgroundColor3 = ({Color3.fromRGB(160, 230, 255), Color3.fromRGB(50, 150, 255), Color3.fromRGB(20, 60, 200)})[math.random(3)]
            particle.BackgroundTransparency = math.random(20, 60) / 100
            Instance.new("UICorner", particle).CornerRadius = UDim.new(1, 0)
        else

            particle.Size = UDim2.fromOffset(math.random(18, math.max(20, math.floor(w * 0.75))), math.random(2, 5))
            particle.BackgroundColor3 = ({Color3.fromRGB(0,255,240), Color3.fromRGB(255,0,115), Color3.fromRGB(255,230,0), color})[math.random(4)]
            particle.BackgroundTransparency = 0.12
        end
    end
    local x = math.random(0, math.max(0, math.floor(w - 12)))
    local y = (key == "stars" or key == "glitch") and math.random(8, math.max(8, math.floor(h - 18))) or -16

    if key == "fire" then
        y = h + 10
    end

    particle.Position = UDim2.fromOffset(x, y)
    particle.Parent = frame
    local duration = key == "glitch" and (0.16 + math.random() * 0.18) or (1.0 + math.random() * 1.5)
    local goal = {}
    if key == "stars" then
        goal.Position = UDim2.fromOffset(x + math.random(-4, 4), y - math.random(3, 10))
        goal.TextTransparency = 1
    elseif key == "glitch" then
        goal.Position = UDim2.fromOffset(x + math.random(-12, 12), y)
        goal.BackgroundTransparency = 1
    elseif key == "fire" then

        goal.Position = UDim2.fromOffset(x + math.random(-15, 15), y - math.random(30, 60))
        goal.Size = UDim2.fromOffset(1, 1)
        goal.BackgroundTransparency = 1
    else
        goal.Position = UDim2.fromOffset(math.clamp(x + math.random(-12, 12), 0, math.max(0, math.floor(w - 12))), h + 8)
        if particle:IsA("TextLabel") then goal.TextTransparency = 1 else goal.BackgroundTransparency = 1 end
    end
    local tween = TweenService:Create(particle, TweenInfo.new(duration, Enum.EasingStyle.Linear), goal)
    tween:Play()
    Lifecycle.Track(tween.Completed:Connect(function() if particle and particle.Parent then particle:Destroy() end end))
end
    local FxPreviewConn = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
    for i = #FxPreviewItems, 1, -1 do
        local item = FxPreviewItems[i]
        if not item.Frame or not item.Frame.Parent then
            table.remove(FxPreviewItems, i)
        else
            item.Timer += dt
            item.SpawnTimer += dt

            local interval = item.Key == "matrix" and 0.075 or item.Key == "rain" and 0.055 or item.Key == "sakura" and 0.18 or item.Key == "stars" and 0.12 or item.Key == "snow" and 0.09 or item.Key == "fire" and 0.05 or 0.065
            if item.SpawnTimer >= interval then
                item.SpawnTimer = 0

                local count = item.Key == "glitch" and math.random(1, 3) or (item.Key == "rain" or item.Key == "fire") and 2 or 1
                for _ = 1, count do
                    local kind = item.Key == "matrix" and "glyph" or item.Key == "stars" and "spark" or "shape"
                    addPreviewParticle(item, kind)
                end
            end

            if item.Key == "glitch" and math.random() < 0.025 then
                item.Frame.BackgroundColor3 = Color3.fromRGB(24, 30, 45)
            else
                item.Frame.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
            end
        end
    end
end))

    local EffectState    = { matrix=false, rain=false, sakura=false, stars=false, snow=false, glitch=false, fire=false}
    local EffectContainers = {}
    local EffectConns      = {}

    local function StopEffect(key)
        if EffectConns[key] then EffectConns[key]:Disconnect(); EffectConns[key] = nil end
        if EffectContainers[key] then EffectContainers[key]:Destroy(); EffectContainers[key] = nil end
    end

local function StartEffect(key)
    StopEffect(key)

if key == "fire" then

        local fireHost = Instance.new("Frame")
        fireHost.Name = "FengUI_OuterFire"
        fireHost.BackgroundTransparency = 1
        fireHost.BorderSizePixel = 0
        fireHost.ClipsDescendants = false
        fireHost.Active = false
        fireHost.ZIndex = MainFrame.ZIndex

        fireHost.AnchorPoint = MainFrame.AnchorPoint
        fireHost.Position = MainFrame.Position
        fireHost.Size = MainFrame.Size
        fireHost.Parent = ScreenGui
        EffectContainers[key] = fireHost

        local fireScale = Instance.new("UIScale")
        fireScale.Parent = fireHost

local fireLightBlue = Color3.fromRGB(160, 230, 255)
local fireBlue = Color3.fromRGB(50, 150, 255)
local fireDeepBlue = Color3.fromRGB(20, 60, 200)
        local perimeter = {10, 7, 10, 7}
        local roots, wisps, embers = {}, {}, {}

        local function fireImageLabel(parent, name)
    local image = Instance.new("ImageLabel")
    image.Name = name
    image.BackgroundTransparency = 1
    image.BorderSizePixel = 0
    image.Image = fireImage
    image.ScaleType = Enum.ScaleType.Stretch
    image.AnchorPoint = Vector2.new(0.5, 1)
    image.Active = false
    image.ZIndex = 1
    image.Parent = parent
    return image
end

        for side, count in ipairs(perimeter) do
            for i = 1, count do
                local fraction = (i - 0.5) / count
                local seed = (#roots + 1) * 1.713
                local root = Instance.new("Frame")
                root.Name = "FireRoot"
                root.BackgroundTransparency = 1
                root.BorderSizePixel = 0
                root.Size = UDim2.fromOffset(1, 1)
                root.ZIndex = 1
                root.Parent = fireHost
                local layers = {}
                for layer = 1, 2 do
                    local image = fireImageLabel(root, layer == 1 and "FireVeil" or "FireBody")
                    local wash = fireGradient(image, {fireLightBlue:Lerp(Color3.fromRGB(200, 240, 255), 0.35), fireBlue, fireDeepBlue}, 90)
                    wash.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 0.30),
                        NumberSequenceKeypoint.new(0.2, 0.02),
                        NumberSequenceKeypoint.new(0.78, 0),
                        NumberSequenceKeypoint.new(1, 1),
                    })
                    image.ImageTransparency = 1
                    layers[layer] = image
                end
                local core = fireImageLabel(root, "FireCore")
                local coreLight = fireGradient(core, {fireDeepBlue, fireBlue, Color3.fromRGB(235, 250, 255)}, 90)
                coreLight.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0.2),
                    NumberSequenceKeypoint.new(0.35, 0),
                    NumberSequenceKeypoint.new(0.78, 0),
                    NumberSequenceKeypoint.new(1, 1),
                })
                core.ImageTransparency = 1
                roots[#roots + 1] = {node = root, layers = layers, core = core, seed = seed, fraction = fraction, side = side, height = 0.85 + fireNoise(seed) * 0.29}
            end
        end
        for i = 1, 8 do
            local image = fireImageLabel(fireHost, "RisingFireWisp")
            fireGradient(image, {fireLightBlue, fireBlue, fireDeepBlue}, 90)
            image.ImageTransparency = 1
            wisps[i] = {node = image, seed = i * 1.391, rate = 0.53 + fireNoise(i) * 0.17}
        end
        for i = 1, 12 do
            local ember = Instance.new("Frame")
            ember.Name = "RisingFireEmber"
            ember.Size = UDim2.fromOffset(1.5, 3.5)
            ember.AnchorPoint = Vector2.new(0.5, 0.5)
            ember.BackgroundColor3 = i % 2 == 0 and fireLightBlue or fireBlue
            ember.BackgroundTransparency = 1
            ember.BorderSizePixel = 0
            ember.ZIndex = 2
            ember.Parent = fireHost
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = ember
            embers[i] = {node = ember, seed = i * 0.713, rate = 0.38 + fireNoise(i + 6) * 0.22}
        end

        local fireClock = 0
        EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
            if not ScreenGui.Parent then StopEffect(key); return end
            fireClock += dt

            fireHost.Position = MainFrame.Position
            fireHost.AnchorPoint = MainFrame.AnchorPoint
            fireHost.Size = MainFrame.Size
            fireScale.Scale = FitScale.Scale
            fireHost.Visible = MainFrame.Visible and WindowScale.Value > 0.12

            if not fireHost.Visible then return end

            local width = fireHost.AbsoluteSize.X
            local height = fireHost.AbsoluteSize.Y
            if width < 40 or height < 40 then return end

            for _, p in ipairs(roots) do
                local baseX, baseY, flameWidth, flameHeight
                if p.side == 1 or p.side == 3 then
                    baseX = width * p.fraction
                    baseY = p.side == 1 and 4 or height + 4
                    flameWidth = math.clamp(width / perimeter[p.side] * 1.4, 18, 66)
                    flameHeight = (p.side == 1 and 64 or 55) * p.height
                else
                    baseX = p.side == 2 and width + 2 or -2
                    baseY = height * p.fraction
                    flameWidth = 38
                    flameHeight = math.clamp(height / perimeter[p.side] * 1.45, 66, 92) * p.height
                end
                p.node.Position = UDim2.fromOffset(baseX, baseY)
                for layer, image in ipairs(p.layers) do
                    local age = (fireClock * (0.61 + fireNoise(p.seed) * 0.18) + p.seed + (layer - 1) * 0.5) % 1
                    local envelope = math.sin(age * math.pi) ^ 2
                    local bend = math.sin(fireClock * 2.5 + p.seed) * 2 + math.sin(fireClock * 4.3 - p.seed) * 0.7
                    image.Position = UDim2.fromOffset(bend + math.sin(age * math.pi) * (layer == 1 and -3 or 3), -age * 5)
                    image.Size = UDim2.fromOffset(flameWidth * (1.1 - age * 0.2), flameHeight * (0.73 + age * 0.53))
                    image.Rotation = bend * (layer == 1 and -1.5 or 2)
                    image.ImageTransparency = 1 - envelope * 0.87
                end
                p.core.Position = UDim2.fromOffset(math.sin(fireClock * 3 - p.seed) * 1.5, 0)
                p.core.Size = UDim2.fromOffset(flameWidth * 0.63, flameHeight * 0.76)
                p.core.Rotation = math.sin(fireClock * 2.6 + p.seed) * 3
                p.core.ImageTransparency = 0.64 - 0.12 * math.sin(fireClock * 3.1 + p.seed) ^ 2
            end
            for _, p in ipairs(wisps) do
                local age = (fireClock * p.rate + p.seed) % 1
                local envelope = math.sin(age * math.pi) ^ 2
                local side = math.floor(p.seed * 10) % 3
                local x = -5 + (width + 10) * fireNoise(p.seed) + math.sin(age * 4 + p.seed) * 5 * age
                local y = height - 10 - age * (height + 48)
                if side == 0 then y = 3 - age * 60
                else
                    x = side == 1 and -8 or width + 8
                    y = height * fireNoise(p.seed + 2) - age * 62
                end
                p.node.Position = UDim2.fromOffset(x, y)
                p.node.Size = UDim2.fromOffset(30 * (1 - age * 0.38), 42 + age * 13)
                p.node.Rotation = math.sin(fireClock * 2 + p.seed) * 7
                p.node.ImageTransparency = 1 - envelope * 0.66
            end
            for _, p in ipairs(embers) do
                local age = (fireClock * p.rate + p.seed) % 1
                local side = math.floor(p.seed * 10) % 3
                local x = -8 + (width + 16) * fireNoise(p.seed + 4) + math.sin(age * 5 + p.seed) * 4
                local y = height - 5 - age * (height + 54)
                if side == 0 then y = -8 - age * 48
                else
                    x = (side == 1 and -11 or width + 11) + math.sin(age * 5 + p.seed) * 3
                    y = height * fireNoise(p.seed + 5) - age * 64
                end
                p.node.Position = UDim2.fromOffset(x, y)
                p.node.BackgroundTransparency = 1 - math.sin(age * math.pi) ^ 2 * 0.62
            end
        end))
        return
    end
        local container = Instance.new("Frame")
        container.Name = "UIEffect_" .. key
        container.BackgroundTransparency = 1
        container.Size = UDim2.new(1, 0, 1, 0)
        container.ClipsDescendants = true
        container.ZIndex = 150
        container.Parent = MainFrame
        EffectContainers[key] = container
        local size = MainFrame.AbsoluteSize
        if size.X <= 0 or size.Y <= 0 then
            RunService.Heartbeat:Wait()
            size = MainFrame.AbsoluteSize
        end
        if size.X <= 0 or size.Y <= 0 then
            size = Vector2.new(500, 299)
        end

        if key == "matrix" then
            local GLYPHS = {
                "ア","イ","ウ","エ","オ","カ","キ","ク","ケ","コ",
                "サ","シ","ス","セ","ソ","タ","チ","ツ","テ","ト",
                "ナ","ニ","ヌ","ネ","ノ","ハ","ヒ","フ","ヘ","ホ",
                "0","1","2","3","4","5","6","7","8","9","X","Z","#","%","*","&"
            }
            local t = 0
            EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not container.Parent then StopEffect(key); return end
                t += dt
                if t < 0.04 then return end
                t = 0
                for _ = 1, 2 do
                    local label = Instance.new("TextLabel")
                    label.Size = UDim2.new(0, 14, 0, 14)
                    label.BackgroundTransparency = 1
                    label.Font = Enum.Font.Code
                    label.TextSize = 12
                    label.Text = GLYPHS[math.random(#GLYPHS)]
                    label.ZIndex = 151
                    if math.random() < 0.20 then
                        label.TextColor3 = Color3.fromRGB(220, 255, 220)
                        label.TextTransparency = 0.05
                    else
                        label.TextColor3 = Color3.fromRGB(0, 255, 100)
                        label.TextTransparency = math.random(15, 35) / 100
                    end
                    local colStep = 14
                    local colIndex = math.random(0, math.max(1, math.floor(size.X / colStep) - 1))
                    local startX = colIndex * colStep + 2
                    label.Position = UDim2.new(0, startX, 0, -15)
                    label.Parent = container
                    local tw = TweenService:Create(label,
                        TweenInfo.new(math.random(140, 250) / 100, Enum.EasingStyle.Linear),
                        { Position = UDim2.new(0, startX, 0, size.Y + 15), TextTransparency = 1 })
                    tw:Play()
                    Lifecycle.Track(tw.Completed:Connect(function() label:Destroy() end))
                end
            end))

        elseif key == "rain" then
            EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function()
                if not container.Parent then StopEffect(key); return end
                for _ = 1, 2 do
                    local drop = Instance.new("Frame")
                    drop.Size = UDim2.new(0, 1, 0, math.random(12, 22))
                    drop.BackgroundColor3 = Color3.fromRGB(200, 225, 255)
                    drop.BackgroundTransparency = math.random(35, 65) / 100
                    drop.BorderSizePixel = 0
                    drop.Rotation = -25
                    drop.ZIndex = 151
                    local startX = math.random(-50, math.floor(size.X))
                    drop.Position = UDim2.new(0, startX, 0, -20)
                    drop.Parent = container
                    local tw = TweenService:Create(drop,
                        TweenInfo.new(math.random(30, 50) / 100, Enum.EasingStyle.Linear),
                        {
                            Position = UDim2.new(0, startX + (size.Y * 0.45), 0, size.Y + 30),
                            BackgroundTransparency = 1
                        })
                    tw:Play()
                    Lifecycle.Track(tw.Completed:Connect(function() drop:Destroy() end))
                end
            end))

        elseif key == "sakura" then
            local PETAL_COLORS = {
                Color3.fromRGB(255, 183, 197), Color3.fromRGB(255, 192, 203),
                Color3.fromRGB(255, 209, 220), Color3.fromRGB(248, 200, 220),
                Color3.fromRGB(255, 105, 180),
            }
            local t = 0
            EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not container.Parent then StopEffect(key); return end
                t += dt
                if t < 0.12 then return end
                t = 0
                local petal = Instance.new("Frame")
                petal.Size = UDim2.new(0, math.random(8, 14), 0, math.random(12, 18))
                petal.BackgroundColor3 = PETAL_COLORS[math.random(#PETAL_COLORS)]
                petal.BackgroundTransparency = math.random(10, 35) / 100
                petal.BorderSizePixel = 0
                petal.Rotation = math.random(0, 360)
                petal.ZIndex = 151
                Instance.new("UICorner", petal).CornerRadius = UDim.new(0.6, 0)
                local startX = math.random(-30, math.floor(size.X + 30))
                petal.Position = UDim2.new(0, startX, 0, -20)
                petal.Parent = container
                local spin = (math.random() > 0.5 and 1 or -1) * math.random(180, 540)
                local tw = TweenService:Create(petal,
                    TweenInfo.new(math.random(350, 600) / 100, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
                    {
                        Position = UDim2.new(0, startX + math.random(-80, 100), 0, size.Y + 25),
                        Rotation = petal.Rotation + spin,
                        BackgroundTransparency = 1
                    })
                tw:Play()
                Lifecycle.Track(tw.Completed:Connect(function() petal:Destroy() end))
            end))

        elseif key == "stars" then
            local SPARKLE_ICONS = { "✦", "✧", "★", "✨", "✺", "✶" }
            local SPARKLE_COLORS = {
                Color3.fromRGB(255, 223, 128), Color3.fromRGB(255, 255, 255),
                Color3.fromRGB(200, 230, 255), Color3.fromRGB(255, 192, 230),
                Color3.fromRGB(220, 180, 255),
            }
            local t = 0
            EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not container.Parent then StopEffect(key); return end
                t += dt
                if t < 0.08 then return end
                t = 0
                local baseSize = math.random(10, 18)
                local label = Instance.new("TextLabel")
                label.Size = UDim2.new(0, baseSize, 0, baseSize)
                label.BackgroundTransparency = 1
                label.Font = Enum.Font.SourceSansBold
                label.TextSize = baseSize
                label.Text = SPARKLE_ICONS[math.random(#SPARKLE_ICONS)]
                label.TextColor3 = SPARKLE_COLORS[math.random(#SPARKLE_COLORS)]
                label.TextTransparency = 1
                label.Rotation = math.random(-30, 30)
                label.ZIndex = 151
                local startX = math.random(10, math.max(10, math.floor(size.X - 20)))
                local startY = math.random(10, math.max(10, math.floor(size.Y - 20)))
                label.Position = UDim2.new(0, startX, 0, startY)
                label.Parent = container
                local lifetime = math.random(120, 220) / 100
                local floatDist = math.random(15, 35)
                local fadeIn = TweenService:Create(label,
                    TweenInfo.new(lifetime * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                    {
                        TextTransparency = math.random(0, 20) / 100,
                        Position = UDim2.new(0, startX, 0, startY - floatDist * 0.4),
                        Rotation = label.Rotation + 15,
                        Size = UDim2.new(0, baseSize + 4, 0, baseSize + 4)
                    })
                local fadeOut = TweenService:Create(label,
                    TweenInfo.new(lifetime * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                    {
                        TextTransparency = 1,
                        Position = UDim2.new(0, startX + math.random(-10, 10), 0, startY - floatDist),
                        Rotation = label.Rotation + math.random(-45, 45),
                        Size = UDim2.new(0, baseSize - 2, 0, baseSize - 2)
                    })
                fadeIn:Play()
                Lifecycle.Track(fadeIn.Completed:Connect(function() fadeOut:Play() end))
                Lifecycle.Track(fadeOut.Completed:Connect(function() label:Destroy() end))
            end))

        elseif key == "snow" then
            local t = 0
            EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not container.Parent then StopEffect(key); return end
                t += dt
                if t < 0.08 then return end
                t = 0
                local flakeSize = math.random(3, 6)
                local flake = Instance.new("Frame")
                flake.Size = UDim2.new(0, flakeSize, 0, flakeSize)
                flake.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                flake.BackgroundTransparency = math.random(10, 40) / 100
                flake.BorderSizePixel = 0
                flake.ZIndex = 151
                Instance.new("UICorner", flake).CornerRadius = UDim.new(1, 0)
                local startX = math.random(-20, math.floor(size.X + 20))
                flake.Position = UDim2.new(0, startX, 0, -10)
                flake.Parent = container
                local tw = TweenService:Create(flake,
                    TweenInfo.new(math.random(250, 450) / 100, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
                    {
                        Position = UDim2.new(0, startX + math.random(-40, 60), 0, size.Y + 15),
                        BackgroundTransparency = 1
                    })
                tw:Play()
                Lifecycle.Track(tw.Completed:Connect(function() flake:Destroy() end))
            end))

        elseif key == "glitch" then
            local GLITCH_COLORS = {
                Color3.fromRGB(0, 255, 240), Color3.fromRGB(255, 0, 115),
                Color3.fromRGB(255, 230, 0), Color3.fromRGB(0, 150, 255),
                Color3.fromRGB(255, 255, 255),
            }
            local t = 0
            EffectConns[key] = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not container.Parent then StopEffect(key); return end
                t += dt
                if t < math.random(3, 8) / 100 then return end
                t = 0
                for _ = 1, math.random(1, 3) do
                    local thickness = math.random(1, 4)
                    local width = size.X * (math.random(20, 95) / 100)
                    local line = Instance.new("Frame")
                    line.Size = UDim2.new(0, width, 0, thickness)
                    line.BackgroundColor3 = GLITCH_COLORS[math.random(#GLITCH_COLORS)]
                    line.BackgroundTransparency = math.random(10, 30) / 100
                    line.BorderSizePixel = 0
                    line.ZIndex = 151
                    local startX = math.random(-10, math.max(0, math.floor(size.X - width + 10)))
                    local startY = math.random(5, math.max(5, math.floor(size.Y - thickness)))
                    line.Position = UDim2.new(0, startX, 0, startY)
                    line.Parent = container
                    local tw = TweenService:Create(line,
                        TweenInfo.new(math.random(4, 12) / 100, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out),
                        {
                            Position = UDim2.new(0, startX + math.random(-25, 25), 0, startY),
                            BackgroundTransparency = 1
                        })
                    tw:Play()
                    Lifecycle.Track(tw.Completed:Connect(function() line:Destroy() end))
                end
            end))
        end
    end

    local ACTIVE_BG    = Color3.fromRGB(12, 24, 39)
    local INACTIVE_BG  = DESIGN_CARD
    local ACTIVE_TXT   = Color3.fromRGB(248, 252, 255)
    local INACTIVE_TXT = Color3.fromRGB(132, 149, 171)
    local EffectButtonRefs = {}

    local function MakeFxBtn(text, key, iconAsset)
        local btn = Instance.new("TextButton")
        btn.Name = "EffectCard_" .. key
        btn.Size = UDim2.new(1/3, -6, 0, 88)
        btn.BackgroundColor3 = INACTIVE_BG
        btn.BorderSizePixel = 0
        btn.Text = ""
        btn.AutoButtonColor = false
        btn.ClipsDescendants = true
        btn.ZIndex = 103
        btn.Parent = FxGridContainer
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 9)

        local btnStroke = Instance.new("UIStroke")
        btnStroke.Name = "ChoiceStroke"
        btnStroke.Color = DESIGN_LINE
        btnStroke.Thickness = 1
        btnStroke.Transparency = 0.24
        btnStroke.Parent = btn

        local preview = CreateFxViewport(btn, key)

        local ic = Instance.new("ImageLabel")
        ic.Size = UDim2.new(0, 11, 0, 11)
        ic.Position = UDim2.new(0, 8, 0, 66)
        ic.BackgroundTransparency = 1
        ic.Image = iconAsset
        ic.ImageColor3 = INACTIVE_TXT
        ic.ScaleType = Enum.ScaleType.Fit
        ic.ZIndex = 104
        ic.Parent = btn

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -34, 0, 16)
        lbl.Position = UDim2.new(0, 23, 0, 63)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamBold
        lbl.Text = text
        lbl.TextSize = 9
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.TextColor3 = INACTIVE_TXT
        lbl.ZIndex = 104
        lbl.Parent = btn

        local function Refresh()
            local on = EffectState[key] == true
            local targetBg = on and ACTIVE_BG or INACTIVE_BG
            local targetText = on and ACTIVE_TXT or INACTIVE_TXT
            Tween(btn, {BackgroundColor3 = targetBg}, 0.15)
            Tween(lbl, {TextColor3 = targetText}, 0.15)
            Tween(ic, {ImageColor3 = on and DESIGN_ACCENT or INACTIVE_TXT}, 0.15)
            Tween(btnStroke, {
                Color = on and DESIGN_ACCENT or DESIGN_LINE,
                Transparency = on and 0.02 or 0.24
            }, 0.15)
        end

        Lifecycle.Track(btn.MouseEnter:Connect(function()
            if not EffectState[key] then
                Tween(btn, {BackgroundColor3 = DESIGN_HOVER}, 0.12)
                Tween(btnStroke, {Color = DESIGN_ACCENT, Transparency = 0.35}, 0.12)
            end
        end))
        Lifecycle.Track(btn.MouseLeave:Connect(function()
            Refresh()
        end))
        Lifecycle.Track(btn.MouseButton1Click:Connect(function()
            EffectState[key] = not EffectState[key]
            Refresh()
            if EffectState[key] then
                StartEffect(key)
            else
                StopEffect(key)
            end
        end))

        EffectButtonRefs[key] = {Refresh = Refresh, Button = btn}
        Refresh()
        return btn
    end

    MakeFxBtn("代码雨", "matrix", "rbxassetid://10709810463")
    MakeFxBtn("下雨",   "rain",   "rbxassetid://10723344432")
    MakeFxBtn("花瓣",   "sakura", "rbxassetid://10723425539")
    MakeFxBtn("星空",   "stars",  "rbxassetid://10734966248")
    MakeFxBtn("雪花",   "snow",   "rbxassetid://10734964600")
    MakeFxBtn("错误",   "glitch", "rbxassetid://10734887784")
    MakeFxBtn("火焰特效", "fire", "rbxassetid://129855843582244")
    Lifecycle.Track(CustPage.Destroying:Connect(function()
        if FxPreviewConn then FxPreviewConn:Disconnect(); FxPreviewConn = nil end
        table.clear(FxPreviewItems)
    end))

    table.insert(ThemeListeners, function()
        DESIGN_ACCENT = CurrentTheme.Accent or Color3.fromRGB(80, 140, 255)
        FxHolder.ScrollBarImageColor3 = DESIGN_ACCENT
        PlayerScroll.ScrollBarImageColor3 = DESIGN_ACCENT
        for _, refs in pairs(EffectButtonRefs) do
            if refs and type(refs.Refresh) == "function" then
                pcall(refs.Refresh)
            end
        end
        end)

    local TitlePage = (function()
        local TEXT  = Color3.fromRGB(246, 247, 255)
        local MUTED = Color3.fromRGB(151, 164, 181)
        local CN = {
            Premium  = "旗舰",
            Compact  = "紧凑",
            Minimal  = "极简",
            Glass    = "玻璃",
            Neon     = "霓虹",
            Tactical = "战术",
        }
        local cardBackground = Color3.fromRGB(11, 20, 32)
        local cardHover      = Color3.fromRGB(16, 29, 45)
        local lineColor      = Color3.fromRGB(28, 42, 58)

        local CW  = 313
        local W2  = 152
        local GAP2 = 159
        local W3  = 101
        local GAP3 = 106

        local function make(className, parentObject, properties)
            local object = Instance.new(className)
            for key, value in pairs(properties or {}) do
                object[key] = value
            end
            object.Parent = parentObject
            return object
        end
        local function round(object, radius)
            return make("UICorner", object, {CornerRadius = UDim.new(0, radius or 9)})
        end
        local function outline(object, color, thickness, transparency)
            return make("UIStroke", object, {
                Color = color,
                Thickness = thickness or 1,
                Transparency = transparency or 0,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            })
        end

        local function designerAccent()
            return FengTag.GetAccent()
        end
        local function designerTextOnAccent(accent)
            local luminance = accent.R * 0.299 + accent.G * 0.587 + accent.B * 0.114
            return luminance >= 0.66 and Color3.fromRGB(4, 10, 18) or Color3.fromRGB(250, 253, 255)
        end
        local function currentTagDesign()
            return FengTag.Get()
        end
        local function setTagDesign(changes)
            FengTag.Set(changes)
        end

        local page = Instance.new("Frame")
        page.Name = "TitleSettingsPage"
        page.Size = UDim2.new(1, -151, 1, 0)
        page.Position = UDim2.new(0, 151, 0, 0)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.ZIndex = 102
        page.Parent = SettingsContent

        local titleLabel = Instance.new("TextLabel")
        titleLabel.Size = UDim2.new(1, -24, 0, 24)
        titleLabel.Position = UDim2.new(0, 12, 0, 8)
        titleLabel.BackgroundTransparency = 1
        titleLabel.Font = Enum.Font.Gotham
        titleLabel.Text = "头衔设置"
        titleLabel.TextSize = 20
        titleLabel.TextXAlignment = Enum.TextXAlignment.Left
        titleLabel.TextColor3 = CurrentTheme.Text
        titleLabel.ZIndex = 103
        titleLabel.Parent = page
        AddToRegistry(titleLabel, "TextColor3", "Text")

        local descLabel = Instance.new("TextLabel")
        descLabel.Size = UDim2.new(1, -24, 0, 16)
        descLabel.Position = UDim2.new(0, 12, 0, 28)
        descLabel.BackgroundTransparency = 1
        descLabel.Font = Enum.Font.Gotham
        descLabel.Text = "自定义头顶头衔卡片的样式与动态"
        descLabel.TextSize = 12
        descLabel.TextWrapped = true
        descLabel.TextTransparency = 0.6
        descLabel.TextXAlignment = Enum.TextXAlignment.Left
        descLabel.TextColor3 = CurrentTheme.Text
        descLabel.ZIndex = 103
        descLabel.Parent = page
        AddToRegistry(descLabel, "TextColor3", "SubText")
        TextGradient:Skip(descLabel)

        local headerDivider = Instance.new("Frame")
        headerDivider.Size = UDim2.new(1, -24, 0, 1)
        headerDivider.Position = UDim2.new(0, 12, 0, 49)
        headerDivider.BackgroundColor3 = CurrentTheme.Stroke
        headerDivider.BackgroundTransparency = 0.55
        headerDivider.BorderSizePixel = 0
        headerDivider.ZIndex = 103
        headerDivider.Parent = page
        AddToRegistry(headerDivider, "BackgroundColor3", "Stroke")

        local clip = Instance.new("Frame")
        clip.Name = "TitleContentClip"
        clip.Size = UDim2.new(1, 0, 1, -49)
        clip.Position = UDim2.new(0, 0, 0, 49)
        clip.BackgroundTransparency = 1
        clip.BorderSizePixel = 0
        clip.ClipsDescendants = true
        clip.ZIndex = 103
        clip.Parent = page

        local scroll = Instance.new("ScrollingFrame")
        scroll.Name = "TitleScroll"
        scroll.Size = UDim2.new(1, -24, 1, -10)
        scroll.Position = UDim2.new(0, 12, 0, 10)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ClipsDescendants = true
        scroll.ScrollBarThickness = 3
        scroll.ScrollBarImageColor3 = designerAccent()
        scroll.ScrollingDirection = Enum.ScrollingDirection.Y
        scroll.ScrollingEnabled = true
        scroll.ZIndex = 103
        scroll.Parent = clip

        local body = make("Frame", scroll, {
            Name = "DesignerBody",
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 0),
            Size = UDim2.fromOffset(CW, 644),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 103,
        })
        local bodyScale = make("UIScale", body, {Scale = 1})

        local function fitDesigner()
            local width = scroll.AbsoluteSize.X
            if width <= 0 then width = CW end
            local scale = math.clamp(width / (CW + 4), 0.62, 1)
            bodyScale.Scale = scale
            scroll.CanvasSize = UDim2.fromOffset(0, math.floor(650 * scale))
        end

        local designerChoiceButtons = {
            Style = {}, Movement = {}, Effect = {}, Height = {},
            Toggle = {}, Scale = {}, Glow = {},
        }
        local designerStylePreviews = {}
        local designerMotionPreviews = {}
        local refreshTagDesigner = nil

        local function designerSection(textValue, y)
            return make("TextLabel", body, {
                Position = UDim2.fromOffset(0, y),
                Size = UDim2.fromOffset(CW, 13),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamBold,
                Text = textValue,
                TextColor3 = MUTED,
                TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 104,
            })
        end

        local function designerChoice(group, key, textValue, x, y, width, callback)
            local button = make("TextButton", body, {
                Position = UDim2.fromOffset(x, y),
                Size = UDim2.fromOffset(width, 30),
                BackgroundColor3 = Color3.fromRGB(11, 20, 32),
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Font = Enum.Font.GothamBold,
                Text = textValue,
                TextColor3 = TEXT,
                TextSize = 9,
                ZIndex = 105,
            })
            round(button, 7)
            local buttonStroke = outline(button, Color3.fromRGB(28, 42, 58), 1, 0.25)
            buttonStroke.Name = "ChoiceStroke"
            Lifecycle.Track(button.MouseEnter:Connect(function()
                if button:GetAttribute("Selected") ~= true then
                    button.BackgroundColor3 = Color3.fromRGB(16, 29, 45)
                end
            end))
            Lifecycle.Track(button.MouseLeave:Connect(function()
                if type(refreshTagDesigner) == "function" then refreshTagDesigner() end
            end))
            Lifecycle.Track(button.MouseButton1Click:Connect(callback))
            designerChoiceButtons[group][key] = button
            return button
        end

        local function designerStyleCard(style, x, y)
            local button = make("TextButton", body, {
                Position = UDim2.fromOffset(x, y),
                Size = UDim2.fromOffset(W2, 54),
                BackgroundColor3 = Color3.fromRGB(9, 17, 29),
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                ZIndex = 104,
            })
            round(button, 10)
            local buttonStroke = outline(button, Color3.fromRGB(28, 42, 58), 1, 0.24)
            buttonStroke.Name = "ChoiceStroke"

            local accent = designerAccent()
            local cardWidth, cardHeight = 134, 36
            local radius, profileRadius = 9, 99
            local profileSize, textLeft = 24, 34
            local railVisible, topVisible = true, true
            local titleVisible, subVisible = true, true
            local cardTransparency = 0.02
            local strokeThickness, strokeTransparency = 1.1, 0.10

            if style == "Compact" then
                cardHeight = 30
                profileSize, textLeft = 21, 29
                radius = 8
            elseif style == "Minimal" then
                cardHeight = 24
                profileSize, textLeft = 17, 24
                radius = 7
                topVisible = false
                titleVisible, subVisible = false, false
            elseif style == "Glass" then
                cardTransparency = 0.25
                railVisible = false
                radius = 12
                strokeTransparency = 0.30
            elseif style == "Neon" then
                radius = 15
                railVisible = false
                strokeThickness, strokeTransparency = 2, 0.01
            elseif style == "Tactical" then
                cardHeight = 33
                radius, profileRadius = 3, 5
                profileSize, textLeft = 23, 32
                strokeThickness, strokeTransparency = 1.5, 0.04
            end

            local card = make("Frame", button, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.fromOffset(cardWidth, cardHeight),
                BackgroundColor3 = Color3.fromRGB(4, 9, 17):Lerp(accent, 0.04),
                BackgroundTransparency = cardTransparency,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = 105,
            })
            round(card, radius)
            local cardStroke = outline(card, accent, strokeThickness, strokeTransparency)

            local rail = make("Frame", card, {
                Position = UDim2.fromOffset(0, 4),
                Size = UDim2.fromOffset(style == "Minimal" and 2 or 3, math.max(14, cardHeight - 8)),
                BackgroundColor3 = accent,
                BorderSizePixel = 0,
                Visible = railVisible,
                ZIndex = 106,
            })
            round(rail, 3)

            local topLine = make("Frame", card, {
                Position = UDim2.fromOffset(9, 0),
                Size = UDim2.new(1, -18, 0, 1),
                BackgroundColor3 = accent,
                BackgroundTransparency = 0.12,
                BorderSizePixel = 0,
                Visible = topVisible,
                ZIndex = 106,
            })

            local profile = make("Frame", card, {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 5, 0.5, 0),
                Size = UDim2.fromOffset(profileSize, profileSize),
                BackgroundColor3 = Color3.fromRGB(8, 18, 31),
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = 107,
            })
            round(profile, profileRadius)
            local profileStroke = outline(profile, accent, 1.2, 0.10)

            local localPlayer = Players.LocalPlayer
            local avatarImage = make("ImageLabel", profile, {
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Image = localPlayer and ("rbxthumb://type=AvatarHeadShot&id=" .. tostring(localPlayer.UserId) .. "&w=150&h=150") or "",
                ScaleType = Enum.ScaleType.Crop,
                ZIndex = 108,
            })
            round(avatarImage, profileRadius)

            local title = make("TextLabel", card, {
                Position = UDim2.fromOffset(textLeft, 3),
                Size = UDim2.new(1, -(textLeft + 16), 0, 6),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamBold,
                Text = tostring(currentTagDesign().Title or "FENG YU USER"),
                TextColor3 = accent,
                TextSize = 6,
                TextXAlignment = Enum.TextXAlignment.Left,
                Visible = titleVisible,
                ZIndex = 107,
            })

            local displayName = localPlayer and tostring(localPlayer.DisplayName or localPlayer.Name or "Feng Yu") or "Feng Yu"
            make("TextLabel", card, {
                Position = UDim2.fromOffset(
                    textLeft,
                    style == "Minimal" and 0 or (style == "Compact" and 9 or 12)
                ),
                Size = UDim2.new(
                    1, -(textLeft + 15), 0,
                    style == "Minimal" and cardHeight or 11
                ),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamBold,
                Text = displayName,
                TextColor3 = Color3.fromRGB(244, 250, 255),
                TextSize = style == "Minimal" and 7 or 8,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 107,
            })

            local handle = make("TextLabel", card, {
                Position = UDim2.fromOffset(textLeft, style == "Compact" and 19 or 24),
                Size = UDim2.new(1, -(textLeft + 15), 0, 6),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamMedium,
                Text = localPlayer and ("@" .. tostring(localPlayer.Name)) or "@user",
                TextColor3 = accent:Lerp(Color3.fromRGB(220, 236, 250), 0.38),
                TextSize = 5,
                TextXAlignment = Enum.TextXAlignment.Left,
                Visible = subVisible,
                ZIndex = 107,
            })

            local dot = make("Frame", card, {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -6, 0.5, 0),
                Size = UDim2.fromOffset(6, 6),
                BackgroundColor3 = Color3.fromRGB(79, 255, 166),
                BorderSizePixel = 0,
                ZIndex = 108,
            })
            round(dot, 6)
            local dotStroke = outline(dot, accent, 1, 0.14)

            local styleName = make("TextLabel", button, {
                AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -5, 1, -2),
                Size = UDim2.fromOffset(60, 10),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamBlack,
                Text = CN[style] or style,
                TextColor3 = Color3.fromRGB(112, 129, 151),
                TextSize = 7,
                TextXAlignment = Enum.TextXAlignment.Right,
                ZIndex = 109,
            })

            Lifecycle.Track(button.MouseButton1Click:Connect(function()
                setTagDesign({Style = style})
            end))
            Lifecycle.Track(button.MouseEnter:Connect(function()
                if button:GetAttribute("Selected") ~= true then
                    button.BackgroundColor3 = Color3.fromRGB(15, 27, 43)
                end
            end))
            Lifecycle.Track(button.MouseLeave:Connect(function()
                if type(refreshTagDesigner) == "function" then refreshTagDesigner() end
            end))

            designerChoiceButtons.Style[style] = button
            designerStylePreviews[style] = {
                button = button,
                buttonStroke = buttonStroke,
                cardStroke = cardStroke,
                rail = rail,
                topLine = topLine,
                profileStroke = profileStroke,
                title = title,
                handle = handle,
                dotStroke = dotStroke,
                styleName = styleName,
            }
        end

        local function designerMotionCard(kind, value, textValue, x, y)
            local button = make("TextButton", body, {
                Position = UDim2.fromOffset(x, y),
                Size = UDim2.fromOffset(W3, 50),
                BackgroundColor3 = Color3.fromRGB(9, 17, 29),
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                ZIndex = 104,
            })
            round(button, 9)
            local buttonStroke = outline(button, Color3.fromRGB(28, 42, 58), 1, 0.25)
            buttonStroke.Name = "ChoiceStroke"

            local demo = make("Frame", button, {
                Position = UDim2.fromOffset(7, 5),
                Size = UDim2.fromOffset(87, 24),
                BackgroundColor3 = Color3.fromRGB(5, 11, 20),
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = 105,
            })
            round(demo, 7)
            local demoStroke = outline(demo, designerAccent(), 1, 0.14)

            local avatar = make("Frame", demo, {
                Position = UDim2.fromOffset(5, 5),
                Size = UDim2.fromOffset(14, 14),
                BackgroundColor3 = Color3.fromRGB(12, 26, 43),
                BorderSizePixel = 0,
                ZIndex = 107,
            })
            round(avatar, 14)
            outline(avatar, designerAccent(), 1, 0.12)

            local lineA = make("Frame", demo, {
                Position = UDim2.fromOffset(24, 7),
                Size = UDim2.fromOffset(37, 3),
                BackgroundColor3 = Color3.fromRGB(229, 240, 252),
                BorderSizePixel = 0,
                ZIndex = 107,
            })
            round(lineA, 3)

            local lineB = make("Frame", demo, {
                Position = UDim2.fromOffset(24, 14),
                Size = UDim2.fromOffset(26, 3),
                BackgroundColor3 = designerAccent(),
                BorderSizePixel = 0,
                ZIndex = 107,
            })
            round(lineB, 3)

            local effect = make("Frame", demo, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(-0.15, 0, 0.5, 0),
                Size = UDim2.fromOffset(20, 34),
                Rotation = 14,
                BackgroundColor3 = designerAccent(),
                BackgroundTransparency = 0.34,
                BorderSizePixel = 0,
                Visible = kind == "Effect" and value == "Scan",
                ZIndex = 106,
            })
            make("UIGradient", effect, {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.5, 0.04),
                    NumberSequenceKeypoint.new(1, 1),
                }),
            })

            local sparkles = {}
            if kind == "Effect" and value == "Sparkle" then
                local sparklePositions = {
                    UDim2.fromOffset(31, 7),
                    UDim2.fromOffset(54, 13),
                    UDim2.fromOffset(70, 6),
                }
                for index, position in ipairs(sparklePositions) do
                    local sparkle = make("Frame", demo, {
                        AnchorPoint = Vector2.new(0.5, 0.5),
                        Position = position,
                        Size = UDim2.fromOffset(index == 2 and 5 or 4, index == 2 and 5 or 4),
                        Rotation = 45,
                        BackgroundColor3 = designerAccent(),
                        BorderSizePixel = 0,
                        ZIndex = 108,
                    })
                    sparkles[index] = sparkle
                end
            end

            local label = make("TextLabel", button, {
                Position = UDim2.fromOffset(3, 33),
                Size = UDim2.fromOffset(W3 - 6, 14),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamBold,
                Text = textValue,
                TextColor3 = TEXT,
                TextSize = 8,
                ZIndex = 107,
            })

            Lifecycle.Track(button.MouseButton1Click:Connect(function()
                local state = currentTagDesign()
                if kind == "Movement" then
                    setTagDesign({Movement = state.Movement == value and "Off" or value})
                else
                    setTagDesign({Effect = state.Effect == value and "Off" or value})
                end
            end))
            Lifecycle.Track(button.MouseEnter:Connect(function()
                if button:GetAttribute("Selected") ~= true then
                    button.BackgroundColor3 = Color3.fromRGB(15, 27, 43)
                end
            end))
            Lifecycle.Track(button.MouseLeave:Connect(function()
                if type(refreshTagDesigner) == "function" then refreshTagDesigner() end
            end))

            designerChoiceButtons[kind][value] = button
            designerMotionPreviews[kind .. ":" .. value] = {
                Kind = kind,
                Value = value,
                button = button,
                buttonStroke = buttonStroke,
                demo = demo,
                demoStroke = demoStroke,
                effect = effect,
                sparkles = sparkles,
                lineB = lineB,
                label = label,
            }
        end

        designerSection("头衔样式", 0)
        designerStyleCard("Premium", 0, 16)
        designerStyleCard("Compact", GAP2, 16)
        designerStyleCard("Minimal", 0, 74)
        designerStyleCard("Glass", GAP2, 74)
        designerStyleCard("Neon", 0, 132)
        designerStyleCard("Tactical", GAP2, 132)

        designerSection("动态", 192)
        designerMotionCard("Movement", "Float", "漂浮", 0, 208)
        designerMotionCard("Movement", "Bounce", "跳跃", GAP3, 208)
        designerMotionCard("Movement", "Sway", "摆动", GAP3 * 2, 208)

        designerSection("特效", 264)
        designerMotionCard("Effect", "Pulse", "脉冲", 0, 280)
        designerMotionCard("Effect", "Scan", "扫描", GAP3, 280)
        designerMotionCard("Effect", "Sparkle", "闪烁", GAP3 * 2, 280)

        designerSection("元素", 336)
        designerChoice("Toggle", "ShowAvatar", "头像", 0, 352, W3, function()
            local state = currentTagDesign()
            setTagDesign({ShowAvatar = not (state.ShowAvatar ~= false)})
        end)
        designerChoice("Toggle", "ShowStatus", "在线点", GAP3, 352, W3, function()
            local state = currentTagDesign()
            setTagDesign({ShowStatus = not (state.ShowStatus ~= false)})
        end)
        designerChoice("Toggle", "ShowTitle", "头衔文字", GAP3 * 2, 352, W3, function()
            local state = currentTagDesign()
            setTagDesign({ShowTitle = not (state.ShowTitle ~= false)})
        end)
        designerChoice("Toggle", "ShowUsername", "@用户名", 0, 386, W2, function()
            local state = currentTagDesign()
            setTagDesign({ShowUsername = not (state.ShowUsername ~= false)})
        end)
        designerChoice("Toggle", "Visible", "显示头衔牌(自己)", GAP2, 386, W2, function()
            local state = currentTagDesign()
            setTagDesign({Visible = not (state.Visible ~= false)})
        end)
        designerChoice("Toggle", "OthersVisible", "显示其他人的头衔牌", 0, 420, CW, function()
            local state = currentTagDesign()
            setTagDesign({OthersVisible = not (state.OthersVisible ~= false)})
        end)

        designerSection("尺寸", 454)
        designerChoice("Scale", "Small", "小", 0, 470, W3, function() setTagDesign({Scale = 0.84}) end)
        designerChoice("Scale", "Normal", "标准", GAP3, 470, W3, function() setTagDesign({Scale = 1}) end)
        designerChoice("Scale", "Large", "大", GAP3 * 2, 470, W3, function() setTagDesign({Scale = 1.18}) end)

        designerSection("发光", 504)
        designerChoice("Glow", "Soft", "柔和", 0, 520, W3, function() setTagDesign({Glow = 0.72}) end)
        designerChoice("Glow", "Bright", "明亮", GAP3, 520, W3, function() setTagDesign({Glow = 1.15}) end)
        designerChoice("Glow", "Max", "极亮", GAP3 * 2, 520, W3, function() setTagDesign({Glow = 1.65}) end)

        designerSection("高度", 554)
        designerChoice("Height", "Low", "低", 0, 570, W3, function() setTagDesign({Height = 3.05}) end)
        designerChoice("Height", "Normal", "标准", GAP3, 570, W3, function() setTagDesign({Height = 3.45}) end)
        designerChoice("Height", "High", "高", GAP3 * 2, 570, W3, function() setTagDesign({Height = 3.90}) end)

        local resetButton = make("TextButton", body, {
            Position = UDim2.fromOffset(0, 606),
            Size = UDim2.fromOffset(CW, 32),
            BackgroundColor3 = cardBackground,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Font = Enum.Font.GothamBold,
            Text = "↺  恢复默认",
            TextColor3 = TEXT,
            TextSize = 9,
            ZIndex = 104,
        })
        round(resetButton, 8)
        outline(resetButton, lineColor, 1, 0.25)
        Lifecycle.Track(resetButton.MouseEnter:Connect(function()
            resetButton.BackgroundColor3 = cardHover
        end))
        Lifecycle.Track(resetButton.MouseLeave:Connect(function()
            resetButton.BackgroundColor3 = cardBackground
        end))
        Lifecycle.Track(resetButton.MouseButton1Click:Connect(function()
            setTagDesign({
                Style = "Premium",
                Movement = "Float",
                Effect = "Pulse",
                ShowAvatar = true,
                ShowStatus = true,
                ShowTitle = true,
                ShowUsername = true,
                Visible = true,
                OthersVisible = true,
                Height = 3.45,
                Scale = 1,
                Glow = 1.15,
            })
        end))

        refreshTagDesigner = function()
            if not page.Parent then return end
            local state = currentTagDesign()
            local accent = designerAccent()
            local accentText = designerTextOnAccent(accent)
            scroll.ScrollBarImageColor3 = accent

            local function paintChoice(button, selected)
                if not button then return end
                button:SetAttribute("Selected", selected == true)
                button.BackgroundColor3 = selected and accent or cardBackground
                button.TextColor3 = selected and accentText or TEXT
                local choiceStroke = button:FindFirstChild("ChoiceStroke")
                if choiceStroke and choiceStroke:IsA("UIStroke") then
                    choiceStroke.Color = selected and accent or lineColor
                    choiceStroke.Transparency = selected and 0.01 or 0.25
                end
            end

            for key, refs in pairs(designerStylePreviews) do
                local selected = state.Style == key
                refs.button:SetAttribute("Selected", selected)
                refs.button.BackgroundColor3 = selected
                    and Color3.fromRGB(12, 24, 39):Lerp(accent, 0.12)
                    or Color3.fromRGB(9, 17, 29)
                refs.buttonStroke.Color = selected and accent or lineColor
                refs.buttonStroke.Transparency = selected and 0.01 or 0.24
                refs.cardStroke.Color = accent
                refs.rail.BackgroundColor3 = accent
                refs.topLine.BackgroundColor3 = accent
                refs.profileStroke.Color = accent
                refs.title.TextColor3 = accent
                refs.title.Text = tostring(state.Title or "FENG YU USER")
                refs.handle.TextColor3 = accent:Lerp(Color3.fromRGB(220, 236, 250), 0.38)
                refs.dotStroke.Color = accent
                refs.styleName.TextColor3 = selected and accent or Color3.fromRGB(112, 129, 151)
            end

            for _, refs in pairs(designerMotionPreviews) do
                local selected = refs.Kind == "Movement" and state.Movement == refs.Value
                    or refs.Kind == "Effect" and state.Effect == refs.Value
                refs.button:SetAttribute("Selected", selected)
                refs.button.BackgroundColor3 = selected
                    and Color3.fromRGB(12, 24, 39):Lerp(accent, 0.12)
                    or Color3.fromRGB(9, 17, 29)
                refs.buttonStroke.Color = selected and accent or lineColor
                refs.buttonStroke.Transparency = selected and 0.01 or 0.25
                refs.demoStroke.Color = accent
                refs.effect.BackgroundColor3 = accent
                for _, sparkle in ipairs(refs.sparkles or {}) do
                    sparkle.BackgroundColor3 = accent
                end
                refs.lineB.BackgroundColor3 = accent
                refs.label.TextColor3 = selected and accent or TEXT
            end

            paintChoice(designerChoiceButtons.Toggle.ShowAvatar, state.ShowAvatar ~= false)
            paintChoice(designerChoiceButtons.Toggle.ShowStatus, state.ShowStatus ~= false)
            paintChoice(designerChoiceButtons.Toggle.ShowTitle, state.ShowTitle ~= false)
            paintChoice(designerChoiceButtons.Toggle.ShowUsername, state.ShowUsername ~= false)
            paintChoice(designerChoiceButtons.Toggle.Visible, state.Visible ~= false)
            paintChoice(designerChoiceButtons.Toggle.OthersVisible, state.OthersVisible ~= false)

            local scale = tonumber(state.Scale) or 1
            paintChoice(designerChoiceButtons.Scale.Small, scale < 0.93)
            paintChoice(designerChoiceButtons.Scale.Normal, scale >= 0.93 and scale < 1.10)
            paintChoice(designerChoiceButtons.Scale.Large, scale >= 1.10)

            local glow = tonumber(state.Glow) or 1.15
            paintChoice(designerChoiceButtons.Glow.Soft, glow < 0.95)
            paintChoice(designerChoiceButtons.Glow.Bright, glow >= 0.95 and glow < 1.42)
            paintChoice(designerChoiceButtons.Glow.Max, glow >= 1.42)

            local height = tonumber(state.Height) or 3.45
            paintChoice(designerChoiceButtons.Height.Low, height < 3.25)
            paintChoice(designerChoiceButtons.Height.Normal, height >= 3.25 and height < 3.70)
            paintChoice(designerChoiceButtons.Height.High, height >= 3.70)
        end

        local previewAccumulator = 0
        local lastAccent = designerAccent()
        local function animateDesigner(deltaTime)
            if not page.Parent or page.Visible ~= true then
                previewAccumulator = 0
                return
            end
            local accentNow = designerAccent()
            if accentNow ~= lastAccent then
                lastAccent = accentNow
                if type(refreshTagDesigner) == "function" then refreshTagDesigner() end
            end

            local interval = 1 / 30
            previewAccumulator = previewAccumulator + math.max(0, tonumber(deltaTime) or 0)
            if previewAccumulator < interval then return end
            previewAccumulator = previewAccumulator % interval

            local now = os.clock()
            for _, refs in pairs(designerMotionPreviews) do
                local kind = refs.Kind
                local value = refs.Value
                local demo = refs.demo
                local effect = refs.effect
                if demo and demo.Parent then
                    demo.Position = UDim2.fromOffset(7, 5)
                    demo.Rotation = 0
                end
                if refs.demoStroke then
                    refs.demoStroke.Transparency = 0.14
                    refs.demoStroke.Thickness = 1
                end
                if effect and effect.Parent then
                    effect.Visible = kind == "Effect" and value == "Scan"
                    effect.Size = UDim2.fromOffset(20, 34)
                    effect.Rotation = 14
                end
                for _, sparkle in ipairs(refs.sparkles or {}) do
                    sparkle.Visible = kind == "Effect" and value == "Sparkle"
                end

                if kind == "Movement" and value == "Float" then
                    demo.Position = UDim2.fromOffset(7, 5 + math.sin(now * 2.5) * 2)
                elseif kind == "Movement" and value == "Bounce" then
                    demo.Position = UDim2.fromOffset(7, 5 + math.abs(math.sin(now * 4.3)) * 4)
                    demo.Rotation = math.sin(now * 4.3) * 1.2
                elseif kind == "Movement" and value == "Sway" then
                    demo.Position = UDim2.fromOffset(7 + math.sin(now * 2.2) * 4, 5)
                    demo.Rotation = math.sin(now * 2.2) * 2.2
                elseif kind == "Effect" and value == "Pulse" then
                    local previewPulse = (math.sin(now * 4) + 1) * 0.5
                    refs.demoStroke.Transparency = 0.02 + (1 - previewPulse) * 0.42
                    refs.demoStroke.Thickness = 1 + previewPulse * 1.5
                    refs.lineB.Size = UDim2.fromOffset(22 + previewPulse * 11, 3)
                elseif kind == "Effect" and value == "Scan" then
                    local phase = (now * 0.52) % 1
                    effect.Position = UDim2.new(-0.18 + phase * 1.36, 0, 0.5, 0)
                    effect.BackgroundTransparency = 0.30 + math.abs(phase - 0.5) * 0.30
                elseif kind == "Effect" and value == "Sparkle" then
                    for index, sparkle in ipairs(refs.sparkles or {}) do
                        local twinkle = (math.sin(now * (4.8 + index * 0.9) + index * 1.7) + 1) * 0.5
                        local size = 2 + twinkle * (index == 2 and 6 or 4)
                        sparkle.Size = UDim2.fromOffset(size, size)
                        sparkle.Rotation = 45 + now * (35 + index * 12)
                        sparkle.BackgroundTransparency = 0.04 + (1 - twinkle) * 0.72
                    end
                end
            end
        end

        fitDesigner()
        refreshTagDesigner()

        Lifecycle.Track(scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitDesigner))
        Lifecycle.Track(page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitDesigner))

        table.insert(FengTagConnections, Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
            animateDesigner(dt)
        end)))

        FengTag.OnChange(function()
            if type(refreshTagDesigner) == "function" then refreshTagDesigner() end
        end)

        return page
    end)()

    Window.RadarPage = (function()
        local CW         = 313
        local RADAR_SIZE = 178
        local HALF       = RADAR_SIZE / 2
        local INFO_GAP    = 8
        local INFO_X      = RADAR_SIZE + INFO_GAP
        local INFO_W      = CW - INFO_X
        local ROW_H       = RADAR_SIZE + 8
        local HUD_RANGE  = 250
        local TEXT       = CurrentTheme.Text
        local MUTED      = CurrentTheme.SubText

        local function make(className, parentObject, properties)
            local object = Instance.new(className)
            for key, value in pairs(properties or {}) do
                object[key] = value
            end
            object.Parent = parentObject
            return object
        end
        local function round(object, radius)
            return make("UICorner", object, { CornerRadius = UDim.new(0, radius or 9) })
        end
        local function outline(object, color, thickness, transparency)
            return make("UIStroke", object, {
                Color = color,
                Thickness = thickness or 1,
                Transparency = transparency or 0,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            })
        end
        local function tint(object, property, key)
            AddToRegistry(object, property, key)
            return object
        end
        local function label(parentObject, textValue, textSize, color, props)
            local obj = make("TextLabel", parentObject, props or {})
            obj.BackgroundTransparency = 1
            obj.BorderSizePixel = 0
            obj.Font = obj.Font or Enum.Font.Gotham
            obj.Text = textValue
            obj.TextSize = textSize or 11
            obj.TextColor3 = color or TEXT
            obj.TextXAlignment = Enum.TextXAlignment.Left
            obj.ZIndex = 104
            TextGradient:Skip(obj)
            return obj
        end

        local page = Instance.new("Frame")
        page.Name = "PlayerIconPage"
        page.Size = UDim2.new(1, -151, 1, 0)
        page.Position = UDim2.new(0, 151, 0, 0)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.ZIndex = 102
        page.Parent = SettingsContent

        local titleLabel = make("TextLabel", page, {
            Size = UDim2.new(1, -24, 0, 24),
            Position = UDim2.new(0, 12, 0, 8),
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = "玩家显示",
            TextSize = 20,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = CurrentTheme.Text,
            ZIndex = 103,
        })
        AddToRegistry(titleLabel, "TextColor3", "Text")

        local descLabel = make("TextLabel", page, {
            Size = UDim2.new(1, -24, 0, 16),
            Position = UDim2.new(0, 12, 0, 28),
            BackgroundTransparency = 1,
            Font = Enum.Font.Gotham,
            Text = "实时偷窥别人",
            TextSize = 12,
            TextWrapped = true,
            TextTransparency = 0.6,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = CurrentTheme.Text,
            ZIndex = 103,
        })
        AddToRegistry(descLabel, "TextColor3", "SubText")
        TextGradient:Skip(descLabel)

        local headerDivider = make("Frame", page, {
            Size = UDim2.new(1, -24, 0, 1),
            Position = UDim2.new(0, 12, 0, 49),
            BackgroundColor3 = CurrentTheme.Stroke,
            BackgroundTransparency = 0.55,
            BorderSizePixel = 0,
            ZIndex = 103,
        })
        AddToRegistry(headerDivider, "BackgroundColor3", "Stroke")

        local clip = make("Frame", page, {
            Name = "PlayerIconContentClip",
            Size = UDim2.new(1, 0, 1, -49),
            Position = UDim2.new(0, 0, 0, 49),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 103,
        })

        local scroll = make("ScrollingFrame", clip, {
            Name = "PlayerIconScroll",
            Size = UDim2.new(1, -24, 1, -10),
            Position = UDim2.new(0, 12, 0, 10),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ScrollBarThickness = 3,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollingEnabled = true,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ZIndex = 103,
        })
        tint(scroll, "ScrollBarImageColor3", "Accent")

        local body = make("Frame", scroll, {
            Name = "PlayerIconBody",
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 0),
            Size = UDim2.fromOffset(CW, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 103,
        })
        local bodyScale = make("UIScale", body, { Scale = 1 })
        make("UIListLayout", body, {
            Padding = UDim.new(0, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
            HorizontalAlignment = Enum.HorizontalAlignment.Left,
        })

        local function fit()
            local width = scroll.AbsoluteSize.X
            if width <= 0 then width = CW end
            bodyScale.Scale = math.clamp(width / (CW + 4), 0.62, 1)
            local height = body.AbsoluteSize.Y
            if height < 1 then height = 1 end
            scroll.CanvasSize = UDim2.fromOffset(0, math.floor(height + 10))
        end

        local holder = make("Frame", body, {
            Name = "RadarHolder",
            Size = UDim2.fromOffset(CW, ROW_H),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = 1,
            ZIndex = 103,
        })

        local radar = make("Frame", holder, {
            Name = "Radar", AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(0, 4),
            Size = UDim2.fromOffset(RADAR_SIZE, RADAR_SIZE),
            BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 104,
        })
        tint(radar, "BackgroundColor3", "Main")
        round(radar, math.floor(RADAR_SIZE / 2))
        local radarStroke = outline(radar, CurrentTheme.Accent, 1.4, 0.2)
        tint(radarStroke, "Color", "Accent")

        for _, factor in ipairs({ 0.66, 0.33 }) do
            local ring = make("Frame", radar, {
                AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromScale(factor, factor), BackgroundTransparency = 1,
                BorderSizePixel = 0, ZIndex = 1,
            })
            round(ring, math.floor(RADAR_SIZE * factor / 2))
            local ringStroke = outline(ring, CurrentTheme.Stroke, 1, 0.35)
            tint(ringStroke, "Color", "Stroke")
        end

        local vLine = make("Frame", radar, {
            AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
            Size = UDim2.new(0, 1, 1, 0), BorderSizePixel = 0, BackgroundTransparency = 0.7, ZIndex = 1,
        })
        tint(vLine, "BackgroundColor3", "Stroke")
        local hLine = make("Frame", radar, {
            AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundTransparency = 0.7, ZIndex = 1,
        })
        tint(hLine, "BackgroundColor3", "Stroke")

        local sweep = make("Frame", radar, {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, ZIndex = 2,
        })
        tint(sweep, "BackgroundColor3", "Accent")
        make("UIGradient", sweep, {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.5, 0.4),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })

        local centerDot = make("Frame", radar, {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(9, 9), BorderSizePixel = 0, ZIndex = 6,
        })
        tint(centerDot, "BackgroundColor3", "Accent")
        round(centerDot, 99)
        outline(centerDot, Color3.new(1, 1, 1), 1, 0.2)

        local PANEL_H = 96
        local info = make("Frame", holder, {
            Name = "RadarInfo",
            Position = UDim2.fromOffset(INFO_X, 4 + math.floor((RADAR_SIZE - PANEL_H) / 2)),
            Size = UDim2.fromOffset(INFO_W, PANEL_H),
            BorderSizePixel = 0,
            ZIndex = 104,
        })
        tint(info, "BackgroundColor3", "Element")
        round(info, 10)
        local infoStroke = outline(info, CurrentTheme.Stroke, 1, 0.45)
        tint(infoStroke, "Color", "Stroke")
        make("UIPadding", info, {
            PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
            PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6),
        })
        make("UIListLayout", info, { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })

        local rangeLabel = label(info, "范围", 8, MUTED, {
            Size = UDim2.new(1, 0, 0, 10), LayoutOrder = 1, Font = Enum.Font.GothamBold,
        })
        tint(rangeLabel, "TextColor3", "SubText")

        local rangeRow = make("Frame", info, {
            Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 2, ZIndex = 104,
        })

        local RANGE_PAD = 3
        local RANGE_W   = math.floor((INFO_W - 12 - RANGE_PAD * 3) / 4)

        local rangeBtns = {}
        local function paintRange()
            for value, button in pairs(rangeBtns) do
                local on = (value == HUD_RANGE)
                Tween(button, {
                    BackgroundColor3 = on and CurrentTheme.Accent or CurrentTheme.Element,
                }, 0.25)
                button.TextColor3 = on and Color3.fromRGB(12, 16, 24) or TEXT
            end
        end
        for index, value in ipairs({ 100, 250, 500, 1000 }) do
            local button = make("TextButton", rangeRow, {
                Position = UDim2.fromOffset((RANGE_PAD + RANGE_W) * (index - 1), 0),
                Size = UDim2.fromOffset(RANGE_W, 18),
                BackgroundColor3 = CurrentTheme.Element,
                AutoButtonColor = false,
                Text = value >= 1000 and "1k" or tostring(value),
                TextSize = 8,
                Font = Enum.Font.GothamBold,
                TextColor3 = TEXT,
                BorderSizePixel = 0,
                ZIndex = 105,
                LayoutOrder = index,
            })
            round(button, 6)
            local buttonStroke = outline(button, CurrentTheme.Stroke, 1, 0.4)
            Lifecycle.Track(button.MouseEnter:Connect(function()
                if HUD_RANGE ~= value then button.BackgroundColor3 = CurrentTheme.Hover end
            end))
            Lifecycle.Track(button.MouseLeave:Connect(paintRange))
            Lifecycle.Track(button.MouseButton1Click:Connect(function()
                HUD_RANGE = value
                paintRange()
            end))
            rangeBtns[value] = button
            tint(buttonStroke, "Color", "Stroke")
        end

        local acts = make("Frame", info, {
            Size = UDim2.new(1, 0, 0, 48),
            BackgroundTransparency = 1,
            LayoutOrder = 3,
            ZIndex = 104,
        })

        local ACT_GAP = 4
        local ACT_W   = math.floor((INFO_W - 12 - ACT_GAP) / 2)
        local ACT_H   = 22

        local function actionButton(parentObject, textValue, primary, callback, layoutOrder)
            local order = layoutOrder or 1
            local column = (order - 1) % 2
            local row = math.floor((order - 1) / 2)
            local button = make("TextButton", parentObject, {
                Position = UDim2.fromOffset(column * (ACT_W + ACT_GAP), row * (ACT_H + 4)),
                Size = UDim2.fromOffset(ACT_W, ACT_H),
                AutoButtonColor = false,
                Text = textValue,
                TextSize = 8,
                Font = Enum.Font.GothamBold,
                BorderSizePixel = 0,
                ZIndex = 105,
                LayoutOrder = layoutOrder or 0,
            })
            button.BackgroundColor3 = primary and CurrentTheme.Accent or CurrentTheme.Element
            button.TextColor3 = primary and Color3.fromRGB(12, 16, 24) or TEXT
            round(button, 7)
            local buttonStroke = outline(button, primary and CurrentTheme.Accent or CurrentTheme.Stroke, 1, 0.35)
            Lifecycle.Track(button.MouseEnter:Connect(function()
                button.BackgroundColor3 = primary and CurrentTheme.Accent:Lerp(Color3.new(1, 1, 1), 0.12) or CurrentTheme.Hover
            end))
            Lifecycle.Track(button.MouseLeave:Connect(function()
                button.BackgroundColor3 = primary and CurrentTheme.Accent or CurrentTheme.Element
            end))
            Lifecycle.Track(button.MouseButton1Click:Connect(callback))
            return button, buttonStroke
        end

        local listLbl = label(body, "玩家列表", 9, MUTED, {
            Size = UDim2.fromOffset(CW, 14), LayoutOrder = 3, Font = Enum.Font.GothamBold,
        })
        tint(listLbl, "TextColor3", "SubText")

        local list = make("Frame", body, {
            Name = "RadarPlayers",
            Size = UDim2.fromOffset(CW, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            LayoutOrder = 4,
            ZIndex = 103,
        })
        make("UIListLayout", list, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

        local emptyLbl = label(list, "暂无其他玩家", 11, MUTED, {
            Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0,
        })
        tint(emptyLbl, "TextColor3", "SubText")

        local sel, spectating, hlOn = nil, false, false
        local dots, rows, dists = {}, {}, {}
        local espHighlights = {}

        local function rootOf(player)
            return player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        end
        local function humOf(player)
            return player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        end
        local function pageShown()
            local object = page
            while object and object ~= ScreenGui do
                if object:IsA("GuiObject") and not object.Visible then return false end
                object = object.Parent
            end
            return object == ScreenGui
        end

        local specBtn, hlBtn
        local function stopSpectate()
            if spectating then
                local hum = humOf(LocalPlayer)
                if hum then workspace.CurrentCamera.CameraSubject = hum end
            end
            spectating = false
            if specBtn then specBtn.Text = "观察" end
        end

        local function clearEsp()
            for player, highlight in pairs(espHighlights) do
                pcall(function() highlight:Destroy() end)
                espHighlights[player] = nil
            end
        end
        local function refreshEsp()
            if not hlOn then
                if next(espHighlights) ~= nil then clearEsp() end
                if hlBtn then hlBtn.Text = "透视" end
                return
            end
            for player, highlight in pairs(espHighlights) do
                if not player.Parent or not player.Character or highlight.Adornee ~= player.Character then
                    pcall(function() highlight:Destroy() end)
                    espHighlights[player] = nil
                end
            end
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer and player.Character and not espHighlights[player] then
                    local highlight = Instance.new("Highlight")
                    highlight.Adornee = player.Character
                    highlight.FillColor = CurrentTheme.Accent
                    highlight.FillTransparency = 0.7
                    highlight.OutlineColor = Color3.new(1, 1, 1)
                    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    highlight.Parent = ScreenGui
                    espHighlights[player] = highlight
                end
            end
            if hlBtn then hlBtn.Text = "透视: 开" end
        end
        local function paintSel()
            for player, dot in pairs(dots) do
                local on = (player == sel)
                dot.BackgroundColor3 = on and CurrentTheme.Accent or CurrentTheme.SubText
                dot.Size = on and UDim2.fromOffset(11, 11) or UDim2.fromOffset(8, 8)
                dot.ZIndex = on and 5 or 3
            end
            for player, row in pairs(rows) do
                local on = (player == sel)
                Tween(row.frame, { BackgroundColor3 = on and CurrentTheme.Hover or CurrentTheme.Element }, 0.25)
                Tween(row.stroke, {
                    Color = on and CurrentTheme.Accent or CurrentTheme.Stroke,
                    Transparency = on and 0.15 or 0.45,
                }, 0.25)
            end
        end
        local function select(player)
            sel = player
            paintSel()
            if spectating then
                local hum = humOf(player)
                if hum then workspace.CurrentCamera.CameraSubject = hum else stopSpectate() end
            end
        end
        local function selected()
            if not sel or not sel.Parent then return nil end
            return sel
        end

        specBtn = actionButton(acts, "观察", true, function()
            local player = selected()
            if not player then return end
            if spectating then stopSpectate() return end
            local hum = humOf(player)
            if not hum then return end
            workspace.CurrentCamera.CameraSubject = hum
            spectating = true
            specBtn.Text = "停止观察"
        end, 1)
        actionButton(acts, "传送", false, function()
            local player = selected()
            if not player then return end
            local root = rootOf(player)
            local character = LocalPlayer.Character
            if not (root and character) then return end
            pcall(function()
                character:PivotTo(root.CFrame * CFrame.new(0, 0, 4))
            end)
        end, 2)
        hlBtn = actionButton(acts, "透视", false, function()
            hlOn = not hlOn
            refreshEsp()
        end, 3)
        actionButton(acts, "复制用户名", false, function()
            local player = selected()
            if not player then return end
            pcall(function() setclipboard(player.Name) end)
        end, 4)

        local function addPlayer(player)
            if player == LocalPlayer or dots[player] then return end

            local dot = make("TextButton", radar, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(8, 8),
                BackgroundColor3 = CurrentTheme.SubText,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                ZIndex = 3,
                Visible = false,
            })
            round(dot, 99)
            Lifecycle.Track(dot.MouseButton1Click:Connect(function() select(player) end))
            dots[player] = dot

            local rowFrame = make("TextButton", list, {
                Size = UDim2.new(1, 0, 0, 44),
                BackgroundColor3 = CurrentTheme.Element,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                ClipsDescendants = true,
                ZIndex = 104,
            })
            round(rowFrame, 8)
            local rowStroke = outline(rowFrame, CurrentTheme.Stroke, 1, 0.45)

            local avatarFrame = make("Frame", rowFrame, {
                Position = UDim2.fromOffset(8, 7),
                Size = UDim2.fromOffset(30, 30),
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = 105,
            })
            tint(avatarFrame, "BackgroundColor3", "Main")
            round(avatarFrame, 15)
            make("ImageLabel", avatarFrame, {
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=100&h=100"):format(player.UserId),
                ZIndex = 105,
            })

            local nameLabel = label(rowFrame, player.DisplayName, 12, TEXT, {
                Position = UDim2.fromOffset(48, 6),
                Size = UDim2.new(1, -60, 0, 16),
                Font = Enum.Font.GothamBold,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 105,
            })
            nameLabel.RichText = false
            TextGradient:Skip(nameLabel)
            local subLabel = label(rowFrame, "@" .. player.Name, 10, MUTED, {
                Position = UDim2.fromOffset(48, 24),
                Size = UDim2.new(1, -60, 0, 14),
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 105,
            })
            tint(subLabel, "TextColor3", "SubText")

            Lifecycle.Track(rowFrame.MouseButton1Click:Connect(function() select(player) end))
            rows[player] = { frame = rowFrame, stroke = rowStroke, sub = subLabel }
            emptyLbl.Visible = false
            task.defer(fit)
        end

        local function removePlayer(player)
            if dots[player] then
                dots[player]:Destroy()
                dots[player] = nil
            end
            if rows[player] then
                rows[player].frame:Destroy()
                rows[player] = nil
            end
            dists[player] = nil
            if sel == player then
                stopSpectate()
                sel = nil
                refreshEsp()
            end
            if next(rows) == nil then emptyLbl.Visible = true end
            task.defer(fit)
        end

        for _, player in ipairs(Players:GetPlayers()) do addPlayer(player) end
        Lifecycle.Track(Players.PlayerAdded:Connect(addPlayer))
        Lifecycle.Track(Players.PlayerRemoving:Connect(removePlayer))

        local last, lastSlow = 0, 0
        local updateInfo
        updateInfo = function()
            local count = 0
            for player, row in pairs(rows) do
                count = count + 1
                local distance = dists[player]
                row.frame.LayoutOrder = distance and math.floor(distance) or 99999
                row.sub.Text = distance and ("@%s  ·  距离 %d"):format(player.Name, distance) or ("@%s  ·  无角色"):format(player.Name)
            end
            listLbl.Text = ("玩家列表  (%d)  ·  按距离排序"):format(count)
        end

        Window.RadarRefresh = function()
            if updateInfo then updateInfo() end
        end

        Lifecycle.Track(RunService.Heartbeat:Connect(function()
            if not page or not page.Parent then return end
            if not pageShown() then return end
            local now = os.clock()
            if now - last < 0.05 then return end
            last = now
            sweep.Rotation = (now * 90) % 360

            local camera = workspace.CurrentCamera
            local me = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            local origin = me and me.Position or (camera and camera.CFrame.Position) or Vector3.zero
            local look = camera and camera.CFrame.LookVector or Vector3.new(0, 0, -1)
            local fwd = Vector3.new(look.X, 0, look.Z)
            fwd = fwd.Magnitude > 0.01 and fwd.Unit or Vector3.new(0, 0, -1)
            local right = fwd:Cross(Vector3.yAxis)

            for player, dot in pairs(dots) do
                local root = rootOf(player)
                if root then
                    local rel = root.Position - origin
                    dists[player] = rel.Magnitude
                    local x, y = rel:Dot(right) / HUD_RANGE * (HALF - 8), -rel:Dot(fwd) / HUD_RANGE * (HALF - 8)
                    local length = math.sqrt(x * x + y * y)
                    local out = length > HALF - 10
                    if out then
                        x, y = x / length * (HALF - 10), y / length * (HALF - 10)
                    end
                    dot.Position = UDim2.fromOffset(HALF + x, HALF + y)
                    dot.BackgroundTransparency = out and 0.6 or 0
                    dot.Visible = true
                else
                    dists[player] = nil
                    dot.Visible = false
                end
            end

            if now - lastSlow > 0.4 then
                lastSlow = now
                updateInfo()
                refreshEsp()
            end
        end))

        fit()
        task.defer(fit)

        Lifecycle.Track(scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
        Lifecycle.Track(page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
        Lifecycle.Track(body:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))

        return page
    end)()

    local AdminMenu = (function()
        local M = {}
        local LocalPlayer = Players.LocalPlayer

        local function nowStamp()
            local ok, value = pcall(function() return workspace:GetServerTimeNow() end)
            if ok and type(value) == "number" and value > 0 then
                return math.floor(value)
            end
            return os.time()
        end

        local sessionStart = nowStamp()

        local Config = {
            TitleStyles = {
                [5] = { TextColor = Color3.fromRGB(255, 215, 0), StrokeColor = Color3.fromRGB(180, 120, 0), Gradient1 = Color3.fromRGB(255, 200, 0), Gradient2 = Color3.fromRGB(255, 140, 0) },
                [4] = { TextColor = Color3.fromRGB(255, 100, 100), StrokeColor = Color3.fromRGB(150, 0, 0), Gradient1 = Color3.fromRGB(255, 80, 80), Gradient2 = Color3.fromRGB(200, 50, 50) },
                [3] = { TextColor = Color3.fromRGB(100, 180, 255), StrokeColor = Color3.fromRGB(0, 80, 150), Gradient1 = Color3.fromRGB(80, 160, 255), Gradient2 = Color3.fromRGB(50, 120, 220) },
                [2] = { TextColor = Color3.fromRGB(150, 255, 150), StrokeColor = Color3.fromRGB(0, 120, 0), Gradient1 = Color3.fromRGB(100, 255, 100), Gradient2 = Color3.fromRGB(60, 200, 60) },
                [1] = { TextColor = Color3.fromRGB(198, 204, 218), StrokeColor = Color3.fromRGB(92, 98, 112), Gradient1 = Color3.fromRGB(206, 212, 226), Gradient2 = Color3.fromRGB(154, 160, 174) },
            },
            DefaultTitle = "款脚本用户",
            DefaultStatus = "脚本成员",
            AdminListUrl = "https://pastefy.app/ZcD0xhzs/raw",
            AdminListRefresh = 180,
        }

        local admins = {}
        local index = {}
        local listeners = {}
        local appliedTitle = nil

        local function trimText(v)
            return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", ""))
        end

        local function parseColor(value)
            local v = trimText(value)
            if v == "" then return nil end
            local hex = string.match(v, "^#?(%x%x%x%x%x%x)$")
            if hex then
                return Color3.fromRGB(
                    tonumber(string.sub(hex, 1, 2), 16),
                    tonumber(string.sub(hex, 3, 4), 16),
                    tonumber(string.sub(hex, 5, 6), 16)
                )
            end
            local rs, gs, bs = string.match(v, "^(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
            if rs then
                return Color3.fromRGB(
                    math.clamp(tonumber(rs) or 0, 0, 255),
                    math.clamp(tonumber(gs) or 0, 0, 255),
                    math.clamp(tonumber(bs) or 0, 0, 255)
                )
            end
            return nil
        end

        local function mixColor(c, r, g, b, alpha)
            local function ch(v, t) return math.floor((v * 255 + (t - v * 255) * alpha) + 0.5) end
            return Color3.fromRGB(math.clamp(ch(c.R, r), 0, 255), math.clamp(ch(c.G, g), 0, 255), math.clamp(ch(c.B, b), 0, 255))
        end

        local function parseImage(value)

            local v = trimText(value)
            local id = string.match(v, "^(%d+)$") or string.match(v, "^rbxassetid://(%d+)$")
            if not id then return nil end
            return "rbxassetid://" .. id
        end

        local function rankImageKey(k)
            return string.match(k, "^bg(%d)$")
                or string.match(k, "^背景(%d)$")
                or string.match(k, "^背景图(%d)$")
                or string.match(k, "^rank(%d)bg$")
                or string.match(k, "^等级(%d)背景$")
        end

        local function rankColorKey(k)
            return string.match(k, "^color(%d)$")
                or string.match(k, "^颜色(%d)$")
                or string.match(k, "^rank(%d)color$")
                or string.match(k, "^等级(%d)颜色$")
        end

        local function splitPipe(line)
            local fields = {}
            local rest = tostring(line or "")
            while true do
                local bar = string.find(rest, "|", 1, true)
                if not bar then
                    fields[#fields + 1] = rest
                    break
                end
                fields[#fields + 1] = string.sub(rest, 1, bar - 1)
                rest = string.sub(rest, bar + 1)
            end
            return fields
        end

        local function parseList(text)
            local out, globals = {}, {}
            local function readGlobal(key, value)
                local k = string.lower(trimText(key))
                local v = trimText(value)
                if k == "title" or k == "标题" or k == "头衔" then
                    globals.Title = v
                elseif k == "online" or k == "status" or k == "在线" or k == "状态" then
                    globals.Status = v
                else
                    local rc = rankColorKey(k)
                    if rc then
                        globals.RankColors = globals.RankColors or {}
                        globals.RankColors[tonumber(rc)] = v
                    end
                    local rb = rankImageKey(k)
                    if rb then
                        globals.RankBgs = globals.RankBgs or {}
                        globals.RankBgs[tonumber(rb)] = v
                    end
                end
            end
            local function isGlobalKey(k)
                if rankColorKey(k) or rankImageKey(k) then return true end
                return k == "title" or k == "标题" or k == "头衔"
                    or k == "online" or k == "status" or k == "在线" or k == "状态"
            end
            for line in string.gmatch(tostring(text or ""), "[^\r\n]+") do
                local trimmed = trimText(line)
                if trimmed ~= "" and string.sub(trimmed, 1, 1) ~= "#" then
                    if string.sub(trimmed, 1, 1) == "@" then
                        local key, value = string.match(trimmed, "^@([^%s]+)%s*(.*)$")
                        if key then readGlobal(key, value) end
                    else
                        local eqKey, eqValue = string.match(trimmed, "^([^=|]+)%s*=%s*(.+)$")
                        if eqKey then
                            local v = trimText(eqValue)
                            if isGlobalKey(string.lower(trimText(eqKey))) then
                                readGlobal(eqKey, v)
                            elseif string.find(v, "%d") then
                                local namePart = trimText(eqKey)
                                if namePart ~= "" then
                                    out[namePart] = { Rank = tonumber(string.match(v, "%d+")) or 5 }
                                end
                            end
                        else
                            local fields = splitPipe(trimmed)
                            local namePart = trimText(fields[1])
                            if namePart ~= "" then
                                local e1 = trimText(fields[5])
                                local e2 = trimText(fields[6])
                                local extraColor, extraBg
                                if e1 ~= "" then
                                    if parseColor(e1) then extraColor = e1
                                    elseif parseImage(e1) then extraBg = e1 end
                                end
                                if e2 ~= "" then
                                    if parseImage(e2) then extraBg = e2
                                    elseif not extraColor and parseColor(e2) then extraColor = e2 end
                                end
                                local statusText = trimText(fields[4])

                                if not extraColor and not extraBg and parseImage(statusText) then
                                    extraBg = statusText
                                    statusText = ""
                                end
                                out[namePart] = {
                                    Rank   = tonumber(string.match(fields[2] or "", "%d+")) or 5,
                                    Title  = trimText(fields[3]),
                                    Status = statusText,
                                    Color  = extraColor,
                                    Bg     = extraBg,
                                }
                            end
                        end
                    end
                end
            end
            return out, globals
        end

        local appliedStatus = nil

        local rankColors = {}
        local rankBgs = {}

        local function applyGlobals(globals)
            if type(globals) ~= "table" then return end
            if type(FengTag) ~= "table" then return end
            local title = globals.Title
            if type(title) == "string" and title ~= "" and title ~= appliedTitle then
                appliedTitle = title
                if type(FengTag.SetTitleText) == "function" then pcall(FengTag.SetTitleText, title) end
            end
            if type(globals.RankColors) == "table" then
                for rank, value in pairs(globals.RankColors) do
                    local n, col = tonumber(rank), parseColor(value)
                    if n and col then rankColors[n] = col end
                end
                if type(FengTag.RefreshRankStyles) == "function" then pcall(FengTag.RefreshRankStyles) end
            end
            if type(globals.RankBgs) == "table" then
                for rank, value in pairs(globals.RankBgs) do
                    local n, img = tonumber(rank), parseImage(value)
                    if n and img then rankBgs[n] = img end
                end
                if type(FengTag.RefreshRankStyles) == "function" then pcall(FengTag.RefreshRankStyles) end
            end

            local status = globals.Status
            if type(status) == "string" and status ~= "" and status ~= appliedStatus then
                appliedStatus = status
                if type(FengTag.SetStatusWord) == "function" then pcall(FengTag.SetStatusWord, status) end
            end
        end

        local MENU_MIN_RANK = 3

        local function notifyListeners()
            local rank = M.Rank(LocalPlayer)
            local flag = rank >= MENU_MIN_RANK
            for _, fn in ipairs(listeners) do
                pcall(fn, flag, rank)
            end
        end

        local function refreshAdmins()
            local url = tostring(Config.AdminListUrl or "")
            if url == "" then return false end
            if type(FengTag) ~= "table" or type(FengTag.HttpGet) ~= "function" then return false end
            local sep = string.find(url, "?", 1, true) and "&" or "?"

            local requestOk, body = pcall(function()
                return FengTag.HttpGet(url .. sep .. "rand=" .. tostring(math.random(100000, 999999)))
            end)
            if not requestOk or type(body) ~= "string" or string.len(body) > 65536 then
                return false
            end

            local parsed, globals = parseList(body)
            local hasAdmins = next(parsed) ~= nil
            local hasGlobals = next(globals) ~= nil

            if trimText(body) == "" or (not hasAdmins and not hasGlobals) then
                return false
            end

            admins = parsed
            index = {}
            for name, data in pairs(admins) do
                index[string.lower(name)] = data
            end

            applyGlobals(globals)
            if type(FengTag.RefreshRankStyles) == "function" then pcall(FengTag.RefreshRankStyles) end
            notifyListeners()
            return true
        end

        local function adminOf(subject)
            local name
            if type(subject) == "string" then
                name = subject
            elseif subject then
                name = subject.Name
            end
            if type(name) ~= "string" or name == "" then return nil end
            return admins[name] or index[string.lower(name)]
        end

        function M.IsAdmin(subject) return adminOf(subject) ~= nil end
        function M.Rank(subject)
            local data = adminOf(subject)
            return data and tonumber(data.Rank) or 0
        end
        function M.RefreshAdmins() return refreshAdmins() end
        function M.OnAdminStateChanged(fn)
            if type(fn) ~= "function" then return end
            listeners[#listeners + 1] = fn
            local rank = M.Rank(LocalPlayer)
            pcall(fn, rank >= MENU_MIN_RANK, rank)
        end

        local function showKickPopup(kickerName)
            local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if not playerGui then return end
            local old = playerGui:FindFirstChild("FengYuKickPopup")
            if old then pcall(function() old:Destroy() end) end

            local gui = Instance.new("ScreenGui")
            gui.Name = "FengYuKickPopup"
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 2147000300
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            gui.Parent = playerGui

            local popup = Instance.new("Frame")
            popup.Size = UDim2.new(0, 300, 0, 150)
            popup.Position = UDim2.new(0.5, -150, 0.4, 0)
            popup.BackgroundColor3 = Color3.fromRGB(35, 35, 40)
            popup.BorderSizePixel = 0
            popup.ZIndex = 2
            popup.Parent = gui

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 10)
            corner.Parent = popup

            local stroke = Instance.new("UIStroke")
            stroke.Thickness = 2
            stroke.Color = Color3.fromRGB(255, 70, 70)
            stroke.Parent = popup

            local head = Instance.new("Frame")
            head.Size = UDim2.new(1, 0, 0, 36)
            head.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
            head.BorderSizePixel = 0
            head.ZIndex = 3
            head.Parent = popup

            local headCorner = Instance.new("UICorner")
            headCorner.CornerRadius = UDim.new(0, 10)
            headCorner.Parent = head

            local headText = Instance.new("TextLabel")
            headText.Size = UDim2.new(1, -20, 1, 0)
            headText.Position = UDim2.new(0, 10, 0, 0)
            headText.BackgroundTransparency = 1
            headText.Font = Enum.Font.GothamBold
            headText.Text = "恭喜你被踢了"
            headText.TextSize = 16
            headText.TextColor3 = Color3.fromRGB(255, 255, 255)
            headText.TextXAlignment = Enum.TextXAlignment.Left
            headText.ZIndex = 4
            headText.Parent = head

            local body = Instance.new("TextLabel")
            body.Size = UDim2.new(1, -30, 1, -50)
            body.Position = UDim2.new(0, 15, 0, 46)
            body.BackgroundTransparency = 1
            body.Font = Enum.Font.Gotham
            body.Text = "权限使用者：" .. tostring(kickerName) .. "\n\n3 秒后自动断开连接"
            body.TextSize = 13
            body.TextWrapped = true
            body.TextColor3 = Color3.fromRGB(220, 220, 220)
            body.TextXAlignment = Enum.TextXAlignment.Left
            body.TextYAlignment = Enum.TextYAlignment.Top
            body.ZIndex = 3
            body.Parent = popup
        end

        local function executeBlackout(byName)
            local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if not playerGui then return end
            pcall(function()
                local old = playerGui:FindFirstChild("FengYuBlackout")
                if old then old:Destroy() end
            end)
            local gui = Instance.new("ScreenGui")
            gui.Name = "FengYuBlackout"
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 2147000200
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            gui.Parent = playerGui

            local shade = Instance.new("Frame")
            shade.Size = UDim2.new(1, 0, 1, 0)
            shade.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            shade.BackgroundTransparency = 1
            shade.BorderSizePixel = 0
            shade.ZIndex = 200
            shade.Parent = gui

            local hint = Instance.new("TextLabel")
            hint.Size = UDim2.new(1, 0, 0, 40)
            hint.Position = UDim2.new(0, 0, 0.5, -20)
            hint.BackgroundTransparency = 1
            hint.Font = Enum.Font.Gotham
            hint.Text = "没错你手机瞎了"
            hint.TextSize = 14
            hint.TextColor3 = Color3.fromRGB(255, 255, 255)
            hint.TextTransparency = 1
            hint.ZIndex = 201
            hint.Parent = shade

            local ts = nil
            pcall(function() ts = game:GetService("TweenService") end)
            if ts then
                pcall(function()
                    ts:Create(shade, TweenInfo.new(0.15), { BackgroundTransparency = 0 }):Play()
                    ts:Create(hint, TweenInfo.new(0.2), { TextTransparency = 0.25 }):Play()
                end)
            else
                shade.BackgroundTransparency = 0
                hint.TextTransparency = 0.25
            end

        end

        local lockConn = nil
        local lockBackup = nil

        local function applyMoveLock()
            local character = LocalPlayer.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if not humanoid then return end
            if not lockBackup then
                lockBackup = {
                    WalkSpeed = humanoid.WalkSpeed,
                    JumpPower = humanoid.JumpPower,
                    JumpHeight = humanoid.JumpHeight,
                }
            end
            humanoid.WalkSpeed = 0
            humanoid.JumpPower = 0
            humanoid.JumpHeight = 0
        end

        local function executeUnblackout(byName)
            pcall(function()
                local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
                if not playerGui then return end
                local gui = playerGui:FindFirstChild("FengYuBlackout")
                if gui then gui:Destroy() end
            end)
        end

        local function executeUnlock(byName)
            pcall(function()
                if lockConn then
                    lockConn:Disconnect()
                    lockConn = nil
                end
                local backup = lockBackup or { WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2 }
                local character = LocalPlayer.Character
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                if humanoid then
                    humanoid.WalkSpeed = backup.WalkSpeed or 16
                    humanoid.JumpPower = backup.JumpPower or 50
                    humanoid.JumpHeight = backup.JumpHeight or 7.2
                end
                lockBackup = nil
            end)
        end

        local function executeLock(byName)
            pcall(applyMoveLock)
            if lockConn then return end
            pcall(function()
                if LocalPlayer.CharacterAdded then
                    lockConn = Lifecycle.Track(LocalPlayer.CharacterAdded:Connect(function()
                        task.wait(0.6)
                        pcall(applyMoveLock)
                        task.wait(1.2)
                        pcall(applyMoveLock)
                    end))
                end
            end)
        end

        local function executeKill(killerName)
            local function tryOnce()
                local character = LocalPlayer.Character
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                if humanoid and humanoid.Health > 0 then
                    humanoid.Health = 0
                    return true
                end
                return false
            end
            pcall(tryOnce)

            task.spawn(function()
                for _ = 1, 10 do
                    task.wait(0.3)
                    if pcall(tryOnce) then return end
                end
            end)
        end

        local function executeKick(kickerName)
            local name = tostring(kickerName or "未知")

            pcall(showKickPopup, name)
            task.delay(2, function()
                pcall(function()
                    LocalPlayer:Kick("你已被脚本管理员" .. name .. "踢出服务器")
                end)
            end)
        end

        local acked = {}

        local handled = {}
        local handledCount = 0

        local function newToken()
            return tostring(nowStamp()) .. "_" .. tostring(math.random(100000, 999999))
        end

        local function tokenFresh(tokenText)
            local stamp = tonumber(string.match(tostring(tokenText or ""), "^(%d+)"))
            if not stamp then return false end

            if stamp < sessionStart - 2 then return false end
            local now = nowStamp()
            if stamp > now + 300 then return false end
            return true
        end

        local function tokenFirstTime(tokenText)
            local key = "tok:" .. tostring(tokenText)
            if handled[key] then return false end
            handled[key] = true
            handledCount = handledCount + 1
            if handledCount > 80 then
                handled = {}
                handled[key] = true
                handledCount = 1
            end
            return true
        end

        local function sendLocalKill(target, token)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return false end
            return FengTag.SendSignal("D|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(target.UserId) .. "|" .. tostring(token) .. "|" .. tostring(M.Rank(LocalPlayer)))
        end

        local function sendLocalUnblackout(target, token)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return false end
            return FengTag.SendSignal("N|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(target.UserId) .. "|" .. tostring(token) .. "|" .. tostring(M.Rank(LocalPlayer)))
        end

        local function sendLocalUnlock(target, token)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return false end
            return FengTag.SendSignal("U|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(target.UserId) .. "|" .. tostring(token) .. "|" .. tostring(M.Rank(LocalPlayer)))
        end

        local function sendLocalLock(target, token)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return false end
            return FengTag.SendSignal("M|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(target.UserId) .. "|" .. tostring(token) .. "|" .. tostring(M.Rank(LocalPlayer)))
        end

        local function sendLocalBlackout(target, token)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return false end
            return FengTag.SendSignal("B|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(target.UserId) .. "|" .. tostring(token) .. "|" .. tostring(M.Rank(LocalPlayer)))
        end

        local function sendLocalKick(target, token)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return false end
            return FengTag.SendSignal("K|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(target.UserId) .. "|" .. tostring(token) .. "|" .. tostring(M.Rank(LocalPlayer)))
        end

        local function resolveTarget(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return nil end
            local lowered = string.lower(keyword)
            local fuzzy = nil
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer then
                    local name = string.lower(player.Name or "")
                    local display = string.lower(player.DisplayName or "")
                    if name == lowered or display == lowered then return player end
                    if not fuzzy and (string.find(name, lowered, 1, true) or string.find(display, lowered, 1, true)) then
                        fuzzy = player
                    end
                end
            end
            return fuzzy
        end

        function M.KickByName(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return false, "请先填写要踢出的用户名" end
            if not FengTag or type(FengTag.SendSignal) ~= "function" then
                return false, "通道不可用，需要执行器支持 HTTP"
            end
            local target = resolveTarget(keyword)
            local token = newToken()

            if not target then return false, "本服务器没有这个玩家" end
            local okLocal = sendLocalKick(target, token)
            if not okLocal then return false, "指令发送失败，请稍后重试" end
            task.delay(2.5, function()
                if target.Parent and not acked[token] then sendLocalKick(target, token) end
            end)
            return true, "已发出踢出指令：" .. tostring(target.Name)
        end

        function M.KillByName(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return false, "请先填写要杀死的用户名" end
            local target = resolveTarget(keyword)
            if not target then return false, "本服务器没有这个玩家" end
            local token = newToken()
            local okLocal = sendLocalKill(target, token)
            if not okLocal then return false, "指令发送失败，请稍后重试" end
            task.delay(2.5, function()
                if target.Parent and not acked[token] then sendLocalKill(target, token) end
            end)
            return true, "已发出杀死指令：" .. tostring(target.Name)
        end

        function M.BlackoutByName(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return false, "请先填写要黑屏的用户名" end
            local target = resolveTarget(keyword)
            if not target then return false, "本服务器没有这个玩家" end
            local token = newToken()
            local okLocal = sendLocalBlackout(target, token)
            if not okLocal then return false, "指令发送失败，请稍后重试" end
            task.delay(2.5, function()
                if target.Parent and not acked[token] then sendLocalBlackout(target, token) end
            end)
            return true, "已发出黑屏指令：" .. tostring(target.Name)
        end

        function M.LockByName(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return false, "请先填写要限制的用户名" end
            local target = resolveTarget(keyword)
            if not target then return false, "本服务器没有这个玩家" end
            local token = newToken()
            local okLocal = sendLocalLock(target, token)
            if not okLocal then return false, "指令发送失败，请稍后重试" end
            task.delay(2.5, function()
                if target.Parent and not acked[token] then sendLocalLock(target, token) end
            end)
            return true, "已发出限制移动指令：" .. tostring(target.Name)
        end

        function M.UnblackoutByName(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return false, "请先填写要解除黑屏的用户名" end
            local target = resolveTarget(keyword)
            if not target then return false, "本服务器没有这个玩家" end
            local token = newToken()
            local okLocal = sendLocalUnblackout(target, token)
            if not okLocal then return false, "指令发送失败，请稍后重试" end
            task.delay(2.5, function()
                if target.Parent and not acked[token] then sendLocalUnblackout(target, token) end
            end)
            return true, "已发出解除黑屏指令：" .. tostring(target.Name)
        end

        local function sendActionAck(senderId, tokenText)
            if type(FengTag) ~= "table" or type(FengTag.SendSignal) ~= "function" then return end
            pcall(FengTag.SendSignal, "A|" .. tostring(LocalPlayer.UserId) .. "|" .. tostring(senderId) .. "|" .. tostring(tokenText))
        end

        local function handleActionAck(message)
            local senderText, targetText, tokenText = string.match(tostring(message or ""), "^A|(%d+)|(%d+)|(%d+_%d+)$")
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            acked[tokenText] = true
        end

        local function handleLocalUnblackout(message)
            local senderText, targetText, tokenText, rankText = string.match(tostring(message or ""), "^N|(%d+)|(%d+)|(%d+_%d+)|(%d+)$")
            if not senderText then senderText, targetText, tokenText = string.match(tostring(message or ""), "^N|(%d+)|(%d+)|(%d+_%d+)$") end
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            if not tokenFresh(tokenText) then return end
            if not tokenFirstTime(tokenText) then return end
            local sender = Players:GetPlayerByUserId(tonumber(senderText))
            if not sender then return end
            local senderRank = math.max(M.Rank(sender), tonumber(rankText) or 0)
            if senderRank < 1 then return end

            local selfRank = M.Rank(LocalPlayer)
            if selfRank > 0 and senderRank < selfRank then return end
            sendActionAck(senderText, tokenText)
            executeUnblackout(sender.Name)
        end

        function M.UnlockByName(rawName)
            local keyword = trimText(rawName)
            if keyword == "" then return false, "请先填写要解除的用户名" end
            local target = resolveTarget(keyword)
            if not target then return false, "本服务器没有这个玩家" end
            local token = newToken()
            local okLocal = sendLocalUnlock(target, token)
            if not okLocal then return false, "指令发送失败，请稍后重试" end
            task.delay(2.5, function()
                if target.Parent and not acked[token] then sendLocalUnlock(target, token) end
            end)
            return true, "已发出解除限制指令：" .. tostring(target.Name)
        end

        local function handleLocalUnlock(message)
            local senderText, targetText, tokenText, rankText = string.match(tostring(message or ""), "^U|(%d+)|(%d+)|(%d+_%d+)|(%d+)$")
            if not senderText then senderText, targetText, tokenText = string.match(tostring(message or ""), "^U|(%d+)|(%d+)|(%d+_%d+)$") end
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            if not tokenFresh(tokenText) then return end
            if not tokenFirstTime(tokenText) then return end
            local sender = Players:GetPlayerByUserId(tonumber(senderText))
            if not sender then return end
            local senderRank = math.max(M.Rank(sender), tonumber(rankText) or 0)
            if senderRank < 1 then return end

            local selfRank = M.Rank(LocalPlayer)
            if selfRank > 0 and senderRank < selfRank then return end
            sendActionAck(senderText, tokenText)
            executeUnlock(sender.Name)
        end

        local function handleLocalLock(message)
            local senderText, targetText, tokenText, rankText = string.match(tostring(message or ""), "^M|(%d+)|(%d+)|(%d+_%d+)|(%d+)$")
            if not senderText then senderText, targetText, tokenText = string.match(tostring(message or ""), "^M|(%d+)|(%d+)|(%d+_%d+)$") end
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            if not tokenFresh(tokenText) then return end
            if not tokenFirstTime(tokenText) then return end
            local sender = Players:GetPlayerByUserId(tonumber(senderText))
            if not sender then return end
            local senderRank = math.max(M.Rank(sender), tonumber(rankText) or 0)
            if senderRank < 1 then return end

            local selfRank = M.Rank(LocalPlayer)
            if selfRank > 0 and senderRank < selfRank then return end
            sendActionAck(senderText, tokenText)
            executeLock(sender.Name)
        end

        local function handleLocalBlackout(message)
            local senderText, targetText, tokenText, rankText = string.match(tostring(message or ""), "^B|(%d+)|(%d+)|(%d+_%d+)|(%d+)$")
            if not senderText then senderText, targetText, tokenText = string.match(tostring(message or ""), "^B|(%d+)|(%d+)|(%d+_%d+)$") end
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            if not tokenFresh(tokenText) then return end
            if not tokenFirstTime(tokenText) then return end
            local sender = Players:GetPlayerByUserId(tonumber(senderText))
            if not sender then return end
            local senderRank = math.max(M.Rank(sender), tonumber(rankText) or 0)
            if senderRank < 1 then return end

            local selfRank = M.Rank(LocalPlayer)
            if selfRank > 0 and senderRank < selfRank then return end
            sendActionAck(senderText, tokenText)
            executeBlackout(sender.Name)
        end

        local function handleLocalKill(message)
            local senderText, targetText, tokenText, rankText = string.match(tostring(message or ""), "^D|(%d+)|(%d+)|(%d+_%d+)|(%d+)$")
            if not senderText then senderText, targetText, tokenText = string.match(tostring(message or ""), "^D|(%d+)|(%d+)|(%d+_%d+)$") end
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            if not tokenFresh(tokenText) then return end
            if not tokenFirstTime(tokenText) then return end
            local sender = Players:GetPlayerByUserId(tonumber(senderText))
            if not sender then return end
            local senderRank = math.max(M.Rank(sender), tonumber(rankText) or 0)
            if senderRank < 1 then return end

            local selfRank = M.Rank(LocalPlayer)
            if selfRank > 0 and senderRank < selfRank then return end
            sendActionAck(senderText, tokenText)
            executeKill(sender.Name)
        end

        local function handleLocalKick(message)
            local senderText, targetText, tokenText, rankText = string.match(tostring(message or ""), "^K|(%d+)|(%d+)|(%d+_%d+)|(%d+)$")
            if not senderText then senderText, targetText, tokenText = string.match(tostring(message or ""), "^K|(%d+)|(%d+)|(%d+_%d+)$") end
            if not senderText then return end
            if tonumber(targetText) ~= tonumber(LocalPlayer.UserId) then return end
            if tonumber(senderText) == tonumber(LocalPlayer.UserId) then return end
            if not tokenFresh(tokenText) then return end
            if not tokenFirstTime(tokenText) then return end
            local sender = Players:GetPlayerByUserId(tonumber(senderText))
            if not sender then return end
            local senderRank = math.max(M.Rank(sender), tonumber(rankText) or 0)
            if senderRank < 1 then return end

            local selfRank = M.Rank(LocalPlayer)
            if selfRank > 0 and senderRank < selfRank then return end
            sendActionAck(senderText, tokenText)
            executeKick(sender.Name)
        end

        if type(FengTag) == "table" then
            if type(FengTag.SetTitleText) == "function" then pcall(FengTag.SetTitleText, Config.DefaultTitle) end
            if type(FengTag.SetStatusWord) == "function" then pcall(FengTag.SetStatusWord, Config.DefaultStatus) end
            if type(FengTag.SetRankStyleProvider) == "function" then
                FengTag.SetRankStyleProvider(function(player)
                    local data = adminOf(player)
                    if not data then return nil end
                    local rank = tonumber(data.Rank) or 0
                    local slot = math.clamp(rank, 1, 5)
                    local style = Config.TitleStyles[slot] or Config.TitleStyles[5]
                    local custom = parseColor(data.Color) or rankColors[slot]
                    local textColor, strokeColor, g1, g2
                    if custom then
                        textColor   = custom
                        strokeColor = mixColor(custom, 0, 0, 0, 0.55)
                        g1          = mixColor(custom, 255, 255, 255, 0.22)
                        g2          = mixColor(custom, 0, 0, 0, 0.18)
                    else
                        textColor, strokeColor, g1, g2 = style.TextColor, style.StrokeColor, style.Gradient1, style.Gradient2
                    end
                    local bg = parseImage(data.Bg) or rankBgs[slot]
                    return {
                        BgImage    = bg,
                        TextColor  = textColor,
                        StrokeColor = strokeColor,
                        Gradient1  = g1,
                        Gradient2  = g2,
                        Accent     = textColor,
                        Title      = data.Title,
                        Status     = data.Status,
                        User       = player and player.Name or "",
                    }
                end)
                pcall(FengTag.RefreshRankStyles)
            end
            if type(FengTag.OnSignal) == "function" then
                FengTag.OnSignal(handleLocalKick)
                FengTag.OnSignal(handleLocalKill)
                FengTag.OnSignal(handleLocalBlackout)
                FengTag.OnSignal(handleLocalLock)
                FengTag.OnSignal(handleLocalUnlock)
                FengTag.OnSignal(handleLocalUnblackout)
                FengTag.OnSignal(handleActionAck)
            end
        end

        local refreshSucceeded = false
        task.spawn(function()
            for _ = 1, 40 do
                local ok = false
                pcall(function() ok = refreshAdmins() end)
                if ok then refreshSucceeded = true break end
                task.wait(3)
            end
        end)

        task.spawn(function()
            while true do
                local longGap = math.max(30, tonumber(Config.AdminListRefresh) or 180)
                task.wait(refreshSucceeded and longGap or 20)
                local ok = false
                pcall(function() ok = refreshAdmins() end)
                if ok then refreshSucceeded = true end
            end
        end)

        return M
    end)()

    local sharedUserName = ""
    local function resolveNameInput(box)
        local text = ""
        if box and type(box.GetValue) == "function" then
            text = tostring(box:GetValue() or "")
        end
        text = string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")
        if text ~= "" then
            sharedUserName = text
            return text
        end
        return sharedUserName
    end

    local AdminPage = (function()
        local page = Instance.new("Frame")
        page.Name = "AdminSettingsPage"
        page.Size = UDim2.new(1, -151, 1, 0)
        page.Position = UDim2.new(0, 151, 0, 0)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.ZIndex = 102
        page.Parent = SettingsContent

        local PAGE_TEXT = Color3.fromRGB(246, 247, 255)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -24, 0, 24)
        title.Position = UDim2.new(0, 12, 0, 8)
        title.BackgroundTransparency = 1
        title.Font = Enum.Font.Gotham
        title.Text = "管理员菜单"
        title.TextSize = 20
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextColor3 = CurrentTheme.Text
        title.ZIndex = 103
        title.Parent = page
        AddToRegistry(title, "TextColor3", "Text")

        local desc = Instance.new("TextLabel")
        desc.Size = UDim2.new(1, -24, 0, 16)
        desc.Position = UDim2.new(0, 12, 0, 28)
        desc.BackgroundTransparency = 1
        desc.Font = Enum.Font.Gotham
        desc.Text = "由风御 X支持"
        desc.TextSize = 12
        desc.TextTransparency = 0.6
        desc.TextXAlignment = Enum.TextXAlignment.Left
        desc.TextColor3 = CurrentTheme.Text
        desc.ZIndex = 103
        desc.Parent = page
        AddToRegistry(desc, "TextColor3", "SubText")
        TextGradient:Skip(desc)

        local divider = Instance.new("Frame")
        divider.Size = UDim2.new(1, -24, 0, 1)
        divider.Position = UDim2.new(0, 12, 0, 49)
        divider.BackgroundColor3 = CurrentTheme.Stroke
        divider.BackgroundTransparency = 0.55
        divider.BorderSizePixel = 0
        divider.ZIndex = 103
        divider.Parent = page
        AddToRegistry(divider, "BackgroundColor3", "Stroke")

        local clip = Instance.new("Frame")
        clip.Size = UDim2.new(1, 0, 1, -49)
        clip.Position = UDim2.new(0, 0, 0, 49)
        clip.BackgroundTransparency = 1
        clip.ClipsDescendants = true
        clip.ZIndex = 102
        clip.Parent = page

        local scroll = Instance.new("ScrollingFrame")
        scroll.Size = UDim2.new(1, -24, 1, -10)
        scroll.Position = UDim2.new(0, 12, 0, 10)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 3
        scroll.ScrollBarImageColor3 = Color3.fromRGB(70, 84, 100)
        scroll.ScrollingDirection = Enum.ScrollingDirection.Y
        scroll.CanvasSize = UDim2.new(0, 0, 0, 340)
        scroll.ZIndex = 103
        scroll.Parent = clip

        local body = Instance.new("Frame")
        body.Size = UDim2.new(1, 0, 0, 340)
        body.BackgroundTransparency = 1
        body.ZIndex = 103
        body.Parent = scroll

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 6)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = body

        local builder = createSectionBuilder(body, body, 330, 1, nil)

        local kickBox = builder:Textbox({
            Parent = body,
            Name = "输入用户名",
            Placeholder = "填写用户名...",
        })

        builder:Button({
            Parent = body,
            Name = "踢出该玩家",
            Callback = function()
                local text = resolveNameInput(kickBox)
                local ok = AdminMenu.KickByName(text)

            end,
        })

        builder:Button({
            Parent = body,
            Name = "杀死玩家",
            Callback = function()
                local text = resolveNameInput(kickBox)
                local ok = AdminMenu.KillByName(text)

            end,
        })

        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        return page
    end)()

    local VIPPage = (function()
        local page = Instance.new("Frame")
        page.Name = "VIPSettingsPage"
        page.Size = UDim2.new(1, -151, 1, 0)
        page.Position = UDim2.new(0, 151, 0, 0)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.ZIndex = 102
        page.Parent = SettingsContent

        local vTitle = Instance.new("TextLabel")
        vTitle.Size = UDim2.new(1, -24, 0, 24)
        vTitle.Position = UDim2.new(0, 12, 0, 8)
        vTitle.BackgroundTransparency = 1
        vTitle.Font = Enum.Font.Gotham
        vTitle.Text = "VIP菜单"
        vTitle.TextSize = 20
        vTitle.TextXAlignment = Enum.TextXAlignment.Left
        vTitle.TextColor3 = CurrentTheme.Text
        vTitle.ZIndex = 103
        vTitle.Parent = page
        AddToRegistry(vTitle, "TextColor3", "Text")

        local vDesc = Instance.new("TextLabel")
        vDesc.Size = UDim2.new(1, -24, 0, 16)
        vDesc.Position = UDim2.new(0, 12, 0, 28)
        vDesc.BackgroundTransparency = 1
        vDesc.Font = Enum.Font.Gotham
        vDesc.Text = "VIP的专属，可以对使用同一个脚本的人使用"
        vDesc.TextSize = 12
        vDesc.TextWrapped = true
        vDesc.TextTransparency = 0.6
        vDesc.TextXAlignment = Enum.TextXAlignment.Left
        vDesc.TextColor3 = CurrentTheme.Text
        vDesc.ZIndex = 103
        vDesc.Parent = page
        AddToRegistry(vDesc, "TextColor3", "SubText")
        TextGradient:Skip(vDesc)

        local vDivider = Instance.new("Frame")
        vDivider.Size = UDim2.new(1, -24, 0, 1)
        vDivider.Position = UDim2.new(0, 12, 0, 49)
        vDivider.BackgroundColor3 = CurrentTheme.Stroke
        vDivider.BackgroundTransparency = 0.55
        vDivider.BorderSizePixel = 0
        vDivider.ZIndex = 103
        vDivider.Parent = page
        AddToRegistry(vDivider, "BackgroundColor3", "Stroke")

        local vClip = Instance.new("Frame")
        vClip.Name = "VIPContentClip"
        vClip.Size = UDim2.new(1, 0, 1, -49)
        vClip.Position = UDim2.new(0, 0, 0, 49)
        vClip.BackgroundTransparency = 1
        vClip.BorderSizePixel = 0
        vClip.ClipsDescendants = true
        vClip.ZIndex = 103
        vClip.Parent = page

        local scroll = Instance.new("ScrollingFrame")
        scroll.Name = "VIPScroll"
        scroll.Size = UDim2.new(1, -24, 1, -20)
        scroll.Position = UDim2.new(0, 12, 0, 10)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 3
        scroll.ScrollingDirection = Enum.ScrollingDirection.Y
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        scroll.ZIndex = 103
        scroll.Parent = vClip

        local body = Instance.new("Frame")
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.BackgroundTransparency = 1
        body.ZIndex = 103
        body.Parent = scroll

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 6)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = body

        local builder = createSectionBuilder(body, body, 330, 1, nil)

        local vipBox = builder:Textbox({
            Parent = body,
            Name = "输入用户名",
            Placeholder = "填写用户名...",
        })

        builder:Button({
            Parent = body,
            Name = "黑屏此玩家",
            Callback = function()
                local text = resolveNameInput(vipBox)
                local ok = AdminMenu.BlackoutByName(text)

            end,
        })

        builder:Button({
            Parent = body,
            Name = "解除黑屏",
            Callback = function()
                local text = resolveNameInput(vipBox)
                local ok = AdminMenu.UnblackoutByName(text)

            end,
        })

        builder:Button({
            Parent = body,
            Name = "限制移动",
            Callback = function()
                local text = resolveNameInput(vipBox)
                local ok = AdminMenu.LockByName(text)

            end,
        })

        builder:Button({
            Parent = body,
            Name = "解除限制移动",
            Callback = function()
                local text = resolveNameInput(vipBox)
                local ok = AdminMenu.UnlockByName(text)

            end,
        })

        scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y

        return page
    end)()

    local adminAllowed = false
    local vipAllowed = false
    local lastMenuRefresh = 0
    local function ShowPage(page)

        if os.clock() - lastMenuRefresh > 30 then
            lastMenuRefresh = os.clock()
            pcall(function()
                if AdminMenu and type(AdminMenu.RefreshAdmins) == "function" then AdminMenu.RefreshAdmins() end
            end)
        end
        if page == "admin" and not (adminAllowed == true) then page = "player" end
        if page == "vip" and not (vipAllowed == true) then page = "player" end
        AdminPage.Visible     = (page == "admin")
        VIPPage.Visible       = (page == "vip")
        PlayerPage.Visible    = (page == "player")
        SettingsPage.Visible  = (page == "settings")
        CustPage.Visible      = (page == "customize")
        TitlePage.Visible     = (page == "title")
        if Window.RadarPage then Window.RadarPage.Visible = (page == "radar") end
        local pOn = (page == "player")
        local sOn = (page == "settings")
        local cOn = (page == "customize")
        local tOn = (page == "title")
        local rOn = (page == "radar")
        local aOn = (page == "admin")
        local vOn = (page == "vip")
        AdminBtn.TextColor3     = aOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        VIPBtn.TextColor3       = vOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        PlayerBtn.TextColor3    = pOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        SettingsBtn.TextColor3  = sOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        CustBtn.TextColor3      = cOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        TitleBtn.TextColor3     = tOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        Window.NavRadarBtn.TextColor3 = rOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        AdminIcon.ImageColor3     = aOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        VIPIcon.ImageColor3       = vOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        for _, bar in ipairs(AdminBars) do
            bar.BackgroundColor3 = aOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        end
        PlayerIcon.ImageColor3    = pOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        SettingsIcon.ImageColor3  = sOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        CustIcon.ImageColor3      = cOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        TitleIcon.ImageColor3     = tOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        Window.NavRadarIcon.ImageColor3 = rOn and Color3.fromRGB(255,255,255) or Color3.fromRGB(100,100,100)
        if rOn and type(Window.RadarRefresh) == "function" then
            pcall(Window.RadarRefresh)
        end
    end
    local function LayoutNav() end
    local function SetAdminAllowed(ok)
        adminAllowed = ok == true
        AdminBtn.Visible = adminAllowed
        LayoutNav()
        if not adminAllowed and AdminPage.Visible then
            ShowPage("player")
        end
    end
    local function SetVipAllowed(ok)
        vipAllowed = ok == true
        VIPBtn.Visible = vipAllowed
        LayoutNav()
        if not vipAllowed and VIPPage.Visible then
            ShowPage("player")
        end
    end
    SetAdminAllowed(false)
    SetVipAllowed(false)
    pcall(function()
        if AdminMenu and type(AdminMenu.OnAdminStateChanged) == "function" then
            AdminMenu.OnAdminStateChanged(function(isAdmin, rankData)
                SetAdminAllowed(isAdmin == true)
                SetVipAllowed(tonumber(rankData or 0) >= 2)
            end)
        end
    end)
    Lifecycle.Track(AdminBtn.MouseButton1Click:Connect(function()
        if not adminAllowed then return end
        ShowPage("admin")
    end))
    Lifecycle.Track(VIPBtn.MouseButton1Click:Connect(function()
        if not vipAllowed then return end
        ShowPage("vip")
    end))
    Lifecycle.Track(PlayerBtn.MouseButton1Click:Connect(function() ShowPage("player") end))
    Lifecycle.Track(SettingsBtn.MouseButton1Click:Connect(function() ShowPage("settings") end))
    Lifecycle.Track(CustBtn.MouseButton1Click:Connect(function() ShowPage("customize") end))
    Lifecycle.Track(TitleBtn.MouseButton1Click:Connect(function() ShowPage("title") end))
    Lifecycle.Track(Window.NavRadarBtn.MouseButton1Click:Connect(function() ShowPage("radar") end))
    ShowPage("player")

    Window._userCard = Window._playerCard

    local settingsOpen = false
    local outsideConn = nil

    local function isInside(m, frame)
        if not frame then return false end
        local ap, as = frame.AbsolutePosition, frame.AbsoluteSize
        return m.X >= ap.X and m.X <= ap.X + as.X and m.Y >= ap.Y and m.Y <= ap.Y + as.Y
    end

    local function animateSettingsText(showText)
        for _, root in ipairs({SettingsBox, SettingsContent}) do
            for _, obj in ipairs(root:GetDescendants()) do
                if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                    local original = obj:GetAttribute("SettingsOriginalTextTransparency")
                    if original == nil then
                        original = obj.TextTransparency
                        obj:SetAttribute("SettingsOriginalTextTransparency", original)
                    end
                    if showText then
                        obj.TextTransparency = 1
                        Tween(obj, {TextTransparency = original}, 0.22)
                    else
                        Tween(obj, {TextTransparency = 1}, 0.16)
                    end
                end
            end
        end
    end

    local function applySettingsLayout()
        if not settingsOpen then return end
        AccountProfile.Image = OriginalAccountProfileImage
        UserSettingButton.Visible = false
        PlayerCardArrowIcon.Visible = true
        SettingsPanel.Visible = true
        SettingsBox.Visible = true
        SettingsTitleBar.Visible = true
        LeftScrollingFrame.Visible = false
        LogoImage.Visible = false
        WindowName.Visible = false
        WindowContent.Visible = false
        if Window._configFrameRef then
            Window._configFrameRef.Visible = false
        end
        if Window._settingsRightMenu then
            Window._settingsRightMenu.Visible = false
        end
    end

    local function closeSettings()
        settingsOpen = false
        Window._settingsOpen = false
        AccountProfile.Image = OriginalAccountProfileImage
        UserSettingButton.Visible = true
        PlayerCardArrowIcon.Visible = false
        if outsideConn then outsideConn:Disconnect(); outsideConn = nil end
        animateSettingsText(false)
        Tween(SettingsBox, {Position = UDim2.new(0.5, -150, 0, 50)}, 0.25)
        task.delay(0.27, function()
            if settingsOpen then return end
            SettingsBox.Visible = false
            SettingsBox.Position = UDim2.new(0.5, 0, 0, 50)
            SettingsPanel.Visible = false
            SettingsTitleBar.Visible = false
            LeftScrollingFrame.Visible = not Window._isHomeLayout
            LogoImage.Visible = true
            WindowName.Visible = not CompactSidebarState.Value
            WindowContent.Visible = not CompactSidebarState.Value
            if Window._configFrameRef and not Window._isHomeLayout then
                Window._configFrameRef.Visible = true
            end
            if Window._settingsRightMenu then
                Window._settingsRightMenu.Visible = true
            end
        end)
    end

    local function openSettings()
        settingsOpen = true
        Window._settingsOpen = true
        SettingsBox.Position = UDim2.new(0.5, -150, 0, 50)
        applySettingsLayout()
        animateSettingsText(true)
        Tween(SettingsBox, {Position = UDim2.new(0.5, 0, 0, 50)}, 0.3)

        if outsideConn then outsideConn:Disconnect() end
        local settingsMouse = LocalPlayer:GetMouse()
        outsideConn = Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                if not isInside(settingsMouse, MainFrame)
                and not isInside(settingsMouse, BottomFrame) then
                    closeSettings()
                end
            end
        end))
    end

    local function toggleSettings()
        if settingsOpen then
            closeSettings()
        else
            openSettings()
        end
    end

    Lifecycle.Track(MainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
        if not MainFrame.Visible and settingsOpen then
            closeSettings()
        end
    end))

    Lifecycle.Track(BottomFrame.MouseEnter:Connect(function()
        Tween(UserSettingButton, {TextTransparency = 0.25}, 0.18)
    end))
    Lifecycle.Track(BottomFrame.MouseLeave:Connect(function()
        Tween(UserSettingButton, {TextTransparency = 0.5}, 0.18)
    end))
    Lifecycle.Track(BottomClick.MouseButton1Click:Connect(toggleSettings))

    local RightMenuFrame = Instance.new("Frame")
    Window._settingsRightMenu = RightMenuFrame
    RightMenuFrame.Size = UDim2.new(1, -151, 1, 0)
    RightMenuFrame.Position = UDim2.new(0, 151, 0, 0)
    RightMenuFrame.BackgroundTransparency = 0.6
    RightMenuFrame.ClipsDescendants = true
    RightMenuFrame.Parent = MainFrame
    Instance.new("UICorner", RightMenuFrame).CornerRadius = UDim.new(0, 13)
    AddToRegistry(RightMenuFrame, "BackgroundColor3", "Main")

    local RightStroke = Instance.new("UIStroke")
    RightStroke.Thickness = 1
    RightStroke.Transparency = 0.65
    RightStroke.Parent = RightMenuFrame
    AddToRegistry(RightStroke, "Color", "Stroke")

    if CardMode then
        RightMenuFrame.Size = UDim2.new(1, 0, 1, 0)
        RightMenuFrame.Position = UDim2.new(0, 0, 0, 0)
        RightMenuFrame.BackgroundTransparency = 1
        RightStroke.Transparency = 1
        LineFrame.Visible = false
        LeftScrollingFrame.Visible = false
        BottomFrame.Visible = false
    end

    CompactSidebarState.Width        = 150
    CompactSidebarState.CompactWidth = 56

    local function sidebarGap()
        return (CompactSidebarState.Value and CompactSidebarState.CompactWidth
                or CompactSidebarState.Width) + 1
    end

    ApplyCompactSidebar = function(enabled, instant)
        local compact = enabled == true
        CompactSidebarState.Value = compact
        local width = compact and CompactSidebarState.CompactWidth or CompactSidebarState.Width
        local time  = instant and 0 or 0.25
        local gap   = sidebarGap()

        Tween(LeftMenuFrame, { Size = UDim2.new(0, width, 1, 0) }, time)
        if not CardMode then
            Tween(RightMenuFrame, {
                Position = UDim2.new(0, gap, 0, 0),
                Size     = UDim2.new(1, -gap, 1, 0),
            }, time)
        end

        for _, page in ipairs({ AdminPage, VIPPage, PlayerPage, SettingsPage, CustPage, TitlePage, Window.RadarPage }) do
            if page then
                Tween(page, {
                    Position = UDim2.new(0, gap, 0, 0),
                    Size     = UDim2.new(1, -gap, 1, 0),
                }, time)
            end
        end
        local settingsActive = Window._settingsOpen == true
        WindowName.Visible    = (not compact) and not settingsActive
        WindowContent.Visible = (not compact) and not settingsActive
        LogoImage.Visible     = not settingsActive
        SettingsTitleBar.Visible = settingsActive

        AccountName.Visible        = not compact
        ExpireLabel.Visible        = not compact
        UserSettingButton.Visible  = (not compact) and not settingsActive
        PlayerCardArrowIcon.Visible = settingsActive

        for _, btn in ipairs(SettingsBox:GetChildren()) do
            if btn:IsA("TextButton") then
                local orig = btn:GetAttribute("NavText")
                if orig == nil then orig = btn.Text; btn:SetAttribute("NavText", orig) end
                btn.Text = compact and "" or orig
            end
        end

        for _, state in ipairs(Window._tabs or {}) do
            if state.textLabel then state.textLabel.Visible = not compact end
            for _, sub in ipairs(state.subTabs or {}) do
                if sub.textLabel then sub.textLabel.Visible = not compact end
            end
        end

        for _, card in ipairs(Window._cards or {}) do
            for _, t in ipairs(card.cardTabs or {}) do
                if t.textLabel then t.textLabel.Visible = not compact end
            end
        end
    end

    task.defer(function()
        pcall(function() ApplyCompactSidebar(CompactSidebarState.Value, true) end)
    end)

    local RightHeader = Instance.new("Frame")
    RightHeader.Size = UDim2.new(1, 0, 0, 50)
    RightHeader.BackgroundTransparency = 1
    RightHeader.Parent = RightMenuFrame

    local LineFrame_3 = Instance.new("Frame")
    LineFrame_3.Size = UDim2.new(1, -10, 0, 1)
    LineFrame_3.Position = UDim2.new(0.5, 0, 1, 0)
    LineFrame_3.AnchorPoint = Vector2.new(0.5, 1)
    LineFrame_3.BackgroundTransparency = 0.65
    LineFrame_3.BorderSizePixel = 0; LineFrame_3.Parent = RightHeader
    AddToRegistry(LineFrame_3, "BackgroundColor3", "Stroke")

    local resizerVisible = false
    local ButtonGroup = Instance.new("Frame")
    ButtonGroup.Size = UDim2.new(0, 200, 1, 0)   
    ButtonGroup.Position = UDim2.new(1, -210, 0, 0)
    ButtonGroup.BackgroundTransparency = 1; ButtonGroup.Parent = RightHeader
    local ButtonLayout = Instance.new("UIListLayout")
    ButtonLayout.FillDirection = Enum.FillDirection.Horizontal
    ButtonLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    ButtonLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    ButtonLayout.Padding = UDim.new(0, 5); ButtonLayout.Parent = ButtonGroup
    local ButtonPadding = Instance.new("UIPadding")
    ButtonPadding.PaddingRight = UDim.new(0, 10); ButtonPadding.Parent = ButtonGroup

    local function createControlButton(iconAsset, fallbackText, callback)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 32, 0, 32)
        btn.AutoButtonColor = false; btn.Text = ""
        btn.BackgroundTransparency = 0.2
        btn.BackgroundColor3 = CurrentTheme.Element or CurrentTheme.Top
        btn.Parent = ButtonGroup
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
        local accent = Instance.new("Frame")
        accent.Size = UDim2.new(0, 0, 0, 0)
        accent.AnchorPoint = Vector2.new(0.5, 0.5)
        accent.Position = UDim2.new(0.5, 0, 0.5, 0)
        accent.BackgroundTransparency = 1; accent.ZIndex = 2
        accent.BackgroundColor3 = CurrentTheme.Accent
        accent.Parent = btn
        Instance.new("UICorner", accent).CornerRadius = UDim.new(0, 7)
        local content
        if iconAsset then
            content = Instance.new("ImageLabel")
            content.Size = UDim2.new(0, 14, 0, 14)
            content.AnchorPoint = Vector2.new(0.5, 0.5)
            content.Position = UDim2.new(0.5, 0, 0.5, 0)
            content.BackgroundTransparency = 1
            content.Image = iconAsset
            content.ImageColor3 = CurrentTheme.Text
            content.ImageTransparency = 0.3
            content.ZIndex = 3; content.Parent = btn
        else
            content = Instance.new("TextLabel")
            content.Size = UDim2.new(1, 0, 1, 0)
            content.BackgroundTransparency = 1
            content.Font = Enum.Font.GothamBold
            content.Text = fallbackText or ""
            content.TextSize = 18
            content.TextColor3 = CurrentTheme.Text
            content.TextTransparency = 0.3
            content.ZIndex = 3; content.Parent = btn
        end
        Lifecycle.Track(btn.MouseEnter:Connect(function()
            Tween(btn, {BackgroundTransparency = 0}, 0.2)
            if content then
                local p = content:IsA("ImageLabel") and "ImageTransparency" or "TextTransparency"
                Tween(content, {[p] = 0}, 0.2)
            end
            Tween(accent, {Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 0}, 0.2)
        end))
        Lifecycle.Track(btn.MouseLeave:Connect(function()
            Tween(btn, {BackgroundTransparency = 0.2}, 0.2)
            if content then
                local p = content:IsA("ImageLabel") and "ImageTransparency" or "TextTransparency"
                Tween(content, {[p] = 0.3}, 0.2)
            end
            Tween(accent, {Size = UDim2.new(0, 0, 0, 0), BackgroundTransparency = 1}, 0.2)
        end))
        Lifecycle.Track(btn.MouseButton1Click:Connect(callback))
        return btn, content, accent
    end

    if CardMode then
        CardReturnBtn = createControlButton("rbxassetid://130391877219356", nil, function()
            if Window._setHomeLayout then Window._setHomeLayout(true) end
        end)
        CardReturnBtn.Name = "CardReturnBtn"
        CardReturnBtn.LayoutOrder = -1
        CardReturnBtn.Visible = false
    end

    local DomainBtn, DomainBtnContent, DomainBtnAccent
    DomainBtn, DomainBtnContent, DomainBtnAccent = createControlButton("rbxassetid://124620632231839", nil, function()
        local hub = rawget(_G, "HubState")
        if type(hub) == "table" and type(hub.ToggleSemysAbyss) == "function" then
            pcall(hub.ToggleSemysAbyss)
            return
        end
        if type(FengUI.ToggleDomainExpansion) == "function" then
            pcall(FengUI.ToggleDomainExpansion, FengUI)
        end
    end)
    DomainBtn.Name = "DomainExpansionBtn"
    DomainBtn.LayoutOrder = -2

    local function ResetDomainBtnHover()
        if not DomainBtn or not DomainBtn.Parent then return end
        Tween(DomainBtn, { BackgroundTransparency = 0.2 }, 0.2)
        if DomainBtnContent then
            local p = DomainBtnContent:IsA("ImageLabel") and "ImageTransparency" or "TextTransparency"
            Tween(DomainBtnContent, { [p] = 0.3 }, 0.2)
        end
        if DomainBtnAccent then
            Tween(DomainBtnAccent, { Size = UDim2.new(0, 0, 0, 0), BackgroundTransparency = 1 }, 0.2)
        end
    end
    Lifecycle.Track(DomainBtn.MouseButton1Click:Connect(function()
        task.defer(ResetDomainBtnHover)
    end))
    pcall(function()
        Lifecycle.Track(ScreenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
            if ScreenGui.Enabled then task.defer(ResetDomainBtnHover) end
        end))
    end)

    local MinimizeBtn = createControlButton(nil, "−", function() end)
    local MaximizeBtn = createControlButton("rbxassetid://6031090998", nil, function()
        resizerVisible = not resizerVisible
        Resizer.Visible = resizerVisible
    end)
    local CloseBtn2 = createControlButton("rbxassetid://130510492706892", nil, function()

        if type(Window.Destroy) == "function" then
            Window:Destroy()
        else
            Lifecycle.Kill()
        end
    end)

    BuildConfigMenu(MainFrame, RightHeader, ScreenGui, Window)

    local TabContainer = Instance.new("Frame")
    TabContainer.Size = UDim2.new(1, 0, 1, -50)
    TabContainer.Position = UDim2.new(0, 0, 0, 50)
    TabContainer.BackgroundTransparency = 1
    TabContainer.ClipsDescendants = true
    TabContainer.Parent = RightMenuFrame

    local function keepScrollPosition(Scroll)
        if not Scroll or not Scroll:IsA("ScrollingFrame") then return end
        local KeepY = 0
        local Guard = false
        local LastSizeChange = -math.huge
        local function Restore()
            local MaxY = math.max(Scroll.CanvasSize.Y.Offset - Scroll.AbsoluteSize.Y, 0)
            local Want = math.max(0, math.min(KeepY, MaxY))
            if math.abs(Scroll.CanvasPosition.Y - Want) > 1 then
                Guard = true
                Scroll.CanvasPosition = Vector2.new(0, Want)
                task.defer(function() Guard = false end)
            end
        end
        Lifecycle.Track(Scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
            if Guard then return end
            local Pos = Scroll.CanvasPosition.Y
            if Pos > 0 then
                KeepY = Pos
            elseif KeepY > 0 and (os.clock() - LastSizeChange) < 0.6 then
                task.defer(Restore)
            else
                KeepY = 0
            end
        end))
        Lifecycle.Track(Scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            LastSizeChange = os.clock()
            task.defer(Restore)
            task.delay(0.12, Restore)
            task.delay(0.3, Restore)
        end))
    end

    local ContentScrolls = {}
    local function TrackContentScroll(Scroll)
        if not Scroll then return end
        table.insert(ContentScrolls, Scroll)
        keepScrollPosition(Scroll)
    end

    if CardMode then
        PageService = Instance.new("UIPageLayout")
        PageService.Parent = TabContainer
        PageService.TweenTime = 0.5
        PageService.EasingStyle = Enum.EasingStyle.Exponential
        PageService.EasingDirection = Enum.EasingDirection.Out
        PageService.HorizontalAlignment = Enum.HorizontalAlignment.Left
        PageService.GamepadInputEnabled = false
        PageService.ScrollWheelInputEnabled = false
        PageService.TouchInputEnabled = false

        HomePage = Instance.new("Frame")
        HomePage.Name = "HomePage"
        HomePage.Size = UDim2.new(1, 0, 1, 0)
        HomePage.BackgroundTransparency = 1
        HomePage.Parent = TabContainer

        local HomeScroll = Instance.new("ScrollingFrame")
        HomeScroll.Name = "HomeScroll"
        HomeScroll.Size = UDim2.new(1, 0, 1, 0)
        HomeScroll.BackgroundTransparency = 1
        HomeScroll.ScrollBarThickness = 0
        HomeScroll.ScrollBarImageTransparency = 1
        HomeScroll.ScrollingEnabled = true
        HomeScroll.ClipsDescendants = true
        HomeScroll.Parent = HomePage

        HomeContent = Instance.new("Frame")
        HomeContent.Name = "HomeContent"
        HomeContent.Size = UDim2.new(1, -24, 0, 60)
        HomeContent.Position = UDim2.new(0, 12, 0, 12)
        HomeContent.BackgroundTransparency = 1
        HomeContent.Parent = HomeScroll

        HomeList = Instance.new("UIGridLayout")
        HomeList.CellSize = UDim2.new(0.5, -8, 0, 60)
        HomeList.CellPadding = UDim2.new(0, 16, 0, 16)
        HomeList.SortOrder = Enum.SortOrder.LayoutOrder
        HomeList.FillDirection = Enum.FillDirection.Horizontal
        HomeList.FillDirectionMaxCells = 2
        HomeList.Parent = HomeContent

        local function updateHomeCanvas()
            local contentH = math.max(HomeList.AbsoluteContentSize.Y + 24, 60)
            HomeContent.Size = UDim2.new(1, -24, 0, contentH)
            HomeScroll.CanvasSize = UDim2.new(0, 0, 0, math.max(contentH + 12, 100))
        end
        Lifecycle.Track(HomeList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateHomeCanvas))
        Lifecycle.Track(HomeContent.ChildAdded:Connect(function()
            task.wait(0.05)
            updateHomeCanvas()
        end))
        Lifecycle.Track(HomeContent.ChildRemoved:Connect(function()
            task.wait(0.05)
            updateHomeCanvas()
        end))
        task.spawn(function()
            task.wait()
            updateHomeCanvas()
        end)
        TrackContentScroll(HomeScroll)

        local function setHomeLayout(isHome)
            local cfgFrame = Window._configFrameRef
            Window._isHomeLayout = isHome == true
            if isHome then
                LeftScrollingFrame.Visible = false
                BottomFrame.Visible = false
                LineFrame.Visible = false

                Tween(RightMenuFrame, {
                    Size = UDim2.new(1, 0, 1, 0),
                    Position = UDim2.new(0, 0, 0, 0),
                    BackgroundTransparency = 1
                }, 0.2)
                Tween(RightStroke, { Transparency = 1 }, 0.2)

                if cfgFrame then cfgFrame.Visible = false end
                if CardReturnBtn then CardReturnBtn.Visible = false end

                if PageService and HomePage then
                    pcall(function() PageService:JumpTo(HomePage) end)
                end

                for _, s in ipairs(Window._tabs) do
                    s.btn.BackgroundTransparency = 1
                    s.isActive = false
                    if s.glow then BackgroundTransparency = 1 end
                    if s.textLabel then Tween(s.textLabel, {TextTransparency = 0.3}, 0.2) end
                end
                Window._activeTab = nil
                Window._activeCard = nil
            else
                LeftScrollingFrame.Visible = not (Window._settingsOpen == true)
                BottomFrame.Visible = true
                LineFrame.Visible = true

                Tween(RightMenuFrame, {
                    Size = UDim2.new(1, -sidebarGap(), 1, 0),
                    Position = UDim2.new(0, sidebarGap(), 0, 0),
                    BackgroundTransparency = 0.6
                }, 0.2)
                Tween(RightStroke, { Transparency = 0.65 }, 0.2)

                if cfgFrame then cfgFrame.Visible = not (Window._settingsOpen == true) end
                if CardReturnBtn then CardReturnBtn.Visible = true end

                if Window._activeCard and Window._activeCard.pageContainer and PageService then
                    pcall(function() PageService:JumpTo(Window._activeCard.pageContainer) end)
                end

                if Window._refreshCardTabsVisibility then
                    Window._refreshCardTabsVisibility(Window._activeCard)
                end
            end
        end
        Window._setHomeLayout = setHomeLayout

        Window._refreshCardTabsVisibility = function(card)
    for _, tabState in ipairs(Window._tabs) do
        local tabNode = tabState.entry or tabState.btn
        if tabNode and tabNode.Parent then
            if card then
                tabNode.Visible = (tabState.card == card)
            else
                tabNode.Visible = (tabState.card == nil)
            end
        end
    end
    for _, catState in ipairs(Window._categories or {}) do
        if catState.frame and catState.frame.Parent then
            if catState.content then
                local hasMatching = false
                for _, tabState in ipairs(Window._tabs) do
                    local tabNode = tabState.entry or tabState.btn
                    if tabNode and tabNode.Parent == catState.content then
                        if card and tabState.card == card then hasMatching = true; break end
                        if not card and tabState.card == nil then hasMatching = true; break end
                    end
                end
                catState.frame.Visible = hasMatching
            else
                if card then
                    catState.frame.Visible = (catState.card == card)
                else
                    catState.frame.Visible = (catState.card == nil)
                end
            end
        end
    end
end
    else
        PageContainer = Instance.new("ScrollingFrame")
        PageContainer.Size = UDim2.new(1, 0, 1, 0)
        PageContainer.BackgroundTransparency = 1
        PageContainer.ScrollBarThickness = 0
        PageContainer.ScrollingEnabled = true
        PageContainer.Parent = TabContainer

        PageContent = Instance.new("Frame")
        PageContent.Size = UDim2.new(1, 0, 0, 0)
        PageContent.AutomaticSize = Enum.AutomaticSize.Y
        PageContent.BackgroundTransparency = 1
        PageContent.Parent = PageContainer

        PageList = Instance.new("UIListLayout")
        PageList.Padding = UDim.new(0, 0)
        PageList.SortOrder = Enum.SortOrder.LayoutOrder
        PageList.Parent = PageContent

        updatePageCanvas = function()
            PageContainer.CanvasSize = UDim2.new(0, 0, 0, PageList.AbsoluteContentSize.Y + 10)
        end
        Lifecycle.Track(PageList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updatePageCanvas))
        task.spawn(updatePageCanvas)
    end

    local dragToggle = false
    local dragStart, startPos

    local function handleDragBegin(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragToggle = true
            dragStart = input.Position
            startPos = MainFrame.Position
            local input_end
            input_end = Lifecycle.Track(input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragToggle = false; input_end:Disconnect()
                end
            end))
        end
    end

    Lifecycle.Track(HeadFrame.InputBegan:Connect(handleDragBegin))

    if CardMode then
        Lifecycle.Track(RightHeader.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1
               and input.UserInputType ~= Enum.UserInputType.Touch then return end
            local m = LocalPlayer:GetMouse()
            local function inside(f)
                if not f or not f.Visible then return false end
                local p, s = f.AbsolutePosition, f.AbsoluteSize
                return m.X >= p.X and m.X <= p.X + s.X and m.Y >= p.Y and m.Y <= p.Y + s.Y
            end
            if inside(ButtonGroup) then return end
            if CardReturnBtn and inside(CardReturnBtn) then return end
            handleDragBegin(input)
        end))
    end

    Lifecycle.Track(UserInputService.InputChanged:Connect(function(input)
        if dragToggle and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))

local function AnimateWindowIn()
    MainFrame.Visible  = true
    MainFrame.Size     = UDim2.new(0, 0, 0, 0)
    MainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
    TweenService:Create(MainFrame,
        TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
        { Size = UDim2.new(0, FINAL_WIDTH, 0, FINAL_HEIGHT) }
    ):Play()
    setShadowVisible(true, false)
end
    Lifecycle.Track(MainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
        if MainFrame.Visible then setShadowVisible(true, false)
        else setShadowVisible(false, false) end
    end))
    task.delay(0.1, AnimateWindowIn)

local MenuIcon
do
    local iconSize       = 40                       
    local draggable      = true
    local DragRate       = 25
    local DRAG_THRESHOLD = 6
    local ENABLE_SHADOW_ROLL = true

    local IconRoot     = Instance.new("Frame")
    local IconPop      = Instance.new("UIScale")
    local UICornerIcon = Instance.new("UICorner")
    local Stroke       = Instance.new("UIStroke")
    local Gradient     = Instance.new("UIGradient")
    local IconImage    = Instance.new("ImageLabel")
    local UICornerImg  = Instance.new("UICorner")

    IconRoot.Name                    = "FengMenuIcon"
    IconRoot.Parent                  = ScreenGui
    IconRoot.AnchorPoint             = Vector2.new(0, 0.5)
    IconRoot.BackgroundColor3        = Color3.fromRGB(20, 22, 27)
    IconRoot.BackgroundTransparency  = 1
    IconRoot.BorderSizePixel         = 0
    IconRoot.Size                    = UDim2.fromOffset(iconSize, iconSize)

    IconRoot.Position                = UDim2.new(0.92, 0, 0.01, iconSize / 2)
    IconRoot.ZIndex                  = 900
    IconRoot.ClipsDescendants        = false
    IconRoot.Active                  = true
    IconRoot.Visible                 = false

    IconPop.Scale  = 0.5
    IconPop.Parent = IconRoot

    UICornerIcon.CornerRadius = UDim.new(0, math.floor(iconSize * 0.28))
    UICornerIcon.Parent       = IconRoot

    Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    Stroke.Thickness       = 2
    Stroke.Color           = Color3.fromRGB(255, 255, 255)
    Stroke.Transparency    = 1
    Stroke.Parent          = IconRoot
    Gradient.Rotation      = 0
    Gradient.Parent        = Stroke

    IconImage.Name                   = "IconImg"
    IconImage.Parent                 = IconRoot
    IconImage.AnchorPoint            = Vector2.new(0.5, 0.5)
    IconImage.BackgroundTransparency = 1
    IconImage.BorderSizePixel        = 0
    IconImage.Position               = UDim2.fromScale(0.5, 0.5)
    IconImage.Size                   = UDim2.fromScale(1, 1)
    IconImage.ZIndex                 = 901
    IconImage.Image                  = "rbxassetid://83701039519151"
    IconImage.ImageColor3            = Color3.fromRGB(255, 255, 255)
    IconImage.ImageTransparency      = 1
    IconImage.ScaleType              = Enum.ScaleType.Stretch   

    UICornerImg.CornerRadius = UDim.new(0, math.floor(iconSize * 0.28))
    UICornerImg.Parent       = IconImage

    local shadowStrokesIcon = {}
    local shadowGradients   = {}
    for _, thick in ipairs({6, 5, 4, 3}) do
        local s = Instance.new("UIStroke")
        s.Thickness       = thick
        s.Color           = Color3.new(0, 0, 0)
        s.Transparency    = 1
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Parent          = IconRoot
        table.insert(shadowStrokesIcon, s)

        local g = Instance.new("UIGradient")
        g.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0.00, 0.4),
            NumberSequenceKeypoint.new(1.00, 0.0),
        })
        g.Parent = s
        table.insert(shadowGradients, g)
    end

    local shadowRollThread = nil
    local function SetIconShadow(visible)
        if shadowRollThread then
            pcall(task.cancel, shadowRollThread)
            shadowRollThread = nil
        end
        for _, s in ipairs(shadowStrokesIcon) do
            TweenService:Create(s, TweenInfo.new(0.175), {
                Transparency = visible and 0.9 or 1,
            }):Play()
        end
        if visible and ENABLE_SHADOW_ROLL then
            shadowRollThread = task.spawn(function()
                while true do
                    task.wait(0.025)
                    for _, g in ipairs(shadowGradients) do
                        if g.Parent then
                            g.Rotation = g.Rotation + 20
                        end
                    end
                end
            end)
        end
    end

    local function ApplyBorderAppearance()
        if not IconRoot.Parent then return end
        local Accent  = CurrentTheme.Accent or Color3.fromRGB(80, 140, 255)
        local Second  = Accent:Lerp(Color3.new(1, 1, 1), 0.55)
        local Clarity = 1
        local Peak    = 1 - Clarity
        local Base    = 1 - (Clarity * 0.45)
        Gradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0,   Accent),
            ColorSequenceKeypoint.new(0.3, Accent),
            ColorSequenceKeypoint.new(0.5, Second),
            ColorSequenceKeypoint.new(0.7, Accent),
            ColorSequenceKeypoint.new(1,   Accent),
        })
        Gradient.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0,   Base),
            NumberSequenceKeypoint.new(0.3, Base),
            NumberSequenceKeypoint.new(0.5, Peak),
            NumberSequenceKeypoint.new(0.7, Base),
            NumberSequenceKeypoint.new(1,   Base),
        })
    end
    ApplyBorderAppearance()

    local borderConn = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
        if not IconRoot.Parent then return end
        if Stroke.Transparency >= 0.99 then return end
        Gradient.Rotation = (Gradient.Rotation + 90 * math.min(dt, 0.1)) % 360
    end))
    Lifecycle.Track(IconRoot.Destroying:Connect(function()
        if borderConn then borderConn:Disconnect(); borderConn = nil end
        if shadowRollThread then pcall(task.cancel, shadowRollThread); shadowRollThread = nil end
    end))

    table.insert(ThemeListeners, ApplyBorderAppearance)

    local Visible   = false
    local ShowToken = 0

    local function SetIconVisible(val)
        if Visible == val then return end
        Visible   = val
        ShowToken = ShowToken + 1
        local Token    = ShowToken
        local ShowInfo = TweenInfo.new(0.55, Enum.EasingStyle.Back,  Enum.EasingDirection.Out)
        local HideInfo = TweenInfo.new(0.3,  Enum.EasingStyle.Quart, Enum.EasingDirection.In)
        local QuadOut  = TweenInfo.new(0.3,  Enum.EasingStyle.Quad,  Enum.EasingDirection.Out)
        local QuadIn   = TweenInfo.new(0.25, Enum.EasingStyle.Quad,  Enum.EasingDirection.In)

        if val then
            if not IconRoot.Visible then
                IconPop.Scale     = 0.15
                IconRoot.Rotation = -40
            end
            IconRoot.Visible = true
            TweenService:Create(IconPop,   ShowInfo, { Scale = 1 }):Play()
            TweenService:Create(IconRoot,  ShowInfo, { Rotation = 0 }):Play()
            TweenService:Create(IconRoot,  QuadOut,  { BackgroundTransparency = 0 }):Play()
            TweenService:Create(Stroke,    QuadOut,  { Transparency = 0 }):Play()
            TweenService:Create(IconImage, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                ImageTransparency = 0,
            }):Play()
            SetIconShadow(true)
        else
            TweenService:Create(IconPop,   HideInfo, { Scale = 0 }):Play()
            TweenService:Create(IconRoot,  HideInfo, { Rotation = 40 }):Play()
            TweenService:Create(IconRoot,  QuadIn,   { BackgroundTransparency = 1 }):Play()
            TweenService:Create(Stroke,    QuadIn,   { Transparency = 1 }):Play()
            TweenService:Create(IconImage, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                ImageTransparency = 1,
            }):Play()
            SetIconShadow(false)
            task.delay(0.34, function()
                if Token == ShowToken and not Visible and IconRoot.Parent then
                    IconRoot.Visible  = false
                    IconRoot.Rotation = 0
                end
            end)
        end
    end

    local function clampPosition(pos)
        local screenSize = ScreenGui.AbsoluteSize
        local sz = iconSize
        local nx = math.clamp(pos.X.Scale * screenSize.X + pos.X.Offset, 0, screenSize.X - sz)
        local ny = math.clamp(pos.Y.Scale * screenSize.Y + pos.Y.Offset, sz / 2, screenSize.Y - sz / 2)
        return UDim2.new(0, nx, 0, ny)
    end

    Lifecycle.Track(IconRoot.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
        and input.UserInputType ~= Enum.UserInputType.Touch then return end

        local dragStart = input.Position
        local startPos  = IconRoot.Position
        local moved     = false
        local moveConn, endConn, followConn
        local base       = clampPosition(startPos)
        local curX, curY = base.X.Offset, base.Y.Offset
        local tgtX, tgtY = curX, curY
        local velX, velY = 0, 0
        local released   = false

        local function stopFollow()
            if followConn then followConn:Disconnect(); followConn = nil end
        end
        local function startFollow()
            if followConn then return end
            followConn = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not IconRoot.Parent then stopFollow(); return end
                dt = math.min(dt, 0.05)
                local decay   = math.exp(-DragRate * dt)
                local changeX = curX - tgtX
                local changeY = curY - tgtY
                local tempX   = (velX + DragRate * changeX) * dt
                local tempY   = (velY + DragRate * changeY) * dt
                velX = (velX - DragRate * tempX) * decay
                velY = (velY - DragRate * tempY) * decay
                curX = tgtX + (changeX + tempX) * decay
                curY = tgtY + (changeY + tempY) * decay
                if released
                    and math.abs(tgtX - curX) < 0.15
                    and math.abs(tgtY - curY) < 0.15
                    and math.abs(velX) < 4
                    and math.abs(velY) < 4 then
                    curX, curY, velX, velY = tgtX, tgtY, 0, 0
                    IconRoot.Position = UDim2.new(0, math.round(curX), 0, math.round(curY))
                    stopFollow()
                    return
                end
                IconRoot.Position = UDim2.new(0, math.round(curX), 0, math.round(curY))
            end))
        end

        moveConn = Lifecycle.Track(UserInputService.InputChanged:Connect(function(mv)
            if mv.UserInputType ~= Enum.UserInputType.MouseMovement
            and mv.UserInputType ~= Enum.UserInputType.Touch then return end
            local delta = mv.Position - dragStart
            if (moved or delta.Magnitude > DRAG_THRESHOLD) and draggable then
                moved = true
                local raw = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
                local target = clampPosition(raw)
                tgtX, tgtY   = target.X.Offset, target.Y.Offset
                startFollow()
            end
        end))

        endConn = Lifecycle.Track(input.Changed:Connect(function()
            if input.UserInputState ~= Enum.UserInputState.End then return end
            moveConn:Disconnect()
            endConn:Disconnect()
            released = true
            if not followConn then stopFollow() end
            if not moved then
                Window:ToggleInterface()
            end
        end))
    end))

    MenuIcon = {
        Root    = IconRoot,
        Visible = false,
        _size   = iconSize,
        SetVisible = function(_, val)
            SetIconVisible(val == true)
        end,
        GetCenter = function(_)
            local Screen = ScreenGui.AbsoluteSize
            local Pos    = IconRoot.Position
            return Vector2.new(
                Pos.X.Scale * Screen.X + Pos.X.Offset + (iconSize / 2),
                Pos.Y.Scale * Screen.Y + Pos.Y.Offset
            )
        end,
        OnWindowToggle = function(_, windowVisible)
            SetIconVisible(not windowVisible)
        end,
        SetSize = function(_, sz)
            iconSize      = sz
            IconRoot.Size = UDim2.fromOffset(sz, sz)
            IconRoot.Position = UDim2.new(0.92, 0, 0.01, sz / 2)
            UICornerIcon.CornerRadius = UDim.new(0, math.floor(sz * 0.28))
            UICornerImg.CornerRadius  = UDim.new(0, math.floor(sz * 0.28))
        end,
        SetIcon = function(_, src)
            if type(src) == "number" then
                IconImage.Image = "rbxassetid://" .. tostring(src)
            elseif type(src) == "string" and src ~= "" then
                if tonumber(src) then
                    IconImage.Image = "rbxassetid://" .. src
                else
                    IconImage.Image = src
                end
            end
        end,
        SetIconColor = function(_, c)
            if typeof(c) == "Color3" then
                IconImage.ImageColor3 = c
            end
        end,
    }
end

MainFrame.Visible = true

do
    local hideList = { RightMenuFrame }
    if not CardMode then
        table.insert(hideList, 1, LeftMenuFrame)
    end

    local function setContentVisible(v)
        for _, c in ipairs(hideList) do
            if c then c.Visible = v end
        end
    end

    local LastContentScroll = nil

    local function IsVisibleChain(Object)
        local Inst = Object
        while Inst and Inst ~= ScreenGui do
            if Inst:IsA("GuiObject") and Inst.Visible == false then return false end
            Inst = Inst.Parent
        end
        return true
    end

    local function IsOnScreen(S)
        local AP, ASize = S.AbsolutePosition, S.AbsoluteSize
        local TP, TSize = TabContainer.AbsolutePosition, TabContainer.AbsoluteSize
        local OverlapX = math.min(AP.X + ASize.X, TP.X + TSize.X) - math.max(AP.X, TP.X)
        local OverlapY = math.min(AP.Y + ASize.Y, TP.Y + TSize.Y) - math.max(AP.Y, TP.Y)
        return OverlapX > ASize.X * 0.5 and OverlapY > 8
    end

    local function ActiveContentScroll()
        for i = #ContentScrolls, 1, -1 do
            local S = ContentScrolls[i]
            if S and S.Parent and S.AbsoluteSize.Y > 1 and IsVisibleChain(S) and IsOnScreen(S) then return S end
        end
        return nil
    end

    local function GetContentScrollY()
        local S = ActiveContentScroll()
        LastContentScroll = S
        if S then return S.CanvasPosition.Y end
        return 0
    end

    local function SetContentScrollY(Y)
        if type(Y) ~= "number" then return end
        local S = LastContentScroll
        if not (S and S.Parent) then S = ActiveContentScroll() end
        if not S then return end
        local MaxY = math.max(S.CanvasSize.Y.Offset - S.AbsoluteSize.Y, 0)
        S.CanvasPosition = Vector2.new(0, math.max(0, math.min(Y, MaxY)))
    end

    local MinState = {
        Minimized     = false,
        Minimizing    = false,
        RestorePos    = nil,
        RestoreSize   = nil,
        MinimizeStart = 0,
        ContentScrollY = 0,
    }

    function Window:_IsShrunk()
        return MinState.Minimized
    end

    function Window:Minimize()
        if MinState.Minimizing then return end
        if not MainFrame.Visible then return end

        MinState.Minimizing     = true
        MinState.MinimizeStart  = os.clock()
        MinState.RestorePos     = MainFrame.Position
        MinState.RestoreSize    = MainFrame.Size
        MinState.ContentScrollY = GetContentScrollY()

        setContentVisible(false)
        Resizer.Visible = false
        setShadowVisible(false, false)

        local ShrinkTween = TweenService:Create(MainFrame,
            TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            { Size = UDim2.fromOffset(0, 0) }
        )
        ShrinkTween:Play()

        Lifecycle.Track(ShrinkTween.Completed:Once(function(state)
            if state ~= Enum.PlaybackState.Completed then return end
            if not MinState.Minimizing then return end
            MinState.Minimized  = true
            MinState.Minimizing = false

            MainFrame.Visible = false

            MainFrame.Position = MinState.RestorePos
            if MinState.RestoreSize then
                MainFrame.Size = MinState.RestoreSize
            end

            if MenuIcon then MenuIcon:SetVisible(true) end
        end))
    end

    function Window:Restore()
        if not MinState.Minimized then
            if MinState.Minimizing then
                if os.clock() - MinState.MinimizeStart < 1.2 then
                    return
                end
                MinState.Minimizing = false
            else
                return
            end
        end
        MinState.Minimized = false

        if MinState.RestorePos then
            MainFrame.Position = MinState.RestorePos
        end

        local TargetSize = MinState.RestoreSize or UDim2.new(0, FINAL_WIDTH, 0, FINAL_HEIGHT)
        MainFrame.Size = UDim2.fromOffset(0, 0)
        MainFrame.Rotation = 0
        MainFrame.Visible  = true

        local RestoreScrollY = MinState.ContentScrollY
        task.defer(function() SetContentScrollY(RestoreScrollY) end)
        for _, Delay in ipairs({ 0.15, 0.3, 0.5, 0.8, 1.1 }) do
            task.delay(Delay, function() SetContentScrollY(RestoreScrollY) end)
        end

        local Tween_ = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        TweenService:Create(MainFrame, Tween_, { Size = TargetSize }):Play()

        task.delay(0.1, function()
            if not MainFrame.Visible then return end
            setContentVisible(true)
            setShadowVisible(true, false)

            Resizer.Visible = resizerVisible == true
            if MenuIcon then MenuIcon:SetVisible(false) end
        end)
    end

    function Window:ToggleInterface()
        if Window.Destroyed or Lifecycle.Dead then return end
        if MinState.Minimizing then
            if os.clock() - MinState.MinimizeStart < 1.2 then
                return
            end
            MinState.Minimizing = false
        end

        if MinState.Minimized or Window:_IsShrunk() then
            Window:Restore()
            return
        end

        if MainFrame.Visible then
            Window:Minimize()
        end
    end

    Lifecycle.Track(MinimizeBtn.MouseButton1Click:Connect(function()
        Window:Minimize()
    end))

    Lifecycle.Track(UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        if Keybind and input.KeyCode == Keybind then
            Window:ToggleInterface()
        end
    end))

    Lifecycle.Track(MainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
        TextGradient:SetPaused(not MainFrame.Visible)
        if not MainFrame.Visible and not MinState.Minimizing and not MinState.Minimized then
            if MenuIcon then MenuIcon:SetVisible(true) end
        end
    end))
end

    Window._currentCategory = nil
    function Window:Category(config)
    local name = type(config) == "table" and config.Name or config
    local collapsible = type(config) == "table" and config.Collapsible or false
    local opened = true
    if type(config) == "table" and config.Opened ~= nil then opened = config.Opened end
    local categoryFrame = Instance.new("Frame")
    categoryFrame.Size = UDim2.new(1, 0, 0, 0)
    categoryFrame.AutomaticSize = Enum.AutomaticSize.Y
    categoryFrame.BackgroundTransparency = 1
    categoryFrame.Parent = LeftScrollingFrame
    local catLayout = Instance.new("UIListLayout")
    catLayout.FillDirection = Enum.FillDirection.Vertical
    catLayout.SortOrder = Enum.SortOrder.LayoutOrder
    catLayout.Padding = UDim.new(0, 0); catLayout.Parent = categoryFrame
    local header = Instance.new("TextButton")
    header.Size = UDim2.new(1, 0, 0, 28)
    header.BackgroundTransparency = 1
    header.Text = name
    header.TextXAlignment = Enum.TextXAlignment.Left
    header.Font = Enum.Font.GothamBold
    header.TextSize = 13
    header.TextColor3 = CurrentTheme.Text
    header.TextTransparency = 0.5
    header.Parent = categoryFrame
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10); pad.Parent = header
    AddToRegistry(header, "TextColor3", "Text")
    local arrow = Instance.new("ImageLabel")
    arrow.Size = UDim2.new(0, 12, 0, 12)
    arrow.BackgroundTransparency = 1
    arrow.Image = "rbxassetid://8240930340"
    arrow.ImageColor3 = CurrentTheme.Text
    arrow.ImageTransparency = 0.3
    arrow.Visible = collapsible
    arrow.Rotation = opened and 0 or 180
    arrow.Parent = header
    arrow.AnchorPoint = Vector2.new(1, 0.5)
    arrow.Position = UDim2.new(1, -10, 0.5, 0)
    AddToRegistry(arrow, "ImageColor3", "Text")
    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, 0, 0, 0)
    content.BackgroundTransparency = 1
    content.AutomaticSize = Enum.AutomaticSize.None
    content.ClipsDescendants = true
    content.Visible = true; content.Parent = categoryFrame
    local contentList = Instance.new("UIListLayout")
    contentList.Padding = UDim.new(0, 4)
    contentList.SortOrder = Enum.SortOrder.LayoutOrder
    contentList.HorizontalAlignment = Enum.HorizontalAlignment.Center
    contentList.Parent = content
    local currentTween = nil
    local function getContentHeight() return contentList.AbsoluteContentSize.Y or 0 end
    local function setContentHeight(targetHeight, animate)
        targetHeight = math.max(0, targetHeight)
        local currentHeight = content.Size.Y.Offset
        if animate and currentHeight ~= targetHeight then
            if currentTween then currentTween:Cancel(); currentTween = nil end
            currentTween = TweenService:Create(content, TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Size = UDim2.new(1, 0, 0, targetHeight)})
            currentTween:Play()
            Lifecycle.Track(currentTween.Completed:Connect(function() currentTween = nil; task.spawn(updateTabCanvas) end))
        else
            content.Size = UDim2.new(1, 0, 0, targetHeight)
            task.spawn(updateTabCanvas)
        end
    end
    local function toggleCategory()
        if not collapsible then return end
        opened = not opened
        Tween(arrow, {Rotation = opened and 0 or 180}, 0.25)
        local targetHeight = opened and getContentHeight() or 0
        setContentHeight(targetHeight, true)
    end
    Lifecycle.Track(header.MouseButton1Click:Connect(toggleCategory))
    Lifecycle.Track(contentList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        if opened then
            local h = getContentHeight()
            if math.abs(h - content.Size.Y.Offset) > 0.5 then setContentHeight(h, false) end
        end
    end))
    task.spawn(function()
        task.wait()
        local h = getContentHeight()
        local initialHeight = opened and h or 0
        content.Size = UDim2.new(1, 0, 0, initialHeight)
        updateTabCanvas()
    end)
Window._currentCategory = {
    frame = categoryFrame, content = content, contentList = contentList,
    header = header, label = header, arrow = arrow,
    collapsible = collapsible, opened = opened, toggle = toggleCategory,
    card = CardMode and (Window._pendingCardContext or Window._lastCard) or nil,
}
Window._categories = Window._categories or {}
table.insert(Window._categories, Window._currentCategory)
table.insert(ThemeListeners, function() header.TextColor3 = CurrentTheme.Text; arrow.ImageColor3 = CurrentTheme.Text end)
return Window._currentCategory
end

    function Window:TabDivider()
    local parentContainer = LeftScrollingFrame
    local activeCat = Window._currentCategory
    local activeCard = CardMode and (Window._pendingCardContext or Window._lastCard) or nil
    if activeCat and (not CardMode or activeCat.card == activeCard) then
        parentContainer = activeCat.content
    end
    local line = Instance.new("Frame")
    line.Size = UDim2.new(1, -20, 0, 1)
    line.Position = UDim2.new(0, 10, 0, 0)
    line.BackgroundColor3 = CurrentTheme.Stroke
    line.BackgroundTransparency = 0.5
    line.BorderSizePixel = 0; line.Parent = parentContainer
    AddToRegistry(line, "BackgroundColor3", "Stroke")
    if CardMode and parentContainer == LeftScrollingFrame then
        Window._categories = Window._categories or {}
        table.insert(Window._categories, { frame = line, card = activeCard })
        if Window._activeCard and activeCard and Window._activeCard ~= activeCard then
            line.Visible = false
        end
    end
end

    Window._cards = {}
    function Window:Card(cfg)
        cfg = cfg or {}
        if not CardMode then
            local proxy = {}
            function proxy:Tab(name, icon)
                return Window:Tab(name, icon)
            end
            return proxy
        end

        local cardName  = cfg.Name or cfg.Title or "卡片"
        local cardDesc  = cfg.Desc or cfg.Description or cfg.SubName or ""
        local cardIcon  = cfg.Icon or cfg.Logo or 127194456372995
        local cardImage = cfg.Image or cfg.Banner

        local cardFrame = Instance.new("Frame")
        cardFrame.Name = "HomeCard"
        cardFrame.Size = UDim2.new(0, 0, 0, 60)
        cardFrame.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
        cardFrame.BorderSizePixel = 0
        cardFrame.ClipsDescendants = true
        cardFrame.Parent = HomeContent
        Instance.new("UICorner", cardFrame).CornerRadius = UDim.new(0, 5)

        local cardStroke = Instance.new("UIStroke")
        cardStroke.Color = CurrentTheme.Accent:Lerp(Color3.fromRGB(10, 10, 10), 0.55)
        cardStroke.Thickness = 1
        cardStroke.Parent = cardFrame
        table.insert(ThemeListeners, function()
            if cardFrame.Parent then
                cardStroke.Color = CurrentTheme.Accent:Lerp(Color3.fromRGB(10, 10, 10), 0.55)
            end
        end)

        if cardImage and tostring(cardImage) ~= "" then
            local banner = Instance.new("ImageLabel")
            banner.Size = UDim2.new(1, 0, 1, 0)
            banner.BackgroundTransparency = 1
            banner.Image = formatIconAsset(cardImage, "")
            banner.ScaleType = Enum.ScaleType.Crop
            banner.ZIndex = 1
            banner.Parent = cardFrame
            Instance.new("UICorner", banner).CornerRadius = UDim.new(0, 5)
        end

        local info = Instance.new("Frame")
        info.Size = UDim2.new(1, 0, 1, 0)
        info.BackgroundTransparency = 1
        info.ZIndex = 2
        info.Parent = cardFrame
        local infoPad = Instance.new("UIPadding")
        infoPad.PaddingLeft = UDim.new(0, 15)
        infoPad.Parent = info
        local infoLayout = Instance.new("UIListLayout")
        infoLayout.Padding = UDim.new(0, 10)
        infoLayout.FillDirection = Enum.FillDirection.Horizontal
        infoLayout.SortOrder = Enum.SortOrder.LayoutOrder
        infoLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        infoLayout.Parent = info

        local cardIconImg = Instance.new("ImageLabel")
        cardIconImg.Size = UDim2.new(0, 25, 0, 25)
        cardIconImg.BackgroundTransparency = 1
        cardIconImg.LayoutOrder = -1
        cardIconImg.Image = formatIconAsset(cardIcon, "rbxassetid://9904843409")
        cardIconImg.ImageColor3 = Color3.new(1, 1, 1)
        cardIconImg.ZIndex = 3
        cardIconImg.Parent = info

        local textFrame = Instance.new("Frame")
        textFrame.Size = UDim2.new(0, 150, 0, 32)
        textFrame.BackgroundTransparency = 1
        textFrame.ZIndex = 2
        textFrame.Parent = info
        local textLayout = Instance.new("UIListLayout")
        textLayout.Padding = UDim.new(0, 2)
        textLayout.SortOrder = Enum.SortOrder.LayoutOrder
        textLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        textLayout.Parent = textFrame

        local cardTitle = Instance.new("TextLabel")
        cardTitle.Size = UDim2.new(0, 150, 0, 14)
        cardTitle.BackgroundTransparency = 1
        cardTitle.Font = Enum.Font.GothamBold
        cardTitle.Text = cardName
        cardTitle.TextSize = 15
        cardTitle.TextColor3 = CurrentTheme.Accent
        cardTitle.TextXAlignment = Enum.TextXAlignment.Left
        cardTitle.ZIndex = 3
        cardTitle.Parent = textFrame
        AddToRegistry(cardTitle, "TextColor3", "Accent")
        TextGradient:Skip(cardTitle)

        local cardDescLbl = Instance.new("TextLabel")
        cardDescLbl.Size = UDim2.new(0, 150, 0, 10)
        cardDescLbl.BackgroundTransparency = 1
        cardDescLbl.Font = Enum.Font.GothamMedium
        cardDescLbl.Text = cardDesc
        cardDescLbl.TextSize = 10
        cardDescLbl.TextColor3 = CurrentTheme.Text
        cardDescLbl.TextTransparency = 0.3
        cardDescLbl.TextXAlignment = Enum.TextXAlignment.Left
        cardDescLbl.ZIndex = 3
        cardDescLbl.Parent = textFrame
        AddToRegistry(cardDescLbl, "TextColor3", "Text")
        TextGradient:Skip(cardDescLbl)

        local cardObj = {
            Name = cardName,
            Frame = cardFrame,
            Tabs = {},
            cardTabs = {},
            activeCardTab = nil,
            targetTabState = nil,
            pageContainer = nil,
            pageService = nil,
        }

        if CardMode then
            local cardPageContainer = Instance.new("Frame")
            cardPageContainer.Name = "CardPageContainer_" .. cardName
            cardPageContainer.Size = UDim2.new(1, 0, 1, 0)
            cardPageContainer.BackgroundTransparency = 1
            cardPageContainer.ClipsDescendants = true
            cardPageContainer.Parent = TabContainer

            cardObj.pageContainer = cardPageContainer
        end

        local cardClick = Instance.new("TextButton")
        cardClick.Size = UDim2.new(1, 0, 1, 0)
        cardClick.BackgroundTransparency = 1
        cardClick.Text = ""
        cardClick.AutoButtonColor = false
        cardClick.ZIndex = 10
        cardClick.Parent = cardFrame

        function cardObj:Tab(name, icon)
            local prev = Window._pendingCardContext
            Window._pendingCardContext = cardObj
            local tabBuilder = Window:Tab(name, icon)
            Window._pendingCardContext = prev

            local tabState = Window._tabs[#Window._tabs]
            cardObj.targetTabState = tabState

            return tabBuilder
        end

        Lifecycle.Track(cardClick.MouseButton1Click:Connect(function()
            local mouse = LocalPlayer:GetMouse()
            local relX = mouse.X - cardFrame.AbsolutePosition.X
            local relY = mouse.Y - cardFrame.AbsolutePosition.Y
            if relX >= 0 and relY >= 0
                and relX <= cardFrame.AbsoluteSize.X and relY <= cardFrame.AbsoluteSize.Y then
                local circle = Instance.new("Frame")
                circle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                circle.BackgroundTransparency = 0.75
                circle.BorderSizePixel = 0
                circle.AnchorPoint = Vector2.new(0.5, 0.5)
                circle.Position = UDim2.new(0, relX, 0, relY)
                circle.Size = UDim2.new(0, 0, 0, 0)
                circle.ZIndex = 15
                circle.Parent = cardFrame
                Instance.new("UICorner", circle).CornerRadius = UDim.new(1, 0)
                local tw = TweenService:Create(circle,
                    TweenInfo.new(2.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                    {
                        Size = UDim2.new(0, cardFrame.AbsoluteSize.X * 1.5, 0,
                                             cardFrame.AbsoluteSize.X * 1.5),
                        BackgroundTransparency = 1,
                    }
                )
                Lifecycle.Track(tw.Completed:Connect(function() circle:Destroy() end))
                tw:Play()
            end

            Window._activeCard = cardObj
            if PageService and cardObj.pageContainer then
                pcall(function() PageService:JumpTo(cardObj.pageContainer) end)
            end
            if Window._refreshCardTabsVisibility then
                Window._refreshCardTabsVisibility(cardObj)
            end
            if Window._setHomeLayout then Window._setHomeLayout(false) end

            local targetTab = cardObj.activeCardTab or cardObj.cardTabs[1]
            if targetTab and targetTab.openTab then
                targetTab.openTab()
            end
        end))

        table.insert(Window._cards, cardObj)
        Window._lastCard = cardObj
        return cardObj
    end

    Window._activeTab = nil
    Window._activeCard = nil
    Window._tabs = {}
    function Window:Tab(name, icon)
        local tabLocked     = false
        local tabLockedText = "已锁定"
        local tabCfg = type(name) == "table" and name or nil
        if type(name) == "table" then
            local cfg = name
            name = cfg.Name or cfg.Text or "Tab"
            icon = cfg.Icon or cfg.Logo
            tabLocked = cfg.Locked == true
            tabLockedText = cfg.TextLocked
                        or cfg.LockMessage
                        or "已锁定"
        end

        local cardContext = Window._pendingCardContext
if CardMode and not cardContext then
    cardContext = Window._lastCard
end

local parentContainer = LeftScrollingFrame
local activeCat = Window._currentCategory
if activeCat and (not CardMode or activeCat.card == cardContext) then
    parentContainer = activeCat.content
end

        local TabEntry = Instance.new("Frame")
        TabEntry.Name = tostring(name) .. "_Entry"
        TabEntry.Size = UDim2.new(1, 0, 0, 30)
        TabEntry.AutomaticSize = Enum.AutomaticSize.Y
        TabEntry.BackgroundTransparency = 1
        TabEntry.BorderSizePixel = 0
        TabEntry.Parent = parentContainer

        local TabEntryLayout = Instance.new("UIListLayout")
        TabEntryLayout.FillDirection = Enum.FillDirection.Vertical
        TabEntryLayout.SortOrder = Enum.SortOrder.LayoutOrder
        TabEntryLayout.Padding = UDim.new(0, 0)
        TabEntryLayout.Parent = TabEntry

        local SubHolder = Instance.new("Frame")
        SubHolder.Name = "SubTabs"
        SubHolder.Size = UDim2.new(1, 0, 0, 0)
        SubHolder.BackgroundTransparency = 1
        SubHolder.BorderSizePixel = 0
        SubHolder.ClipsDescendants = true
        SubHolder.LayoutOrder = 1
        SubHolder.Parent = TabEntry

        local SubPad = Instance.new("UIPadding")
        SubPad.PaddingLeft = UDim.new(0, 16)
        SubPad.PaddingRight = UDim.new(0, 4)
        SubPad.PaddingTop = UDim.new(0, 2)
        SubPad.PaddingBottom = UDim.new(0, 4)
        SubPad.Parent = SubHolder

        local SubList = Instance.new("UIListLayout")
        SubList.Padding = UDim.new(0, 4)
        SubList.SortOrder = Enum.SortOrder.LayoutOrder
        SubList.Parent = SubHolder

        local subOpen = false
        local subHeightTween = nil
        local function subTargetHeight()
            return SubList.AbsoluteContentSize.Y + 6
        end
        local function setSubOpen(open, animate)
            if subOpen == open then
                if open and math.abs(SubHolder.Size.Y.Offset - subTargetHeight()) > 0.5 then
                    SubHolder.Size = UDim2.new(1, 0, 0, subTargetHeight())
                end
                return
            end
            subOpen = open
            if subHeightTween then pcall(function() subHeightTween:Cancel() end); subHeightTween = nil end
            local targetHeight = open and subTargetHeight() or 0
            if animate then
                local tw = TweenService:Create(SubHolder, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Size = UDim2.new(1, 0, 0, targetHeight)})
                subHeightTween = tw
                tw:Play()
                Lifecycle.Track(tw.Completed:Connect(function() if subHeightTween == tw then subHeightTween = nil end end))
            else
                SubHolder.Size = UDim2.new(1, 0, 0, targetHeight)
            end
        end

        Lifecycle.Track(SubList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            if subOpen then
                local h = subTargetHeight()
                if math.abs(SubHolder.Size.Y.Offset - h) > 0.5 then
                    SubHolder.Size = UDim2.new(1, 0, 0, h)
                end
            end
        end))

        local TabBtn = Instance.new("TextButton")
        TabBtn.Name = tostring(name)
        TabBtn.Size = UDim2.new(1, 0, 0, 30)
        TabBtn.LayoutOrder = 0
        TabBtn.BackgroundTransparency = 1
        TabBtn.BackgroundColor3 = CurrentTheme.Element
        TabBtn.Text = ""
        TabBtn.AutoButtonColor = false
        TabBtn.Parent = TabEntry
        Instance.new("UICorner", TabBtn).CornerRadius = UDim.new(0, 7)

        local tabIndicator = Instance.new("Frame")
        tabIndicator.AnchorPoint = Vector2.new(0, 0.5)
        tabIndicator.Position = UDim2.new(0, 0, 0.5, 0)
        tabIndicator.Size = UDim2.fromOffset(3, 0)
        tabIndicator.BackgroundColor3 = CurrentTheme.Accent
        tabIndicator.BorderSizePixel = 0
        tabIndicator.Parent = TabBtn
        Instance.new("UICorner", tabIndicator).CornerRadius = UDim.new(0, 2)

        local TabIcon
        if icon then
            TabIcon = Instance.new("ImageLabel")
            TabIcon.Name = "TabIcon"

            TabIcon.Size = UDim2.new(0, 28, 0, 28)
            TabIcon.Position = UDim2.new(0, 10, 0.5, -14)
            TabIcon.BackgroundTransparency = 1
            if tonumber(icon) then
                TabIcon.Image = "rbxassetid://" .. icon
            else
                TabIcon.Image = icon
            end
            TabIcon.Parent = TabBtn
            AddToRegistry(TabIcon, "ImageColor3", "Text")
            Instance.new("UICorner", TabIcon).CornerRadius = UDim.new(0, 8)
        end

        local TabText = Instance.new("TextLabel")
        TabText.Name = "TabTitle"
        TabText.Size = UDim2.new(1, -53, 1, 0)
        TabText.Position = UDim2.fromOffset(43, 0)
        TabText.BackgroundTransparency = 1
        TabText.Font = Enum.Font.GothamMedium
        TabText.Text = name
        TabText.TextColor3 = CurrentTheme.SubText
        TabText.TextTransparency = 0
        TabText.TextSize = 13
        TabText.TextXAlignment = Enum.TextXAlignment.Left
        TabText.TextTruncate = Enum.TextTruncate.AtEnd
        TabText.Parent = TabBtn
        AddToRegistry(TabText, "TextColor3", "Text")

        local state
        local tabHovered = false
        local tabTweens = {}
        local function paintTabEntry(active, animate)

            for _, oldTween in pairs(tabTweens) do
                pcall(function() oldTween:Cancel() end)
            end
            table.clear(tabTweens)

            local duration = animate and 0.16 or 0
            local hovering = tabHovered and not tabLocked
            local backgroundTransparency = hovering and 0 or (active and 0.55 or 1)
            local textColor = (active or hovering) and CurrentTheme.Text or CurrentTheme.SubText
            local targets = {
                {TabBtn, {BackgroundColor3 = CurrentTheme.Element, BackgroundTransparency = backgroundTransparency}},
                {TabText, {TextColor3 = textColor}},
                {tabIndicator, {BackgroundColor3 = CurrentTheme.Accent, Size = UDim2.fromOffset(3, active and 16 or 0)}}
            }
            for _, item in ipairs(targets) do
                local tw = TweenService:Create(item[1], TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), item[2])
                table.insert(tabTweens, tw)
                tw:Play()
            end
        end
        Lifecycle.Track(TabBtn.MouseEnter:Connect(function()
            if tabLocked then return end
            tabHovered = true
            paintTabEntry(state and state.isActive or false, true)
        end))
        Lifecycle.Track(TabBtn.MouseLeave:Connect(function()
            tabHovered = false
            if tabLocked then return end
            paintTabEntry(state and state.isActive or false, true)
        end))

        local tabLockFrame, tabLockLabel = nil, nil
        if tabLocked then
            tabLockFrame, tabLockLabel = createLockOverlay(TabBtn, tabLockedText)
            tabLockFrame.Visible = true
            tabLockFrame.ZIndex = 20
            if tabLockLabel then
                tabLockLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
            end
        end

        local Page = Instance.new("ScrollingFrame")
        Page.Size = UDim2.new(1, 0, 1, 0)
        Page.BackgroundTransparency = 1
        Page.ScrollBarThickness = 0
        Page.ScrollingEnabled = true

        if CardMode then
            if cardContext and cardContext.pageContainer then
                Page.Parent = cardContext.pageContainer
            else
                Page.Parent = TabContainer
            end
            Page.Visible = false
            Page.Position = UDim2.new(0, 0, 0, 60)
        else
            Page.Visible = false
            Page.Position = UDim2.new(0, 0, 0, 60)
            Page.Parent = PageContainer
        end
        Instance.new("UICorner", Page).CornerRadius = UDim.new(0, 16)
        Page.ClipsDescendants = true

        local PageContentLocal = Instance.new("Frame")
        PageContentLocal.Size = UDim2.new(1, 0, 0, 0)
        PageContentLocal.AutomaticSize = Enum.AutomaticSize.Y
        PageContentLocal.BackgroundTransparency = 1
        PageContentLocal.Parent = Page
        local PageListLocal = Instance.new("UIListLayout")
        PageListLocal.Padding = UDim.new(0, 8)
        PageListLocal.SortOrder = Enum.SortOrder.LayoutOrder
        PageListLocal.HorizontalAlignment = Enum.HorizontalAlignment.Left
        PageListLocal.Parent = PageContentLocal
        local function updatePageCanvasLocal()
            Page.CanvasSize = UDim2.new(0, 0, 0, PageListLocal.AbsoluteContentSize.Y + 10)
        end
        Lifecycle.Track(PageListLocal:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updatePageCanvasLocal))
        task.spawn(updatePageCanvasLocal)
        TrackContentScroll(Page)

        state = {isActive = false, btn = TabBtn, page = Page, textLabel = TabText, iconLabel = TabIcon, indicator = tabIndicator, locked = tabLocked, card = cardContext, paintStyle = paintTabEntry, entry = TabEntry, subTabs = {}, setSubOpen = setSubOpen}

        local subTabs = state.subTabs
        local activeSub = nil

        local function createSubPage()
            local subPage = Instance.new("ScrollingFrame")
            subPage.Name = "SubPage"
            subPage.Size = UDim2.new(1, 0, 1, 0)
            subPage.BackgroundTransparency = 1
            subPage.BorderSizePixel = 0
            subPage.ScrollBarThickness = 0
            subPage.ClipsDescendants = true
            subPage.Parent = Page
            subPage.Visible = false
            Instance.new("UICorner", subPage).CornerRadius = UDim.new(0, 16)

            local subContent = Instance.new("Frame")
            subContent.Size = UDim2.new(1, 0, 0, 0)
            subContent.AutomaticSize = Enum.AutomaticSize.Y
            subContent.BackgroundTransparency = 1
            subContent.Parent = subPage
            local subLayout = Instance.new("UIListLayout")
            subLayout.Padding = UDim.new(0, 8)
            subLayout.SortOrder = Enum.SortOrder.LayoutOrder
            subLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
            subLayout.Parent = subContent
            local function updateSubCanvas()
                subPage.CanvasSize = UDim2.new(0, 0, 0, subLayout.AbsoluteContentSize.Y + 10)
            end
            Lifecycle.Track(subLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateSubCanvas))
            task.spawn(updateSubCanvas)
            TrackContentScroll(subPage)
            return subPage, subContent
        end

        local function createSubTabButton(labelText, iconAsset, iconSize)

            local subBtn = Instance.new("TextButton")
            subBtn.Name = tostring(labelText)
            subBtn.Size = UDim2.new(1, 0, 0, 26)
            subBtn.BackgroundTransparency = 1
            subBtn.BackgroundColor3 = CurrentTheme.Element
            subBtn.Text = ""
            subBtn.AutoButtonColor = false
            subBtn.Parent = SubHolder
            Instance.new("UICorner", subBtn).CornerRadius = UDim.new(0, 7)

            local subIndicator = Instance.new("Frame")
            subIndicator.AnchorPoint = Vector2.new(0, 0.5)
            subIndicator.Position = UDim2.new(0, 0, 0.5, 0)
            subIndicator.Size = UDim2.fromOffset(3, 0)
            subIndicator.BackgroundColor3 = CurrentTheme.Accent
            subIndicator.BorderSizePixel = 0
            subIndicator.Parent = subBtn
            Instance.new("UICorner", subIndicator).CornerRadius = UDim.new(0, 2)

            local iconPx = tonumber(iconSize) or 24
            local subIcon, subText
            if iconAsset then
                subIcon = Instance.new("ImageLabel")
                subIcon.Name = "SubTabIcon"
                subIcon.Size = UDim2.fromOffset(iconPx, iconPx)
                subIcon.Position = UDim2.new(0, 10, 0.5, -math.floor(iconPx / 2))
                subIcon.BackgroundTransparency = 1
                subIcon.ScaleType = Enum.ScaleType.Stretch
                if type(iconAsset) == "number" then
                    subIcon.Image = "rbxassetid://" .. tostring(iconAsset)
                elseif tostring(iconAsset):match("^rbxassetid://") or tostring(iconAsset):match("^rbxasset://") or tostring(iconAsset):match("^http") then
                    subIcon.Image = tostring(iconAsset)
                else
                    subIcon.Image = "rbxassetid://" .. tostring(iconAsset)
                end
                subIcon.Parent = subBtn
                Instance.new("UICorner", subIcon).CornerRadius = UDim.new(0, 8)
                AddToRegistry(subIcon, "ImageColor3", "Text")
            end

            subText = Instance.new("TextLabel")
            subText.Name = "TabTitle"
            subText.Size = UDim2.new(1, -(iconPx + 25), 1, 0)
            subText.Position = UDim2.fromOffset(iconPx + 15, 0)
            subText.BackgroundTransparency = 1
            subText.Font = Enum.Font.GothamMedium
            subText.Text = labelText
            subText.TextColor3 = CurrentTheme.SubText
            subText.TextSize = 13
            subText.TextXAlignment = Enum.TextXAlignment.Left
            subText.TextTruncate = Enum.TextTruncate.AtEnd
            subText.Parent = subBtn
            AddToRegistry(subText, "TextColor3", "Text")

            local hovered = false
            local currentActive = false
            local subTweens = {}
            local function paintSub(active, animate)
                currentActive = active
                for _, oldTween in pairs(subTweens) do pcall(function() oldTween:Cancel() end) end
                table.clear(subTweens)
                local duration = animate and 0.16 or 0
                local hovering = hovered and (active ~= true)
                local backgroundTransparency = hovering and 0 or (active and 0.55 or 1)
                local textColor = (active or hovering) and CurrentTheme.Text or CurrentTheme.SubText
                local targets = {
                    {subBtn, {BackgroundColor3 = CurrentTheme.Element, BackgroundTransparency = backgroundTransparency}},
                    {subText, {TextColor3 = textColor}},
                    {subIndicator, {BackgroundColor3 = CurrentTheme.Accent, Size = UDim2.fromOffset(3, active and 16 or 0)}}
                }
                for _, item in ipairs(targets) do
                    local tw = TweenService:Create(item[1], TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), item[2])
                    table.insert(subTweens, tw)
                    tw:Play()
                end
            end
            Lifecycle.Track(subBtn.MouseEnter:Connect(function() hovered = true; paintSub(currentActive, true) end))
            Lifecycle.Track(subBtn.MouseLeave:Connect(function() hovered = false; paintSub(currentActive, true) end))

            table.insert(ThemeListeners, function() paintSub(currentActive, false) end)
            return subBtn, paintSub, subText
        end

        local function openSubTab(subState)
            if subState.locked then return end
            if activeSub == subState then return end
            if activeSub then
                activeSub.isActive = false
                activeSub.page.Visible = false
                activeSub.paint(false, true)
            end
            activeSub = subState
            subState.isActive = true

            PageContentLocal.Visible = false
            subState.page.Visible = true
            subState.page.Position = UDim2.new(0, 0, 0, 60)
            Tween(subState.page, {Position = UDim2.new(0, 0, 0, 0)}, 0.5)
            subState.paint(true, true)
        end

        local function restoreParentContent()
            if activeSub then
                activeSub.isActive = false
                activeSub.page.Visible = false
                activeSub.paint(false, true)
                activeSub = nil
            end
            PageContentLocal.Visible = true
        end

        local function openTab()
            if tabLocked then return end
            if Window._activeTab == state and not CardMode then return end
            for _, s in ipairs(Window._tabs) do
                s.isActive = false
                if s.setSubOpen then s.setSubOpen(false, true) end
                if s.paintStyle then
                    s.paintStyle(false, true)
                else
                    s.btn.BackgroundColor3 = CurrentTheme.Element
                    s.btn.BackgroundTransparency = 1
                end
            end
            state.isActive = true
            paintTabEntry(true, true)

            if CardMode then
                local targetCard = state.card
                if targetCard and targetCard.pageContainer then
                    local switchingCard = (Window._activeCard ~= targetCard)
                    Window._activeCard = targetCard

                    if targetCard.activeCardTab and targetCard.activeCardTab.page then
                        targetCard.activeCardTab.page.Visible = false
                    end

                    targetCard.activeCardTab = state
                    Page.Visible = true
                    Page.Position = UDim2.new(0, 0, 0, 60)
                    Tween(Page, {Position = UDim2.new(0, 0, 0, 0)}, 0.5)

                    if switchingCard then
                        if PageService then
                            pcall(function() PageService:JumpTo(targetCard.pageContainer) end)
                        end
                        if Window._refreshCardTabsVisibility then
                            Window._refreshCardTabsVisibility(targetCard)
                        end
                    end
                else
                    if PageService then
                        pcall(function() PageService:JumpTo(Page) end)
                    end
                end
                if Window._setHomeLayout then
                    Window._setHomeLayout(false)
                end
            else
                if Window._activeTab then Window._activeTab.page.Visible = false end
                Page.Visible = true
                Tween(Page, {Position = UDim2.new(0, 0, 0, 0)}, 0.5)
            end

            if #subTabs > 0 then
                setSubOpen(true, true)
                if activeSub then
                    PageContentLocal.Visible = false
                    activeSub.page.Visible = true
                    activeSub.paint(true, true)
                else
                    local firstOpenable = nil
                    for _, sub in ipairs(subTabs) do
                        if not sub.locked then firstOpenable = sub; break end
                    end
                    if firstOpenable then
                        openSubTab(firstOpenable)
                    else
                        restoreParentContent()
                    end
                end
            else
                setSubOpen(false, true)
                restoreParentContent()
            end
            Window._activeTab = state
        end

        Lifecycle.Track(TabBtn.MouseButton1Click:Connect(openTab))
        state.openTab = openTab

        if not Window._activeTab and not tabLocked and not CardMode then
            openTab()
        end

        table.insert(Window._tabs, state)
        if CardMode and cardContext then
            if not table.find(cardContext.cardTabs, state) then
                table.insert(cardContext.cardTabs, state)
            end
            if not cardContext.activeCardTab then
                cardContext.activeCardTab = state
            end
        end
        if name == "Config" then TabEntry.LayoutOrder = 99998 end
        if name == "Settings" then TabEntry.LayoutOrder = 99999 end
        table.insert(ThemeListeners, function()
            for _, s in ipairs(Window._tabs) do
                if s.paintStyle then
                    s.paintStyle(s.isActive, false)
                else
                    s.btn.BackgroundColor3 = CurrentTheme.Element
                    s.btn.BackgroundTransparency = s.isActive and 0 or 1
                    if s.indicator then s.indicator.BackgroundColor3 = CurrentTheme.Accent end
                    if s.textLabel then
                        s.textLabel.TextColor3 = (s.isActive or false) and CurrentTheme.Text or CurrentTheme.SubText
                    end
                end
            end
        end)

        local tabBuilder = createSectionBuilder(PageContentLocal, PageContentLocal, 330, 1, Window)

        tabBuilder.SubTab = function(_, subCfg)
            if type(subCfg) == "string" then subCfg = { Name = subCfg } end
            subCfg = subCfg or {}
            local subName = subCfg.Name or subCfg.Text or "SubTab"
            local subPage, subContent = createSubPage()
            local subBtn, subPaint, subLabel = createSubTabButton(subName, subCfg.Icon or subCfg.Logo, subCfg.IconSize)
            local subState = {
                name = subName, btn = subBtn, page = subPage, paint = subPaint,
                textLabel = subLabel, isActive = false,
                locked = subCfg.Locked == true, card = state.card,
            }
            if subState.locked then
                local ok, frame = pcall(createLockOverlay, subBtn, subCfg.TextLocked or subCfg.LockMessage or "已锁定")
                if ok and frame then
                    frame.Visible = true
                    frame.ZIndex = 20
                    subState.lockFrame = frame
                end
            end
            Lifecycle.Track(subBtn.MouseButton1Click:Connect(function()
                if subState.locked then return end
                if Window._activeTab ~= state and not CardMode then openTab() end
                openSubTab(subState)
            end))
            table.insert(state.subTabs, subState)
            if subOpen then
                SubHolder.Size = UDim2.new(1, 0, 0, subTargetHeight())
            elseif state.isActive and not CardMode then
                setSubOpen(true, true)
            end
            if state.isActive and not activeSub and not subState.locked then
                openSubTab(subState)
            end
            local subBuilder = createSectionBuilder(subContent, subContent, 330, 1, Window)
            subBuilder.State = subState
            return subBuilder
        end

        tabBuilder.State = state

        if tabCfg then
            for _, subCfg in ipairs(tabCfg.SubTabs or tabCfg.Children or {}) do
                tabBuilder:SubTab(subCfg)
            end
        end

        return tabBuilder
    end

    function Window:CreateHomeTab(Config)
        Config = Config or {}
        local title  = Config.Title or Config.Name or "仪表盘"
        local icon   = Config.Icon or Config.Logo or "rbxassetid://9904843409"
        local qqLink = tostring(Config.QQGroup or "https://qm.qq.com/q/GDgGTuT66I")

        local function _CheckObsidianCompat()
            local missing = {}
            local function Need(name, ok)
                if not ok then table.insert(missing, name) end
            end

            Need("cloneref",          (cloneref or clonereference))
            Need("getgenv",           getgenv)
            Need("gethui",            gethui)
            Need("protectgui",        (syn and syn.protect_gui) or protectgui)
            Need("getcustomasset",    getcustomasset)
            Need("writefile",         writefile)
            Need("readfile",          readfile)
            Need("isfile",            isfile)
            Need("isfolder",          isfolder)
            Need("makefolder",        makefolder)
            Need("listfiles",         listfiles)
            Need("delfile",           delfile)
            Need("setclipboard",      setclipboard or toclipboard or set_clipboard or (syn and syn.write_clipboard))
            Need("request",           (syn and syn.request) or http_request or request)
            Need("sethiddenproperty", sethiddenproperty)
            Need("setscriptable",     setscriptable)

            return (#missing == 0), missing
        end

        local _ObsidianOK, _ObsidianMissing = _CheckObsidianCompat()

        local DevList = Config.Developers or Config.Devs or {
            { "CherryCalcor", "Main Developer | UI Designer | The ideologist", Icon = "空气", {
                Introd1 = { Name = "QQ",     Value = "@cherrycalcor", Icon = "空气" },
                Introd2 = { Name = "快手",   Value = "-",             Icon = "空气" },
                Introd3 = { Name = "Roblox", Value = "CherryCalcor",  Icon = "空气" },
                Note = "Lead Developer.", Creation = "By himself.",
            } },
            { "HiveMango", "Deputy Chief Developer | UI Designer | Functions Developer" },
            { "Adevihia", "Junior Developer | Functions Developer" },
            { "Kirzzzza", "Function Developer", Icon = "空气", {
                Introd1 = { Name = "QQ",     Value = "@den02110",  Icon = "空气" },
                Introd2 = { Name = "快手",   Value = "-",          Icon = "空气" },
                Introd3 = { Name = "Roblox", Value = "@Kirzzzza",  Icon = "空气" },
                Note = "<b>Helped:</b> ESP and Combat feature developer.", Creation = "Ai, Claude-Opus 5.5",
            } },
            { "GrenkiWaves", "Tester" },
        }
        local segCfg    = type(Config.Segments) == "table" and Config.Segments or {}

        local prevPending = Window._pendingCardContext
        local targetCard
        if Config.Card == false then
            targetCard = nil
        else
            targetCard = Config.Card or prevPending
            if not targetCard and CardMode then targetCard = Window._lastCard end
        end
        if targetCard then Window._pendingCardContext = targetCard end
        local TabBuilder = Window:Tab(title, icon)
        Window._pendingCardContext = prevPending

        local tabState = Window._tabs[#Window._tabs]
        if not tabState then return TabBuilder end
        local Page = tabState.page
        local PageContent = Page:FindFirstChildWhichIsA("Frame")
        if not PageContent then return TabBuilder end

        local Player       = LocalPlayer
        local ExecutorName = "Unknown"
        local Region       = "未知"
        local TimeFunction = RunService:IsRunning() and time or os.clock
        local StartedAt    = TimeFunction()

        pcall(function()
            if identifyexecutor then
                local ok, name = pcall(identifyexecutor)
                if ok and name then ExecutorName = tostring(name) end
            end
        end)
        pcall(function()
            Region = game:GetService("LocalizationService"):GetCountryRegionForPlayerAsync(Player)
        end)

        local function Elapsed()
            local e = math.max(0, TimeFunction() - StartedAt)
            if e < 60 then return math.floor(e) .. " 秒" end
            if e < 3600 then return math.floor(e / 60) .. " 分" end
            return math.floor(e / 3600) .. " 小时"
        end

        local function Panel(parent, size, pos)
            local p = Instance.new("Frame")
            p.BackgroundColor3 = CurrentTheme.Top
            p.BackgroundTransparency = 0.25
            p.BorderSizePixel = 0
            p.ClipsDescendants = true
            p.Size = size
            p.Position = pos or UDim2.fromOffset(0, 0)
            p.Parent = parent
            Instance.new("UICorner", p).CornerRadius = UDim.new(0, 8)
            local s = Instance.new("UIStroke")
            s.Color = CurrentTheme.Stroke
            s.Transparency = 0.68
            s.Parent = p
            table.insert(ThemeListeners, function()
                p.BackgroundColor3 = CurrentTheme.Top
                s.Color = CurrentTheme.Stroke
            end)
            return p
        end

        local function MakeText(parent, txt, sz, bold, transp)
            local l = Instance.new("TextLabel")
            l.BackgroundTransparency = 1
            l.BorderSizePixel = 0
            l.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
            l.Text = tostring(txt or "")
            l.TextColor3 = CurrentTheme.Text
            l.TextSize = sz or 12
            l.TextTransparency = transp or 0
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextYAlignment = Enum.TextYAlignment.Center
            l.TextTruncate = Enum.TextTruncate.AtEnd
            l.Parent = parent
            AddToRegistry(l, "TextColor3", "Text")
            return l
        end

        local function MakeIcon(parent, src, sz, color)
            local i = Instance.new("ImageLabel")
            i.BackgroundTransparency = 1
            i.BorderSizePixel = 0
            i.Size = UDim2.fromOffset(sz or 16, sz or 16)
            i.ScaleType = Enum.ScaleType.Fit
            i.ImageColor3 = color or CurrentTheme.Text
            if type(src) == "number" then
                i.Image = "rbxassetid://" .. src
            elseif type(src) == "string" and src ~= "" then
                if tonumber(src) then
                    i.Image = "rbxassetid://" .. src
                elseif src:match("^rbxasset") or src:match("^http") then
                    i.Image = src
                else
                    i.Image = "rbxassetid://" .. src
                end
            end
            i.Parent = parent
            table.insert(ThemeListeners, function()
                i.ImageColor3 = CurrentTheme.Text
            end)
            return i
        end

        local function FitTextToWidth(Label, BaseSize, MinSize, Wrapped)
            BaseSize = BaseSize or Label.TextSize
            MinSize = MinSize or 8
            Label.TextSize = BaseSize
            defer(function()
                if not Label or not Label.Parent then return end
                local W = math.max(1, Label.AbsoluteSize.X)
                local H = math.max(1, Label.AbsoluteSize.Y)
                local sz = BaseSize
                while sz > MinSize do
                    local b = TextService:GetTextSize(Label.Text, sz, Label.Font,
                        Wrapped and Vector2.new(W, math.huge) or Vector2.new(math.huge, H))
                    if b.X <= W and (not Wrapped or b.Y <= H) then break end
                    sz = sz - 1
                end
                Label.TextSize = sz
            end)
        end

        local HomeFonts = {}
        do
            local function tryLoad(relPath, weight, style)
                if type(getcustomasset) ~= "function" then return nil end
                if type(isfile) == "function" then
                    local ok, exists = pcall(isfile, relPath)
                    if not ok or not exists then return nil end
                end
                local ok, asset = pcall(getcustomasset, relPath)
                if not ok or not asset or asset == "" then return nil end
                local ok2, font = pcall(Font.new, asset, weight or Enum.FontWeight.Regular, style or Enum.FontStyle.Normal)
                return ok2 and font or nil
            end

            HomeFonts.eyebrow = tryLoad("BasedHub/fonts/Archivo-ExpandedBold.ttf",
                Enum.FontWeight.Bold, Enum.FontStyle.Normal)
            HomeFonts.title = tryLoad("BasedHub/fonts/InstrumentSerif-Italic.ttf",
                Enum.FontWeight.Regular, Enum.FontStyle.Italic)
            HomeFonts.body = tryLoad("BasedHub/fonts/Inter-Regular.ttf",
                Enum.FontWeight.Regular, Enum.FontStyle.Normal)

            if not HomeFonts.eyebrow then HomeFonts.eyebrow = Font.fromEnum(Enum.Font.GothamBold) end
            if not HomeFonts.title then
                local ok, f = pcall(function()
                    return Font.fromName("Merriweather", Enum.FontWeight.Regular, Enum.FontStyle.Italic)
                end)
                HomeFonts.title = ok and f or Font.fromEnum(Enum.Font.GothamBold)
            end
            if not HomeFonts.body then HomeFonts.body = Font.fromEnum(Enum.Font.Gotham) end
        end

        local Root = Instance.new("Frame")
        Root.Name = "HomeDashboard"
        Root.Size = UDim2.new(1, -8, 0, 0)
        Root.AutomaticSize = Enum.AutomaticSize.Y
        Root.BackgroundTransparency = 1
        Root.BorderSizePixel = 0
        Root.Parent = PageContent
        local RL = Instance.new("UIListLayout")
        RL.Padding = UDim.new(0, 8)
        RL.SortOrder = Enum.SortOrder.LayoutOrder
        RL.Parent = Root

        local Profile = Panel(Root, UDim2.new(1, 0, 0, 170))
        Profile.LayoutOrder = 1
        Profile.ClipsDescendants = true

        local Banner = Instance.new("ImageLabel")
        Banner.Name = "Still"
        Banner.BackgroundTransparency = 1
        Banner.BorderSizePixel = 0
        Banner.Image = ""
        Banner.ScaleType = Enum.ScaleType.Crop
        local BannerCanvasW = tonumber(Config.BannerCanvasWidth) or 27
        local BannerCanvasH = tonumber(Config.BannerCanvasHeight) or 29
        local BannerH = tonumber(Config.BannerHeight) or 130
        local BannerW = math.floor(BannerH * BannerCanvasW / BannerCanvasH + 0.5)
        Banner.Size = UDim2.fromOffset(BannerW, BannerH)
        Banner.Position = UDim2.fromScale(1, 0.5)
        Banner.AnchorPoint = Vector2.new(1, 0.5)
        pcall(function() Banner.ResampleMode = Enum.ResampleMode.Pixelated end)
        Banner.ImageTransparency = 0.25
        Banner.Parent = Profile
        Instance.new("UICorner", Banner).CornerRadius = UDim.new(0, 8)

        local BannerFade = Instance.new("UIGradient")
        BannerFade.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.55, 0.35),
            NumberSequenceKeypoint.new(1, 0.1),
        })
        BannerFade.Parent = Banner

        local BannerFrames = type(Config.BannerFrames) == "table" and Config.BannerFrames or {}
        if #BannerFrames == 0 then
            BannerFrames = {
                "118606506755173",
                "79274440207530",
            }
        end
        local BannerFrameTime = tonumber(Config.BannerFrameTime) or 0.15
        task.spawn(function()
            local Frames = {}
            for _, src in ipairs(BannerFrames) do
                if type(src) == "string" and src ~= "" then
                    local ok, asset = pcall(function() return MediaManager:Image(src) end)
                    if ok and asset and asset ~= "" then
                        table.insert(Frames, asset)
                    end
                end
            end
            if #Frames == 0 then return end
            Banner.Image = Frames[1]
            if #Frames == 1 then return end
            local index, acc = 1, 0
            local conn
            conn = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
                if not Banner.Parent then
                    conn:Disconnect()
                    return
                end
                if not Page.Visible then return end
                acc = acc + dt
                if acc < BannerFrameTime then return end
                acc = 0
                index = index % #Frames + 1
                Banner.Image = Frames[index]
            end))
        end)

        local HeroText = Instance.new("Frame")
        HeroText.Name = "Text"
        HeroText.BackgroundTransparency = 1
        HeroText.Size = UDim2.new(0.66, 0, 1, -40)
        HeroText.Parent = Profile
        local TP = Instance.new("UIPadding")
        TP.PaddingTop    = UDim.new(0, 14)
        TP.PaddingRight  = UDim.new(0, 0)
        TP.PaddingBottom = UDim.new(0, 14)
        TP.PaddingLeft   = UDim.new(0, 24)
        TP.Parent = HeroText
        local TL = Instance.new("UIListLayout")
        TL.SortOrder = Enum.SortOrder.LayoutOrder
        TL.VerticalAlignment = Enum.VerticalAlignment.Bottom
        TL.Padding = UDim.new(0, 6)
        TL.Parent = HeroText

        local Eyebrow = Instance.new("Frame")
        Eyebrow.Name = "Eyebrow"
        Eyebrow.BackgroundTransparency = 1
        Eyebrow.Size = UDim2.new(1, 0, 0, 26)
        Eyebrow.LayoutOrder = 1
        Eyebrow.Parent = HeroText
        Eyebrow.ClipsDescendants = false
        local EP = Instance.new("UIPadding")
        EP.PaddingTop = UDim.new(0, 16)
        EP.PaddingBottom = UDim.new(0, 0)
        EP.Parent = Eyebrow
        local EL = Instance.new("UIListLayout")
        EL.FillDirection = Enum.FillDirection.Horizontal
        EL.VerticalAlignment = Enum.VerticalAlignment.Center
        EL.Padding = UDim.new(0, 10)
        EL.SortOrder = Enum.SortOrder.LayoutOrder
        EL.Parent = Eyebrow

        local Pip = Instance.new("Frame")
        Pip.Name = "Pip"
        Pip.Size = UDim2.fromOffset(11, 11)
        Pip.BorderSizePixel = 0
        Pip.LayoutOrder = 1
        Pip.BackgroundColor3 = CurrentTheme.Accent
        Pip.Parent = Eyebrow
        Instance.new("UICorner", Pip).CornerRadius = UDim.new(1, 0)
        table.insert(ThemeListeners, function()
            Pip.BackgroundColor3 = CurrentTheme.Accent
        end)

        local PipRing = Instance.new("Frame")
        PipRing.Name = "Ring"
        PipRing.AnchorPoint = Vector2.new(0.5, 0.5)
        PipRing.Position = UDim2.fromScale(0.5, 0.5)
        PipRing.Size = UDim2.fromScale(1, 1)
        PipRing.BackgroundColor3 = CurrentTheme.Accent
        PipRing.BackgroundTransparency = 0.5
        PipRing.BorderSizePixel = 0
        PipRing.Parent = Pip
        Instance.new("UICorner", PipRing).CornerRadius = UDim.new(1, 0)
        table.insert(ThemeListeners, function()
            PipRing.BackgroundColor3 = CurrentTheme.Accent
        end)

        local pipPhase, pipConn = 0, nil
        pipConn = Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
            if not (Pip.Parent and PipRing.Parent) then
                if pipConn then pipConn:Disconnect(); pipConn = nil end
                return
            end
            pipPhase = (pipPhase + dt / 1.8) % 1
            local p = 1 - (1 - pipPhase) ^ 3
            PipRing.Size = UDim2.fromScale(1 + p * 2.4, 1 + p * 2.4)
            PipRing.BackgroundTransparency = 0.5 + 0.5 * p
        end))

        local EyebrowText = Instance.new("TextLabel")
        EyebrowText.Name = "EyebrowText"
        EyebrowText.BackgroundTransparency = 1
        EyebrowText.BorderSizePixel = 0
        EyebrowText.FontFace = HomeFonts.eyebrow
        EyebrowText.TextSize = 15
        EyebrowText.Text = "Killing Spree"
        EyebrowText.TextColor3 = CurrentTheme.Accent
        EyebrowText.TextXAlignment = Enum.TextXAlignment.Left
        EyebrowText.TextYAlignment = Enum.TextYAlignment.Center
        EyebrowText.Size = UDim2.new(0, 0, 0, 19)
        EyebrowText.AutomaticSize = Enum.AutomaticSize.X
        EyebrowText.LayoutOrder = 2
        EyebrowText.Parent = Eyebrow
        AddToRegistry(EyebrowText, "TextColor3", "Accent")

        local HeroTitle = Instance.new("TextLabel")
        HeroTitle.Name = "HeroTitle"
        HeroTitle.BackgroundTransparency = 1
        HeroTitle.BorderSizePixel = 0
        HeroTitle.FontFace = HomeFonts.title
        HeroTitle.TextSize = 46
        HeroTitle.Text = "exe Team"
        HeroTitle.TextColor3 = CurrentTheme.Text
        HeroTitle.TextXAlignment = Enum.TextXAlignment.Left
        HeroTitle.TextYAlignment = Enum.TextYAlignment.Center
        HeroTitle.TextTruncate = Enum.TextTruncate.AtEnd
        HeroTitle.Size = UDim2.new(1, 0, 0, 0)
        HeroTitle.AutomaticSize = Enum.AutomaticSize.Y
        HeroTitle.LayoutOrder = 2
        HeroTitle.Parent = HeroText
        AddToRegistry(HeroTitle, "TextColor3", "Text")
        TextGradient:Add(HeroTitle)

        local HeroSub = Instance.new("TextLabel")
        HeroSub.Name = "HeroSub"
        HeroSub.BackgroundTransparency = 1
        HeroSub.BorderSizePixel = 0
        HeroSub.FontFace = HomeFonts.body
        HeroSub.TextSize = 13
        HeroSub.Text = "没有一辈子的好人。你本应该讨厌他们，就算代价是封号也要继续前进这就是恶魔的代价"
        HeroSub.TextColor3 = CurrentTheme.Text
        HeroSub.TextTransparency = 0.25
        HeroSub.TextXAlignment = Enum.TextXAlignment.Left
        HeroSub.TextYAlignment = Enum.TextYAlignment.Center
        HeroSub.TextWrapped = true
        HeroSub.Size = UDim2.new(1, 0, 0, 0)
        HeroSub.AutomaticSize = Enum.AutomaticSize.Y
        HeroSub.LayoutOrder = 3
        HeroSub.Parent = HeroText
        AddToRegistry(HeroSub, "TextColor3", "SubText")
        TextGradient:Skip(HeroSub)

        local SegBox = Instance.new("Frame")
        SegBox.Name = "SegBar"
        SegBox.AnchorPoint = Vector2.new(0, 1)
        SegBox.Position = UDim2.new(0, 12, 1, -4)
        SegBox.Size = UDim2.new(1, -24, 0, 34)
        SegBox.BackgroundTransparency = 1
        SegBox.BorderSizePixel = 0
        SegBox.Parent = Profile
        local SL = Instance.new("UIListLayout")
        SL.FillDirection = Enum.FillDirection.Horizontal
        SL.HorizontalAlignment = Enum.HorizontalAlignment.Left
        SL.VerticalAlignment = Enum.VerticalAlignment.Center
        SL.SortOrder = Enum.SortOrder.LayoutOrder
        SL.Padding = UDim.new(0, 8)
        SL.Parent = SegBox

        local CH = Instance.new("Frame")
        CH.BackgroundTransparency = 1
        CH.BorderSizePixel = 0
        CH.Size = UDim2.new(1, 0, 0, 0)
        CH.AutomaticSize = Enum.AutomaticSize.Y
        CH.LayoutOrder = 2
        CH.Parent = Root

        local function NewPage(parent)
            local f = Instance.new("Frame")
            f.BackgroundTransparency = 1
            f.BorderSizePixel = 0
            f.Size = UDim2.new(1, 0, 0, 0)
            f.AutomaticSize = Enum.AutomaticSize.Y
            f.Visible = false
            f.Parent = parent
            local l = Instance.new("UIListLayout")
            l.Padding = UDim.new(0, 8)
            l.SortOrder = Enum.SortOrder.LayoutOrder
            l.Parent = f
            return f, l
        end

        local DetailsPage = NewPage(CH)
        local ScriptPage  = NewPage(CH)
        local OtherPage   = NewPage(CH)

        local segButtons = {}
        local function MakeSegment(segName, text, ic)
            local lblW = math.max(48,
                TextService:GetTextSize(tostring(text), 12, Enum.Font.GothamBold,
                    Vector2.new(math.huge, math.huge)).X)
            local btnW = lblW + 40
            local bt = Panel(SegBox, UDim2.fromOffset(btnW, 34))
            bt.BackgroundTransparency = 0.55

            local lbl = MakeText(bt, text, 12, true, 0.25)
            lbl.Position = UDim2.new(0, 0, 0, 0)
            lbl.Size = UDim2.new(1, 0, 1, 0)
            lbl.TextXAlignment = Enum.TextXAlignment.Center

            segButtons[segName] = { Root = bt, Label = lbl }

            local hit = Instance.new("TextButton")
            hit.Size = UDim2.fromScale(1, 1)
            hit.BackgroundTransparency = 1
            hit.Text = ""
            hit.AutoButtonColor = false
            hit.Parent = bt

            Lifecycle.Track(hit.MouseButton1Click:Connect(function()
                DetailsPage.Visible = (segName == "Details")
                ScriptPage.Visible  = (segName == "Script")
                OtherPage.Visible   = (segName == "Other")
                for n, s in pairs(segButtons) do
                    local active = (n == segName)
                    Tween(s.Root, {BackgroundTransparency = active and 0.08 or 0.55}, 0.2)
                    if s.Icon then
                        s.Icon.ImageColor3 = active and CurrentTheme.Accent or CurrentTheme.Text
                    end
                    s.Label.TextColor3  = active and CurrentTheme.Accent or CurrentTheme.Text
                    s.Label.TextTransparency = active and 0 or 0.25
                end
            end))
        end

        local segSpec = {
            Details = segCfg.Details or segCfg[1] or {},
            Script  = segCfg.Script  or segCfg[2] or {},
            Other   = segCfg.Other   or segCfg[3] or {},
        }
        local showDetails = segSpec.Details.Show ~= false and Config.ShowDetailsSegment ~= false
        local showScript  = segSpec.Script.Show  ~= false and Config.ShowScriptSegment  ~= false
        local otherGiven  = segCfg.Other ~= nil or segCfg[3] ~= nil or Config.ShowOtherSegment == true
        local showOther   = otherGiven and segSpec.Other.Show ~= false

        if showDetails then
            MakeSegment("Details",
                segSpec.Details.Text or segSpec.Details.Name or Config.DetailsText or "详情信息",
                segSpec.Details.Icon or Config.DetailsIcon or 9904843409)
        end
        if showScript then
            MakeSegment("Script",
                segSpec.Script.Text or segSpec.Script.Name or Config.ScriptText or "开发者",
                segSpec.Script.Icon or Config.ScriptIcon or 9904743710)
        end
        if showOther then
            MakeSegment("Other",
                segSpec.Other.Text or segSpec.Other.Name or Config.OtherText or "其他更新",
                segSpec.Other.Icon or Config.OtherIcon or 9904843410)
        end

        local fpsAccum, fpsFrames, currentFps = 0, 0, 60
        Lifecycle.Track(RunService.RenderStepped:Connect(function(dt)
            fpsAccum = fpsAccum + dt
            fpsFrames = fpsFrames + 1
            if fpsAccum >= 0.5 then
                currentFps = math.floor(fpsFrames / fpsAccum + 0.5)
                fpsAccum, fpsFrames = 0, 0
            end
        end))

        local StatsService = game:GetService("Stats")

        local function getPing()
            local ok, value = pcall(function()
                return StatsService.Network.ServerStatsItem["Data Ping"]:GetValue()
            end)
            if ok and type(value) == "number" and value > 0 then
                return math.floor(value + 0.5)
            end
            local ok2, seconds = pcall(function() return Player:GetNetworkPing() end)
            if ok2 and type(seconds) == "number" and seconds > 0 then
                return math.floor(seconds * 1000 + 0.5)
            end
            return 0
        end

        local StatsRow = Instance.new("Frame")
        StatsRow.Name = "Stats"
        StatsRow.Size = UDim2.new(1, 0, 0, 112)
        StatsRow.BackgroundTransparency = 1
        StatsRow.BorderSizePixel = 0
        StatsRow.LayoutOrder = 1
        StatsRow.Parent = DetailsPage
        local StatsLayout = Instance.new("UIListLayout")
        StatsLayout.FillDirection = Enum.FillDirection.Horizontal
        StatsLayout.SortOrder = Enum.SortOrder.LayoutOrder
        StatsLayout.Padding = UDim.new(0, 8)
        StatsLayout.Parent = StatsRow

        StatsGraph.Build(StatsRow, "帧率", 1, "FPS", 60)
        StatsGraph.Build(StatsRow, "延迟", 2, "Ping", 120)
        StatsGraph.Build(StatsRow, "玩家", 3, "Players", 8)

        Lifecycle.Track(DetailsPage:GetPropertyChangedSignal("Visible"):Connect(function()
            if DetailsPage.Visible then StatsGraph.Intro() end
        end))

        local PlaytimeCard = Panel(DetailsPage, UDim2.new(1, 0, 0, 44))
        PlaytimeCard.Name = "PlaytimeCard"
        PlaytimeCard.LayoutOrder = 2
        PlaytimeCard.BackgroundTransparency = 0.3

        local PlaytimeIcon = MakeIcon(PlaytimeCard, 6761866149, 14, CurrentTheme.SubText or CurrentTheme.Text)
        PlaytimeIcon.Position = UDim2.fromOffset(12, 8)
        PlaytimeIcon.ImageTransparency = 0.3

        local PlaytimeTitle = Instance.new("TextLabel")
        PlaytimeTitle.BackgroundTransparency = 1
        PlaytimeTitle.BorderSizePixel = 0
        PlaytimeTitle.Font = Enum.Font.GothamBold
        PlaytimeTitle.TextSize = 11
        PlaytimeTitle.Text = "总游玩时长"
        PlaytimeTitle.TextTransparency = 0.35
        PlaytimeTitle.TextXAlignment = Enum.TextXAlignment.Left
        PlaytimeTitle.TextYAlignment = Enum.TextYAlignment.Center
        PlaytimeTitle.Position = UDim2.fromOffset(32, 6)
        PlaytimeTitle.Size = UDim2.new(0.5, 0, 0, 14)
        PlaytimeTitle.Parent = PlaytimeCard
        AddToRegistry(PlaytimeTitle, "TextColor3", "SubText")
        TextGradient:Skip(PlaytimeTitle)

        local PlaytimeValue = Instance.new("TextLabel")
        PlaytimeValue.BackgroundTransparency = 1
        PlaytimeValue.BorderSizePixel = 0
        PlaytimeValue.Font = Enum.Font.GothamBold
        PlaytimeValue.TextSize = 15
        PlaytimeValue.Text = Playtime.Format(Playtime.Seconds)
        PlaytimeValue.TextXAlignment = Enum.TextXAlignment.Right
        PlaytimeValue.TextYAlignment = Enum.TextYAlignment.Center
        PlaytimeValue.TextTruncate = Enum.TextTruncate.AtEnd
        PlaytimeValue.AnchorPoint = Vector2.new(1, 0)
        PlaytimeValue.Position = UDim2.new(1, -12, 0, 4)
        PlaytimeValue.Size = UDim2.fromOffset(170, 17)
        PlaytimeValue.Parent = PlaytimeCard
        AddToRegistry(PlaytimeValue, "TextColor3", "Text")
        TextGradient:Skip(PlaytimeValue)

        local PlaytimeHint = Instance.new("TextLabel")
        PlaytimeHint.BackgroundTransparency = 1
        PlaytimeHint.BorderSizePixel = 0
        PlaytimeHint.Font = Enum.Font.GothamMedium
        PlaytimeHint.TextSize = 9
        PlaytimeHint.Text = "10小时成就 · 0.0%"
        PlaytimeHint.TextTransparency = 0.55
        PlaytimeHint.TextXAlignment = Enum.TextXAlignment.Right
        PlaytimeHint.TextYAlignment = Enum.TextYAlignment.Center
        PlaytimeHint.AnchorPoint = Vector2.new(1, 0)
        PlaytimeHint.Position = UDim2.new(1, -12, 21, 0)
        PlaytimeHint.Size = UDim2.fromOffset(120, 10)
        PlaytimeHint.Parent = PlaytimeCard
        AddToRegistry(PlaytimeHint, "TextColor3", "SubText")
        TextGradient:Skip(PlaytimeHint)

        local PlaytimeTrack = Instance.new("Frame")
        PlaytimeTrack.BorderSizePixel = 0
        PlaytimeTrack.BackgroundTransparency = 0.88
        PlaytimeTrack.Position = UDim2.fromOffset(12, 34)
        PlaytimeTrack.Size = UDim2.new(1, -24, 0, 7)
        PlaytimeTrack.Parent = PlaytimeCard
        AddToRegistry(PlaytimeTrack, "BackgroundColor3", "Text")
        Instance.new("UICorner", PlaytimeTrack).CornerRadius = UDim.new(1, 0)

        local PlaytimeBar = Instance.new("Frame")
        PlaytimeBar.BorderSizePixel = 0
        PlaytimeBar.BackgroundColor3 = CurrentTheme.Accent
        PlaytimeBar.Size = UDim2.new(clamp(Playtime.Seconds / 36000, 0, 1), 0, 1, 0)
        PlaytimeBar.Parent = PlaytimeTrack
        AddToRegistry(PlaytimeBar, "BackgroundColor3", "Accent")
        Instance.new("UICorner", PlaytimeBar).CornerRadius = UDim.new(1, 0)

        Playtime.Bind(PlaytimeValue, PlaytimeBar, PlaytimeHint)

        local lastPush = os.clock()
        Lifecycle.Track(RunService.Heartbeat:Connect(function()
            local nowT = os.clock()
            if nowT - lastPush < 1 then return end
            lastPush = nowT
            local ping = getPing()
            local plrs = #Players:GetPlayers()
            local show = (Page.Visible ~= false) and DetailsPage.Visible == true
            StatsGraph.Push("FPS", currentFps, tostring(currentFps), show)
            StatsGraph.Push("Ping", ping, tostring(ping) .. " ms", show)
            StatsGraph.Push("Players", plrs, tostring(plrs) .. " / " .. tostring(Players.MaxPlayers), show)

        end))

        local DW = Instance.new("Frame")
        DW.BackgroundTransparency = 1
        DW.BorderSizePixel = 0
        DW.Size = UDim2.new(1, 0, 0, 0)
        DW.AutomaticSize = Enum.AutomaticSize.Y
        DW.LayoutOrder = 3
        DW.Parent = DetailsPage
        local DWL = Instance.new("UIListLayout")
        DWL.FillDirection = Enum.FillDirection.Horizontal
        DWL.SortOrder = Enum.SortOrder.LayoutOrder
        DWL.Padding = UDim.new(0, 8)
        DWL.Parent = DW

        local LeftCol = Instance.new("Frame")
        LeftCol.BackgroundTransparency = 1
        LeftCol.BorderSizePixel = 0
        LeftCol.Size = UDim2.new(0.52, -4, 0, 0)
        LeftCol.AutomaticSize = Enum.AutomaticSize.Y
        LeftCol.LayoutOrder = 1
        LeftCol.Parent = DW
        local LCL = Instance.new("UIListLayout")
        LCL.Padding = UDim.new(0, 8)
        LCL.SortOrder = Enum.SortOrder.LayoutOrder
        LCL.Parent = LeftCol

        local RightCol = Instance.new("Frame")
        RightCol.BackgroundTransparency = 1
        RightCol.BorderSizePixel = 0
        RightCol.Size = UDim2.new(0.48, -4, 0, 0)
        RightCol.AutomaticSize = Enum.AutomaticSize.Y
        RightCol.LayoutOrder = 2
        RightCol.Parent = DW
        local RCL = Instance.new("UIListLayout")
        RCL.Padding = UDim.new(0, 8)
        RCL.SortOrder = Enum.SortOrder.LayoutOrder
        RCL.Parent = RightCol

        local function MakeStat(parent, ttl, val, xScale, y, wScale)
            local st = Panel(parent, UDim2.new(wScale, -6, 0, 42),
                UDim2.new(xScale, 3, 0, y))
            st.BackgroundTransparency = 0.3
            local t = MakeText(st, ttl, 10, true, 0.13)
            t.Position = UDim2.fromOffset(10, 6)
            t.Size = UDim2.new(1, -20, 0, 13)
            local v = MakeText(st, val, 10, false, 0.35)
            v.Position = UDim2.fromOffset(10, 20)
            v.Size = UDim2.new(1, -20, 0, 13)
            return v
        end

        local QQCard = Panel(LeftCol, UDim2.new(1, 0, 0, 68))
        QQCard.LayoutOrder = 2
        QQCard.BackgroundColor3 = CurrentTheme.Accent
        QQCard.BackgroundTransparency = 0.18
        table.insert(ThemeListeners, function()
            QQCard.BackgroundColor3 = CurrentTheme.Accent
        end)
        local QGrad = Instance.new("UIGradient")
        QGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, CurrentTheme.Accent),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(13, 17, 22)),
        })
        QGrad.Parent = QQCard

        local QTitle = MakeText(QQCard, "QQ 群", 20, true, 0)
        QTitle.Position = UDim2.fromOffset(18, 12)
        QTitle.Size = UDim2.new(1, -36, 0, 25)

        local QSub = MakeText(QQCard,
            qqLink ~= "" and "点击复制 QQ 群链接" or "未配置 QQ 群链接",
            12, false, 0.25)
        QSub.Position = UDim2.fromOffset(18, 38)
        QSub.Size = UDim2.new(1, -36, 0, 18)

        local QClick = Instance.new("TextButton")
        QClick.Size = UDim2.fromScale(1, 1)
        QClick.BackgroundTransparency = 1
        QClick.Text = ""
        QClick.AutoButtonColor = false
        QClick.Parent = QQCard
        Lifecycle.Track(QClick.MouseButton1Click:Connect(function()
            if qqLink == "" then return end
            pcall(function()
                if setclipboard then setclipboard(qqLink)
                elseif toclipboard then toclipboard(qqLink)
                elseif set_clipboard then set_clipboard(qqLink) end
            end)
        end))

        local ExecutorCard = Panel(LeftCol, UDim2.new(1, 0, 0, 92))
        ExecutorCard.LayoutOrder = 1

        local ExecStatus = "未知"
        local ExecColor  = CurrentTheme.Accent

        if _ObsidianOK then
            ExecStatus = "你的注入器完全兼容"
            ExecColor  = Color3.fromRGB(45, 180, 115)
        elseif #_ObsidianMissing <= 3 then
            ExecStatus = "部分兼容：缺少 " .. table.concat(_ObsidianMissing, ", ") .. "（只能使用UI的部分功能）"
            ExecColor  = Color3.fromRGB(230, 170, 60)
        else
            ExecStatus = "不兼容款脚本：缺少 " .. table.concat(_ObsidianMissing, ", ")
            ExecColor  = Color3.fromRGB(220, 70, 70)
        end

        ExecutorCard.BackgroundColor3 = ExecColor
        ExecutorCard.BackgroundTransparency = 0.18
        local EGrad = Instance.new("UIGradient")
        EGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, ExecColor),
            ColorSequenceKeypoint.new(0.58, Color3.fromRGB(13, 17, 22)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0)),
        })
        EGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.08),
            NumberSequenceKeypoint.new(0.55, 0),
            NumberSequenceKeypoint.new(1, 0),
        })
        EGrad.Parent = ExecutorCard

        local ETitle = MakeText(ExecutorCard, ExecutorName, 17, true, 0)
        ETitle.Position = UDim2.fromOffset(18, 16)
        ETitle.Size = UDim2.new(1, -36, 0, 22)

        local ESub = MakeText(ExecutorCard, ExecStatus, 12, false, 0.15)
        ESub.Position = UDim2.fromOffset(18, 42)
        ESub.Size = UDim2.new(1, -36, 0, 40)
        ESub.TextWrapped = true
        ESub.TextTruncate = Enum.TextTruncate.None
        ESub.TextYAlignment = Enum.TextYAlignment.Top
        FitTextToWidth(ESub, 12, 8, true)

        local FriendsCard = Panel(RightCol, UDim2.new(1, 0, 0, 166))
        FriendsCard.LayoutOrder = 1

        local FTitle = MakeText(FriendsCard, "好友", 16, true, 0)
        FTitle.Position = UDim2.fromOffset(16, 12)
        FTitle.Size = UDim2.new(1, -32, 0, 20)

        local FSub = MakeText(FriendsCard, "查看你的好友现在在做什么", 10, false, 0.48)
        FSub.Position = UDim2.fromOffset(16, 32)
        FSub.Size = UDim2.new(1, -32, 0, 14)

        local FriendLabels = {}
        FriendLabels.InServer = MakeStat(FriendsCard, "本服务器", "...", 0,   58,  0.5)
        FriendLabels.Offline  = MakeStat(FriendsCard, "离线",     "...", 0.5, 58,  0.5)
        FriendLabels.Online   = MakeStat(FriendsCard, "在线",     "...", 0,   104, 0.5)
        FriendLabels.All      = MakeStat(FriendsCard, "全部",     "...", 0.5, 104, 0.5)

        local function FillUpdateLog(Page, Releases, ShowBadges, BadgeStyles)
            if ShowBadges == nil then ShowBadges = true end
            local Holder = Panel(Page, UDim2.new(1, 0, 0, 40))
            Holder.AutomaticSize = Enum.AutomaticSize.Y
            local L = Instance.new("UIListLayout")
            L.Padding = UDim.new(0, 8)
            L.SortOrder = Enum.SortOrder.LayoutOrder
            L.Parent = Holder
            local P = Instance.new("UIPadding")
            P.PaddingTop = UDim.new(0, 12)
            P.PaddingBottom = UDim.new(0, 12)
            P.PaddingLeft = UDim.new(0, 12)
            P.PaddingRight = UDim.new(0, 12)
            P.Parent = Holder

            if type(Releases) ~= "table" or #Releases <= 0 then
                local em = MakeText(Holder, "暂无更新记录", 13, false, 0.25)
                em.Size = UDim2.new(1, 0, 0, 26)
                return
            end

            local BADGE = {
                NEW = { Text = "NEW", Color = Color3.fromRGB(46, 213, 115), Width = 42 },
                FIX = { Text = "FIX", Color = Color3.fromRGB(230, 162, 60), Width = 42 },
            }
            if type(BadgeStyles) == "table" then
                local function Merge(kind, cfg)
                    if type(cfg) ~= "table" then return end
                    local b = BADGE[kind]
                    local txt = cfg.Text or cfg.text or cfg.Label or cfg.label
                    if txt ~= nil then b.Text = tostring(txt) end
                    local col = cfg.Color or cfg.color or cfg.Colour or cfg.colour
                    if typeof(col) == "Color3" then b.Color = col end
                    local w = cfg.Width or cfg.width or cfg.Size or cfg.size
                    if tonumber(w) then b.Width = math.max(28, tonumber(w)) end
                end
                for k, v in pairs(BadgeStyles) do
                    local key = tostring(k)
                    local up = string.upper(key)
                    if up == "NEW" or key == "新增" then
                        Merge("NEW", v)
                    elseif up == "FIX" or key == "修复" or key == "修正" then
                        Merge("FIX", v)
                    end
                end
            end
            local HEAD = 62

            local KIND_WORDS = {
                fix = "FIX", fixes = "FIX", bug = "FIX", bugfix = "FIX",
                new = "NEW", add = "NEW", added = "NEW", feature = "NEW",
                ["修复"] = "FIX", ["修正"] = "FIX", ["新增"] = "NEW", ["添加"] = "NEW",
            }
            local function KindWord(v)
                if type(v) ~= "string" then return nil end
                return KIND_WORDS[v:lower()] or KIND_WORDS[v]
            end

            local function LabelWidth(label, minWidth)
                local w = 0
                for _, ch in utf8.codes(label) do
                    w = w + ((ch >= 0x2E80) and 11 or 7)
                end
                return math.max(minWidth, w + 16)
            end

            local function NoteInfo(n)
                if type(n) == "table" then
                    local name = n.Name or n.name or n[1]
                    local label = n.Text or n.text or n.Label or n.label
                    local kind = KindWord(label) or KindWord(n.kind) or "NEW"
                    return kind, tostring(name or ""), label and tostring(label) or nil
                end
                return "NEW", tostring(n or ""), nil
            end

            local function BuildNotes(Body, Notes)
                for ni, Note in ipairs(Notes) do
                    local kind, Content, Label = NoteInfo(Note)
                    local Style = BADGE[kind]
                    if Style == nil then
                        Style = { Text = kind, Color = BADGE.NEW.Color, Width = BADGE.NEW.Width }
                    end
                    local tone = Style.Color
                    local BW = Style.Width
                    if Label then
                        BW = LabelWidth(Label, BW)
                    end
                    local Row = Instance.new("Frame")
                    Row.Size = UDim2.new(1, 0, 0, 0)
                    Row.AutomaticSize = Enum.AutomaticSize.Y
                    Row.BackgroundTransparency = 1
                    Row.BorderSizePixel = 0
                    Row.LayoutOrder = ni
                    Row.Parent = Body

                    local Badge = Instance.new("Frame")
                    Badge.Size = UDim2.fromOffset(BW, 16)
                    Badge.Position = UDim2.fromOffset(0, 1)
                    Badge.BackgroundColor3 = tone
                    Badge.BackgroundTransparency = 0.84
                    Badge.BorderSizePixel = 0
                    Badge.Parent = Row
                    Instance.new("UICorner", Badge).CornerRadius = UDim.new(0, 5)

                    local BadgeText = Instance.new("TextLabel")
                    BadgeText.BackgroundTransparency = 1
                    BadgeText.Size = UDim2.fromScale(1, 1)
                    BadgeText.Text = Label or Style.Text
                    BadgeText.TextColor3 = tone
                    BadgeText.TextSize = 10
                    BadgeText.Font = Enum.Font.GothamBold
                    BadgeText.Parent = Badge

                    if not ShowBadges then
                        Badge.Visible = false
                    end

                    local Text = MakeText(Row, Content, 12, false, 0.3)
                    local Indent = ShowBadges and (BW + 12) or 0
                    Text.Position = UDim2.fromOffset(Indent, 0)
                    Text.Size = UDim2.new(1, -Indent, 0, 0)
                    Text.AutomaticSize = Enum.AutomaticSize.Y
                    Text.TextWrapped = true
                    Text.TextTruncate = Enum.TextTruncate.None
                    Text.TextYAlignment = Enum.TextYAlignment.Top
                end
            end

            for i, Entry in ipairs(Releases) do
                Entry = type(Entry) == "table" and Entry or {}
                if type(Entry) ~= "table" then Entry = {} end

                local Notes = {}
                local function Add(val, kind)
                    if type(val) == "table" then
                        local name = val.Name or val.name or val[1]
                        if name == nil then return end
                        Notes[#Notes + 1] = {
                            Name = tostring(name),
                            Text = val.Text or val.text or val.Label or val.label,
                            kind = kind,
                        }
                    elseif val ~= nil then
                        Notes[#Notes + 1] = { Name = tostring(val), kind = kind }
                    end
                end
                local function AddGroup(val, kind)
                    if val == nil then return end
                    if type(val) ~= "table" then
                        Add(val, kind)
                        return
                    end
                    if val.Name or val.name or val.Text or val.text then
                        Add(val, kind)
                        return
                    end
                    for _, x in ipairs(val) do
                        Add(x, kind)
                    end
                end

                local NoteTable = Entry.notes or Entry.Notes
                if type(NoteTable) == "table" then
                    for _, x in ipairs(NoteTable) do
                        Add(x, "NEW")
                    end
                    AddGroup(NoteTable.NEW or NoteTable.new or NoteTable.New or NoteTable["新增"], "NEW")
                    AddGroup(NoteTable.FIX or NoteTable.fix or NoteTable.Fix
                        or NoteTable["修复"] or NoteTable["修正"], "FIX")
                end

                local Ver = tostring(Entry.version or Entry.Version or Entry.Title or Entry.Name or ("V" .. i))
                if Entry.title and Entry.version then
                    Ver = Ver .. " " .. tostring(Entry.title)
                end
                local Date = tostring(Entry.date or Entry.Date or "")

                local LatestLabel
                local RawLatest = Entry.latest
                if type(RawLatest) == "string" and RawLatest ~= "" then
                    LatestLabel = RawLatest
                end
                local DefaultOpen = false
                if Entry.Value ~= nil then
                    DefaultOpen = Entry.Value == true
                elseif Entry.Open ~= nil then
                    DefaultOpen = Entry.Open == true
                end

                local newCount, fixCount = 0, 0
                for _, n in ipairs(Notes) do
                    if NoteInfo(n) == "FIX" then fixCount = fixCount + 1 else newCount = newCount + 1 end
                end

                local Card = Panel(Holder, UDim2.new(1, 0, 0, HEAD))
                Card.LayoutOrder = i
                Card.ClipsDescendants = true

                local Head = Instance.new("TextButton")
                Head.Size = UDim2.new(1, 0, 0, HEAD)
                Head.BackgroundTransparency = 1
                Head.Text = ""
                Head.AutoButtonColor = false
                Head.Parent = Card

                local Left = Instance.new("Frame")
                Left.Size = UDim2.new(1, -170, 0, 24)
                Left.Position = UDim2.fromOffset(16, 10)
                Left.BackgroundTransparency = 1
                Left.BorderSizePixel = 0
                Left.Parent = Head
                local LL = Instance.new("UIListLayout")
                LL.FillDirection = Enum.FillDirection.Horizontal
                LL.VerticalAlignment = Enum.VerticalAlignment.Center
                LL.Padding = UDim.new(0, 10)
                LL.SortOrder = Enum.SortOrder.LayoutOrder
                LL.Parent = Left

                local VerLabel = MakeText(Left, Ver, 17, true, 0)
                VerLabel.Size = UDim2.new(0, 0, 1, 0)
                VerLabel.AutomaticSize = Enum.AutomaticSize.X
                VerLabel.LayoutOrder = 1

                if LatestLabel then
                    local Chip = Panel(Left, UDim2.fromOffset(LabelWidth(LatestLabel, 42), 18))
                    Chip.BackgroundTransparency = 0.8
                    Chip.LayoutOrder = 2
                    local ChipText = MakeText(Chip, LatestLabel, 10, true, 0)
                    ChipText.Size = UDim2.fromScale(1, 1)
                    ChipText.TextXAlignment = Enum.TextXAlignment.Center
                end

                local Counts = MakeText(Head,
                    string.format("共 %d 条  ·  新增 %d  ·  修复 %d", #Notes, newCount, fixCount),
                    11, false, 0.5)
                Counts.Position = UDim2.fromOffset(16, 38)
                Counts.Size = UDim2.new(1, -170, 0, 14)

                if Date ~= "" then
                    local DateLabel = MakeText(Head, Date, 12, false, 0.45)
                    DateLabel.AnchorPoint = Vector2.new(1, 0)
                    DateLabel.Position = UDim2.new(1, -44, 0, 14)
                    DateLabel.Size = UDim2.fromOffset(110, 16)
                    DateLabel.TextXAlignment = Enum.TextXAlignment.Right
                end

                local Arrow = MakeText(Head, "▼", 12, false, 0.4)
                Arrow.AnchorPoint = Vector2.new(1, 0.5)
                Arrow.Position = UDim2.new(1, -14, 0.5, 0)
                Arrow.Size = UDim2.fromOffset(24, 24)
                Arrow.TextXAlignment = Enum.TextXAlignment.Center

                local Body = Instance.new("Frame")
                Body.Size = UDim2.new(1, 0, 0, 0)
                Body.AutomaticSize = Enum.AutomaticSize.Y
                Body.Position = UDim2.fromOffset(0, HEAD)
                Body.BackgroundTransparency = 1
                Body.BorderSizePixel = 0
                Body.Parent = Card
                local BL = Instance.new("UIListLayout")
                BL.Padding = UDim.new(0, 8)
                BL.SortOrder = Enum.SortOrder.LayoutOrder
                BL.Parent = Body
                local BP = Instance.new("UIPadding")
                BP.PaddingLeft = UDim.new(0, 16)
                BP.PaddingRight = UDim.new(0, 16)
                BP.PaddingTop = UDim.new(0, 2)
                BP.PaddingBottom = UDim.new(0, 14)
                BP.Parent = Body

                local Open, Built, Settled = DefaultOpen, false, false

                local function Fit(time)
                    local goal = UDim2.new(1, 0, 0, Open and (HEAD + Body.AbsoluteSize.Y) or HEAD)
                    Tween(Card, { Size = goal }, time or 0.3)
                end

                if Open then
                    Built = true
                    BuildNotes(Body, Notes)
                end
                Arrow.Rotation = Open and 180 or 0

                Lifecycle.Track(Body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
                    if not Open then return end
                    Fit(Settled and 0.18 or 0.02)
                    Settled = true
                end))

                Lifecycle.Track(Head.MouseButton1Click:Connect(function()
                    Open = not Open
                    if Open and not Built then
                        Built, Settled = true, true
                        BuildNotes(Body, Notes)
                    end
                    Tween(Arrow, { Rotation = Open and 180 or 0 }, 0.22)
                    Fit(0.3)
                end))
            end
        end

        local function FillDevelopers(Page, Entries, DefaultIcon, DefaultAvatar)
            local Holder = Panel(Page, UDim2.new(1, 0, 0, 40))
            Holder.AutomaticSize = Enum.AutomaticSize.Y
            local L = Instance.new("UIListLayout")
            L.Padding = UDim.new(0, 8)
            L.SortOrder = Enum.SortOrder.LayoutOrder
            L.Parent = Holder
            local P = Instance.new("UIPadding")
            P.PaddingTop = UDim.new(0, 12)
            P.PaddingBottom = UDim.new(0, 12)
            P.PaddingLeft = UDim.new(0, 12)
            P.PaddingRight = UDim.new(0, 12)
            P.Parent = Holder

            local TouchMode = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

            if type(Entries) ~= "table" or #Entries <= 0 then
                local em = MakeText(Holder, "暂无开发者信息", 13, false, 0.25)
                em.Size = UDim2.new(1, 0, 0, 26)
                return
            end

            local COLLAPSED, CELL, FIELDS = 70, 40, { "Introd1", "Introd2", "Introd3" }
            local EXPANDED = 160

            local function Asset(src)
                if type(src) == "number" then return "rbxassetid://" .. tostring(src) end
                if type(src) ~= "string" or src == "" then return nil end
                if src:match("^rbxasset") or src:match("^http") then return src end
                if tonumber(src) then return "rbxassetid://" .. src end
                return "rbxassetid://" .. src
            end

            local function IsEmptyImage(v)
                if v == nil or type(v) == "number" then return false end
                if type(v) ~= "string" then return false end
                local t = v:gsub("%s", ""):lower()
                return t == "" or t == "空气" or t == "空" or t == "none" or t == "nil" or t == "-"
            end

            local function ReadField(Info, Field)
                local Raw = type(Info) == "table" and Info[Field] or nil
                local Name, Val, Icon = nil, nil, nil
                if type(Raw) == "table" then
                    Name = Raw.Name
                    Val  = Raw.Value or Raw[1] or Raw.Text
                    Icon = Raw.Icon  or Raw[2] or Raw.Image
                else
                    Val = Raw
                end
                if Val ~= nil then
                    Val = tostring(Val)
                    if Val == "-" then Val = nil end
                end
                if Name ~= nil then Name = tostring(Name) end
                return Val, Icon, Name
            end

            local function PickIcon(Info, FieldIcon)
                if FieldIcon ~= nil then
                    if IsEmptyImage(FieldIcon) then return nil end
                    return Asset(FieldIcon)
                end

                if DefaultIcon ~= nil and not IsEmptyImage(DefaultIcon) then
                    return Asset(DefaultIcon)
                end
                return nil
            end

            for i, Dev in ipairs(Entries) do
                local DevName = tostring(Dev[1] or Dev.Name or ("Developer " .. i))
                local DevRole = tostring(Dev[2] or Dev.Role or "")
                local Info    = Dev[3] or Dev.Contacts

                local Card = Panel(Holder, UDim2.new(1, 0, 0, COLLAPSED))
                Card.LayoutOrder = i
                Card.ClipsDescendants = true

                local Head = Instance.new("TextButton")
                Head.Size = UDim2.new(1, 0, 0, COLLAPSED)
                Head.BackgroundTransparency = 1
                Head.Text = ""
                Head.AutoButtonColor = false
                Head.Parent = Card

                local Avatar = Instance.new("Frame")
                Avatar.Size = UDim2.fromOffset(42, 42)
                Avatar.Position = UDim2.fromOffset(16, 14)
                Avatar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                Avatar.BackgroundTransparency = 0.92
                Avatar.BorderSizePixel = 0
                Avatar.Parent = Head
                Instance.new("UICorner", Avatar).CornerRadius = UDim.new(0, 11)

                local EntryIcon = type(Dev) == "table" and Dev.Icon or nil
                local InfoIcon  = type(Info) == "table" and Info.Icon or nil
                local declared  = EntryIcon ~= nil and EntryIcon or InfoIcon
                local AvatarSrc = nil
                if declared ~= nil then
                    if not IsEmptyImage(declared) then AvatarSrc = Asset(declared) end
                elseif DefaultAvatar ~= nil and not IsEmptyImage(DefaultAvatar) then
                    AvatarSrc = Asset(DefaultAvatar)
                end

                if AvatarSrc then
                    local AvatarImg = Instance.new("ImageLabel")
                    AvatarImg.Name = "AvatarImage"
                    AvatarImg.Size = UDim2.fromScale(1, 1)
                    AvatarImg.BackgroundTransparency = 1
                    AvatarImg.BorderSizePixel = 0
                    AvatarImg.ScaleType = Enum.ScaleType.Crop
                    AvatarImg.Image = AvatarSrc
                    AvatarImg.Parent = Avatar
                    Instance.new("UICorner", AvatarImg).CornerRadius = UDim.new(0, 11)
                else
                    local AvatarText = Instance.new("TextLabel")
                    AvatarText.BackgroundTransparency = 1
                    AvatarText.Size = UDim2.fromScale(1, 1)
                    AvatarText.Text = DevName:sub(1, 1):upper()
                    AvatarText.TextColor3 = Color3.fromRGB(255, 255, 255)
                    AvatarText.Font = Enum.Font.GothamBold
                    AvatarText.TextSize = 16
                    AvatarText.Parent = Avatar
                end

                local NameLabel = MakeText(Head, DevName, 15, true, 0)
                NameLabel.Position = UDim2.fromOffset(70, 14)
                NameLabel.Size = UDim2.new(1, -170, 0, 20)

                local RoleLabel = MakeText(Head, DevRole, 12, false, 0.48)
                RoleLabel.Position = UDim2.fromOffset(70, 36)
                RoleLabel.Size = UDim2.new(1, -170, 0, 16)

                if Info then
                    local Chip = Panel(Head, UDim2.fromOffset(78, 22))
                    Chip.AnchorPoint = Vector2.new(1, 0.5)
                    Chip.Position = UDim2.new(1, -16, 0.5, 0)
                    Chip.BackgroundTransparency = 0.85
                    local chipLbl = MakeText(Chip, "联系方式", 11, false, 0.05)
                    chipLbl.Size = UDim2.fromScale(1, 1)
                    chipLbl.TextXAlignment = Enum.TextXAlignment.Center

                    local Grid = Instance.new("Frame")
                    Grid.Size = UDim2.new(1, -32, 0, CELL)
                    Grid.Position = UDim2.fromOffset(16, COLLAPSED + 6)
                    Grid.BackgroundTransparency = 1
                    Grid.BorderSizePixel = 0
                    Grid.Parent = Card
                    local GL = Instance.new("UIListLayout")
                    GL.FillDirection = Enum.FillDirection.Horizontal
                    GL.Padding = UDim.new(0, 8)
                    GL.SortOrder = Enum.SortOrder.LayoutOrder
                    GL.Parent = Grid

                    local open, hovering = false, false
                    local function SetOpen(state)
                        if open == state then return end
                        open = state
                        Tween(Card, { Size = UDim2.new(1, 0, 0, state and EXPANDED or COLLAPSED) }, 0.32)
                    end

                    for k, Field in ipairs(FIELDS) do
                        local Value, FieldIcon, FieldName = ReadField(Info, Field)
                        local Copyable = Value ~= nil

                        local Cell = Instance.new("TextButton")
                        Cell.Size = UDim2.new(1 / 3, -6, 1, 0)
                        Cell.LayoutOrder = k
                        Cell.BackgroundColor3 = CurrentTheme.Top
                        Cell.BackgroundTransparency = 0.55
                        Cell.BorderSizePixel = 0
                        Cell.Text = ""
                        Cell.AutoButtonColor = false
                        Cell.ClipsDescendants = true
                        Cell.Parent = Grid
                        Instance.new("UICorner", Cell).CornerRadius = UDim.new(0, 9)

                        local BgSrc = PickIcon(Info, FieldIcon)
                        if BgSrc then
                            local Bg = Instance.new("ImageLabel")
                            Bg.Name = "Background"
                            Bg.Size = UDim2.fromScale(1, 1)
                            Bg.BackgroundTransparency = 1
                            Bg.BorderSizePixel = 0
                            Bg.ScaleType = Enum.ScaleType.Crop
                            Bg.Image = BgSrc
                            Bg.ImageTransparency = 0.15
                            Bg.ZIndex = 1
                            Bg.Parent = Cell
                            Instance.new("UICorner", Bg).CornerRadius = UDim.new(0, 9)

                            local Scrim = Instance.new("Frame")
                            Scrim.Name = "Scrim"
                            Scrim.Size = UDim2.fromScale(1, 1)
                            Scrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
                            Scrim.BackgroundTransparency = 0.5
                            Scrim.BorderSizePixel = 0
                            Scrim.ZIndex = 2
                            Scrim.Parent = Cell
                            Instance.new("UICorner", Scrim).CornerRadius = UDim.new(0, 9)
                        end

                        local FieldLabel = MakeText(Cell, FieldName or Field, 10, false, 0.52)
                        FieldLabel.Position = UDim2.fromOffset(10, 4)
                        FieldLabel.Size = UDim2.new(1, -20, 0, 11)
                        FieldLabel.ZIndex = 3

                        local ValueLabel = MakeText(Cell, Value or "—", 11, true, Copyable and 0 or 0.3)
                        ValueLabel.Position = UDim2.fromOffset(10, 17)
                        ValueLabel.Size = UDim2.new(1, -20, 0, 14)
                        ValueLabel.ZIndex = 3
                        ValueLabel.Name = "ValueLabel"

                        Lifecycle.Track(Cell.MouseEnter:Connect(function()
                            if Copyable then Tween(Cell, { BackgroundTransparency = 0.4 }, 0.15) end
                        end))
                        Lifecycle.Track(Cell.MouseLeave:Connect(function()
                            Tween(Cell, { BackgroundTransparency = 0.55 }, 0.15)
                        end))
                        Lifecycle.Track(Cell.MouseButton1Click:Connect(function()
                            if not Copyable then return end
                            pcall(function()
                                if setclipboard then setclipboard(Value)
                                elseif toclipboard then toclipboard(Value)
                                elseif set_clipboard then set_clipboard(Value) end
                            end)
                            ValueLabel.Text = "已复制"
                            task.delay(1.2, function()
                                if ValueLabel.Parent then ValueLabel.Text = Value end
                            end)
                        end))
                    end

                    if TouchMode then
                        Lifecycle.Track(Head.MouseButton1Click:Connect(function() SetOpen(not open) end))
                    else
                        Lifecycle.Track(Card.MouseEnter:Connect(function()
                            hovering = true
                            SetOpen(true)
                        end))
                        Lifecycle.Track(Card.MouseLeave:Connect(function()
                            hovering = false
                            task.delay(0.08, function()
                                if not hovering then SetOpen(false) end
                            end)
                        end))
                    end

                    local NoteLabel = MakeText(Card, tostring(Info.Note or ""), 11, false, 0.45)
                    NoteLabel.Position = UDim2.fromOffset(16, COLLAPSED + CELL + 12)
                    NoteLabel.Size = UDim2.new(1, -32, 0, 16)
                    NoteLabel.Name = "Note"

                    local CreationLabel = MakeText(Card, tostring(Info.Creation or ""), 11, false, 0.45)
                    CreationLabel.Position = UDim2.fromOffset(16, COLLAPSED + CELL + 28)
                    CreationLabel.Size = UDim2.new(1, -32, 0, 16)
                    CreationLabel.RichText = true
                    CreationLabel.Name = "Creation"
                end
            end
        end

        FillDevelopers(ScriptPage, DevList, Config.DeveloperIcon, Config.DeveloperAvatar)
        if showOther then
            FillUpdateLog(OtherPage, Config.UpdateLog or Config.OtherChangelog,
                Config.UpdateLogBadgeVisible, Config.UpdateLogBadges)
        end

        local FriendCache = {
            All = "...", Online = "...", Offline = "...", InServer = "...",
            Cooldown = 0,
        }
        local function UpdateFriends()
            if FriendCache.Cooldown > 0 then
                FriendCache.Cooldown = FriendCache.Cooldown - 1
                return
            end
            FriendCache.Cooldown = 30
            task.spawn(function()
                local done = false
                task.delay(8, function() done = true end)
                local OnlineFriends, TotalFriends, InServer = 0, 0, 0
                pcall(function()
                    OnlineFriends = #Player:GetFriendsOnline()
                end)
                if done then return end
                pcall(function()
                    local Pages = Players:GetFriendsAsync(Player.UserId)
                    while true do
                        if done then return end
                        for _, Data in ipairs(Pages:GetCurrentPage()) do
                            TotalFriends = TotalFriends + 1
                            if Players:FindFirstChild(Data.Username) then
                                InServer = InServer + 1
                            end
                        end
                        if Pages.IsFinished then break end
                        Pages:AdvanceToNextPageAsync()
                    end
                end)
                if done then return end
                done = true
                FriendCache.All      = tostring(TotalFriends) .. " 个好友"
                FriendCache.Online   = tostring(OnlineFriends) .. " 个好友"
                FriendCache.Offline  = tostring(math.max(TotalFriends - OnlineFriends, 0)) .. " 个好友"
                FriendCache.InServer = InServer > 0 and tostring(InServer) .. " 个好友" or "无好友"
            end)
        end

        local Accumulator = 0
        local function UpdateHome(dt)
            Accumulator = Accumulator + (dt or 0)
            if Accumulator < 0.5 then return end
            Accumulator = 0

            if FriendLabels.InServer then FriendLabels.InServer.Text = FriendCache.InServer end
            if FriendLabels.Offline  then FriendLabels.Offline.Text  = FriendCache.Offline end
            if FriendLabels.Online   then FriendLabels.Online.Text   = FriendCache.Online end
            if FriendLabels.All      then FriendLabels.All.Text      = FriendCache.All end
            UpdateFriends()
        end

        local FirstSegment = showDetails and "Details" or (showScript and "Script") or (showOther and "Other") or nil
        DetailsPage.Visible = FirstSegment == "Details"
        ScriptPage.Visible  = FirstSegment == "Script"
        OtherPage.Visible   = FirstSegment == "Other"
        local FirstSegBtn = FirstSegment and segButtons[FirstSegment] or nil
        if FirstSegBtn then
            FirstSegBtn.Root.BackgroundTransparency = 0.08
            if FirstSegBtn.Icon then
                FirstSegBtn.Icon.ImageColor3 = CurrentTheme.Accent
            end
            FirstSegBtn.Label.TextColor3 = CurrentTheme.Accent
            FirstSegBtn.Label.TextTransparency = 0
        end

        local HomeConn = Lifecycle.Track(RunService.RenderStepped:Connect(UpdateHome))
        Window._homeCleanup = Window._homeCleanup or {}
        table.insert(Window._homeCleanup, function()
            safeDisconnect(HomeConn)
            if pipConn then pipConn:Disconnect(); pipConn = nil end
        end)

        TabBuilder.HomeRoot = Root
        TabBuilder.GetHomeSection = function() return Root end
        return TabBuilder
    end

    function Window:Dialog(Config)
        Config = Config or {}
        local Dialog = {Closed = false}
        local Overlay = Instance.new("Frame")
        local Panel = Instance.new("Frame")
        local UICorner = Instance.new("UICorner")
        local UIStroke = Instance.new("UIStroke")
        local DTitle = Instance.new("TextLabel")
        local Content = Instance.new("TextLabel")
        local Divider = Instance.new("Frame")
        local ButtonHolder = Instance.new("Frame")
        local ButtonLayout = Instance.new("UIListLayout")
        Overlay.Parent = MainFrame
        Overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        Overlay.BackgroundTransparency = 1
        Overlay.Size = UDim2.fromScale(1, 1); Overlay.ZIndex = 180
        Overlay.Active = true
        Panel.Parent = Overlay
        Panel.AnchorPoint = Vector2.new(0.5, 0.5)
        Panel.Position = UDim2.fromScale(0.5, 0.5)
        Panel.BackgroundColor3 = Color3.fromRGB(13, 17, 22)
        Panel.BackgroundTransparency = 1
        Panel.ClipsDescendants = true
        Panel.Size = UDim2.new(0, 365, 0, 188)
        Panel.ZIndex = 181
        UICorner.CornerRadius = UDim.new(0, 12); UICorner.Parent = Panel
        UIStroke.Transparency = 1
        UIStroke.Color = Color3.fromRGB(45, 48, 58); UIStroke.Parent = Panel
        DTitle.Parent = Panel
        DTitle.BackgroundTransparency = 1
        DTitle.Position = UDim2.new(0, 18, 0, 18)
        DTitle.Size = UDim2.new(1, -36, 0, 21)
        DTitle.ZIndex = 183
        DTitle.Font = Enum.Font.GothamBold
        DTitle.Text = Config.Title or "提示"
        DTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
        DTitle.TextTransparency = 1
        DTitle.TextXAlignment = Enum.TextXAlignment.Left
        AddToRegistry(DTitle, "TextColor3", "Text")
        Content.Parent = Panel
        Content.BackgroundTransparency = 1
        Content.Position = UDim2.new(0, 18, 0, 48)
        Content.Size = UDim2.new(1, -36, 0, 76)
        Content.ZIndex = 183
        Content.Font = Enum.Font.GothamMedium
        Content.Text = Config.Content or ""
        Content.TextColor3 = Color3.fromRGB(255, 255, 255)
        Content.TextTransparency = 1
        Content.TextWrapped = true
        Content.TextXAlignment = Enum.TextXAlignment.Left
        Content.TextYAlignment = Enum.TextYAlignment.Top
        AddToRegistry(Content, "TextColor3", "Text")
        Divider.Parent = Panel
        Divider.BackgroundColor3 = Color3.fromRGB(45, 48, 58)
        Divider.BackgroundTransparency = 1
        Divider.Position = UDim2.new(0, 14, 1, -54)
        Divider.Size = UDim2.new(1, -28, 0, 1)
        Divider.ZIndex = 182
        AddToRegistry(Divider, "BackgroundColor3", "Stroke")
        ButtonHolder.Parent = Panel
        ButtonHolder.AnchorPoint = Vector2.new(1, 1)
        ButtonHolder.BackgroundTransparency = 1
        ButtonHolder.Position = UDim2.new(1, -16, 1, -14)
        ButtonHolder.Size = UDim2.new(1, -32, 0, 32)
        ButtonHolder.ZIndex = 182
        ButtonLayout.Parent = ButtonHolder
        ButtonLayout.FillDirection = Enum.FillDirection.Horizontal
        ButtonLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        ButtonLayout.SortOrder = Enum.SortOrder.LayoutOrder
        ButtonLayout.Padding = UDim.new(0, 8)
        function Dialog:Close(Result)
            if Dialog.Closed then return Result end
            Dialog.Closed = true
            Tween(Overlay, {BackgroundTransparency = 1}, 0.15)
            Tween(Panel, {BackgroundTransparency = 1, Size = UDim2.new(0, 365, 0, 188)}, 0.15)
            task.delay(0.2, function() Overlay:Destroy() end)
            pcall(Config.Callback, Result)
            return Result
        end
        local function AddDialogButton(Text, Primary, Callback)
            local Button = Instance.new("Frame")
            Button.Parent = ButtonHolder
            Button.BackgroundColor3 = Primary and CurrentTheme.Accent or Color3.fromRGB(26, 28, 36)
            Button.BackgroundTransparency = 1
            Button.ClipsDescendants = true
            Button.Size = UDim2.new(0, math.max(78, TextService:GetTextSize(Text, 12, Enum.Font.GothamBold, Vector2.new(math.huge, math.huge)).X + 32), 0, 32)
            Button.ZIndex = 183
            Instance.new("UICorner", Button).CornerRadius = UDim.new(0, 7)
            local Stroke = Instance.new("UIStroke")
            Stroke.Transparency = 1
            Stroke.Color = Primary and CurrentTheme.Accent or Color3.fromRGB(45, 48, 58)
            Stroke.Parent = Button
            local Label = Instance.new("TextLabel")
            Label.Parent = Button
            Label.BackgroundTransparency = 1
            Label.Size = UDim2.fromScale(1, 1)
            Label.ZIndex = 184
            Label.Font = Primary and Enum.Font.GothamBold or Enum.Font.GothamMedium
            Label.Text = Text
            Label.TextColor3 = Color3.fromRGB(255, 255, 255)
            Label.TextSize = 12
            Label.TextTransparency = 1
            AddToRegistry(Label, "TextColor3", "Text")
            local Input = Instance.new("TextButton")
            Input.Size = UDim2.fromScale(1, 1)
            Input.BackgroundTransparency = 1; Input.Text = ""
            Input.Parent = Button
            Lifecycle.Track(Input.MouseButton1Click:Connect(function()
                local Result = Callback and Callback() or Text
                Dialog:Close(Result)
            end))
            Lifecycle.Track(Input.MouseEnter:Connect(function() Tween(Button, {BackgroundTransparency = Primary and 0 or 0.08}, 0.15) end))
            Lifecycle.Track(Input.MouseLeave:Connect(function() Tween(Button, {BackgroundTransparency = Primary and 0.1 or 0.25}, 0.15) end))
            Tween(Button, {BackgroundTransparency = Primary and 0.1 or 0.25}, 0.1)
            Tween(Stroke, {Transparency = Primary and 1 or 0.65}, 0.1)
            Tween(Label, {TextTransparency = 0}, 0.1)
        end
        for _, BtnConfig in ipairs(Config.Buttons or {{Text = "确定", Primary = true}}) do
            AddDialogButton(BtnConfig.Text, BtnConfig.Primary, BtnConfig.Callback)
        end
        Tween(Overlay, {BackgroundTransparency = 0.28}, 0.25)
        Tween(Panel, {BackgroundTransparency = 0.025, Size = UDim2.new(0, 392, 0, 200)}, 0.25)
        Tween(UIStroke, {Transparency = 0.65}, 0.25)
        Tween(DTitle, {TextTransparency = 0}, 0.25)
        Tween(Content, {TextTransparency = 0.25}, 0.25)
        Tween(Divider, {BackgroundTransparency = 0.72}, 0.25)
        return Dialog
    end

    function Window:Notify(Config)
        if type(Config) == "string" then
            Config = { Content = Config }
        end
        Config = Config or {}
        return Notifier.new(Config)
    end

    function Window:SetKeybind(key)
        if type(key) == "string" then
            key = Enum.KeyCode[key] or key
        end
        Keybind = key
    end
    function Window:Destroy()
        if Window.Destroyed then return end
        Window.Destroyed = true

        for _, fn in ipairs(Window._homeCleanup or {}) do pcall(fn) end
        Window._homeCleanup = nil
        for k in pairs(EffectConns) do pcall(StopEffect, k) end
        pcall(FengUI.CloseDomainExpansion, FengUI, true)
        pcall(FengUI.CleanupCursor, FengUI)

        Lifecycle.Kill()

        Window.ToggleInterface = function() end
        Window.Minimize = function() end
        Window.Restore = function() end
        Window.Notify = function() return nil end
        Window.Dialog = function() return nil end
    end
    function Window:SetSubtitle(newSubtitle) WindowContent.Text = newSubtitle or "" end

    function Window:SetAccount(cfg)
        cfg = cfg or {}
        if cfg.ShowUser == false then
            AccountProfile.Image = ""
            AccountProfile.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
            AccountProfile.BackgroundTransparency = 0.25
            AccountProfile.ImageColor3 = CurrentTheme.Accent
            AccountName.Text = cfg.Expires  or "自定义菜单"
            ExpireLabel.Text = cfg.Username or "设置"
            if Window._userCard then
                Window._userCard:SetValue(1, cfg.Expires  or "自定义菜单")
                Window._userCard:SetValue(2, cfg.Username or "设置")
            end
        else
            AccountProfile.Image = cfg.Profile
                or Players:GetUserThumbnailAsync(LocalPlayer.UserId,
                    Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
            AccountProfile.BackgroundColor3 = Color3.new(1, 1, 1)
            AccountProfile.BackgroundTransparency = 1
            AccountName.Text = cfg.Expires  or LocalPlayer.DisplayName
            ExpireLabel.Text = cfg.Username or LocalPlayer.Name
            if Window._userCard then
                Window._userCard:SetValue(1, cfg.Expires  or LocalPlayer.DisplayName)
                Window._userCard:SetValue(2, cfg.Username or LocalPlayer.Name)
                if cfg.Profile then Window._userCard:SetProfile(cfg.Profile) end
            end
        end
    end
    Window:SetAccount({ ShowUser = (Config.ShowUser ~= false) })

    if CardMode and PageService and HomePage then
        task.spawn(function()
            repeat task.wait() until MainFrame.Visible
            task.wait(0.15)
            pcall(function() PageService:JumpTo(HomePage) end)
            if Window._setHomeLayout then Window._setHomeLayout(true) end
        end)
    end

    Window._pendingCardContext = nil
    Window._cardMode = CardMode

    Lifecycle.OnDestroy(function()

        pcall(function()
            for _, connection in ipairs(FengTagConnections) do
                pcall(function() connection:Disconnect() end)
            end
        end)

        local hub = rawget(_G, "HubState")
        if type(hub) == "table" then
            pcall(function()
                if type(hub.CloseSemysAbyss) == "function" then hub.CloseSemysAbyss(true) end
            end)
            hub.MainHubScreenGui = nil
            hub.OpenSemysAbyss = nil
            hub.CloseSemysAbyss = nil
            hub.ToggleSemysAbyss = nil
            hub.ApplySemysAbyssAccent = nil
            hub.SemysAbyssOpen = false
            hub.SemysAbyssTransitioning = false
        end
        pcall(function()
            game:GetService("ContextActionService"):UnbindAction("SemysAbyssReturnPortalLock")
        end)

        table.clear(Registry)
        table.clear(ConfigObjects)
        table.clear(ThemeListeners)
    end)

    defer(function()
        pcall(FengTag.Boot)
    end)
    return Window
end

function FengUI:Destroy()
    Lifecycle.Kill()
end

do
    local cursorScreen = Instance.new("ScreenGui")
    cursorScreen.Name = "FengCustomCursor"
    cursorScreen.IgnoreGuiInset = true
    cursorScreen.DisplayOrder = 2147483647
    cursorScreen.ZIndexBehavior = Enum.ZIndexBehavior.Global
    cursorScreen.ResetOnSpawn = false
    cursorScreen.Enabled = false
    cursorScreen.Parent = CoreGui
    local cursorRoot = Instance.new("Frame")
    cursorRoot.BackgroundTransparency = 1
    cursorRoot.Size = UDim2.new(0, 20, 0, 20)
    cursorRoot.ZIndex = 2147483647
    cursorRoot.Visible = false
    cursorRoot.Parent = cursorScreen
    local img = Instance.new("ImageLabel")
    img.BackgroundTransparency = 1
    img.Size = UDim2.new(1, 0, 1, 0)
    img.Image = "rbxassetid://132511743665753"
    img.ImageColor3 = Color3.fromRGB(90, 165, 255)
    img.ScaleType = Enum.ScaleType.Fit
    img.Rotation = -90
    img.Parent = cursorRoot
    local cursorConn = Lifecycle.Track(RunService.RenderStepped:Connect(function()
        if not cursorRoot.Visible then return end
        local loc = UserInputService:GetMouseLocation()
        cursorRoot.Position = UDim2.new(0, loc.X - 2, 0, loc.Y - 2)
    end))
    FengUI._cursorObjects = { Screen = cursorScreen, Root = cursorRoot, Image = img, Connection = cursorConn, Enabled = false }
    function FengUI:SetCustomCursor(enabled)
        enabled = enabled == true
        if FengUI._cursorObjects then
            FengUI._cursorObjects.Root.Visible = enabled
            FengUI._cursorObjects.Screen.Enabled = enabled
            FengUI._cursorObjects.Enabled = enabled
            pcall(function() UserInputService.MouseIconEnabled = not enabled end)
        end
    end
    function FengUI:ToggleCustomCursor()
        local current = FengUI._cursorObjects and FengUI._cursorObjects.Enabled or false
        FengUI:SetCustomCursor(not current)
    end
    function FengUI:CleanupCursor()
        if FengUI._cursorObjects then
            safeDisconnect(FengUI._cursorObjects.Connection)
            if FengUI._cursorObjects.Screen then FengUI._cursorObjects.Screen:Destroy() end
            FengUI._cursorObjects = nil
        end
    end
end

;(function()
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local InsertService = game:GetService("InsertService")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local ContextActionService = game:GetService("ContextActionService")
local localPlayer = Players.LocalPlayer
local ACCENT = Color3.fromRGB(0, 209, 255)

local SONIC_EXE_ASSET_ID = 87846543505869

local HubState = rawget(_G, "HubState")
if type(HubState) ~= "table" then
    HubState = {}
    _G.HubState = HubState
end
HubState.AccentColor = HubState.AccentColor or ACCENT
HubState.HubUnlocked = true
if type(HubState.SignalGuiVisibilityChanged) ~= "function" then
    HubState.SignalGuiVisibilityChanged = function() end
end
if type(HubState.ApplyAccentColor) ~= "function" then
    HubState.ApplyAccentColor = function(color)
        if typeof(color) == "Color3" then HubState.AccentColor = color end
    end
end
if type(SemysInstanceNew) ~= "function" then
    function SemysInstanceNew(className) return Instance.new(className) end
end
if type(IsSemysHubTerminated) ~= "function" then
    function IsSemysHubTerminated() return _G.SemysHubTerminated == true end
end
if type(SemysLog) ~= "function" then
    function SemysLog() end
end

local gui = Instance.new("ScreenGui")
gui.Name = "SemysAbyssStandaloneHost"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147000100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = true
local guiParented = pcall(function() gui.Parent = localPlayer:WaitForChild("PlayerGui") end)
if not guiParented or not gui.Parent then gui.Parent = game:GetService("CoreGui") end

local function notify(title, content)
end

;(function()
    if type(HubState.CleanupSemysAbyss) == "function" then
        pcall(function() HubState.CleanupSemysAbyss(true) end)
    end

    local RETURN_ACTION_NAME = "SemysAbyssReturnPortalLock"
    local HOT_RED = Color3.fromRGB(235, 42, 38)
    local WHITE = Color3.fromRGB(235, 239, 246)
    local BLACK = Color3.fromRGB(0, 0, 0)
    local PORTAL_SOUND = "rbxasset://sounds/electronicpingshort.wav"
local CAVE_AMBIENT_SOUND = "rbxasset://sounds/action_falling.mp3"
local CAVE_WATER_SOUND = "rbxasset://sounds/impact_water.mp3"
local CAVE_STEP_SOUND = "rbxasset://sounds/action_footsteps_plastic.mp3"
local CAVE_DRIP_SOUND = "rbxasset://sounds/impact_water.mp3"

    local resetInputState

    local abyss = {
        Version = "v637",
        Open = false, Active = false, Transitioning = false,
        Built = false, WorldBuilt = false,
        Generation = 0,
        ActiveConnections = {}, PermanentConnections = {},
        CachedRoots = {}, AccentObjects = {},
        Position = Vector3.zero,
        FacingYaw = 0,
        TopBarGui = gui,
        OpeningPhase = "idle",
        WalkSpeed = 16,
        GameplayFieldOfView = 70,
        PlayerControls = nil, PlayerModule = nil,
        RealControlSnapshot = nil, NativeMoveVector = Vector3.zero,
        WorkspaceMode = false, WorkspaceOrigin = nil,
        WorkspaceCaveRoot = nil, WorkspaceTranslated = false,
        WorkspaceCollisionsConfigured = false,
        WorkspaceCharacter = nil, WorkspaceHumanoid = nil, WorkspaceRoot = nil,
        WorkspaceWasGrounded = true,
        WorkspaceReturnPortal = nil, WorkspaceReturnPortalOuter = nil,
        WorkspaceReturnPortalInner = nil, WorkspaceReturnPortalRocks = nil,
        WorkspaceReturnPortalCenter = nil, WorkspaceReturnTracks = nil,
        WorkspaceReturnInProgress = false,
        AbyssScene = nil,
        Snapshot = nil, LastError = nil,
        PortalOuter = nil, PortalInner = nil, PortalRocks = nil, PortalCenter = nil,
        PortalCFrame = nil, PortalRockData = nil,
        OriginalSky = nil, StarrySky = nil, SkyReplaced = false,
        CompactDevice = false, DecorAccumulator = 0, CaveScale = 1,
        SSymbol = nil, SSymbolBase = nil, SymbolLight = nil, AltarRing = nil,
        AltarPosition = Vector3.zero, WaterfallPosition = nil, WaterfallLight = nil,
        WaterfallPool = nil, StructureColliders = {}, StructurePulseLights = {},
        VoidZones = {}, BridgeZones = {}, CaveBounds = nil, CameraBounds = nil,
        CaveEllipse = nil, CameraRaycastParams = nil, FloorTopY = 0,
        AudioActive = false, AudioFolder = nil, AudioProxyFolder = nil,
        AudioEmitters = {}, AudioLoopSounds = {}, AudioOneShotPools = {},
        AudioSpatialAccumulator = 0, AudioRoomPhase = 0,
        FootstepTimer = 0, FootstepSide = false, NextDripAt = 0, NextPebbleAt = 0,
        NextRockGroanAt = 0, NextAirShiftAt = 0, DripIndex = 0, PebbleIndex = 0, RockIndex = 0,
        Grounded = true, WasGrounded = true, WalkSpeed = 16,
    }
    HubState.SemysAbyss = abyss

    local function safeDisconnect(connection)
        if connection == nil then return false end
        pcall(function()
            if typeof(connection) == "RBXScriptConnection" and connection.Connected then
                connection:Disconnect()
            elseif type(connection) == "table" and type(connection.Disconnect) == "function" then
                connection:Disconnect()
            end
        end)
        return true
    end

    local function safeDestroy(object)
        if typeof(object) == "Instance" then
            pcall(function() object:Destroy() end)
        end
    end

    local function disconnectList(list)
        for index = #list, 1, -1 do
            local connection = list[index]
            list[index] = nil
            safeDisconnect(connection)
        end
    end

    local function connectActive(signal, callback)
        local connection = Lifecycle.Track(signal:Connect(callback))
        abyss.ActiveConnections[#abyss.ActiveConnections + 1] = connection
        return connection
    end

    local function connectPermanent(signal, callback)
        local connection = Lifecycle.Track(signal:Connect(callback))
        abyss.PermanentConnections[#abyss.PermanentConnections + 1] = connection
        return connection
    end

    local function create(className, parentObject, properties)
        local object = SemysInstanceNew(className)
        for key, value in pairs(properties or {}) do object[key] = value end
        object.Parent = parentObject
        return object
    end

    local function addCorner(object, radius)
        return create("UICorner", object, { CornerRadius = UDim.new(0, radius or 10) })
    end

    local function addStroke(object, color, thickness, transparency)
        return create("UIStroke", object, {
            Color = color, Thickness = thickness or 1,
            Transparency = transparency or 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
    end

    local function currentAccent()
        return typeof(HubState.AccentColor) == "Color3" and HubState.AccentColor or ACCENT
    end

    local function registerAccent(object, mode)
        abyss.AccentObjects[#abyss.AccentObjects + 1] = { Object = object, Mode = mode or "accent" }
        return object
    end

    local function applyAccent()
        local accent = currentAccent()
        local warm = accent:Lerp(HOT_RED, 0.48)
        local pale = accent:Lerp(WHITE, 0.34)
        for index = #abyss.AccentObjects, 1, -1 do
            local entry = abyss.AccentObjects[index]
            local object = entry and entry.Object
            if not object or not object.Parent then
                table.remove(abyss.AccentObjects, index)
            else
                local value = entry.Mode == "warm" and warm or entry.Mode == "pale" and pale or accent
                pcall(function()
                    if object:IsA("BasePart") then object.Color = value
                    elseif object:IsA("PointLight") or object:IsA("SurfaceLight") then object.Color = value
                    elseif object:IsA("UIStroke") then object.Color = value
                    elseif object:IsA("TextLabel") or object:IsA("TextButton") then object.TextColor3 = value
                    elseif object:IsA("Frame") then object.BackgroundColor3 = value
                    end
                end)
            end
        end
    end

    local function isAlive(token)
        return abyss.Generation == token and abyss.Open == true and not IsSemysHubTerminated()
    end

    local function smootherstep(value)
        value = math.clamp(value, 0, 1)
        return value * value * value * (value * (value * 6 - 15) + 10)
    end

    local function buildYield()
        abyss.BuildPartCount = (abyss.BuildPartCount or 0) + 1
        if abyss.BuildPartCount % 16 == 0 then
            RunService.Heartbeat:Wait()
        end
    end

    local function newPart(parentObject, name, size, cframe, color, material, transparency, className)
        local part = create(className or "Part", parentObject, {
            Name = name, Anchored = true, CanCollide = false,
            CanTouch = false, CanQuery = false, CastShadow = false,
            Size = size, CFrame = cframe,
            Color = color or Color3.fromRGB(18, 18, 24),
            Material = material or Enum.Material.SmoothPlastic,
            Transparency = transparency or 0,
            TopSurface = Enum.SurfaceType.Smooth,
            BottomSurface = Enum.SurfaceType.Smooth,
        })
        buildYield()
        return part
    end

    local function cubicBezier(a, b, c, d, t)
        local u= 1- t
        return a*(u* u* u)+ b*(3* u* u* t)+ c*(3* u* t* t)+ d*(t* t* t)
    end

    local function cylinderBetween(parentObject, name, pointA, pointB, thickness, color, material, transparency)
        local delta= pointB- pointA
        local length= math.max(0.01, delta.Magnitude)
        local xAxis= delta.Unit
        local upReference= math.abs(xAxis:Dot(Vector3.yAxis))> 0.94 and Vector3.zAxis or Vector3.yAxis
        local zAxis= xAxis:Cross(upReference).Unit
        local yAxis= zAxis:Cross(xAxis).Unit
        local part= newPart(parentObject, name, Vector3.new(length, thickness, thickness), CFrame.fromMatrix((pointA+ pointB)* 0.5, xAxis, yAxis, zAxis), color, material, transparency)part.Shape= Enum.PartType.Cylinder
        return part
    end

    local function addSonicExeDisplay(parentObject, floorTopY, position, modelName, yaw, lift, placement)
        if not parentObject then return nil end
        local ok, loaded = pcall(function()
            return game:GetObjects("rbxassetid://" .. tostring(SONIC_EXE_ASSET_ID))
        end)
        if not ok or type(loaded) ~= "table" or not loaded[1] then
            warn("[Semys] Sonic.EXE asset could not be loaded: " .. tostring(SONIC_EXE_ASSET_ID))
            return nil
        end
        local source = loaded[1]
        local model
        if source:IsA("Model") then
            model = source
        else
            model = Instance.new("Model")
            model.Name = modelName or "SonicEXE_Display"
            for _, child in ipairs(source:GetChildren()) do child.Parent = model end
            source:Destroy()
        end
        model.Name = modelName or "SonicEXE_Display"
        for _, descendant in ipairs(model:GetDescendants()) do
            if descendant:IsA("Script") or descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") then
                descendant:Destroy()
            elseif descendant:IsA("BasePart") then
                descendant.Anchored = true
                descendant.CanCollide = false
                descendant.CanTouch = false
                descendant.CanQuery = false
            end
        end
        local boundsOk, _, boxSize = pcall(function() return model:GetBoundingBox() end)
        if boundsOk and boxSize and boxSize.Magnitude > 0 then
            local largest = math.max(boxSize.X, boxSize.Y, boxSize.Z)
            if largest > 0 then
                local scale = math.clamp(8 / largest, 0.01, 10)
                pcall(function() model:ScaleTo(scale) end)
            end
        end
        model.Parent = parentObject

        local function lowestVisibleY()
            local minY
            for _, part in ipairs(model:GetDescendants()) do
                if part:IsA("BasePart") and part.Transparency < 0.5 then
                    local half = part.Size * 0.5
                    for ix = -1, 1, 2 do
                        for iy = -1, 1, 2 do
                            for iz = -1, 1, 2 do
                                local corner = part.CFrame * Vector3.new(half.X * ix, half.Y * iy, half.Z * iz)
                                if not minY or corner.Y < minY then minY = corner.Y end
                            end
                        end
                    end
                end
            end
            return minY
        end
        if placement == "pivot" then
            pcall(function()
                local groundCF = CFrame.new(Vector3.new(position.X, floorTopY, position.Z))
                    * CFrame.Angles(0, yaw or 0, 0)
                model:PivotTo(groundCF)
                local minY = lowestVisibleY()
                if minY then
                    model:PivotTo(model:GetPivot() + Vector3.new(0, (floorTopY + (lift or 0)) - minY, 0))
                end
            end)
            return model
        end
        pcall(function()
            local boxCF = model:GetBoundingBox()
            local center = boxCF.Position
            model:PivotTo(model:GetPivot() + Vector3.new(position.X - center.X, 0, position.Z - center.Z))
            if yaw and yaw ~= 0 then
                local newCenter = model:GetBoundingBox().Position
                local rotateAbout = CFrame.new(newCenter) * CFrame.Angles(0, yaw, 0) * CFrame.new(-newCenter)
                model:PivotTo(rotateAbout * model:GetPivot())
            end
            local minY = lowestVisibleY()
            if minY then
                model:PivotTo(model:GetPivot() + Vector3.new(0, floorTopY + (lift or 0) - minY, 0))
            end
        end)
        return model
    end

    local function buildAbyssSymbol(parentObject)
        local symbol = create("Model", parentObject, { Name = "SemysAbyssSCore" })
        local accent = currentAccent()
        local warm = accent:Lerp(HOT_RED, 0.48)

        local anchor = newPart(symbol, "SymbolAnchor", Vector3.new(0.4, 0.4, 0.4), CFrame.new(), accent, Enum.Material.SmoothPlastic, 1)
        anchor.Transparency = 1
        anchor.CanCollide = false
        anchor.CanQuery = false
        symbol.PrimaryPart = anchor

        local GROW = 0.62
        local SAMPLES = 10

        local segments = {
            { "accent", -0.35, 4.10, -1.45, 3.40, -2.60, 2.70, -3.70, 2.05 },
            { "warm",   -3.55, 3.80, -2.65, 3.25, -1.70, 2.68, -0.70, 2.10 },
            { "accent", -4.25, 0.05, -2.97, 0.05, -1.72, 0.05, -0.55, 0.05 },
            { "warm",   -2.15, 1.55, -2.15, -0.25, -2.15, -2.15, -2.15, -4.05 },
            { "warm",   -2.15, -4.05, -2.28, -4.13, -2.42, -4.20, -2.55, -4.25 },
            { "accent", -2.55, -0.50, -3.00, -1.70, -3.48, -2.88, -3.95, -4.05 },
            { "warm",   -1.55, -0.55, -1.38, -0.90, -1.22, -1.35, -1.05, -1.75 },
            { "accent", 0.45, 4.15, 0.28, 3.15, 0.22, 2.35, 0.20, 1.55 },
            { "warm",   0.45, 4.15, 1.70, 4.12, 2.95, 4.10, 3.50, 4.10 },
            { "warm",   3.50, 4.10, 3.60, 3.45, 3.66, 2.95, 3.72, 2.50 },
            { "warm",   3.72, 2.50, 3.90, 2.10, 4.10, 1.75, 4.30, 1.50 },
            { "accent", 0.05, 0.20, 1.15, 0.20, 2.25, 0.20, 3.35, 0.20 },
            { "accent", 3.35, 0.20, 3.05, -0.95, 2.05, -2.35, 1.15, -3.60 },
            { "warm",   1.05, 0.10, 1.85, -1.25, 3.15, -2.80, 4.25, -3.75 },
        }

        for _, seg in ipairs(segments) do
            local mode = seg[1]
            local color = mode == "warm" and warm or accent
            local a = Vector3.new(seg[2], seg[3], 0)
            local b = Vector3.new(seg[4], seg[5], 0)
            local c = Vector3.new(seg[6], seg[7], 0)
            local d = Vector3.new(seg[8], seg[9], 0)
            for k = 1, SAMPLES do
                local p0 = cubicBezier(a, b, c, d, (k - 1) / SAMPLES)
                local p1 = cubicBezier(a, b, c, d, k / SAMPLES)
                local glow = cylinderBetween(symbol, "SGlow", p0, p1, GROW, color, Enum.Material.Neon, 0.3)
                registerAccent(glow, mode)
            end
            for _, point in ipairs({ a, d }) do
                local cap = newPart(symbol, "SJoint", Vector3.new(GROW, GROW, GROW), CFrame.new(point), color, Enum.Material.Neon, 0.3)
                cap.Shape = Enum.PartType.Ball
                registerAccent(cap, mode)
            end
        end

        local locals = {}
        for _, part in ipairs(symbol:GetDescendants()) do
            if part:IsA("BasePart") then
                locals[#locals + 1] = { Part = part, Local = part.CFrame }
            end
        end
        abyss.SymbolPartLocals = locals
        return symbol
    end

    local function buildAbyssScene()
        local scene= create("Model", nil,{Name= "SemysSunkenAbyssSanctuary"})abyss.AbyssScene= scene abyss.CachedRoots[#abyss.CachedRoots+ 1]= scene
        abyss.WaterfallStrips={}
        abyss.WaterfallMist={}
        abyss.PoolRings={}
        abyss.CaveDrips={}
        abyss.CaveCrystals={}
        abyss.CaveMotes={}
        abyss.AudioEmitters={}
        abyss.AudioLoopSounds={}
        abyss.AudioOneShotPools={}
        abyss.AudioProxyFolder= nil
        abyss.FloatingObjects={}
        abyss.AshObjects={}
        abyss.PlayerControls= nil
        abyss.PlayerModule= nil
        abyss.NativeMoveVector= Vector3.zero
        abyss.RealControlSnapshot= nil
        abyss.StructureColliders={}
        abyss.VoidZones={}
        abyss.BridgeZones={}
        abyss.StructurePulseLights={}
        abyss.SecondaryWaterfallPosition= nil
        abyss.WorldScale= 1
        abyss.CaveScale= 1
        abyss.AltarPosition= Vector3.new(0,0,- 20)pcall( function()scene.WorldPivot= CFrame.new(0,0,0)
        end)
        if abyss.Viewport then
            abyss.Viewport.Ambient= Color3.fromRGB(49,55,62)abyss.Viewport.LightColor= Color3.fromRGB(222,231,237)abyss.Viewport.LightDirection= Vector3.new(- 0.4,- 0.9,- 0.25)
        end
    local compact= abyss.CompactDevice== true
    local accent= currentAccent()
    local stoneDeep= Color3.fromRGB(17,22,27)
    local stoneDark= Color3.fromRGB(26,32,38)
    local stoneMid= Color3.fromRGB(39,46,53)
    local stoneWet= Color3.fromRGB(48,58,64)
    local stoneEdge= Color3.fromRGB(62,69,74)
    local metalDark= Color3.fromRGB(28,31,36)
    local water= Color3.fromRGB(46,124,154)
    local waterBright= Color3.fromRGB(154,225,239)
    local purple= Color3.fromRGB(183,74,225)
    local purplePale= Color3.fromRGB(227,137,247)
    local function makePart(name, size, cframe, color, material, transparency, className, queryable, shadow)
        local object= newPart(scene, name, size, cframe, color or stoneDark, material or Enum.Material.Slate, transparency or 0, className)object.CanCollide= false object.CanTouch= false object.CanQuery= queryable~= false object.CastShadow= shadow~= false
        return object
    end
    local function decor(name, size, cframe, color, material, transparency, className)
        return makePart(name, size, cframe, color, material, transparency, className, false, false)
    end
    local function rounded(name, size, cframe, color, queryable, shadow)
        local object= makePart(name, size, cframe, color, Enum.Material.Slate,0, nil, queryable, shadow)object.Shape= Enum.PartType.Ball
        return object
    end
    local function lightAt(name, position, color, range, brightness, phase)
        local anchor= decor(name.."_Anchor", Vector3.new(0.16,0.16,0.16), CFrame.new(position), color, Enum.Material.Neon,1)
        local light= create("PointLight", anchor,{Color= color, Range= range, Brightness= brightness, Shadows= false,})
        if phase then
            abyss.StructurePulseLights[#abyss.StructurePulseLights+ 1]={Light= light, BaseRange= range, BaseBrightness= brightness, Phase= phase,}
        end
    return light
    end
    local function addCollider(x, z, radius)abyss.StructureColliders[#abyss.StructureColliders+ 1]={Center= Vector2.new(x, z), Radius= radius,}
    end
    local function column(name, position, height, broken, phase)
        local base= makePart(name.."_Base", Vector3.new(9,2.2,9), CFrame.new(position.X,1.1, position.Z)* CFrame.Angles(0, phase or 0,0), stoneWet, Enum.Material.Slate,0, nil, true, true)
        local shaftHeight= broken and height* 0.68 or height
        local shaft= makePart(name.."_Shaft", Vector3.new(5.4, shaftHeight,5.4), CFrame.new(position.X,2.2+ shaftHeight* 0.5, position.Z)* CFrame.Angles(math.rad(broken and 2.5 or 0), phase or 0, math.rad(broken and- 2 or 0)), stoneMid, Enum.Material.Slate,0, nil, true, true)
        local capital= makePart(name.."_Capital", Vector3.new(9.5,2.5,9.5), CFrame.new(position.X,2.2+ shaftHeight+ 1.25, position.Z)* CFrame.Angles(math.rad(broken and 4 or 0), phase or 0, math.rad(broken and- 3 or 0)), stoneEdge, Enum.Material.Slate,0, nil, true, true)addCollider(position.X, position.Z,4.4)
        if broken then
            local chunk= makePart(name.."_BrokenChunk", Vector3.new(6.5,3.8,5.8), CFrame.new(position.X+ math.cos(phase or 0)* 5.5,1.8, position.Z+ math.sin(phase or 0)* 5.5)* CFrame.Angles(math.rad(17),(phase or 0)+ 0.7, math.rad(- 11)), stoneMid, Enum.Material.Slate,0,"WedgePart", true, true)
        end
    end
    local function rubble(name, center, count, radius)
        for index= 1, count do
            local angle= index* 2.19
            local distance= radius*(0.22+(index% 5)* 0.13)
            local size= 0.7+(index% 5)* 0.35 rounded(name.."_"..index, Vector3.new(size* 1.35, size* 0.78, size), CFrame.new(center.X+ math.cos(angle)* distance, center.Y+ size* 0.24, center.Z+ math.sin(angle)* distance)* CFrame.Angles(index* 0.23, index* 0.57, index* 0.19), index% 4== 0 and stoneWet or stoneMid, false, false)
        end
    end
    local function crystalCluster(name, center, count, height, tint, phase)
        for index= 1, count do
            local angle=(index/ count)* math.pi* 2+ index* 0.37
            local distance= 0.9+(index% 3)* 0.8
            local crystalHeight= height*(0.48+(index% 4)* 0.13)
            local crystal= makePart(name.."_"..index, Vector3.new(0.72+(index% 2)* 0.24, crystalHeight,0.68+(index% 3)* 0.17), CFrame.new(center.X+ math.cos(angle)* distance, center.Y+ crystalHeight* 0.44, center.Z+ math.sin(angle)* distance)* CFrame.Angles(math.rad(math.sin(angle)* 10), angle, math.rad(math.cos(angle)* 8)), tint, index% 4== 0 and Enum.Material.Neon or Enum.Material.Glass, index% 4== 0 and 0.43 or 0.56,"WedgePart", false, false)registerAccent(crystal, index% 2== 0 and "pale" or "accent")abyss.CaveCrystals[#abyss.CaveCrystals+ 1]={Part= crystal, BaseTransparency= crystal.Transparency, Phase= phase+ index* 0.83,}
        end
    lightAt(name.."_Glow", center+ Vector3.new(0,3.2,0), tint,18,0.56, phase)
    end
    local function mushroomCluster(name, center, count, radius, phase)
        for index= 1, count do
            local angle= index* 2.31
            local distance= radius*(0.25+(index% 4)* 0.18)
            local stemHeight= 0.8+(index% 3)* 0.38
            local basePosition= Vector3.new(center.X+ math.cos(angle)* distance, center.Y, center.Z+ math.sin(angle)* distance)
            local stem= cylinderBetween(scene, name.."_Stem_"..index, basePosition, basePosition+ Vector3.new(math.sin(index)* 0.08, stemHeight, math.cos(index)* 0.08),0.12+(index% 2)* 0.04, Color3.fromRGB(135,115,145), Enum.Material.SmoothPlastic,0.2)stem.CanCollide= false stem.CanTouch= false stem.CanQuery= false stem.CastShadow= false
            local cap= decor(name.."_Cap_"..index, Vector3.new(0.72+(index% 3)* 0.24,0.28+(index% 2)* 0.08,0.72+(index% 3)* 0.24), CFrame.new(basePosition+ Vector3.new(0, stemHeight,0))* CFrame.Angles(math.rad(index% 2== 0 and 6 or- 5), index* 0.42, math.rad(index% 3== 0 and 4 or- 3)), index% 3== 0 and purplePale or purple, Enum.Material.Neon,0.34)cap.Shape= Enum.PartType.Ball
        end
    lightAt(name.."_Glow", center+ Vector3.new(0,1.3,0), purple,11,0.32, phase)
    end
    makePart("SanctuaryFloor", Vector3.new(238,4,278), CFrame.new(0,- 2,0), stoneDark, Enum.Material.Slate,0, nil, true, true)abyss.FloorTopY= 0
    local northOpeningWidth= 18
    local northSideWidth=(240- northOpeningWidth)* 0.5
    for sideIndex, sideSign in ipairs({- 1,1}) do
        makePart("NorthBackingWallSide_"..sideIndex, Vector3.new(northSideWidth,86,12), CFrame.new(sideSign*(northOpeningWidth+ northSideWidth)* 0.5,39,- 132), stoneDeep, Enum.Material.Slate,0, nil, true, false)
    end
    makePart("NorthBackingWallLintel", Vector3.new(northOpeningWidth,63,12), CFrame.new(0,50.5,- 132), stoneDeep, Enum.Material.Slate,0, nil, true, false)makePart("SouthBackingWall", Vector3.new(240,86,12), CFrame.new(0,39,132), stoneDeep, Enum.Material.Slate,0, nil, true, false)makePart("WestBackingWall", Vector3.new(12,86,278), CFrame.new(- 112,39,0), stoneDeep, Enum.Material.Slate,0, nil, true, false)makePart("EastBackingWall", Vector3.new(12,86,278), CFrame.new(112,39,0), stoneDeep, Enum.Material.Slate,0, nil, true, false)
    local buttressCount= compact and 12 or 18
    for index= 1, buttressCount do
        local angle=((index- 1)/ buttressCount)* math.pi* 2
        local x= math.cos(angle)* 101
        local z= math.sin(angle)* 119
        local yaw= math.atan2(- x,- z)
        local width= 12+(index% 3)* 2
        local height= 43+(index% 4)* 5 makePart("WallButtress_"..index, Vector3.new(width, height,12), CFrame.new(x, height* 0.47, z)* CFrame.Angles(math.rad(index% 2== 0 and 2 or- 2), yaw, math.rad(index% 3== 0 and 2 or- 2)), index% 4== 0 and stoneWet or stoneDark, Enum.Material.Slate,0,"WedgePart", true, index<= 12)
        local upper= makePart("WallUpperBlock_"..index, Vector3.new(21+(index% 3)* 3,13+(index% 2)* 3,16+(index% 4)* 2), CFrame.new(x* 0.98,53+(index% 3)* 4, z* 0.98)* CFrame.Angles(math.rad(index% 2== 0 and 6 or- 6), yaw, math.rad(index% 3== 0 and 4 or- 4)), index% 3== 0 and stoneMid or stoneDark, Enum.Material.Slate,0, nil, true, index<= 9)
    end
    makePart("SanctuaryRoofSeal", Vector3.new(238,12,278), CFrame.new(0,87,0), stoneDeep, Enum.Material.Slate,0, nil, true, false)
    local vaultCenter= Vector3.new(0,82,- 10)
    local ribCount= compact and 10 or 16
    for index= 1, ribCount do
        local angle=((index- 1)/ ribCount)* math.pi* 2
        local endPoint= Vector3.new(math.cos(angle)* 96,58+(index% 3)* 3, math.sin(angle)* 112)
        local midpoint= Vector3.new(math.cos(angle)* 50,75+(index% 2)* 2, math.sin(angle)* 58- 5)
        local ribA= cylinderBetween(scene,"VaultRibA_"..index, vaultCenter, midpoint,2.2, index% 4== 0 and stoneWet or stoneDark, Enum.Material.Slate,0)ribA.CanCollide= false ribA.CanTouch= false ribA.CanQuery= true ribA.CastShadow= index<= 10
        local ribB= cylinderBetween(scene,"VaultRibB_"..index, midpoint, endPoint,2.45, index% 4== 0 and stoneWet or stoneDark, Enum.Material.Slate,0)ribB.CanCollide= false ribB.CanTouch= false ribB.CanQuery= true ribB.CastShadow= index<= 10
    end
    local roofPanelCount= compact and 10 or 16
    for index= 1, roofPanelCount do
        local angle=((index- 1)/ roofPanelCount)* math.pi* 2
        local radius= 61
        local x= math.cos(angle)* radius
        local z= math.sin(angle)* radius- 8 makePart("VaultPanel_"..index, Vector3.new(42+(index% 3)* 5,9+(index% 2)* 2,48+(index% 4)* 4), CFrame.new(x,74+(index% 3)* 2.5, z)* CFrame.Angles(math.rad(index% 2== 0 and 7 or- 7), angle+ math.pi* 0.5, math.rad(index% 3== 0 and 4 or- 4)), index% 4== 0 and stoneMid or stoneDark, Enum.Material.Slate,0, nil, true, false)
    end
    local oculusRing= makePart("VaultOculusRing", Vector3.new(2.4,23,23), CFrame.new(vaultCenter)* CFrame.Angles(0,0, math.pi* 0.5), stoneEdge, Enum.Material.Slate,0, nil, true, true)oculusRing.Shape= Enum.PartType.Cylinder
    local oculusGlow= decor("VaultOculusGlow", Vector3.new(0.16,18,18), CFrame.new(vaultCenter- Vector3.new(0,1.4,0))* CFrame.Angles(0,0, math.pi* 0.5), accent:Lerp(waterBright,0.56), Enum.Material.Neon,0.9)oculusGlow.Shape= Enum.PartType.Cylinder registerAccent(oculusGlow,"pale")
    local entranceVoid= decor("EntranceVoid", Vector3.new(30,34,1.1), CFrame.new(0,17,126), Color3.fromRGB(1,3,5), Enum.Material.SmoothPlastic,0.01)entranceVoid.Shape= Enum.PartType.Ball
    local archSegments= compact and 8 or 12
    local previous= Vector3.new(- 18,8,124)
    for index= 1, archSegments do
        local t= index/ archSegments
        local point= Vector3.new(- 18+ 36* t,8+ math.sin(t* math.pi)* 27,124)
        local segment= cylinderBetween(scene,"EntranceArch_"..index, previous, point,2.1, index% 3== 0 and stoneWet or stoneDark, Enum.Material.Slate,0)segment.CanCollide= false segment.CanTouch= false segment.CanQuery= true segment.CastShadow= index<= 8 previous= point
    end
    local causewayCount= compact and 13 or 20
    for index= 1, causewayCount do
        local alpha=(index- 1)/ math.max(1, causewayCount- 1)
        local z= 107+(- 9- 107)* alpha
        local x= math.sin(alpha* math.pi* 1.7)* 2.4 makePart("EntranceCauseway_"..index, Vector3.new(12.5+(index% 3)* 1.1,0.72+(index% 2)* 0.12,7.2+(index% 4)* 0.65), CFrame.new(x,0.14, z)* CFrame.Angles(math.rad((index% 3- 1)* 0.6), math.rad(math.sin(index)* 4), math.rad(index% 2== 0 and 0.5 or- 0.5)), index% 3== 0 and stoneWet or stoneEdge, Enum.Material.Slate,0, nil, false, index<= 13)
    end
    local basinCenter= Vector3.new(0,0,- 24)
    local basin= decor("SanctuaryBasin", Vector3.new(0.22,72,62), CFrame.new(basinCenter.X,0.1, basinCenter.Z)* CFrame.Angles(0,0, math.pi* 0.5), water, Enum.Material.Glass,0.52)basin.Shape= Enum.PartType.Cylinder
    local basinGlow= decor("SanctuaryBasinGlow", Vector3.new(0.055,69,59), CFrame.new(basinCenter.X,0.13, basinCenter.Z)* CFrame.Angles(0,0, math.pi* 0.5), waterBright, Enum.Material.Neon,0.94)basinGlow.Shape= Enum.PartType.Cylinder
    local curbCount= compact and 18 or 28
    for index= 1, curbCount do
        local angle=((index- 1)/ curbCount)* math.pi* 2
        local x= basinCenter.X+ math.cos(angle)* 37
        local z= basinCenter.Z+ math.sin(angle)* 32 makePart("BasinCurb_"..index, Vector3.new(8.5,1.15,3.2), CFrame.new(x,0.52, z)* CFrame.Angles(0,- angle,0), index% 4== 0 and stoneWet or stoneMid, Enum.Material.Slate,0,"WedgePart", false, index<= 18)
    end
    local causeways={{Center= Vector3.new(0,0.42,2), Size= Vector3.new(11,0.82,50), Yaw= 0},{Center= Vector3.new(0,0.42,- 50), Size= Vector3.new(11,0.82,32), Yaw= 0},{Center= Vector3.new(- 24,0.42,- 24), Size= Vector3.new(38,0.82,10), Yaw= 0},{Center= Vector3.new(24,0.42,- 24), Size= Vector3.new(38,0.82,10), Yaw= 0},}
    for index, info in ipairs(causeways) do
        makePart("BasinCauseway_"..index, info.Size, CFrame.new(info.Center)* CFrame.Angles(0, info.Yaw,0), index% 2== 0 and stoneWet or stoneMid, Enum.Material.Slate,0, nil, false, true)
    end
    rounded("SanctuaryAltarIsland", Vector3.new(27,4.4,23), CFrame.new(0,- 0.3, basinCenter.Z), stoneWet, true, true)rounded("SanctuaryAltarStep", Vector3.new(17,2.2,13), CFrame.new(0,1.0, basinCenter.Z), stoneEdge, true, true)makePart("SanctuaryAltarCore", Vector3.new(4.4,6.2,4.4), CFrame.new(0,4.8, basinCenter.Z), metalDark, Enum.Material.Metal,0, nil, true, true)
    local altarRing= decor("AltarEnergyRing", Vector3.new(0.16,13.5,13.5), CFrame.new(0,0.17, basinCenter.Z)* CFrame.Angles(0,0, math.pi* 0.5), accent, Enum.Material.Neon,0.72)altarRing.Shape= Enum.PartType.Cylinder registerAccent(altarRing,"warm")abyss.AltarRing= altarRing
    local symbol= buildAbyssSymbol(scene)abyss.SSymbol= symbol
    abyss.SSymbolBase= CFrame.new(0,13.5, basinCenter.Z)pcall( function()symbol:PivotTo(abyss.SSymbolBase)
    end)abyss.SymbolLight= lightAt("SanctuaryAltar", Vector3.new(0,10.3, basinCenter.Z+ 1), accent,38,1.0,1.4)registerAccent(abyss.SymbolLight,"warm")addCollider(0, basinCenter.Z,7.5)
    local columnCount= compact and 8 or 12
    for index= 1, columnCount do
        local angle=((index- 1)/ columnCount)* math.pi* 2
        local x= math.cos(angle)* 62
        local z= basinCenter.Z+ math.sin(angle)* 54 column("CourtColumn_"..index, Vector3.new(x,0, z),28+(index% 3)* 3, index% 4== 0 or index% 7== 0, angle)
        if index% 3== 0 then
            rubble("ColumnRubble_"..index, Vector3.new(x,0, z), compact and 3 or 6,7)
        end
    end
    local waterfallPosition= Vector3.new(0,0,- 108)abyss.WaterfallPosition= waterfallPosition
    local shrineOpeningWidth= 18
    local shrineSideWidth=(62- shrineOpeningWidth)* 0.5
    for sideIndex, sideSign in ipairs({- 1,1}) do
        makePart("WaterfallShrineWallSide_"..sideIndex, Vector3.new(shrineSideWidth,70,13), CFrame.new(sideSign*(shrineOpeningWidth+ shrineSideWidth)* 0.5,32, waterfallPosition.Z- 5), stoneDark, Enum.Material.Slate,0, nil, true, true)
    end
    makePart("WaterfallShrineWallLintel", Vector3.new(shrineOpeningWidth,49,13), CFrame.new(0,42.5, waterfallPosition.Z- 5), stoneDark, Enum.Material.Slate,0, nil, true, true)
    local shrinePillars={- 28,28}
    for index, x in ipairs(shrinePillars) do
        column("WaterfallShrineColumn_"..index, Vector3.new(x,0, waterfallPosition.Z- 1),43, false, index* 0.2)
    end
    local recess= decor("WaterfallPassageShadow", Vector3.new(17.4,18.2,0.42), CFrame.new(0,9, waterfallPosition.Z+ 1), Color3.fromRGB(3,10,13), Enum.Material.Glass,0.68)
    local stripCount= compact and 5 or 9
    local totalWidth= compact and 18 or 28
    for index= 1, stripCount do
        local offset=- totalWidth* 0.5+ totalWidth*((index- 0.5)/ stripCount)
        local width= totalWidth/ stripCount+ 0.9
        local strip= decor("ShrineWaterfall_"..index, Vector3.new(width,60+(index% 3)* 1.6,0.42), CFrame.new(waterfallPosition.X+ offset,31.5+(index% 2)* 0.4, waterfallPosition.Z+ 2)* CFrame.Angles(math.rad(index% 2== 0 and 0.8 or- 0.8),0, math.rad(index% 3== 0 and 0.5 or- 0.35)), index% 3== 0 and waterBright or water, index% 3== 0 and Enum.Material.Neon or Enum.Material.Glass, index% 3== 0 and 0.67 or 0.42)abyss.WaterfallStrips[#abyss.WaterfallStrips+ 1]={Part= strip, Base= strip.CFrame, Phase= index* 0.71, BaseTransparency= strip.Transparency, Speed= 0.49+ index* 0.04, WorldScale= 1,}
    end
    local waterfallPool= decor("ShrineWaterfallPool", Vector3.new(0.24,48,32), CFrame.new(0,0.13, waterfallPosition.Z+ 10)* CFrame.Angles(0,0, math.pi* 0.5), water, Enum.Material.Glass,0.48)waterfallPool.Shape= Enum.PartType.Cylinder
    abyss.WaterfallPool= waterfallPool
    local stream= decor("ShrineWaterChannel", Vector3.new(13,0.18,54), CFrame.new(0,0.11,- 72), water, Enum.Material.Glass,0.6)
    local mistCount= compact and 7 or 13
    for index= 1, mistCount do
        local angle= index* 1.73
        local radius= 4+(index% 4)* 1.7
        local mist= decor("ShrineMist_"..index, Vector3.new(2.1+(index% 3)* 0.56,1.1+(index% 2)* 0.42,2.1+(index% 4)* 0.48), CFrame.new(math.cos(angle)* radius,0.76+(index% 3)* 0.38, waterfallPosition.Z+ 10+ math.sin(angle)* radius* 0.67), Color3.fromRGB(195,226,233), Enum.Material.SmoothPlastic,0.74)mist.Shape= Enum.PartType.Ball abyss.WaterfallMist[#abyss.WaterfallMist+ 1]={Part= mist, Base= mist.Position, Phase= index* 0.83, Speed= 0.42+(index% 4)* 0.075, Radius= 1.5+(index% 3)* 0.43, WorldScale= 1,}
    end
    local ringCount= compact and 3 or 6
    for index= 1, ringCount do
        local ring= decor("ShrineRipple_"..index, Vector3.new(0.07,4,3), CFrame.new(0,0.22, waterfallPosition.Z+ 10)* CFrame.Angles(0,0, math.pi* 0.5), waterBright, Enum.Material.Neon,0.8)ring.Shape= Enum.PartType.Cylinder abyss.PoolRings[#abyss.PoolRings+ 1]={Part= ring, Phase=(index- 1)/ ringCount, WorldScale= 1,}
    end
    makePart("InvisibleBarrier", Vector3.new(20, 34, 7), CFrame.new(0, 17, waterfallPosition.Z - 8), Color3.fromRGB(26, 32, 38), Enum.Material.SmoothPlastic, 1)
        abyss.WaterfallLight= lightAt("ShrineWaterfall", Vector3.new(0,30, waterfallPosition.Z+ 11), waterBright,88,1.72,2.8)lightAt("ShrinePoolBounce", Vector3.new(0,6, waterfallPosition.Z+ 13), Color3.fromRGB(96,190,211),47,0.76, nil)crystalCluster("EntranceCrystalGarden", Vector3.new(- 33,0,79), compact and 4 or 7,7, accent:Lerp(waterBright,0.52),0.8)crystalCluster("WestCrystalGarden", Vector3.new(- 77,0,- 33), compact and 5 or 9,9, accent:Lerp(waterBright,0.4),1.9)crystalCluster("EastCrystalGarden", Vector3.new(78,0,- 55), compact and 5 or 9,9, Color3.fromRGB(112,221,238),3.1)mushroomCluster("EntranceMushrooms", Vector3.new(28,0.1,74), compact and 4 or 7,4.2,1.1)mushroomCluster("CourtMushrooms", Vector3.new(- 47,0.1,21), compact and 5 or 9,5.3,2.3)mushroomCluster("WaterfallMushrooms", Vector3.new(35,0.1,- 91), compact and 4 or 8,4.8,3.7)
    abyss.SonicDisplay = addSonicExeDisplay(scene, 0, Vector3.new(40, 0, -96), "SonicEXE_Waterfall", math.pi, 0, "pivot")
    local moteCount= compact and 9 or 18
    for index= 1, moteCount do
        local x=- 70+((index* 37)% 141)
        local z=- 96+((index* 61)% 205)
        local y= 7+(index% 6)* 3.3
        local tint= index% 3== 0 and purplePale or accent:Lerp(waterBright,0.52)
        local mote= decor("SanctuaryMote_"..index, Vector3.new(0.12+(index% 2)* 0.05,0.12+(index% 2)* 0.05,0.12+(index% 2)* 0.05), CFrame.new(x, y, z), tint, Enum.Material.Neon,0.18)abyss.CaveMotes[#abyss.CaveMotes+ 1]={Part= mote, Base= Vector3.new(x, y, z), Phase= index* 1.27, Radius= 0.45+(index% 4)* 0.18, Speed= 0.25+(index% 3)* 0.08, BaseTransparency= mote.Transparency,}
    end
    local dripData={{- 58,70,- 73,0.76},{- 29,73,- 8,0.92},{16,72,36,0.82},{53,68,- 77,1.01},{77,67,17,0.72},{- 74,68,57,0.87},{5,74,- 104,0.96},{64,69,83,0.78},}
    local dripLimit= compact and 4 or#dripData
    for index= 1, dripLimit do
        local info= dripData[index]
        local droplet= decor("SanctuaryDrip_"..index, Vector3.new(0.12,0.48,0.12), CFrame.new(info[1], info[2], info[3]), waterBright, Enum.Material.Neon,0.38)abyss.CaveDrips[#abyss.CaveDrips+ 1]={Part= droplet, X= info[1], TopY= info[2], Z= info[3], Speed= info[4], Phase= index* 1.91, WorldScale= 1,}
    end
    lightAt("EntranceFill", Vector3.new(0,24,89), Color3.fromRGB(153,169,178),66,0.78, nil)lightAt("CourtFill", Vector3.new(- 25,29,- 16), Color3.fromRGB(116,139,151),74,0.62, nil)lightAt("VaultFill", Vector3.new(17,62,- 16), Color3.fromRGB(94,121,133),79,0.44, nil)lightAt("WestGalleryFill", Vector3.new(- 69,25,- 19), Color3.fromRGB(84,105,118),55,0.38, nil)lightAt("EastGalleryFill", Vector3.new(69,25,- 33), Color3.fromRGB(82,108,121),55,0.38, nil)abyss.CaveEllipse={Center= Vector2.new(0,0), RadiusX= 104, RadiusZ= 119,}
    abyss.CaveBounds={MinX=- 107, MaxX= 107, MinZ=- 121, MaxZ= 121,}
    abyss.CameraBounds={MinX=- 112, MaxX= 112, MinY= 1.15, MaxY= 84, MinZ=- 128, MaxZ= 129,}
    local params= RaycastParams.new()params.FilterType= Enum.RaycastFilterType.Exclude params.IgnoreWater= true
    abyss.CameraRaycastParams= params
    end

    local function buildCaveWorld()
        if abyss.WorldBuilt and abyss.AbyssScene then
            return abyss.AbyssScene
        end
        abyss.BuildPartCount = 0
        local camera = workspace.CurrentCamera
        local viewportSize = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local measuredFps = tonumber(HubState.PerformanceGovernor and HubState.PerformanceGovernor.FPS) or 0
        abyss.CompactDevice = UIS.TouchEnabled == true or math.min(viewportSize.X, viewportSize.Y) <= 720 or (measuredFps > 0 and measuredFps < 42)
        abyss.CaveScale = 1
        abyss.WorldScale = 1
        buildAbyssScene()
        if abyss.AbyssScene then
            local northSeal = newPart(
                abyss.AbyssScene, "NorthOpeningSeal",
                Vector3.new(20, 20, 4),
                CFrame.new(0, 9.5, -137),
                Color3.fromRGB(17, 22, 27), Enum.Material.Slate, 0
            )
            northSeal.CanCollide = true
        end
        abyss.WorldBuilt = true
        applyAccent()
        return abyss.AbyssScene
    end

    local function animate(duration, callback, token, easing)
        local started = os.clock()
        while isAlive(token) do
            local alpha = math.clamp((os.clock() - started) / math.max(0.001, duration), 0, 1)
            callback((easing or smootherstep)(alpha), alpha)
            if alpha >= 1 then return true end
            RunService.RenderStepped:Wait()
        end
        return false
    end

    local function tweenAndWait(object, duration, properties, style, direction, token)
        if not object or not object.Parent then return false end
        local tweenObject = TweenService:Create(object, TweenInfo.new(
            duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out
        ), properties)
        tweenObject:Play()
        local deadline = os.clock() + duration + 0.15
        while os.clock() < deadline do
            if token and not isAlive(token) then
                pcall(function() tweenObject:Cancel() end)
                return false
            end
            if tweenObject.PlaybackState == Enum.PlaybackState.Completed then return true end
            RunService.Heartbeat:Wait()
        end
        return true
    end

    local function playPortalSound(speed, volume)
        local sound = create("Sound", SoundService, {
            Name = "__SemysPortalSFX__", SoundId = PORTAL_SOUND,
            Volume = volume or 0.16, PlaybackSpeed = speed or 0.58,
        })
        pcall(function() sound:Play() end)
        task.delay(2.5, function() safeDestroy(sound) end)
    end

    resetInputState = function()
        abyss.JumpQueued = false
    end

    local function reportAbyssError(phase, message)
        local phaseText = tostring(phase or "unknown")
        local messageText = tostring(message or "未知错误")
        abyss.LastError = phaseText .. ": " .. messageText
        pcall(function() warn("[SEMYS][" .. phaseText .. "] " .. messageText) end)
        pcall(function() notify("SEMYS", "错误 " .. phaseText .. ": " .. messageText) end)
    end

    local function setOpeningPhase(text)
        abyss.OpeningPhase = tostring(text or "opening")
    end

    local function applyStarryNightSky()
        return false
    end
    local function restoreOriginalSky()
    end

    local function captureSnapshot()
        local camera = workspace.CurrentCamera
        abyss.Snapshot = {
            Camera = camera,
            CameraType = camera and camera.CameraType or nil,
            CameraSubject = camera and camera.CameraSubject or nil,
            CameraFieldOfView = camera and camera.FieldOfView or nil,
            CameraCFrame = camera and camera.CFrame or nil,
            MouseBehavior = UIS.MouseBehavior,
            MouseIconEnabled = UIS.MouseIconEnabled,
            TopBarEnabled = gui and gui.Enabled,
            MainGuiEnabled = HubState.MainHubScreenGui and HubState.MainHubScreenGui.Enabled,
            PhoneGuiEnabled = HubState.Phone and HubState.Phone.RootGui and HubState.Phone.RootGui.Enabled,
            MusicSound = typeof(HubState.musicSound) == "Instance" and HubState.musicSound or nil,
            MusicVolume = typeof(HubState.musicSound) == "Instance" and HubState.musicSound.Volume or nil,
            Character = localPlayer and localPlayer.Character or nil,
            CharacterPivot = localPlayer and localPlayer.Character and localPlayer.Character:GetPivot() or nil,
            Root = localPlayer and localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") or nil,
            RootLinearVelocity = localPlayer and localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") and localPlayer.Character.HumanoidRootPart.AssemblyLinearVelocity or nil,
            RootAngularVelocity = localPlayer and localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") and localPlayer.Character.HumanoidRootPart.AssemblyAngularVelocity or nil,
        }
    end

    local function lowerMusic()
        local snapshot = abyss.Snapshot
        local sound = snapshot and snapshot.MusicSound
        if sound and sound.Parent and tonumber(snapshot.MusicVolume) then
            pcall(function()
                TweenService:Create(sound, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
                    Volume = math.max(0.015, snapshot.MusicVolume * 0.24),
                }):Play()
            end)
        end
    end

    local function restoreSnapshot()
        local snapshot = abyss.Snapshot
        if type(snapshot) ~= "table" then return end
        pcall(function() UIS.MouseBehavior = snapshot.MouseBehavior or Enum.MouseBehavior.Default end)
        pcall(function() UIS.MouseIconEnabled = snapshot.MouseIconEnabled ~= false end)
        pcall(function()
            local character = localPlayer and localPlayer.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if character and character == snapshot.Character and snapshot.CharacterPivot then
                if root then
                    root.Anchored = true
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                end
                character:PivotTo(snapshot.CharacterPivot)
                RunService.Heartbeat:Wait()
                if root and root.Parent then
                    root.Anchored = false
                    root.AssemblyLinearVelocity = typeof(snapshot.RootLinearVelocity) == "Vector3" and snapshot.RootLinearVelocity or Vector3.zero
                    root.AssemblyAngularVelocity = typeof(snapshot.RootAngularVelocity) == "Vector3" and snapshot.RootAngularVelocity or Vector3.zero
                end
            end
        end)
        pcall(function()
            if gui and gui.Parent then gui.Enabled = snapshot.TopBarEnabled ~= false end
        end)
        pcall(function()
            if HubState.MainHubScreenGui and HubState.MainHubScreenGui.Parent and snapshot.MainGuiEnabled ~= nil then
                HubState.MainHubScreenGui.Enabled = snapshot.MainGuiEnabled
            end
        end)
        pcall(function()
            local phoneGui = HubState.Phone and HubState.Phone.RootGui
            if phoneGui and phoneGui.Parent and snapshot.PhoneGuiEnabled ~= nil then
                phoneGui.Enabled = snapshot.PhoneGuiEnabled
            end
        end)
        local sound = snapshot.MusicSound
        if sound and sound.Parent and tonumber(snapshot.MusicVolume) then
            pcall(function()
                TweenService:Create(sound, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
                    Volume = snapshot.MusicVolume,
                }):Play()
            end)
        end
        local camera = workspace.CurrentCamera
        if camera then
            pcall(function()
                camera.FieldOfView = snapshot.CameraFieldOfView or camera.FieldOfView
                camera.CameraType = snapshot.CameraType or Enum.CameraType.Custom
                if snapshot.CameraType == Enum.CameraType.Scriptable and snapshot.CameraCFrame then
                    camera.CFrame = snapshot.CameraCFrame
                else
                    local character = localPlayer and localPlayer.Character
                    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                    if humanoid then
                        camera.CameraSubject = humanoid
                    elseif snapshot.CameraSubject then
                        camera.CameraSubject = snapshot.CameraSubject
                    end
                end
            end)
        end
        abyss.Snapshot = nil
    end

    local function setHubVisibility(hidden)
        pcall(function() if gui and gui.Parent then gui.Enabled = not hidden end end)
        pcall(function()
            if HubState.MainHubScreenGui and HubState.MainHubScreenGui.Parent then
                local snapshot = abyss.Snapshot
                local wasVisible = snapshot and snapshot.MainGuiEnabled ~= false
                HubState.MainHubScreenGui.Enabled = not hidden and wasVisible
            end
        end)
        pcall(function()
            local phoneGui = HubState.Phone and HubState.Phone.RootGui
            if phoneGui and phoneGui.Parent then phoneGui.Enabled = false end
        end)
        if type(HubState.SignalGuiVisibilityChanged) == "function" then
            pcall(HubState.SignalGuiVisibilityChanged)
        end
    end

    local function getNativePlayerControls()
        if abyss.PlayerControls then return abyss.PlayerControls end
        local playerScripts = localPlayer and localPlayer:FindFirstChildOfClass("PlayerScripts")
        local playerModuleObject = playerScripts and playerScripts:FindFirstChild("PlayerModule")
        if not playerModuleObject then return nil end
        local okModule, playerModule = pcall(require, playerModuleObject)
        if not okModule or type(playerModule) ~= "table" or type(playerModule.GetControls) ~= "function" then return nil end
        local okControls, controls = pcall(function() return playerModule:GetControls() end)
        if not okControls or not controls then return nil end
        abyss.PlayerModule = playerModule
        abyss.PlayerControls = controls
        return controls
    end

    local function sinkCharacterControls()
        getNativePlayerControls()
        local character = localPlayer and localPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not character or not humanoid or not root then return end
        local snapshot = abyss.RealControlSnapshot
        if type(snapshot) ~= "table" or snapshot.Character ~= character then
            snapshot = {
                Character = character, Humanoid = humanoid, Root = root,
                RootAnchored = root.Anchored, RootCFrame = root.CFrame,
                RootLinearVelocity = root.AssemblyLinearVelocity,
                RootAngularVelocity = root.AssemblyAngularVelocity,
                AutoRotate = humanoid.AutoRotate, Jump = humanoid.Jump,
            }
            abyss.RealControlSnapshot = snapshot
        end
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            root.Anchored = true
            humanoid.AutoRotate = false
            humanoid.Jump = false
            humanoid:Move(Vector3.zero, false)
        end)
    end

    local function releaseCharacterControls()
        local snapshot = abyss.RealControlSnapshot
        abyss.RealControlSnapshot = nil
        if type(snapshot) == "table" then
            local humanoid = snapshot.Humanoid
            local root = snapshot.Root
            if root and root.Parent then
                pcall(function()
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                    root.Anchored = snapshot.RootAnchored == true
                end)
            end
            if humanoid and humanoid.Parent then
                pcall(function()
                    humanoid.AutoRotate = snapshot.AutoRotate ~= false
                    humanoid.Jump = false
                    humanoid:Move(Vector3.zero, false)
                end)
            end
        end
        abyss.NativeMoveVector = Vector3.zero
    end

    local function buildGui()
        if abyss.Built and abyss.Gui and abyss.Gui.Parent then return true end
        local playerGui = localPlayer:FindFirstChild("PlayerGui") or localPlayer:WaitForChild("PlayerGui")
        local screenGui = create("ScreenGui", playerGui, {
            Name = "SemysAbyssGui",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            Enabled = false,
            DisplayOrder = 2147000101,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        abyss.Gui = screenGui
        abyss.CachedRoots[#abyss.CachedRoots + 1] = screenGui

        local fade = create("Frame", screenGui, {
            Name = "TransitionFade", Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = BLACK, BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 40,
        })
        abyss.Fade = fade

        local flash = create("Frame", screenGui, {
            Name = "PortalFlash", Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = currentAccent(), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 41,
        })
        registerAccent(flash, "pale")
        abyss.Flash = flash

        local exitButton = create("TextButton", screenGui, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -18, 0, 16),
            Size = UDim2.fromOffset(112, 40),
            BackgroundColor3 = Color3.fromRGB(10, 7, 14),
            BackgroundTransparency = 0.12,
            BorderSizePixel = 0, AutoButtonColor = false,
            Font = Enum.Font.GothamBold,
            Text = "滚回你那无聊的游戏去", TextColor3 = WHITE, TextSize = 12,
            Visible = false, ZIndex = 20,
        })
        addCorner(exitButton, 12)
        registerAccent(addStroke(exitButton, currentAccent(), 1.1, 0.28), "accent")
        abyss.ExitButton = exitButton

        local hint = create("TextLabel", screenGui, {
            Name = "SemysAbyssHint",
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, -20),
            Size = UDim2.new(0.7, 0, 0, 24),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Font = Enum.Font.GothamMedium,
            Text = "点击右上角的按钮即可返回",
            TextColor3 = Color3.fromRGB(160, 151, 164),
            TextSize = 11,
            TextTransparency = 1,
            ZIndex = 10,
        })
        abyss.Hint = hint

        connectPermanent(exitButton.MouseEnter, function()
            exitButton.BackgroundColor3 = Color3.fromRGB(22, 10, 20)
        end)
        connectPermanent(exitButton.MouseLeave, function()
            exitButton.BackgroundColor3 = Color3.fromRGB(10, 7, 14)
        end)
        connectPermanent(exitButton.MouseButton1Click, function()
            if type(HubState.CloseSemysAbyss) == "function" then
                HubState.CloseSemysAbyss(abyss.Transitioning and not abyss.Active)
            end
        end)

        abyss.Built = true
        return true
    end

    local function buildPortal()
        if abyss.PortalOuter and abyss.PortalOuter.Parent ~= nil then return end
        if abyss.PortalOuter then return end
        local segmentCount = 20
        local radiusOuter = 4.55
        local radiusInner = 3.92
        local outer = create("Model", nil, { Name = "SemysAbyssPortalOuter" })
        local inner = create("Model", nil, { Name = "SemysAbyssPortalInner" })
        local rocks = create("Model", nil, { Name = "SemysAbyssPortalRocks" })
        abyss.CachedRoots[#abyss.CachedRoots + 1] = outer
        abyss.CachedRoots[#abyss.CachedRoots + 1] = inner
        abyss.CachedRoots[#abyss.CachedRoots + 1] = rocks

        for index = 1, segmentCount do
            local angle = ((index - 1) / segmentCount) * math.pi * 2
            local arc = (math.pi * 2 * radiusOuter / segmentCount) * 1.08
            local outerPart = newPart(
                outer, "OuterSegment",
                Vector3.new(arc, 0.36, 0.62),
                CFrame.new(math.cos(angle) * radiusOuter, math.sin(angle) * radiusOuter, 0)
                    * CFrame.Angles(0, 0, angle + math.pi * 0.5),
                currentAccent(), Enum.Material.Neon, 0.12
            )
            registerAccent(outerPart, "accent")

            local innerAngle = -angle + math.pi / segmentCount
            local innerPart = newPart(
                inner, "InnerSegment",
                Vector3.new(arc * 0.86, 0.28, 0.48),
                CFrame.new(math.cos(innerAngle) * radiusInner, math.sin(innerAngle) * radiusInner, 0.08)
                    * CFrame.Angles(0, 0, innerAngle + math.pi * 0.5),
                HOT_RED, Enum.Material.Neon, 0.18
            )
            if index % 3 == 0 then registerAccent(innerPart, "warm") end
        end

        local disc = newPart(
            nil, "PortalVoid",
            Vector3.new(0.32, 7.45, 7.45),
            CFrame.Angles(0, math.pi * 0.5, 0),
            Color3.fromRGB(1, 0, 4), Enum.Material.SmoothPlastic, 0.03
        )
        disc.Shape = Enum.PartType.Cylinder
        abyss.PortalCenter = disc
        abyss.CachedRoots[#abyss.CachedRoots + 1] = disc

        local portalLight = create("PointLight", disc, {
            Range = 18, Brightness = 1.25, Shadows = false, Color = currentAccent(),
        })
        registerAccent(portalLight, "warm")

        abyss.PortalRockData = {}
        local rockCount = 8
        for index = 1, rockCount do
            local angle = ((index - 1) / rockCount) * math.pi * 2 + 0.34
            local radius = 5.35 + (index % 2) * 0.45
            local localRotation = CFrame.Angles(angle * 0.3, angle, angle * 0.5)
            local localCFrame = CFrame.new(
                math.cos(angle) * radius,
                math.sin(angle) * radius,
                0.3
            ) * localRotation
            local rock = newPart(
                rocks, "PortalObsidian",
                Vector3.new(0.85 + (index % 3) * 0.2, 1.2 + (index % 2) * 0.35, 0.9),
                localCFrame,
                Color3.fromRGB(8, 8, 13), Enum.Material.Slate, 0
            )
            rock.CastShadow = true
            abyss.PortalRockData[index] = {
                Part = rock,
                BaseLocalCFrame = localCFrame,
                Radius = radius,
                BaseAngle = angle,
                Phase = index * 0.73,
                OrbitSpeed = 0.35 + (index % 4) * 0.08,
                BobSpeed = 1.2 + (index % 3) * 0.3,
                BobAmplitude = 0.4 + (index % 2) * 0.15,
            }
        end

        abyss.PortalOuter = outer
        abyss.PortalInner = inner
        abyss.PortalRocks = rocks
    end

    local function placeRocksAtPortalFrame()
        local portalFrame = abyss.PortalCFrame
        local rockData = abyss.PortalRockData
        if not portalFrame or not rockData then return end
        for _, data in ipairs(rockData) do
            local rock = data.Part
            if rock and rock.Parent then
                rock.CFrame = portalFrame * data.BaseLocalCFrame
            end
        end
    end

    local function startEntryPortalRockAnimation()
        connectActive(RunService.RenderStepped, function()
            if not abyss.PortalOuter or not abyss.PortalOuter.Parent then return end
            local portalFrame = abyss.PortalCFrame
            local rockData = abyss.PortalRockData
            if not portalFrame or not rockData then return end
            local now = os.clock()
            for _, data in ipairs(rockData) do
                local rock = data.Part
                if rock and rock.Parent then
                    local orbitAngle = data.BaseAngle + now * data.OrbitSpeed
                    local bob = math.sin(now * data.BobSpeed + data.Phase) * data.BobAmplitude
                    local basePos = data.BaseLocalCFrame.Position
                    local localPosition = Vector3.new(
                        math.cos(orbitAngle) * data.Radius,
                        math.sin(orbitAngle) * data.Radius + bob,
                        basePos.Z + math.sin(now * 0.8 + data.Phase) * 0.15
                    )
                    local localCFrame = CFrame.new(localPosition)
                        * CFrame.Angles(orbitAngle * 0.3, orbitAngle, orbitAngle * 0.5)
                    rock.CFrame = portalFrame * localCFrame
                end
            end
        end)
    end

    local function hideEntryPortal()
        pcall(function()
            if abyss.PortalOuter then abyss.PortalOuter.Parent = nil end
            if abyss.PortalInner then abyss.PortalInner.Parent = nil end
            if abyss.PortalRocks then abyss.PortalRocks.Parent = nil end
            if abyss.PortalCenter then abyss.PortalCenter.Parent = nil end
        end)
    end

    local function createWorkspaceReturnPortal(portalCFrame)
        safeDestroy(abyss.WorkspaceReturnPortal)
        abyss.WorkspaceReturnPortal = nil
        abyss.WorkspaceReturnPortalOuter = nil
        abyss.WorkspaceReturnPortalInner = nil
        abyss.WorkspaceReturnPortalRocks = nil
        abyss.WorkspaceReturnPortalCenter = nil

        local container = Instance.new("Model")
        container.Name = "__SemysWorkspaceReturnPortal__"
        container.Parent = abyss.WorkspaceCaveRoot or workspace

        local outer = Instance.new("Model")
        outer.Name = "ReturnPortalOuter"
        outer.Parent = container
        local inner = Instance.new("Model")
        inner.Name = "ReturnPortalInner"
        inner.Parent = container
        local rocks = Instance.new("Model")
        rocks.Name = "ReturnPortalRocks"
        rocks.Parent = container

        local targetTransparency = {}
        local targetBrightness = {}
        local accent = currentAccent()
        local pale = accent:Lerp(Color3.fromRGB(225, 245, 255), 0.48)
        local hot = accent:Lerp(Color3.fromRGB(231, 48, 63), 0.34)

        local function portalPart(parentObject, name, size, cframe, color, material, transparency)
            local part = Instance.new("Part")
            part.Name = name
            part.Size = size
            part.CFrame = cframe
            part.Color = color
            part.Material = material
            part.Transparency = 1
            part.Anchored = true
            part.CanCollide = false
            part.CanTouch = false
            part.CanQuery = false
            part.CastShadow = false
            part.TopSurface = Enum.SurfaceType.Smooth
            part.BottomSurface = Enum.SurfaceType.Smooth
            part.Parent = parentObject
            targetTransparency[part] = transparency or 0
            return part
        end

        local center = portalPart(
            container, "ReturnPortalVoid",
            Vector3.new(8.2, 10.2, 0.34),
            portalCFrame * CFrame.new(0, 0, 0.18),
            Color3.fromRGB(3, 5, 10), Enum.Material.Glass, 0.12
        )
        portalPart(
            container, "ReturnPortalCoreGlow",
            Vector3.new(7.25, 9.15, 0.12),
            portalCFrame * CFrame.new(0, 0, -0.04),
            accent:Lerp(Color3.fromRGB(180, 230, 255), 0.42),
            Enum.Material.Neon, 0.76
        )
        local segmentCount = 30
        for index = 1, segmentCount do
            local angle = ((index - 1) / segmentCount) * math.pi * 2
            local nextAngle = (index / segmentCount) * math.pi * 2
            local function addRingSegment(parentObject, prefix, radiusX, radiusY, thickness, color, transparency, depth)
                local x1 = math.cos(angle) * radiusX
                local y1 = math.sin(angle) * radiusY
                local x2 = math.cos(nextAngle) * radiusX
                local y2 = math.sin(nextAngle) * radiusY
                local pointA = portalCFrame:PointToWorldSpace(Vector3.new(x1, y1, depth))
                local pointB = portalCFrame:PointToWorldSpace(Vector3.new(x2, y2, depth))
                local delta = pointB - pointA
                local length = math.max(0.1, delta.Magnitude)
                local midpoint = (pointA + pointB) * 0.5
                local segmentFrame = CFrame.lookAt(midpoint, midpoint + delta.Unit, portalCFrame.UpVector)
                    * CFrame.Angles(0, math.pi * 0.5, 0)
                portalPart(
                    parentObject, prefix .. "_" .. index,
                    Vector3.new(length + 0.22, thickness, thickness),
                    segmentFrame, color, Enum.Material.Neon, transparency
                )
            end
            addRingSegment(outer, "OuterArc", 4.65, 5.75, 0.58, index % 3 == 0 and pale or accent, 0.04, 0)
            addRingSegment(inner, "InnerArc", 4.05, 5.05, 0.24, index % 4 == 0 and hot or pale, 0.16, -0.16)
        end
        for index = 1, 11 do
            local angle = math.pi + ((index - 1) / 10) * math.pi
            local x = math.cos(angle) * 4.9
            local y = math.sin(angle) * 1.45 - 5.05
            local size = 0.75 + (index % 4) * 0.24
            local stone = portalPart(
                rocks, "PortalStone_" .. index,
                Vector3.new(size * 1.35, size, size * 1.15),
                portalCFrame * CFrame.new(x, y, 0.35)
                    * CFrame.Angles(index * 0.23, index * 0.47, index * 0.19),
                Color3.fromRGB(31 + (index % 3) * 7, 36 + (index % 2) * 6, 43 + (index % 4) * 4),
                Enum.Material.Slate, 0
            )
            stone.CastShadow = true
        end
        local lightAnchor = portalPart(
            container, "ReturnPortalLightAnchor",
            Vector3.new(0.15, 0.15, 0.15),
            portalCFrame * CFrame.new(0, 0, -0.35),
            accent, Enum.Material.Neon, 1
        )
        local pointLight = Instance.new("PointLight")
        pointLight.Name = "ReturnPortalLight"
        pointLight.Color = pale
        pointLight.Range = 26
        pointLight.Brightness = 0
        pointLight.Shadows = true
        pointLight.Parent = lightAnchor
        targetBrightness[pointLight] = 2.15
        local surfaceLight = Instance.new("SurfaceLight")
        surfaceLight.Name = "ReturnPortalFaceLight"
        surfaceLight.Face = Enum.NormalId.Front
        surfaceLight.Color = accent
        surfaceLight.Angle = 105
        surfaceLight.Range = 18
        surfaceLight.Brightness = 0
        surfaceLight.Shadows = false
        surfaceLight.Parent = center
        targetBrightness[surfaceLight] = 1.35

        container.WorldPivot = portalCFrame
        outer.WorldPivot = portalCFrame
        inner.WorldPivot = portalCFrame
        rocks.WorldPivot = portalCFrame
        abyss.WorkspaceReturnPortal = container
        abyss.WorkspaceReturnPortalOuter = outer
        abyss.WorkspaceReturnPortalInner = inner
        abyss.WorkspaceReturnPortalRocks = rocks
        abyss.WorkspaceReturnPortalCenter = center
        return {
            Model = container, Outer = outer, Inner = inner,
            Rocks = rocks, Center = center, CFrame = portalCFrame,
            TargetTransparency = targetTransparency,
            TargetBrightness = targetBrightness,
        }
    end

    local function stopWorkspaceReturnTracks()
        for _, track in pairs(abyss.WorkspaceReturnTracks or {}) do
            if track then pcall(function() track:Stop(0.1) end) end
        end
        abyss.WorkspaceReturnTracks = nil
    end

    local function destroyWorkspaceReturnPortal()
        stopWorkspaceReturnTracks()
        safeDestroy(abyss.WorkspaceReturnPortal)
        abyss.WorkspaceReturnPortal = nil
        abyss.WorkspaceReturnPortalOuter = nil
        abyss.WorkspaceReturnPortalInner = nil
        abyss.WorkspaceReturnPortalRocks = nil
        abyss.WorkspaceReturnPortalCenter = nil
        abyss.WorkspaceReturnInProgress = false
        pcall(function() ContextActionService:UnbindAction(RETURN_ACTION_NAME) end)
    end

    local function chooseWorkspaceReturnDirection(rootPosition, lookVector)
        local facing = Vector3.new(lookVector.X, 0, lookVector.Z)
        if facing.Magnitude < 0.1 then
            facing = Vector3.new(0, 0, -1)
        else
            facing = facing.Unit
        end
        return facing
    end

    local function bindWorkspaceReturnInputLock()
        pcall(function() ContextActionService:UnbindAction(RETURN_ACTION_NAME) end)
        local function sink() return Enum.ContextActionResult.Sink end
        pcall(function()
            ContextActionService:BindActionAtPriority(
                RETURN_ACTION_NAME, sink, false, 4000,
                Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
                Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
                Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB,
                Enum.KeyCode.Thumbstick1
            )
        end)
    end

    local ABYSS_DEFAULT_ANIMATIONS = {
        R15 = { Idle = 507766666, Walk = 507777826, Jump = 507765000 },
        R6 = { Idle = 180435571, Walk = 180426354, Jump = 125750702 },
    }

    local function resolveAbyssAnimationIds(character, humanoid)
        local rigName = humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 and "R6" or "R15"
        local defaults = ABYSS_DEFAULT_ANIMATIONS[rigName]
        local ids = { Idle = defaults.Idle, Walk = defaults.Walk, Jump = defaults.Jump }
        if humanoid then
            pcall(function()
                local description = humanoid:GetAppliedDescription()
                local mapped = {
                    Idle = description.IdleAnimation,
                    Walk = description.WalkAnimation,
                    Jump = description.JumpAnimation,
                }
                for name, value in pairs(mapped) do
                    local numeric = tonumber(value)
                    if numeric and numeric > 0 then ids[name] = numeric end
                end
            end)
        end
        if character then
            pcall(function()
                for _, descendant in ipairs(character:GetDescendants()) do
                    if descendant:IsA("Animation") then
                        local numeric = tonumber(tostring(descendant.AnimationId):match("(%d+)"))
                        if numeric and numeric > 0 then
                            local combined = string.lower(
                                tostring(descendant.Name) .. " " ..
                                tostring(descendant.Parent and descendant.Parent.Name or "")
                            )
                            if combined:find("idle", 1, true) then ids.Idle = numeric
                            elseif combined:find("walk", 1, true) then ids.Walk = numeric
                            elseif combined:find("jump", 1, true) then ids.Jump = numeric
                            end
                        end
                    end
                end
            end)
        end
        return ids
    end

    local function loadAvatarTrack(animator, assetId, priority, looped)
        if not animator then return nil end
        local numericId = tonumber(tostring(assetId or ""):match("(%d+)"))
        if not numericId or numericId <= 0 then return nil end
        local animation = create("Animation", nil, {
            AnimationId = "rbxassetid://" .. tostring(numericId),
        })
        local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
        safeDestroy(animation)
        if not ok or not track then return nil end
        pcall(function()
            track.Priority = priority
            track.Looped = looped == true
        end)
        return track
    end

    local function playRealCharacterReturnTrack(character, humanoid, mode)
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if not animator and humanoid then
            animator = Instance.new("Animator")
            animator.Parent = humanoid
        end
        if not animator then return nil end
        if not abyss.WorkspaceReturnTracks then
            local ids = resolveAbyssAnimationIds(character, humanoid)
            abyss.WorkspaceReturnTracks = {
                Walk = loadAvatarTrack(animator, ids.Walk, Enum.AnimationPriority.Action, true),
                Jump = loadAvatarTrack(animator, ids.Jump, Enum.AnimationPriority.Action4, false),
            }
        end
        for name, track in pairs(abyss.WorkspaceReturnTracks or {}) do
            if track and name ~= mode then pcall(function() track:Stop(0.1) end) end
        end
        local track = abyss.WorkspaceReturnTracks and abyss.WorkspaceReturnTracks[mode]
        if track then
            pcall(function()
                track:Play(0.1, 1, 1)
                if mode == "Walk" then track:AdjustSpeed(1.12) end
            end)
        end
        return track
    end

    local function runWorkspaceReturnPortalSequence(token, useEntryPortal)
        if abyss.WorkspaceReturnInProgress then return false, "返回进行中" end
        abyss.WorkspaceReturnInProgress = true

        local character = localPlayer and localPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not character or not humanoid or not root then
            abyss.WorkspaceReturnInProgress = false
            return false, "角色未就绪"
        end

        disconnectList(abyss.ActiveConnections)
        bindWorkspaceReturnInputLock()

        local oldAutoRotate = humanoid.AutoRotate
        local oldPlatformStand = humanoid.PlatformStand
        local startPosition = root.Position
        local facing = chooseWorkspaceReturnDirection(startPosition, root.CFrame.LookVector)
        local portalFloorY = startPosition.Y - math.max(2.7, humanoid.HipHeight + root.Size.Y * 0.5)
        local portalPosition = startPosition + facing * 9.1
        local portalCenter = Vector3.new(portalPosition.X, portalFloorY + 5.05, portalPosition.Z)
        local portalFrame = CFrame.lookAt(portalCenter, portalCenter - facing)

        local portal, portalError
        if useEntryPortal then
            local built, buildError = pcall(buildPortal)
            if not built or not abyss.PortalOuter or not abyss.PortalInner
                or not abyss.PortalRocks or not abyss.PortalCenter then
                abyss.WorkspaceReturnInProgress = false
                return false, tostring(buildError or "进入传送门创建失败")
            end
            abyss.PortalCFrame = portalFrame
            portal = {
                Outer = abyss.PortalOuter, Inner = abyss.PortalInner,
                Rocks = abyss.PortalRocks, Center = abyss.PortalCenter,
                TargetTransparency = {}, TargetBrightness = {},
            }
            for _, model in ipairs({portal.Outer, portal.Inner}) do
                for _, descendant in ipairs(model:GetDescendants()) do
                    if descendant:IsA("BasePart") then
                        portal.TargetTransparency[descendant] = descendant.Transparency
                        descendant.Transparency = 1
                    end
                end
            end
            if portal.Center then
                portal.TargetTransparency[portal.Center] = portal.Center.Transparency
                portal.Center.Transparency = 1
                for _, light in ipairs(portal.Center:GetChildren()) do
                    if light:IsA("PointLight") or light:IsA("SurfaceLight") or light:IsA("SpotLight") then
                        portal.TargetBrightness[light] = light.Brightness
                        light.Brightness = 0
                    end
                end
            end
            local rockData = abyss.PortalRockData
            if rockData then
                for _, data in ipairs(rockData) do
                    local rock = data.Part
                    if rock and rock.Parent then
                        data.BaseTransparency = rock.Transparency
                        rock.Transparency = 1
                    end
                end
            end
            pcall(function()
                portal.Outer.Parent = workspace
                portal.Inner.Parent = workspace
                portal.Rocks.Parent = workspace
                portal.Center.Parent = workspace
                portal.Outer:PivotTo(portalFrame)
                portal.Inner:PivotTo(portalFrame)
                portal.Center.CFrame = portalFrame * CFrame.Angles(0, math.pi * 0.5, 0)
            end)
            placeRocksAtPortalFrame()
            startEntryPortalRockAnimation()
        else
            portal, portalError = createWorkspaceReturnPortal(portalFrame)
            if not portal then
                abyss.WorkspaceReturnInProgress = false
                return false, portalError
            end
        end

        playPortalSound(0.58, 0.17)

        animate(0.42, function(eased)
            local reveal = smootherstep(eased)
            for object, target in pairs(portal.TargetTransparency) do
                if object and object.Parent then
                    object.Transparency = 1 + (target - 1) * reveal
                end
            end
            for light, target in pairs(portal.TargetBrightness) do
                if light and light.Parent then
                    light.Brightness = target * reveal
                end
            end
            if useEntryPortal then
                local rockData = abyss.PortalRockData
                if rockData then
                    for _, data in ipairs(rockData) do
                        local rock = data.Part
                        if rock and rock.Parent then
                            local baseT = data.BaseTransparency or 0
                            rock.Transparency = 1 + (baseT - 1) * reveal
                        end
                    end
                end
            end
            pcall(function()
                portal.Outer:PivotTo(portalFrame * CFrame.Angles(0, 0, (1 - reveal) * -0.42))
                portal.Inner:PivotTo(portalFrame * CFrame.Angles(0, 0, (1 - reveal) * 0.52))
            end)
        end, token)

        if not isAlive(token) then return false, "已取消" end
        task.wait(0.46)
        if not isAlive(token) then return false, "已取消" end

        pcall(function()
            humanoid.AutoRotate = false
            humanoid.PlatformStand = false
            humanoid.Jump = false
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            root.Anchored = true
            character:PivotTo(CFrame.lookAt(startPosition, startPosition + facing))
        end)

        local launchPosition = portalCenter - facing * 3.25
        launchPosition = Vector3.new(launchPosition.X, startPosition.Y, launchPosition.Z)
        playRealCharacterReturnTrack(character, humanoid, "Walk")

        animate(0.48, function(eased)
            local alpha = smootherstep(eased)
            local position = startPosition:Lerp(launchPosition, alpha)
            character:PivotTo(CFrame.lookAt(position, position + facing))
            pcall(function()
                portal.Outer:PivotTo(portalFrame * CFrame.Angles(0, 0, eased * 0.32))
                portal.Inner:PivotTo(portalFrame * CFrame.Angles(0, 0, -eased * 0.45))
            end)
        end, token)

        if not isAlive(token) then return false, "已取消" end
        playRealCharacterReturnTrack(character, humanoid, "Jump")
        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end)
        playPortalSound(0.46, 0.2)

        local jumpEnd = portalCenter + facing * 4.5
        jumpEnd = Vector3.new(jumpEnd.X, startPosition.Y - 0.25, jumpEnd.Z)

        animate(0.72, function(eased)
            local linear = launchPosition:Lerp(jumpEnd, eased)
            local arc = math.sin(math.pi * eased) * 3.65
            local position = linear + Vector3.new(0, arc, 0)
            local forwardLean = math.rad(-10 - math.sin(math.pi * eased) * 18)
            character:PivotTo(CFrame.lookAt(position, position + facing) * CFrame.Angles(forwardLean, 0, 0))
            local spin = eased * math.pi * 1.4
            pcall(function()
                portal.Outer:PivotTo(portalFrame * CFrame.Angles(0, 0, spin))
                portal.Inner:PivotTo(portalFrame * CFrame.Angles(0, 0, -spin * 1.2))
            end)
            local fadeAlpha = math.clamp((eased - 0.56) / 0.31, 0, 1)
            if abyss.Fade then
                abyss.Fade.BackgroundTransparency = 1 - smootherstep(fadeAlpha)
            end
            if abyss.Flash then
                local flashValue = 1 - math.abs(eased - 0.58) / 0.16
                abyss.Flash.BackgroundTransparency = 1 - math.clamp(flashValue, 0, 1) * 0.62
            end
        end, token)

        pcall(function()
            humanoid.AutoRotate = oldAutoRotate
            humanoid.PlatformStand = oldPlatformStand
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            if not useEntryPortal then
                root.Anchored = false
            end
        end)

        if not isAlive(token) then return false, "已取消" end
        if abyss.Fade then abyss.Fade.BackgroundTransparency = 0 end
        if abyss.Flash then abyss.Flash.BackgroundTransparency = 1 end
        task.wait(0.08)
        return true
    end

    local function getWorkspaceAbyssOrigin()
        if abyss.WorkspaceOrigin then return abyss.WorkspaceOrigin end
        local placeId = tonumber(game.PlaceId) or 0
        abyss.WorkspaceOrigin = Vector3.new(
            42000 + (placeId % 2800),
            6000,
            -42000 - (math.floor(placeId / 97) % 2800)
        )
        return abyss.WorkspaceOrigin
    end

    local function makeCaveSound(parentObject, name, soundId, looped, volume, speed)
        local sound = create("Sound", parentObject, {
            Name = name, SoundId = soundId, Looped = looped == true,
            Volume = volume or 0, PlaybackSpeed = speed or 1,
        })
        pcall(function() sound.RollOffMode = Enum.RollOffMode.InverseTapered end)
        return sound
    end

    local function addCaveEffects(sound, wetLevel, decayTime, echoWet, lowGain, highGain)
        if not sound then return end
        pcall(function()
            create("ReverbSoundEffect", sound, {
                DecayTime = decayTime or 3.8, Density = 0.88, Diffusion = 0.92,
                DryLevel = -2, WetLevel = wetLevel or -8,
            })
        end)
        if echoWet then
            pcall(function()
                create("EchoSoundEffect", sound, { Delay = 0.16, Feedback = 0.24, DryLevel = -2, WetLevel = echoWet })
            end)
        end
        pcall(function()
            create("EqualizerSoundEffect", sound, { LowGain = lowGain or 0, MidGain = -2, HighGain = highGain or -5 })
        end)
        pcall(function()
            create("CompressorSoundEffect", sound, { Attack = 0.08, GainMakeup = 1, Ratio = 2.3, Release = 0.24, Threshold = -18 })
        end)
    end

    local function createEmitterPart(folder, name)
        return create("Part", folder, {
            Name = name, Anchored = true, CanCollide = false, CanTouch = false,
            CanQuery = false, CastShadow = false, Transparency = 1,
            Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(0, -10000, 0),
        })
    end

    local function makeSpatialEmitter(proxyFolder, name, soundId, cavePosition, looped, volume, speed, minDistance, maxDistance, effectPreset)
        local emitterPart = createEmitterPart(proxyFolder, name .. "_Emitter")
        local sound = makeCaveSound(emitterPart, name, soundId, looped, volume, speed)
        pcall(function()
            sound.EmitterSize = math.max(1, tonumber(minDistance) or 7)
            sound.RollOffMinDistance = math.max(1, tonumber(minDistance) or 7)
            sound.RollOffMaxDistance = math.max(sound.RollOffMinDistance + 1, tonumber(maxDistance) or 100)
        end)
        if effectPreset == "water" then
            addCaveEffects(sound, -6, 4.6, -18, 1, -4)
        elseif effectPreset == "step" then
            addCaveEffects(sound, -9, 2.6, -14, 2, -7)
        elseif effectPreset == "drip" then
            addCaveEffects(sound, -4, 5.2, -8, -1, 1)
        elseif effectPreset == "rock" then
            addCaveEffects(sound, -7, 5.8, -13, 4, -11)
        else
            addCaveEffects(sound, -8, 4.2, -15, 0, -6)
        end
        local emitter = {
            Part = emitterPart, Sound = sound, CavePosition = cavePosition or Vector3.zero,
            BaseVolume = volume or 0, Name = name,
        }
        abyss.AudioEmitters[#abyss.AudioEmitters + 1] = emitter
        return emitter
    end

    local function mapCavePointToRealWorld(cavePosition)
        return cavePosition
    end

    local function setEmitterCavePosition(emitter, cavePosition)
        if emitter then emitter.CavePosition = cavePosition end
    end

    local function playEmitterOneShot(emitter, volume, speed, cavePosition)
        if not emitter then return end
        if cavePosition then
            setEmitterCavePosition(emitter, cavePosition)
            local mapped = mapCavePointToRealWorld(cavePosition)
            if mapped and emitter.Part and emitter.Part.Parent then
                emitter.Part.CFrame = CFrame.new(mapped)
            end
        end
        local sound = emitter.Sound
        if not sound or not sound.Parent then return end
        pcall(function()
            sound.Volume = math.max(0, tonumber(volume) or emitter.BaseVolume or 0.04)
            sound.PlaybackSpeed = math.clamp(tonumber(speed) or 1, 0.2, 2.5)
            sound.TimePosition = 0
            sound:Play()
        end)
    end

    local function chooseCaveDripPosition(now)
        local drips = abyss.CaveDrips or {}
        if #drips > 0 then
            local index = (math.floor(now * 3.17) % #drips) + 1
            local item = drips[index]
            return Vector3.new(item.X, item.TopY, item.Z)
        end
        local origin = abyss.WorkspaceMode and getWorkspaceAbyssOrigin() or Vector3.zero
        local angle = now * 1.91
        local radius = 24 + (math.sin(now * 0.73) + 1) * 28
        return origin + (abyss.Position or Vector3.zero) + Vector3.new(
            math.cos(angle) * radius, 18 + (math.sin(now * 1.27) + 1) * 17, math.sin(angle) * radius
        )
    end

    local function chooseWallSoundPosition(now, distance)
        local origin = abyss.WorkspaceMode and getWorkspaceAbyssOrigin() or Vector3.zero
        local angle = now * 0.83
        local radius = distance or 75
        return origin + Vector3.new(math.cos(angle) * radius, 18 + (math.sin(now * 0.47) + 1) * 22, math.sin(angle) * radius)
    end

    local function updateSpatialAudioEmitters(deltaTime)
        abyss.AudioSpatialAccumulator = (tonumber(abyss.AudioSpatialAccumulator) or 0) + deltaTime
        if abyss.AudioSpatialAccumulator < 1 / 30 then return end
        abyss.AudioSpatialAccumulator = 0
        for _, emitter in ipairs(abyss.AudioEmitters or {}) do
            local part = emitter.Part
            if part and part.Parent then
                local worldPosition = mapCavePointToRealWorld(emitter.CavePosition or Vector3.zero)
                if worldPosition then part.CFrame = CFrame.new(worldPosition) end
            end
        end
    end

    local stopCaveAudio

    local function startCaveAudio()
        if abyss.AudioActive and abyss.AudioFolder and abyss.AudioFolder.Parent then return end
        stopCaveAudio(true)

        local soundFolder = create("Folder", SoundService, { Name = "__SemysAbyssAtmosphere__" })
        local proxyFolder = create("Folder", workspace, { Name = "__SemysAbyssSpatialAudio__" })
        abyss.AudioFolder = soundFolder
        abyss.AudioProxyFolder = proxyFolder
        abyss.AudioEmitters = {}
        abyss.AudioLoopSounds = {}
        abyss.AudioOneShotPools = {}

        local roomTone = makeCaveSound(soundFolder, "CavernRoomTone", CAVE_AMBIENT_SOUND, true, 0, 0.18)
        addCaveEffects(roomTone, -10, 6.2, -18, 4, -14)
        local airLayer = makeCaveSound(soundFolder, "CavernAirMovement", CAVE_AMBIENT_SOUND, true, 0, 0.37)
        addCaveEffects(airLayer, -12, 4.8, -20, -5, -7)
        local deepRumble = makeCaveSound(soundFolder, "CavernDeepRumble", CAVE_AMBIENT_SOUND, true, 0, 0.11)
        addCaveEffects(deepRumble, -11, 6.8, -22, 7, -18)
        abyss.CaveAmbient = roomTone
        abyss.CaveAir = airLayer
        abyss.CaveRumble = deepRumble
        abyss.AudioLoopSounds[#abyss.AudioLoopSounds + 1] = roomTone
        abyss.AudioLoopSounds[#abyss.AudioLoopSounds + 1] = airLayer
        abyss.AudioLoopSounds[#abyss.AudioLoopSounds + 1] = deepRumble

        local waterfallEmitter = makeSpatialEmitter(
            proxyFolder, "SpatialWaterfall", CAVE_WATER_SOUND,
            abyss.WaterfallPosition or Vector3.new(0, 0, -108),
            true, 0.44, 0.68, 11, 125, "water"
        )
        local streamEmitter = makeSpatialEmitter(
            proxyFolder, "SpatialWaterChannel", CAVE_WATER_SOUND,
            Vector3.new(0, 0.1, -69), true, 0.13, 1.12, 5, 65, "water"
        )
        abyss.WaterfallSound = waterfallEmitter.Sound
        abyss.StreamSound = streamEmitter.Sound
        abyss.WaterfallEmitter = waterfallEmitter
        abyss.StreamEmitter = streamEmitter
        abyss.AudioLoopSounds[#abyss.AudioLoopSounds + 1] = waterfallEmitter.Sound
        abyss.AudioLoopSounds[#abyss.AudioLoopSounds + 1] = streamEmitter.Sound

        local stepPool = {}
        for index, speed in ipairs({ 0.68, 0.76, 0.84, 0.61 }) do
            stepPool[index] = makeSpatialEmitter(
                proxyFolder, "StoneFootstep_" .. index, CAVE_STEP_SOUND,
                abyss.Position or Vector3.zero, false, 0, speed, 2, 36, "step"
            )
        end
        abyss.StepSounds = stepPool
        abyss.AudioOneShotPools.Steps = stepPool

        local dripPool = {}
        for index, speed in ipairs({ 0.82, 0.94, 1.08, 1.24, 1.39, 1.55 }) do
            dripPool[index] = makeSpatialEmitter(
                proxyFolder, "CaveDrip_" .. index, CAVE_DRIP_SOUND,
                Vector3.zero, false, 0, speed, 3, 95, "drip"
            )
        end
        abyss.DripSounds = dripPool
        abyss.AudioOneShotPools.Drips = dripPool

        local pebblePool = {}
        for index, speed in ipairs({ 0.38, 0.46, 0.54, 0.63 }) do
            pebblePool[index] = makeSpatialEmitter(
                proxyFolder, "PebbleFall_" .. index, CAVE_STEP_SOUND,
                Vector3.zero, false, 0, speed, 3, 90, "rock"
            )
        end
        abyss.AudioOneShotPools.Pebbles = pebblePool

        local rockPool = {}
        for index, speed in ipairs({ 0.15, 0.19, 0.23 }) do
            rockPool[index] = makeSpatialEmitter(
                proxyFolder, "RockGroan_" .. index, CAVE_AMBIENT_SOUND,
                Vector3.zero, false, 0, speed, 8, 130, "rock"
            )
        end
        abyss.AudioOneShotPools.Rocks = rockPool

        abyss.AudioActive = true
        abyss.FootstepTimer = 0
        abyss.FootstepSide = false
        abyss.DripIndex = 0
        abyss.PebbleIndex = 0
        abyss.RockIndex = 0
        abyss.NextDripAt = os.clock() + 0.8
        abyss.NextPebbleAt = os.clock() + 4.2
        abyss.NextRockGroanAt = os.clock() + 8.5
        abyss.NextAirShiftAt = os.clock() + 3

        for _, sound in ipairs(abyss.AudioLoopSounds) do
            pcall(function() sound:Play() end)
        end
        pcall(function()
            TweenService:Create(roomTone, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Volume = 0.052 }):Play()
            TweenService:Create(airLayer, TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Volume = 0.022 }):Play()
            TweenService:Create(deepRumble, TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Volume = 0.017 }):Play()
        end)
    end

    stopCaveAudio = function(immediate)
        abyss.AudioActive = false
        abyss.FootstepTimer = 0
        abyss.NextDripAt = 0
        abyss.NextPebbleAt = 0
        abyss.NextRockGroanAt = 0
        abyss.NextAirShiftAt = 0
        abyss.AudioSpatialAccumulator = 0

        local soundFolder = abyss.AudioFolder
        local proxyFolder = abyss.AudioProxyFolder
        abyss.AudioFolder = nil
        abyss.AudioProxyFolder = nil
        abyss.CaveAmbient = nil
        abyss.CaveAir = nil
        abyss.CaveRumble = nil
        abyss.WaterfallSound = nil
        abyss.StreamSound = nil
        abyss.StepSounds = nil
        abyss.DripSounds = nil
        abyss.AudioEmitters = {}
        abyss.AudioLoopSounds = {}
        abyss.AudioOneShotPools = {}

        if immediate then
            safeDestroy(soundFolder)
            safeDestroy(proxyFolder)
            return
        end
        for _, folder in ipairs({ soundFolder, proxyFolder }) do
            if folder then
                for _, object in ipairs(folder:GetDescendants()) do
                    if object:IsA("Sound") then
                        pcall(function()
                            TweenService:Create(object, TweenInfo.new(0.38, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Volume = 0 }):Play()
                        end)
                    end
                end
            end
        end
        task.delay(0.42, function()
            safeDestroy(soundFolder)
            safeDestroy(proxyFolder)
        end)
    end

    local function updateCaveAudio(deltaTime, now, horizontalSpeed, landed)
        if not abyss.AudioActive then return end
        updateSpatialAudioEmitters(deltaTime)
        for _, sound in ipairs(abyss.AudioLoopSounds or {}) do
            if sound and sound.Parent and not sound.IsPlaying then
                pcall(function() sound:Play() end)
            end
        end

        local waterfallPosition = abyss.WaterfallPosition or Vector3.new(0, 0, -108)
        if abyss.WaterfallEmitter then
            setEmitterCavePosition(abyss.WaterfallEmitter, waterfallPosition)
        end
        local playerFlat = Vector2.new(abyss.Position.X, abyss.Position.Z)
        local waterfallDistance = (playerFlat - Vector2.new(waterfallPosition.X, waterfallPosition.Z)).Magnitude
        local waterfallNear = 1 - math.clamp((waterfallDistance - 10) / 105, 0, 1)
        if abyss.WaterfallSound and abyss.WaterfallSound.Parent then
            local target = 0.26 + waterfallNear * 0.31
            abyss.WaterfallSound.Volume = abyss.WaterfallSound.Volume
                + (target - abyss.WaterfallSound.Volume) * (1 - math.exp(-deltaTime * 3.8))
        end
        if abyss.StreamSound and abyss.StreamSound.Parent then
            local streamDistance = (playerFlat - Vector2.new(0, -69)).Magnitude
            local streamNear = 1 - math.clamp((streamDistance - 4) / 62, 0, 1)
            local target = 0.045 + streamNear * 0.14
            abyss.StreamSound.Volume = abyss.StreamSound.Volume
                + (target - abyss.StreamSound.Volume) * (1 - math.exp(-deltaTime * 4.2))
        end
        local room = abyss.CaveAmbient
        local air = abyss.CaveAir
        local rumble = abyss.CaveRumble
        abyss.AudioRoomPhase = (tonumber(abyss.AudioRoomPhase) or 0) + deltaTime
        if room and room.Parent then
            local target = 0.045 + (math.sin(now * 0.12) + 1) * 0.004 + waterfallNear * 0.006
            room.Volume = room.Volume + (target - room.Volume) * (1 - math.exp(-deltaTime * 1.8))
        end
        if air and air.Parent then
            local target = 0.014 + (math.sin(now * 0.19 + 1.4) + 1) * 0.007
            air.Volume = air.Volume + (target - air.Volume) * (1 - math.exp(-deltaTime * 1.1))
        end
        if rumble and rumble.Parent then
            local target = 0.011 + waterfallNear * 0.009 + (math.sin(now * 0.07) + 1) * 0.0025
            rumble.Volume = rumble.Volume + (target - rumble.Volume) * (1 - math.exp(-deltaTime * 1.3))
        end

        horizontalSpeed = tonumber(horizontalSpeed) or 0
        local steps = abyss.AudioOneShotPools and abyss.AudioOneShotPools.Steps or {}
        if landed then
            local index = ((tonumber(abyss.DripIndex) or 0) % math.max(1, #steps)) + 1
            playEmitterOneShot(steps[index], 0.105, 0.52, (abyss.Position or Vector3.zero) - Vector3.new(0, 2.5, 0))
            abyss.FootstepTimer = 0
        elseif abyss.Grounded and horizontalSpeed > 1.05 then
            abyss.FootstepTimer = (tonumber(abyss.FootstepTimer) or 0) + deltaTime
            local interval = math.clamp(0.56 - horizontalSpeed * 0.017, 0.29, 0.5)
            if abyss.FootstepTimer >= interval then
                abyss.FootstepTimer = abyss.FootstepTimer % interval
                abyss.FootstepSide = not abyss.FootstepSide
                local index = ((tonumber(abyss.PebbleIndex) or 0) % math.max(1, #steps)) + 1
                abyss.PebbleIndex = index
                local speedRatio = math.clamp(horizontalSpeed / math.max(1, abyss.WalkSpeed or 16), 0, 1)
                local position = abyss.Position or Vector3.zero
                local nearCentralWater = (Vector2.new(position.X, position.Z) - Vector2.new(0, -24)).Magnitude < 43
                local wetness = nearCentralWater and 1 or 0
                local pitch = 0.68 + index * 0.035 + speedRatio * 0.13 - wetness * 0.06 + math.sin(now * 23.1) * 0.015
                local volume = 0.042 + speedRatio * 0.045 + wetness * 0.012
                playEmitterOneShot(steps[index], volume, pitch, position - Vector3.new(0, 2.45, 0))
            end
        else
            abyss.FootstepTimer = math.min(tonumber(abyss.FootstepTimer) or 0, 0.1)
        end

        if now >= (tonumber(abyss.NextDripAt) or 0) then
            local pool = abyss.AudioOneShotPools and abyss.AudioOneShotPools.Drips or {}
            if #pool > 0 then
                abyss.DripIndex = ((tonumber(abyss.DripIndex) or 0) % #pool) + 1
                local emitter = pool[abyss.DripIndex]
                local phase = math.sin(now * 2.731 + abyss.DripIndex * 1.9)
                playEmitterOneShot(emitter, 0.035 + (phase + 1) * 0.018, 0.78 + (phase + 1) * 0.31, chooseCaveDripPosition(now))
            end
            abyss.NextDripAt = now + 0.85 + (math.sin(now * 1.47) + 1) * 1.25
        end
        if now >= (tonumber(abyss.NextPebbleAt) or 0) then
            local pool = abyss.AudioOneShotPools and abyss.AudioOneShotPools.Pebbles or {}
            if #pool > 0 then
                abyss.PebbleIndex = ((tonumber(abyss.PebbleIndex) or 0) % #pool) + 1
                playEmitterOneShot(pool[abyss.PebbleIndex], 0.025 + (math.sin(now * 1.8) + 1) * 0.012, 0.36 + (math.sin(now * 0.9) + 1) * 0.13, chooseWallSoundPosition(now + 2.4, 58))
            end
            abyss.NextPebbleAt = now + 4.5 + (math.sin(now * 0.67) + 1) * 3.1
        end
        if now >= (tonumber(abyss.NextRockGroanAt) or 0) then
            local pool = abyss.AudioOneShotPools and abyss.AudioOneShotPools.Rocks or {}
            if #pool > 0 then
                abyss.RockIndex = ((tonumber(abyss.RockIndex) or 0) % #pool) + 1
                playEmitterOneShot(pool[abyss.RockIndex], 0.018 + (math.sin(now * 0.51) + 1) * 0.008, 0.13 + (math.sin(now * 0.39) + 1) * 0.06, chooseWallSoundPosition(now + 7.2, 82))
            end
            abyss.NextRockGroanAt = now + 9 + (math.sin(now * 0.33) + 1) * 6.5
        end
    end

    local function translateWorkspaceMetadata(offset)
        if abyss.WorkspaceTranslated then return end
        abyss.WorkspaceTranslated = true
        local offsetFrame = CFrame.new(offset)
        if abyss.SSymbolBase then
            abyss.SSymbolBase = offsetFrame * abyss.SSymbolBase
        end
        if typeof(abyss.WaterfallPosition) == "Vector3" then
            abyss.WaterfallPosition = abyss.WaterfallPosition + offset
        end
        if typeof(abyss.SecondaryWaterfallPosition) == "Vector3" then
            abyss.SecondaryWaterfallPosition = abyss.SecondaryWaterfallPosition + offset
        end
        if typeof(abyss.AltarPosition) == "Vector3" then
            abyss.AltarPosition = abyss.AltarPosition + offset
        end
        if typeof(abyss.OpenWorldTunnelTrigger) == "Vector3" then
            abyss.OpenWorldTunnelTrigger = abyss.OpenWorldTunnelTrigger + offset
        end
        if typeof(abyss.OpenWorldTunnelReturnPosition) == "Vector3" then
            abyss.OpenWorldTunnelReturnPosition = abyss.OpenWorldTunnelReturnPosition + offset
        end
        for _, item in ipairs(abyss.WaterfallStrips or {}) do
            if item.Base then item.Base = offsetFrame * item.Base end
        end
        for _, item in ipairs(abyss.WaterfallMist or {}) do
            if typeof(item.Base) == "Vector3" then item.Base = item.Base + offset end
        end
        for _, item in ipairs(abyss.CaveMotes or {}) do
            if typeof(item.Base) == "Vector3" then item.Base = item.Base + offset end
        end
        for _, item in ipairs(abyss.CaveDrips or {}) do
            item.X = (tonumber(item.X) or 0) + offset.X
            item.TopY = (tonumber(item.TopY) or 0) + offset.Y
            item.Z = (tonumber(item.Z) or 0) + offset.Z
            item.FloorY = offset.Y + 0.24
        end
        for _, collider in ipairs(abyss.StructureColliders or {}) do
            if typeof(collider.Center) == "Vector2" then
                collider.Center = collider.Center + Vector2.new(offset.X, offset.Z)
            end
        end
        if abyss.CaveEllipse then
            abyss.CaveEllipse.Center = (abyss.CaveEllipse.Center or Vector2.zero) + Vector2.new(offset.X, offset.Z)
        end
        if abyss.CaveBounds then
            abyss.CaveBounds.MinX += offset.X
            abyss.CaveBounds.MaxX += offset.X
            abyss.CaveBounds.MinZ += offset.Z
            abyss.CaveBounds.MaxZ += offset.Z
        end
        if abyss.CameraBounds then
            abyss.CameraBounds.MinX += offset.X
            abyss.CameraBounds.MaxX += offset.X
            abyss.CameraBounds.MinY += offset.Y
            abyss.CameraBounds.MaxY += offset.Y
            abyss.CameraBounds.MinZ += offset.Z
            abyss.CameraBounds.MaxZ += offset.Z
        end
    end

    local function configureWorkspaceCaveCollisions()
        if abyss.WorkspaceCollisionsConfigured or not abyss.AbyssScene then return end
        abyss.WorkspaceCollisionsConfigured = true
        for _, object in ipairs(abyss.AbyssScene:GetDescendants()) do
            if object:IsA("BasePart") then
                local name = string.lower(object.Name)
                local keepTouch = name:find("seat", 1, true) ~= nil or name:find("mattress", 1, true) ~= nil
                local forcedCollider = name:find("invisiblebarrier", 1, true) ~= nil or keepTouch
                local visualOnly = not forcedCollider and (object.Material == Enum.Material.Neon
                    or object.Material == Enum.Material.Glass
                    or object.Transparency >= 0.25
                    or name:find("water", 1, true)
                    or name:find("basin", 1, true)
                    or name:find("glow", 1, true)
                    or name:find("mote", 1, true)
                    or name:find("mist", 1, true)
                    or name:find("drip", 1, true)
                    or name:find("ripple", 1, true)
                    or name:find("crystal", 1, true)
                    or name:find("mushroom", 1, true)
                    or name:find("void", 1, true)
                    or name:find("recess", 1, true)
                    or name:find("energy", 1, true)
                    or name:find("oculusglow", 1, true))
                object.Anchored = true
                object.CanTouch = keepTouch
                object.CanQuery = keepTouch or (not visualOnly)
                object.CanCollide = (not visualOnly) or forcedCollider
            end
        end
        if abyss.SonicDisplay then
            for _, part in ipairs(abyss.SonicDisplay:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.Anchored = true
                    part.CanCollide = false
                    part.CanTouch = false
                    part.CanQuery = false
                end
            end
        end
    end

    local function activateWorkspaceCave()
        local scene = abyss.AbyssScene
        local character = localPlayer and localPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not scene or not character or not humanoid or not root then
            return false, "角色未就绪"
        end
        local origin = getWorkspaceAbyssOrigin()
        local caveRoot = Instance.new("Model")
        caveRoot.Name = "__SemysWorkspace_" .. tostring(game.PlaceId)
        caveRoot.Parent = workspace
        abyss.WorkspaceCaveRoot = caveRoot
        scene.Parent = caveRoot
        if not abyss.WorkspaceTranslated then
            pcall(function() scene:PivotTo(CFrame.new(origin)) end)
            translateWorkspaceMetadata(origin)
        end
        configureWorkspaceCaveCollisions()
        abyss.WorkspaceMode = true
        abyss.WorkspaceCharacter = character
        abyss.WorkspaceHumanoid = humanoid
        abyss.WorkspaceRoot = root
        abyss.WorkspaceWasGrounded = true
        abyss.WalkSpeed = math.clamp(
            (humanoid.WalkSpeed > 0 and humanoid.WalkSpeed or 16), 4, 40
        )
        local rootHeight = math.max(3, humanoid.HipHeight + root.Size.Y * 0.5)
        local spawnPosition = origin + Vector3.new(0, rootHeight + 1.5, 105)
        pcall(function()
            root.Anchored = true
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            humanoid.AutoRotate = true
            humanoid.PlatformStand = false
            character:PivotTo(CFrame.new(spawnPosition))
        end)
        RunService.Heartbeat:Wait()
        pcall(function()
            root.Anchored = false
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
        local realCamera = workspace.CurrentCamera
        if realCamera then
            pcall(function()
                realCamera.CameraType = Enum.CameraType.Custom
                realCamera.CameraSubject = humanoid
                realCamera.FieldOfView = abyss.GameplayFieldOfView or 70
            end)
        end
        abyss.Position = root.Position
        abyss.FacingYaw = math.atan2(root.CFrame.LookVector.X, -root.CFrame.LookVector.Z)

        applyStarryNightSky()

        return true
    end

    local function deactivateWorkspaceCave()
        restoreOriginalSky()

        destroyWorkspaceReturnPortal()
        if abyss.AbyssScene and abyss.WorkspaceCaveRoot
            and abyss.AbyssScene:IsDescendantOf(abyss.WorkspaceCaveRoot) then
            abyss.AbyssScene.Parent = nil
        end
        safeDestroy(abyss.WorkspaceCaveRoot)
        abyss.WorkspaceCaveRoot = nil
        abyss.WorkspaceMode = false
        abyss.WorkspaceCharacter = nil
        abyss.WorkspaceHumanoid = nil
        abyss.WorkspaceRoot = nil
        abyss.WorkspaceWasGrounded = true
        abyss.WorkspaceCollisionsConfigured = false
    end

    local function updateCaveDecorations(deltaTime, now)
        abyss.DecorAccumulator = (abyss.DecorAccumulator or 0) + (deltaTime or 0)
        local interval = abyss.CompactDevice and (1 / 18) or (1 / 24)
        if abyss.DecorAccumulator < interval then return end
        abyss.DecorAccumulator = abyss.DecorAccumulator % interval
        if not abyss.AbyssScene or not abyss.WorkspaceMode then return end
        local worldScale = abyss.WorldScale or 1
        if abyss.SSymbol and abyss.SSymbol.Parent and abyss.SSymbolBase then
            local basePosition = abyss.SSymbolBase.Position
                + Vector3.new(0, math.sin(now * 0.78) * 0.13 * worldScale, 0)
            local camera = workspace.CurrentCamera
            local frame = CFrame.new(basePosition)
            if camera then
                local look = camera.CFrame.LookVector
                frame = CFrame.lookAt(basePosition, basePosition + look, camera.CFrame.UpVector)
            end
            local okPivot = pcall(function()
                abyss.SSymbol:PivotTo(frame)
            end)
            if not okPivot and abyss.SymbolPartLocals then
                for _, entry in ipairs(abyss.SymbolPartLocals) do
                    local part = entry.Part
                    if part and part.Parent then
                        part.CFrame = frame * entry.Local
                    end
                end
            end
        end
        for _, item in ipairs(abyss.WaterfallStrips or {}) do
            local part = item.Part
            if part and part.Parent then
                local flow = (now * item.Speed + item.Phase) % 1
                part.CFrame = item.Base * CFrame.new(0, -flow * 0.36 * worldScale, 0)
                part.Transparency = math.clamp(item.BaseTransparency + math.sin(now * 3.1 + item.Phase) * 0.055, 0.22, 0.72)
            end
        end
        for _, item in ipairs(abyss.WaterfallMist or {}) do
            local part = item.Part
            if part and part.Parent then
                local cycle = (now * item.Speed + item.Phase) % 1
                local angle = item.Phase + now * 0.24
                local position = item.Base + Vector3.new(
                    math.cos(angle) * item.Radius * cycle,
                    cycle * 3.2 * worldScale,
                    math.sin(angle) * item.Radius * 0.55 * cycle
                )
                part.CFrame = CFrame.new(position)
                part.Transparency = 0.58 + cycle * 0.39
                local scale = 0.78 + cycle * 0.56
                part.Size = Vector3.new(1.3 * scale, 0.75 * scale, 1.3 * scale) * worldScale
            end
        end
        for _, item in ipairs(abyss.PoolRings or {}) do
            local part = item.Part
            if part and part.Parent then
                local cycle = (now * 0.38 + item.Phase) % 1
                local scale = item.WorldScale or worldScale
                local diameter = (3 + cycle * 14) * scale
                part.Size = Vector3.new(0.08 * scale, diameter, diameter * 0.72)
                part.Transparency = 0.63 + cycle * 0.34
            end
        end
        for _, item in ipairs(abyss.CaveDrips or {}) do
            local part = item.Part
            if part and part.Parent then
                local cycle = (now * item.Speed + item.Phase) % 4.6
                local alpha = math.clamp(cycle / 3.25, 0, 1)
                local dropFloor = item.FloorY or (0.24 * (item.WorldScale or worldScale))
                local y = item.TopY - alpha * (item.TopY - dropFloor)
                part.CFrame = CFrame.new(item.X, y, item.Z)
                part.Transparency = cycle > 3.25 and 1 or (0.24 + alpha * 0.48)
            end
        end
        for _, item in ipairs(abyss.CaveCrystals or {}) do
            local part = item.Part
            if part and part.Parent then
                part.Transparency = math.clamp(item.BaseTransparency + math.sin(now * 1.15 + item.Phase) * 0.055, 0.22, 0.64)
            end
        end
        for _, item in ipairs(abyss.CaveMotes or {}) do
            local part = item.Part
            if part and part.Parent then
                local phase = now * item.Speed + item.Phase
                local position = item.Base + Vector3.new(
                    math.sin(phase * 0.83) * item.Radius,
                    math.sin(phase * 1.17) * item.Radius * 0.65,
                    math.cos(phase * 0.71) * item.Radius
                )
                part.CFrame = CFrame.new(position)
                part.Transparency = math.clamp(item.BaseTransparency + (math.sin(phase * 1.3) + 1) * 0.08, 0.12, 0.48)
            end
        end
        if abyss.AltarRing and abyss.AltarRing.Parent then
            local altarPosition = abyss.AltarPosition or Vector3.zero
            local distance = (Vector2.new(abyss.Position.X, abyss.Position.Z)
                - Vector2.new(altarPosition.X, altarPosition.Z)).Magnitude
            local proximity = 1 - math.clamp((distance - 5 * worldScale) / (20 * worldScale), 0, 1)
            local pulse = (math.sin(now * 2.1) + 1) * 0.5
            abyss.AltarRing.Transparency = 0.76 - proximity * 0.34 - pulse * 0.035
            if abyss.SymbolLight then
                abyss.SymbolLight.Brightness = 1.0 + proximity * 1.25 + pulse * 0.12
            end
        end
        if abyss.WaterfallLight then
            abyss.WaterfallLight.Brightness = 0.92 + (math.sin(now * 1.7) + 1) * 0.11
        end
        for _, item in ipairs(abyss.StructurePulseLights or {}) do
            local light = item.Light
            if light and light.Parent then
                light.Brightness = item.BaseBrightness + (math.sin(now * 0.72 + item.Phase) + 1) * 0.08
            end
        end
    end

    local function startWorkspaceRuntime()
        disconnectList(abyss.ActiveConnections)
        resetInputState()
        connectActive(UIS.InputBegan, function(input)
            if not abyss.Open or not abyss.WorkspaceMode then return end
            if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
                task.defer(function()
                    if type(HubState.CloseSemysAbyss) == "function" then
                        HubState.CloseSemysAbyss(false)
                    end
                end)
            end
        end)
        connectActive(RunService.RenderStepped, function(deltaTime)
            if not abyss.Open or not abyss.WorkspaceMode or IsSemysHubTerminated() then return end
            local character = localPlayer and localPlayer.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not character or not humanoid or not root then
                task.defer(function()
                    if type(HubState.CloseSemysAbyss) == "function" then
                        HubState.CloseSemysAbyss(true)
                    end
                end)
                return
            end
            abyss.WorkspaceCharacter = character
            abyss.WorkspaceHumanoid = humanoid
            abyss.WorkspaceRoot = root
            abyss.Position = root.Position
            local look = root.CFrame.LookVector
            abyss.FacingYaw = math.atan2(look.X, -look.Z)
            local velocity = root.AssemblyLinearVelocity
            local horizontalSpeed = Vector2.new(velocity.X, velocity.Z).Magnitude
            local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
            local landed = grounded and abyss.WasGrounded == false
            abyss.Grounded = grounded
            abyss.WasGrounded = grounded
            updateCaveDecorations(deltaTime, os.clock())
            updateCaveAudio(deltaTime, os.clock(), horizontalSpeed, landed)
        end)
    end

    local function stopRuntime()
        releaseCharacterControls()
        disconnectList(abyss.ActiveConnections)
        resetInputState()
        pcall(function() UIS.MouseBehavior = Enum.MouseBehavior.Default end)
        pcall(function() UIS.MouseIconEnabled = true end)
    end

    local function finishClose()
        abyss.Generation = abyss.Generation + 1
        abyss.Active = false
        abyss.Transitioning = false
        abyss.Open = false
        abyss.OpeningPhase = "idle"
        HubState.SemysAbyssTransitioning = false
        HubState.SemysAbyssOpen = false
        stopRuntime()
        stopCaveAudio(false)
        destroyWorkspaceReturnPortal()
        hideEntryPortal()
        deactivateWorkspaceCave()
        if abyss.ExitButton then abyss.ExitButton.Visible = false end
        if abyss.Hint then abyss.Hint.TextTransparency = 1 end

        if IsSemysHubTerminated() then
            abyss.Snapshot = nil
            pcall(function() UIS.MouseBehavior = Enum.MouseBehavior.Default end)
            pcall(function() UIS.MouseIconEnabled = true end)
        else
            restoreSnapshot()
        end

        if abyss.Fade then
            local fade = abyss.Fade
            fade.BackgroundTransparency = 0
            pcall(function()
                TweenService:Create(fade, TweenInfo.new(
                    0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out
                ), { BackgroundTransparency = 1 }):Play()
            end)
        end
        if abyss.Flash then abyss.Flash.BackgroundTransparency = 1 end

        task.delay(0.32, function()
            if abyss.Gui and abyss.Gui.Parent then abyss.Gui.Enabled = false end
        end)

        if type(HubState.SignalGuiVisibilityChanged) == "function" then
            pcall(HubState.SignalGuiVisibilityChanged)
        end
    end

    HubState.OpenSemysAbyss = function()
        if abyss.Open or abyss.Transitioning then return false, "busy" end
        if IsSemysHubTerminated() then return false, "terminated" end
        if not localPlayer then
            reportAbyssError("Start", "LocalPlayer 不可用")
            return false, "no_local_player"
        end

        abyss.Generation = abyss.Generation + 1
        local token = abyss.Generation
        abyss.Open = true
        abyss.Active = false
        abyss.Transitioning = true
        abyss.LastError = nil
        HubState.SemysAbyssOpen = true
        HubState.SemysAbyssTransitioning = true

        local preflightOk, preflightError = pcall(function()
            captureSnapshot()
            buildGui()
            if not abyss.Gui or not abyss.Gui.Parent then error("GUI 创建失败") end
            abyss.Gui.Enabled = true
            if abyss.Fade then abyss.Fade.BackgroundTransparency = 1 end
            if abyss.Flash then abyss.Flash.BackgroundTransparency = 1 end
            if abyss.Hint then abyss.Hint.TextTransparency = 1 end
            setOpeningPhase("正在进入")
            applyAccent()
        end)
        if not preflightOk then
            reportAbyssError("准备", preflightError)
            finishClose()
            return false, "preflight_failed"
        end

        task.spawn(function()
            local ok, errorMessage = pcall(function()
                lowerMusic()
                setHubVisibility(true)
                sinkCharacterControls()

                buildCaveWorld()
                if not isAlive(token) then error("已取消") end

                local entryOk, entryError = runWorkspaceReturnPortalSequence(token, true)
                if not entryOk then error(entryError or "入场动画失败") end
                if not isAlive(token) then error("已取消") end

                local workspaceOk, workspaceError = activateWorkspaceCave()
                if not workspaceOk then error(workspaceError) end
                if not isAlive(token) then error("已取消") end

                startCaveAudio()
                startWorkspaceRuntime()
                abyss.Active = true

                hideEntryPortal()
                destroyWorkspaceReturnPortal()
                pcall(function() ContextActionService:UnbindAction(RETURN_ACTION_NAME) end)
                abyss.WorkspaceReturnInProgress = false

                if abyss.Fade then
                    abyss.Fade.BackgroundTransparency = 0
                    tweenAndWait(abyss.Fade, 0.28, { BackgroundTransparency = 1 },
                        Enum.EasingStyle.Quad, Enum.EasingDirection.Out, token)
                end
                if abyss.Flash then abyss.Flash.BackgroundTransparency = 1 end

                abyss.Transitioning = false
                abyss.OpeningPhase = "active"
                HubState.SemysAbyssTransitioning = false
                abyss.ExitButton.Visible = true
                if abyss.Hint then
                    TweenService:Create(
                        abyss.Hint,
                        TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                        { TextTransparency = 0.18 }
                    ):Play()
                end
            end)
            if not ok and abyss.Open and abyss.Generation == token then
                local message = tostring(errorMessage or "未知错误")
                finishClose()
                reportAbyssError("打开", message)
            end
        end)

        task.delay(20, function()
            if abyss.Open and abyss.Generation == token and abyss.Transitioning then
                finishClose()
                reportAbyssError("超时", "加载时间过长")
            end
        end)

        return true
    end

    HubState.CloseSemysAbyss = function(skipAnimation)
        if not abyss.Open then return false end

        if abyss.WorkspaceMode and not skipAnimation then
            if abyss.Transitioning or abyss.WorkspaceReturnInProgress then return false end
            abyss.Generation += 1
            local token = abyss.Generation
            abyss.Transitioning = true
            abyss.Active = false
            HubState.SemysAbyssTransitioning = true
            if abyss.ExitButton then abyss.ExitButton.Visible = false end
            if abyss.Hint then abyss.Hint.TextTransparency = 1 end
            if abyss.Fade then abyss.Fade.BackgroundTransparency = 1 end
            if abyss.Flash then abyss.Flash.BackgroundTransparency = 1 end
            task.spawn(function()
                local ok, result, errorMessage = pcall(function()
                    local sequenceOk, sequenceError = runWorkspaceReturnPortalSequence(token, false)
                    return sequenceOk, sequenceError
                end)
                if abyss.Open and abyss.Generation == token then
                    if not ok or result ~= true then
                        local detail = not ok and tostring(result) or tostring(errorMessage or "unknown")
                        pcall(function() warn("[SEMYS][RETURN] " .. detail) end)
                        pcall(function() notify("SEMYS", "返回失败: " .. detail) end)
                    end
                    finishClose()
                end
            end)
            return true
        end

        if skipAnimation or not abyss.Active or IsSemysHubTerminated() then
            finishClose()
            return true
        end
        return false
    end

    HubState.ToggleSemysAbyss = function()
        if abyss.Open then return HubState.CloseSemysAbyss(false) end
        return HubState.OpenSemysAbyss()
    end

    HubState.CleanupSemysAbyss = function(skipAnimation)
        if abyss.ApplyAccentWrapper and HubState.ApplyAccentColor == abyss.ApplyAccentWrapper then
            HubState.ApplyAccentColor = abyss.PreviousApplyAccent
        end
        if abyss.Open then
            if skipAnimation == false then
                HubState.CloseSemysAbyss(false)
                return
            end
            finishClose()
        else
            stopRuntime()
            stopCaveAudio(true)
            restoreSnapshot()
        end
        disconnectList(abyss.PermanentConnections)
        for index = #abyss.CachedRoots, 1, -1 do
            safeDestroy(abyss.CachedRoots[index])
            abyss.CachedRoots[index] = nil
        end
        abyss.AccentObjects = {}
        hideEntryPortal()
        abyss.PortalOuter = nil
        abyss.PortalInner = nil
        abyss.PortalRocks = nil
        abyss.PortalCenter = nil
        abyss.PortalCFrame = nil
        abyss.PortalRockData = nil
        deactivateWorkspaceCave()
        restoreOriginalSky()
        abyss.WorkspaceOrigin = nil
        abyss.WorkspaceTranslated = false
        abyss.WorkspaceCollisionsConfigured = false
        abyss.WorkspaceReturnInProgress = false
        abyss.WorkspaceReturnPortal = nil
        abyss.WorkspaceReturnPortalOuter = nil
        abyss.WorkspaceReturnPortalInner = nil
        abyss.WorkspaceReturnPortalRocks = nil
        abyss.WorkspaceReturnPortalCenter = nil
        abyss.WorkspaceReturnTracks = nil
        abyss.WorldScale = 1
        abyss.Built = false
        abyss.WorldBuilt = false
        abyss.Gui = nil
        abyss.AbyssScene = nil
    end

    connectPermanent(localPlayer.CharacterAdded, function()
        if abyss.Open then
            task.defer(function()
                if type(HubState.CloseSemysAbyss) == "function" then
                    HubState.CloseSemysAbyss(true)
                end
            end)
        end
    end)
    connectPermanent(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
        if abyss.Open then
            task.defer(function()
                if type(HubState.CloseSemysAbyss) == "function" then
                    HubState.CloseSemysAbyss(true)
                end
            end)
        end
    end)

    abyss.PreviousApplyAccent = HubState.ApplyAccentColor
    abyss.ApplyAccentWrapper = function(newColor)
        if type(abyss.PreviousApplyAccent) == "function" then
            abyss.PreviousApplyAccent(newColor)
        elseif typeof(newColor) == "Color3" then
            HubState.AccentColor = newColor
        end
        applyAccent()
    end
    HubState.ApplyAccentColor = abyss.ApplyAccentWrapper
    HubState.ApplySemysAbyssAccent = applyAccent
end)()

    function FengUI:ToggleDomainExpansion()
        local hub = rawget(_G, "HubState")
        if type(hub) == "table" and type(hub.ToggleSemysAbyss) == "function" then
            return hub.ToggleSemysAbyss()
        end
        return false, "not_ready"
    end

    function FengUI:OpenDomainExpansion()
        local hub = rawget(_G, "HubState")
        if type(hub) == "table" and type(hub.OpenSemysAbyss) == "function" then
            return hub.OpenSemysAbyss()
        end
        return false, "not_ready"
    end

    function FengUI:CloseDomainExpansion(skipAnimation)
        local hub = rawget(_G, "HubState")
        if type(hub) == "table" and type(hub.CloseSemysAbyss) == "function" then
            return hub.CloseSemysAbyss(skipAnimation)
        end
        return false, "not_ready"
    end

    function FengUI:IsDomainExpansionOpen()
        local hub = rawget(_G, "HubState")
        local abyss = type(hub) == "table" and hub.SemysAbyss or nil
        return type(abyss) == "table" and abyss.Open == true
    end
end)()

return FengUI
