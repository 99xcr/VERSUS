-- VESTA v5 Mobile — Combat + ESP + Chams + Hitbox
-- Fully touch-friendly UI
-- Any server · Any target

if getgenv().VestaStop then getgenv().VestaStop() end

local Players      = game:GetService("Players")
local RS           = game:GetService("ReplicatedStorage")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local CoreGui      = game:GetService("CoreGui")

local lp     = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Config = RS:WaitForChild("Configuration")

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CFG = {
    LeadMargin       = 0.048,
    ExtraLeadPerStud = 0.0018,
    ReachSlack       = 1.9,
    ActionGap        = 0.105,
    HitExtraBusy     = 0.16,
    VelocityPred     = true,
    AutoFace         = true,

    Hitbox_Enabled   = true,
    Hitbox_Size      = 25,
    Hitbox_Color     = Color3.fromRGB(255, 60, 60),
    Hitbox_Transparency = 0.65,

    ESP_Enabled      = true,
    ESP_MaxDist      = 300,
    ESP_Box          = true,
    ESP_Name         = true,
    ESP_Health       = true,
    ESP_Distance     = true,
    ESP_Weapon       = true,
    ESP_State        = true,
    ESP_Chams        = true,

    Color_Box        = Color3.fromRGB(255, 70, 70),
    Color_Name       = Color3.fromRGB(255, 255, 255),
    Color_Distance   = Color3.fromRGB(180, 180, 210),
    Color_Weapon     = Color3.fromRGB(220, 190, 120),
    Color_State      = Color3.fromRGB(255, 170, 80),
    Color_Chams      = Color3.fromRGB(255, 50, 50),
    Color_Chams_Fill = Color3.fromRGB(255, 40, 40),
    Chams_Fill_Transparency = 0.55,
    Chams_Outline_Transparency = 0.15,

    Debug = false,

    Hotkeys = {
        Dodge     = Enum.KeyCode.Q,
        Parry     = Enum.KeyCode.E,
        Hit       = Enum.KeyCode.R,
        ESP       = Enum.KeyCode.F,
        Hitbox    = Enum.KeyCode.G,
        Chams     = Enum.KeyCode.H,
        AutoFace  = Enum.KeyCode.T,
        ToggleUI  = Enum.KeyCode.RightControl,
    },
}

local Flags = {
    Dodge    = false,
    Parry    = false,
    Hit      = false,
    ESP      = true,
    Hitbox   = true,
    Chams    = true,
    AutoFace = true,
}

local Status = { Dodge = "off", Parry = "off", Hit = "off", Info = "idle" }

----------------------------------------------------------------
-- ANIM DATA
----------------------------------------------------------------
local anims = RS:WaitForChild("LocalAssets"):WaitForChild("Animations")

local function idOf(s)
    return tostring(s):match("%d+$")
end

local SWINGS = {}
for _, n in ipairs({1, 2}) do
    SWINGS[idOf(anims["Katana_Swing" .. n].AnimationId)]     = { w = "Katana",     hit = 0.150, last = 0.35 }
    SWINGS[idOf(anims["Greatsword_Swing" .. n].AnimationId)] = { w = "Greatsword", hit = 0.167, last = 0.467 }
end

local PARRY_ID = idOf(anims.Greatsword_Parry.AnimationId)
local STUN_ID  = idOf(anims.Greatsword_Stun.AnimationId)

local function log(...)
    if CFG.Debug then print("[V]", ...) end
end

----------------------------------------------------------------
-- HELPERS
----------------------------------------------------------------
local okGuard, SpawnGuard = pcall(require, RS.LocalModules.Gameplay.SpawnGuard)

local function guarded(c)
    if not okGuard then return false end
    local ok, r = pcall(SpawnGuard.IsGuarded, c)
    return ok and r == true
end

local function alive(c)
    if not c then return end
    local h = c:FindFirstChildOfClass("Humanoid")
    local r = c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return h, r end
end

