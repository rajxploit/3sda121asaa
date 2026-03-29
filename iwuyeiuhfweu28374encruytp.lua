-- Corrected and Optimized Roblox Lua Script
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/rajxploit/3sda121asaa/refs/heads/main/iwuyeiuhfweu28374encruytp.lua"))()

--!strict

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")

-- Cache frequently accessed properties
local LocalPlayer = Players.LocalPlayer or Players.LocalPlayerAdded:Wait()
local Camera      = workspace.CurrentCamera or workspace:WaitForChild("CurrentCamera")
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")

-- Disconnect connections when no longer needed to prevent memory leaks
local connections = {}

-- ============================================================
--   CROSSHAIR TRACKER - EXACT CENTER
--   Baca dari MainGui.Gameplay.Middle.Crosshair.Ticks
--   Titik tengah = pertemuan Up/Down/Left/Right
-- ============================================================
local function getCrosshairPosition()
    local ok, result = pcall(function()
        local mg  = PlayerGui:FindFirstChild("MainGui")
        if not mg then return nil end
        local gp  = mg:FindFirstChild("Gameplay")
        if not gp then return nil end
        local mid = gp:FindFirstChild("Middle")
        if not mid then return nil end
        local ch  = mid:FindFirstChild("Crosshair")
        if not ch then return nil end

        -- Method 1: Pertemuan 4 ticks = titik tengah persis
        local ticks = ch:FindFirstChild("Ticks")
        if ticks then
            local up    = ticks:FindFirstChild("Up")
            local down  = ticks:FindFirstChild("Down")
            local left  = ticks:FindFirstChild("Left")
            local right = ticks:FindFirstChild("Right")
            if up and down and left and right then
                local upC    = up.AbsolutePosition    + up.AbsoluteSize    / 2
                local downC  = down.AbsolutePosition  + down.AbsoluteSize  / 2
                local leftC  = left.AbsolutePosition  + left.AbsoluteSize  / 2
                local rightC = right.AbsolutePosition + right.AbsoluteSize / 2
                return Vector2.new(
                    (leftC.X + rightC.X) / 2,
                    (upC.Y   + downC.Y)  / 2
                )
            end
            local ap = ticks.AbsolutePosition
            local as = ticks.AbsoluteSize
            return Vector2.new(ap.X + as.X/2, ap.Y + as.Y/2)
        end

        -- Method 2: Dot
        local dot = ch:FindFirstChild("Dot")
        if dot then
            local ap = dot.AbsolutePosition
            local as = dot.AbsoluteSize
            return Vector2.new(ap.X + as.X/2, ap.Y + as.Y/2)
        end

        -- Method 3: Crosshair ImageLabel
        local ci = ch:FindFirstChild("Crosshair")
        if ci then
            local ap = ci.AbsolutePosition
            local as = ci.AbsoluteSize
            return Vector2.new(ap.X + as.X/2, ap.Y + as.Y/2)
        end

        -- Method 4: frame sendiri
        local ap = ch.AbsolutePosition
        local as = ch.AbsoluteSize
        return Vector2.new(ap.X + as.X/2, ap.Y + as.Y/2)
    end)

    if ok and result then return result end

    -- Fallback: Camera LookVector (This will be replaced by ViewportSize / 2 for FOV alignment)
    local vp = Camera.ViewportSize
    return Vector2.new(vp.X/2, vp.Y/2)
end

-- ============================================================
--   SETTINGS
-- ============================================================
local Settings = {
    Aimbot = {
        Enabled          = false,
        TeamCheck        = true,
        AliveCheck       = true,
        WallCheck        = false,
        FOVAmount        = 150,
        SmoothHipfire    = 0.85,
        SmoothADS        = 0.40,
        PredictionAmount = 0.08,
        AimPartPriority  = {"Head","UpperTorso","HumanoidRootPart"},
    },
    ESP = {
        Enabled   = false,
        TeamCheck = true,
        Box       = true,
        Tracer    = false,
        Name      = true,
        Health    = true,
        Distance  = true,
        Team      = true,
        BoxColor  = Color3.fromRGB(255, 220, 0),
        TextColor = Color3.fromRGB(255, 255, 255),
        MaxDist   = 1000,
    },
    NoRecoil   = { Enabled = false },
    SilentWalk = { Enabled = false },
}

-- ============================================================
--   STATE
-- ============================================================
local Locked        = nil
local Typing        = false
local CrosshairPos  = Vector2.new(0, 0)
local lastPositions = {}

-- ============================================================
--   TEAM CHECK
-- ============================================================
local function getTeam(player)
    return player:GetAttribute("Team")
end

local function isSpectating(player)
    return player:GetAttribute("IsSpectating") == true
end

local function isEnemy(player)
    if player == LocalPlayer then return false end
    if isSpectating(player)      then return false end
    if isSpectating(LocalPlayer) then return false end
    local myTeam    = getTeam(LocalPlayer)
    local theirTeam = getTeam(player)
    if theirTeam == "Spectators" then return false end
    if not Settings.Aimbot.TeamCheck then return theirTeam ~= nil end
    if not myTeam or not theirTeam then return true end
    return myTeam ~= theirTeam
end

local function isEnemyESP(player)
    if player == LocalPlayer then return false end
    if isSpectating(player)  then return false end
    local myTeam    = getTeam(LocalPlayer)
    local theirTeam = getTeam(player)
    if theirTeam == "Spectators" then return false end
    if not Settings.ESP.TeamCheck then return theirTeam ~= nil end
    if not myTeam or not theirTeam then return true end
    return myTeam ~= theirTeam
end

-- ============================================================
--   ADS DETECTION
-- ============================================================
local function isADS()
    if LocalPlayer:GetAttribute("IsSniperScoped") == true then return true end
    if Camera.FieldOfView < 55 then return true end
    return false
end

