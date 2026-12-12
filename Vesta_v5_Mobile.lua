-- VESTA GOD MAX
-- Maximum strength client combat script
-- Mobile + PC · Heavy feature set

if getgenv().VestaStop then getgenv().VestaStop() end

local Players      = game:GetService("Players")
local RS           = game:GetService("ReplicatedStorage")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local CoreGui      = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")

local lp     = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Config = RS:WaitForChild("Configuration")

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CFG = {
    -- Combat
    LeadMargin         = 0.095,
    ExtraLeadPerStud   = 0.0028,
    ReachSlack         = 3.2,
    ActionGap          = 0.07,
    HitExtraBusy       = 0.11,
    VelocityPred       = true,
    AutoFace           = true,
    ParryWindowBoost   = 0.06,
    AggressiveHit      = true,      -- swing even on "idle" if close
    MultiTargetDefence = true,      -- keep watching all threats
    PreferClosest      = true,
    FaceOnThreat       = true,

    -- Hitbox
    Hitbox_Enabled     = true,
    Hitbox_Size        = 40,
    Hitbox_Color       = Color3.fromRGB(255, 45, 45),
    Hitbox_Transparency = 0.5,

    -- ESP / Chams
    ESP_Enabled        = true,
    ESP_MaxDist        = 400,
    ESP_Box            = true,
    ESP_Name           = true,
    ESP_Health         = true,
    ESP_Distance       = true,
    ESP_Weapon         = true,
    ESP_State          = true,
    ESP_Chams          = true,
    ESP_Tracer         = false,

    Color_Box          = Color3.fromRGB(255, 55, 55),
    Color_Name         = Color3.fromRGB(255, 255, 255),
    Color_Distance     = Color3.fromRGB(180, 180, 210),
    Color_Weapon       = Color3.fromRGB(220, 190, 120),
    Color_State        = Color3.fromRGB(255, 170, 80),
    Color_Chams        = Color3.fromRGB(255, 35, 35),
    Color_Chams_Fill   = Color3.fromRGB(255, 25, 25),
    Chams_Fill_Transparency    = 0.48,
    Chams_Outline_Transparency = 0.08,

    -- Extra
    FOV_Circle         = true,
    FOV_Radius         = 80,
    ShowThreatArrow    = true,
    LowHP_Panic        = true,     -- force defensive when low HP
    LowHP_Threshold    = 35,

    Debug = false,
}

local Flags = {
    Dodge     = true,
    Parry     = true,
    Hit       = true,
    ESP       = true,
    Chams     = true,
    Hitbox    = true,
    AutoFace  = true,
    FOV       = true,
    PanicMode = false,
}

local Status = {
    Dodge = "on",
    Parry = "on",
    Hit   = "on",
    Info  = "idle",
    Threat = "none"
}

----------------------------------------------------------------
-- ANIM
----------------------------------------------------------------
local anims = RS:WaitForChild("LocalAssets"):WaitForChild("Animations")

local function idOf(s)
    return tostring(s):match("%d+$")
end

local SWINGS = {}
for _, n in ipairs({1, 2}) do
    SWINGS[idOf(anims["Katana_Swing" .. n].AnimationId)]     = { w = "Katana",     hit = 0.150, last = 0.40 }
    SWINGS[idOf(anims["Greatsword_Swing" .. n].AnimationId)] = { w = "Greatsword", hit = 0.167, last = 0.52 }
end

local PARRY_ID = idOf(anims.Greatsword_Parry.AnimationId)
local STUN_ID  = idOf(anims.Greatsword_Stun.AnimationId)

local function log(...)
    if CFG.Debug then print("[VESTA]", ...) end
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

local function myHP()
    local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
    return h and h.Health or 100, h and h.MaxHealth or 100
end

----------------------------------------------------------------
-- HITBOX
----------------------------------------------------------------
local originalSizes = setmetatable({}, { __mode = "k" })
local hitboxVisuals = {}

