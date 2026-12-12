-- RIVALS_GUI_FULL_v4.lua
--[[==========================================================================
 RIVALS GUI — FULL BUILD v4 (UPGRADED)
 Everything from v3 + TP Behind Shoot + Auto-TP + Chain Kill + Micro-TP
  + Anti-Void + Shift-Boost Fly + better Silent Aim + session kill counter
==========================================================================]]

--==========================================================================
-- BOOT
--==========================================================================
local waited = 0
while not game:IsLoaded() and waited < 10 do
 task.wait(0.25)
 waited += 0.25
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
waited = 0
while not LocalPlayer and waited < 10 do
 task.wait(0.25)
  waited += 0.25
end
if not LocalPlayer then
 warn("[Rivals] FATAL: no LocalPlayer — join a match first")
  return
end

print("[Rivals] Boot OK —", LocalPlayer.Name)

--==========================================================================
-- DRAWING CHECK
--==========================================================================
local DRAWING_OK = false
do
  local ok, testObj = pcall(function()
  return Drawing.new("Square")
  end)
 if ok and testObj then
 DRAWING_OK = true
  pcall(function() testObj:Remove() end)
 end
end
print("[Rivals] Drawing API:", DRAWING_OK and "OK" or "MISSING — use Chams instead")

local function newDrawing(class, props)
 if not DRAWING_OK then return nil end
 local ok, obj = pcall(function()
 local d = Drawing.new(class)
 for k, v in pairs(props) do
 d[k] = v
 end
 return d
  end)
  if ok then return obj end
 return nil
end

local function safeRemove(d)
 if d then pcall(function() d:Remove() end) end
end

local HAS_MOUSE_FUNCS = (type(mouse1press) == "function" and type(mouse1release) == "function")

--==========================================================================
-- STATE
--==========================================================================
local State = {
 -- Aimbot
 AimbotEnabled = false,
 AlwaysAim = false,
 StickyAiming = false,
 AimPart = "Head",
  Priority = "Closest to Mouse",
  Smoothness = 0.25,
 FOV = 150,
 Prediction = 0,
 VisibilityCheck = false,
 ShowFOVCircle = true,
 FOVColor = Color3.fromRGB(255, 255, 255),

  -- Silent Aim
 SilentAim = false,
 SilentFOVOnly = true,
  LogRemotes = false,

  -- Triggerbot
 Triggerbot = false,
  TriggerDelay = 0.05,

 -- TP Behind + Shoot [NEW]
 TPDistance = 3,
 TPShots = 5,
 TPShotInterval = 0.08,
 TPLockCam = true,
 TPAutoLoop = false,
  TPAutoDelay = 0.6,
 TPChainKill = false,
 TPMicroTP = false,
 TPMicroSteps = 5,
 TPMicroStepDelay = 0.02,
  TPSpeedBoost = true,
  TPSpeedBoostAmount = 60,
 TPSpeedBoostDuration = 0.4,
 TPKillCount = 0,

   -- Visuals
 ESPEnabled = true,
  BoxESP = true,
 NameESP = true,
 HealthESP = true,
 DistanceESP = true,
 Tracers = false,
 Chams = false,
 TeamCheck = true,
 MaxEspDistance = 1000,

 -- Hitboxes
 HitboxExpander = false,
 HitboxSize = 8,

  -- Movement
 SpeedEnabled = false,
 SpeedMode = "WalkSpeed",
 WalkSpeed = 32,
 JumpPower = 50,
 Fly = false,
 FlySpeed = 80,
 FlyBoostMultiplier = 2, -- [NEW] shift = 2x speed
 Noclip = false,

 -- Anti-Block
 AutoUnblock = false,
 WallRemovalRadius = 120, -- [NEW] slider

 -- Anti-Void [NEW]
 AntiVoid = false,
  AntiVoidHeight = -150,
 LastSafePosition = nil,

  -- Misc
 Fullbright = false,
  InfJump = false,
}

--==========================================================================
-- CONNECTION TRACKING
--==========================================================================
local Connections = {}
local function track(conn)
 table.insert(Connections, conn)
  return conn
end

--==========================================================================
-- METATABLE PREREQS
--==========================================================================
local HOOK_CAPABLE = false
local mt, oldNamecall
do
 local okM, m = pcall(function() return getrawmetatable(game) end)
 if okM and m and type(newcclosure) == "function" then
  local roOk = true
 if type(setreadonly) == "function" then
  roOk = pcall(function() setreadonly(m, false) end)
 end
 if roOk then
 mt = m
  oldNamecall = m.__namecall
 HOOK_CAPABLE = true
 end
 end
end
print("[Rivals] Hook capable:", HOOK_CAPABLE)

--==========================================================================
-- INPUT — sticky aim (tap to latch, tap again to release)
--==========================================================================
local StickyKeyCode = Enum.KeyCode.E

track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
 if gameProcessed then return end
 if input.KeyCode == StickyKeyCode then
 State.StickyAiming = not State.StickyAiming
 end
end))

--==========================================================================
-- TARGET LOGIC
--==========================================================================
local function isValidEnemy(plr)
 if plr == LocalPlayer then return false end
 if State.TeamCheck and plr.Team ~= nil and plr.Team == LocalPlayer.Team then
 return false
  end
 local char = plr.Character
 if not char then return false end
 local hum = char:FindFirstChildOfClass("Humanoid")
 local hrp = char:FindFirstChild("HumanoidRootPart")
 if not hum or not hrp then return false end
  if hum.Health <= 0 then return false end
 if hum.PlatformStand then return false end
 if char:FindFirstChildOfClass("ForceField") then return false end
 return true
end

local randomPartRoll = "Head"
local randomRollClock = 0