local function getWeapon(m)
    local tool = m:FindFirstChildOfClass("Tool")
    return tool and tool.Name or "-"
end

local function opponents()
    local list, seen = {}, {}
    local folders = {
        workspace:FindFirstChild("Characters"),
        workspace:FindFirstChild("AIBots"),
        workspace,
    }
    for _, folder in ipairs(folders) do
        if folder then
            for _, m in ipairs(folder:GetChildren()) do
                if m:IsA("Model") and m ~= lp.Character and not seen[m] and alive(m) then
                    seen[m] = true
                    list[#list + 1] = m
                end
            end
        end
    end
    return list
end

local function tracks(m)
    local h = m:FindFirstChildOfClass("Humanoid")
    local a = h and h:FindFirstChildOfClass("Animator")
    return a and a:GetPlayingAnimationTracks() or {}
end

----------------------------------------------------------------
-- HITBOX EXPANDER
----------------------------------------------------------------
local originalSizes = setmetatable({}, { __mode = "k" })
local hitboxVisuals = {}

local function applyHitbox(m)
    local _, root = alive(m)
    if not root then return end

    if not originalSizes[root] then
        originalSizes[root] = root.Size
    end

    if Flags.Hitbox and CFG.Hitbox_Enabled then
        local mult = 1 + (CFG.Hitbox_Size / 25)
        local newSize = originalSizes[root] * mult
        root.Size = newSize
        root.Transparency = math.clamp(CFG.Hitbox_Transparency, 0.35, 0.9)
        root.Color = CFG.Hitbox_Color
        root.Material = Enum.Material.ForceField

        if not hitboxVisuals[m] or not hitboxVisuals[m].Parent then
            local vis = Instance.new("Part")
            vis.Name = "VHB"
            vis.Anchored = true
            vis.CanCollide = false
            vis.CanQuery = false
            vis.CanTouch = false
            vis.Material = Enum.Material.ForceField
            vis.Parent = workspace
            hitboxVisuals[m] = vis
        end
        local vis = hitboxVisuals[m]
        vis.CFrame = root.CFrame
        vis.Size = newSize
        vis.Color = CFG.Hitbox_Color
        vis.Transparency = CFG.Hitbox_Transparency
        vis.Visible = true
    else
        if originalSizes[root] then
            root.Size = originalSizes[root]
            root.Transparency = 1
            root.Material = Enum.Material.Plastic
        end
        if hitboxVisuals[m] then
            hitboxVisuals[m].Visible = false
        end
    end
end

local function cleanupHitbox(m)
    local _, root = alive(m)
    if root and originalSizes[root] then
        root.Size = originalSizes[root]
        root.Transparency = 1
        root.Material = Enum.Material.Plastic
    end
    if hitboxVisuals[m] then
        hitboxVisuals[m]:Destroy()
        hitboxVisuals[m] = nil
    end
end

local function updateHitboxes()
    local seen = {}
    for _, m in ipairs(opponents()) do
        seen[m] = true
        applyHitbox(m)
    end
    for m in pairs(hitboxVisuals) do
        if not seen[m] then cleanupHitbox(m) end
    end
end

----------------------------------------------------------------
-- CHAMS
----------------------------------------------------------------
local chamsFolder = Instance.new("Folder")
chamsFolder.Name = "VCH"
chamsFolder.Parent = (gethui and gethui()) or CoreGui

local chams = {}

local function applyChams(m)
    if not Flags.Chams or not CFG.ESP_Chams then
        if chams[m] then
            chams[m]:Destroy()
            chams[m] = nil
        end
        return
    end

    local h = chams[m]
    if not h or not h.Parent then
        h = Instance.new("Highlight")
        h.Name = "VCH"
        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        h.Parent = chamsFolder
        chams[m] = h
    end

    h.Adornee = m
    h.FillColor = CFG.Color_Chams_Fill
    h.OutlineColor = CFG.Color_Chams
    h.FillTransparency = CFG.Chams_Fill_Transparency
    h.OutlineTransparency = CFG.Chams_Outline_Transparency
    h.Enabled = true
end

local function updateChams()
    local seen = {}
    for _, m in ipairs(opponents()) do
        seen[m] = true
        applyChams(m)
    end
    for m, h in pairs(chams) do
        if not seen[m] then
            h:Destroy()
            chams[m] = nil
        end
    end
end

----------------------------------------------------------------
-- ACTION RESOLVER
----------------------------------------------------------------
local actions, actionTool = {}, nil
local lastScan = 0

local function resolve(tool)
    if tool == actionTool and (next(actions) or os.clock() - lastScan < 0.8) then return end
    lastScan = os.clock()
    actions, actionTool = {}, tool
    if not tool then return end

    local systems = tool:FindFirstChild("Systems")
    local script  = systems and systems:FindFirstChildWhichIsA("LocalScript")
    if not script then return end

    for _, f in ipairs(getgc(false)) do
        if type(f) == "function" and islclosure(f) then
            local ok, env = pcall(getfenv, f)
            if ok and rawget(env, "script") == script then
                local name = debug.info(f, "n")
                if name == "Activate" then
                    actions.Hit = f
                elseif name == "Dash" then
                    actions.Dodge = f
                else
                    local okc, consts = pcall(debug.getconstants, f)
                    if okc and table.find(consts, "Greatsword_Parry_Time") then
                        actions.Parry = f
                    end
                end
            end
        end
    end
end

----------------------------------------------------------------
-- FIRE + FACE
----------------------------------------------------------------
local ready     = { Dodge = 0, Parry = 0, Hit = 0 }
local busyUntil = 0

local function faceTarget(root, targetRoot)
    if not Flags.AutoFace or not root or not targetRoot then return end
    local look = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
    root.CFrame = CFrame.lookAt(root.Position, look)
end

local function fire(kind, cooldown, busy, targetRoot)
    local f = actions[kind]
    local now = os.clock()
    if not f or now < ready[kind] or now < busyUntil then return false end

    local _, myRoot = alive(lp.Character)
    if myRoot and targetRoot then
        faceTarget(myRoot, targetRoot)
    end

    ready[kind] = now + (cooldown or 0.3)
    busyUntil   = now + (busy or CFG.ActionGap)

    task.spawn(function()
        pcall(f, "Vesta", Enum.UserInputState.Begin, nil)
    end)
    return true
end

----------------------------------------------------------------
-- PREDICTION
----------------------------------------------------------------
local function predictPos(root, t)
    if not CFG.VelocityPred then return root.Position end
    return root.Position + root.AssemblyLinearVelocity * t
end

local function inReach(attackerRoot, victimRoot, weapon, slack, predTime)
    local size = Config:GetAttribute(weapon .. "_Hitbox_Size")
    local off  = Config:GetAttribute(weapon .. "_Hitbox_Offset")
    if not size or not off then return false end

    local targetPos = predictPos(victimRoot, predTime or 0)
    local rel = attackerRoot.CFrame:PointToObjectSpace(targetPos) - off
    return math.abs(rel.X) <= size.X/2 + slack
       and math.abs(rel.Y) <= size.Y/2 + slack
       and math.abs(rel.Z) <= size.Z/2 + slack
end

local function getLead(distance)
    return CFG.LeadMargin + (distance * CFG.ExtraLeadPerStud)
end

local function incoming(myRoot)
    local bestEta, bestModel = math.huge, nil
    for _, m in ipairs(opponents()) do
        local _, root = alive(m)
        if root then
            local dist = (root.Position - myRoot.Position).Magnitude
            local lead = getLead(dist)
            for _, t in ipairs(tracks(m)) do
                local anim = t.Animation
                if anim then
                    local s = SWINGS[idOf(anim.AnimationId)]
                    if s and t.Speed > 0 then
                        local eta = (s.hit - t.TimePosition) / t.Speed
                        if eta <= lead and t.TimePosition <= s.last then
                            if inReach(root, myRoot, s.w, CFG.ReachSlack, eta) then
                                if eta < bestEta then
                                    bestEta = eta
                                    bestModel = m
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return bestModel, bestEta
end

----------------------------------------------------------------
-- STATE / VULNERABILITY
----------------------------------------------------------------
local dodgedAt  = setmetatable({}, { __mode = "k" })
local dodgeSeen = setmetatable({}, { __mode = "k" })

local function getState(m)
    if guarded(m) or m:GetAttribute("Finisher") or m:FindFirstChildOfClass("ForceField") then
        return "protected"
    end
    if m:GetAttribute("Stunned") then return "stunned" end

    for _, t in ipairs(tracks(m)) do
        local id = t.Animation and idOf(t.Animation.AnimationId)
        if id == PARRY_ID then return "parrying" end
        if id == STUN_ID  then return "stunned" end
        local s = SWINGS[id]
        if s then
            if t.TimePosition < s.hit then return "swinging"
            elseif t.TimePosition <= s.last then return "active"
            else return "recovering" end
        end
    end

    local d = m:GetAttribute("Dodge")
    if d ~= dodgeSeen[m] then
        dodgeSeen[m] = d
        if d then dodgedAt[m] = os.clock() end
    end
    if os.clock() - (dodgedAt[m] or -1e9) < (Config:GetAttribute("Katana_Dodge_Time") or 0.4) then
        return "dodging"
    end
    return "idle"
end

local function vulnerable(m)
    local state = getState(m)
    if state == "protected" or state == "parrying" or state == "dodging" then
        return false, state
    end
    if state == "stunned" or state == "recovering" or state == "active" then
        return true, state
    end
    if os.clock() - (dodgedAt[m] or -1e9) < (Config:GetAttribute("Katana_Dodge_CD") or 1.2) then
        return true, "dodge spent"
    end
    return false, "no window"
end

----------------------------------------------------------------
-- ESP
----------------------------------------------------------------
local ESPFolder = Instance.new("Folder")
ESPFolder.Name = "VESP"
ESPFolder.Parent = (gethui and gethui()) or CoreGui

local drawings = {}

local function clearESP(m)
    local d = drawings[m]
    if d then
        for _, v in pairs(d) do
            if typeof(v) == "Instance" then v:Destroy() end
        end
        drawings[m] = nil
    end
end

local function makeText(size, color)
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.Size = UDim2.fromOffset(220, size)
    t.Font = Enum.Font.GothamMedium
    t.TextSize = size
    t.TextColor3 = color
    t.TextStrokeTransparency = 0.55
    t.TextXAlignment = Enum.TextXAlignment.Center
    t.Visible = false
    t.Parent = ESPFolder
    return t
end

local function ensureESP(m)
    if drawings[m] then return drawings[m] end

    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.Parent = ESPFolder
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1.5
    stroke.Parent = box

    local healthBg = Instance.new("Frame")
    healthBg.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
    healthBg.BorderSizePixel = 0
    healthBg.Visible = false
    healthBg.Parent = ESPFolder
    local healthFill = Instance.new("Frame")
    healthFill.BorderSizePixel = 0
    healthFill.Parent = healthBg

    drawings[m] = {
        box = box,
        healthBg = healthBg,
        healthFill = healthFill,
        name = makeText(13, CFG.Color_Name),
        dist = makeText(12, CFG.Color_Distance),
        weapon = makeText(12, CFG.Color_Weapon),
        state = makeText(12, CFG.Color_State),
    }
    return drawings[m]
end

local function updateESP()
    if not Flags.ESP then
        for m in pairs(drawings) do clearESP(m) end
        return
    end

    local _, myRoot = alive(lp.Character)
    if not myRoot then return end

    local seen = {}
    for _, m in ipairs(opponents()) do
        local hum, root = alive(m)
        if hum and root then
            local dist = (root.Position - myRoot.Position).Magnitude
            if dist <= CFG.ESP_MaxDist then
                seen[m] = true
                local d = ensureESP(m)
                local pos, onScreen = Camera:WorldToViewportPoint(root.Position)

                if onScreen and pos.Z > 0 then
                    local scale = math.clamp(1 / (dist * 0.017), 0.4, 2.6)
                    local w, h = 46 * scale, 68 * scale
                    local x, y = pos.X - w/2, pos.Y - h/2

                    if CFG.ESP_Box then
                        d.box.Visible = true
                        d.box.Position = UDim2.fromOffset(x, y)
                        d.box.Size = UDim2.fromOffset(w, h)
                        local state = getState(m)
                        d.box.UIStroke.Color = (state == "stunned" or state == "recovering")
                            and Color3.fromRGB(80, 255, 130) or CFG.Color_Box
                    else
                        d.box.Visible = false
                    end

                    if CFG.ESP_Health then
                        local hp = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                        d.healthBg.Visible = true
                        d.healthBg.Position = UDim2.fromOffset(x - 7, y)
                        d.healthBg.Size = UDim2.fromOffset(4, h)
                        d.healthFill.Size = UDim2.new(1, 0, hp, 0)
                        d.healthFill.Position = UDim2.new(0, 0, 1 - hp, 0)
                        d.healthFill.BackgroundColor3 = Color3.fromRGB(255 - hp*180, 50 + hp*170, 70)
                    else
                        d.healthBg.Visible = false
                    end

                    if CFG.ESP_Name then
                        d.name.Visible = true
                        d.name.Text = m.Name
                        d.name.TextColor3 = CFG.Color_Name
                        d.name.Position = UDim2.fromOffset(pos.X - 110, y - 16)
                    else d.name.Visible = false end

                    if CFG.ESP_Distance then
                        d.dist.Visible = true
                        d.dist.Text = string.format("%.0f m", dist)
                        d.dist.TextColor3 = CFG.Color_Distance
                        d.dist.Position = UDim2.fromOffset(pos.X - 110, y + h + 2)
                    else d.dist.Visible = false end

                    if CFG.ESP_Weapon then
                        d.weapon.Visible = true
                        d.weapon.Text = getWeapon(m)
                        d.weapon.TextColor3 = CFG.Color_Weapon
                        d.weapon.Position = UDim2.fromOffset(pos.X - 110, y + h + 15)
                    else d.weapon.Visible = false end

                    if CFG.ESP_State then
                        d.state.Visible = true
                        d.state.Text = getState(m)
                        d.state.TextColor3 = CFG.Color_State
                        d.state.Position = UDim2.fromOffset(pos.X - 110, y + h + 28)
                    else d.state.Visible = false end
                else
                    for _, v in pairs(d) do
                        if typeof(v) == "Instance" then v.Visible = false end
                    end
                end
            end
        end
    end
    for m in pairs(drawings) do
        if not seen[m] then clearESP(m) end
    end
end

----------------------------------------------------------------
-- MAIN LOOP
----------------------------------------------------------------
local function step()
    local c = lp.Character
    local h, root = alive(c)
    local tool = h and c:FindFirstChildOfClass("Tool")
    resolve(tool)

    local block = not h and "dead"
        or not tool and "no weapon"
        or c:GetAttribute("Stunned") and "stunned"
        or c:GetAttribute("Finisher") and "finisher"
        or guarded(c) and "spawn guard"

    for k in pairs(Flags) do
        if k ~= "ESP" and k ~= "AutoFace" and k ~= "Hitbox" and k ~= "Chams" then
            Status[k] = not Flags[k] and "off" or block or (not actions[k] and "n/a") or "watching"
        end
    end

    if block then
        Status.Info = block
        return
    end

    local opps = opponents()
    if #opps == 0 then
        Status.Info = "no targets"
        return
    end

    Status.Info = string.format("%d tgt · HB %d · ping %.0fms", #opps, CFG.Hitbox_Size, lp:GetNetworkPing()*1000)

    if (Flags.Dodge and actions.Dodge) or (Flags.Parry and actions.Parry) then
        local attacker, eta = incoming(root)
        if attacker then
            local _, aRoot = alive(attacker)
            if Flags.Parry and fire("Parry", Config:GetAttribute("Greatsword_Parry_CD"), Config:GetAttribute("Greatsword_Parry_Time"), aRoot) then
                Status.Parry = string.format("parry %.0fms", eta*1000)
                return
            end
            if Flags.Dodge and fire("Dodge", Config:GetAttribute("Katana_Dodge_CD"), CFG.ActionGap, aRoot) then
                Status.Dodge = string.format("dodge %.0fms", eta*1000)
                return
            end
            return
        end
    end

    if Flags.Hit and actions.Hit then
        local weapon = (tool.Name == "Greatsword") and "Greatsword" or "Katana"
        table.sort(opps, function(a, b)
            local _, ra = alive(a)
            local _, rb = alive(b)
            if not ra then return false end
            if not rb then return true end
            return (ra.Position - root.Position).Magnitude < (rb.Position - root.Position).Magnitude
        end)

        for _, m in ipairs(opps) do
            local _, r = alive(m)
            if r and inReach(root, r, weapon, 0, 0.12) then
                local ok, why = vulnerable(m)
                Status.Hit = why
                if ok then
                    fire("Hit", Config:GetAttribute(weapon .. "_Swing_CD"), CFG.ActionGap + CFG.HitExtraBusy, r)
                    return
                end
            end
        end
    end
end

----------------------------------------------------------------
-- MOBILE-FRIENDLY GUI
----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "VUI_" .. tostring(math.random(10000, 99999))
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.Parent = (gethui and gethui()) or lp:WaitForChild("PlayerGui")

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(300, 510)
main.Position = UDim2.fromOffset(16, 80)
main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(55, 55, 75)
stroke.Thickness = 1.2
stroke.Parent = main

-- Title bar (drag area)
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 40)
titleBar.BackgroundColor3 = Color3.fromRGB(24, 24, 34)
titleBar.BorderSizePixel = 0
titleBar.Parent = main
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -50, 1, 0)
title.Position = UDim2.fromOffset(14, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 16
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(235, 235, 250)
title.Text = "VESTA  ·  Mobile"
title.Parent = titleBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(32, 32)
closeBtn.Position = UDim2.new(1, -36, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(55, 30, 35)
closeBtn.Text = "×"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 20
closeBtn.TextColor3 = Color3.fromRGB(255, 160, 160)
closeBtn.Parent = titleBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

----------------------------------------------------------------
-- TOGGLE BUTTONS (big + clear white ON/OFF)
----------------------------------------------------------------
local function createToggle(name, yPos)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(1, -20, 0, 42)
    btn.Position = UDim2.fromOffset(10, yPos)
    btn.BackgroundColor3 = Color3.fromRGB(30, 30, 42)
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.Parent = main
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    -- Left colored indicator bar
    local bar = Instance.new("Frame")
    bar.Size = UDim2.fromOffset(5, 26)
    bar.Position = UDim2.fromOffset(10, 8)
    bar.BackgroundColor3 = Color3.fromRGB(70, 70, 95)
    bar.BorderSizePixel = 0
    bar.Parent = btn
    Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3)

    -- Feature name
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.55, 0, 1, 0)
    label.Position = UDim2.fromOffset(24, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 15
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextColor3 = Color3.fromRGB(230, 230, 245)
    label.Text = name
    label.Parent = btn

    -- White ON / OFF pill
    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(64, 26)
    pill.Position = UDim2.new(1, -76, 0.5, -13)
    pill.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
    pill.BorderSizePixel = 0
    pill.Parent = btn
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

    local pillText = Instance.new("TextLabel")
    pillText.Size = UDim2.new(1, 0, 1, 0)
    pillText.BackgroundTransparency = 1
    pillText.Font = Enum.Font.GothamBold
    pillText.TextSize = 13
    pillText.TextColor3 = Color3.fromRGB(255, 255, 255)
    pillText.Text = "OFF"
    pillText.Parent = pill

    return btn, bar, pill, pillText
end

local toggles = {}
local order = {"Dodge", "Parry", "Hit", "ESP", "Chams", "Hitbox", "AutoFace"}
local y = 50
for _, name in ipairs(order) do
    local btn, bar, pill, pillText = createToggle(name, y)
    toggles[name] = {
        btn = btn,
        bar = bar,
        pill = pill,
        pillText = pillText
    }
    y = y + 48
end

----------------------------------------------------------------
-- HITBOX SIZE CONTROLS
----------------------------------------------------------------
local sizeLabel = Instance.new("TextLabel")
sizeLabel.Size = UDim2.new(1, -20, 0, 22)
sizeLabel.Position = UDim2.fromOffset(10, y + 6)
sizeLabel.BackgroundTransparency = 1
sizeLabel.Font = Enum.Font.GothamMedium
sizeLabel.TextSize = 14
sizeLabel.TextColor3 = Color3.fromRGB(210, 210, 230)
sizeLabel.TextXAlignment = Enum.TextXAlignment.Left
sizeLabel.Text = "Hitbox Size: " .. CFG.Hitbox_Size
sizeLabel.Parent = main

local function makeSizeButton(text, xPos, callback)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(58, 34)
    b.Position = UDim2.fromOffset(xPos, y + 32)
    b.BackgroundColor3 = Color3.fromRGB(40, 40, 58)
    b.Text = text
    b.Font = Enum.Font.GothamBold
    b.TextSize = 16
    b.TextColor3 = Color3.fromRGB(240, 240, 255)
    b.AutoButtonColor = false
    b.Parent = main
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    b.MouseButton1Click:Connect(callback)
    return b
end

makeSizeButton("-10", 10, function()
    CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size - 10, 1, 100)
end)
makeSizeButton("-1", 76, function()
    CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size - 1, 1, 100)
