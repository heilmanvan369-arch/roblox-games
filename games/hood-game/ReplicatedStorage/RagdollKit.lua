--[[
	RagdollKit  (ModuleScript)
	WHERE: ReplicatedStorage  ->  name it exactly "RagdollKit"

	You never need to edit this file. All the fun lives in the DIALS:
	while play-testing, click ReplicatedStorage > RagdollDials and
	drag the numbers in the Properties panel (under "Attributes").
	Changes apply to the very next ragdoll, no restart needed.

	Type a preset name into the "Preset" attribute to load a whole
	combo at once: WetNoodle, BowlingPin, CartoonLaunch, BouncyCastle,
	Faceplant, Default.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RagdollKit = {}

-- What each dial means, in plain English
RagdollKit.DEFAULT_DIALS = {
	Floppiness = 0.6, -- 0 = stiff mannequin, 1 = wet noodle
	Bounciness = 0.3, -- 0 = thud, 1 = rubber ball
	Heaviness = 1, -- 0.3 = floaty, 3 = sack of bricks
	FlingPower = 40, -- how hard you get launched (0 = just collapse)
	FlingUp = 0.5, -- 0 = shoved straight back, 1 = rocket straight up
	SpinPower = 8, -- how much you tumble in the air
	GetUpAfter = 3, -- seconds before standing back up (0 = stay down)
	RagdollOnDeath = true, -- go floppy when you die
	BoneBreakSpeed = 45, -- how hard a limb has to slam into something to snap (lower = more broken bones)
	BrokenFloppiness = 165, -- how far a broken limb can bend (degrees). 165 = horribly
	Preset = "Default", -- type a preset name here to load it
}

RagdollKit.PRESETS = {
	Default = {},
	WetNoodle = { Floppiness = 1, Bounciness = 0.1, Heaviness = 0.6, FlingPower = 25, FlingUp = 0.4, SpinPower = 3 },
	BowlingPin = { Floppiness = 0.1, Bounciness = 0.4, Heaviness = 2, FlingPower = 60, FlingUp = 0.2, SpinPower = 20 },
	CartoonLaunch = { Floppiness = 0.8, Bounciness = 0.5, Heaviness = 0.5, FlingPower = 140, FlingUp = 0.9, SpinPower = 25, GetUpAfter = 5 },
	BouncyCastle = { Floppiness = 0.7, Bounciness = 1, Heaviness = 0.4, FlingPower = 50, FlingUp = 0.8, SpinPower = 6 },
	Faceplant = { Floppiness = 0.5, Bounciness = 0, Heaviness = 3, FlingPower = 15, FlingUp = 0, SpinPower = 0 },
}

local DIALS_NAME = "RagdollDials"
local REMOTE_NAME = "RagdollRequest"

local function lerp(a, b, t)
	return a + (b - a) * math.clamp(t, 0, 1)
end

-- The dials folder (created by the server the first time)
function RagdollKit.GetDialsFolder()
	return ReplicatedStorage:WaitForChild(DIALS_NAME)
end

function RagdollKit.GetDials(overrides)
	local folder = ReplicatedStorage:FindFirstChild(DIALS_NAME)
	local dials = {}
	for name, default in RagdollKit.DEFAULT_DIALS do
		local value = folder and folder:GetAttribute(name)
		if value == nil then
			value = default
		end
		dials[name] = value
	end
	if overrides then
		for name, value in overrides do
			dials[name] = value
		end
	end
	return dials
end

function RagdollKit.ApplyPreset(presetName)
	local preset = RagdollKit.PRESETS[presetName]
	if not preset then
		warn("[RagdollKit] No preset called '" .. tostring(presetName) .. "'")
		return
	end
	local folder = ReplicatedStorage:FindFirstChild(DIALS_NAME)
	for name, default in RagdollKit.DEFAULT_DIALS do
		if name ~= "Preset" then
			local value = preset[name]
			if value == nil then
				value = default
			end
			folder:SetAttribute(name, value)
		end
	end
end

-- Launch every body part. Runs wherever the character's physics lives
-- (the player's own computer for players, the server for NPCs).
function RagdollKit.Fling(character, dials, direction)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local back = direction or -root.CFrame.LookVector
	back = Vector3.new(back.X, 0, back.Z)
	if back.Magnitude < 0.01 then
		-- lying flat already (facing up or down): pick a random sideways push, never into the floor
		local angle = math.random() * math.pi * 2
		back = Vector3.new(math.cos(angle), 0, math.sin(angle))
	end
	local launch = (back.Unit * (1 - dials.FlingUp) + Vector3.yAxis * dials.FlingUp)
	if launch.Magnitude > 0 then
		launch = launch.Unit * dials.FlingPower
	end
	local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * dials.SpinPower
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.AssemblyLinearVelocity = launch
			part.AssemblyAngularVelocity = spin
		end
	end
end

------------------------------------------------------------------
-- Server-only below
------------------------------------------------------------------

local saved = setmetatable({}, { __mode = "k" }) -- [character] = { motors, parts, requiresNeck, sockets }

-- Fires (character, limbPart) when a bone snaps
RagdollKit.BoneBroken = Instance.new("BindableEvent")

-- Realistic joint limits, like a real body (knees and elbows only bend one way)
local function setJointLimits(socket, jointName, floppiness, broken)
	socket.LimitsEnabled = true
	socket.TwistLimitsEnabled = true
	if broken then
		local flop = RagdollKit.GetDials().BrokenFloppiness
		socket.UpperAngle = flop
		socket.TwistLowerAngle = -flop
		socket.TwistUpperAngle = flop
		socket.MaxFrictionTorque = 0
		return
	end
	socket.MaxFrictionTorque = lerp(60, 0, floppiness)
	if jointName:find("Knee") then
		socket.UpperAngle = 8
		socket.TwistLowerAngle = -lerp(100, 140, floppiness)
		socket.TwistUpperAngle = 5
	elseif jointName:find("Elbow") then
		socket.UpperAngle = 8
		socket.TwistLowerAngle = -5
		socket.TwistUpperAngle = lerp(100, 140, floppiness)
	elseif jointName:find("Neck") then
		socket.UpperAngle = lerp(10, 45, floppiness)
		socket.TwistLowerAngle = -lerp(10, 60, floppiness)
		socket.TwistUpperAngle = lerp(10, 60, floppiness)
	elseif jointName:find("Waist") then
		-- the player's spine: bends and twists a lot more now
		socket.UpperAngle = lerp(25, 60, floppiness)
		socket.TwistLowerAngle = -lerp(15, 45, floppiness)
		socket.TwistUpperAngle = lerp(15, 45, floppiness)
	elseif jointName:find("Spine") then
		-- minion spines have several of these, so the whole body curls and folds
		socket.UpperAngle = lerp(20, 45, floppiness)
		socket.TwistLowerAngle = -lerp(10, 35, floppiness)
		socket.TwistUpperAngle = lerp(10, 35, floppiness)
		socket.MaxFrictionTorque = lerp(30, 0, floppiness)
	elseif jointName:find("Ankle") or jointName:find("Wrist") then
		socket.UpperAngle = lerp(10, 35, floppiness)
		socket.TwistLowerAngle = -10
		socket.TwistUpperAngle = 10
	elseif jointName:find("Shoulder") then
		socket.UpperAngle = lerp(45, 110, floppiness)
		socket.TwistLowerAngle = -lerp(20, 80, floppiness)
		socket.TwistUpperAngle = lerp(20, 80, floppiness)
	elseif jointName:find("Hip") then
		socket.UpperAngle = lerp(30, 85, floppiness)
		socket.TwistLowerAngle = -lerp(10, 45, floppiness)
		socket.TwistUpperAngle = lerp(10, 45, floppiness)
	else
		socket.UpperAngle = lerp(15, 100, floppiness)
		socket.TwistLowerAngle = -lerp(5, 90, floppiness)
		socket.TwistUpperAngle = lerp(5, 90, floppiness)
	end
end

local function crackPopup(part)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 40)
	gui.StudsOffset = Vector3.new(0, 1.5, 0)
	gui.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "CRACK!"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.fromRGB(255, 245, 220)
	label.TextStrokeColor3 = Color3.fromRGB(120, 0, 0)
	label.TextStrokeTransparency = 0
	label.Rotation = math.random(-15, 15)
	label.Parent = gui
	gui.Parent = part
	game:GetService("Debris"):AddItem(gui, 0.9)
end

-- Snap a limb: its joint goes floppy for good (until respawn)
function RagdollKit.BreakBone(character, limb)
	if limb:GetAttribute("BoneBroken") then
		return
	end
	limb:SetAttribute("BoneBroken", true)
	character:SetAttribute("BonesBroken", (character:GetAttribute("BonesBroken") or 0) + 1)
	local state = saved[character]
	local socket = state and state.sockets[limb]
	if socket then
		setJointLimits(socket, socket.Name, 1, true)
	end
	crackPopup(limb)
	RagdollKit.BoneBroken:Fire(character, limb)
end

-- Watch ragdolls for hard impacts: a limb that suddenly stops fast = broken bone
local boneLoop = false
local function startBoneLoop()
	if boneLoop then
		return
	end
	boneLoop = true
	RunService.Heartbeat:Connect(function()
		local threshold = RagdollKit.GetDials().BoneBreakSpeed
		local now = os.clock()
		for character, state in saved do
			if not character.Parent or now - state.startedAt < 0.15 then
				continue
			end
			-- players' speeds arrive over the internet and jump around, so they need a much harder slam
			local isPlayer = Players:GetPlayerFromCharacter(character) ~= nil
			local limit = isPlayer and threshold * 1.6 or threshold
			for limb in state.sockets do
				if not limb.Parent then
					continue
				end
				local speed = limb.AssemblyLinearVelocity.Magnitude
				local before = state.lastSpeed[limb]
				state.lastSpeed[limb] = speed
				-- slowing down this much in one frame means it slammed into something
				if before and before < 250 and before - speed > limit then
					RagdollKit.BreakBone(character, limb)
				end
			end
		end
	end)
end

local function isRootMotor(motor)
	return motor.Name == "RootJoint" or motor.Name == "Root"
end

function RagdollKit.IsRagdolled(character)
	return character:GetAttribute("Ragdolled") == true
end

function RagdollKit.Ragdoll(character, overrides, direction)
	assert(RunService:IsServer(), "RagdollKit.Ragdoll must be called from a server Script")
	if RagdollKit.IsRagdolled(character) then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local dials = RagdollKit.GetDials(overrides)
	local state = { motors = {}, parts = {}, requiresNeck = humanoid.RequiresNeck, sockets = {}, lastSpeed = {}, startedAt = os.clock() }
	startBoneLoop()
	saved[character] = state
	humanoid.RequiresNeck = false
	-- tell the player's computer FIRST, so it goes limp in the same moment the joints let go
	-- (otherwise the character fights to stand up for a split second and jitters)
	if direction then
		character:SetAttribute("RagdollDirection", direction)
	end
	-- the player's computer reads these to do the launch
	character:SetAttribute("RagdollFling", Vector3.new(dials.FlingPower, dials.FlingUp, dials.SpinPower))
	character:SetAttribute("Ragdolled", true)

	local jointsFolder = Instance.new("Folder")
	jointsFolder.Name = "RagdollJoints"
	jointsFolder.Parent = character

	for _, motor in character:GetDescendants() do
		-- older avatars use Motor6D joints, newer ones use AnimationConstraints; handle both
		local part0, part1, c0, c1
		if motor:IsA("Motor6D") then
			part0, part1, c0, c1 = motor.Part0, motor.Part1, motor.C0, motor.C1
		elseif motor:IsA("AnimationConstraint") and motor.Attachment0 and motor.Attachment1 then
			part0, part1 = motor.Attachment0.Parent, motor.Attachment1.Parent
			c0, c1 = motor.Attachment0.CFrame, motor.Attachment1.CFrame
			if not (part0 and part0:IsA("BasePart") and part1 and part1:IsA("BasePart")) then
				part0 = nil
			end
		end
		if part0 and part1 and not isRootMotor(motor) then
			local a0 = Instance.new("Attachment")
			a0.Name = "RagdollA0"
			a0.CFrame = c0
			a0.Parent = part0
			local a1 = Instance.new("Attachment")
			a1.Name = "RagdollA1"
			a1.CFrame = c1
			a1.Parent = part1

			local socket = Instance.new("BallSocketConstraint")
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.Name = motor.Name
			setJointLimits(socket, motor.Name, dials.Floppiness, part1:GetAttribute("BoneBroken"))
			socket.Parent = jointsFolder
			state.sockets[part1] = socket

			local noCollide = Instance.new("NoCollisionConstraint")
			noCollide.Part0 = part0
			noCollide.Part1 = part1
			noCollide.Parent = jointsFolder

			table.insert(state.motors, motor)
			motor.Enabled = false
		end
	end

	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and not part:FindFirstAncestorOfClass("Accessory") then
			state.parts[part] = { CanCollide = part.CanCollide, Physical = part.CustomPhysicalProperties }
			part.CanCollide = part.Name ~= "HumanoidRootPart"
			part.CustomPhysicalProperties = PhysicalProperties.new(
				0.7 * dials.Heaviness, -- density
				0.5, -- friction
				dials.Bounciness, -- elasticity
				1,
				dials.Bounciness > 0.5 and 100 or 1 -- bouncy beats the floor
			)
		end
	end

	humanoid.AutoRotate = false

	local player = Players:GetPlayerFromCharacter(character)
	if not player then -- NPC: the server moves it
		-- limbs become separate pieces, keep them all simulated by the server
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") and not part.Anchored then
				pcall(part.SetNetworkOwner, part, nil)
			end
		end
		if humanoid.Health > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end
		RagdollKit.Fling(character, dials, direction)
	end

	if dials.GetUpAfter > 0 and humanoid.Health > 0 then
		task.delay(dials.GetUpAfter, function()
			-- only stand up if this is still the same ragdoll
			if saved[character] == state and character.Parent and humanoid.Health > 0 then
				RagdollKit.Unragdoll(character)
			end
		end)
	end
end

function RagdollKit.Unragdoll(character)
	assert(RunService:IsServer(), "RagdollKit.Unragdoll must be called from a server Script")
	local state = saved[character]
	if not state then
		return
	end
	saved[character] = nil

	local jointsFolder = character:FindFirstChild("RagdollJoints")
	if jointsFolder then
		jointsFolder:Destroy()
	end
	for _, item in character:GetDescendants() do
		if item:IsA("Attachment") and (item.Name == "RagdollA0" or item.Name == "RagdollA1") then
			item:Destroy()
		end
	end
	for _, motor in state.motors do
		motor.Enabled = true
	end
	for part, original in state.parts do
		if part.Parent then
			part.CanCollide = original.CanCollide
			part.CustomPhysicalProperties = original.Physical
		end
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.RequiresNeck = state.requiresNeck
		humanoid.AutoRotate = true
		if not Players:GetPlayerFromCharacter(character) then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	character:SetAttribute("RagdollDirection", nil)
	character:SetAttribute("RagdollFling", nil)
	character:SetAttribute("Ragdolled", false)
end

-- Called once by RagdollServer
function RagdollKit.SetupServer()
	local folder = ReplicatedStorage:FindFirstChild(DIALS_NAME)
	if not folder then
		folder = Instance.new("Configuration")
		folder.Name = DIALS_NAME
		folder.Parent = ReplicatedStorage
	end
	for name, default in RagdollKit.DEFAULT_DIALS do
		if folder:GetAttribute(name) == nil then
			folder:SetAttribute(name, default)
		end
	end
	folder:GetAttributeChangedSignal("Preset"):Connect(function()
		local name = folder:GetAttribute("Preset")
		if RagdollKit.PRESETS[name] then
			RagdollKit.ApplyPreset(name)
			print("[RagdollKit] Loaded preset: " .. name)
		end
	end)

	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = REMOTE_NAME
		remote.Parent = ReplicatedStorage
	end
	return folder, remote
end

-- A melee hit on a server-run body (NPCs): instead of flying, it crumbles where it
-- stands. The legs give, the chest tips over the way it was hit (with a little turn),
-- and it grips the floor so it doesn't slide. Call it right after Ragdoll.
function RagdollKit.Crumble(character, direction, turn)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.zAxis
	local parts, saved = {}, {}
	for _, p in character:GetDescendants() do
		if p:IsA("BasePart") and not p.Anchored then
			table.insert(parts, p)
			saved[p] = p.CustomPhysicalProperties
			p.CustomPhysicalProperties = PhysicalProperties.new(0.9, 2, 0, 100, 1) -- grippy, no bounce
		end
	end
	task.defer(function()
		for _, p in parts do
			if p.Parent then
				p.AssemblyLinearVelocity = flat * 3 + Vector3.new(0, -7, 0)
			end
		end
		-- knees fold back, the spine tips over toward the hit
		for _, name in { "LeftLowerLeg", "RightLowerLeg" } do
			local leg = character:FindFirstChild(name)
			if leg then
				leg.AssemblyLinearVelocity += -flat * 5
			end
		end
		local chest = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
		if chest then
			chest.AssemblyAngularVelocity = Vector3.yAxis:Cross(flat) * 5 + Vector3.yAxis * (turn or 0)
		end
	end)
	-- soak up the leftover motion so it settles in place
	task.spawn(function()
		local stop = os.clock() + 0.8
		while os.clock() < stop do
			RunService.Heartbeat:Wait()
			for _, p in parts do
				if p.Parent then
					local v = p.AssemblyLinearVelocity
					p.AssemblyLinearVelocity = Vector3.new(v.X * 0.86, math.min(v.Y, 2), v.Z * 0.86)
				end
			end
		end
		task.wait(2.5)
		for p, props in saved do
			if p.Parent then
				p.CustomPhysicalProperties = props
			end
		end
	end)
end

return RagdollKit