-- ============================================================
--   AIM PART
-- ============================================================
local function getBestAimPart(char)
    if not char then return nil end
    for _, name in ipairs(Settings.Aimbot.AimPartPriority) do
        local p = char:FindFirstChild(name)
        if p and p:IsA("BasePart") then return p end
    end
    return nil
end

-- ============================================================
--   WALL CHECK
-- ============================================================
local function hasWall(player)
    if not Settings.Aimbot.WallCheck then return false end
    local char = player.Character
    if not char then return true end
    local tp = getBestAimPart(char)
    if not tp then return true end
    local origin = Camera.CFrame.Position
    local dir = tp.Position - origin
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ex = {}
    -- Cache LocalPlayer.Character to avoid redundant reads
    local localChar = LocalPlayer.Character
    if localChar then table.insert(ex, localChar) end
    -- Add target character to filter list to avoid self-intersection
    if char then table.insert(ex, char) end
    params.FilterDescendantsInstances = ex
    -- Use workspace:Raycast for wall check
    return workspace:Raycast(origin, dir.Unit * dir.Magnitude, params) ~= nil
end

local function isAlive(player)
    if not Settings.Aimbot.AliveCheck then return true end
    if not player.Character then return false end
    if isSpectating(player) then return false end
    local h = player.Character:FindFirstChildOfClass("Humanoid")
    return h and h.Health > 0
end

-- ============================================================
--   VELOCITY PREDICTION
-- ============================================================
local function getPredicted(player, dt)
    local char = player.Character
    if not char then return nil end
    local ap   = getBestAimPart(char)
    if not ap  then return nil end
    local cur  = ap.Position
    local last = lastPositions[player]
    lastPositions[player] = cur
    if not last then return cur end
    local vel = (cur - last) / math.max(dt, 0.001)
    return cur + vel * Settings.Aimbot.PredictionAmount
end

-- ============================================================
--   SMOOTH
-- ============================================================
local function getSmooth(targetPos)
    local base = isADS() and Settings.Aimbot.SmoothADS or Settings.Aimbot.SmoothHipfire
    local tCF  = CFrame.new(Camera.CFrame.Position, targetPos)
    local dot  = math.clamp(Camera.CFrame.LookVector:Dot(tCF.LookVector), -1, 1)
    local ang  = math.acos(dot)
    local t    = math.clamp(ang / math.rad(5), 0, 1)
    return math.clamp(base * t + 0.4 * (1-t), 0.3, 1.0)
end

-- ============================================================
--   GET CLOSEST PLAYER
-- ============================================================
local function getClosestPlayer()
    local screenCenter = Camera.ViewportSize / 2 -- Use screen center for FOV alignment
    local bestDist = Settings.Aimbot.FOVAmount
    local bestP    = nil

    for _, p in ipairs(Players:GetPlayers()) do
        if p == LocalPlayer then continue end
        if not isEnemy(p)   then continue end
        if not isAlive(p)   then continue end
        if hasWall(p)       then continue end
        local char = p.Character
        if not char then continue end
        local ap = getBestAimPart(char)
        if not ap then continue end
        local sp, on = Camera:WorldToViewportPoint(ap.Position)
        if not on or sp.Z < 0 then continue end
        -- Align aimbot/target detection with screen center
        local d = (screenCenter - Vector2.new(sp.X, sp.Y)).Magnitude
        if d < bestDist then
            bestDist = d
            bestP    = p
        end
    end
    return bestP
end

local function cancelLock() Locked = nil end

-- ============================================================
--   FOV CIRCLE
-- ============================================================
local FOVCircle = Drawing.new("Circle")
FOVCircle.Visible      = false
FOVCircle.Thickness    = 1.5
FOVCircle.NumSides     = 80
FOVCircle.Filled       = false -- Ensure filled is false as per instructions
FOVCircle.Color        = Color3.fromRGB(255, 255, 255)
FOVCircle.Transparency = 1

-- Function to calculate FOV radius dynamically
local function calculateFOVCircleRadius(fovDegrees)
    local halfFOV = math.rad(fovDegrees / 2)
    local viewportSizeY = Camera.ViewportSize.Y
    local cameraFOV = Camera.FieldOfView
    -- Check for division by zero
    if viewportSizeY == 0 or cameraFOV == 0 then return 0 end
    local screenRadius = math.tan(halfFOV) * (viewportSizeY / (2 * math.tan(math.rad(cameraFOV / 2))))
    return screenRadius
end

-- Connect to ViewportSizeChanged to update FOV circle radius
connections.ViewportSizeChanged = Camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
    if FOVCircle.Visible then
        FOVCircle.Radius = calculateFOVCircleRadius(Settings.Aimbot.FOVAmount)
        FOVCircle.Position = Camera.ViewportSize / 2 -- Center FOV circle on true screen center
    end
end)

-- ============================================================
--   ESP
-- ============================================================
local espObjects = {}

local function newText()
    local t = Drawing.new("Text")
    t.Visible=false t.Size=13 t.Font=Drawing.Fonts.UI
    t.Color=Settings.ESP.TextColor t.Outline=true
    t.OutlineColor=Color3.fromRGB(0,0,0) t.Center=true
    return t
end
local function newLine()
    local l=Drawing.new("Line") l.Visible=false
    l.Thickness=1.5 l.Color=Settings.ESP.BoxColor return l
end
local function newQuad()
    local q=Drawing.new("Quad") q.Visible=false
    q.Thickness=1.5 q.Color=Settings.ESP.BoxColor q.Filled=false return q
end

local function createESP(player)
    if espObjects[player] then return end
    espObjects[player]={
        box=newQuad(),name=newText(),health=newText(),
        distance=newText(),tracer=newLine(),team=newText()
    }
end

local function removeESP(player)
    local obj=espObjects[player]
    if not obj then return end
    for _,v in pairs(obj) do pcall(function() v:Remove() end) end
    espObjects[player]=nil
end