end)
makeSizeButton("+1", 142, function()
    CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size + 1, 1, 100)
end)
makeSizeButton("+10", 208, function()
    CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size + 10, 1, 100)
end)

----------------------------------------------------------------
-- COLOR PRESETS
----------------------------------------------------------------
local colorY = y + 76
local presets = {
    Color3.fromRGB(255, 55, 55),
    Color3.fromRGB(55, 255, 110),
    Color3.fromRGB(60, 140, 255),
    Color3.fromRGB(255, 200, 50),
    Color3.fromRGB(200, 80, 255),
}

for i, col in ipairs(presets) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(48, 28)
    b.Position = UDim2.fromOffset(10 + (i-1)*56, colorY)
    b.BackgroundColor3 = col
    b.Text = ""
    b.AutoButtonColor = false
    b.Parent = main
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(function()
        CFG.Color_Chams = col
        CFG.Color_Chams_Fill = col
        CFG.Color_Box = col
        CFG.Hitbox_Color = col
    end)
end

----------------------------------------------------------------
-- INFO + HINT
----------------------------------------------------------------
local infoLbl = Instance.new("TextLabel")
infoLbl.Size = UDim2.new(1, -20, 0, 20)
infoLbl.Position = UDim2.fromOffset(10, 455)
infoLbl.BackgroundTransparency = 1
infoLbl.Font = Enum.Font.Gotham
infoLbl.TextSize = 13
infoLbl.TextColor3 = Color3.fromRGB(140, 140, 165)
infoLbl.TextXAlignment = Enum.TextXAlignment.Left
infoLbl.Text = "idle"
infoLbl.Parent = main