local function applyHitbox(m)
    local _, root = alive(m)
    if not root then return end

    if not originalSizes[root] then
        originalSizes[root] = root.Size
    end

    if Flags.Hitbox then
        local mult = 1 + (CFG.Hitbox_Size / 14) -- very strong at high values
        local newSize = originalSizes[root] * mult

        root.Size = newSize
        root.Transparency = math.clamp(CFG.Hitbox_Transparency, 0.25, 0.85)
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
    if not Flags.Chams then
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
    if tool == actionTool and (next(actions) or os.clock() - lastScan < 0.55) then return end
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
    if not (Flags.AutoFace or CFG.FaceOnThreat) then return end
    if not root or not targetRoot then return end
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

    ready[kind] = now + (cooldown or 0.22)
    busyUntil   = now + (busy or CFG.ActionGap)

    task.spawn(function()
        pcall(f, "Vesta", Enum.UserInputState.Begin, nil)
    end)
    return true
end

----------------------------------------------------------------
-- PREDICTION (MAXED)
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
    return CFG.LeadMargin + (distance * CFG.ExtraLeadPerStud) + CFG.ParryWindowBoost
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
                if anim and t.Speed > 0 then
                    local s = SWINGS[idOf(anim.AnimationId)]
                    if s then
                        local eta = (s.hit - t.TimePosition) / t.Speed
                        if eta <= lead and t.TimePosition <= (s.last + 0.10) then
                            if inReach(root, myRoot, s.w, CFG.ReachSlack, math.max(eta, 0)) then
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
-- STATE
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
    if state == "stunned" or state == "recovering" or state == "active" or state == "swinging" then
        return true, state
    end
    if os.clock() - (dodgedAt[m] or -1e9) < (Config:GetAttribute("Katana_Dodge_CD") or 1.2) then
        return true, "dodge spent"
    end
    if CFG.AggressiveHit then
        return true, "open"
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
    t.TextStrokeTransparency = 0.5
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
    stroke.Thickness = 1.6
    stroke.Parent = box

    local healthBg = Instance.new("Frame")
    healthBg.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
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
                    local scale = math.clamp(1 / (dist * 0.016), 0.4, 2.7)
                    local w, h = 48 * scale, 70 * scale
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
                        d.healthBg.Position = UDim2.fromOffset(x - 8, y)
                        d.healthBg.Size = UDim2.fromOffset(5, h)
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
                        d.name.Position = UDim2.fromOffset(pos.X - 110, y - 17)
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
                        d.weapon.Position = UDim2.fromOffset(pos.X - 110, y + h + 16)
                    else d.weapon.Visible = false end

                    if CFG.ESP_State then
                        d.state.Visible = true
                        d.state.Text = getState(m)
                        d.state.TextColor3 = CFG.Color_State
                        d.state.Position = UDim2.fromOffset(pos.X - 110, y + h + 30)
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
-- FOV CIRCLE
----------------------------------------------------------------
local fovCircle = Instance.new("Frame")
fovCircle.Name = "FOV"
fovCircle.BackgroundTransparency = 1
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.Position = UDim2.fromScale(0.5, 0.5)
fovCircle.Size = UDim2.fromOffset(0, 0)
fovCircle.Parent = (gethui and gethui()) or CoreGui

local fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 1.5
fovStroke.Color = Color3.fromRGB(255, 80, 80)
fovStroke.Transparency = 0.4
fovStroke.Parent = fovCircle

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovCircle

local function updateFOV()
    if not Flags.FOV or not CFG.FOV_Circle then
        fovCircle.Visible = false
        return
    end
    fovCircle.Visible = true
    local radius = CFG.FOV_Radius * 3.2
    fovCircle.Size = UDim2.fromOffset(radius*2, radius*2)
end