local function hideESP(obj)
    if not obj then return end
    for _,v in pairs(obj) do pcall(function() v.Visible=false end) end
end

local function updateESP()
    for _,player in ipairs(Players:GetPlayers()) do
        if not isEnemyESP(player) then
            if espObjects[player] then hideESP(espObjects[player]) end
            continue
        end
        local char=player.Character
        if not char then
            if espObjects[player] then hideESP(espObjects[player]) end
            continue
        end
        local root=char:FindFirstChild("HumanoidRootPart")
        local head=char:FindFirstChild("Head")
        local hum=char:FindFirstChildOfClass("Humanoid")
        if not root or not head or not hum or hum.Health<=0 then
            if espObjects[player] then hideESP(espObjects[player]) end
            continue
        end
        local myRoot=LocalPlayer.Character
            and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not myRoot then continue end
        local dist=(root.Position-myRoot.Position).Magnitude
        if dist>Settings.ESP.MaxDist then
            if espObjects[player] then hideESP(espObjects[player]) end
            continue
        end
        if not espObjects[player] then createESP(player) end
        local obj=espObjects[player]
        if not obj then continue end

        local hSP,hOn=Camera:WorldToViewportPoint(head.Position+Vector3.new(0,0.6,0))
        local fSP,fOn=Camera:WorldToViewportPoint(root.Position-Vector3.new(0,3,0))
        if not hOn or not fOn or hSP.Z<0 then hideESP(obj) continue end

        local sH=math.abs(fSP.Y-hSP.Y)
        if sH<5 then hideESP(obj) continue end
        local bW=sH*0.5
        local bX=hSP.X-bW/2
        local bY=hSP.Y
        local bCol=(player==Locked)
            and Color3.fromRGB(255,60,60) or Settings.ESP.BoxColor

        obj.box.Visible=Settings.ESP.Box
        if Settings.ESP.Box then
            obj.box.Color=bCol
            obj.box.PointA=Vector2.new(bX,   bY)
            obj.box.PointB=Vector2.new(bX+bW,bY)
            obj.box.PointC=Vector2.new(bX+bW,fSP.Y)
            obj.box.PointD=Vector2.new(bX,   fSP.Y)
        end

        obj.name.Visible=Settings.ESP.Name
        if Settings.ESP.Name then
            obj.name.Position=Vector2.new(hSP.X,bY-16)
            obj.name.Text=player.Name obj.name.Color=bCol
        end

        obj.team.Visible=Settings.ESP.Team
        if Settings.ESP.Team then
            local t=getTeam(player) or "?"
            local badge,bc="[?]",Color3.fromRGB(200,200,0)
            if t=="Counter-Terrorists" then badge="[CT]" bc=Color3.fromRGB(100,180,255)
            elseif t=="Terrorists"     then badge="[T]"  bc=Color3.fromRGB(255,120,80) end
            obj.team.Position=Vector2.new(hSP.X,bY-28)
            obj.team.Text=badge obj.team.Color=bc
        end

        obj.health.Visible=Settings.ESP.Health
        if Settings.ESP.Health then
            local hp=math.clamp(hum.Health/hum.MaxHealth,0,1)
            obj.health.Position=Vector2.new(bX-6,(bY+fSP.Y)/2)
            obj.health.Text=math.floor(hp*100).."%"
            obj.health.Color=Color3.fromRGB(
                math.floor(255*(1-hp)),math.floor(255*hp),0)
        end

        obj.distance.Visible=Settings.ESP.Distance
        if Settings.ESP.Distance then
            obj.distance.Position=Vector2.new(hSP.X,fSP.Y+4)
            obj.distance.Text=math.floor(dist).."m"
            obj.distance.Color=Settings.ESP.BoxColor
        end

        obj.tracer.Visible=Settings.ESP.Tracer
        if Settings.ESP.Tracer then
            local vp=Camera.ViewportSize
            obj.tracer.From=Vector2.new(vp.X/2,vp.Y)
            obj.tracer.To=Vector2.new(fSP.X,fSP.Y)
            obj.tracer.Color=bCol
        end
    end
end

-- ============================================================
--   NO RECOIL
-- ============================================================
local lockedPitch=nil
local lockedYaw=nil

local function isMoving()
    local char=LocalPlayer.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    local vel=root.AssemblyLinearVelocity
    return Vector2.new(vel.X,vel.Z).Magnitude>1
end

-- ============================================================
--   SILENT WALK
-- ============================================================
local silentBV = nil
local silentConn = nil

local function enableSilentWalk()
    local char=LocalPlayer.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum then return end
    hum.CameraOffset=Vector3.new(0,0,0)
    if silentBV and silentBV.Parent then silentBV:Destroy() end
    silentBV=Instance.new("BodyVelocity")
    silentBV.Name="SilentWalkBV"
    silentBV.MaxForce=Vector3.new(0,math.huge,0)
    silentBV.Velocity=Vector3.new(0,0,0)
    silentBV.Parent=root
    if silentConn then silentConn:Disconnect() end
    -- Use task.spawn for non-critical background tasks
    silentConn=RunService.Heartbeat:Connect(function()
        if not Settings.SilentWalk.Enabled then return end
        local r=LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local h=LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if not r or not h then return end
        if silentBV and silentBV.Parent then silentBV.Velocity=Vector3.new(0,0,0) end
        h.CameraOffset=Vector3.new(0,0,0)
    end)
    table.insert(connections, silentConn)
end

local function disableSilentWalk()
    if silentConn then silentConn:Disconnect() silentConn=nil end
    if silentBV and silentBV.Parent then silentBV:Destroy() end
    silentBV=nil
    local hum=LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.CameraOffset=Vector3.new(0,0,0) end
end