local function getTargetPart(plr)
 local char = plr.Character
 if not char then return nil end
 if State.AimPart == "Random" then
 if os.clock() - randomRollClock > 0.35 then
 randomRollClock = os.clock()
  randomPartRoll = (math.random() > 0.5) and "Head" or "HumanoidRootPart"
 end
 return char:FindFirstChild(randomPartRoll) or char:FindFirstChild("HumanoidRootPart")
 end
 return char:FindFirstChild(State.AimPart) or char:FindFirstChild("HumanoidRootPart")
end

local function hasLineOfSight(part)
 local cam = Workspace.CurrentCamera
 if not cam then return false end
 local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  local exclude = {}
 if LocalPlayer.Character then table.insert(exclude, LocalPlayer.Character) end
 if part.Parent then table.insert(exclude, part.Parent) end
 params.FilterDescendantsInstances = exclude
 local result = Workspace:Raycast(cam.CFrame.Position, part.Position - cam.CFrame.Position, params)
 return result == nil or result.Instance:IsDescendantOf(part.Parent)
end

local function getMouseScreenPos(cam)
 local ok, mousePos = pcall(function()
 return UserInputService:GetMouseLocation()
 end)
 if ok then return mousePos end
 local vp = cam.ViewportSize
 return Vector2.new(vp.X / 2, vp.Y / 2)
end

local function findBestTarget(useFOVLimit)
 local cam = Workspace.CurrentCamera
 if not cam then return nil end
 local bestPart, bestScore = nil, math.huge
 local mousePos = getMouseScreenPos(cam)

 for _, plr in ipairs(Players:GetPlayers()) do
 if isValidEnemy(plr) then
  local part = getTargetPart(plr)
  if part then
    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
  if onScreen then
   local screenDist = (Vector2.new(sp.X, sp.Y) - Vector2.new(mousePos.X, mousePos.Y)).Magnitude
   if not useFOVLimit or screenDist <= State.FOV then
   local score
  if State.Priority == "Lowest Health" then
    local hum = plr.Character:FindFirstChildOfClass("Humanoid")
  score = hum and hum.Health or math.huge
  elseif State.Priority == "Closest Distance" then
    score = (part.Position - cam.CFrame.Position).Magnitude
  else
  score = screenDist
 end
 if score < bestScore then
    if not State.VisibilityCheck or hasLineOfSight(part) then
  bestScore = score
  bestPart = part
 end
  end
 end
  end
 end
 end
 end
 return bestPart
end

-- [NEW] find closest enemy by 3D distance (ignores FOV — used for TP chain)
local function findClosestEnemy3D()
 local cam = Workspace.CurrentCamera
 local myChar = LocalPlayer.Character
 local myHRP = myChar and myChar:FindFirstChild("HumanoidRootPart")
  if not myHRP then return nil end

 local bestPart, bestDist = nil, math.huge
 for _, plr in ipairs(Players:GetPlayers()) do
  if isValidEnemy(plr) then
  local char = plr.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if hrp then
    local d = (hrp.Position - myHRP.Position).Magnitude
 if d < bestDist then
 bestDist = d
 bestPart = hrp
 end
  end
 end
 end
 return bestPart
end

--==========================================================================
-- FOV CIRCLE
--==========================================================================
local fovCircle = newDrawing("Circle", {
 Thickness = 1,
  NumSides = 64,
 Radius = State.FOV,
 Filled = false,
 Color = State.FOVColor,
  Transparency = 0.6,
 Visible = false,
})

--==========================================================================
-- AIMBOT LOOP
--==========================================================================
track(RunService.RenderStepped:Connect(function(dt)
 local cam = Workspace.CurrentCamera
 if not cam then return end

  if fovCircle then
 local mousePos = getMouseScreenPos(cam)
 fovCircle.Position = mousePos
  fovCircle.Radius = State.FOV
  fovCircle.Color = State.FOVColor
  fovCircle.Visible = State.ShowFOVCircle and State.AimbotEnabled
 end

 local engaged = State.AimbotEnabled and (State.AlwaysAim or State.StickyAiming)
 if engaged then
  local part = findBestTarget(true)
 if part then
   local aimPos = part.Position
 if State.Prediction > 0 then
 aimPos = aimPos + part.AssemblyLinearVelocity * State.Prediction
 end
    local alpha = 1 - math.exp(-dt * 3 / math.max(State.Smoothness, 0.01))
  alpha = math.clamp(alpha, 0, 1)
  local goal = CFrame.new(cam.CFrame.Position, aimPos)
  cam.CFrame = cam.CFrame:Lerp(goal, alpha)
 end
 end
end))

--==========================================================================
-- TRIGGERBOT
--==========================================================================
local triggerCooldown = 0

local function isCrosshairOnEnemy()
 local cam = Workspace.CurrentCamera
 if not cam then return false end
 local mousePos = getMouseScreenPos(cam)
 local ray = cam:ViewportPointToRay(mousePos.X, mousePos.Y)

 local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  local exclude = {}
 if LocalPlayer.Character then table.insert(exclude, LocalPlayer.Character) end
 params.FilterDescendantsInstances = exclude

 local result = Workspace:Raycast(ray.Origin, ray.Direction * 2048, params)
 if not result then return false end

 local model = result.Instance
  while model and not model:FindFirstChildOfClass("Humanoid") do
  model = model.Parent
 end
 if not model then return false end

 local plr = Players:GetPlayerFromCharacter(model)
  return plr ~= nil and isValidEnemy(plr)
end

track(RunService.RenderStepped:Connect(function(dt)
  triggerCooldown -= dt
 if not State.Trigger

---
*Output hit the maximum length after auto-continue. Say **"continue"** to keep going.*