----------------------------------------------------------------
-- MAIN LOOP
----------------------------------------------------------------
local function step()
    local c = lp.Character
    local h, root = alive(c)
    local tool = h and c:FindFirstChildOfClass("Tool")
    resolve(tool)

    local hp, maxhp = myHP()
    local lowHP = CFG.LowHP_Panic and hp <= CFG.LowHP_Threshold

    if lowHP then
        Flags.PanicMode = true
    end

    local block = not h and "dead"
        or not tool and "no weapon"
        or c:GetAttribute("Stunned") and "stunned"
        or c:GetAttribute("Finisher") and "finisher"
        or guarded(c) and "spawn guard"

    if block then
        Status.Info = block
        Status.Threat = "none"
        return
    end

    local opps = opponents()
    if #opps == 0 then
        Status.Info = "no targets"
        Status.Threat = "none"
        return
    end

    Status.Info = string.format("%d tgt · HB %d · HP %.0f · %.0fms", #opps, CFG.Hitbox_Size, hp, lp:GetNetworkPing()*1000)

    -- DEFENCE (always priority)
    if (Flags.Parry and actions.Parry) or (Flags.Dodge and actions.Dodge) or Flags.PanicMode then
        local attacker, eta = incoming(root)
        if attacker then
            Status.Threat = attacker.Name
            local _, aRoot = alive(attacker)

            -- Force face threat
            if CFG.FaceOnThreat and aRoot then
                faceTarget(root, aRoot)
            end

            if Flags.Parry and actions.Parry then
                local cd = Config:GetAttribute("Greatsword_Parry_CD") or 0.75
                local busy = Config:GetAttribute("Greatsword_Parry_Time") or 0.35
                if fire("Parry", cd * 0.95, busy, aRoot) then
                    Status.Parry = string.format("PARRY %.0fms", (eta or 0)*1000)
                    return
                end
            end

            if Flags.Dodge and actions.Dodge then
                local cd = Config:GetAttribute("Katana_Dodge_CD") or 1.0
                if fire("Dodge", cd * 0.95, CFG.ActionGap, aRoot) then
                    Status.Dodge = string.format("DODGE %.0fms", (eta or 0)*1000)
                    return
                end
            end
            return
        else
            Status.Threat = "none"
        end
    end

    -- OFFENCE (skip if panic and very low)
    if Flags.Hit and actions.Hit and not (Flags.PanicMode and hp < 20) then
        local weapon = (tool.Name == "Greatsword") and "Greatsword" or "Katana"

        if CFG.PreferClosest then
            table.sort(opps, function(a, b)
                local _, ra = alive(a)
                local _, rb = alive(b)
                if not ra then return false end
                if not rb then return true end
                return (ra.Position - root.Position).Magnitude < (rb.Position - root.Position).Magnitude
            end)
        end

        for _, m in ipairs(opps) do
            local _, r = alive(m)
            if r and inReach(root, r, weapon, 0.8, 0.15) then
                local ok, why = vulnerable(m)
                Status.Hit = why
                if ok then
                    local cd = Config:GetAttribute(weapon .. "_Swing_CD") or 0.55
                    fire("Hit", cd * 0.95, CFG.ActionGap + CFG.HitExtraBusy, r)
                    return
                end
            end
        end
    end
end

----------------------------------------------------------------
-- GUI
----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "VGodMax_" .. tostring(math.random(10000, 99999))
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.Parent = (gethui and gethui()) or lp:WaitForChild("PlayerGui")

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(320, 620)
main.Position = UDim2.fromOffset(12, 55)
main.BackgroundColor3 = Color3.fromRGB(13, 13, 18)
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(70, 35, 40)
stroke.Thickness = 1.4
stroke.Parent = main

local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 42)
titleBar.BackgroundColor3 = Color3.fromRGB(30, 16, 20)
titleBar.BorderSizePixel = 0
titleBar.Parent = main
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -50, 1, 0)
title.Position = UDim2.fromOffset(14, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 17
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(255, 210, 210)
title.Text = "VESTA  ·  GOD MAX"
title.Parent = titleBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(34, 34)
closeBtn.Position = UDim2.new(1, -38, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(65, 30, 35)
closeBtn.Text = "×"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 20
closeBtn.TextColor3 = Color3.fromRGB(255, 160, 160)
closeBtn.Parent = titleBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

-- Toggle creator
local function createToggle(name, yPos)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, 38)
    btn.Position = UDim2.fromOffset(10, yPos)
    btn.BackgroundColor3 = Color3.fromRGB(26, 26, 36)
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.Parent = main
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    local bar = Instance.new("Frame")
    bar.Size = UDim2.fromOffset(5, 22)
    bar.Position = UDim2.fromOffset(10, 8)
    bar.BackgroundColor3 = Color3.fromRGB(70, 70, 95)
    bar.BorderSizePixel = 0
    bar.Parent = btn
    Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.55, 0, 1, 0)
    label.Position = UDim2.fromOffset(24, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 14
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextColor3 = Color3.fromRGB(230, 230, 245)
    label.Text = name
    label.Parent = btn

    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(60, 24)
    pill.Position = UDim2.new(1, -72, 0.5, -12)
    pill.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
    pill.BorderSizePixel = 0
    pill.Parent = btn
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

    local pillText = Instance.new("TextLabel")
    pillText.Size = UDim2.new(1, 0, 1, 0)
    pillText.BackgroundTransparency = 1
    pillText.Font = Enum.Font.GothamBold
    pillText.TextSize = 12
    pillText.TextColor3 = Color3.fromRGB(255, 255, 255)
    pillText.Text = "OFF"
    pillText.Parent = pill

    return btn, bar, pill, pillText
end

local toggles = {}
local order = {"Dodge", "Parry", "Hit", "ESP", "Chams", "Hitbox", "AutoFace", "FOV"}
local y = 50
for _, name in ipairs(order) do
    local btn, bar, pill, pillText = createToggle(name, y)
    toggles[name] = { btn = btn, bar = bar, pill = pill, pillText = pillText }
    y = y + 43
end

-- BEST SETTINGS
local bestBtn = Instance.new("TextButton")
bestBtn.Size = UDim2.new(1, -20, 0, 40)
bestBtn.Position = UDim2.fromOffset(10, y + 6)
bestBtn.BackgroundColor3 = Color3.fromRGB(150, 35, 45)
bestBtn.Text = "APPLY BEST SETTINGS"
bestBtn.Font = Enum.Font.GothamBold
bestBtn.TextSize = 15
bestBtn.TextColor3 = Color3.fromRGB(255, 240, 240)
bestBtn.AutoButtonColor = false
bestBtn.Parent = main
Instance.new("UICorner", bestBtn).CornerRadius = UDim.new(0, 8)

bestBtn.MouseButton1Click:Connect(function()
    Flags.Dodge    = true
    Flags.Parry    = true
    Flags.Hit      = true
    Flags.ESP      = true
    Flags.Chams    = true
    Flags.Hitbox   = true
    Flags.AutoFace = true
    Flags.FOV      = true
    Flags.PanicMode = false

    CFG.Hitbox_Size      = 48
    CFG.LeadMargin       = 0.10
    CFG.ReachSlack       = 3.4
    CFG.ParryWindowBoost = 0.065
    CFG.ActionGap        = 0.065
    CFG.AggressiveHit    = true
    CFG.LowHP_Panic      = true

    for name in pairs(Flags) do
        if toggles[name] then
            local t = toggles[name]
            t.bar.BackgroundColor3 = Color3.fromRGB(70, 220, 130)
            t.btn.BackgroundColor3 = Color3.fromRGB(24, 38, 34)
            t.pill.BackgroundColor3 = Color3.fromRGB(50, 140, 90)
            t.pillText.Text = "ON"
        end
    end
end)

-- Hitbox size
local sizeY = y + 56
local sizeLabel = Instance.new("TextLabel")
sizeLabel.Size = UDim2.new(1, -20, 0, 20)
sizeLabel.Position = UDim2.fromOffset(10, sizeY)
sizeLabel.BackgroundTransparency = 1
sizeLabel.Font = Enum.Font.GothamMedium
sizeLabel.TextSize = 14
sizeLabel.TextColor3 = Color3.fromRGB(220, 200, 200)
sizeLabel.TextXAlignment = Enum.TextXAlignment.Left
sizeLabel.Text = "Hitbox Size: " .. CFG.Hitbox_Size
sizeLabel.Parent = main

local function makeSizeBtn(text, x, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(62, 34)
    b.Position = UDim2.fromOffset(x, sizeY + 24)
    b.BackgroundColor3 = Color3.fromRGB(48, 32, 38)
    b.Text = text
    b.Font = Enum.Font.GothamBold
    b.TextSize = 16
    b.TextColor3 = Color3.fromRGB(255, 230, 230)
    b.AutoButtonColor = false
    b.Parent = main
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    b.MouseButton1Click:Connect(cb)
end

makeSizeBtn("-10", 10, function() CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size - 10, 1, 100) end)
makeSizeBtn("-1", 80, function() CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size - 1, 1, 100) end)
makeSizeBtn("+1", 150, function() CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size + 1, 1, 100) end)
makeSizeBtn("+10", 220, function() CFG.Hitbox_Size = math.clamp(CFG.Hitbox_Size + 10, 1, 100) end)