local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(1, -20, 0, 20)
hint.Position = UDim2.fromOffset(10, 478)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.Gotham
hint.TextSize = 12
hint.TextColor3 = Color3.fromRGB(100, 100, 125)
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.Text = "Tap buttons · Drag top bar to move"
hint.Parent = main

----------------------------------------------------------------
-- TOGGLE UPDATE LOGIC
----------------------------------------------------------------
local function updateToggle(name)
    local t = toggles[name]
    if not t then return end
    local on = Flags[name]

    if on then
        t.bar.BackgroundColor3 = Color3.fromRGB(70, 220, 130)
        t.btn.BackgroundColor3 = Color3.fromRGB(26, 40, 36)
        t.pill.BackgroundColor3 = Color3.fromRGB(50, 140, 90)
        t.pillText.Text = "ON"
        t.pillText.TextColor3 = Color3.fromRGB(255, 255, 255)
    else
        t.bar.BackgroundColor3 = Color3.fromRGB(70, 70, 95)
        t.btn.BackgroundColor3 = Color3.fromRGB(30, 30, 42)
        t.pill.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
        t.pillText.Text = "OFF"
        t.pillText.TextColor3 = Color3.fromRGB(255, 255, 255)
    end
end

for name, t in pairs(toggles) do
    t.btn.MouseButton1Click:Connect(function()
        Flags[name] = not Flags[name]
        updateToggle(name)
    end)
