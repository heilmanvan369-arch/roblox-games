--[[
	MinionClient  (LocalScript)
	WHERE: StarterPlayer > StarterPlayerScripts

	Everything that happens on the player's own screen:
	  * the status bar, hearts and pop-up messages
	  * MOMENTUM: keep running in one direction and you speed up
	  * KICK with F (or the KICK button on phones). Faster = harder kick
	  * shooting the Couch Blaster (click / tap)
	  * big falls make you faceplant
	  * the minions' silly waddle
	You don't need to edit this. The numbers live in ReplicatedStorage > MinionDials.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("MinionAction")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")
local dials = ReplicatedStorage:WaitForChild("MinionDials")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local minionsFolder = workspace:WaitForChild("Minions")

local splatFx, startKickAnim, kickHitFx -- defined further down
local function D(name, fallback)
	local value = dials:GetAttribute(name)
	if value == nil then
		return fallback
	end
	return value
end

------------------------------------------------------------------
-- Screen UI
------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "MinionUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function label(props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.3
	l.TextScaled = true
	for k, v in props do
		l[k] = v
	end
	l.Parent = gui
	return l
end

local statusLabel = label({ Size = UDim2.new(0.6, 0, 0, 36), Position = UDim2.new(0.2, 0, 0, 8) })
local toast = label({ Size = UDim2.new(0.5, 0, 0, 54), Position = UDim2.new(0.25, 0, 0.3, 0), TextTransparency = 1, TextStrokeTransparency = 1, TextColor3 = Color3.fromRGB(255, 230, 120) })
local hearts = label({ Size = UDim2.new(0, 220, 0, 34), Position = UDim2.new(0, 12, 1, -100), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 90, 120) })

local barBack = Instance.new("Frame")
barBack.Size = UDim2.new(0, 220, 0, 14)
barBack.Position = UDim2.new(0, 12, 1, -56)
barBack.BackgroundColor3 = Color3.fromRGB(30, 20, 45)
barBack.BorderSizePixel = 0
barBack.Parent = gui
Instance.new("UICorner", barBack).CornerRadius = UDim.new(1, 0)
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.fromRGB(160, 90, 255)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)
label({ Size = UDim2.new(0, 220, 0, 18), Position = UDim2.new(0, 12, 1, -38), Text = "MOMENTUM  (F = kick)", TextXAlignment = Enum.TextXAlignment.Left })

local function updateStatus()
	statusLabel.Text = gameState:GetAttribute("Status") or ""
end
gameState:GetAttributeChangedSignal("Status"):Connect(updateStatus)
updateStatus()

local toastToken = 0
local function showToast(text)
	toastToken += 1
	local mine = toastToken
	toast.Text = text
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.3
	toast.Size = UDim2.new(0.6, 0, 0, 70)
	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.new(0.5, 0, 0, 54) }):Play()
	task.delay(1.6, function()
		if mine == toastToken then
			TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end
notifyRemote.OnClientEvent:Connect(showToast)

------------------------------------------------------------------
-- Momentum, falls, hearts
------------------------------------------------------------------

local momentum = 0
local stance = "Stand" -- "Stand", "Crouch" or "Prone"
local STANCE_SPEED = { Crouch = 9, Prone = 4 }
local lastDirection = Vector3.zero
local fallStart
local fallStartY

local function onCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	momentum = 0
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Seated or new == Enum.HumanoidStateType.Physics then
			fallStart = nil -- sat down (a cart) or ragdolled mid-air: that fall doesn't count
		elseif new == Enum.HumanoidStateType.Freefall then
			fallStart = os.clock()
			fallStartY = character:FindFirstChild("HumanoidRootPart") and character.HumanoidRootPart.Position.Y
		elseif new == Enum.HumanoidStateType.Landed and fallStart then
			local airTime = os.clock() - fallStart
			fallStart = nil
			if airTime > D("FallRagdollTime", 0.8) and (fallStartY == nil or (fallStartY - (character:FindFirstChild("HumanoidRootPart") and character.HumanoidRootPart.Position.Y or fallStartY)) > 8) then
				actionRemote:FireServer("Fell", airTime)
			end
		end
	end)
	local function updateHearts()
		local perHit = D("HitDamage", 25)
		local count = math.max(0, math.ceil(humanoid.Health / perHit))
		hearts.Text = string.rep("♥ ", count)
	end
	humanoid.HealthChanged:Connect(updateHearts)
	updateHearts()
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

RunService.Heartbeat:Connect(function(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local top = D("SprintSpeed", 30)
	if character:GetAttribute("Ragdolled") then
		momentum = 0
	else
		local move = humanoid.MoveDirection
		if move.Magnitude > 0.1 then
			if move:Dot(lastDirection) > 0.7 then
				momentum = math.min(momentum + D("SprintBuild", 8) * dt, top - 16)
			else
				momentum *= 0.5 -- sharp turns cost momentum
			end
			lastDirection = move.Unit
		else
			momentum = math.max(momentum - 30 * dt, 0)
		end
		if stance ~= "Stand" then
			momentum = 0
		end
		local limp = 1 - D("LimpPerLeg", 0.18) * (character:GetAttribute("BrokenLegs") or 0)
		-- the viewing room before a shift: everyone runs fast (WarDials)
		local roomSpeed = character:GetAttribute("ViewRoom") and ReplicatedStorage.WarDials:GetAttribute("ViewRoomWalkSpeed")
		-- lugging a stolen supply crate slows you right down (StorageMover / WarDials CrateStealSlow)
		local crateSlow = character:GetAttribute("CrateSlow") or 1
		humanoid.WalkSpeed = roomSpeed or (STANCE_SPEED[stance] or (16 + momentum)) * math.max(limp, 0.35) * crateSlow
	end
	barFill.Size = UDim2.fromScale(math.clamp(momentum / math.max(top - 16, 1), 0, 1), 1)
end)

------------------------------------------------------------------
-- Kick
------------------------------------------------------------------

local lastKickPress = 0
local function doKick(_, state)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	actionRemote:FireServer("Kick", workspace.CurrentCamera.CFrame.LookVector) -- the server kicks where you're looking
	if player.Character and not player.Character:GetAttribute("Ragdolled") and os.clock() - lastKickPress > 0.5 then
		lastKickPress = os.clock()
		startKickAnim(player.Character, D("KickBase", 20) + momentum * D("KickMomentum", 2))
		-- step into the kick
		local kicker = player.Character
		local hum = kicker:FindFirstChildOfClass("Humanoid")
		local kickRoot = kicker:FindFirstChild("HumanoidRootPart")
		local aim = workspace.CurrentCamera.CFrame.LookVector
		local flat = Vector3.new(aim.X, 0, aim.Z)
		if kickRoot and hum and not hum.SeatPart and not kicker:GetAttribute("Downed") and flat.Magnitude > 0.1 then
			kickRoot.AssemblyLinearVelocity += flat.Unit * 14
		end
	end
	-- also shove any loose furniture right in front of us (if our computer is moving it)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character }
		local result = workspace:Raycast(root.Position, root.CFrame.LookVector * 4, params)
		if result and not result.Instance.Anchored then
			local power = D("KickBase", 20) + (16 + momentum) * D("KickMomentum", 2)
			pcall(result.Instance.ApplyImpulse, result.Instance, root.CFrame.LookVector * power * result.Instance.AssemblyMass * 0.6)
		end
	end
	return Enum.ContextActionResult.Sink
end
ContextActionService:BindAction("MinionKick", doKick, true, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
ContextActionService:SetTitle("MinionKick", "KICK")
ContextActionService:SetPosition("MinionKick", UDim2.new(1, -170, 1, -150))

------------------------------------------------------------------
-- Shooting
------------------------------------------------------------------

local hookedTools = setmetatable({}, { __mode = "k" })

-- every gun's numbers (with its attachments on) come from ReplicatedStorage > Weapons
local Weapons = require(ReplicatedStorage:WaitForChild("Weapons"))
local function gunStats(tool)
	local atts = {}
	for _, slot in Weapons.SlotOrder do
		local a = tool:GetAttribute("Att_" .. slot)
		if a then
			atts[slot] = a
		end
	end
	return Weapons.Stats(tool:GetAttribute("WeaponId") or "CouchBlaster", atts)
end
local ads = { want = false, t = 0 } -- aiming down the sights: right mouse, in first person

local function aimPoint()
	local camera = workspace.CurrentCamera
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("Debris") }
	local result = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	local point = result and result.Position or ray.Origin + ray.Direction * 400
	-- broken arms make your aim shaky
	local brokenArms = player.Character and player.Character:GetAttribute("BrokenArms") or 0
	if brokenArms > 0 then
		local shake = (point - ray.Origin).Magnitude * 0.03 * brokenArms
		point += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shake
	end
	return point
end

local MELEE_COOLDOWN = { Bat = 1.0, Chair = 0.9 }
local lastSwing = 0
local playAnimLater -- set once the animation player exists (further down)

local function hookTool(tool)
	if not tool:IsA("Tool") or hookedTools[tool] then
		return
	end
	local melee = tool:GetAttribute("Melee")
	if melee then
		hookedTools[tool] = true
		tool.Activated:Connect(function()
			local character = player.Character
			if not character or character:GetAttribute("Ragdolled") or os.clock() - lastSwing < (MELEE_COOLDOWN[melee] or 0.6) then
				return
			end
			lastSwing = os.clock()
			actionRemote:FireServer("Swing", workspace.CurrentCamera.CFrame.LookVector)
			if playAnimLater then
				playAnimLater(character, melee)
			end
		end)
		return
	end
	if not tool:GetAttribute("MinionGun") then
		return
	end
	hookedTools[tool] = true
	local held, lastFire = false, 0
	local function fireOnce()
		local s = gunStats(tool)
		if not s or tool.Parent ~= player.Character then
			return
		end
		local now = os.clock()
		if now - lastFire < 60 / s.RPM then
			return
		end
		lastFire = now
		actionRemote:FireServer("Shoot", aimPoint(), ads.t > 0.5)
	end
	tool.Activated:Connect(function()
		held = true
		local s = gunStats(tool)
		local mode = tool:GetAttribute("Mode") or "Semi"
		if mode == "Auto" and s then
			task.spawn(function()
				while held and tool.Parent == player.Character and not tool:GetAttribute("Reloading") and (tool:GetAttribute("Ammo") or 0) > 0 do
					fireOnce()
					task.wait(60 / s.RPM)
				end
				if held and (tool:GetAttribute("Ammo") or 0) <= 0 then
					lastFire = 0
					fireOnce() -- (empty: the server clicks and starts the reload)
				end
			end)
		elseif mode == "Burst" and s then
			task.spawn(function()
				for _ = 1, 3 do
					lastFire = 0
					fireOnce()
					task.wait(60 / s.RPM)
				end
			end)
		else
			fireOnce()
		end
	end)
	tool.Deactivated:Connect(function()
		held = false
	end)
end

local function watchContainer(container)
	for _, child in container:GetChildren() do
		hookTool(child)
	end
	container.ChildAdded:Connect(hookTool)
end
player.CharacterAdded:Connect(watchContainer)
if player.Character then
	watchContainer(player.Character)
end
player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		watchContainer(child)
	end
end)
local backpack = player:FindFirstChildOfClass("Backpack")
if backpack then
	watchContainer(backpack)
end