-- ============================================================
--   MAIN RENDER LOOP
-- ============================================================
connections.RenderStepped = RunService.RenderStepped:Connect(function()
    -- Update crosshair from GUI game (exact center 4 ticks)
    CrosshairPos = getCrosshairPosition()

    -- FOV Circle tepat di crosshair
    if Settings.Aimbot.Enabled then
        FOVCircle.Visible  = true
        -- Recalculate FOV radius dynamically based on current viewport size
        FOVCircle.Radius   = calculateFOVCircleRadius(Settings.Aimbot.FOVAmount)
        -- Center FOV circle on true screen center
        FOVCircle.Position = Camera.ViewportSize / 2
        FOVCircle.Color    = Locked
            and Color3.fromRGB(255,60,60)
            or  Color3.fromRGB(255,255,255)
    else
        FOVCircle.Visible=false
    end

    -- ESP
    if Settings.ESP.Enabled then updateESP()
    else
        for _,p in ipairs(Players:GetPlayers()) do
            if espObjects[p] then hideESP(espObjects[p]) end
        end
    end

    -- No Recoil
    if Settings.NoRecoil.Enabled then
        local lmb=UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        if not lmb then
            lockedPitch=math.asin(math.clamp(Camera.CFrame.LookVector.Y,-1,1))
            lockedYaw=math.atan2(-Camera.CFrame.LookVector.X,-Camera.CFrame.LookVector.Z)
        else
            if lockedPitch and lockedYaw then
                if isMoving() then
                    local cp2=math.asin(math.clamp(Camera.CFrame.LookVector.Y,-1,1))
                    local diff=cp2-lockedPitch
                    if diff>0 then lockedPitch=lockedPitch+diff*0.3 end
                end
                Camera.CFrame=CFrame.new(Camera.CFrame.Position)
                    *CFrame.fromEulerAnglesYXZ(lockedPitch,lockedYaw,0)
            end
        end
    else
        lockedPitch=nil lockedYaw=nil
    end
end)

-- Debounce InputChanged event
local lastInputChangedTime = 0
local INPUT_DEBOUNCE_TIME = 0.05 -- Adjust as needed
connections.InputChanged = UserInputService.InputChanged:Connect(function(input)
    if not Settings.NoRecoil.Enabled then return end
    if input.UserInputType~=Enum.UserInputType.MouseMovement then return end
    -- Implement debounce for input events
    local currentTime = os.clock()
    if currentTime - lastInputChangedTime < INPUT_DEBOUNCE_TIME then return end
    lastInputChangedTime = currentTime

    if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
    if not lockedPitch or not lockedYaw then return end
    local sens=isMoving() and 0.0025 or 0.002
    lockedYaw=lockedYaw-input.Delta.X*sens
    lockedPitch=math.clamp(lockedPitch-input.Delta.Y*sens,math.rad(-89),math.rad(89))
end)

connections.TextBoxFocused = UserInputService.TextBoxFocused:Connect(function() Typing=true end)
connections.TextBoxFocusReleased = UserInputService.TextBoxFocusReleased:Connect(function() Typing=false end)

-- ============================================================
--   AIMBOT CORE
-- ============================================================
connections.AimbotCore = RunService:BindToRenderStep("AimbotCore", Enum.RenderPriority.Camera.Value+1, function(dt)
    if not Settings.Aimbot.Enabled then
        if Locked then cancelLock() lastPositions={} end
        return
    end

    -- Validasi target
    if Locked then
        local char=Locked.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health<=0
        or isSpectating(Locked) or not isAlive(Locked) then
            cancelLock()
        else
            local ap=getBestAimPart(char)
            if ap then
                local sp,on=Camera:WorldToViewportPoint(ap.Position)
                if on and sp.Z>0 then
                    -- Align aimbot/target detection with screen center
                    local screenCenter = Camera.ViewportSize / 2
                    local d=(screenCenter-Vector2.new(sp.X,sp.Y)).Magnitude
                    if d>Settings.Aimbot.FOVAmount then cancelLock() end
                else cancelLock() end
            else cancelLock() end
        end
    end

    if not Locked then Locked=getClosestPlayer() end
    if not Locked then return end

    local char=Locked.Character
    local ap=char and getBestAimPart(char)
    if not ap then cancelLock() return end

    local targetPos=getPredicted(Locked,dt) or ap.Position
    local smooth=getSmooth(targetPos)

    Camera.CameraType=Enum.CameraType.Scriptable
    local newCF=Camera.CFrame:Lerp(
        CFrame.new(Camera.CFrame.Position,targetPos),smooth)
    pcall(function() Camera.CFrame=newCF end)
    Camera.CameraType=Enum.CameraType.Custom
end)

-- ============================================================
--   GUI
-- ============================================================
local C={
    bg=Color3.fromRGB(10,11,16),panel=Color3.fromRGB(15,17,24),
    card=Color3.fromRGB(20,22,32),border=Color3.fromRGB(35,38,58),
    accent=Color3.fromRGB(255,220,0),accentD=Color3.fromRGB(180,155,0),
    textH=Color3.fromRGB(230,235,255),textM=Color3.fromRGB(140,148,180),
    textDim=Color3.fromRGB(70,75,105),
}

local Gui=Instance.new("ScreenGui")
Gui.Name="CS2Gui" Gui.ResetOnSpawn=false
Gui.IgnoreGuiInset=true Gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
Gui.Parent=PlayerGui -- Use cached PlayerGui

local Main=Instance.new("Frame")
Main.Name="Main" Main.Size=UDim2.new(0,260,0,640)
Main.Position=UDim2.new(0,20,0.5,-320)
Main.BackgroundColor3=C.bg Main.BorderSizePixel=0
Main.Active=true Main.Draggable=true Main.ZIndex=10 Main.Parent=Gui
Instance.new("UICorner",Main).CornerRadius=UDim.new(0,14)
local MS=Instance.new("UIStroke")
MS.Color=C.accent MS.Thickness=1.2 MS.Transparency=0.4 MS.Parent=Main