-- Colors
local colorY = sizeY + 68
local presets = {
    Color3.fromRGB(255, 45, 45),
    Color3.fromRGB(50, 255, 100),
    Color3.fromRGB(60, 140, 255),
    Color3.fromRGB(255, 200, 40),
    Color3.fromRGB(200, 70, 255),
}
for i, col in ipairs(presets) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(52, 26)
    b.Position = UDim2.fromOffset(10 + (i-1)*60, colorY)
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

-- Info
local infoLbl = Instance.new("TextLabel")
infoLbl.Size = UDim2.new(1, -20, 0, 18)
infoLbl.Position = UDim2.fromOffset(10, 575)
infoLbl.BackgroundTransparency = 1
infoLbl.Font = Enum.Font.Gotham
infoLbl.TextSize = 12
infoLbl.TextColor3 = Color3.fromRGB(160, 140, 140)
infoLbl.TextXAlignment = Enum.TextXAlignment.Left
infoLbl.Text = "idle"
infoLbl.Parent = main

local threatLbl = Instance.new("TextLabel")
threatLbl.Size = UDim2.new(1, -20, 0, 16)
threatLbl.Position = UDim2.fromOffset(10, 595)
threatLbl.BackgroundTransparency = 1
threatLbl.Font = Enum.Font.Gotham
threatLbl.TextSize = 12
threatLbl.TextColor3 = Color3.fromRGB(255, 120, 120)
threatLbl.TextXAlignment = Enum.TextXAlignment.Left
threatLbl.Text = "Threat: none"
threatLbl.Parent = main