------------------------------------------------------------------
-- Minion animations (drawn on each player's own screen)
-- These things are CRAZED: arms flailing like mad, elbows flapping, head
-- shaking and twitching, spine wiggling. Walk = waddle, run = lean and pump,
-- CHARGE = arms up, full panic. Broken limbs dangle and make them limp.
-- Dials: WaddleAmount (body bounce) and Craziness (arms + head energy).
------------------------------------------------------------------

local anim = setmetatable({}, { __mode = "k" }) -- per-minion state
local MOTOR_NAMES = { "Root", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow", "LeftHip", "RightHip" }

local function getState(minion)
	local state = anim[minion]
	if not state then
		state = { phase = math.random() * 10, t = math.random() * 100, charge = 0, motors = {}, pose = {}, seed = math.random() * 50 }
		for _, name in MOTOR_NAMES do
			state.motors[name] = minion:FindFirstChild(name, true)
			state.pose[name] = CFrame.new()
		end
		anim[minion] = state
	end
	return state
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- smooth "random" wobble (a few sine waves added together)
local function wobble(t, seed)
	return math.sin(t * 1.7 + seed) * 0.5 + math.sin(t * 3.1 + seed * 2) * 0.3 + math.sin(t * 7.3 + seed * 3) * 0.2
end

local function isBroken(motor)
	return motor and motor.Part1 and motor.Part1:GetAttribute("BoneBroken")
end

-- FPS saver: minions far from your camera animate less often, and very far ones not at all
local ANIM_NEAR, ANIM_FAR, ANIM_CULL = 45, 90, 160
local animFrame = 0

RunService.Stepped:Connect(function(_, frameDt)
	local silly = D("WaddleAmount", 1)
	local crazy = D("Craziness", 1.4)
	local camPos = workspace.CurrentCamera.CFrame.Position
	animFrame += 1
	for _, minion in minionsFolder:GetChildren() do
		if minion:GetAttribute("Ragdolled") then
			continue
		end
		local root = minion:FindFirstChild("HumanoidRootPart")
		if not root then
			continue
		end
		local state = getState(minion)
		local distance = (root.Position - camPos).Magnitude
		local every = distance < ANIM_NEAR and 1 or distance < ANIM_FAR and 2 or distance < ANIM_CULL and 4 or 0
		state.waited = (state.waited or 0) + frameDt
		if every == 0 or (animFrame + state.seed // 1) % every ~= 0 then
			continue
		end
		local dt = math.min(state.waited, 0.25)
		state.waited = 0
		local smooth = 1 - math.exp(-dt * 22) -- snappy blending: they move FAST
		local m = state.motors
		if not (m.Root and m.Neck and m.LeftShoulder and m.RightShoulder and m.LeftHip and m.RightHip) then
			continue
		end

		local v = root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude / math.max(minion:GetScale(), 0.1)
		local walk = math.clamp(speed / 6, 0, 1)
		local run = math.clamp((speed - 12) / 14, 0, 1)
		local airborne = math.abs(v.Y) > 12
		state.charge = lerp(state.charge, minion:GetAttribute("Charging") and 1 or 0, smooth * 0.4)
		local charge = state.charge
		local alert = minion:GetAttribute("Alert") or 0
		local energy = crazy * (0.45 + 0.35 * walk + 0.5 * charge + 0.15 * alert)

		state.phase += dt * (6 + speed * 0.6)
		state.t += dt
		local t, seed = state.t, state.seed
		local s = math.sin(state.phase)
		local c = math.cos(state.phase)
		local bounce = math.abs(s)

		local facing = root.CFrame.LookVector
		local yawRate = state.lastLook and math.asin(math.clamp(state.lastLook:Cross(facing).Y, -1, 1)) / math.max(dt, 1 / 240) or 0
		state.lastLook = facing
		local turn = math.clamp(-yawRate * 0.06, -0.35, 0.35) * walk

		local limpTilt = ((isBroken(m.LeftHip) and -1 or 0) + (isBroken(m.RightHip) and 1 or 0)) * 0.2 * walk

		-- LEGS: fast little steps, high knees when running
		local swing = lerp(0.6, 1.2, run) * walk * silly
		local lift = 0.4 * run * walk * silly
		local poses = {}
		poses.LeftHip = CFrame.new(0, math.max(0, s) * lift, 0) * CFrame.Angles(s * swing * (isBroken(m.LeftHip) and 0.3 or 1), 0, 0)
		poses.RightHip = CFrame.new(0, math.max(0, -s) * lift, 0) * CFrame.Angles(-s * swing * (isBroken(m.RightHip) and 0.3 or 1), 0, 0)
		if airborne then
			poses.LeftHip = CFrame.Angles(0.8, 0, -0.3)
			poses.RightHip = CFrame.Angles(-0.5, 0, 0.3)
		end

		-- ARMS: flailing like crazy. Faster and higher the more worked up it is.
		local reach = lerp(0.3, 1.2, walk) + 1.4 * charge -- how high the arms are held
		for _, side in { -1, 1 } do
			local name = side < 0 and "Left" or "Right"
			local shoulder, elbow = m[name .. "Shoulder"], m[name .. "Elbow"]
			local off = side < 0 and 0 or 2.1 -- arms don't move in sync
			local flapSpeed = lerp(5, 16, math.min(1, walk * 0.5 + charge + alert * 0.2))
			local pitch = reach + math.sin(t * flapSpeed + off) * 0.9 * energy - (side * s * 0.5 * walk * (1 - charge))
			local roll = side * (0.35 + 0.4 * charge + math.sin(t * flapSpeed * 1.3 + off * 1.7) * 0.55 * energy)
			local bend = 0.4 + math.abs(math.sin(t * flapSpeed * 0.9 + off)) * 1.3 * energy
			if isBroken(shoulder) then
				-- broken arm just dangles and swings
				pitch, roll, bend = math.sin(state.phase * 0.5) * 0.4 * walk, side * 0.08, 0
			end
			poses[name .. "Shoulder"] = CFrame.Angles(pitch, 0, roll)
			poses[name .. "Elbow"] = CFrame.Angles(bend, 0, 0)
			if isBroken(elbow) then
				poses[name .. "Elbow"] = CFrame.Angles(-0.6 + math.sin(t * 9) * 0.3, 0, side * 0.5) -- bent the wrong way. ew.
			end
		end

		-- SPINE: waddle side to side, lean into the run, wiggle when crazed
		local waddle = s * 0.14 * walk * (1 - run * 0.6) * silly
		local lean = -(0.1 * walk + 0.22 * run + 0.25 * charge)
		local wiggle = wobble(t * 3, seed) * 0.12 * energy
		poses.Root = CFrame.new(0, bounce * lerp(0.12, 0.4, run) * walk * silly + math.sin(t * 2.4) * 0.04, 0)
			* CFrame.Angles(lean * 0.4, c * 0.1 * run, waddle + turn + limpTilt)
		poses.Spine1 = CFrame.Angles(lean * 0.35, wiggle * 0.6, -waddle * 0.4 + wiggle)
		poses.Spine2 = CFrame.Angles(lean * 0.35 + bounce * 0.08 * run, -wiggle * 0.8, -waddle * 0.3 - wiggle * 0.7)

		-- HEAD: shaking, bobbing, snapping around. Twitches harder when hunting.
		local shake = energy * (0.5 + 0.5 * charge)
		local twitch = (math.sin(t * 23 + seed) > 0.93) and 0.35 * crazy or 0 -- sudden twitches
		poses.Neck = CFrame.Angles(
			-lean * 0.8 + math.sin(t * 7.3 + seed) * 0.3 * shake + bounce * 0.15 * run,
			math.sin(t * 11 + seed * 2) * 0.55 * shake + wobble(t, seed) * 0.3 + twitch,
			math.sin(t * 13.7 + seed * 3) * 0.35 * shake - waddle * 0.5
		)

		for name, target in poses do
			local motor = m[name]
			if motor then
				state.pose[name] = state.pose[name]:Lerp(target, smooth)
				motor.Transform = state.pose[name]
			end
		end
	end
end)

------------------------------------------------------------------
-- Smooth doors: each screen swings the door itself (no network spam)
------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Debris = game:GetService("Debris")

local DOOR_SWING = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function setupDoor(door)
	if not door:IsA("BasePart") then
		return
	end
	door:GetAttributeChangedSignal("DoorOpen"):Connect(function()
		local target = door:GetAttribute(door:GetAttribute("DoorOpen") and "OpenCF" or "ClosedCF")
		if target then
			TweenService:Create(door, DOOR_SWING, { CFrame = target }):Play()
		end
	end)
end
CollectionService:GetInstanceAddedSignal("Door"):Connect(setupDoor)
for _, door in CollectionService:GetTagged("Door") do
	setupDoor(door)
end

------------------------------------------------------------------
-- Search animations: drawers slide out, cushions lift, pillows flip...
-- A light-weight copy of the part moves while the real one hides,
-- so the furniture's physics never changes.
------------------------------------------------------------------

local searching = {} -- [spot] = ghost part
local OPEN_TIME = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_TIME = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local function openPose(spot)
	local name = spot.Name
	local cf, size = spot.CFrame, spot.Size
	if name:find("Drawer") then
		return cf * CFrame.new(0, 0, 1.4) -- slide out the front
	elseif name:find("Cushion") then
		return cf * CFrame.new(0, 1.2, 0.4) * CFrame.Angles(math.rad(-35), 0, math.rad(8))
	elseif name:find("Pillow") then
		return cf * CFrame.new(0, 1.4, 0) * CFrame.Angles(math.rad(180), 0, math.rad(20)) -- flip it over
	elseif name:find("Rug") then
		return cf * CFrame.new(0, 0, -size.Z / 2) * CFrame.Angles(math.rad(-30), 0, 0) * CFrame.new(0, 0, size.Z / 2) -- lift the corner
	elseif name:find("Cabinet") or name:find("Fridge") then
		return cf * CFrame.new(size.X / 2, 0, size.Z / 2) * CFrame.Angles(0, math.rad(70), 0) * CFrame.new(-size.X / 2, 0, -size.Z / 2) -- swing open
	elseif name:find("Book") then
		return cf * CFrame.new(0, 0.2, 0.8) * CFrame.Angles(math.rad(-20), 0, 0)
	elseif name:find("Lid") or name:find("Toy Box") or name:find("Crate") or name:find("Dumpster") then
		return cf * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(6))
	end
	return cf * CFrame.new(0, 0.5, 0) * CFrame.Angles(math.rad(10), 0, math.rad(-10)) -- give it a shake
end

local function makeGhost(spot)
	local ghost = Instance.new("Part")
	ghost.Name = "SearchGhost"
	ghost.Size = spot.Size
	ghost.CFrame = spot.CFrame
	ghost.Color = spot.Color
	ghost.Material = spot.Material
	ghost.Transparency = spot.Transparency
	ghost.Reflectance = spot.Reflectance
	if spot:IsA("Part") then
		ghost.Shape = spot.Shape
	end
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.CanTouch = false
	ghost.CastShadow = false
	ghost.Parent = workspace.CurrentCamera -- only exists on this screen
	return ghost
end

local function openSpot(spot)
	if searching[spot] or not spot.Parent then
		return
	end
	local ghost = makeGhost(spot)
	searching[spot] = ghost
	spot.LocalTransparencyModifier = 1
	TweenService:Create(ghost, OPEN_TIME, { CFrame = openPose(spot) }):Play()
end

local function closeSpot(spot)
	local ghost = searching[spot]
	if not ghost then
		return
	end
	searching[spot] = nil
	local tween = TweenService:Create(ghost, CLOSE_TIME, { CFrame = spot.Parent and spot.CFrame or ghost.CFrame })
	tween.Completed:Connect(function()
		ghost:Destroy()
		if spot.Parent then
			spot.LocalTransparencyModifier = 0
		end
	end)
	tween:Play()
end

local function lootPop(spot, kind)
	local loot = Instance.new("Part")
	loot.Anchored = true
	loot.CanCollide = false
	loot.CanQuery = false
	loot.CanTouch = false
	loot.Material = Enum.Material.SmoothPlastic
	if kind == "Gun" then
		loot.Size = Vector3.new(0.4, 0.8, 1.6)
		loot.Color = Color3.fromRGB(255, 140, 40)
	else
		loot.Size = Vector3.new(0.35, 0.8, 0.45)
		loot.Color = Color3.fromRGB(60, 60, 66)
		loot.Material = Enum.Material.Metal
	end
	local start = CFrame.new(spot.Position + Vector3.new(0, 1, 0))
	loot.CFrame = start
	loot.Parent = workspace.CurrentCamera
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 220, 120)
	glow.Range = 8
	glow.Brightness = 2
	glow.Parent = loot
	TweenService:Create(loot, TweenInfo.new(0.9, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = start * CFrame.new(0, 2.5, 0) * CFrame.Angles(0, math.pi * 2 - 0.01, 0),
		Transparency = 0.2,
	}):Play()
	Debris:AddItem(loot, 1.1)
end

-- open while you hold E, close if you let go early
ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
	if prompt.Name == "SearchPrompt" and prompt.Parent then
		openSpot(prompt.Parent)
	end
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt)
	if prompt.Name == "SearchPrompt" and prompt.Parent then
		task.delay(0.05, function()
			if prompt.Enabled then -- not searched, put it back
				closeSpot(prompt.Parent)
			end
		end)
	end