end

----------------------------------------------------------------
-- DRAG (works with touch)
----------------------------------------------------------------
local dragging, dragStart, startPos

local function isDragInput(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

titleBar.InputBegan:Connect(function(input)
    if isDragInput(input) then
        dragging = true
        dragStart = input.Position
        startPos = main.Position
    end
end)

UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                  or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

UIS.InputEnded:Connect(function(input)
    if isDragInput(input) then
        dragging = false
    end
end)

----------------------------------------------------------------
-- HOTKEYS (still work on PC)
----------------------------------------------------------------
local conns = {}

conns[#conns+1] = UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    local k = input.KeyCode
    if k == CFG.Hotkeys.Dodge then
        Flags.Dodge = not Flags.Dodge
        updateToggle("Dodge")
    elseif k == CFG.Hotkeys.Parry then
        Flags.Parry = not Flags.Parry
        updateToggle("Parry")
    elseif k == CFG.Hotkeys.Hit then
        Flags.Hit = not Flags.Hit
        updateToggle("Hit")
    elseif k == CFG.Hotkeys.ESP then
        Flags.ESP = not Flags.ESP
        updateToggle("ESP")
    elseif k == CFG.Hotkeys.Chams then
        Flags.Chams = not Flags.Chams
        updateToggle("Chams")
    elseif k == CFG.Hotkeys.Hitbox then
        Flags.Hitbox = not Flags.Hitbox
        updateToggle("Hitbox")
    elseif k == CFG.Hotkeys.AutoFace then
        Flags.AutoFace = not Flags.AutoFace
        updateToggle("AutoFace")
    elseif k == CFG.Hotkeys.ToggleUI then
        main.Visible = not main.Visible
    end
end)

----------------------------------------------------------------
-- HEARTBEAT
----------------------------------------------------------------
conns[#conns+1] = RunService.Heartbeat:Connect(function()
    pcall(step)
    pcall(updateESP)
    pcall(updateChams)
    pcall(updateHitboxes)

    for name in pairs(Flags) do
        updateToggle(name)
    end
    infoLbl.Text = Status.Info or ""
    sizeLabel.Text = "Hitbox Size: " .. CFG.Hitbox_Size
end)

----------------------------------------------------------------
-- UNLOAD
----------------------------------------------------------------
getgenv().VestaStop = function()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    for m in pairs(drawings) do clearESP(m) end
    for m in pairs(chams) do
        if chams[m] then chams[m]:Destroy() end
    end
    for m in pairs(hitboxVisuals) do cleanupHitbox(m) end
    ESPFolder:Destroy()
    chamsFolder:Destroy()
    gui:Destroy()
    getgenv().VestaStop = nil
    getgenv().VestaDebug = nil
end

closeBtn.MouseButton1Click:Connect(getgenv().VestaStop)

getgenv().VestaDebug = {
    Flags = Flags,
    Status = Status,
    CFG = CFG,
}

-- Init visuals
for name in pairs(Flags) do
    updateToggle(name)
end

log("VESTA Mobile loaded")
