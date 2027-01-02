local Players, RS, UIS, Run, Tween, CG, Lighting, Debris = game:GetService("Players"), game:GetService("ReplicatedStorage"), game:GetService("UserInputService"), game:GetService("RunService"), game:GetService("TweenService"), game:GetService("CoreGui"), game:GetService("Lighting"), game:GetService("Debris")
local LP = Players.LocalPlayer
if CG:FindFirstChild("ZelenkaMMVGui") then CG.ZelenkaMMVGui:Destroy() end

local State = {
    ESP = true, EspMurd = true, EspSheriff = true, EspInno = true, EspGun = true,
    SilentAim = true, FOVVisible = false, FOVSize = 250, GunWallCheck = false, AutoShootMurd = false,
    AutoPing = true, Prediction = 3.0, AutoGrab = false, AntiFling = false, GoldBombJump = false, BombJump = false,
    WalkSpeed = 16, JumpPower = 50, SpeedGlitch = false, GlitchMaxSpeed = 75, GlitchAccel = 45,
    Stretch = false, StretchAmount = 0.75,
    
    ShootSpin = 65, MenuScale = 1.0, NotifScale = 1.0, PillScale = 1.0,
    KnifeOn = false, KnifeMode = "Smart", KnifeFOV = 360, KnifeMaxDist = 250,
    KnifeWall = true, KnifePredict = true, KnifeLead = 100, KnifeSticky = true,
    KnifeShow = true, KnifeAuto = false, KnifeAutoRange = 70,
    BeamChanger = false, BeamColor = Color3.fromRGB(25, 210, 95), BeamWidth = 1.0, Shaders = false,
    ShaderSat = 0.25, ShaderContrast = 0.15, ShaderBright = 0.03, ShaderBloom = 0.45, TimeChanger = false, ClockTime = 14,
    BeamVFX = false, BeamPreset = "None",
    DualKnife = false, DualGun = false,
    CustomShoot = false, ShootPreset = "None", OldEquip = false, NoReload = false
}

local Theme = {
    Main = Color3.fromRGB(25, 210, 95),
    Bright = Color3.fromRGB(50, 245, 125),
    Dark = Color3.fromRGB(12, 95, 42),
    TabAct = Color3.fromRGB(18, 125, 55),
    TabOff = Color3.fromRGB(12, 75, 34),
    Stroke = Color3.fromRGB(35, 235, 105)
}

local function ImgId(id)
    if not id or id == "" then return "" end
    local s = tostring(id)
    if s:find("rbxassetid://") or s:find("rbxthumb://") then return s end
    return "rbxassetid://" .. s
end

local Roles, LastFetch, RoleRem = {}, 0, nil
local function FetchRoles()
    if tick() - LastFetch < 1 then return end
    LastFetch = tick()
    if not RoleRem then
        for _, n in ipairs({"GetCurrentPlayerData", "GetPlayerData", "PlayerData", "GetRoles", "RoleData"}) do
            local f = RS:FindFirstChild(n, true)
            if f and f:IsA("RemoteFunction") then RoleRem = f break end
        end
    end
    if RoleRem then
        local ok, d = pcall(function() return RoleRem:InvokeServer() end)
        if ok and type(d) == "table" then Roles = d end
    end
end

local function HasItem(p, list)
    local c, b = p.Character, p:FindFirstChild("Backpack")
    for _, n in ipairs(list) do if (c and c:FindFirstChild(n)) or (b and b:FindFirstChild(n)) then return true end end
    return false
end

local function GetRole(p)
    if p == LP then return "Self" end
    FetchRoles()
    local inf = Roles[p.Name]
    local raw = inf and (inf.Role or inf.role or inf.Team or inf.RoleSelect) or p:GetAttribute("Role") or p:GetAttribute("RoleSelect") or p:GetAttribute("Team")
    if raw then
        local r = tostring(raw):lower()
        if r:find("murd") or r:find("killer") then return "Murderer" end
        if r:find("sheriff") or r:find("gun") then return "Sheriff" end
        if r:find("hero") then return "Hero" end
    end
    if HasItem(p, {"Knife", "Blade"}) then return "Murderer" end
    if HasItem(p, {"Gun", "Revolver"}) then return "Sheriff" end
    return "Innocent"
end

local function FindRole(role)
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and GetRole(p) == role then
            local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
            if h and h.Health > 0 then return p end
        end
    end
end

local function FindSheriffOrHero()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and p.Character then
            local h = p.Character:FindFirstChildOfClass("Humanoid")
            if h and h.Health > 0 and HasItem(p, {"Gun", "Revolver"}) then return p end
        end
    end
    return FindRole("Sheriff") or FindRole("Hero")
end
local function IsInFOV(target)
    if not State.FOVVisible then return true end
    local hrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    local cam = workspace.CurrentCamera
    local pos, onScreen = cam:WorldToViewportPoint(hrp.Position)
    if not onScreen then return false end
    local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
    return (center - Vector2.new(pos.X, pos.Y)).Magnitude <= State.FOVSize
end

local function CanSeePart(fromPos, part, ignoreList)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignoreList
    local dir = part.Position - fromPos
    local ok, hit = pcall(function() return workspace:Raycast(fromPos, dir, params) end)
    if not ok or not hit then return true end
    return hit.Instance:IsDescendantOf(part.Parent)
end

local LastMurdDir, LastMurdCheck = Vector3.zero, 0
local function ShootMurderer(autoEquip, checkFOV, forceWallCheck)
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not c or not hrp then return end

    local gun = c:FindFirstChild("Gun") or c:FindFirstChild("Revolver")
    if not gun and autoEquip then
        local bp = LP:FindFirstChild("Backpack")
        local bg = bp and (bp:FindFirstChild("Gun") or bp:FindFirstChild("Revolver"))
        local h = c:FindFirstChildOfClass("Humanoid")
        if bg and h then h:EquipTool(bg) task.wait(0.1) gun = c:FindFirstChild("Gun") or c:FindFirstChild("Revolver") end
    end

    local m = FindRole("Murderer")
    if not gun or not m or not m.Character then return end
    if checkFOV and not IsInFOV(m) then return end

    local hum = m.Character:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end

    local rh = c:FindFirstChild("RightHand") or hrp
    local ignore = {c, m.Character}
    local bodyOrder = {"UpperTorso", "Head", "LowerTorso", "HumanoidRootPart", "RightLowerLeg", "LeftLowerLeg"}
    local aimPart = nil

    for _, name in ipairs(bodyOrder) do
        local p = m.Character:FindFirstChild(name)
        if p and p:IsA("BasePart") and CanSeePart(rh.Position, p, {c}) then
            aimPart = p
            break
        end
    end

    if (State.GunWallCheck or forceWallCheck) and not aimPart then return end
    if not aimPart then
        aimPart = m.Character:FindFirstChild("UpperTorso") or m.Character:FindFirstChild("HumanoidRootPart")
    end
    if not aimPart then return end

    local dist = (aimPart.Position - rh.Position).Magnitude
    local distFactor = math.clamp(1.12 - (dist / 120), 0.65, 1.05)
    local pr = State.Prediction * distFactor

    local vel = aimPart.AssemblyLinearVelocity
    local state = hum:GetState()
    local inAir = (state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall or math.abs(vel.Y) > 4)

    local moveDir = hum.MoveDirection
    local strafeMult = 1.0
    if moveDir.Magnitude > 0.1 and LastMurdDir.Magnitude > 0.1 and (tick() - LastMurdCheck) < 0.25 then
        if moveDir:Dot(LastMurdDir) < -0.35 then
            strafeMult = 0.45
        end
    end
    LastMurdDir, LastMurdCheck = moveDir, tick()

    local horizScale = (inAir and 0.65 or 0.75) * strafeMult
    local horizOffset = Vector3.new(vel.X * horizScale, 0, vel.Z * horizScale) * (pr / 15) + (moveDir * (pr * (inAir and 0.85 or 1.0) * strafeMult))

    local vertOffset = 0
    if inAir and math.abs(vel.Y) > 4 then
        local t = math.clamp(pr / 20, 0.03, 0.20)
        local rawY = (vel.Y * t) - (0.5 * workspace.Gravity * (t * t))
        vertOffset = (vel.Y > 0) and (rawY * 0.5) or (rawY * 0.7)

        if vertOffset < 0 then
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = ignore
            local ok, hit = pcall(function() return workspace:Raycast(aimPart.Position, Vector3.new(0, vertOffset - 2.8, 0), params) end)
            if ok and hit then
                local maxDrop = -(aimPart.Position.Y - hit.Position.Y - 2.8)
                vertOffset = math.max(vertOffset, math.min(0, maxDrop))
            end
        end
    end

    local targetPos = aimPart.Position + horizOffset + Vector3.new(0, vertOffset, 0)

    local rem = gun:FindFirstChild("Shoot")
    if rem and rem:IsA("RemoteEvent") then
        pcall(function() rem:FireServer(CFrame.new(rh.Position), CFrame.new(targetPos)) end)
        return
    end

    local kl = gun:FindFirstChild("KnifeLocal")
    local origBeam = (kl and kl:FindFirstChild("CreateBeam")) or gun:FindFirstChild("ShootGun", true)
    if origBeam and origBeam:IsA("RemoteFunction") then
        task.spawn(function()
            pcall(function() origBeam:InvokeServer(1, targetPos, "AH2") end)
        end)
    end
end

local StickyKnifeChar, LastKnifeThrow = nil, 0

local function CanSeeTarget(origin, targetPart)
    if not State.KnifeWall then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {LP.Character}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then table.insert(ignore, pl.Character) end
    end
    params.FilterDescendantsInstances = ignore
    local ok, res = pcall(function() return workspace:Raycast(origin, targetPart.Position - origin, params) end)
    return ok and res == nil
end

local function ComputeKnifeTarget()
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil, nil end

    local cam = workspace.CurrentCamera
    local lookDir = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
    local origin = hrp.Position + Vector3.new(0, 1.5, 0)
    local candidates = {}

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and p.Character then
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            local torso = p.Character:FindFirstChild("UpperTorso") or p.Character:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and torso then
                local delta = torso.Position - origin
                local dist = delta.Magnitude
                if dist <= State.KnifeMaxDist and dist > 0.5 then
                    local angle = math.deg(math.acos(math.clamp(lookDir:Dot(delta.Unit), -1, 1)))
                    if State.KnifeFOV >= 360 or angle <= State.KnifeFOV * 0.5 then
                        local r = GetRole(p)
                        local armed = (r == "Sheriff" or r == "Hero")
                        local score = -angle - dist * 0.12 + (armed and 14 or 0)
                        if State.KnifeMode == "Crosshair" then score = -angle
                        elseif State.KnifeMode == "Nearest" then score = -dist
                        elseif State.KnifeMode == "Sheriff" then score = (armed and 1000 or 0) - angle - dist * 0.05 end
                        if State.KnifeSticky and StickyKnifeChar == p.Character then
                            score = score + (State.KnifeMode == "Nearest" and 12 or 8)
                        end
                        table.insert(candidates, {char = p.Character, torso = torso, hum = hum, dist = dist, score = score})
                    end
                end
            end
        end
    end

    table.sort(candidates, function(a, b) return a.score > b.score end)
    for _, cand in ipairs(candidates) do
        local pos = cand.torso.Position
        if State.KnifePredict then
            local lead = math.clamp(State.KnifeLead / 100, 0, 1.5)
            local travelTime = math.clamp(cand.dist / 96, 0.04, 0.75)
            local vel = cand.torso.AssemblyLinearVelocity
            pos = pos + (vel * travelTime * lead) + (cand.hum.MoveDirection * (State.Prediction * 0.55 * lead))
        end
        if CanSeeTarget(origin, cand.torso) then
            StickyKnifeChar = cand.char
            return pos, cand
        end
    end
    StickyKnifeChar = nil
    return nil, nil
end

local function ThrowKnife()
    local c = LP.Character
    local knife = c and (c:FindFirstChild("Knife") or c:FindFirstChild("Blade"))
    local handle = knife and knife:FindFirstChild("Handle")
    local events = knife and knife:FindFirstChild("Events")
    local remote = events and events:FindFirstChild("KnifeThrown")
    if not knife or not handle or not remote then return end

    local point = ComputeKnifeTarget()
    if not point then return end
    LastKnifeThrow = tick()
    pcall(function() remote:FireServer(handle.CFrame, CFrame.new(point)) end)
end
local grabbing = false
local function GrabGun()
    if grabbing then return end
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if not hrp or HasItem(LP, {"Gun", "Revolver"}) or HasItem(LP, {"Knife", "Blade"}) then return end
    local gd = workspace:FindFirstChild("GunDrop", true)
    local pt = gd and (gd:IsA("BasePart") and gd or gd:FindFirstChildWhichIsA("BasePart", true))
    if not pt then return end
    grabbing = true
    local col, st, conn = pt.CanCollide, tick(), nil
    pt.CanCollide = false
    conn = Run.Heartbeat:Connect(function()
        if pt and pt.Parent and not HasItem(LP, {"Gun", "Revolver"}) and tick() - st < 0.6 then pt.CFrame = hrp.CFrame
        else if pt and pt.Parent then pt.CanCollide = col end grabbing = false conn:Disconnect() end
    end)
end