end)
-- everyone sees the search finish (and what came out)
ReplicatedStorage:WaitForChild("MinionSearch").OnClientEvent:Connect(function(spot, found)
	if not spot or not spot.Parent then
		return
	end
	openSpot(spot)
	if found == "Gun" or found == "Mag" then
		lootPop(spot, found)
	end
	task.delay(1, function()
		closeSpot(spot)
	end)
end)

------------------------------------------------------------------
-- Guns: reload key, ammo counter, and the firing effects
------------------------------------------------------------------

local ammoLabel = label({ Size = UDim2.new(0, 260, 0, 40), Position = UDim2.new(1, -272, 1, -100), TextXAlignment = Enum.TextXAlignment.Right, Text = "" })

local function equippedGun()
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if tool and tool:GetAttribute("MinionGun") then
		return tool
	end
	return nil
end

local ammoClock = 0
RunService.Heartbeat:Connect(function(dt)
	ammoClock += dt
	if ammoClock < 0.1 then
		return -- (the ammo counter only needs 10 updates a second)
	end
	ammoClock = 0
	local tool = equippedGun()
	if not tool then
		ammoLabel.Text = ""
		return
	end
	local reserve = player:GetAttribute("Reserve") or 0
	if tool:GetAttribute("Reloading") then
		ammoLabel.Text = "RELOADING..."
	else
		local spare = tool:GetAttribute("Spare") or reserve
		local mode = tool:GetAttribute("Mode")
		ammoLabel.Text = ("%d / %d"):format(tool:GetAttribute("Ammo") or 0, spare) .. (mode and mode ~= "Semi" and ("  " .. mode:upper()) or "")
	end
	ammoLabel.TextColor3 = (tool:GetAttribute("Ammo") or 0) == 0 and Color3.fromRGB(255, 90, 90) or Color3.new(1, 1, 1)
end)

ContextActionService:BindAction("MinionReload", function(_, state)
	if state == Enum.UserInputState.Begin and equippedGun() then
		actionRemote:FireServer("Reload")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
ContextActionService:SetTitle("MinionReload", "RELOAD")
ContextActionService:SetPosition("MinionReload", UDim2.new(1, -250, 1, -150))
ContextActionService:BindAction("GunFireMode", function(_, state)
	if state == Enum.UserInputState.Begin and equippedGun() then
		actionRemote:FireServer("FireMode")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.B)

-- slide kick-back (0 = forward, 1 = all the way back)
local slides = {} -- [SlideJoint] = { amount, held }
RunService.RenderStepped:Connect(function(dt)
	for joint, state in slides do
		if not joint.Parent then
			slides[joint] = nil
			continue
		end
		if not state.held then
			state.amount = math.max(0, state.amount - dt * 14)
		end
		joint.Transform = CFrame.new(0, 0, 0.35 * state.amount)
		if state.amount <= 0 and not state.held then
			slides[joint] = nil
		end
	end
end)

local function fxPart(size, color, material)
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local holes = {}
local MAX_HOLES = 40

local function addHole(part, position, normal, radius, color)
	if not part or not part.Parent or not part:IsA("BasePart") then
		return
	end
	local hole = fxPart(Vector3.new(0.04, radius * 2, radius * 2), color, Enum.Material.SmoothPlastic)
	hole.Shape = Enum.PartType.Cylinder
	hole.CFrame = CFrame.lookAt(position + normal * 0.02, position + normal * 2) * CFrame.Angles(0, math.rad(90), 0)
	if part.Anchored then
		hole.Anchored = true
	else
		hole.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = hole
		weld.Parent = hole
	end
	hole.Parent = part -- disappears when the part breaks
	table.insert(holes, hole)
	if #holes > MAX_HOLES then
		local old = table.remove(holes, 1)
		old:Destroy()
	end
	Debris:AddItem(hole, 12)
end

local function gooBurst(position, direction)
	local holder = fxPart(Vector3.new(0.2, 0.2, 0.2), Color3.new(), nil)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CFrame = CFrame.lookAt(position, position + direction)
	holder.Parent = workspace.CurrentCamera
	local goo = Instance.new("ParticleEmitter")
	goo.Color = ColorSequence.new(Color3.fromRGB(140, 255, 90))
	goo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	goo.Lifetime = NumberRange.new(0.3, 0.6)
	goo.Speed = NumberRange.new(10, 20)
	goo.SpreadAngle = Vector2.new(25, 25)
	goo.EmissionDirection = Enum.NormalId.Front
	goo.Acceleration = Vector3.new(0, -40, 0)
	goo.Rate = 0
	goo.Parent = holder
	goo:Emit(14)
	Debris:AddItem(holder, 1)
end

local rayInclude = RaycastParams.new()
rayInclude.FilterType = Enum.RaycastFilterType.Include

local function bulletHoles(hit, position, direction, normal)
	if not hit or not hit:IsA("BasePart") or not hit.Parent then
		return
	end
	local isMinion = hit:IsDescendantOf(minionsFolder)
	local entryColor = isMinion and Color3.fromRGB(40, 90, 30) or Color3.fromRGB(25, 22, 20)
	addHole(hit, position, normal or -direction, 0.16, entryColor)
	-- find where the bullet comes out the other side
	rayInclude.FilterDescendantsInstances = { hit }
	local far = position + direction * (hit.Size.Magnitude + 1)
	local exit = workspace:Raycast(far, position - far, rayInclude)
	if exit and (exit.Position - position).Magnitude > 0.05 then
		local exitColor = isMinion and Color3.fromRGB(140, 255, 90) or hit.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		addHole(hit, exit.Position, exit.Normal, 0.26, exitColor) -- exit wounds are bigger and splintered
		if isMinion then
			gooBurst(exit.Position, direction)
		end
	end
	if isMinion then
		gooBurst(position, -direction)
	end
end

local function tracerStreak(from, to)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local streak = fxPart(Vector3.new(0.07, 0.07, math.min(length, 6)), Color3.fromRGB(255, 225, 120), Enum.Material.Neon)
	streak.Anchored = true
	streak.CFrame = CFrame.lookAt(from, to)
	streak.Parent = workspace.CurrentCamera
	local travel = TweenService:Create(streak, TweenInfo.new(length / 900, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + (to - from)) })
	travel.Completed:Connect(function()
		streak:Destroy()
	end)
	travel:Play()
end

local FLASH_SIZE = { Light = 0.5, Medium = 0.8, Heavy = 1.2 }
local SHELL_SIZE = { Light = 1, Medium = 1.3, Heavy = 1.7 }
local function muzzleFlash(muzzle, size)
	size = size or 0.5
	local flash = fxPart(Vector3.new(size, size, size), Color3.fromRGB(255, 210, 90), Enum.Material.Neon)
	flash.Shape = Enum.PartType.Ball
	flash.Anchored = true
	flash.CFrame = muzzle.WorldCFrame
	flash.Parent = workspace.CurrentCamera
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 120)
	light.Range = 10
	light.Brightness = 3
	light.Parent = flash
	Debris:AddItem(flash, 0.05)
end

local liveShells = 0
local function ejectShell(port, class)
	if liveShells >= 40 then
		return -- (enough brass on the floor already)
	end
	liveShells += 1
	task.delay(3, function()
		liveShells -= 1
	end)
	local k = SHELL_SIZE[class] or 1
	local shell = fxPart(Vector3.new(0.3, 0.12, 0.12) * k, Color3.fromRGB(220, 180, 70), Enum.Material.Metal)
	shell.Shape = Enum.PartType.Cylinder
	shell.CanCollide = true
	shell.CollisionGroup = "Debris"
	shell.CFrame = port.WorldCFrame
	shell.Parent = workspace -- made on this screen only, so it never touches the network
	local right = port.WorldCFrame.RightVector
	shell.AssemblyLinearVelocity = right * (7 + math.random() * 3) + Vector3.new(0, 7 + math.random() * 3, 0)
	shell.AssemblyAngularVelocity = Vector3.new(math.random(-20, 20), math.random(-20, 20), math.random(-20, 20))
	Debris:AddItem(shell, 3)
end

local function gunSound(handle, stats, silent)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. tostring(stats.Sound)
	s.Volume = (stats.Volume or 0.7) * (silent and 0.25 or 1)
	s.PlaybackSpeed = (silent and 1.35 or 1) * (0.94 + math.random() * 0.12)
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = silent and 60 or 400
	s.Parent = handle
	s:Play()
	Debris:AddItem(s, 3)
end

local hitMarker = label({ Size = UDim2.fromOffset(40, 40), Position = UDim2.new(0.5, -20, 0.5, -20), Text = "X", Visible = false })
local hitMarkerToken = 0
local function showHitMarker(head)
	hitMarker.TextColor3 = head and Color3.fromRGB(255, 70, 70) or Color3.new(1, 1, 1)
	hitMarker.Visible = true
	hitMarkerToken += 1
	local mine = hitMarkerToken
	task.delay(0.12, function()
		if hitMarkerToken == mine then
			hitMarker.Visible = false
		end
	end)
end

-- someone else's bullet passing close by your head
local lastWhiz = 0
local function whizBy(from, to)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head or os.clock() - lastWhiz < 0.15 then
		return
	end
	local seg = to - from
	if seg.Magnitude < 1 or (head.Position - from).Magnitude < 12 then
		return
	end
	local t = math.clamp((head.Position - from):Dot(seg) / seg.Magnitude ^ 2, 0, 1)
	if (from + seg * t - head.Position).Magnitude < 4 then
		lastWhiz = os.clock()
		local s = Instance.new("Sound")
		s.SoundId = "rbxasset://sounds/swoosh.wav"
		s.PlaybackSpeed = 2 + math.random() * 0.5
		s.Volume = 0.5
		game:GetService("SoundService"):PlayLocalSound(s)
		s:Destroy()
	end
end

local function dropMag(tool, reloadTime)
	local mag = tool:FindFirstChild("Mag")
	if not mag or not mag:IsA("BasePart") then
		return
	end
	local old = fxPart(mag.Size, mag.Color, mag.Material)
	old.CanCollide = true
	old.CollisionGroup = "Debris"
	old.CFrame = mag.CFrame
	old.Parent = workspace
	old.AssemblyLinearVelocity = Vector3.new(0, -6, 0)
	Debris:AddItem(old, 4)
	mag.LocalTransparencyModifier = 1 -- empty grip until the new mag goes in
	task.delay(reloadTime * 0.6, function()
		if mag.Parent then
			mag.LocalTransparencyModifier = 0
		end
	end)
end


------------------------------------------------------------------
-- Gummy splats: a minion charging through you
------------------------------------------------------------------

local GUMMY = { Color3.fromRGB(40, 110, 40), Color3.fromRGB(28, 74, 30), Color3.fromRGB(90, 170, 60) }