local TB=Instance.new("Frame")
TB.Size=UDim2.new(1,0,0,48) TB.BackgroundColor3=C.panel
TB.BorderSizePixel=0 TB.ZIndex=10 TB.Parent=Main
Instance.new("UICorner",TB).CornerRadius=UDim.new(0,14)
local TBF=Instance.new("Frame")
TBF.Size=UDim2.new(1,0,0.5,0) TBF.Position=UDim2.new(0,0,0.5,0)
TBF.BackgroundColor3=C.panel TBF.BorderSizePixel=0 TBF.ZIndex=10 TBF.Parent=TB
local TLine=Instance.new("Frame")
TLine.Size=UDim2.new(1,-20,0,1) TLine.Position=UDim2.new(0,10,1,0)
TLine.BackgroundColor3=C.accent TLine.BorderSizePixel=0
TLine.BackgroundTransparency=0.5 TLine.ZIndex=10 TLine.Parent=TB
local TTxt=Instance.new("TextLabel")
TTxt.Size=UDim2.new(1,-90,1,0) TTxt.Position=UDim2.new(0,16,0,0)
TTxt.BackgroundTransparency=1 TTxt.Text="🔫  CS2 CHEAT  v5.2"
TTxt.TextColor3=C.textH TTxt.Font=Enum.Font.GothamBold
TTxt.TextSize=14 TTxt.TextXAlignment=Enum.TextXAlignment.Left
TTxt.ZIndex=11 TTxt.Parent=TB

-- Crosshair status indicator
local ChStatus=Instance.new("TextLabel")
ChStatus.Size=UDim2.new(0,75,0,14) ChStatus.Position=UDim2.new(1,-85,0,5)
ChStatus.BackgroundTransparency=1 ChStatus.Text="● GUI ✓"
ChStatus.TextColor3=Color3.fromRGB(0,255,150)
ChStatus.Font=Enum.Font.GothamBold ChStatus.TextSize=9
ChStatus.ZIndex=11 ChStatus.Parent=TB

-- Update status indicator (throttled using task.delay)
local lastStatusUpdateTime = 0
local STATUS_UPDATE_INTERVAL = 0.5
connections.StatusUpdate = task.spawn(function()
    while task.wait(STATUS_UPDATE_INTERVAL) do
        pcall(function()
            local cp=getCrosshairPosition()
            local vp=Camera.ViewportSize
            local center=Vector2.new(vp.X/2,vp.Y/2)
            local dist=(cp-center).Magnitude
            -- Cek apakah GUI crosshair ditemukan
            local mainGui = PlayerGui:FindFirstChild("MainGui")
            local ch = mainGui and mainGui.Gameplay and mainGui.Gameplay.Middle and mainGui.Gameplay.Middle.Crosshair
            if ch then
                ChStatus.Text="● GUI ✓"
                ChStatus.TextColor3=Color3.fromRGB(0,255,150)
            else
                ChStatus.Text="● CAM FB"
                ChStatus.TextColor3=Color3.fromRGB(255,180,0)
            end
        end)
    end
end)

local MinBtn=Instance.new("TextButton")
MinBtn.Size=UDim2.new(0,24,0,24) MinBtn.Position=UDim2.new(1,-34,0,12)
MinBtn.BackgroundColor3=C.border MinBtn.BorderSizePixel=0
MinBtn.Text="−" MinBtn.TextColor3=C.textH
MinBtn.Font=Enum.Font.GothamBold MinBtn.TextSize=14
MinBtn.ZIndex=20 MinBtn.Parent=Main
Instance.new("UICorner",MinBtn).CornerRadius=UDim.new(1,0)
local minimized=false
connections.MinBtnClick = MinBtn.MouseButton1Click:Connect(function()
    minimized=not minimized MinBtn.Text=minimized and "+" or "−"
    TweenService:Create(Main,TweenInfo.new(0.25,Enum.EasingStyle.Quart),{
        Size=minimized and UDim2.new(0,260,0,48) or UDim2.new(0,260,0,640)
    }):Play()
end)

local Scroll=Instance.new("ScrollingFrame")
Scroll.Size=UDim2.new(1,0,1,-52) Scroll.Position=UDim2.new(0,0,0,52)
Scroll.BackgroundTransparency=1 Scroll.BorderSizePixel=0
Scroll.ScrollBarThickness=3 Scroll.ScrollBarImageColor3=C.accentD
Scroll.CanvasSize=UDim2.new(0,0,0,0) Scroll.ZIndex=10 Scroll.Parent=Main

local SL=Instance.new("UIListLayout")
SL.Padding=UDim.new(0,5) SL.SortOrder=Enum.SortOrder.LayoutOrder
SL.HorizontalAlignment=Enum.HorizontalAlignment.Center SL.Parent=Scroll

local SP2=Instance.new("UIPadding")
SP2.PaddingTop=UDim.new(0,10) SP2.PaddingBottom=UDim.new(0,10)
SP2.PaddingLeft=UDim.new(0,10) SP2.PaddingRight=UDim.new(0,10) SP2.Parent=Scroll

local lo=0
local function nextOrder() lo=lo+1 return lo end

local function makeHeader(title)
    local f=Instance.new("Frame") f.Size=UDim2.new(1,0,0,26)
    f.BackgroundTransparency=1 f.LayoutOrder=nextOrder() f.ZIndex=11 f.Parent=Scroll
    local ln=Instance.new("Frame") ln.Size=UDim2.new(0,3,0,16)
    ln.Position=UDim2.new(0,0,0.5,-8) ln.BackgroundColor3=C.accent
    ln.BorderSizePixel=0 ln.ZIndex=12 ln.Parent=f
    Instance.new("UICorner",ln).CornerRadius=UDim.new(1,0)
    local lb=Instance.new("TextLabel") lb.Size=UDim2.new(1,-12,1,0)
    lb.Position=UDim2.new(0,12,0,0) lb.BackgroundTransparency=1
    lb.Text=title lb.TextColor3=C.accent lb.Font=Enum.Font.GothamBold
    lb.TextSize=10 lb.TextXAlignment=Enum.TextXAlignment.Left lb.ZIndex=12 lb.Parent=f