local isFlinging = false
local function Fling(target)
    if isFlinging or not target or not target.Character then return end
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    local tChar = target.Character
    local thrp = tChar:FindFirstChild("HumanoidRootPart") or tChar:FindFirstChild("UpperTorso")
    local thum = tChar:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 or not thrp or not thum or thum.Health <= 0 then return end

    isFlinging = true
    local cam = workspace.CurrentCamera
    local oldSubject = cam and cam.CameraSubject
    local oldCF = hrp.CFrame
    local oldAnti = State.AntiFling
    local oldFpdh = workspace.FallenPartsDestroyHeight
    local oldSeated = true
    pcall(function() oldSeated = hum:GetStateEnabled(Enum.HumanoidStateType.Seated) end)

    State.AntiFling = false
    pcall(function() workspace.FallenPartsDestroyHeight = 0 / 0 end)
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false) end)
    if cam then cam.CameraSubject = thum end

    local tParts = {}
    for _, part in ipairs(tChar:GetDescendants()) do
        if part:IsA("BasePart") then
            table.insert(tParts, {part, part.CanCollide})
        end
    end
    local function disableTargetCollision()
        for _, entry in ipairs(tParts) do
            if entry[1].Parent and entry[1].CanCollide then
                entry[1].CanCollide = false
            end
        end
    end
    disableTargetCollision()

    local startY = thrp.Position.Y
    local duration = 0.85
    local vel0 = thrp.AssemblyLinearVelocity
    if thum.MoveDirection.Magnitude * thum.WalkSpeed > 2 or Vector3.new(vel0.X, 0, vel0.Z).Magnitude > 3 then
        duration = 1.25
    end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {c, tChar}
    pcall(function() params.RespectCanCollide = true end)

    local downward = 120000
    local spin = 60000
    local speeds = {1.4, 0.5, 2.3, 0.9}
    local offsets = {0, 0.3, 0.55, 0.8}
    local started = os.clock()
    local frames = 0
    local done = false
    local lastTarget = thrp.Position
    local filtered, filteredAt, predicted, predictedAt = nil, nil, nil, nil

    local steppedConn, hbConn
    local function cleanup()
        if done then return end
        done = true
        if steppedConn then steppedConn:Disconnect() end
        if hbConn then hbConn:Disconnect() end

        for _, entry in ipairs(tParts) do
            if entry[1].Parent then entry[1].CanCollide = entry[2] end
        end
        for _, part in ipairs(c:GetDescendants()) do
            if part:IsA("BasePart") then part.CanCollide = true end
        end

        pcall(function() workspace.FallenPartsDestroyHeight = oldFpdh end)
        pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Seated, oldSeated) end)

        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            hrp.CFrame = oldCF
        end
        if hum and hum.Parent then
            hum.PlatformStand = false
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
        if cam then
            local myHum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
            cam.CameraSubject = myHum or oldSubject
        end

        task.delay(0.15, function()
            State.AntiFling = oldAnti
            isFlinging = false
        end)
    end

    steppedConn = Run.Stepped:Connect(function()
        if done then return end
        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        disableTargetCollision()
    end)

    hbConn = Run.Heartbeat:Connect(function()
        if done then return end
        frames = frames + 1
        if not tChar.Parent or not thrp.Parent or thum.Health <= 0 or not hrp.Parent or hum.Health <= 0 then
            cleanup()
            return
        end

        local pos = thrp.Position
        local actualVel = thrp.AssemblyLinearVelocity
        local now = os.clock()

        if (pos - lastTarget).Magnitude > 60 then
            if pos.Y < startY - 25 or (pos - lastTarget).Magnitude > 300 then
                cleanup()
                return
            end
        end
        lastTarget = pos

        if pos.Y < startY - 25 or actualVel.Y < -250 or (now - started > duration) then
            cleanup()
            return
        end

        local horiz = Vector3.new(actualVel.X, 0, actualVel.Z)
        local dir, spd = thum.MoveDirection, thum.WalkSpeed
        local movement = horiz
        if dir and dir.Magnitude > 0.1 then
            local desired = Vector3.new(dir.X, 0, dir.Z).Unit * math.clamp(spd or 16, 0, 60)
            movement = (horiz.Magnitude > 40) and horiz or desired:Lerp(horiz, 0.25)
        end

        local movingNow = movement.Magnitude > 2
        local targetPos, height = pos, nil

        if movingNow then
            if filtered and filteredAt then
                local limit = 30 * math.clamp(now - filteredAt, 1 / 240, 0.05)
                local delta = Vector3.new(pos.X - filtered.X, 0, pos.Z - filtered.Z)
                if delta.Magnitude > limit then delta = delta.Unit * limit end
                filtered = Vector3.new(filtered.X + delta.X, pos.Y, filtered.Z + delta.Z)
            end
            if not filtered then filtered = pos end

            local cycle = frames % 8
            local mult = offsets[(cycle % 4) + 1]
            local delta = movement * mult
            if delta.Magnitude > 25 then delta = delta.Unit * 25 end
            if delta.Magnitude > 0.1 then
                local hit = workspace:Raycast(filtered, delta, params)
                if hit then delta = delta.Unit * math.max(0, hit.Distance - 1.5) end
            end
            targetPos = filtered + delta
            height = (cycle < 4) and 1.4 or -0.6
        else
            height = speeds[(frames % #speeds) + 1]
        end

        hum.PlatformStand = true
        local finalPos = Vector3.new(targetPos.X, math.max(targetPos.Y, startY - 3) + height, targetPos.Z)
        if predicted and predictedAt and not movingNow then
            local limit = 20 * math.clamp(now - predictedAt, 1 / 240, 0.05)
            local delta = Vector3.new(finalPos.X - predicted.X, 0, finalPos.Z - predicted.Z)
            if delta.Magnitude > limit then
                local reduced = predicted + delta.Unit * limit
                finalPos = Vector3.new(reduced.X, finalPos.Y, reduced.Z)
            end
        end

        local grounded = workspace:Raycast(finalPos, Vector3.new(0, -15, 0), params) ~= nil
        if not grounded then
            local fallback = Vector3.new(lastTarget.X, math.max(lastTarget.Y, startY - 3) + height, lastTarget.Z)
            if workspace:Raycast(fallback, Vector3.new(0, -15, 0), params) ~= nil then
                finalPos, grounded = fallback, true
            end
        end

        if movingNow then
            local mDir = movement.Unit
            hrp.CFrame = CFrame.lookAt(finalPos, finalPos + Vector3.new(-mDir.Z, 0, mDir.X))
        else
            hrp.CFrame = CFrame.new(finalPos)
        end

        hrp.AssemblyAngularVelocity = Vector3.zero
        if grounded and movingNow then
            hrp.AssemblyLinearVelocity = Vector3.new(movement.X, -downward, movement.Z)
            hrp.AssemblyAngularVelocity = Vector3.new(spin, spin, spin)
        elseif grounded and not movingNow then
            hrp.AssemblyLinearVelocity = Vector3.new(0, -downward, 0)
        else
            hrp.AssemblyLinearVelocity = Vector3.zero
        end

        predicted, predictedAt, filteredAt = finalPos, now, now
    end)
end

local function FlingRole(roleName)
    local target = (roleName == "Sheriff") and FindSheriffOrHero() or FindRole(roleName)
    if target then 
        Fling(target)
    end
end


local origSky = Lighting:FindFirstChildOfClass("Sky")
local origSkyClone = origSky and origSky:Clone() or nil
local function SetSky(id)
    for _, v in ipairs(Lighting:GetChildren()) do if v:IsA("Sky") then v:Destroy() end end
    if not id then if origSkyClone then origSkyClone:Clone().Parent = Lighting end return end
    local tex = "rbxthumb://type=Asset&id=" .. tostring(id) .. "&w=420&h=420"
    local s = Instance.new("Sky")
    s.SkyboxBk, s.SkyboxDn, s.SkyboxFt, s.SkyboxLf, s.SkyboxRt, s.SkyboxUp, s.StarCount = tex, tex, tex, tex, tex, tex, 0
    s.Parent = Lighting
end
local isTeleporting = false
local function TeleportTo(mode)
    if isTeleporting then return end
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return end

    local targetCF = nil
    if mode == "Murderer" then
        local m = FindRole("Murderer")
        local thrp = m and m.Character and m.Character:FindFirstChild("HumanoidRootPart")
        if thrp then targetCF = thrp.CFrame * CFrame.new(0, 0, 3.2) end
    elseif mode == "Sheriff" then
        local s = FindSheriffOrHero()
        local thrp = s and s.Character and s.Character:FindFirstChild("HumanoidRootPart")
        if thrp then targetCF = thrp.CFrame * CFrame.new(0, 0, 3.2) end
    elseif mode == "Gun" then
        local gd = workspace:FindFirstChild("GunDrop", true)
        local pt = gd and (gd:IsA("BasePart") and gd or gd:FindFirstChildWhichIsA("BasePart", true))
        if pt then targetCF = pt.CFrame + Vector3.new(0, 2.5, 0) end
    elseif mode == "Lobby" then
        local lobby = workspace:FindFirstChild("Lobby", true)
        local sp = lobby and lobby:FindFirstChildWhichIsA("SpawnLocation", true)
        if sp then targetCF = sp.CFrame + Vector3.new(0, 3.5, 0) end
        if not targetCF then
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("SpawnLocation") and obj:GetFullName():lower():find("lobby") then
                    targetCF = obj.CFrame + Vector3.new(0, 3.5, 0)
                    break
                end
            end
        end
    elseif mode == "Map" then
        local spawns = {}
        for _, obj in ipairs(workspace:GetDescendants()) do
            if (obj:IsA("SpawnLocation") or obj.Name == "Spawn" or obj.Name == "PlayerSpawn") and obj:IsA("BasePart") then
                if not obj:GetFullName():lower():find("lobby") then
                    table.insert(spawns, obj)
                end
            end
        end
        if #spawns > 0 then
            targetCF = spawns[math.random(1, #spawns)].CFrame + Vector3.new(0, 3.5, 0)
        end
    end

    if not targetCF then return end
    isTeleporting = true

    local wasAnchored = hrp.Anchored
    hrp.Anchored = true
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hum:ChangeState(Enum.HumanoidStateType.GettingUp)
    hrp.CFrame = targetCF

    task.delay(0.08, function()
        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            hrp.Anchored = wasAnchored
        end
        isTeleporting = false
    end)
end

local TrackedBeams, BeamConn = {}, nil
local BeamFolder = workspace:FindFirstChild("ZelenkaBeamHits") or Instance.new("Folder", workspace)
BeamFolder.Name = "ZelenkaBeamHits"

local function SpawnBeamHit(pos)
    if not State.BeamVFX or State.BeamPreset == "None" then return end
    local p = Instance.new("Part")
    p.Size, p.Position, p.Anchored, p.CanCollide, p.Transparency = Vector3.new(0.2, 0.2, 0.2), pos, true, false, 1
    p.Parent = BeamFolder
    local sp = Instance.new("Sparkles", p)
    sp.SparkleColor = State.BeamColor
    Debris:AddItem(p, 0.6)
end

local function ApplyBeamPreset(b)
    pcall(function()
        if State.BeamVFX and State.BeamPreset == "Beam 1" then
            b.Brightness, b.LightEmission, b.LightInfluence, b.Segments = 15, 0.75, 0, 8
            b.Texture, b.TextureLength, b.TextureMode, b.TextureSpeed = "rbxassetid://10386316474", 0.375, Enum.TextureMode.Stretch, 1.75
            b.Width0, b.Width1 = 5 * State.BeamWidth, 8 * State.BeamWidth
        elseif State.BeamVFX and State.BeamPreset == "Beam 2" then
            b.Brightness, b.LightEmission, b.LightInfluence, b.Segments = 5, 0.35, 0, 8
            b.Texture, b.TextureLength, b.TextureMode, b.TextureSpeed = "rbxassetid://10386355946", 5, Enum.TextureMode.Stretch, 5.5
            b.Width0, b.Width1 = 3.5 * State.BeamWidth, 5 * State.BeamWidth
        elseif State.BeamVFX and State.BeamPreset == "Beam 3" then
            b.Brightness, b.LightEmission, b.LightInfluence, b.Segments = 5, 0.75, 0, 8
            b.Texture, b.TextureLength, b.TextureMode, b.TextureSpeed = "rbxassetid://6474806246", 0.5, Enum.TextureMode.Stretch, 5.5
            b.Width0, b.Width1 = 2.5 * State.BeamWidth, 5 * State.BeamWidth
        else
            local w = math.max(0.05, State.BeamWidth * 0.3)
            b.Width0, b.Width1 = w, w
        end
        b.Color = ColorSequence.new(State.BeamColor)
        b.Transparency = NumberSequence.new(0)
    end)
end

local function RefreshAllBeams()
    for b, data in pairs(TrackedBeams) do
        if b and b.Parent then
            if State.BeamVFX and State.BeamPreset ~= "None" then
                ApplyBeamPreset(b)
            else
                pcall(function()
                    b.Texture = data.origTex
                    b.Brightness = data.origBright
                    b.LightEmission = data.origLight
                    b.Color = ColorSequence.new(State.BeamColor)
                    local w = math.max(0.05, State.BeamWidth * 0.3)
                    b.Width0, b.Width1 = w, w
                end)
            end
        end
    end
end

local function UntrackBeam(b)
    local d = TrackedBeams[b]
    if not d then return end
    for _, c in ipairs(d.conns) do pcall(function() c:Disconnect() end) end
    if b and b.Parent then
        pcall(function()
            b.Color, b.Transparency, b.Width0, b.Width1, b.Texture = d.origCol, d.origTrans, d.origW0, d.origW1, d.origTex
        end)
    end
    TrackedBeams[b] = nil
end

local function TrackBeam(b)
    if TrackedBeams[b] or not State.BeamChanger then return end
    local fn = b:GetFullName()
    if fn ~= "Workspace.Part.Beam" and not fn:find("Workspace.Part.Beam", 1, true) then return end

    local d = {origCol = b.Color, origTrans = b.Transparency, origW0 = b.Width0, origW1 = b.Width1, origTex = b.Texture, origBright = b.Brightness, origLight = b.LightEmission, conns = {}}
    TrackedBeams[b] = d
    ApplyBeamPreset(b)

    local lastPos = nil
    table.insert(d.conns, Run.Heartbeat:Connect(function()
        if not b or not b.Parent or not State.BeamChanger then UntrackBeam(b) return end
        local att = b.Attachment1
        if att then
            local wp = att.WorldPosition
            if lastPos and (wp - lastPos).Magnitude > 0.5 then SpawnBeamHit(wp) end
            lastPos = wp
        end
    end))
    table.insert(d.conns, b.AncestryChanged:Connect(function(_, parent)
        if not parent then task.delay(0.15, function() UntrackBeam(b) end) end
    end))
end

local function SetBeamChanger(on)
    State.BeamChanger = on
    if on then
        if not BeamConn then
            BeamConn = workspace.DescendantAdded:Connect(function(obj)
                if obj:IsA("Beam") then task.defer(function() if obj.Parent and State.BeamChanger then TrackBeam(obj) end end) end
            end)
        end
        for _, obj in ipairs(workspace:GetDescendants()) do if obj:IsA("Beam") then TrackBeam(obj) end end
    else
        if BeamConn then BeamConn:Disconnect() BeamConn = nil end
        for b in pairs(TrackedBeams) do UntrackBeam(b) end
        for _, ch in ipairs(BeamFolder:GetChildren()) do ch:Destroy() end
    end
end
local DualData = {
    Knife = {clone = nil, step = nil, conns = {}},
    Gun = {clone = nil, step = nil, conns = {}}
}

local function CleanDual(kind)
    local d = DualData[kind]
    if d.clone then d.clone:Destroy() d.clone = nil end
    if d.step then d.step:Disconnect() d.step = nil end
    local c = LP.Character
    local fake = c and c:FindFirstChild(kind == "Knife" and "ZelenkaDualKnife" or "ZelenkaDualGun")
    if fake then fake:Destroy() end
end

local function ResetDual(kind)
    CleanDual(kind)
    for _, cn in ipairs(DualData[kind].conns) do pcall(function() cn:Disconnect() end) end
    DualData[kind].conns = {}
end

local function SetupDualTool(tool, kind)
    local c = LP.Character
    if not c or not tool then return end
    local lh = c:FindFirstChild("LeftHand")
    local lua = c:FindFirstChild("LeftUpperArm")
    local lla = c:FindFirstChild("LeftLowerArm")
    local ls = lua and lua:FindFirstChild("LeftShoulder")
    local le = lla and lla:FindFirstChild("LeftElbow")
    local lw = lh and lh:FindFirstChild("LeftWrist")
    if not lh or not ls or not le or not lw then return end

    local cfS = kind == "Knife" and CFrame.new(0, 0.016, -0.014, 1, 0, 0, 0, 0.174, -0.985, 0, 0.985, 0.174) or CFrame.new(0, 0.01, -0.01, 1, 0, 0, 0, 0.2, -0.98, 0, 0.98, 0.2)
    local cfE = kind == "Knife" and CFrame.new(0, -0.066, -0.012, 1, 0, 0, 0, 0.981, -0.195, 0, 0.195, 0.981) or CFrame.new(0, -0.06, -0.01, 1, 0, 0, 0, 0.97, -0.22, 0, 0.22, 0.97)
    local cfW = CFrame.new()

    local function EquipVisual()
        CleanDual(kind)
        local handle = tool:FindFirstChild("Handle")
        if not handle then return end
        local cl = handle:Clone()
        cl.Name = kind == "Knife" and "ZelenkaDualKnife" or "ZelenkaDualGun"
        cl.Massless, cl.CanCollide, cl.LocalTransparencyModifier = true, false, 0
        for _, ch in ipairs(cl:GetChildren()) do
            if ch:IsA("LuaSourceContainer") or ch:IsA("Sound") or ch:IsA("TouchTransmitter") then ch:Destroy() end
        end
        cl:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function() cl.LocalTransparencyModifier = 0 end)
        cl.Parent = c

        local weld = Instance.new("Weld", cl)
        weld.Part0, weld.Part1 = lh, cl
        local gripAtt = lh:FindFirstChild("LeftGripAttachment")
        weld.C0 = gripAtt and gripAtt.CFrame or CFrame.new(0, -0.15, 0)
        weld.C1 = tool.Grip
        DualData[kind].clone = cl

        DualData[kind].step = Run.Stepped:Connect(function()
            local enabled = (kind == "Knife" and State.DualKnife) or (kind == "Gun" and State.DualGun)
            if not enabled or not tool or tool.Parent ~= c then CleanDual(kind) return end
            pcall(function() ls.Transform, le.Transform, lw.Transform = cfS, cfE, cfW end)
        end)
    end

    table.insert(DualData[kind].conns, tool.Equipped:Connect(EquipVisual))
    table.insert(DualData[kind].conns, tool.Unequipped:Connect(function() CleanDual(kind) end))
    if tool.Parent == c then EquipVisual() end
end

local function SyncDual(kind)
    ResetDual(kind)
    local enabled = (kind == "Knife" and State.DualKnife) or (kind == "Gun" and State.DualGun)
    if not enabled then return end
    local names = kind == "Knife" and {"Knife", "Blade"} or {"Gun", "Revolver"}
    local c, bp = LP.Character, LP:FindFirstChild("Backpack")
    for _, n in ipairs(names) do
        local t = (c and c:FindFirstChild(n)) or (bp and bp:FindFirstChild(n))
        if t and t:IsA("Tool") then SetupDualTool(t, kind) break end
    end
end

local ShootPresets = {None = nil, Raygun = "rbxassetid://131340586597360", Magical = "rbxassetid://136881806991431", GingerScope = "rbxassetid://83408763987668"}
local TrackedSounds, MutedSounds, SoundConns = {}, {}, {}

local function RestoreShootSounds()
    for s, d in pairs(TrackedSounds) do
        if s and s.Parent then pcall(function() s.SoundId, s.Volume, s.PlaybackSpeed = d.id, d.vol, d.spd end) end
    end
    for s, vol in pairs(MutedSounds) do
        if s and s.Parent then pcall(function() s.Volume = vol end) end
    end
    for _, cn in ipairs(SoundConns) do pcall(function() cn:Disconnect() end) end
    TrackedSounds, MutedSounds, SoundConns = {}, {}, {}
end

local function ProcessSound(s)
    if not State.CustomShoot or not s:IsA("Sound") then return end
    local nm, sid = s.Name:lower(), (s.SoundId or ""):lower()
    if nm:find("reload") or nm:find("mag") then
        if not MutedSounds[s] then MutedSounds[s] = s.Volume pcall(function() s.Volume = 0 end) end
        return
    end
    local presetId = ShootPresets[State.ShootPreset]
    if not presetId then return end
    for _, kw in ipairs({"shoot", "shot", "gunshot", "fire", "gun", "muzzle"}) do
        if nm:find(kw) or sid:find(kw) then
            if not TrackedSounds[s] then
                TrackedSounds[s] = {id = s.SoundId, vol = s.Volume, spd = s.PlaybackSpeed}
                pcall(function() s.SoundId, s.Volume, s.PlaybackSpeed = presetId, 1, 1 end)
            end
            break
        end
    end
end

local function ApplyShootSounds()
    RestoreShootSounds()
    if not State.CustomShoot or State.ShootPreset == "None" then return end
    for _, root in ipairs({workspace, LP.Character, LP:FindFirstChild("PlayerGui")}) do
        if root then for _, d in ipairs(root:GetDescendants()) do if d:IsA("Sound") then ProcessSound(d) end end end
    end
    table.insert(SoundConns, workspace.DescendantAdded:Connect(function(d)
        if d:IsA("Sound") then task.defer(function() ProcessSound(d) end) end
    end))
end
local gui = Instance.new("ScreenGui", CG)
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset = "ZelenkaMMVGui", false, true

local ThemeListeners = {}
local function OnTheme(fn) table.insert(ThemeListeners, fn) fn() end
local function ApplyTheme(mainCol, brightCol, darkCol)
    Theme.Main, Theme.Bright, Theme.Dark = mainCol, brightCol, darkCol
    Theme.TabAct, Theme.TabOff, Theme.Stroke = darkCol, Color3.fromRGB(math.floor(darkCol.R * 160), math.floor(darkCol.G * 160), math.floor(darkCol.B * 160)), brightCol
    for _, fn in ipairs(ThemeListeners) do pcall(fn) end
end

local function Make(cls, props, parent)
    local o = Instance.new(cls)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function MakeDraggable(frame, handle)
    handle = handle or frame
    local dragging, dragStart, startPos = false, nil, nil
    handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, i.Position, frame.Position
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local delta = i.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

local notifStack = 0
local function Notify(titleTxt, bodyTxt)
    if not gui or not gui.Parent then return end
    notifStack = notifStack + 1
    local slot = notifStack
    local sc = State.NotifScale
    local w = math.floor(255 * sc)
    local stepY = math.floor(70 * sc) * slot
    local card = Make("Frame", {Size = UDim2.new(0, 255, 0, 56), Position = UDim2.new(1, 20, 1, -stepY), BackgroundColor3 = Color3.fromRGB(12, 14, 13), BackgroundTransparency = 0.08, ZIndex = 60}, gui)
    Make("UIScale", {Scale = sc}, card)
    Make("UICorner", {CornerRadius = UDim.new(0, 11)}, card)
    Make("UIStroke", {Color = Theme.Stroke, Thickness = 1.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, card)
    local bar = Make("Frame", {Size = UDim2.new(0, 4, 1, -12), Position = UDim2.new(0, 6, 0, 6), BackgroundColor3 = Theme.Bright, ZIndex = 61}, card)
    Make("UICorner", {CornerRadius = UDim.new(1, 0)}, bar)
    Make("ImageLabel", {Size = UDim2.new(0, 34, 0, 34), Position = UDim2.new(0, 15, 0.5, -17), BackgroundTransparency = 1, Image = ImgId("117779127559874"), ZIndex = 61}, card)
    Make("TextLabel", {Size = UDim2.new(1, -62, 0, 18), Position = UDim2.new(0, 56, 0, 8), BackgroundTransparency = 1, Text = titleTxt, TextColor3 = Theme.Bright, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 61}, card)
    Make("TextLabel", {Size = UDim2.new(1, -62, 0, 18), Position = UDim2.new(0, 56, 0, 27), BackgroundTransparency = 1, Text = bodyTxt, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamSemibold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 61}, card)

    Tween:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = UDim2.new(1, -(w + 14), 1, -stepY)}):Play()
    task.delay(3, function()
        if card and card.Parent then
            local tw = Tween:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Position = UDim2.new(1, 20, 1, -stepY)})
            tw:Play()
            tw.Completed:Wait()
            card:Destroy()
        end
        notifStack = math.max(0, notifStack - 1)
    end)