splatFx = function(character, position, direction, fatal)
	if typeof(position) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	-- a burst of dark green goo flying the way the minion was running
	local holder = fxPart(Vector3.new(0.2, 0.2, 0.2), Color3.new(), nil)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CFrame = CFrame.lookAt(position, position + direction)
	holder.Parent = workspace.CurrentCamera
	local goo = Instance.new("ParticleEmitter")
	goo.Color = ColorSequence.new(GUMMY[1], GUMMY[2])
	goo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.1) })
	goo.Lifetime = NumberRange.new(0.4, 0.8)
	goo.Speed = NumberRange.new(18, 34)
	goo.SpreadAngle = Vector2.new(40, 40)
	goo.EmissionDirection = Enum.NormalId.Front
	goo.Acceleration = Vector3.new(0, -60, 0)
	goo.Rate = 0
	goo.Parent = holder
	goo:Emit(fatal and 60 or 26)
	Debris:AddItem(holder, 1.2)
	if not fatal then
		return
	end
	-- pulverized: wobbly gummy chunks in your body colours bounce everywhere
	local colors = {}
	if character then
		for _, part in character:GetChildren() do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				table.insert(colors, part.Color)
			end
		end
	end
	for i = 1, 18 do
		local size = 0.5 + math.random() * 0.8
		local chunk = fxPart(Vector3.new(size, size, size), (i % 3 == 0 or #colors == 0) and GUMMY[math.random(1, 3)] or colors[math.random(1, #colors)], Enum.Material.Glass)
		chunk.Shape = Enum.PartType.Ball
		chunk.Transparency = 0.25
		chunk.CanCollide = true
		chunk.CustomPhysicalProperties = PhysicalProperties.new(0.6, 0.6, 0.6) -- squishy and bouncy
		chunk.CFrame = CFrame.new(position + Vector3.new(math.random() - 0.5, math.random() * 2, math.random() - 0.5))
		chunk.Parent = workspace
		chunk.AssemblyLinearVelocity = direction * (20 + math.random() * 25) + Vector3.new((math.random() - 0.5) * 30, 12 + math.random() * 20, (math.random() - 0.5) * 30)
		Debris:AddItem(chunk, 3 + math.random())
	end
end

------------------------------------------------------------------
-- Body animations: the kick, the bat swing and the chair smash. Drawn on every
-- screen for every player. Each key is { time, { Joint = angle or Vector3(x, y, z) } }.
------------------------------------------------------------------

local ANIMS = {
	-- chamber the knee, snap the leg out, recover. Hard kicks lean back further.
	Kick = { length = 0.45, keys = {
		{ 0, {} },
		{ 0.09, { RightHip = 1.0, RightKnee = -1.7, LeftKnee = -0.25, Waist = 0.12, LeftShoulder = 0.5, RightShoulder = -0.3 } },
		{ 0.17, { RightHip = 1.75, RightKnee = -0.05, LeftHip = -0.2, LeftKnee = -0.35, Waist = 0.35, Root = 0.12, LeftShoulder = 1.0, RightShoulder = -0.8, Neck = -0.2 } },
		{ 0.27, { RightHip = 1.65, RightKnee = -0.15, LeftHip = -0.2, LeftKnee = -0.35, Waist = 0.3, Root = 0.1, LeftShoulder = 0.9, RightShoulder = -0.7, Neck = -0.15 } },
		{ 0.45, {} },
	} },
	-- a heavy bat: slow load-up high over the back shoulder, a big hip-led arc that the
	-- barrel drags behind (the arms lag), then it carries you round into the follow-through
	Bat = { length = 1.0, keys = {
		{ 0, {} },
		{ 0.3, { Waist = Vector3.new(0, -1.25, 0), Root = Vector3.new(0, -0.3, 0), RightShoulder = Vector3.new(1.1, 0, 0.5), LeftShoulder = Vector3.new(2.0, 0, 0.5), RightElbow = 0.9, LeftElbow = 0.6, Neck = Vector3.new(0, 0.9, 0), RightKnee = -0.3, LeftKnee = -0.25 } },
		{ 0.36, { Waist = Vector3.new(0, -0.6, 0), Root = Vector3.new(0, -0.05, 0), RightShoulder = Vector3.new(0.9, 0, 0.3), LeftShoulder = Vector3.new(1.9, 0, 0.3), RightElbow = 0.8, Neck = Vector3.new(0, 0.6, 0), LeftHip = Vector3.new(0, 0.2, 0) } },
		{ 0.44, { Waist = Vector3.new(0, 0.9, 0), Root = Vector3.new(0, 0.3, 0), RightShoulder = Vector3.new(0.1, 0, -0.1), LeftShoulder = Vector3.new(1.4, 0, -0.1), RightElbow = 0.1, Neck = Vector3.new(0, -0.5, 0), LeftHip = Vector3.new(0, 0.35, 0), RightKnee = -0.2 } },
		{ 0.6, { Waist = Vector3.new(0, 1.35, 0), Root = Vector3.new(0, 0.45, 0), RightShoulder = Vector3.new(-0.2, 0, -0.5), LeftShoulder = Vector3.new(1.0, 0, -0.5), Neck = Vector3.new(0, -1.0, 0), LeftHip = Vector3.new(0, 0.4, 0) } },
		{ 0.72, { Waist = Vector3.new(0, 1.3, 0), Root = Vector3.new(0, 0.42, 0), RightShoulder = Vector3.new(-0.15, 0, -0.45), LeftShoulder = Vector3.new(0.95, 0, -0.45), Neck = Vector3.new(0, -0.9, 0) } },
		{ 1.0, {} },
	} },
	-- heave it overhead, lean back, SLAM it down
	Chair = { length = 0.7, keys = {
		{ 0, {} },
		{ 0.2, { RightShoulder = 1.6, LeftShoulder = 2.9, RightElbow = 0.5, LeftElbow = 0.5, Waist = 0.3, Neck = -0.2 } },
		{ 0.3, { RightShoulder = -0.6, LeftShoulder = 1.2, RightElbow = 0.1, LeftElbow = 0.2, Waist = -0.55, Root = -0.15, Neck = 0.3, LeftKnee = -0.4, RightKnee = -0.4 } },
		{ 0.42, { RightShoulder = -0.5, LeftShoulder = 1.2, Waist = -0.5, Root = -0.12, Neck = 0.25, LeftKnee = -0.35, RightKnee = -0.35 } },
		{ 0.7, {} },
	} },
}
-- finds a body joint by name: Motor6D on older avatars, AnimationConstraint on newer ones
local function isJoint(j)
	return j ~= nil and (j:IsA("Motor6D") or j:IsA("AnimationConstraint"))
end
local function findJoint(character, name)
	for _, j in character:GetDescendants() do
		if j.Name == name and isJoint(j) and not j:FindFirstAncestor("RagdollJoints") then
			return j
		end
	end
	return nil
end
local jointCache = setmetatable({}, { __mode = "k" })
local function cachedJoint(character, name)
	local list = jointCache[character]
	if not list then
		list = {}
		jointCache[character] = list
	end
	local j = list[name]
	if j == nil or (j and not j:IsDescendantOf(character)) then
		j = findJoint(character, name) or false
		list[name] = j
	end
	return j or nil
end
local ANIM_JOINTS = { "Root", "Waist", "Neck", "LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow" }
local playing = setmetatable({}, { __mode = "k" }) -- [character] = { anim, start, strength }
local animApplied = setmetatable({}, { __mode = "k" })

local function playAnim(character, name, strength)
	if character and character.Parent and ANIMS[name] then
		playing[character] = { anim = ANIMS[name], start = os.clock(), strength = strength or 1 }
	end
end

playAnimLater = playAnim

startKickAnim = function(character, power)
	playAnim(character, "Kick", math.clamp((tonumber(power) or 20) / 60, 0.8, 1.35))
end

local function ease(t)
	return t * t * (3 - 2 * t)
end

------------------------------------------------------------------
-- Holding weapons (every character on your screen): the pistol at low ready in both
-- hands, up to aim when it fires (with a kick), arms busy while it reloads; the bat
-- resting on the shoulder. Swings and kicks (above) take over while they play.
------------------------------------------------------------------

local POSES = {
	Pistol = { RightShoulder = Vector3.new(0.55, 0, 0.1), RightElbow = 0.35, LeftShoulder = Vector3.new(0.75, 0, -0.55), LeftElbow = 0.6, Waist = Vector3.new(0, 0.1, 0) },
	Aim = { RightShoulder = Vector3.new(1.08, 0, 0.08), RightElbow = 0.05, LeftShoulder = Vector3.new(1.05, 0, -0.6), LeftElbow = 0.35, Waist = Vector3.new(0, 0.15, 0) },
	Reload = { RightShoulder = Vector3.new(0.95, 0, 0.3), RightElbow = 0.6, LeftShoulder = Vector3.new(0.95, 0, -0.45), LeftElbow = 0.9, Neck = Vector3.new(-0.3, 0, 0) },
	-- rifles, shotguns and the heavies: both hands on it, held across the chest
	Rifle = { RightShoulder = Vector3.new(0.75, 0, 0.15), RightElbow = 0.5, LeftShoulder = Vector3.new(1.0, 0, -0.75), LeftElbow = 0.35, Waist = Vector3.new(0, 0.1, 0) },
	-- driving with the pistol: left hand on the wheel, gun resting in the lap (the right arm
	-- swings out to point it when you fire - see poseWeapons)
	Drive = { RightShoulder = Vector3.new(0.45, 0, 0.15), RightElbow = 0.9, LeftShoulder = Vector3.new(1.0, 0, 0.35), LeftElbow = 0.7 },
	-- hand up by the right shoulder; restBat (below) lays the bat back over the shoulder like the viewmodel
	Bat = { RightShoulder = Vector3.new(0.35, 0, 0.25), RightElbow = 1.9, LeftShoulder = Vector3.new(0.9, 0, -0.5), LeftElbow = 1.0, Waist = Vector3.new(0, -0.15, 0) },
}
local POSE_JOINTS = { "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "Waist", "Neck" }
local REPLACE = { RightShoulder = true, RightElbow = true, LeftShoulder = true, LeftElbow = true } -- arms hold still; waist/neck just lean
local heldPose = setmetatable({}, { __mode = "k" }) -- [character] = { [joint] = current angles }
local poseApplied = setmetatable({}, { __mode = "k" })
local lastShotAt = setmetatable({}, { __mode = "k" })
local lastShotDir = setmetatable({}, { __mode = "k" })
local recoilKick = setmetatable({}, { __mode = "k" })
local lastPoseTime = os.clock()

local function poseFor(character, now)
	local tool = character:FindFirstChildOfClass("Tool")
	if not tool or character:GetAttribute("Ragdolled") or playing[character] then
		return nil
	end
	if tool:GetAttribute("MinionGun") then
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum and hum.SeatPart and hum.SeatPart.Name == "DriveSeat" then
			return POSES.Drive, tool
		end
		if tool:GetAttribute("Reloading") then
			return POSES.Reload, tool
		end
		local long = tool:GetAttribute("Sub") and tool:GetAttribute("Sub") ~= "Pistol"
		return (now - (lastShotAt[character] or 0) < 0.8) and POSES.Aim or (long and POSES.Rifle or POSES.Pistol), tool
	end
	if tool:GetAttribute("Melee") == "Bat" then
		return POSES.Bat, tool
	end
end

-- the bat resting on the shoulder (what everyone sees): turn it about the hand so it points
-- up and back over the right shoulder. Swings use the normal grip again.
local BAT_REST_DIR = Vector3.new(0.3, 0.82, 0.48).Unit -- (right, up, back) of the body
local gripBase = setmetatable({}, { __mode = "k" })
local function restBat(character, tool, resting)
	local hand = character:FindFirstChild("RightHand")
	local weld = hand and hand:FindFirstChild("RightGrip")
	local handle = tool and tool:FindFirstChild("Handle")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not weld or not handle or not root then
		return
	end
	if gripBase[weld] == nil then
		gripBase[weld] = weld.C1
	end
	local baseC1 = gripBase[weld]
	if not resting then
		weld.C1 = baseC1
		return
	end
	local gripCF = hand.CFrame * weld.C0
	local handleCF = gripCF * baseC1:Inverse()
	local from = handleCF.UpVector
	local to = root.CFrame:VectorToWorldSpace(Vector3.new(BAT_REST_DIR.X, BAT_REST_DIR.Y, BAT_REST_DIR.Z))
	local axis = from:Cross(to)
	local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
	if axis.Magnitude < 1e-4 then
		return
	end
	local turn = CFrame.fromAxisAngle(axis.Unit, angle)
	local p = gripCF.Position
	local turned = CFrame.new(p) * turn * CFrame.new(-p) * handleCF
	weld.C1 = turned:Inverse() * gripCF
end

local function poseWeapons(now)
	local dt = math.min(now - lastPoseTime, 0.1)
	lastPoseTime = now
	for _, p in Players:GetPlayers() do
		local character = p.Character
		if not character then
			continue
		end
		local target = poseFor(character, now)
		local batTool = character:FindFirstChildOfClass("Tool")
		if batTool and batTool:GetAttribute("Melee") == "Bat" then
			restBat(character, batTool, target == POSES.Bat)
		end
		local cur = heldPose[character]
		if not target and not cur then
			continue
		end
		cur = cur or {}
		heldPose[character] = cur
		local kick = recoilKick[character] or 0
		recoilKick[character] = kick * math.exp(-dt * 16)
		local any = false
		for _, name in POSE_JOINTS do
			local raw = target and target[name]
			local want = typeof(raw) == "Vector3" and raw or Vector3.new(raw or 0, 0, 0)
			-- drive-by: the gun arm points straight down the line of the last shot
			if target == POSES.Drive and now - (lastShotAt[character] or 0) < 0.8 and lastShotDir[character] then
				local torso = character:FindFirstChild("UpperTorso")
				if torso and name == "RightShoulder" then
					local d = torso.CFrame:VectorToObjectSpace(lastShotDir[character])
					local axis = Vector3.new(0, -1, 0):Cross(d)
					if axis.Magnitude > 1e-3 then
						want = Vector3.new(CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(-d.Y, -1, 1))):ToEulerAnglesXYZ())
					end
				elseif name == "RightElbow" then
					want = Vector3.zero
				end
			end
			if name == "RightShoulder" or name == "LeftShoulder" then
				want += Vector3.new(0.35 * kick, 0, 0) -- the shot throws the arms up
			elseif name == "RightElbow" then
				want += Vector3.new(0.3 * kick, 0, 0)
			end
			local v = (cur[name] or Vector3.zero):Lerp(want, math.min(1, dt * 12))
			cur[name] = v
			any = any or v.Magnitude > 0.01
			local joint = cachedJoint(character, name)
			if joint and not character:GetAttribute("Ragdolled") and not playing[character] then
				local memo = poseApplied[joint]
				if memo and joint.Transform == memo.result then
					joint.Transform = memo.base
				end
				local base = joint.Transform
				local blend = target and math.clamp(v.Magnitude * 4, 0, 1) or 0
				local from = REPLACE[name] and base:Lerp(CFrame.new(base.Position), blend) or base
				joint.Transform = from * CFrame.Angles(v.X, v.Y, v.Z)
				poseApplied[joint] = { base = base, result = joint.Transform }
			end
		end
		if not target and not any then
			heldPose[character] = nil
		end
	end
end

local function angles(v)
	if typeof(v) == "Vector3" then
		return v
	end
	return Vector3.new(v or 0, 0, 0)
end

RunService.Stepped:Connect(function()
	local now = os.clock()
	for character, play in playing do
		local anim = play.anim
		local t = now - play.start
		local done = t >= anim.length or not character.Parent or character:GetAttribute("Ragdolled")
		local a, b = anim.keys[1], anim.keys[2]
		for i = 1, #anim.keys - 1 do
			if t >= anim.keys[i][1] and t < anim.keys[i + 1][1] then
				a, b = anim.keys[i], anim.keys[i + 1]
				break
			end
		end
		local f = ease(math.clamp((t - a[1]) / math.max(b[1] - a[1], 1e-3), 0, 1))
		for _, name in ANIM_JOINTS do
			local joint = cachedJoint(character, name)
			if not joint then
				continue
			end
			local memo = animApplied[joint]
			if memo and joint.Transform == memo.result then
				joint.Transform = memo.base -- never stack on our own last frame
			end
			if done then
				animApplied[joint] = nil
				continue
			end
			local v = angles(a[2][name]):Lerp(angles(b[2][name]), f) * play.strength
			local base = joint.Transform
			joint.Transform = base * CFrame.Angles(v.X, v.Y, v.Z)
			animApplied[joint] = { base = base, result = joint.Transform }
		end
		if done then
			playing[character] = nil
		end
	end
	poseWeapons(now)
end)

------------------------------------------------------------------
-- Camera: first person, see your own body, walk bob, hit shake, slow-mo impacts
------------------------------------------------------------------

local SHOW_LEGS = { LowerTorso = true, LeftUpperLeg = true, RightUpperLeg = true, LeftLowerLeg = true, RightLowerLeg = true, LeftFoot = true, RightFoot = true, ["Left Leg"] = true, ["Right Leg"] = true }
local SHOW_ARM = { RightLowerArm = true, RightHand = true, LeftLowerArm = true, LeftHand = true } -- (upper arms would fill the screen)
local cameraShake = 0
local cameraRecoil = 0
local cameraYawRecoil = 0
local smoothLook = nil
local bobPhase, roll = 0, 0
RunService:BindToRenderStep("MinionCameraFx", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	-- first person: look down and you see your legs; hold a weapon and you see your
	-- forearm and hand. Everything that would sit in front of your eyes stays hidden.
	local holding = character:FindFirstChildOfClass("Tool") ~= nil
	local hum = character:FindFirstChildOfClass("Humanoid")
	local seated = hum ~= nil and hum.SeatPart ~= nil -- in a cart the camera sits behind you: show the whole body
	local head = character:FindFirstChild("Head")
	local zoomedOut = not seated and head ~= nil and (camera.CFrame.Position - head.Position).Magnitude > 2 -- scrolled out: show the whole body
	for _, part in character:GetChildren() do
		local cartEyes = seated and player:GetAttribute("CamFirst") == true -- first person in a cart: no head in the way
		if part:IsA("BasePart") then
			local show = zoomedOut or (seated and not (cartEyes and part.Name == "Head")) or SHOW_LEGS[part.Name] or (holding and SHOW_ARM[part.Name])
			part.LocalTransparencyModifier = show and 0 or 1
		elseif part:IsA("Accessory") then
			for _, p in part:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = (zoomedOut or (seated and not cartEyes)) and 0 or 1
				end
			end
		end
	end
	local offset = CFrame.new()
	if not character:GetAttribute("Ragdolled") and not seated then
		-- gentle head bob while walking, a little lean into strafes
		local v = root.AssemblyLinearVelocity
		local flat = Vector3.new(v.X, 0, v.Z)
		local speed = flat.Magnitude
		local k = math.clamp(speed / 16, 0, 1.4) * (stance == "Prone" and 0.4 or 1)
		bobPhase += dt * speed * 0.55
		local side = root.CFrame.RightVector:Dot(flat)
		roll += ((-side * 0.0025) - roll) * math.min(1, dt * 8)
		offset = CFrame.new(math.cos(bobPhase) * 0.05 * k, math.abs(math.sin(bobPhase)) * 0.09 * k, 0) * CFrame.Angles(0, 0, roll)
	end
	if cameraShake > 0.01 then
		offset *= CFrame.new((math.random() - 0.5) * cameraShake, (math.random() - 0.5) * cameraShake, 0) * CFrame.Angles(0, 0, (math.random() - 0.5) * cameraShake * 0.05)
		cameraShake *= math.exp(-dt * 14)
	end
	-- a touch of smoothing on turning (about 30ms): kills jitter but keeps the raw mouse feel
	if camera.CameraType == Enum.CameraType.Custom then
		local look = camera.CFrame.LookVector
		smoothLook = smoothLook and smoothLook:Lerp(look, 1 - math.exp(-dt * 35)).Unit or look
		local pos = camera.CFrame.Position
		camera.CFrame = CFrame.lookAt(pos, pos + smoothLook)
	else
		smoothLook = nil
	end
	-- your own shot kicks the view up a touch
	if cameraRecoil > 0.0005 or math.abs(cameraYawRecoil) > 0.0005 then
		offset *= CFrame.Angles(cameraRecoil, cameraYawRecoil, 0)
		cameraRecoil *= math.exp(-dt * 12)
		cameraYawRecoil *= math.exp(-dt * 12)
	end
	camera.CFrame *= offset
end)

------------------------------------------------------------------
-- First person: a viewmodel. Your real arms and weapon are hidden and a neat copy
-- (normal-size forearms + hands, the weapon a bit smaller) rides in front of the
-- camera: pistol low on the right, up toward the middle when you fire; bat on the
-- shoulder, swung across the view when you swing.
------------------------------------------------------------------

local vm = nil -- { model, tool, kind, pieces, arms }
local VM_SCALE = { Pistol = 0.3, Bat = 0.45 }

local function vmPart(model, size, color, material)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.Color, p.Material = size, color, material or Enum.Material.SmoothPlastic
	p.Parent = model
	return p
end

local function dropVm()
	if vm then
		vm.model:Destroy()
		vm = nil
	end
end

local function buildVm(tool, kind, character)
	dropVm()
	local handle = tool:FindFirstChild("Handle")
	if not handle then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Viewmodel"
	local scale = VM_SCALE[kind]
	if kind == "Pistol" and (tool:GetAttribute("Length") or 0) > 3 then
		scale = 0.27
	end
	local pieces = {}
	for _, p in tool:GetDescendants() do
		if p:IsA("BasePart") then
			local c = p:Clone()
			c:ClearAllChildren()
			c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = true, false, false, false, false
			c.Size = p.Size * scale
			c.LocalTransparencyModifier = 0
			c.Parent = model
			local off = handle.CFrame:ToObjectSpace(p.CFrame)
			table.insert(pieces, { part = c, offset = CFrame.new(off.Position * scale) * off.Rotation })
		end
	end
	local sleeve = character:FindFirstChild("RightLowerArm") or character:FindFirstChild("Right Arm")
	local hand = character:FindFirstChild("RightHand") or sleeve
	local sc, hc = sleeve and sleeve.Color or Color3.new(1, 1, 1), hand and hand.Color or Color3.new(1, 0.8, 0.6)
	local arms = {
		rf = vmPart(model, Vector3.new(0.2, 0.2, 0.9), sc, Enum.Material.Fabric),
		rh = vmPart(model, Vector3.new(0.17, 0.19, 0.22), hc),
		lf = vmPart(model, Vector3.new(0.2, 0.2, 0.9), sc, Enum.Material.Fabric),
		lh = vmPart(model, Vector3.new(0.17, 0.19, 0.22), hc),
	}
	model.Parent = workspace.CurrentCamera
	vm = { model = model, tool = tool, kind = kind, pieces = pieces, arms = arms, scale = scale, att = tool:FindFirstChild("Attachments") }
end

local function lerpCF(a, b, t)
	return a:Lerp(b, math.clamp(t, 0, 1))
end

-- where the bat is during a swing (camera space): grip position + which way the bat points
local BAT_KEYS = { -- (always kept in front of the lens so it never clips)
	{ 0, Vector3.new(0.7, -0.85, -1.5), Vector3.new(0.5, 0.85, 0.12) }, -- resting back on the shoulder, out to the right
	{ 0.3, Vector3.new(0.8, -0.55, -1.4), Vector3.new(0.25, 0.9, -0.1) }, -- loaded back
	{ 0.4, Vector3.new(0.5, -0.6, -1.6), Vector3.new(0.95, 0.2, -0.3) }, -- coming round
	{ 0.5, Vector3.new(-0.05, -0.62, -1.7), Vector3.new(0.1, 0.05, -1) }, -- through the middle
	{ 0.62, Vector3.new(-0.65, -0.68, -1.5), Vector3.new(-0.95, 0.15, -0.3) }, -- follow-through
	{ 1.0, Vector3.new(0.7, -0.85, -1.5), Vector3.new(0.5, 0.85, 0.12) },
}
local function batPose(t)
	for i = 1, #BAT_KEYS - 1 do
		local a, b = BAT_KEYS[i], BAT_KEYS[i + 1]
		if t >= a[1] and t <= b[1] then
			local f = ease((t - a[1]) / (b[1] - a[1]))
			return a[2]:Lerp(b[2], f), a[3]:Lerp(b[3], f).Unit
		end
	end
	return BAT_KEYS[1][2], BAT_KEYS[1][3].Unit
end

-- an arm from the shoulder area up to a hand position (camera space)
local function placeArm(cam, forearm, hand, handPos, shoulder)
	local h = cam * handPos
	local s = cam * shoulder
	local dir = (h - s).Unit
	hand.CFrame = CFrame.lookAt(h, h + dir)
	forearm.CFrame = CFrame.lookAt(h - dir * 0.52, h)
end

local vmBob = 0
RunService:BindToRenderStep("MinionViewmodel", Enum.RenderPriority.Camera.Value + 3, function(dt)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local tool = character and character:FindFirstChildOfClass("Tool")
	local kind = tool and (tool:GetAttribute("MinionGun") and "Pistol" or (tool:GetAttribute("Melee") == "Bat" and "Bat")) or nil
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 1.6 and not character:GetAttribute("Ragdolled") and not (hum and hum.SeatPart)
	if not (kind and firstPerson) then
		dropVm()
		if tool then
			for _, p in tool:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 0
				end
			end
		end
		return
	end
	if not vm or vm.tool ~= tool or vm.att ~= tool:FindFirstChild("Attachments") then
		buildVm(tool, kind, character)
		if not vm then
			return
		end
	end
	-- the real ones stay hidden in first person (other players still see them)
	for _, p in tool:GetDescendants() do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = 1
		end
	end
	for _, name in { "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand" } do
		local p = character:FindFirstChild(name)
		if p then
			p.LocalTransparencyModifier = 1
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local speed = root and Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude or 0
	vmBob += dt * speed * 0.5
	local bob = CFrame.new(math.cos(vmBob) * 0.02 * math.min(speed / 16, 1.3), math.abs(math.sin(vmBob)) * 0.025 * math.min(speed / 16, 1.3), 0)
	local cam = camera.CFrame * bob
	local now = os.clock()
	local handleCF, gripLocal
	if kind == "Pistol" then
		local aiming = now - (lastShotAt[character] or 0) < 0.8
		local reloading = tool:GetAttribute("Reloading")
		local long = (tool:GetAttribute("Length") or 0) > 3
		local sc = vm.scale or VM_SCALE.Pistol
		local rest = long and CFrame.new(0.34, -0.42, -1.05) * CFrame.Angles(math.rad(2), math.rad(4), 0) or CFrame.new(0.42, -0.4, -1.45) * CFrame.Angles(math.rad(3), math.rad(3), 0)
		local aim = long and CFrame.new(0.22, -0.34, -1.0) or CFrame.new(0.06, -0.22, -1.35)
		local reload = CFrame.new(0.3, -0.48, -1.3) * CFrame.Angles(math.rad(25), math.rad(-20), math.rad(-30))
		-- down the sights: the sight (or the top of the gun) right on the middle of the screen
		local top = tool:GetAttribute("MountTop") or Vector3.new(0, 0.62, -0.5)
		local sight = tool:GetAttribute("Att_Sight")
		local sightUp = sight == "Scope4x" and 0.33 or sight and 0.2 or 0.06
		local adsCF = CFrame.new(0, -(top.Y + sightUp) * sc, long and -0.8 or -1.05)
		vm.blend = (vm.blend or 0) + ((aiming and 1 or 0) - (vm.blend or 0)) * math.min(1, dt * 14)
		vm.reload = (vm.reload or 0) + ((reloading and 1 or 0) - (vm.reload or 0)) * math.min(1, dt * 10)
		local kick = (recoilKick[character] or 0) * (tool:GetAttribute("Class") == "Heavy" and 1.6 or 1) * (1 - ads.t * 0.5)
		local gun = lerpCF(lerpCF(lerpCF(rest, aim, vm.blend), adsCF, ads.t), reload, vm.reload) * CFrame.new(0, 0, 0.08 * kick) * CFrame.Angles(math.rad(6) * kick, 0, 0)
		handleCF = cam * gun
		gripLocal = tool:GetAttribute("MountTop") and Vector3.zero or Vector3.new(0, -0.6, 0.45) * VM_SCALE.Pistol
		-- a scope fills the screen: hide the gun while you look through it
		local scoped = sight == "Scope4x" and ads.t > 0.85
		for _, piece in vm.pieces do
			piece.part.LocalTransparencyModifier = scoped and 1 or 0
		end
	else
		local play = playing[character]
		local t = (play and play.anim == ANIMS.Bat) and math.clamp((now - play.start) / play.anim.length, 0, 1) or 0
		local gripPos, dir = batPose(t)
		local look = cam:VectorToWorldSpace(dir)
		local at = cam * gripPos
		-- the bat's length runs along its handle's +Y
		handleCF = CFrame.lookAt(at, at + look) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(0, 0.35 * VM_SCALE.Bat, 0)
		gripLocal = Vector3.new(0, -0.35, 0) * VM_SCALE.Bat
	end
	for _, piece in vm.pieces do
		piece.part.CFrame = handleCF * piece.offset
	end
	-- hands on the grip, forearms coming in from below the screen edges
	local grip = cam:PointToObjectSpace(handleCF * gripLocal)
	local a = vm.arms
	placeArm(cam, a.rf, a.rh, grip, Vector3.new(0.8, -1.2, -0.5))
	local under = kind == "Pistol" and (tool:GetAttribute("Length") or 0) > 3 and tool:GetAttribute("MountUnder")
	local support = under and cam:PointToObjectSpace(handleCF * (under * (vm.scale or 0.3)))
		or kind == "Pistol" and grip + Vector3.new(-0.1, -0.08, 0.05)
		or grip + cam:VectorToObjectSpace(handleCF.UpVector) * -0.22
	placeArm(cam, a.lf, a.lh, support, Vector3.new(-0.45, -1.2, -0.5))
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
		ads.want = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		ads.want = false
	end
end)
local scopeRing = Instance.new("ImageLabel")
scopeRing.Name = "ScopeRing"
scopeRing.Size = UDim2.fromScale(1, 1)
scopeRing.BackgroundTransparency = 1
scopeRing.Image = "rbxasset://textures/ui/Controls/RotateButton.png" -- (just needs to be dark round the edge; replaced below)
scopeRing.Visible = false
do
	-- a plain dark frame with a clear circle in the middle, made from 4 bars + a ring stroke
	scopeRing.Image = ""
	local hole = Instance.new("Frame")
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromScale(0.62, 0.62)
	hole.SizeConstraint = Enum.SizeConstraint.RelativeYY
	hole.BackgroundTransparency = 1
	Instance.new("UICorner", hole).CornerRadius = UDim.new(0.5, 0)
	local stroke = Instance.new("UIStroke", hole)
	stroke.Thickness = 2000
	stroke.Color = Color3.new(0, 0, 0)
	hole.Parent = scopeRing
	local h = Instance.new("Frame")
	h.Size = UDim2.new(1, 0, 0, 1)
	h.Position = UDim2.fromScale(0, 0.5)
	h.BackgroundColor3 = Color3.new(0, 0, 0)
	h.Parent = hole
	local v = h:Clone()
	v.Size = UDim2.new(0, 1, 1, 0)
	v.Position = UDim2.fromScale(0.5, 0)
	v.Parent = hole
end
scopeRing.Parent = gui
local adsFovAdd = 0
RunService.RenderStepped:Connect(function(dt)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local tool = character and character:FindFirstChildOfClass("Tool")
	local gun = tool and tool:GetAttribute("MinionGun") and tool
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 1.6 and not (hum and hum.SeatPart)
	local stats = gun and gunStats(gun)
	local want = ads.want and gun and firstPerson and not gun:GetAttribute("Reloading") and not character:GetAttribute("Ragdolled")
	local speed = 1 / (0.18 * (stats and stats.AdsTime or 1))
	ads.t = math.clamp(ads.t + (want and 1 or -1) * dt * speed, 0, 1)
	-- zoom: added on top of whatever else is moving the FOV (speed FOV etc.)
	local zoom = stats and stats.Zoom or 1
	local target = ads.t > 0 and (70 / (zoom * (1 + 0.15 * ads.t)) - 70) * ads.t or 0
	camera.FieldOfView = camera.FieldOfView - adsFovAdd + target
	adsFovAdd = target
	scopeRing.Visible = gun ~= nil and gun:GetAttribute("Att_Sight") == "Scope4x" and ads.t > 0.85
end)

-- the moment a kick or swing connects: a flash, and a camera jolt if it was yours
kickHitFx = function(character, position, power)
	if typeof(position) ~= "Vector3" then
		return
	end
	local flash = fxPart(Vector3.new(1, 1, 1), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	flash.Shape = Enum.PartType.Ball
	flash.Anchored = true
	flash.CFrame = CFrame.new(position)
	flash.Parent = workspace.CurrentCamera
	TweenService:Create(flash, TweenInfo.new(0.15), { Size = Vector3.new(4, 4, 4), Transparency = 1 }):Play()
	Debris:AddItem(flash, 0.2)
	if character == player.Character then
		cameraShake = math.max(cameraShake, math.clamp((tonumber(power) or 20) / 120, 0.15, 0.8))
	end
end

-- BIG hits (hard kicks, headshots, getting splatted): the world drains of colour,
-- blurs and the view punches in for a heavy, slow-motion moment
local dramaCC = Instance.new("ColorCorrectionEffect")
dramaCC.Name = "DramaFx"
dramaCC.Parent = workspace.CurrentCamera
local dramaBlur = Instance.new("BlurEffect")
dramaBlur.Name = "DramaBlur"
dramaBlur.Size = 0
dramaBlur.Parent = workspace.CurrentCamera
local baseFov = workspace.CurrentCamera.FieldOfView
local dramaToken = 0

local function dramaFx(position, power)
	if typeof(position) ~= "Vector3" then
		return
	end
	local camera = workspace.CurrentCamera
	local distance = (camera.CFrame.Position - position).Magnitude
	if distance > 80 then
		return
	end
	local s = math.clamp(((tonumber(power) or 60) - 40) / 80, 0.25, 1) * (1 - distance / 100)
	dramaToken += 1
	local token = dramaToken
	dramaCC.Saturation = -0.7 * s
	dramaCC.Contrast = 0.25 * s
	dramaCC.TintColor = Color3.new(1, 1 - 0.12 * s, 1 - 0.2 * s)
	dramaBlur.Size = 7 * s
	camera.FieldOfView = baseFov - 7 * s
	cameraShake = math.max(cameraShake, 0.3 * s)
	task.delay(0.12, function()
		if token ~= dramaToken then
			return
		end
		local back = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(dramaCC, back, { Saturation = 0, Contrast = 0, TintColor = Color3.new(1, 1, 1) }):Play()
		TweenService:Create(dramaBlur, back, { Size = 0 }):Play()
		TweenService:Create(camera, back, { FieldOfView = baseFov }):Play()
	end)
end

ReplicatedStorage:WaitForChild("GunFx").OnClientEvent:Connect(function(kind, tool, a, b, c, d, e)
	if kind == "Splat" then
		splatFx(tool, a, b, c)
		return
	elseif kind == "KickAnim" then
		if tool ~= player.Character then -- our own kick already started when we pressed F
			startKickAnim(tool, a)
		end
		return
	elseif kind == "KickHit" then
		kickHitFx(tool, a, b)
		return
	elseif kind == "SwingAnim" then
		if tool ~= player.Character then -- our own swing already started when we clicked
			playAnim(tool, a)
		end
		return
	elseif kind == "Drama" then
		dramaFx(tool, a)
		return
	end
	if not tool or not tool.Parent then
		return
	end
	local handle = tool:FindFirstChild("Handle")
	local joint = handle and handle:FindFirstChild("SlideJoint")
	if kind == "Fire" then
		local hitPosition, direction, hit, normal, pellet = a, b, c, d, e
		local first = pellet == nil or pellet == 1 -- (a shotgun sends one of these per pellet)
		local stats = gunStats(tool)
		local class = tool:GetAttribute("Class") or "Light"
		local shooter = tool.Parent
		if first and shooter and shooter:IsA("Model") then
			lastShotAt[shooter] = os.clock()
			lastShotDir[shooter] = typeof(direction) == "Vector3" and direction or nil
			recoilKick[shooter] = 1
			if shooter == player.Character and stats then
				-- the kick: up, and a wobble to the side (less while aiming)
				local aimMult = ads.t > 0.5 and 0.6 or 1
				cameraRecoil += math.rad(stats.RecoilV) * aimMult
				cameraYawRecoil += math.rad(stats.RecoilH) * (math.random() * 2 - 1) * aimMult
				if class == "Heavy" then
					cameraShake = math.max(cameraShake, 0.12)
				end
			end
		end
		local muzzle = handle and handle:FindFirstChild("Muzzle")
		local port = tool:FindFirstChild("EjectPort", true)
		local silent = stats and stats.Silent
		if joint and first then
			slides[joint] = { amount = 1 }
		end
		if muzzle then
			if first and not silent then
				muzzleFlash(muzzle, FLASH_SIZE[class])
			end
			if not silent and (pellet == nil or pellet <= 3) then
				tracerStreak(muzzle.WorldPosition, hitPosition)
			end
		end
		if port and first and not (stats and stats.Blast) then
			ejectShell(port, class)
		end
		if first and stats and handle then
			gunSound(handle, stats, silent)
		end
		bulletHoles(hit, hitPosition, direction, normal)
		if shooter == player.Character then
			if hit and hit.Parent then
				local m = hit:FindFirstAncestorOfClass("Model")
				while m and not m:FindFirstChildOfClass("Humanoid") do
					m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
				end
				if m and m ~= player.Character then
					showHitMarker(hit.Name == "Head")
				end
			end
		elseif first and muzzle then
			whizBy(muzzle.WorldPosition, hitPosition)
		end
	elseif kind == "Reload" then
		if joint then
			slides[joint] = { amount = 1, held = true } -- slide locks back
			task.delay(a or 1.2, function()
				local state = slides[joint]
				if state then
					state.held = false -- and snaps forward
				end
			end)
		end
		dropMag(tool, a or 1.2)
	elseif kind == "Dry" then
		if joint then
			slides[joint] = { amount = 0.25 }
		end
	end
end)

------------------------------------------------------------------
-- Crouch (C) and prone (Z). Lower = harder for minions to spot you.
------------------------------------------------------------------

local defaultHipHeight = {}
local STANCE_HIP = { Stand = 1, Crouch = 0.55, Prone = 0.12 }
local PRONE_DROP = -0.55 -- how far the body sinks when lying down (more negative = lower)
-- where your eyes go (first person): crouching leans you forward a bit, lying down puts
-- your eyes just above the floor, out in front where your head actually is
local function stanceCamera(name, base)
	if name == "Crouch" then
		return Vector3.new(0, -0.35, -0.4)
	elseif name == "Prone" then
		local subject = base * STANCE_HIP.Prone + 1 + 1.5 -- camera height the game would use
		return Vector3.new(0, 1.0 - subject, -1.7)
	end
	return Vector3.new(0, 0, -0.3) -- eyes a touch in front of the head: looking down never shows the inside of your body
end

local function setStance(new)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:GetAttribute("Ragdolled") then
		new = "Stand"
	end
	if new == stance then
		return
	end
	stance = new
	if humanoid then
		local base = defaultHipHeight[humanoid] or humanoid.HipHeight
		defaultHipHeight[humanoid] = base
		humanoid.HipHeight = base * STANCE_HIP[stance]
		-- the eye glides down / up instead of snapping
		TweenService:Create(humanoid, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { CameraOffset = stanceCamera(stance, base) }):Play()
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, stance == "Stand")
	end
	actionRemote:FireServer("Stance", stance)
end

ContextActionService:BindAction("MinionCrouch", function(_, state)
	if state == Enum.UserInputState.Begin then
		setStance(stance == "Crouch" and "Stand" or "Crouch")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.C, Enum.KeyCode.ButtonB)
ContextActionService:SetTitle("MinionCrouch", "CROUCH")
ContextActionService:SetPosition("MinionCrouch", UDim2.new(1, -170, 1, -230))

ContextActionService:BindAction("MinionProne", function(_, state)
	if state == Enum.UserInputState.Begin then
		setStance(stance == "Prone" and "Stand" or "Prone")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.Z, Enum.KeyCode.ButtonL3)
ContextActionService:SetTitle("MinionProne", "PRONE")
ContextActionService:SetPosition("MinionProne", UDim2.new(1, -250, 1, -230))

-- testing hook: setting the player's "TestStance" attribute acts like pressing C / Z
player:GetAttributeChangedSignal("TestStance"):Connect(function()
	local want = player:GetAttribute("TestStance")
	if STANCE_HIP[want] then
		setStance(want)
	end
end)

-- pressing jump stands you back up
UserInputService.JumpRequest:Connect(function()
	if stance ~= "Stand" then
		setStance("Stand")
	end
end)

local function watchStanceReset(character)
	stance = "Stand"
	character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if character:GetAttribute("Ragdolled") then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid and defaultHipHeight[humanoid] then
				humanoid.HipHeight = defaultHipHeight[humanoid]
				TweenService:Create(humanoid, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { CameraOffset = Vector3.zero }):Play()
				humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			end
			stance = "Stand"
			actionRemote:FireServer("Stance", "Stand")
		end
	end)