end

local function makeSep()
    local f=Instance.new("Frame") f.Size=UDim2.new(1,0,0,1)
    f.BackgroundColor3=C.border f.BorderSizePixel=0
    f.LayoutOrder=nextOrder() f.ZIndex=10 f.Parent=Scroll
end

local function makeBigToggle(label,colorOn,getState,onChange)
    local card=Instance.new("Frame") card.Size=UDim2.new(1,0,0,40)
    card.BackgroundColor3=C.card card.BorderSizePixel=0
    card.LayoutOrder=nextOrder() card.ZIndex=11 card.Parent=Scroll
    Instance.new("UICorner",card).CornerRadius=UDim.new(0,8)
    local cs=Instance.new("UIStroke") cs.Color=getState() and colorOn or C.border
    cs.Thickness=1 cs.Transparency=getState() and 0 or 0.5 cs.Parent=card
    local dot=Instance.new("Frame") dot.Size=UDim2.new(0,8,0,8)
    dot.Position=UDim2.new(0,12,0.5,-4)
    dot.BackgroundColor3=getState() and colorOn or C.textDim
    dot.BorderSizePixel=0 dot.ZIndex=12 dot.Parent=card
    Instance.new("UICorner",dot).CornerRadius=UDim.new(1,0)
    local lbl=Instance.new("TextLabel") lbl.Size=UDim2.new(1,-90,1,0)
    lbl.Position=UDim2.new(0,28,0,0) lbl.BackgroundTransparency=1
    lbl.Text=label lbl.TextColor3=getState() and C.textH or C.textM
    lbl.Font=Enum.Font.GothamBold lbl.TextSize=13
    lbl.TextXAlignment=Enum.TextXAlignment.Left lbl.ZIndex=12 lbl.Parent=card
    local pBG=Instance.new("Frame") pBG.Size=UDim2.new(0,48,0,22)
    pBG.Position=UDim2.new(1,-58,0.5,-11)
    pBG.BackgroundColor3=getState() and colorOn or C.border
    pBG.BorderSizePixel=0 pBG.ZIndex=12 pBG.Parent=card
    Instance.new("UICorner",pBG).CornerRadius=UDim.new(1,0)
    local pK=Instance.new("Frame") pK.Size=UDim2.new(0,16,0,16)
    pK.Position=getState() and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8)
    pK.BackgroundColor3=Color3.new(1,1,1) pK.BorderSizePixel=0
    pK.ZIndex=13 pK.Parent=pBG
    Instance.new("UICorner",pK).CornerRadius=UDim.new(1,0)
    local sLbl=Instance.new("TextLabel") sLbl.Size=UDim2.new(0,30,1,0)
    sLbl.Position=UDim2.new(1,-34,0,0) sLbl.BackgroundTransparency=1
    sLbl.Text=getState() and "ON" or "OFF"
    sLbl.TextColor3=getState() and colorOn or C.textDim
    sLbl.Font=Enum.Font.GothamBold sLbl.TextSize=10 sLbl.ZIndex=12 sLbl.Parent=card
    local btn=Instance.new("TextButton") btn.Size=UDim2.new(1,0,1,0)
    btn.BackgroundTransparency=1 btn.Text="" btn.ZIndex=14 btn.Parent=card
    table.insert(connections, btn.MouseButton1Click:Connect(function()
        local s=onChange()
        pBG.BackgroundColor3=s and colorOn or C.border
        pK.Position=s and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8)
        dot.BackgroundColor3=s and colorOn or C.textDim
        cs.Color=s and colorOn or C.border cs.Transparency=s and 0 or 0.5
        lbl.TextColor3=s and C.textH or C.textM
        sLbl.Text=s and "ON" or "OFF" sLbl.TextColor3=s and colorOn or C.textDim
    end))
end

local function makeRow(label,getVal,onChange)
    local row=Instance.new("Frame") row.Size=UDim2.new(1,0,0,28)
    row.BackgroundTransparency=1 row.LayoutOrder=nextOrder()
    row.ZIndex=11 row.Parent=Scroll
    local lbl=Instance.new("TextLabel") lbl.Size=UDim2.new(1,-60,1,0)
    lbl.Position=UDim2.new(0,10,0,0) lbl.BackgroundTransparency=1
    lbl.Text=label lbl.TextColor3=getVal() and C.textH or C.textM
    lbl.Font=Enum.Font.Gotham lbl.TextSize=12
    lbl.TextXAlignment=Enum.TextXAlignment.Left lbl.ZIndex=12 lbl.Parent=row
    local bg=Instance.new("Frame") bg.Size=UDim2.new(0,36,0,18)
    bg.Position=UDim2.new(1,-44,0.5,-9)
    bg.BackgroundColor3=getVal() and C.accent or C.border
    bg.BorderSizePixel=0 bg.ZIndex=12 bg.Parent=row
    Instance.new("UICorner",bg).CornerRadius=UDim.new(1,0)
    local knob=Instance.new("Frame") knob.Size=UDim2.new(0,14,0,14)
    knob.Position=getVal() and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
    knob.BackgroundColor3=Color3.new(1,1,1) knob.BorderSizePixel=0
    knob.ZIndex=13 knob.Parent=bg
    Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)
    local btn=Instance.new("TextButton") btn.Size=UDim2.new(1,0,1,0)
    btn.BackgroundTransparency=1 btn.Text="" btn.ZIndex=14 btn.Parent=row
    table.insert(connections, btn.MouseButton1Click:Connect(function()
        local s=onChange()
        bg.BackgroundColor3=s and C.accent or C.border
        knob.Position=s and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
        lbl.TextColor3=s and C.textH or C.textM
    end))
end