----------------------------------------------------------------
-- TOGGLE LOGIC
----------------------------------------------------------------
local function updateToggle(name)
    local t = toggles[name]
    if not t then return end
    local on = Flags[name]
    if on then
        t.bar.BackgroundColor3 = Color3.fromRGB(70, 220, 130)
        t.btn.BackgroundColor3 = Color3.fromRGB(24, 38, 34)
        t.pill.BackgroundColor3 = Color3.fromRGB(50, 140, 90)
        t.pillText.Text = "ON"
    else
        t.bar.BackgroundColor3 = Color3.fromRGB(70, 70, 95)
        t.btn.BackgroundColor3 = Color3.fromRGB(26, 26, 36)
        t.pill.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
        t.pillText.Text = "OFF"
    end
end

for name, t in pairs(toggles) do
    t.btn.MouseButton1Click:Connect(function()
        Flags[name] = not Flags[name]
        updateToggle(name)
    end)
end

----------------------------------------------------------------
-- DRAG
----------------------------------------------------------------
local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = main.Position
    end
end)
UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

----------------------------------------------------------------
-- HEARTBEAT
----------------------------------------------------------------
local conns = {}
conns[#conns+1] = RunService.Heartbeat:Connect(function()
    pcall(step)
    pcall(updateESP)
    pcall(updateChams)
    pcall(updateHitboxes)
    pcall(updateFOV)

    for name in pairs(Flags) do
        updateToggle(name)
    end
    infoLbl.Text = Status.Info or ""
    threatLbl.Text = "Threat: " .. (Status.Threat or "none")
    sizeLabel.Text = "Hitbox Size: " .. CFG.Hitbox_Size
end)

----------------------------------------------------------------
-- UNLOAD
----------------------------------------------------------------
getgenv().VestaStop = function()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for m in pairs(drawings) do clearESP(m) end
    for m in pairs(chams) do if chams[m] then chams[m]:Destroy() end end
    for m in pairs(hitboxVisuals) do cleanupHitbox(m) end
    ESPFolder:Destroy()
    chamsFolder:Destroy()
    fovCircle:Destroy()
    gui:Destroy()
    getgenv().VestaStop = nil
    getgenv().VestaDebug = nil
end

closeBtn.MouseButton1Click:Connect(getgenv().VestaStop)

getgenv().VestaDebug = { Flags = Flags, Status = Status, CFG = CFG }

for name in pairs(Flags) do updateToggle(name) end
log("VESTA GOD MAX loaded")