end
player.CharacterAdded:Connect(watchStanceReset)
if player.Character then
	watchStanceReset(player.Character)
end

-- Body poses for crouching / lying down, drawn for every player in view.
-- They replace the normal walk animation with a crouch-walk or a crawl.
local POSE_JOINTS = { "Root", "Waist", "Neck", "LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow" }
-- crouch-walk: knees bent, legs stepping, arms swinging low
local function crouchPose(s, c)
	local A = CFrame.Angles
	return {
		Root = A(-0.15, 0, 0),
		Waist = A(-0.3, 0.05 * s, 0),
		Neck = A(0.3, 0, 0),
		LeftHip = A(1.2 + 0.55 * s, 0, 0),
		RightHip = A(1.2 - 0.55 * s, 0, 0),
		LeftKnee = A(-1.9 - 0.5 * math.max(0, c), 0, 0),
		RightKnee = A(-1.9 - 0.5 * math.max(0, -c), 0, 0),
		LeftShoulder = A(0.45 - 0.35 * s, 0, 0),
		RightShoulder = A(0.45 + 0.35 * s, 0, 0),
		LeftElbow = A(0.7, 0, 0),
		RightElbow = A(0.7, 0, 0),
	}
end

-- army crawl: body flat, legs frog-kicking one at a time, arms pulling you along
local function pronePose(s, c)
	local A = CFrame.Angles
	return {
		Root = CFrame.new(0, PRONE_DROP, 0) * A(-1.5, 0, 0.06 * s),
		Waist = A(0.05, 0.12 * s, 0),
		Neck = A(1.2, 0, 0),
		LeftHip = A(0.1 * s, 0, -(0.2 + 0.35 * math.max(0, s))),
		RightHip = A(-0.1 * s, 0, 0.2 + 0.35 * math.max(0, -s)),
		LeftKnee = A(-0.15 - 1.1 * math.max(0, s), 0, 0),
		RightKnee = A(-0.15 - 1.1 * math.max(0, -s), 0, 0),
		LeftShoulder = A(2.7 + 0.35 * s, 0, -0.3),
		RightShoulder = A(2.7 - 0.35 * s, 0, 0.3),
		LeftElbow = A(0.3 + 0.8 * math.max(0, -s), 0, 0),
		RightElbow = A(0.3 + 0.8 * math.max(0, s), 0, 0),
	}