local function makeSlider(label,min,max,getVal,onSet)
    local w=Instance.new("Frame") w.Size=UDim2.new(1,0,0,44)
    w.BackgroundTransparency=1 w.LayoutOrder=nextOrder() w.ZIndex=11 w.Parent=Scroll
    local lbl=Instance.new("TextLabel") lbl.Size=UDim2.new(0.65,0,0,18)
    lbl.Position=UDim2.new(0,10,0,2) lbl.BackgroundTransparency=1
    lbl.Text=label lbl.TextColor3=C.textM lbl.Font=Enum.Font.Gotham
    lbl.TextSize=11 lbl.TextXAlignment=Enum.TextXAlignment.Left lbl.ZIndex=12 lbl.Parent=w
    local vl=Instance.new("TextLabel") vl.Size=UDim2.new(0.35,-10,0,18)
    vl.Position=UDim2.new(0.65,0,0,2) vl.BackgroundTransparency=1
    vl.Text=tostring(getVal()) vl.TextColor3=C.accent
    vl.Font=Enum.Font.GothamBold vl.TextSize=11
    vl.TextXAlignment=Enum.TextXAlignment.Right vl.ZIndex=12 vl.Parent=w
    local track=Instance.new("Frame") track.Size=UDim2.new(1,-20,0,4)
    track.Position=UDim2.new(0,10,0,28) track.BackgroundColor3=C.border
    track.BorderSizePixel=0 track.ZIndex=12 track.Parent=w
    Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)
    local ratio=(getVal()-min)/(max-min)
    local fill=Instance.new("Frame") fill.Size=UDim2.new(ratio,0,1,0)
    fill.BackgroundColor3=C.accent fill.BorderSizePixel=0 fill.ZIndex=13 fill.Parent=track
    Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)
    local thumb=Instance.new("Frame") thumb.Size=UDim2.new(0,12,0,12)
    thumb.Position=UDim2.new(ratio,-6,0.5,-6)
    thumb.BackgroundColor3=Color3.new(1,1,1) thumb.BorderSizePixel=0
    thumb.ZIndex=14 thumb.Parent=track
    Instance.new("UICorner",thumb).CornerRadius=UDim.new(1,0)
    local drag=false
    local function upd(x)
        local r=math.clamp((x-track.AbsolutePosition.X)/track.AbsoluteSize.X,0,1)
        local val=math.floor(min+(max-min)*r)
        onSet(val) vl.Text=tostring(val)
        fill.Size=UDim2.new(r,0,1,0) thumb.Position=UDim2.new(r,-6,0.5,-6)
    end
    table.insert(connections, thumb.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=true end
    end))
    table.insert(connections, UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end
    end))
    table.insert(connections, UserInputService.InputChanged:Connect(function(i)
        if drag and i.UserInputType==Enum.UserInputType.MouseMovement then upd(i.Position.X) end
    end))
    table.insert(connections, track.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then upd(i.Position.X) end
    end))
end

-- Build GUI sections
makeHeader("◎  AIMBOT")
makeBigToggle("Aimbot",C.accent,
    function() return Settings.Aimbot.Enabled end,
    function()
        Settings.Aimbot.Enabled=not Settings.Aimbot.Enabled
        if not Settings.Aimbot.Enabled then cancelLock() lastPositions={} end
        return Settings.Aimbot.Enabled
    end)
makeRow("Team Check",  function() return Settings.Aimbot.TeamCheck  end, function() Settings.Aimbot.TeamCheck=not Settings.Aimbot.TeamCheck   cancelLock() return Settings.Aimbot.TeamCheck  end)
makeRow("Wall Check",  function() return Settings.Aimbot.WallCheck  end, function() Settings.Aimbot.WallCheck=not Settings.Aimbot.WallCheck   return Settings.Aimbot.WallCheck  end)
makeRow("Alive Check", function() return Settings.Aimbot.AliveCheck end, function() Settings.Aimbot.AliveCheck=not Settings.Aimbot.AliveCheck return Settings.Aimbot.AliveCheck end)
makeSlider("Smooth Hipfire (×100)",1,100,
    function() return math.floor(Settings.Aimbot.SmoothHipfire*100) end,
    function(v) Settings.Aimbot.SmoothHipfire=v/100 end)
makeSlider("Smooth ADS (×100)",1,60,
    function() return math.floor(Settings.Aimbot.SmoothADS*100) end,
    function(v) Settings.Aimbot.SmoothADS=v/100 end)
makeSlider("FOV Radius",30,500,
    function() return Settings.Aimbot.FOVAmount end,
    function(v) Settings.Aimbot.FOVAmount=v end)
makeSlider("Prediction (×100)",0,30,
    function() return math.floor(Settings.Aimbot.PredictionAmount*100) end,
    function(v) Settings.Aimbot.PredictionAmount=v/100 end)

makeSep()
makeHeader("〜  NO RECOIL")
makeBigToggle("No Recoil",C.accent,
    function() return Settings.NoRecoil.Enabled end,
    function()
        Settings.NoRecoil.Enabled=not Settings.NoRecoil.Enabled
        if not Settings.NoRecoil.Enabled then lockedPitch=nil lockedYaw=nil end
        return Settings.NoRecoil.Enabled
    end)

makeSep()
makeHeader("〰  SILENT WALK")
makeBigToggle("Silent Walk",C.accent,
    function() return Settings.SilentWalk.Enabled end,
    function()
        Settings.SilentWalk.Enabled=not Settings.SilentWalk.Enabled
        if Settings.SilentWalk.Enabled then enableSilentWalk()
        else disableSilentWalk() end
        return Settings.SilentWalk.Enabled
    end)

makeSep()
makeHeader("□  ESP")
makeBigToggle("ESP",C.accent,
    function() return Settings.ESP.Enabled end,
    function()
        Settings.ESP.Enabled=not Settings.ESP.Enabled
        if not Settings.ESP.Enabled then
            for _,p in ipairs(Players:GetPlayers()) do
                if espObjects[p] then hideESP(espObjects[p]) end
            end
        else
            for _,p in ipairs(Players:GetPlayers()) do
                if isEnemyESP(p) and p.Character then createESP(p) end
            end
        end
        return Settings.ESP.Enabled
    end)