end
local miniPill = Make("Frame", {Size = UDim2.new(0, 192, 0, 42), Position = UDim2.new(0.5, -96, 0, 14), BackgroundColor3 = Color3.fromRGB(10, 12, 11), BackgroundTransparency = 0.1, Visible = false, Active = true, ZIndex = 40}, gui)
local pillScaleObj = Make("UIScale", {Scale = State.PillScale}, miniPill)
Make("UICorner", {CornerRadius = UDim.new(1, 0)}, miniPill)
local mpStroke = Make("UIStroke", {Color = Theme.Main, Thickness = 1.8, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, miniPill)
local wLbl = Make("TextLabel", {Size = UDim2.new(0, 42, 1, 0), Position = UDim2.new(0, 4, 0, 0), BackgroundTransparency = 1, Text = "W", TextColor3 = Theme.Bright, Font = Enum.Font.GothamBlack, TextSize = 18, Active = true, ZIndex = 41}, miniPill)
Make("Frame", {Size = UDim2.new(0, 1, 0.65, 0), Position = UDim2.new(0, 46, 0.175, 0), BackgroundColor3 = Color3.fromRGB(65, 75, 68), BorderSizePixel = 0, ZIndex = 41}, miniPill)
MakeDraggable(miniPill, wLbl)

local openBtn = Make("TextButton", {Size = UDim2.new(1, -50, 1, 0), Position = UDim2.new(0, 50, 0, 0), BackgroundTransparency = 1, Text = "", ZIndex = 42}, miniPill)
Make("ImageLabel", {Size = UDim2.new(0, 22, 0, 22), Position = UDim2.new(0, 4, 0.5, -11), BackgroundTransparency = 1, Image = ImgId("93256213379899"), ZIndex = 41}, openBtn)
Make("TextLabel", {Size = UDim2.new(1, -32, 1, 0), Position = UDim2.new(0, 30, 0, 0), BackgroundTransparency = 1, Text = "ZelenkaMMV", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 41}, openBtn)

local main = Make("Frame", {Size = UDim2.new(0, 490, 0, 355), Position = UDim2.new(0.5, -245, 0.5, -177), BackgroundColor3 = Color3.fromRGB(8, 10, 9), BackgroundTransparency = 0.18, Visible = false, Active = true}, gui)
local mainScaleObj = Make("UIScale", {Scale = 0.85}, main)
Make("UICorner", {CornerRadius = UDim.new(0, 16)}, main)
local mainStroke = Make("UIStroke", {Color = Theme.Stroke, Thickness = 2, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, main)
local topDrag = Make("Frame", {Size = UDim2.new(1, -85, 0, 42), BackgroundTransparency = 1, Active = true}, main)
MakeDraggable(main, topDrag)

local function ShowMainAnimated()
    main.Visible = true
    mainScaleObj.Scale = 0.82
    Tween:Create(mainScaleObj, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = State.MenuScale}):Play()
end

local splash = Make("Frame", {Size = UDim2.new(0, 340, 0, 152), Position = UDim2.new(0.5, -170, 0.5, -76), BackgroundColor3 = Color3.fromRGB(11, 14, 12), BackgroundTransparency = 0.04, Active = true, ZIndex = 70}, gui)
local splashScale = Make("UIScale", {Scale = 0.78}, splash)
Make("UICorner", {CornerRadius = UDim.new(0, 16)}, splash)
local splashStroke = Make("UIStroke", {Color = Theme.Bright, Thickness = 1.8, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, splash)
local splashBar = Make("Frame", {Size = UDim2.new(0, 4, 1, -24), Position = UDim2.new(0, 10, 0, 12), BackgroundColor3 = Theme.Bright, ZIndex = 71}, splash)
Make("UICorner", {CornerRadius = UDim.new(1, 0)}, splashBar)
MakeDraggable(splash, splash)

Make("ImageLabel", {Size = UDim2.new(0, 32, 0, 32), Position = UDim2.new(0, 22, 0, 14), BackgroundTransparency = 1, Image = ImgId("117779127559874"), ZIndex = 71}, splash)
local splashTitle = Make("TextLabel", {Size = UDim2.new(1, -68, 0, 28), Position = UDim2.new(0, 62, 0, 16), BackgroundTransparency = 1, Text = "Zelenka MMV & MM2", TextColor3 = Theme.Bright, Font = Enum.Font.GothamBlack, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 71}, splash)
Make("TextLabel", {Size = UDim2.new(1, -44, 0, 52), Position = UDim2.new(0, 24, 0, 52), BackgroundTransparency = 1, Text = "v2.7 successfully loaded! \nGun & Knife Silent Aim + Visuals ready.\nPress Start to open the control menu.", TextColor3 = Color3.fromRGB(215, 225, 218), Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 71}, splash)

local startBtn = Make("TextButton", {Size = UDim2.new(0, 108, 0, 32), Position = UDim2.new(1, -16, 1, -14), AnchorPoint = Vector2.new(1, 1), BackgroundColor3 = Theme.Main, Text = "Start  →", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 71}, splash)
Make("UICorner", {CornerRadius = UDim.new(0, 9)}, startBtn)
Tween:Create(splashScale, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()

startBtn.MouseButton1Click:Connect(function()
    local outTw = Tween:Create(splashScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.8})
    outTw:Play()
    outTw.Completed:Wait()
    splash:Destroy()
    miniPill.Visible = false
    ShowMainAnimated()
end)

local titleLbl = Make("TextLabel", {Size = UDim2.new(0, 150, 0, 42), Position = UDim2.new(0, 16, 0, 0), BackgroundTransparency = 1, Text = "ZelenkaMMV", TextColor3 = Theme.Bright, Font = Enum.Font.ArialBold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left}, main)
Make("TextLabel", {Size = UDim2.new(0, 60, 0, 42), Position = UDim2.new(0, 146, 0, 2), BackgroundTransparency = 1, Text = "v2.7", TextColor3 = Color3.fromRGB(150, 165, 155), Font = Enum.Font.Arial, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left}, main)
local divLine = Make("Frame", {Size = UDim2.new(1, -24, 0, 1), Position = UDim2.new(0.5, 0, 0, 42), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Theme.Stroke, BackgroundTransparency = 0.6, BorderSizePixel = 0}, main)

local function ToggleMinimize(hide)
    if hide then
        local tw = Tween:Create(mainScaleObj, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.82})
        tw:Play()
        tw.Completed:Wait()
        main.Visible = false
        miniPill.Visible = true
        pillScaleObj.Scale = 0.8
        Tween:Create(pillScaleObj, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = State.PillScale}):Play()
    else
        miniPill.Visible = false
        ShowMainAnimated()
    end