end
-- Keeps your crouched / lying body sitting ON the floor: each frame it measures the
-- lowest bit of your body and raises or lowers you until it just touches the ground.
-- Works for any avatar size, so legs never sink into the floor.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local PRONE_EYE = 1.0 -- how high your eyes sit above the floor when lying down
-- lowest bit of the body, measured from the root part (so it doesn't matter how high you are)
local function lowestBelowRoot(character, root)
	local lowest = math.huge
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part ~= root then
			local cf, half = part.CFrame, part.Size / 2
			local reach = math.abs(cf.RightVector.Y) * half.X + math.abs(cf.UpVector.Y) * half.Y + math.abs(cf.LookVector.Y) * half.Z
			lowest = math.min(lowest, cf.Position.Y - reach)
		end
	end
	return root.Position.Y - lowest
end
-- body parts must not bump the floor while posed, or they shove you up into the air
local stanceNoCollide = setmetatable({}, { __mode = "k" })
local function setLimbCollision(character, posed)
	if posed then
		if stanceNoCollide[character] then
			return
		end
		local saved = {}
		for _, part in character:GetChildren() do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.CanCollide then
				saved[part] = true
				part.CanCollide = false
			end
		end
		stanceNoCollide[character] = saved
	elseif stanceNoCollide[character] then
		for part in stanceNoCollide[character] do
			if part.Parent and not character:GetAttribute("Ragdolled") then
				part.CanCollide = true
			end
		end
		stanceNoCollide[character] = nil
	end
end
local MIN_HIP = 0.35 -- never lower than this, or the game loses track of the ground under you
local function settleOnFloor(character, weight, dt)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local base = humanoid and defaultHipHeight[humanoid]
	if not root or not base then
		return
	end
	setLimbCollision(character, stance ~= "Stand" and not character:GetAttribute("Ragdolled"))
	if stance == "Stand" then
		return
	end
	-- the humanoid keeps the root's bottom HipHeight above the floor, so the hip height that
	-- puts the lowest body part right on the floor can be worked out directly (no guessing)
	local below = lowestBelowRoot(character, root)
	local target = math.clamp(below - root.Size.Y / 2 + 0.04, MIN_HIP, base)
	-- only trust the measurement once the pose has blended in; ease toward it smoothly
	if weight > 0.9 then
		local step = math.clamp(target - humanoid.HipHeight, -3 * dt, 6 * dt)
		humanoid.HipHeight += step
	end
	groundParams.FilterDescendantsInstances = { character, minionsFolder, workspace:FindFirstChild("Debris") }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(base + 8), 0), groundParams)
	if hit then
		local floorY = hit.Position.Y
		character:SetAttribute("StanceClearance", math.floor(((root.Position.Y - below) - floorY) * 100 + 0.5) / 100)
		if stance == "Prone" then
			-- eyes just above the floor, wherever the body ended up
			humanoid.CameraOffset = Vector3.new(0, (floorY + PRONE_EYE) - (root.Position.Y + 1.5), -1.7)
		end
	end