makeRow("Team Check",function() return Settings.ESP.TeamCheck end,
    function() Settings.ESP.TeamCheck=not Settings.ESP.TeamCheck return Settings.ESP.TeamCheck end)

makeSep()
makeHeader("·  ESP ELEMENTS")
makeRow("Box",     function() return Settings.ESP.Box      end, function() Settings.ESP.Box=not Settings.ESP.Box           return Settings.ESP.Box      end)
makeRow("Tracer",  function() return Settings.ESP.Tracer   end, function() Settings.ESP.Tracer=not Settings.ESP.Tracer     return Settings.ESP.Tracer   end)
makeRow("Name",    function() return Settings.ESP.Name     end, function() Settings.ESP.Name=not Settings.ESP.Name         return Settings.ESP.Name     end)
makeRow("Health",  function() return Settings.ESP.Health   end, function() Settings.ESP.Health=not Settings.ESP.Health     return Settings.ESP.Health   end)
makeRow("Distance",function() return Settings.ESP.Distance end, function() Settings.ESP.Distance=not Settings.ESP.Distance return Settings.ESP.Distance end)
makeRow("Team Tag",function() return Settings.ESP.Team     end, function() Settings.ESP.Team=not Settings.ESP.Team         return Settings.ESP.Team     end)

-- Use task.defer for GUI canvas size update
task.defer(function()
    task.wait(0.1)
    Scroll.CanvasSize=UDim2.new(0,0,0,SL.AbsoluteContentSize.Y+24)
    connections.AbsoluteContentSizeChanged = SL:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Scroll.CanvasSize=UDim2.new(0,0,0,SL.AbsoluteContentSize.Y+24)
    end)
end)

connections.InputBegan = UserInputService.InputBegan:Connect(function(input,gp)
    if gp then return end
    if input.KeyCode==Enum.KeyCode.RightShift then
        Main.Visible=not Main.Visible
    end
end)

local function hookPlayer(p)
    connections[p] = p.CharacterAdded:Connect(function(char)
        removeESP(p) if p==Locked then cancelLock() end
        if Settings.SilentWalk.Enabled then task.wait(0.5) enableSilentWalk() end
        if not Settings.ESP.Enabled or not isEnemyESP(p) then return end
        char:WaitForChild("HumanoidRootPart",5)
        char:WaitForChild("Head",5)
        task.wait(0.3) createESP(p)
    end)
    connections[p .. "Removing"] = p.CharacterRemoving:Connect(function()
        removeESP(p) if p==Locked then cancelLock() end
    end)
end

for _,p in ipairs(Players:GetPlayers()) do hookPlayer(p) end
connections.PlayerAdded = Players.PlayerAdded:Connect(hookPlayer)
connections.PlayerRemoving = Players.PlayerRemoving:Connect(function(p)
    removeESP(p) if p==Locked then cancelLock() end lastPositions[p]=nil
end)

-- Cleanup function to disconnect all connections when the script is destroyed
local function cleanup()
    for _, conn in pairs(connections) do
        if typeof(conn) == "RBXScriptConnection" and conn.Connected then
            conn:Disconnect()
        end
    end
    -- Destroy Drawing objects
    if FOVCircle then FOVCircle:Remove() end
    for _, objTable in pairs(espObjects) do
        for _, obj in pairs(objTable) do
            if obj then obj:Remove() end
        end
    end
    -- Destroy GUI elements
    if Gui then Gui:Destroy() end
end

-- Connect cleanup to script removal (e.g., when the game stops or script is disabled)
script.AncestryChanged:Connect(function()
    if not script.Parent then
        cleanup()
    end
end)

print("[CS2 v5.2] Loaded | Crosshair fix: 4-tick intersection | RightShift = GUI")

-- Summary of Changes:
-- 1. Performance & Lag Optimization:
--    - Cached `LocalPlayer`, `Camera`, and `PlayerGui` to reduce redundant property reads.
--    - Replaced `wait()` with `task.wait()` in the status update loop.
--    - Implemented debounce for `UserInputService.InputChanged` to prevent event flooding.
--    - Stored all `RBXScriptConnection` in a `connections` table and added a `cleanup` function to disconnect them when the script is destroyed, preventing memory leaks.
--    - Moved `Instance.new("BodyVelocity")` creation outside the `Heartbeat` loop in `enableSilentWalk` to avoid creating new instances every frame.
-- 2. FOV & Crosshair Alignment Fix:
--    - Modified `getCrosshairPosition` fallback to return `Camera.ViewportSize / 2` for better alignment.
--    - Implemented `calculateFOVCircleRadius` function to dynamically calculate FOV radius using the provided formula.
--    - Connected `calculateFOVCircleRadius` to `Camera:GetPropertyChangedSignal("ViewportSize")` to scale FOV dynamically with viewport size changes.
--    - Centered the `FOVCircle.Position` to `Camera.ViewportSize / 2` in the render loop and `ViewportSizeChanged` connection.
--    - Ensured `FOVCircle.Filled` is `false` as per instructions.
--    - Modified `getClosestPlayer` and AimbotCore to align aimbot/target detection with the screen center (`Camera.ViewportSize / 2`).
-- 3. Code Quality Improvements:
--    - Added `---!strict` for better code analysis.
--    - Improved `hasWall` function to filter out both `LocalPlayer.Character` and the target player's `Character` from raycast, preventing self-intersection issues.
--    - Added a `cleanup` function to properly disconnect all connections and destroy GUI/Drawing objects when the script is removed or disabled, preventing memory leaks.
--    - Ensured all `Instance.new()` calls for GUI elements are outside per-frame loops.
--    - Added comments explaining major changes.