end
local minBtn = Make("TextButton", {Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -44, 0, 7), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Theme.Dark, BackgroundTransparency = 0.3, Text = "—", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13}, main)
Make("UICorner", {CornerRadius = UDim.new(0, 6)}, minBtn)
local minStroke = Make("UIStroke", {Color = Theme.Main, Thickness = 1.2, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, minBtn)
minBtn.MouseButton1Click:Connect(function() ToggleMinimize(true) end)
openBtn.MouseButton1Click:Connect(function() ToggleMinimize(false) end)

local closeBtn = Make("TextButton", {Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -10, 0, 7), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Theme.TabAct, BackgroundTransparency = 0.25, Text = "X", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13}, main)
Make("UICorner", {CornerRadius = UDim.new(0, 6)}, closeBtn)
local closeStroke = Make("UIStroke", {Color = Theme.Bright, Thickness = 1.2, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, closeBtn)
closeBtn.MouseButton1Click:Connect(function()
    State.SilentAim, State.KnifeOn, State.KnifeAuto, State.ESP, State.AutoPing, State.AutoGrab, State.FOVVisible, State.SpeedGlitch, State.AntiFling, State.Stretch = false, false, false, false, false, false, false, false, false, false
    State.DualKnife, State.DualGun, State.CustomShoot, State.OldEquip, State.NoReload = false, false, false, false, false
    SetBeamChanger(false)
    ResetDual("Knife")
    ResetDual("Gun")
    RestoreShootSounds()
    local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if h then h.WalkSpeed, h.JumpPower = 16, 50 end
    gui:Destroy()
end)

local tabBar = Make("Frame", {Size = UDim2.new(0, 118, 1, -58), Position = UDim2.new(0, 12, 0, 50), BackgroundColor3 = Color3.fromRGB(13, 15, 14), BackgroundTransparency = 0.4}, main)
Make("UICorner", {CornerRadius = UDim.new(0, 12)}, tabBar)
local tbStroke = Make("UIStroke", {Color = Theme.Stroke, Thickness = 1.5, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, tabBar)

local contentArea = Make("Frame", {Size = UDim2.new(1, -152, 1, -58), Position = UDim2.new(0, 138, 0, 50), BackgroundColor3 = Color3.fromRGB(18, 20, 19), BackgroundTransparency = 0.15, ClipsDescendants = true}, main)
Make("UICorner", {CornerRadius = UDim.new(0, 10)}, contentArea)
local caStroke = Make("UIStroke", {Color = Theme.Stroke, Thickness = 1, Transparency = 0.35, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, contentArea)

local ActiveTabName = "SA: Sheriff"
local Tabs, Pages = {}, {}
local function Tab(name, idx, def)
    local b = Make("TextButton", {Size = UDim2.new(1, -12, 0, 26), Position = UDim2.new(0.5, 0, 0, 6 + (idx - 1) * 30), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = def and Theme.TabAct or Theme.TabOff, BackgroundTransparency = def and 0.2 or 0.55, Text = "  " .. name, TextColor3 = def and Color3.new(1, 1, 1) or Color3.fromRGB(185, 195, 188), Font = Enum.Font.ArialBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, tabBar)
    Make("UICorner", {CornerRadius = UDim.new(0, 7)}, b)
    local st = Make("UIStroke", {Color = Theme.Main, Thickness = def and 1.8 or 1.2, Transparency = def and 0.1 or 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
    local p = Make("ScrollingFrame", {Size = UDim2.new(1, -4, 1, -4), Position = UDim2.new(0, 2, 0, 4), BackgroundTransparency = 1, ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Main, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0), Visible = def}, contentArea)
    Make("UIListLayout", {Padding = UDim.new(0, 5)}, p)
    Make("UIPadding", {PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6)}, p)
    Tabs[name], Pages[name] = {b = b, st = st, p = p}, p
    b.MouseButton1Click:Connect(function()
        ActiveTabName = name
        for k, tb in pairs(Tabs) do
            local act = (k == name)
            tb.b.BackgroundColor3 = act and Theme.TabAct or Theme.TabOff
            tb.b.BackgroundTransparency = act and 0.2 or 0.55
            tb.b.TextColor3 = act and Color3.new(1, 1, 1) or Color3.fromRGB(185, 195, 188)
            tb.st.Thickness = act and 1.8 or 1.2
            tb.st.Transparency = act and 0.1 or 0.4
            Pages[k].Visible = act
        end
    end)
    return p
end

OnTheme(function()
    if splash and splash.Parent then splashStroke.Color, splashBar.BackgroundColor3, splashTitle.TextColor3, startBtn.BackgroundColor3 = Theme.Bright, Theme.Bright, Theme.Bright, Theme.Main end
    mpStroke.Color, wLbl.TextColor3 = Theme.Main, Theme.Bright
    mainStroke.Color, titleLbl.TextColor3, divLine.BackgroundColor3 = Theme.Stroke, Theme.Bright, Theme.Stroke
    minBtn.BackgroundColor3, minStroke.Color, closeBtn.BackgroundColor3, closeStroke.Color = Theme.Dark, Theme.Main, Theme.TabAct, Theme.Bright
    tbStroke.Color, caStroke.Color = Theme.Stroke, Theme.Stroke
    for k, tb in pairs(Tabs) do
        local act = (k == ActiveTabName)
        tb.b.BackgroundColor3 = act and Theme.TabAct or Theme.TabOff
        tb.st.Color = Theme.Main
        tb.p.ScrollBarImageColor3 = Theme.Main
    end
end)

local pPlayer = Tab("Player", 1, false)
local pTeleport = Tab("Teleport", 2, false)
local pVisual = Tab("Visual", 3, false)
local pEsp = Tab("ESP", 4, false)
local pSheriff = Tab("SA: Sheriff", 5, true)
local pMurder = Tab("SA: Murder", 6, false)
local pMobile = Tab("Mobile", 7, false)
local pSettings = Tab("Settings", 8, false)
local pConfigs = Tab("Configs", 9, false)
local function Section(p, txt)
    local f = Make("Frame", {Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1}, p)
    local l1 = Make("Frame", {Size = UDim2.new(0, 10, 0, 1), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = Theme.Stroke, BackgroundTransparency = 0.5, BorderSizePixel = 0}, f)
    local l = Make("TextLabel", {Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Position = UDim2.new(0, 15, 0, 0), BackgroundTransparency = 1, Text = txt, TextColor3 = Theme.Main, Font = Enum.Font.ArialBold, TextSize = 11}, f)
    local line = Make("Frame", {Size = UDim2.new(1, -95, 0, 1), Position = UDim2.new(0, 90, 0.5, 0), BackgroundColor3 = Theme.Stroke, BackgroundTransparency = 0.5, BorderSizePixel = 0}, f)
    task.defer(function() local w = l.AbsoluteSize.X line.Position = UDim2.new(0, 20 + w, 0.5, 0) line.Size = UDim2.new(1, -(22 + w), 0, 1) end)
    OnTheme(function() l1.BackgroundColor3, l.TextColor3, line.BackgroundColor3 = Theme.Stroke, Theme.Main, Theme.Stroke end)
end

local UIControls = {}

local function Toggle(p, txt, subTxt, def, cb)
    local h = (subTxt and subTxt ~= "") and 40 or 32
    local r = Make("TextButton", {Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Color3.fromRGB(16, 19, 17), BackgroundTransparency = 0.2, Text = "", AutoButtonColor = false}, p)
    Make("UICorner", {CornerRadius = UDim.new(0, 8)}, r)
    local st = Make("UIStroke", {Color = def and Theme.Stroke or Color3.fromRGB(55, 62, 58), Thickness = 1, Transparency = def and 0.25 or 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, r)
    Make("TextLabel", {Size = UDim2.new(1, -60, 0, 15), Position = UDim2.new(0, 10, 0, (subTxt and subTxt ~= "") and 5 or 8), BackgroundTransparency = 1, Text = txt, TextColor3 = Color3.fromRGB(240, 245, 240), Font = Enum.Font.ArialBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left}, r)
    if subTxt and subTxt ~= "" then
        Make("TextLabel", {Size = UDim2.new(1, -60, 0, 12), Position = UDim2.new(0, 10, 0, 22), BackgroundTransparency = 1, Text = subTxt, TextColor3 = Color3.fromRGB(115, 125, 120), Font = Enum.Font.Arial, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, r)
    end
    local pill = Make("Frame", {Size = UDim2.new(0, 36, 0, 18), Position = UDim2.new(1, -10, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = def and Theme.Main or Color3.fromRGB(48, 52, 50)}, r)
    Make("UICorner", {CornerRadius = UDim.new(1, 0)}, pill)
    local dot = Make("Frame", {Size = UDim2.new(0, 14, 0, 14), Position = def and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = Color3.new(1, 1, 1)}, pill)
    Make("UICorner", {CornerRadius = UDim.new(1, 0)}, dot)
    local on = def
    local function setToggle(val, silent)
        on = not not val
        Tween:Create(pill, TweenInfo.new(0.15), {BackgroundColor3 = on and Theme.Main or Color3.fromRGB(48, 52, 50)}):Play()
        Tween:Create(dot, TweenInfo.new(0.15), {Position = on and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)}):Play()
        st.Color = on and Theme.Stroke or Color3.fromRGB(55, 62, 58)
        st.Transparency = on and 0.25 or 0.4
        if not silent then cb(on) end
    end
    r.MouseButton1Click:Connect(function() setToggle(not on, false) end)
    OnTheme(function() if on then pill.BackgroundColor3, st.Color = Theme.Main, Theme.Stroke end end)
    if txt ~= "Auto-Load" then
        local uid = tostring(p.Name) .. "_" .. txt
        UIControls[uid] = {type = "toggle", get = function() return on end, set = function(v) setToggle(v, false) end}
    end
    return r
end

local function Slider(p, txt, subTxt, minV, maxV, defV, isFloat, fmtFn, cb)
    local box = Make("Frame", {Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Color3.fromRGB(16, 19, 17), BackgroundTransparency = 0.2}, p)
    Make("UICorner", {CornerRadius = UDim.new(0, 8)}, box)
    Make("UIStroke", {Color = Color3.fromRGB(55, 62, 58), Thickness = 1, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, box)
    Make("TextLabel", {Size = UDim2.new(0.6, 0, 0, 15), Position = UDim2.new(0, 10, 0, 5), BackgroundTransparency = 1, Text = txt, TextColor3 = Color3.fromRGB(240, 245, 240), Font = Enum.Font.ArialBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left}, box)
    local vLbl = Make("TextLabel", {Size = UDim2.new(0.36, 0, 0, 15), Position = UDim2.new(0.61, 0, 0, 5), BackgroundTransparency = 1, Text = fmtFn(defV), TextColor3 = Theme.Bright, Font = Enum.Font.ArialBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right}, box)
    Make("TextLabel", {Size = UDim2.new(1, -20, 0, 11), Position = UDim2.new(0, 10, 0, 20), BackgroundTransparency = 1, Text = subTxt, TextColor3 = Color3.fromRGB(115, 125, 120), Font = Enum.Font.Arial, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left}, box)
    local bar = Make("Frame", {Size = UDim2.new(1, -20, 0, 5), Position = UDim2.new(0, 10, 1, -11), BackgroundColor3 = Color3.fromRGB(38, 42, 40)}, box)
    Make("UICorner", {CornerRadius = UDim.new(1, 0)}, bar)
    local fill = Make("Frame", {Size = UDim2.new((defV - minV) / (maxV - minV), 0, 1, 0), BackgroundColor3 = Theme.Main}, bar)
    Make("UICorner", {CornerRadius = UDim.new(1, 0)}, fill)
    local knob = Make("Frame", {Size = UDim2.new(0, 13, 0, 13), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new((defV - minV) / (maxV - minV), 0, 0.5, 0), BackgroundColor3 = Theme.Bright}, bar)
    Make("UICorner", {CornerRadius = UDim.new(1, 0)}, knob)
    local hit = Make("TextButton", {Size = UDim2.new(1, 0, 1, 20), Position = UDim2.new(0, 0, 0.5, -10), BackgroundTransparency = 1, Text = ""}, bar)
    local curVal = defV
    local function setVal(v)
        v = isFloat and (math.floor(v * 100 + 0.5) / 100) or math.floor(v + 0.5)
        v = math.clamp(v, minV, maxV)
        curVal = v
        local pct = (v - minV) / (maxV - minV)
        fill.Size, knob.Position, vLbl.Text = UDim2.new(pct, 0, 1, 0), UDim2.new(pct, 0, 0.5, 0), fmtFn(v)
        cb(v)
    end
    local drag, startX, startW = false, 0, 1
    local function upd(x) setVal(minV + (maxV - minV) * math.clamp((x - startX) / startW, 0, 1)) end
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            drag, startX, startW = true, bar.AbsolutePosition.X, math.max(bar.AbsoluteSize.X, 1)
            upd(i.Position.X)
        end
    end)
    UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag = false end end)
    UIS.InputChanged:Connect(function(i) if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then upd(i.Position.X) end end)
    OnTheme(function() vLbl.TextColor3, fill.BackgroundColor3, knob.BackgroundColor3 = Theme.Bright, Theme.Main, Theme.Bright end)
    local uid = tostring(p.Name) .. "_" .. txt
    UIControls[uid] = {type = "slider", get = function() return curVal end, set = function(v) if type(v) == "number" then setVal(v) end end}
    return setVal
end
local ep = Make("Frame", {Size = UDim2.new(0, 260, 0, 220), Position = UDim2.new(0.5, -130, 0.5, -110), BackgroundColor3 = Color3.fromRGB(14, 16, 15), Visible = false, ZIndex = 50, Active = true}, gui)
Make("UICorner", {CornerRadius = UDim.new(0, 12)}, ep)
local epStroke = Make("UIStroke", {Color = Theme.Main, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, ep)
local epTitle = Make("TextLabel", {Size = UDim2.new(1, -40, 0, 26), Position = UDim2.new(0, 12, 0, 4), BackgroundTransparency = 1, Text = "Button", TextColor3 = Theme.Bright, Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Active = true, ZIndex = 51}, ep)
MakeDraggable(ep, epTitle)
Make("TextButton", {Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(1, -30, 0, 5), BackgroundColor3 = Color3.fromRGB(160, 25, 40), Text = "X", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 51}, ep).MouseButton1Click:Connect(function() ep.Visible = false end)
local epSizeLbl = Make("TextLabel", {Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 32), BackgroundTransparency = 1, Text = "Button Size: 84px", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamSemibold, TextSize = 11, ZIndex = 51}, ep)
local epBar = Make("Frame", {Size = UDim2.new(1, -28, 0, 6), Position = UDim2.new(0, 14, 0, 54), BackgroundColor3 = Color3.fromRGB(40, 45, 42), ZIndex = 51}, ep)
Make("UICorner", {CornerRadius = UDim.new(1, 0)}, epBar)
local epFill = Make("Frame", {Size = UDim2.new(0.3, 0, 1, 0), BackgroundColor3 = Theme.Main, ZIndex = 52}, epBar)
local epHit = Make("TextButton", {Size = UDim2.new(1, 0, 1, 20), Position = UDim2.new(0, 0, 0.5, -10), BackgroundTransparency = 1, Text = "", ZIndex = 53}, epBar)
local epReset = Make("TextButton", {Size = UDim2.new(0.44, 0, 0, 24), Position = UDim2.new(0.05, 0, 0, 68), BackgroundColor3 = Color3.fromRGB(28, 34, 30), Text = "Reset", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 51}, ep)
local epLock = Make("TextButton", {Size = UDim2.new(0.44, 0, 0, 24), Position = UDim2.new(0.51, 0, 0, 68), BackgroundColor3 = Color3.fromRGB(28, 34, 30), Text = "Lock", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 51}, ep)
Make("UICorner", {CornerRadius = UDim.new(0, 6)}, epReset) Make("UICorner", {CornerRadius = UDim.new(0, 6)}, epLock)
local grid = Make("Frame", {Size = UDim2.new(1, -24, 0, 72), Position = UDim2.new(0, 12, 0, 105), BackgroundTransparency = 1, ZIndex = 51}, ep)
Make("UIGridLayout", {CellSize = UDim2.new(0.23, 0, 0, 28), CellPadding = UDim2.new(0.025, 0, 0, 6)}, grid)
Make("TextLabel", {Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -20), BackgroundTransparency = 1, Text = "Hold 1.5s to open | X to close", TextColor3 = Color3.fromRGB(130, 140, 135), Font = Enum.Font.Gotham, TextSize = 9, ZIndex = 51}, ep)
OnTheme(function() epStroke.Color, epTitle.TextColor3, epFill.BackgroundColor3 = Theme.Main, Theme.Bright, Theme.Main end)

local curEdit, epDrag, epStartX, epStartW = nil, false, 0, 1
local BtnColors = {{"GREEN", Color3.fromRGB(35, 225, 105)}, {"RED", Color3.fromRGB(230, 30, 45)}, {"PURPLE", Color3.fromRGB(165, 55, 245)}, {"BLUE", Color3.fromRGB(35, 125, 250)}, {"PINK", Color3.fromRGB(245, 75, 170)}, {"YELLOW", Color3.fromRGB(240, 200, 30)}, {"GREY", Color3.fromRGB(155, 165, 160)}, {"WHITE", Color3.fromRGB(235, 235, 235)}}
for _, th in ipairs(BtnColors) do
    local cb = Make("TextButton", {BackgroundColor3 = Color3.fromRGB(24, 28, 25), Text = th[1], TextColor3 = th[2], Font = Enum.Font.GothamBlack, TextSize = 9, ZIndex = 52}, grid)
    Make("UICorner", {CornerRadius = UDim.new(0, 6)}, cb)
    cb.MouseButton1Click:Connect(function()
        if curEdit then
            curEdit.customCol = th[2]
            curEdit.st.Color, curEdit.lbl.TextColor3 = th[2], th[2]
            if curEdit.ico then curEdit.ico.ImageColor3 = th[2] end
        end
    end)
end

local function updEp(x)
    if not curEdit then return end
    local pct = math.clamp((x - epStartX) / epStartW, 0, 1)
    local px = math.floor(48 + 132 * pct)
    epFill.Size, epSizeLbl.Text, curEdit.b.Size = UDim2.new(pct, 0, 1, 0), "Button Size: " .. px .. "px", UDim2.new(0, px, 0, px)
    if curEdit.ico then curEdit.ico.Size = UDim2.new(0, px * 0.54, 0, px * 0.54) end
end
epHit.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        epDrag, epStartX, epStartW = true, epBar.AbsolutePosition.X, math.max(epBar.AbsoluteSize.X, 1)
        updEp(i.Position.X)
    end
end)
UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then epDrag = false end end)
UIS.InputChanged:Connect(function(i) if epDrag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then updEp(i.Position.X) end end)
epLock.MouseButton1Click:Connect(function() if curEdit then curEdit.lock = not curEdit.lock epLock.Text = curEdit.lock and "Unlock" or "Lock" end end)
epReset.MouseButton1Click:Connect(function()
    if not curEdit then return end
    curEdit.customCol = nil
    local baseCol = curEdit.defCol or Theme.Bright
    curEdit.st.Color, curEdit.lbl.TextColor3 = baseCol, baseCol
    if curEdit.ico then curEdit.ico.ImageColor3 = baseCol curEdit.ico.Size = UDim2.new(0, curEdit.sz * 0.54, 0, curEdit.sz * 0.54) end
    curEdit.b.Size, curEdit.b.Position, curEdit.lock, epLock.Text = UDim2.new(0, curEdit.sz, 0, curEdit.sz), curEdit.pos, false, "Lock"
end)

local FloatBtns, ShootIconObj = {}, nil
local function FloatBtn(k, txt, iconId, pos, sz, defCol, cb)
    if FloatBtns[k] then FloatBtns[k].b:Destroy() FloatBtns[k] = nil if k == "Shoot" then ShootIconObj = nil end end
    if not cb then return end
    local startCol = defCol or Theme.Bright
    local b = Make("TextButton", {Size = UDim2.new(0, sz, 0, sz), Position = pos, BackgroundColor3 = Color3.fromRGB(18, 22, 20), BackgroundTransparency = 0.35, Text = "", AutoButtonColor = false}, gui)
    Make("UICorner", {CornerRadius = UDim.new(0, 16)}, b)
    local st = Make("UIStroke", {Color = startCol, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
    local ico, lbl
    if iconId then
        ico = Make("ImageLabel", {Size = UDim2.new(0, sz * 0.54, 0, sz * 0.54), Position = UDim2.new(0.5, 0, 0.38, 0), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = ImgId(iconId), ImageColor3 = startCol}, b)
        lbl = Make("TextLabel", {Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -21), BackgroundTransparency = 1, Text = txt, TextColor3 = startCol, Font = Enum.Font.GothamBlack, TextSize = 11}, b)
        if k == "Shoot" then ShootIconObj = ico end
    else
        lbl = Make("TextLabel", {Size = UDim2.new(1, -6, 1, -6), Position = UDim2.new(0.5, 0, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Text = txt, TextColor3 = startCol, Font = Enum.Font.GothamBlack, TextSize = 11}, b)
    end
    local d = {b = b, st = st, ico = ico, lbl = lbl, pos = pos, sz = sz, lock = false, defCol = defCol, customCol = nil}
    FloatBtns[k] = d
    OnTheme(function()
        if not d.customCol and not d.defCol and d.b and d.b.Parent then
            d.st.Color, d.lbl.TextColor3 = Theme.Bright, Theme.Bright
            if d.ico then d.ico.ImageColor3 = Theme.Bright end
        end
    end)

    local hold, mov, sp, sbp = false, false, nil, nil
    b.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            hold, mov, sp, sbp = true, false, i.Position, b.Position
            task.spawn(function()
                local t = tick()
                while hold and not mov do
                    if tick() - t >= 1.5 then hold, curEdit, epTitle.Text, epSizeLbl.Text, epLock.Text, ep.Visible = false, d, txt:gsub("\n", " "), "Button Size: " .. b.AbsoluteSize.X .. "px", d.lock and "Unlock" or "Lock", true break end
                    task.wait(0.05)
                end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if hold and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local dl = i.Position - sp
            if dl.Magnitude > 8 then mov = true if not d.lock then b.Position = UDim2.new(sbp.X.Scale, sbp.X.Offset + dl.X, sbp.Y.Scale, sbp.Y.Offset + dl.Y) end end
        end
    end)
    b.InputEnded:Connect(function(i) if (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then if hold and not mov then cb() end hold = false end end)
end
local function BtnRow(p, txt, subTxt, btnTxt, cb)
    local h = (subTxt and subTxt ~= "") and 40 or 32
    local r = Make("Frame", {Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Color3.fromRGB(16, 19, 17), BackgroundTransparency = 0.25}, p)
    Make("UICorner", {CornerRadius = UDim.new(0, 8)}, r)
    Make("TextLabel", {Size = UDim2.new(1, -95, 0, 15), Position = UDim2.new(0, 10, 0, (subTxt and subTxt ~= "") and 5 or 8), BackgroundTransparency = 1, Text = txt, TextColor3 = Color3.fromRGB(240, 244, 241), Font = Enum.Font.ArialBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left}, r)
    if subTxt and subTxt ~= "" then
        Make("TextLabel", {Size = UDim2.new(1, -95, 0, 12), Position = UDim2.new(0, 10, 0, 22), BackgroundTransparency = 1, Text = subTxt, TextColor3 = Color3.fromRGB(115, 125, 120), Font = Enum.Font.Arial, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left}, r)
    end
    local b = Make("TextButton", {Size = UDim2.new(0, 80, 0, 22), Position = UDim2.new(1, -10, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = Theme.Main, BackgroundTransparency = 0.15, Text = btnTxt, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.ArialBold, TextSize = 11}, r)
    Make("UICorner", {CornerRadius = UDim.new(0, 6)}, b)
    b.MouseButton1Click:Connect(function()
        Tween:Create(b, TweenInfo.new(0.1), {BackgroundTransparency = 0}):Play()
        task.delay(0.15, function() if b and b.Parent then Tween:Create(b, TweenInfo.new(0.15), {BackgroundTransparency = 0.15}):Play() end end)
        cb(b)
    end)
    OnTheme(function() b.BackgroundColor3 = Theme.Main end)
    return r
end

Section(pPlayer, "Movement & Protection")
Slider(pPlayer, "WalkSpeed", "Character movement speed", 16, 60, 16, false, function(v) return v .. "" end, function(v) State.WalkSpeed = v local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid") if h then h.WalkSpeed = v end end)
Slider(pPlayer, "JumpPower", "Character jump height", 50, 150, 50, false, function(v) return v .. "" end, function(v) State.JumpPower = v local h = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid") if h then h.UseJumpPower = true h.JumpPower = v end end)
Toggle(pPlayer, "Speed Glitch (Jump)", "Boost speed while jumping", false, function(v) State.SpeedGlitch = v end)
Slider(pPlayer, "Glitch Max Speed", "Max WalkSpeed in a single jump", 20, 1000, State.GlitchMaxSpeed, false, function(v) return v .. " WS" end, function(v) State.GlitchMaxSpeed = v end)
Slider(pPlayer, "Air Speed Gain", "WalkSpeed gained per second in air", 5, 350, State.GlitchAccel, false, function(v) return "+" .. v .. " WS/s" end, function(v) State.GlitchAccel = v end)
Toggle(pPlayer, "Anti-Fling", "Block exploiters from flinging you off map", false, function(v) State.AntiFling = v end)
Section(pPlayer, "Gun Pickup & Actions")
Toggle(pPlayer, "Auto Grab Gun", "Automatically grab dropped gun", false, function(v) State.AutoGrab = v end)
BtnRow(pPlayer, "Grab Gun Now", "Teleport dropped gun to you [G]", "Grab", function() GrabGun() end)
BtnRow(pPlayer, "Fling Murderer", "Launch murderer off the map", "Fling", function() local m = FindRole("Murderer") if m then task.spawn(Fling, m) end end)
BtnRow(pPlayer, "Fling Sheriff", "Launch sheriff or hero off the map", "Fling", function() local s = FindSheriffOrHero() if s then task.spawn(Fling, s) end end)
Section(pPlayer, "Bomb Jump")
Toggle(pPlayer, "Auto Gold Bomb Jump", "Auto double jump in mid-air using GoldBomb", false, function(v) State.GoldBombJump = v end)
Toggle(pPlayer, "Auto Bomb Jump", "Auto double jump in mid-air using FakeBomb", false, function(v) State.BombJump = v end)
Section(pTeleport, "Map & Lobby")
BtnRow(pTeleport, "TP to Map", "Teleport directly onto the active map", "TP", function() TeleportTo("Map") end)
BtnRow(pTeleport, "TP to Lobby", "Return back to the lobby safely", "TP", function() TeleportTo("Lobby") end)
Section(pTeleport, "Players & Items")
BtnRow(pTeleport, "TP to Murderer", "Teleport behind the Murderer", "TP", function() TeleportTo("Murderer") end)
BtnRow(pTeleport, "TP to Sheriff / Hero", "Teleport to Sheriff or Hero", "TP", function() TeleportTo("Sheriff") end)
BtnRow(pTeleport, "TP to Dropped Gun", "Teleport directly to dropped gun", "TP", function() TeleportTo("Gun") end)

Section(pVisual, "Gun Visuals")
Toggle(pVisual, "Beam Color Changer", "Customize gun bullet trail color & size", false, function(v) SetBeamChanger(v) end)
local BeamPalette = {{"Green", Color3.fromRGB(25, 210, 95)}, {"Red", Color3.fromRGB(235, 45, 55)}, {"Blue", Color3.fromRGB(45, 135, 250)}, {"Purple", Color3.fromRGB(165, 55, 245)}, {"Yellow", Color3.fromRGB(245, 205, 35)}, {"Pink", Color3.fromRGB(245, 75, 170)}, {"Cyan", Color3.fromRGB(35, 225, 235)}, {"White", Color3.fromRGB(240, 240, 240)}}
local bColIdx = 1
local beamColBtn = BtnRow(pVisual, "Beam Color", "Cycle gun beam color", "Green", function(btn)
    bColIdx = (bColIdx % #BeamPalette) + 1
    State.BeamColor = BeamPalette[bColIdx][2]
    btn.Text = BeamPalette[bColIdx][1]
    RefreshAllBeams()
end)
BtnRow(pVisual, "Reset Beam Color", "Restore default green beam color", "Reset", function()
    bColIdx = 1
    State.BeamColor = BeamPalette[1][2]
    beamColBtn.Text = BeamPalette[1][1]
    RefreshAllBeams()
end)
Slider(pVisual, "Beam Width", "Bullet beam thickness multiplier", 1, 20, 10, false, function(v) return v .. "x" end, function(v) State.BeamWidth = v / 10 RefreshAllBeams() end)
Toggle(pVisual, "Beam VFX", "Enable textured beam VFX & hit sparkles", false, function(v) State.BeamVFX = v RefreshAllBeams() end)
local BeamVFXList, bVfxIdx = {"None", "Beam 1", "Beam 2", "Beam 3"}, 1
BtnRow(pVisual, "Beam VFX Preset", "Select beam VFX style", "None", function(btn)
    bVfxIdx = (bVfxIdx % #BeamVFXList) + 1
    State.BeamPreset = BeamVFXList[bVfxIdx]
    btn.Text = State.BeamPreset
    RefreshAllBeams()
end)

Section(pVisual, "Weapon Visuals & Sounds")
Toggle(pVisual, "Two-Handed Knife", "Hold knife with both hands — visual only", false, function(v) State.DualKnife = v SyncDual("Knife") end)
Toggle(pVisual, "Two-Handed Gun", "Hold gun with both hands — visual only", false, function(v) State.DualGun = v SyncDual("Gun") end)
Toggle(pVisual, "Custom Shoot Sound", "Replace gun shot sound with preset", false, function(v) State.CustomShoot = v ApplyShootSounds() end)
local ShootList, sPreIdx = {"None", "Raygun", "Magical", "GingerScope"}, 1
BtnRow(pVisual, "Shoot Sound Preset", "Select custom gunshot sound", "None", function(btn)
    sPreIdx = (sPreIdx % #ShootList) + 1
    State.ShootPreset = ShootList[sPreIdx]
    btn.Text = State.ShootPreset
    ApplyShootSounds()
end)
local Lighting = game:GetService("Lighting")

local function UpdateShaders()
    for _, name in ipairs({"ZelenkaBloom", "ZelenkaCC", "ZelenkaSunRays"}) do
        local old = Lighting:FindFirstChild(name)
        if old then old:Destroy() end
    end
    if not State.Shaders then return end

    local bloom = Instance.new("BloomEffect")
    bloom.Name = "ZelenkaBloom"
    bloom.Intensity = State.ShaderBloom
    bloom.Size = 24
    bloom.Threshold = 1.15
    bloom.Parent = Lighting

    local cc = Instance.new("ColorCorrectionEffect")
    cc.Name = "ZelenkaCC"
    cc.Brightness = State.ShaderBright
    cc.Contrast = State.ShaderContrast
    cc.Saturation = State.ShaderSat
    cc.Parent = Lighting

    local rays = Instance.new("SunRaysEffect")
    rays.Name = "ZelenkaSunRays"
    rays.Intensity = 0.12
    rays.Spread = 0.65
    rays.Parent = Lighting
end

Section(pVisual, "Custom Shaders")
Toggle(pVisual, "Enable Shaders", "Cinema Bloom, ColorCorrection & SunRays", false, function(v)
    State.Shaders = v
    UpdateShaders()
end)
Slider(pVisual, "Saturation", "Color intensity (-0.5 to 1.0)", -0.5, 1.0, 0.25, true, function(v) return tostring(v) end, function(v)
    State.ShaderSat = v
    UpdateShaders()
end)
Slider(pVisual, "Contrast", "Image contrast (-0.3 to 0.8)", -0.3, 0.8, 0.15, true, function(v) return tostring(v) end, function(v)
    State.ShaderContrast = v
    UpdateShaders()
end)
Slider(pVisual, "Brightness", "Overall exposure (-0.2 to 0.4)", -0.2, 0.4, 0.03, true, function(v) return tostring(v) end, function(v)
    State.ShaderBright = v
    UpdateShaders()
end)
Slider(pVisual, "Bloom Glow", "Neon & light glow (0 to 1.5)", 0, 1.5, 0.45, true, function(v) return tostring(v) end, function(v)
    State.ShaderBloom = v
    UpdateShaders()
end)
local origClockTime = Lighting.ClockTime

task.spawn(function()
    while gui and gui.Parent do
        if State.TimeChanger then
            Lighting.ClockTime = State.ClockTime
        end
        task.wait(0.2)
    end
end)

Section(pVisual, "World Time")
Toggle(pVisual, "Time Changer", "Override map time of day", false, function(v)
    State.TimeChanger = v
    Lighting.ClockTime = v and State.ClockTime or origClockTime
end)
Slider(pVisual, "Clock Time", "Set time of day (0 - 24h)", 0, 24, 14, true, function(v) return tostring(v) .. "h" end, function(v)
    State.ClockTime = v
    if State.TimeChanger then Lighting.ClockTime = v end
end)

Toggle(pVisual, "Old Gun Equip Sound", "Play classic equip sound on tool equip", false, function(v) State.OldEquip = v end)
Toggle(pVisual, "No Reload Animation", "Block weapon reload/equip animations", false, function(v) State.NoReload = v end)

Section(pVisual, "Aspect Ratio Stretch")
Toggle(pVisual, "Stretch Screen", "Real 4:3 / 5:4 horizontal screen stretch", false, function(v) State.Stretch = v end)
Slider(pVisual, "Stretch Ratio", "Lower = wider characters (0.75 = 4:3, 0.65 = 5:4)", 0.55, 0.95, State.StretchAmount, true, function(v) return string.format("%.2f", v) end, function(v) State.StretchAmount = v end)
Section(pVisual, "Skybox Themes")
local SkyThemes = {
    {"Default Sky", "Restore original map sky", nil},
    {"Red Sky", "Crimson skybox theme", "129838179716069"},
    {"Orange Sky", "Sunset orange skybox", "105989843625591"},
    {"Yellow Sky", "Golden yellow skybox", "126037096844980"},
    {"Green Sky", "Emerald green skybox", "133999663988963"},
    {"Purple Sky", "Violet purple skybox", "122093055077431"},
    {"Black Sky", "Dark void skybox", "74512794875847"}
}
for _, sk in ipairs(SkyThemes) do BtnRow(pVisual, sk[1], sk[2], "Apply", function() SetSky(sk[3]) end) end

Section(pEsp, "Highlights")
local Cols = {Murderer = Color3.fromRGB(235, 45, 45), Sheriff = Color3.fromRGB(45, 130, 255), Hero = Color3.fromRGB(255, 215, 0), Innocent = Color3.fromRGB(50, 210, 80)}
local function ClearESP()
    for _, p in ipairs(Players:GetPlayers()) do if p.Character and p.Character:FindFirstChild("CleanHL") then p.Character.CleanHL:Destroy() end end
    local g = workspace:FindFirstChild("CleanGunHL", true) if g then g:Destroy() end
end
Toggle(pEsp, "Show Murderer", "Highlight Murderer in red", true, function(v) State.EspMurd = v end)
Toggle(pEsp, "Show Sheriff / Hero", "Highlight Sheriff (blue) & Hero (gold)", true, function(v) State.EspSheriff = v end)
Toggle(pEsp, "Show Innocent", "Highlight Innocent players in green", true, function(v) State.EspInno = v end)
Toggle(pEsp, "Show Dropped Gun", "Highlight dropped gun on the map", true, function(v) State.EspGun = v end)

Section(pSheriff, "Gun Silent Aim")
Toggle(pSheriff, "Silent Aim Enabled", "Murderer predictive aim on click/tap", false, function(v) State.SilentAim = v end)
Toggle(pSheriff, "Wall Check (Gun)", "Don't waste shots through solid walls", false, function(v) State.GunWallCheck = v end)
Toggle(pSheriff, "Auto Shoot Murderer", "Automatically shoot visible Murderer in FOV", false, function(v) State.AutoShootMurd = v end)
Toggle(pSheriff, "FOV Visible", "FOV ring on screen — only targets inside FOV", false, function(v) State.FOVVisible = v end)
Slider(pSheriff, "FOV Size", "Ring radius (px)", 30, 500, State.FOVSize, false, function(v) return v .. "px" end, function(v) State.FOVSize = v end)
Toggle(pSheriff, "Auto Ping Sync", "Automatically match prediction to your ping", true, function(v) State.AutoPing = v end)
local setPred = Slider(pSheriff, "Prediction", "Ping compensation factor", 0.0, 6.0, State.Prediction, true, function(v) return string.format("%.1f (%dms)", v, math.floor(v * 42)) end, function(v) State.Prediction = v end)

Section(pMurder, "Knife Throw Aimbot")
Toggle(pMurder, "Knife Throw Aimbot", "Auto-aim knife throw at target", false, function(v) State.KnifeOn = v if not v then StickyKnifeChar = nil end end)
local KnifeModes, kModeIdx = {"Smart", "Crosshair", "Nearest", "Sheriff"}, 1
BtnRow(pMurder, "Target Mode", "Target priority (Smart / Crosshair / Nearest / Sheriff)", State.KnifeMode, function(btn)
    kModeIdx = (kModeIdx % #KnifeModes) + 1
    State.KnifeMode = KnifeModes[kModeIdx]
    btn.Text = State.KnifeMode
end)
Slider(pMurder, "Max Distance", "Maximum knife throw range (st)", 30, 400, State.KnifeMaxDist, false, function(v) return v .. " st" end, function(v) State.KnifeMaxDist = v end)
Slider(pMurder, "Aim FOV", "Knife target search angle", 10, 360, State.KnifeFOV, false, function(v) return v .. "°" end, function(v) State.KnifeFOV = v end)
Toggle(pMurder, "Wall Check", "Ignore targets behind walls", true, function(v) State.KnifeWall = v end)
Toggle(pMurder, "Predict Movement", "Lead moving targets (speed 96 st/s)", true, function(v) State.KnifePredict = v end)
Slider(pMurder, "Lead %", "Movement prediction strength", 0, 150, State.KnifeLead, false, function(v) return v .. "%" end, function(v) State.KnifeLead = v end)
Toggle(pMurder, "Sticky Target", "Keep lock on current target", true, function(v) State.KnifeSticky = v end)
Toggle(pMurder, "Target Marker", "Show marker above locked target", true, function(v) State.KnifeShow = v end)
Section(pMurder, "Auto Throw")
Toggle(pMurder, "Auto Throw", "Automatically throw knife when target in range", false, function(v) State.KnifeAuto = v end)
Slider(pMurder, "Auto Range", "Max distance for Auto Throw (st)", 20, 200, State.KnifeAutoRange, false, function(v) return v .. " st" end, function(v) State.KnifeAutoRange = v end)

Section(pMobile, "Combat Buttons")
Toggle(pMobile, "Show Shoot Murderer", "Floating white SHOOT button with crosshair", false, function(v) FloatBtn("Shoot", "SHOOT", "119104410363989", UDim2.new(0.82, 0, 0.62, 0), 84, Color3.fromRGB(240, 240, 240), v and function() ShootMurderer(true, false) end or nil) end)
Slider(pMobile, "Shoot Icon Spin Speed", "Rotation speed of SHOOT crosshair", 0, 360, State.ShootSpin, false, function(v) return v .. "°/s" end, function(v) State.ShootSpin = v end)
Section(pMobile, "Utility & Fling Buttons")
Toggle(pMobile, "Show Grab Gun Btn", "Floating yellow GRAB GUN button", false, function(v) FloatBtn("Grab", "GRAB\nGUN", nil, UDim2.new(0.73, 0, 0.62, 0), 66, Color3.fromRGB(245, 205, 35), v and GrabGun or nil) end)
Toggle(pMobile, "Show Fling Murd Btn", "Floating red FLING MURD button", false, function(v) FloatBtn("FlingMurd", "FLING\nMURD", nil, UDim2.new(0.73, 0, 0.45, 0), 66, Color3.fromRGB(235, 45, 55), v and function() local m = FindRole("Murderer") if m then task.spawn(Fling, m) end end or nil) end)
Toggle(pMobile, "Show Fling Sheriff Btn", "Floating blue FLING SHERIFF button", false, function(v) FloatBtn("FlingSheriff", "FLING\nSHERIFF", nil, UDim2.new(0.64, 0, 0.45, 0), 66, Color3.fromRGB(45, 135, 250), v and function() local s = FindSheriffOrHero() if s then task.spawn(Fling, s) end end or nil) end)

Section(pSettings, "Interface Scale")
Slider(pSettings, "Main Menu Size", "Scale main GUI window (50% - 160%)", 50, 160, 100, false, function(v) return v .. "%" end, function(v) State.MenuScale = v / 100 mainScaleObj.Scale = State.MenuScale end)
Slider(pSettings, "Notifications Size", "Scale popup notifications (50% - 180%)", 50, 180, 100, false, function(v) return v .. "%" end, function(v) State.NotifScale = v / 100 end)
BtnRow(pSettings, "Test Notification", "Preview notification size", "Test", function() Notify("ZelenkaMMV", "Size preview (" .. math.floor(State.NotifScale * 100) .. "%)") end)
Slider(pSettings, "Minimized Window Size", "Scale floating W | ZelenkaMMV pill (50% - 180%)", 50, 180, 100, false, function(v) return v .. "%" end, function(v) State.PillScale = v / 100 pillScaleObj.Scale = State.PillScale end)

Section(pSettings, "Menu Color Theme")
local MenuThemes = {
    {"Zelenka Green (Default)", "Classic emerald green style", Color3.fromRGB(25, 210, 95), Color3.fromRGB(50, 245, 125), Color3.fromRGB(18, 125, 55)},
    {"Crimson Red", "Original RuzHub red style", Color3.fromRGB(220, 25, 45), Color3.fromRGB(255, 55, 75), Color3.fromRGB(145, 15, 30)},
    {"Royal Purple", "Neon violet menu theme", Color3.fromRGB(155, 50, 240), Color3.fromRGB(190, 95, 255), Color3.fromRGB(95, 25, 155)},
    {"Ocean Blue", "Electric blue menu theme", Color3.fromRGB(30, 125, 245), Color3.fromRGB(70, 165, 255), Color3.fromRGB(18, 75, 155)},
    {"Sunset Orange", "Bright orange menu theme", Color3.fromRGB(240, 115, 20), Color3.fromRGB(255, 150, 55), Color3.fromRGB(150, 65, 10)},
    {"Cyber Pink", "Hot pink menu theme", Color3.fromRGB(235, 65, 160), Color3.fromRGB(255, 110, 195), Color3.fromRGB(145, 30, 95)},
    {"Gold Yellow", "Golden yellow menu theme", Color3.fromRGB(230, 190, 20), Color3.fromRGB(255, 220, 60), Color3.fromRGB(140, 110, 10)}
}
for _, th in ipairs(MenuThemes) do
    BtnRow(pSettings, th[1], th[2], "Set", function() ApplyTheme(th[3], th[4], th[5]) end)
end

local fovRing = Make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), BackgroundTransparency = 1, Visible = false, ZIndex = 20}, gui)
Make("UICorner", {CornerRadius = UDim.new(1, 0)}, fovRing)
local fovStroke = Make("UIStroke", {Color = Theme.Bright, Thickness = 1.5}, fovRing)
OnTheme(function() fovStroke.Color = Theme.Bright end)

local knifeMarker = Make("BillboardGui", {Name = "ZelenkaKnifeTarget", Size = UDim2.fromOffset(96, 26), StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0), AlwaysOnTop = true, ResetOnSpawn = false, Enabled = false}, gui)
local kmLabel = Make("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(255, 110, 65), TextStrokeTransparency = 0.3, Text = "TARGET"}, knifeMarker)

local CachedKnifePoint = nil
local function CanUseBombTool(name)
    local n = tostring(name):lower()
    if n:find("gold") ~= nil and n:find("bomb") ~= nil then
        return State.GoldBombJump
    end
    if n:find("bomb") ~= nil or n:find("trap") ~= nil then
        return State.BombJump
    end
    return false
end

local lastBombBoost = 0
local hookedTools = setmetatable({}, {__mode = "k"})

local function HookBombTool(tool)
    if not tool or not tool:IsA("Tool") or hookedTools[tool] then return end
    hookedTools[tool] = true

    tool.Activated:Connect(function()
        if tick() - lastBombBoost < 0.45 then return end
        if not CanUseBombTool(tool.Name) then return end

        local c = LP.Character
        local hrp = c and c:FindFirstChild("HumanoidRootPart")
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then return end

        local st = hum:GetState()
        if st ~= Enum.HumanoidStateType.Freefall and st ~= Enum.HumanoidStateType.Jumping then return end

        lastBombBoost = tick()
        hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
        local vel = hrp.AssemblyLinearVelocity
        hrp.AssemblyLinearVelocity = Vector3.new(vel.X, math.max(55, 55 - vel.Y * 0.3), vel.Z)
        hum:ChangeState(Enum.HumanoidStateType.Jumping)

        task.delay(0.15, function()
            if hum and hum.Parent then
                hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, true)
            end
        end)
    end)
end

local function WatchCharacter(char)
    if not char then return end
    for _, item in ipairs(char:GetChildren()) do HookBombTool(item) end
    char.ChildAdded:Connect(HookBombTool)
end

if LP.Character then WatchCharacter(LP.Character) end
LP.CharacterAdded:Connect(WatchCharacter)

local HttpService = game:GetService("HttpService")
local cfgFolder = "ZelenkaMMV_Configs"
local cfgFile = cfgFolder .. "/configs_v2.json"

local CfgData = {
    selected = 1,
    autoLoadId = nil,
    list = {}
}

local function CaptureCurrentUI()
    local snap = {}
    for k, ctrl in pairs(UIControls) do
        snap[k] = ctrl.get()
    end
    return snap
end

local function ApplySnapshotToUI(snap)
    if type(snap) ~= "table" then return end
    task.spawn(function()
        for k, val in pairs(snap) do
            local ctrl = UIControls[k]
            if ctrl and ctrl.set and ctrl.get() ~= val then
                pcall(function() ctrl.set(val) end)
                task.wait()
            end
        end
    end)
end

local function SaveCfgDisk()
    if writefile then
        pcall(function()
            if makefolder and isfolder and not isfolder(cfgFolder) then makefolder(cfgFolder) end
            writefile(cfgFile, HttpService:JSONEncode(CfgData))
        end)
    end
end

local function LoadCfgDisk()
    if readfile and isfile and isfile(cfgFile) then
        local ok, raw = pcall(function() return readfile(cfgFile) end)
        if ok and raw then
            local ok2, parsed = pcall(function() return HttpService:JSONDecode(raw) end)
            if ok2 and type(parsed) == "table" and type(parsed.list) == "table" then
                CfgData = parsed
            end
        end
    end
    if #CfgData.list == 0 then
        table.insert(CfgData.list, {name = "1", data = CaptureCurrentUI()})
        CfgData.selected = 1
        SaveCfgDisk()
    end
    CfgData.selected = math.clamp(tonumber(CfgData.selected) or 1, 1, #CfgData.list)
end

LoadCfgDisk()

Section(pConfigs, "Config Manager")

local countLbl = Make("TextLabel", {Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Text = "Total Configs: " .. #CfgData.list, TextColor3 = Theme.Bright, Font = Enum.Font.ArialBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left}, pConfigs)

local screenBox = Make("Frame", {Size = UDim2.new(1, 0, 0, 118), BackgroundColor3 = Color3.fromRGB(12, 15, 13), BackgroundTransparency = 0.1}, pConfigs)
Make("UICorner", {CornerRadius = UDim.new(0, 8)}, screenBox)
local screenStroke = Make("UIStroke", {Color = Theme.Stroke, Thickness = 1.2, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, screenBox)

local scrollList = Make("ScrollingFrame", {Size = UDim2.new(1, -10, 1, -10), Position = UDim2.new(0, 5, 0, 5), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Main, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y}, screenBox)
local listLayout = Make("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, scrollList)

local renameBox = Make("TextBox", {Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = Color3.fromRGB(16, 19, 17), BackgroundTransparency = 0.15, PlaceholderText = "Enter new config name here...", PlaceholderColor3 = Color3.fromRGB(105, 115, 110), Text = "", TextColor3 = Color3.fromRGB(240, 245, 240), Font = Enum.Font.ArialBold, TextSize = 11, ClearTextOnFocus = false}, pConfigs)
Make("UICorner", {CornerRadius = UDim.new(0, 8)}, renameBox)
Make("UIStroke", {Color = Color3.fromRGB(55, 62, 58), Thickness = 1, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, renameBox)

local RefreshConfigList
RefreshConfigList = function()
    for _, ch in ipairs(scrollList:GetChildren()) do
        if ch:IsA("TextButton") then ch:Destroy() end
    end
    countLbl.Text = "Total Configs: " .. #CfgData.list .. (CfgData.autoLoadId and (" | Auto-Load: #" .. CfgData.autoLoadId) or "")
    for i, item in ipairs(CfgData.list) do
        local isSel = (i == CfgData.selected)
        local isAuto = (i == CfgData.autoLoadId)
        local row = Make("TextButton", {
            Size = UDim2.new(1, -4, 0, 28),
            BackgroundColor3 = isSel and Theme.Main or Color3.fromRGB(20, 24, 22),
            BackgroundTransparency = isSel and 0.65 or 0.25,
            Text = "",
            AutoButtonColor = false
        }, scrollList)
        Make("UICorner", {CornerRadius = UDim.new(0, 6)}, row)
        local rSt = Make("UIStroke", {
            Color = isSel and Theme.Bright or Color3.fromRGB(48, 54, 50),
            Thickness = isSel and 1.5 or 1,
            Transparency = isSel and 0 or 0.45,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        }, row)
        Make("TextLabel", {
            Size = UDim2.new(1, -16, 1, 0),
            Position = UDim2.new(0, 8, 0, 0),
            BackgroundTransparency = 1,
            Text = (isSel and "▶ " or "   ") .. item.name .. (isAuto and "  [AUTO]" or ""),
            TextColor3 = isSel and Color3.new(1, 1, 1) or Color3.fromRGB(205, 215, 210),
            Font = isSel and Enum.Font.ArialBold or Enum.Font.Arial,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left
        }, row)
        row.MouseButton1Click:Connect(function()
            CfgData.selected = i
            renameBox.Text = item.name
            RefreshConfigList()
        end)
    end
end

OnTheme(function()
    countLbl.TextColor3 = Theme.Bright
    screenStroke.Color = Theme.Stroke
    scrollList.ScrollBarImageColor3 = Theme.Main
    RefreshConfigList()
end)

RefreshConfigList()

BtnRow(pConfigs, "Apply Config", "Load selected config & update all UI switches", "Apply", function()
    local item = CfgData.list[CfgData.selected]
    if item then
        ApplySnapshotToUI(item.data)
        SaveCfgDisk()
    end
end)

BtnRow(pConfigs, "Save to Selected", "Overwrite selected config with current settings", "Save", function()
    local item = CfgData.list[CfgData.selected]
    if item then
        item.data = CaptureCurrentUI()
        SaveCfgDisk()
        RefreshConfigList()
    end
end)

BtnRow(pConfigs, "Create New Config", "Add new config numbered in order", "Create", function()
    local nextNum = tostring(#CfgData.list + 1)
    table.insert(CfgData.list, {name = nextNum, data = CaptureCurrentUI()})
    CfgData.selected = #CfgData.list
    renameBox.Text = nextNum
    SaveCfgDisk()
    RefreshConfigList()
end)

BtnRow(pConfigs, "Rename Config", "Apply name typed in the box above", "Rename", function()
    local item = CfgData.list[CfgData.selected]
    local newName = renameBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
    if item and newName ~= "" then
        item.name = newName
        SaveCfgDisk()
        RefreshConfigList()
    end
end)

BtnRow(pConfigs, "Delete Config", "Remove selected config from list", "Delete", function()
    if #CfgData.list <= 1 then return end
    if CfgData.autoLoadId == CfgData.selected then
        CfgData.autoLoadId = nil
    elseif CfgData.autoLoadId and CfgData.autoLoadId > CfgData.selected then
        CfgData.autoLoadId = CfgData.autoLoadId - 1
    end
    table.remove(CfgData.list, CfgData.selected)
    CfgData.selected = math.clamp(CfgData.selected, 1, #CfgData.list)
    SaveCfgDisk()
    RefreshConfigList()
end)

Toggle(pConfigs, "Auto-Load", "Automatically apply selected config on script start", (CfgData.autoLoadId == CfgData.selected), function(v)
    if v then
        CfgData.autoLoadId = CfgData.selected
    else
        CfgData.autoLoadId = nil
    end
    SaveCfgDisk()
    RefreshConfigList()
end)

if CfgData.autoLoadId and CfgData.list[CfgData.autoLoadId] then
    CfgData.selected = CfgData.autoLoadId
    task.defer(function()
        ApplySnapshotToUI(CfgData.list[CfgData.autoLoadId].data)
        RefreshConfigList()
    end)
end

task.spawn(function()
    while gui and gui.Parent do
        local c = LP.Character
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        local hasKnife = c and (c:FindFirstChild("Knife") or c:FindFirstChild("Blade"))
        if (State.KnifeOn or State.KnifeAuto) and hum and hum.Health > 0 and hasKnife then
            local ok, pt, cand = pcall(ComputeKnifeTarget)
            if ok and pt and cand then
                CachedKnifePoint = pt
                if State.KnifeShow and cand.char and cand.char:FindFirstChild("HumanoidRootPart") then
                    knifeMarker.Adornee = cand.char.HumanoidRootPart
                    knifeMarker.Enabled = true
                    kmLabel.Text = "TARGET [" .. math.floor(cand.dist) .. "m]"
                else
                    knifeMarker.Enabled = false
                end
                if State.KnifeAuto and cand.dist <= State.KnifeAutoRange and (tick() - LastKnifeThrow) >= 1.55 then
                    ThrowKnife()
                end
            else
                CachedKnifePoint = nil
                knifeMarker.Enabled = false
            end
        else
            CachedKnifePoint = nil
            knifeMarker.Enabled = false
        end
        task.wait(0.08)
    end
end)

pcall(function()
    local services = RS:FindFirstChild("ClientServices")
    local mod = services and services:FindFirstChild("WeaponService")
    local weapons = mod and require(mod)
    if weapons and weapons.GetMouseTargetCFrame and weapons.GetTargetPosition then
        local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end
        local oldMouse, oldTarget = weapons.GetMouseTargetCFrame, weapons.GetTargetPosition
        weapons.GetMouseTargetCFrame = wrap(function(self, ...)
            if State.KnifeOn and CachedKnifePoint then
                return CFrame.new(CachedKnifePoint)
            end
            return oldMouse(self, ...)
        end)
        weapons.GetTargetPosition = wrap(function(self, ...)
            if State.KnifeOn and CachedKnifePoint then
                return CFrame.new(CachedKnifePoint)
            end
            return oldTarget(self, ...)
        end)
    end
end)
local hooked = {}
local function Hook(t)
    if t and t:IsA("Tool") and not hooked[t] then
        hooked[t] = true
        if t.Name == "Gun" or t.Name == "Revolver" then
            t.Activated:Connect(function()
                if State.SilentAim and gui and gui.Parent then
                    ShootMurderer(false, true)
                end
            end)
            if State.DualGun then SetupDualTool(t, "Gun") end
        elseif (t.Name == "Knife" or t.Name == "Blade") and State.DualKnife then
            SetupDualTool(t, "Knife")
        end
        t.Equipped:Connect(function()
            if State.OldEquip and gui and gui.Parent then
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local snd = Instance.new("Sound", hrp)
                    snd.SoundId, snd.Volume, snd.RollOffMaxDistance = "rbxassetid://99050406637477", 0.8, 60
                    snd:Play()
                    Debris:AddItem(snd, 3)
                end
            end
        end)
    end
end

local animConn = nil
local function Watch(c)
    if animConn then animConn:Disconnect() animConn = nil end
    if not c then return end
    for _, i in ipairs(c:GetChildren()) do Hook(i) end
    c.ChildAdded:Connect(Hook)
    task.defer(function()
        if State.DualKnife then SyncDual("Knife") end
        if State.DualGun then SyncDual("Gun") end
    end)
    local hum = c:WaitForChild("Humanoid", 5)
    local anim = hum and hum:WaitForChild("Animator", 5)
    if anim then
        animConn = anim.AnimationPlayed:Connect(function(tr)
            if State.NoReload and gui and gui.Parent then
                local pr = tr.Priority
                if pr == Enum.AnimationPriority.Action or pr == Enum.AnimationPriority.Action2 or pr == Enum.AnimationPriority.Action3 or pr == Enum.AnimationPriority.Action4 then
                    task.defer(function() if tr and tr.IsPlaying then tr:Stop(0) end end)
                end
            end
        end)
    end
end
if LP.Character then Watch(LP.Character) end
LP.CharacterAdded:Connect(Watch)
UIS.InputBegan:Connect(function(i, gp)
    if not gp and gui and gui.Parent then
        if i.KeyCode == Enum.KeyCode.G then
            GrabGun()
        elseif i.KeyCode == Enum.KeyCode.RightShift then
            if not splash or not splash.Parent then ToggleMinimize(main.Visible) end
            end
        end
    end)


local curAirSpeed = nil
Run.RenderStepped:Connect(function(dt)
    if not gui or not gui.Parent then return end
    if State.Stretch then
        local cam = workspace.CurrentCamera
        cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, State.StretchAmount, 0, 0, 0, 1)
    end
    if ShootIconObj and ShootIconObj.Parent then
        ShootIconObj.Rotation = (State.ShootSpin > 0) and ((ShootIconObj.Rotation + State.ShootSpin * dt) % 360) or 0
    end
    local c = LP.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if h and State.SpeedGlitch then
        local st = h:GetState()
        local inAir = (st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall)
        if inAir and h.MoveDirection.Magnitude > 0.05 then
            curAirSpeed = math.min((curAirSpeed or State.WalkSpeed) + (State.GlitchAccel * dt), State.GlitchMaxSpeed)
            h.WalkSpeed = curAirSpeed
        else
            curAirSpeed = nil
            h.WalkSpeed = State.WalkSpeed
        end
    else
        curAirSpeed = nil
    end
end)

Run.Heartbeat:Connect(function()
    if not gui or not gui.Parent then return end
    fovRing.Visible = State.FOVVisible
    if State.FOVVisible then fovRing.Size = UDim2.new(0, State.FOVSize * 2, 0, State.FOVSize * 2) end
    local c = LP.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if State.AntiFling and hrp then
        if hrp.AssemblyLinearVelocity.Magnitude > 140 then hrp.AssemblyLinearVelocity = Vector3.zero end
        if hrp.AssemblyAngularVelocity.Magnitude > 80 then hrp.AssemblyAngularVelocity = Vector3.zero end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then
                local thrp = p.Character:FindFirstChild("HumanoidRootPart")
                if thrp and thrp.AssemblyAngularVelocity.Magnitude > 50 then
                    for _, part in ipairs(p.Character:GetDescendants()) do
                        if part:IsA("BasePart") then part.CanCollide = false end
                    end
                end
            end
        end
    end
    if State.AutoShootMurd and c and (c:FindFirstChild("Gun") or c:FindFirstChild("Revolver")) then
        if not _G._zLastAutoGun or tick() - _G._zLastAutoGun > 0.35 then
            _G._zLastAutoGun = tick()
            ShootMurderer(false, true, true)
        end
    end
end)

local hadGunDrop, hadMurderer = false, false
task.spawn(function()
    while gui and gui.Parent do
        if State.AutoPing then local ok, ps = pcall(function() return LP:GetNetworkPing() end) if ok and type(ps) == "number" then setPred((ps * 1000) / 42) end end
        local gd = workspace:FindFirstChild("GunDrop", true)
        if gd and not hadGunDrop then hadGunDrop = true Notify("ZelenkaMMV", "Gun dropped on the map!") elseif not gd then hadGunDrop = false end
        if State.AutoGrab and gd then GrabGun() end
        local m = FindRole("Murderer")
        if m then hadMurderer = true elseif hadMurderer then hadMurderer = false Notify("ZelenkaMMV", "смехуятина 67") end
        task.wait(0.35)
    end
end)

task.spawn(function()
    while gui and gui.Parent do
        task.wait(900)
        if gui and gui.Parent then Notify("ZelenkaMMV", "Enjoying the script? Like it!") end
    end
end)

task.spawn(function()
    while gui and gui.Parent do
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then
                local h, hl = p.Character:FindFirstChildOfClass("Humanoid"), p.Character:FindFirstChild("CleanHL")
                if h and h.Health > 0 then
                    local role = GetRole(p)
                    local show = (role == "Murderer" and State.EspMurd) or ((role == "Sheriff" or role == "Hero") and State.EspSheriff) or (role == "Innocent" and State.EspInno)
                    if show then
                        local col = Cols[role] or Cols.Innocent
                        if not hl then hl = Make("Highlight", {Name = "CleanHL", DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, FillTransparency = 0.55}, p.Character) end
                        hl.FillColor, hl.OutlineColor = col, col
                    elseif hl then hl:Destroy() end
                elseif hl then hl:Destroy() end
            end
        end
        local gd = workspace:FindFirstChild("GunDrop", true)
        if gd then
            local ghl = gd:FindFirstChild("CleanGunHL")
            if State.EspGun then
                if not ghl then Make("Highlight", {Name = "CleanGunHL", FillColor = Color3.fromRGB(255, 215, 0), DepthMode = Enum.HighlightDepthMode.AlwaysOnTop}, gd) end
            elseif ghl then ghl:Destroy() end
        end
        task.wait(0.25)
    end
    ClearESP()
end)