end

local gaitPhase = setmetatable({}, { __mode = "k" })
local poseCache = setmetatable({}, { __mode = "k" })
local applied = setmetatable({}, { __mode = "k" }) -- [joint] = { base, result } so poses never stack up
local poseBlend = setmetatable({}, { __mode = "k" })

RunService.Stepped:Connect(function(time, dt)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if not character or character:GetAttribute("Ragdolled") then
			continue
		end
		local current = (other == player) and stance or (character:GetAttribute("Stance") or "Stand")
		local blend = poseBlend[character] or { Crouch = 0, Prone = 0 }
		poseBlend[character] = blend
		local smooth = 1 - math.exp(-dt * 12)
		blend.Crouch += ((current == "Crouch" and 1 or 0) - blend.Crouch) * smooth
		blend.Prone += ((current == "Prone" and 1 or 0) - blend.Prone) * smooth
		if blend.Crouch < 0.01 and blend.Prone < 0.01 then
			if other == player then
				setLimbCollision(character, false)
			end
			-- standing again: undo our last pose if nothing else replaced it
			for _, joint in poseCache[character] or {} do
				local memo = applied[joint]
				if memo then
					if joint.Transform == memo.result then
						joint.Transform = memo.base
					end
					applied[joint] = nil
				end
			end
			continue
		end
		local joints = poseCache[character]
		if not joints then
			joints = {}
			for _, name in POSE_JOINTS do
				joints[name] = findJoint(character, name)
			end
			poseCache[character] = joints
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		local v = root and root.AssemblyLinearVelocity or Vector3.zero
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		gaitPhase[character] = (gaitPhase[character] or 0) + dt * speed * 1.1
		local amount = math.clamp(speed / 3, 0, 1) -- legs only move when you do
		local gs, gc = math.sin(gaitPhase[character]) * amount, math.cos(gaitPhase[character]) * amount
		local crouch = crouchPose(gs, gc)
		local prone = pronePose(gs, gc)
		local weight = math.max(blend.Crouch, blend.Prone)
		local proneMix = blend.Prone / math.max(blend.Crouch + blend.Prone, 1e-3)
		for name, joint in joints do
			if isJoint(joint) then
				-- start from this frame's animation (or last frame's, if nothing animated the joint)
				local memo = applied[joint]
				if memo and joint.Transform == memo.result then
					joint.Transform = memo.base
				end
				local base = joint.Transform
				-- our own crouch-walk / crawl replaces the normal walk animation
				local target = (crouch[name] or CFrame.new()):Lerp(prone[name] or CFrame.new(), proneMix)
				joint.Transform = base:Lerp(target, weight)
				applied[joint] = { base = base, result = joint.Transform }
			end
		end
		if other == player then
			settleOnFloor(character, weight, dt)
		end
	end
end)

------------------------------------------------------------------
-- Stealth indicator: HIDDEN / SUSPICIOUS / SPOTTED
------------------------------------------------------------------

local eyeFrame = Instance.new("Frame")
eyeFrame.Size = UDim2.new(0, 200, 0, 46)
eyeFrame.Position = UDim2.new(0.5, -100, 0, 50)
eyeFrame.BackgroundColor3 = Color3.fromRGB(20, 16, 30)
eyeFrame.BackgroundTransparency = 0.25
eyeFrame.BorderSizePixel = 0
eyeFrame.Parent = gui
Instance.new("UICorner", eyeFrame).CornerRadius = UDim.new(0, 12)
local eyeText = Instance.new("TextLabel")
eyeText.Size = UDim2.new(1, -16, 0, 26)
eyeText.Position = UDim2.new(0, 8, 0, 3)
eyeText.BackgroundTransparency = 1
eyeText.Font = Enum.Font.FredokaOne
eyeText.TextScaled = true
eyeText.TextColor3 = Color3.new(1, 1, 1)
eyeText.Parent = eyeFrame
local meterBack = Instance.new("Frame")
meterBack.Size = UDim2.new(1, -20, 0, 8)
meterBack.Position = UDim2.new(0, 10, 1, -14)
meterBack.BackgroundColor3 = Color3.fromRGB(50, 45, 60)
meterBack.BorderSizePixel = 0
meterBack.Parent = eyeFrame
Instance.new("UICorner", meterBack).CornerRadius = UDim.new(1, 0)
local meterFill = Instance.new("Frame")
meterFill.Size = UDim2.fromScale(0, 1)
meterFill.BorderSizePixel = 0
meterFill.Parent = meterBack
Instance.new("UICorner", meterFill).CornerRadius = UDim.new(1, 0)
local bonesLabel = label({ Size = UDim2.new(0, 220, 0, 22), Position = UDim2.new(0, 12, 1, -126), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 235, 200), Text = "" })

local GREEN, YELLOW, RED = Color3.fromRGB(110, 230, 140), Color3.fromRGB(255, 210, 80), Color3.fromRGB(255, 70, 90)
local shownDetect = 0

RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local alive = character and character:FindFirstChildOfClass("Humanoid") and character.Humanoid.Health > 0
	eyeFrame.Visible = alive == true
	local detect = player:GetAttribute("Detect") or 0
	shownDetect += (detect - shownDetect) * math.min(1, dt * 8)
	local hunted = player:GetAttribute("Hunted")
	local stanceText = stance == "Stand" and "" or ("  (" .. stance:upper() .. ")")
	if hunted then
		eyeText.Text = "SPOTTED!" .. stanceText
		eyeText.TextColor3 = RED
		meterFill.BackgroundColor3 = RED
		meterFill.Size = UDim2.fromScale(1, 1)
		eyeFrame.Rotation = math.sin(os.clock() * 30) * 2 -- shake
	elseif shownDetect > 0.05 then
		eyeText.Text = "SUSPICIOUS..." .. stanceText
		eyeText.TextColor3 = YELLOW
		meterFill.BackgroundColor3 = YELLOW
		meterFill.Size = UDim2.fromScale(shownDetect, 1)
		eyeFrame.Rotation = 0
	else
		eyeText.Text = "HIDDEN" .. stanceText
		eyeText.TextColor3 = GREEN
		meterFill.BackgroundColor3 = GREEN
		meterFill.Size = UDim2.fromScale(0, 1)
		eyeFrame.Rotation = 0
	end
	local bones = character and character:GetAttribute("BonesBroken") or 0
	bonesLabel.Text = bones > 0 and ("Broken bones: %d"):format(bones) or ""
end)

-- ? and ! above each minion's head
local function alertSign(minion)
	local head = minion:WaitForChild("Head", 5)
	if not head then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "AlertSign"
	board.Size = UDim2.fromOffset(40, 50)
	board.StudsOffset = Vector3.new(0, 3.4, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 120
	board.Adornee = head
	local mark = Instance.new("TextLabel")
	mark.Size = UDim2.fromScale(1, 1)
	mark.BackgroundTransparency = 1
	mark.Font = Enum.Font.FredokaOne
	mark.TextScaled = true
	mark.TextStrokeTransparency = 0
	mark.Text = ""
	mark.Parent = board
	board.Parent = gui
	local function update()
		local level = minion:GetAttribute("Alert") or 0
		mark.Text = level == 2 and "!" or (level == 1 and "?" or "")
		mark.TextColor3 = level == 2 and RED or YELLOW
		if level == 2 then
			mark.Size = UDim2.fromScale(1.6, 1.6)
			TweenService:Create(mark, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromScale(1, 1) }):Play()
		end
	end
	minion:GetAttributeChangedSignal("Alert"):Connect(update)
	update()
	minion.AncestryChanged:Connect(function()
		if not minion.Parent then
			board:Destroy()
		end
	end)
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Connect(function()
			board:Destroy()
		end)
	end
end
minionsFolder.ChildAdded:Connect(alertSign)
for _, minion in minionsFolder:GetChildren() do
	task.spawn(alertSign, minion)
end

-- Night lights: lamps tagged FlickerLight buzz, stutter and sometimes black out.
-- Runs on each client at about 20 updates a second, so it costs almost nothing.
local flickers = {}
local function addFlicker(part)
	local light = part:IsA("Light") and part or part:FindFirstChildWhichIsA("Light", true)
	if light then
		flickers[light] = { base = light.Brightness, nextBurst = os.clock() + math.random() * 6, burstUntil = 0, dark = false }
	end
end
CollectionService:GetInstanceAddedSignal("FlickerLight"):Connect(addFlicker)
for _, part in CollectionService:GetTagged("FlickerLight") do
	addFlicker(part)
end
task.spawn(function()
	while true do
		task.wait(0.05)
		local now = os.clock()
		for light, f in flickers do
			if not light.Parent then
				flickers[light] = nil
				continue
			end
			if now >= f.nextBurst then
				f.burstUntil = now + 0.2 + math.random() * 0.9
				f.dark = math.random() < 0.15 -- sometimes the bulb dies for a moment
				f.nextBurst = f.burstUntil + 2 + math.random() * 9
			end
			if now < f.burstUntil then
				if f.dark then
					light.Brightness = 0
				else
					light.Brightness = f.base * (math.random() < 0.5 and 0.05 or 0.6 + math.random() * 0.5)
				end
			elseif light.Brightness ~= f.base then
				light.Brightness = f.base
			end
		end
	end
end)

-- FPS saver: only the few lamps closest to you cast real shadows. The rest still
-- light the scene, just without shadows (you can't tell from far away).
local shadowLights = {}
local function addShadowLight(light)
	shadowLights[light] = true
end
CollectionService:GetInstanceAddedSignal("ShadowLight"):Connect(addShadowLight)
CollectionService:GetInstanceRemovedSignal("ShadowLight"):Connect(function(light)
	shadowLights[light] = nil
end)
for _, light in CollectionService:GetTagged("ShadowLight") do
	addShadowLight(light)
end
local shadowSetting = setmetatable({}, { __mode = "k" })
local hadShadow = setmetatable({}, { __mode = "k" })
task.spawn(function()
	local list = {}
	while true do
		task.wait(0.4)
		local camPos = workspace.CurrentCamera.CFrame.Position
		table.clear(list)
		for light in shadowLights do
			local part = light.Parent
			if part and part:IsA("BasePart") then
				table.insert(list, { light = light, d = (part.Position - camPos).Magnitude - light.Range })
			end
		end
		table.sort(list, function(a, b)
			return a.d < b.d
		end)
		local keep = D("ShadowLights", 4)
		for i, entry in list do
			local want = i <= keep and entry.d < 40
			if entry.light.Shadows ~= want then
				entry.light.Shadows = want
			end
		end
		-- minion shadows on/off
		local minionShadows = D("MinionShadows", 1) >= 0.5
		for _, minion in minionsFolder:GetChildren() do
			if (shadowSetting[minion] ~= false) ~= minionShadows then
				shadowSetting[minion] = minionShadows
				for _, part in minion:GetDescendants() do
					if part:IsA("BasePart") then
						if not minionShadows and part.CastShadow then
							hadShadow[part] = true
							part.CastShadow = false
						elseif minionShadows and hadShadow[part] then
							part.CastShadow = true
						end
					end
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- FLASHLIGHT (L to toggle) + darker nights
------------------------------------------------------------------

local Lighting = game:GetService("Lighting")
local function applyDarkness()
	-- the darker it is, the more you need your flashlight
	local dark = math.clamp(D("Darkness", 0.85), 0, 1)
	local keep = 1 - dark * 0.9
	Lighting.Ambient = Color3.fromRGB(40, 36, 52):Lerp(Color3.new(), 1 - keep)
	Lighting.OutdoorAmbient = Color3.fromRGB(50, 46, 66):Lerp(Color3.fromRGB(4, 4, 8), 1 - keep)
	Lighting.Brightness = 1.2 * keep
	Lighting.ExposureCompensation = -0.4 * dark
end
task.delay(1, applyDarkness) -- after the lighting preset has loaded
dials:GetAttributeChangedSignal("Darkness"):Connect(applyDarkness)

-- your own beam comes from the camera, so it points exactly where you look
local torchPart = Instance.new("Part")
torchPart.Name = "MyFlashlight"
torchPart.Size = Vector3.new(0.2, 0.2, 0.2)
torchPart.Transparency = 1
torchPart.Anchored, torchPart.CanCollide, torchPart.CanQuery, torchPart.CanTouch = true, false, false, false
torchPart.CastShadow = false
torchPart.Parent = workspace.CurrentCamera
local myBeam = Instance.new("SpotLight")
myBeam.Face = Enum.NormalId.Front
myBeam.Shadows = true
myBeam.Color = Color3.fromRGB(255, 244, 222) -- warm white
myBeam.Parent = torchPart
-- a soft halo right in front of you, so the beam feels strong and close-up stuff is lit
local myGlow = Instance.new("PointLight")
myGlow.Range = 9
myGlow.Brightness = 0.6
myGlow.Color = myBeam.Color
myGlow.Shadows = false
myGlow.Parent = torchPart

local flashlightOn = true
local function refreshTorch()
	local character = player.Character
	local on = character ~= nil and character:GetAttribute("FlashlightOn") ~= false and not character:GetAttribute("Eaten")
	flashlightOn = on
	myBeam.Enabled, myGlow.Enabled = on, on
	myBeam.Range = D("FlashlightRange", 70)
	myBeam.Brightness = D("FlashlightBrightness", 4)
	myBeam.Angle = D("FlashlightAngle", 50)
end

-- other players' flashlights: a light on their head plus a faint beam of light in the air
local function styleOtherTorch(character)
	local head = character:FindFirstChild("Head")
	local light = head and head:FindFirstChild("Flashlight")
	if not light then
		return
	end
	local on = character:GetAttribute("FlashlightOn") ~= false and character ~= player.Character
	light.Range = D("FlashlightRange", 70)
	light.Brightness = D("FlashlightBrightness", 4)
	light.Angle = D("FlashlightAngle", 50)
	light.Color = myBeam.Color
	light.Shadows = false -- only your own torch casts shadows (keeps FPS high)
	light.Enabled = on
	local beam = head:FindFirstChild("FlashlightBeam")
	if not beam then
		local a0 = Instance.new("Attachment")
		a0.Name = "BeamStart"
		a0.Position = Vector3.new(0, 0, -0.6)
		a0.Parent = head
		local a1 = Instance.new("Attachment")
		a1.Name = "BeamEnd"
		a1.Position = Vector3.new(0, 0, -24)
		a1.Parent = head
		beam = Instance.new("Beam")
		beam.Name = "FlashlightBeam"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Width0, beam.Width1 = 0.4, 9
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.Color = ColorSequence.new(myBeam.Color)
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.82), NumberSequenceKeypoint.new(1, 1) })
		beam.Segments = 2
		beam.Parent = head
	end
	beam.Enabled = on
end

local function watchTorch(character)
	character:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
		styleOtherTorch(character)
		if character == player.Character then
			refreshTorch()
		end
	end)
	-- the head can be swapped while the avatar loads, so watch every new one
	local function hookHead(head)
		if head.Name ~= "Head" or not head:IsA("BasePart") then
			return
		end
		head.ChildAdded:Connect(function(child)
			if child.Name == "Flashlight" then
				styleOtherTorch(character)
			end
		end)
		styleOtherTorch(character)
	end
	character.ChildAdded:Connect(hookHead)
	local head = character:FindFirstChild("Head")
	if head then
		hookHead(head)
	end
	if character == player.Character then
		refreshTorch()
	end
end
local function watchPlayerTorch(other)
	other.CharacterAdded:Connect(watchTorch)
	if other.Character then
		task.spawn(watchTorch, other.Character)
	end
end
Players.PlayerAdded:Connect(watchPlayerTorch)
for _, other in Players:GetPlayers() do
	watchPlayerTorch(other)
end

RunService:BindToRenderStep("MinionFlashlight", Enum.RenderPriority.Camera.Value + 3, function()
	if flashlightOn then
		local cam = workspace.CurrentCamera
		-- held a little down and to the right, like a real torch
		torchPart.CFrame = cam.CFrame * CFrame.new(0.6, -0.5, -0.4)
	end
end)

ContextActionService:BindAction("MinionFlashlight", function(_, state)
	if state == Enum.UserInputState.Begin then
		actionRemote:FireServer("Flashlight")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.L, Enum.KeyCode.DPadUp)
ContextActionService:SetTitle("MinionFlashlight", "LIGHT")
ContextActionService:SetPosition("MinionFlashlight", UDim2.new(1, -330, 1, -230))

