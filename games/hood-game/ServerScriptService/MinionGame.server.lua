--[[
	MinionGame  (Script)
	WHERE: ServerScriptService

	The whole game: purple minions chase players through the store,
	smash through walls/windows/ceilings, and either EAT you (15% chance)
	or EXPLODE into you. Players search cushions, drawers and pillows for
	hidden blasters, headshot minions, and kick them through walls.
	The faster you're running, the harder you kick.

	DIALS: while play-testing, click ReplicatedStorage > MinionDials and
	change the numbers in Properties > Attributes. To keep your changes,
	right-click MinionDials > Copy, stop, then right-click ReplicatedStorage > Paste Into.

	Needs: RagdollKit, BreakKit (ReplicatedStorage), RagdollServer
	(ServerScriptService), and a Store built with StoreBuilder.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))

------------------------------------------------------------------
-- DIALS (plain-English game feel)
------------------------------------------------------------------

local DEFAULT_DIALS = {
	-- minions
	MinionSpeed = 24, -- chasing speed (players walk at 16, sprint up to 30)
	ChargeSpeed = 32, -- full sprint when they get close to you
	ChargeRange = 30, -- how close (studs) before they start charging
	SpeedVariety = 0.15, -- 0.15 = each minion is up to 15% faster or slower than the rest
	MinionHealth = 60,
	MinionSize = 1,
	MaxMinions = 24,
	WalkSmash = 60, -- how hard a minion hits a wall just by walking into it
	StumbleChance = 0.25, -- chance a minion trips after smashing something
	LeapPower = 1, -- how high minions jump to reach upstairs players
	-- minion route finding
	SmartPaths = 1, -- 1 = minions plan routes through doors and halls, 0 = straight lines only
	FlankChance = 0.5, -- how many minions try to come at you from the side instead of head-on
	ChaosChance = 0.08, -- chance per second a minion does something dumb (random detour)
	CeilingPatience = 5, -- seconds a minion must be stuck below you before it smashes the ceiling
	MansionRush = 1, -- 1 = the first mansion wave bulldozes straight to the middle of the house, 0 = off
	-- flashlight + darkness
	Darkness = 0.85, -- 0 = normal night, 1 = pitch black (you need your flashlight)
	FlashlightRange = 70,
	FlashlightBrightness = 4,
	FlashlightAngle = 50, -- how wide the beam is (degrees)
	-- anti-clipping
	MaxRagdollSpeed = 150, -- flying minions never go faster than this (stops them tunnelling through walls)
	WaddleAmount = 1, -- body bounce: 0 = robot, 2 = maximum silly
	Craziness = 1.4, -- arm flailing + head shaking: 0 = calm, 2 = completely unhinged
	-- performance
	ShadowLights = 4, -- how many nearby lamps cast real shadows on your screen (more = prettier, slower)
	MinionShadows = 1, -- 1 = minions cast shadows, 0 = they don't (faster with big waves)
	-- minion attacks
	HitDamage = 25, -- 25 = you survive 3 hits, the 4th one gets you
	HitFling = 45, -- how far a minion running through you launches you
	ChargeThrough = 18, -- extra speed the minion keeps as it bursts through you
	SplatLifetime = 30, -- seconds a green body splat stays on the wall/floor
	EatChance = 0.15, -- 0.15 = 15% chance to get eaten whole, at any health
	HitCooldown = 1.2, -- seconds of safety after being hit
	-- guns
	GunsPerRound = 3,
	MagsPerRound = 12, -- spare magazines hidden around the map
	MagSize = 8, -- bullets per magazine
	GunSpareAmmo = 8, -- spare bullets that come with each blaster you find
	ReloadTime = 1.2,
	HeadshotKillChance = 0.9, -- headshots kill this often
	HeadshotDamage = 50, -- damage when a headshot doesn't kill
	BodyDamage = 20,
	HeadshotFling = 10, -- body push from a headshot (small = they just drop backwards)
	HeadWhip = 32, -- how hard a headshot snaps the head back
	BodyFling = 14,
	BulletPower = 30, -- bullets smash glass (20) but not walls (55)
	-- kicks
	KickBase = 34, -- kick power when standing still
	KickMomentum = 2, -- extra kick power per unit of running speed
	KickRange = 7,
	KickDamage = 10, -- kicks hurt but can never knock a minion out
	KickGetUp = 2.5, -- seconds a kicked minion stays down
	KickWindup = 0.1, -- seconds from pressing F to the foot connecting
	KickBodyShare = 0.7, -- how much of the kick the whole body gets
	KickLimbShare = 1.3, -- how much the exact body part you hit gets (higher = floppier, Paint the Town Red style)
	BodySlam = 22, -- a flying ragdoll this fast knocks over the minions it crashes into
	SprintSpeed = 30, -- top speed after building momentum
	SprintBuild = 8, -- how fast momentum builds
	FallRagdollTime = 1.1, -- falling longer than this makes you faceplant
	-- stealth
	ViewRange = 90, -- how far minions can see
	ViewAngle = 130, -- how wide their eye sees (degrees)
	DetectSpeed = 1.6, -- how fast they notice you when you're in plain sight
	StandVisibility = 1, -- how visible you are standing
	CrouchVisibility = 0.5, -- ...crouching (C)
	ProneVisibility = 0.25, -- ...lying down (Z)
	MovingVisibility = 0.35, -- extra visibility while moving
	ForgetTime = 5, -- seconds a minion keeps hunting after losing sight of you
	ShotNoise = 70, -- how far away minions hear a gunshot
	SprintNoise = 18, -- how far away they hear you running
	SmashNoise = 35, -- how far away they hear things breaking
	-- broken bones
	BoneDamage = 6, -- damage per broken bone (never finishes off a player)
	LimpPerLeg = 0.18, -- each broken leg makes you this much slower
	-- rounds
	WaveCount = 5,
	WaveSize = 3,
	WaveGrowth = 2, -- extra minions each wave
	WaveTime = 45, -- seconds before the next wave comes anyway
	Intermission = 20, -- seconds to explore and search before the minions arrive
	-- lobby defaults (players change these in the lobby before each round)
	MinionsPerRound = 25,
	RoundTime = 240, -- seconds: survive this long and you win
	-- melee weapons
	BatsPerRound = 0, -- baseball bats lying around the map (0: the bat is bought from the manager's store)
	BatPower = 55, -- how hard a bat swing launches a minion
	BatDamage = 25,
	KnockoutChance = 0.15, -- 0.15 = 15% chance a bat or chair hit knocks a minion out cold
	ChairPower = 70, -- chairs hit harder but break
	ChairDamage = 34,
	ChairHits = 3, -- a chair falls apart after this many hits
	-- feel
	Gravity = 125, -- normal Roblox is 196. Lower = floatier, slower, more dramatic ragdolls
	DramaPower = 60, -- hits at least this hard get the slow-motion impact effect
}

local dialsFolder = ReplicatedStorage:FindFirstChild("MinionDials")
if not dialsFolder then
	dialsFolder = Instance.new("Configuration")
	dialsFolder.Name = "MinionDials"
	dialsFolder.Parent = ReplicatedStorage
end
for name, default in DEFAULT_DIALS do
	if dialsFolder:GetAttribute(name) == nil then
		dialsFolder:SetAttribute(name, default)
	end
end
local function D(name)
	local value = dialsFolder:GetAttribute(name)
	if value == nil then
		value = DEFAULT_DIALS[name]
	end
	return value
end

------------------------------------------------------------------
-- Setup
------------------------------------------------------------------

BreakKit.SetupServer()
RagdollKit.SetupServer()

local function makeRemote(name)
	local remote = ReplicatedStorage:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = ReplicatedStorage
	end
	return remote
end
local actionRemote = makeRemote("MinionAction") -- client -> server: "Shoot", "Kick", "Fell"
-- HOOD: lets HoodGame know what each bullet hit
local shotHook = ServerStorage:FindFirstChild("ShotHit") or Instance.new("BindableEvent")
shotHook.Name = "ShotHit"
shotHook.Parent = ServerStorage
local function hoodMode()
	return D("HoodMode") == 1
end
local notifyRemote = makeRemote("MinionNotify") -- server -> client: popup text
local gunFxRemote = makeRemote("GunFx") -- server -> clients: shots and reloads to animate
local searchRemote = makeRemote("MinionSearch") -- server -> clients: a spot was searched

local gameState = ReplicatedStorage:FindFirstChild("GameState") or Instance.new("Configuration")
gameState.Name = "GameState"
gameState.Parent = ReplicatedStorage
local function setStatus(text)
	gameState:SetAttribute("Status", text)
end

local minionsFolder = workspace:FindFirstChild("Minions") or Instance.new("Folder")
minionsFolder.Name = "Minions"
minionsFolder.Parent = workspace

Players.CharacterAutoLoads = false

-- heavier, floatier, more dramatic physics
workspace.Gravity = D("Gravity")
dialsFolder:GetAttributeChangedSignal("Gravity"):Connect(function()
	workspace.Gravity = D("Gravity")
end)

local lobbyRemote = makeRemote("LobbyAction") -- client -> server: lobby settings and START
gameState:SetAttribute("Phase", "Lobby")
gameState:SetAttribute("Map", "Store")
gameState:SetAttribute("MinionsPerRound", D("MinionsPerRound"))
gameState:SetAttribute("RoundTime", D("RoundTime"))

local function notify(player, text)
	notifyRemote:FireClient(player, text)
end

local function getCharacter(part)
	local model = part and part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return model
		end
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function isAlive(character)
	local humanoid = character and character.Parent and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and not character:GetAttribute("Eaten")
end

-- green body splats left behind when a minion runs through someone
local function splatsFolder()
	local folder = workspace:FindFirstChild("Splats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Splats"
		folder.Parent = workspace
	end
	return folder
end

local function popup(part, text, color)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Parent = part
	Debris:AddItem(gui, 1.2)
end

------------------------------------------------------------------
-- The map (reset every round so everything is smashable again)
------------------------------------------------------------------

local mapTemplates = {}
local MAP_BUILDERS = { Store = "Build", Mansion = "BuildMansion" }

local function getBuilder()
	local module = ReplicatedStorage:FindFirstChild("StoreBuilder")
	return module and require(module)
end

-- the hand-editable maps: tucked away on the server during the game, so they don't
-- show up twice or get sent to every player's computer (faster joins, better FPS)
local mapsFolder = ReplicatedStorage:FindFirstChild("Maps") or workspace:FindFirstChild("Maps")
-- a single map dragged straight into Workspace to edit counts too
for _, name in { "Store", "Mansion" } do
	local loose = workspace:FindFirstChild(name)
	if loose and loose:GetAttribute("Map") == name then
		if not mapsFolder then
			mapsFolder = Instance.new("Folder")
			mapsFolder.Name = "Maps"
		end
		local existing = mapsFolder:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
		loose.Parent = mapsFolder
	end
end
if mapsFolder then
	mapsFolder.Parent = ServerStorage
end

local function resetMap(mapName)
	mapName = MAP_BUILDERS[mapName] and mapName or "Store"
	local template = mapTemplates[mapName]
	if not template then
		local current = workspace:FindFirstChild("Store")
		local store
		-- maps you built or edited by hand live in ReplicatedStorage > Maps (or Workspace > Maps)
		local editable = mapsFolder and mapsFolder:FindFirstChild(mapName)
		if editable then
			store = editable:Clone()
		elseif current and (current:GetAttribute("Map") or "Store") == mapName then
			store = current
		else
			local builder = getBuilder()
			if not builder then
				warn("[MinionGame] No StoreBuilder found!")
				return false
			end
			store = builder[MAP_BUILDERS[mapName]]()
		end
		store:SetAttribute("Map", mapName)
		template = store:Clone()
		template.Name = "MapTemplate_" .. mapName
		template.Parent = ServerStorage
		mapTemplates[mapName] = template
	end
	local old = workspace:FindFirstChild("Store")
	if old then
		old:Destroy()
	end
	workspace.Debris:ClearAllChildren()
	splatsFolder():ClearAllChildren()
	for _, child in workspace:GetChildren() do
		if child:IsA("Tool") then
			child:Destroy() -- dropped guns and bats from last round
		end
	end
	local map = template:Clone()
	map.Name = "Store"
	-- tell the route planner minions may barge through doors (and, if it's worth it, windows)
	for _, part in map:GetDescendants() do
		if part:IsA("BasePart") then
			local label = CollectionService:HasTag(part, "Door") and "Door" or (BreakKit.KindOf(part) == "Glass" and "Window")
			if label and not part:FindFirstChildOfClass("PathfindingModifier") then
				local modifier = Instance.new("PathfindingModifier")
				modifier.Label = label
				modifier.PassThrough = true
				modifier.Parent = part
			end
		end
	end
	map.Parent = workspace
	return true
end

-- Doors swing open with a prompt (or get kicked off their hinges)
local function setupDoors()
	-- HOOD: doors open with E like the store map, and you can still kick them down (HoodGame)
	for _, door in CollectionService:GetTagged("Door") do
		if not door:IsDescendantOf(workspace) or door:FindFirstChild("DoorPrompt") then
			continue
		end
		-- the pizzeria's doors are whole models PizzaShift swings itself: a second "Open" prompt
		-- here would fight it (one would turn just the panel, the other the whole door)
		if door.Parent and door.Parent.Name == "DoorParts" then
			continue
		end
		local closed = door.CFrame
		local hinge = CFrame.new(-door.Size.X / 2, 0, 0)
		local opened = closed * hinge * CFrame.Angles(0, math.rad(100), 0) * hinge:Inverse()
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DoorPrompt"
		prompt.ActionText = "Open"
		prompt.ObjectText = "Door"
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = door
		door:SetAttribute("ClosedCF", closed)
		door:SetAttribute("OpenCF", opened)
		door:SetAttribute("DoorOpen", false)
		local isOpen, token = false, 0
		prompt.Triggered:Connect(function(player)
			isOpen = not isOpen
			token += 1
			local mine = token
			prompt.ActionText = isOpen and "Close" or "Open"
			-- in the mansion, doors always swing AWAY from whoever opens them
			local map = door:FindFirstAncestor("Store")
			local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if isOpen and root and map and map:GetAttribute("Map") == "Mansion" then
				local side = (root.Position - closed.Position):Dot(closed.LookVector) > 0 and -1 or 1
				opened = closed * hinge * CFrame.Angles(0, math.rad(100) * side, 0) * hinge:Inverse()
				door:SetAttribute("OpenCF", opened)
			end
			-- every player's screen swings the door smoothly (MinionClient);
			-- the server moves it once the swing is done, so nothing is sent every frame
			door:SetAttribute("DoorOpen", isOpen)
			task.delay(0.5, function()
				if mine == token and door.Parent then
					door.CFrame = isOpen and opened or closed
				end
			end)
		end)
	end
end

------------------------------------------------------------------
-- Hidden guns
------------------------------------------------------------------

local EMPTY_FINDS = {
	"Just crumbs...",
	"A very old french fry.",
	"Lint. So much lint.",
	"A TV remote! ...no gun though.",
	"Nothing. The minions are coming.",
	"A sock. Why is there a sock?",
	"Loose change! Useless right now.",
}
local AUTO_SPOT_WORDS = { "Cushion", "Pillow", "Drawer" }

local GUN_ORANGE = Color3.fromRGB(255, 140, 40)
local GUN_BLACK = Color3.fromRGB(32, 32, 36)

local function gunPart(tool, name, size, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.Massless = true
	part.Parent = tool
	return part
end

local function weldTo(base, part, offset)
	part.CFrame = base.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = part
	weld.Parent = part
end

local function makeBlaster()
	local tool = Instance.new("Tool")
	tool.Name = "Couch Blaster"
	tool.ToolTip = "Click to shoot, R to reload. Aim for the eye!"
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(0, -0.6, 0.45)
	tool:SetAttribute("MinionGun", true)
	tool:SetAttribute("Ammo", D("MagSize"))
	tool:SetAttribute("MagSize", D("MagSize"))

	-- the frame you hold
	local handle = gunPart(tool, "Handle", Vector3.new(0.4, 0.5, 1.6), GUN_ORANGE)
	handle.CanCollide = true
	handle.Massless = false
	local grip = gunPart(tool, "Grip", Vector3.new(0.36, 1, 0.55), GUN_BLACK)
	weldTo(handle, grip, CFrame.new(0, -0.6, 0.45) * CFrame.Angles(math.rad(-12), 0, 0))
	local mag = gunPart(tool, "Mag", Vector3.new(0.28, 0.5, 0.4), Color3.fromRGB(60, 60, 66), Enum.Material.Metal)
	weldTo(handle, mag, CFrame.new(0, -1.05, 0.55) * CFrame.Angles(math.rad(-12), 0, 0))
	local barrel = gunPart(tool, "Barrel", Vector3.new(0.18, 0.18, 0.3), GUN_BLACK, Enum.Material.Metal)
	weldTo(handle, barrel, CFrame.new(0, 0.36, -0.95))
	local guard = gunPart(tool, "Trigger Guard", Vector3.new(0.12, 0.08, 0.5), GUN_BLACK)
	weldTo(handle, guard, CFrame.new(0, -0.45, 0.05))

	-- the slide moves on a joint so it can kick back when you fire
	local slide = gunPart(tool, "Slide", Vector3.new(0.44, 0.32, 1.7), GUN_BLACK, Enum.Material.Metal)
	local joint = Instance.new("Motor6D")
	joint.Name = "SlideJoint"
	joint.Part0 = handle
	joint.Part1 = slide
	joint.C0 = CFrame.new(0, 0.38, -0.05)
	slide.CFrame = handle.CFrame * joint.C0
	joint.Parent = handle
	local sight = gunPart(tool, "Sight", Vector3.new(0.08, 0.1, 0.1), GUN_ORANGE)
	weldTo(slide, sight, CFrame.new(0, 0.2, -0.75))

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.36, -1.15)
	muzzle.Parent = handle
	local port = Instance.new("Attachment")
	port.Name = "EjectPort"
	port.Position = Vector3.new(0.24, 0.1, -0.1)
	port.Parent = slide
	return tool
end

------------------------------------------------------------------
-- The 24 guns (ReplicatedStorage > Weapons): models from ServerStorage > GunModels, and
-- attachments you can see on them
------------------------------------------------------------------

local Weapons = require(ReplicatedStorage:WaitForChild("Weapons"))
local gunModels = ServerStorage:FindFirstChild("GunModels")

local function attachmentsOf(tool)
	local t = {}
	for _, slot in Weapons.SlotOrder do
		local a = tool:GetAttribute("Att_" .. slot)
		if a then
			t[slot] = a
		end
	end
	return t
end
local function gunStats(tool)
	return Weapons.Stats(tool:GetAttribute("WeaponId") or "CouchBlaster", attachmentsOf(tool))
end

-- the attachment parts, welded to the handle at the gun's mount points
local function attPart(model, handle, name, size, offset, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Metal
	if shape then
		p.Shape = shape
	end
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow = false, false, false, true, false
	p.CFrame = handle.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = handle, p
	w.Parent = p
	p.Parent = model
	return p
end
local function buildAttachmentParts(tool)
	local handle = tool:FindFirstChild("Handle")
	if not handle then
		return
	end
	local old = tool:FindFirstChild("Attachments")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Attachments"
	local top = tool:GetAttribute("MountTop") or Vector3.new(0, 0.55, -0.5)
	local under = tool:GetAttribute("MountUnder") or Vector3.new(0, 0.05, -0.9)
	local side = tool:GetAttribute("MountSide") or Vector3.new(0.25, 0.36, -0.7)
	local muzzle = tool:GetAttribute("MountMuzzle") or Vector3.new(0, 0.36, -1.15)
	local BLACK, CYL = Color3.fromRGB(28, 28, 30), Enum.PartType.Cylinder
	local along = CFrame.Angles(0, math.rad(90), 0)
	local atts = attachmentsOf(tool)
	if atts.Sight == "RedDot" then
		attPart(model, handle, "RedDot", Vector3.new(0.22, 0.22, 0.35), CFrame.new(top + Vector3.new(0, 0.12, 0)), BLACK)
		attPart(model, handle, "Dot", Vector3.new(0.05, 0.05, 0.02), CFrame.new(top + Vector3.new(0, 0.15, 0.1)), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
	elseif atts.Sight == "Holo" then
		attPart(model, handle, "Holo", Vector3.new(0.3, 0.12, 0.45), CFrame.new(top + Vector3.new(0, 0.07, 0)), BLACK)
		local glass = attPart(model, handle, "HoloGlass", Vector3.new(0.28, 0.24, 0.04), CFrame.new(top + Vector3.new(0, 0.25, -0.18)), Color3.fromRGB(120, 200, 255), Enum.Material.Glass)
		glass.Transparency = 0.5
	elseif atts.Sight == "Scope4x" then
		attPart(model, handle, "Scope", Vector3.new(1.3, 0.26, 0.26), CFrame.new(top + Vector3.new(0, 0.2, 0)) * along, BLACK, Enum.Material.Metal, CYL)
		attPart(model, handle, "ScopeMount", Vector3.new(0.12, 0.12, 0.5), CFrame.new(top + Vector3.new(0, 0.05, 0)), BLACK)
	end
	if atts.Muzzle == "Suppressor" then
		attPart(model, handle, "Suppressor", Vector3.new(1.0, 0.22, 0.22), CFrame.new(muzzle + Vector3.new(0, 0, -0.5)) * along, BLACK, Enum.Material.Metal, CYL)
	elseif atts.Muzzle == "Compensator" then
		attPart(model, handle, "Compensator", Vector3.new(0.32, 0.24, 0.24), CFrame.new(muzzle + Vector3.new(0, 0, -0.16)) * along, Color3.fromRGB(60, 60, 64), Enum.Material.Metal, CYL)
	end
	if atts.Grip == "VertGrip" then
		attPart(model, handle, "VertGrip", Vector3.new(0.16, 0.5, 0.2), CFrame.new(under + Vector3.new(0, -0.25, 0)), BLACK, Enum.Material.SmoothPlastic)
	elseif atts.Grip == "AngledGrip" then
		attPart(model, handle, "AngledGrip", Vector3.new(0.16, 0.3, 0.45), CFrame.new(under + Vector3.new(0, -0.12, 0)) * CFrame.Angles(math.rad(35), 0, 0), BLACK, Enum.Material.SmoothPlastic)
	end
	if atts.Laser == "Laser" then
		local box = attPart(model, handle, "LaserBox", Vector3.new(0.12, 0.12, 0.35), CFrame.new(side), BLACK)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0, -0.18)
		a0.Parent = box
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, 0, -40)
		a1.Parent = box
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 30, 30))
		beam.LightEmission = 1
		beam.Width0, beam.Width1 = 0.04, 0.04
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		beam.FaceCamera = true
		beam.Segments = 1
		CollectionService:AddTag(beam, "GunLaser")
		beam.Parent = box
	end
	if atts.Mag == "ExtMag" then
		local mag
		for _, p in tool:GetDescendants() do
			if p:IsA("BasePart") and (p.Name == "Mag" or p:GetAttribute("IsMag")) then
				mag = p
				break
			end
		end
		local at = mag and handle.CFrame:ToObjectSpace(mag.CFrame) * CFrame.new(0, -mag.Size.Y * 0.55, 0) or CFrame.new(0, -0.7, -0.3)
		attPart(model, handle, "ExtMag", mag and Vector3.new(mag.Size.X * 0.95, mag.Size.Y * 0.5, mag.Size.Z * 0.95) or Vector3.new(0.25, 0.35, 0.3), at, Color3.fromRGB(50, 50, 54), Enum.Material.SmoothPlastic)
	end
	model.Parent = tool
end

local function makeGun(id, atts)
	local w = Weapons.Get(id or "CouchBlaster") or Weapons.Get("CouchBlaster")
	local template = gunModels and gunModels:FindFirstChild(w.Model)
	local tool
	if w.Id == "CouchBlaster" or not template then
		tool = makeBlaster()
	else
		tool = Instance.new("Tool")
		tool.CanBeDropped = false
		tool.Grip = CFrame.new(0, -0.1, 0.05)
		local m = template:Clone()
		for _, k in { "MountTop", "MountUnder", "MountSide", "MountMuzzle", "Length" } do
			tool:SetAttribute(k, m:GetAttribute(k))
		end
		for _, c in m:GetChildren() do
			c.Parent = tool
		end
		m:Destroy()
		tool:SetAttribute("MinionGun", true)
	end
	tool.Name = w.Name
	tool.ToolTip = ("%s %s: click shoot, R reload, B fire mode, hold T attachments"):format(w.Class, w.Sub)
	tool:SetAttribute("WeaponId", w.Id)
	tool:SetAttribute("Class", w.Class)
	tool:SetAttribute("Sub", w.Sub)
	tool:SetAttribute("Mode", w.Modes[1])
	for slot, a in atts or w.Default or {} do
		tool:SetAttribute("Att_" .. slot, a)
	end
	local s = gunStats(tool)
	tool:SetAttribute("MagSize", s.Mag)
	tool:SetAttribute("Ammo", s.Mag)
	if w.Blast then
		tool:SetAttribute("Spare", 2) -- rockets: their own spare count, not the bullet reserve
	end
	buildAttachmentParts(tool)
	return tool
end

local function addReserve(player, amount)
	player:SetAttribute("Reserve", (player:GetAttribute("Reserve") or 0) + amount)
end

local function giveGun(player, id, atts)
	local gun = makeGun(id, atts)
	gun.Parent = player:FindFirstChildOfClass("Backpack")
	local w = Weapons.Get(gun:GetAttribute("WeaponId"))
	if w and not w.Blast then
		addReserve(player, w.Id == "CouchBlaster" and D("GunSpareAmmo") or math.min(w.Mag * 2, 120))
	end
	return gun
end

-- attachments you own but haven't put on a gun (Player > GunAttachments > [id] = count)
local function attachmentBag(player)
	local bag = player:FindFirstChild("GunAttachments")
	if not bag then
		bag = Instance.new("Folder")
		bag.Name = "GunAttachments"
		bag.Parent = player
	end
	return bag
end
local function giveAttachment(player, attId, n)
	if not Weapons.Attachments[attId] then
		return false
	end
	local bag = attachmentBag(player)
	local v = bag:FindFirstChild(attId) or Instance.new("IntValue")
	v.Name = attId
	v.Value += n or 1
	v.Parent = bag
	return true
end
Players.PlayerAdded:Connect(attachmentBag)
for _, p in Players:GetPlayers() do
	attachmentBag(p)
end

-- put an attachment on the gun in your hands (the old one goes back in your bag), or take one off
local function setAttachment(player, slot, attId)
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local w = tool and Weapons.Get(tool:GetAttribute("WeaponId") or "")
	if not w or typeof(slot) ~= "string" or not w.Slots[slot] or tool:GetAttribute("Reloading") then
		return
	end
	local bag = attachmentBag(player)
	if attId ~= nil then
		local a = Weapons.Attachments[attId]
		local have = bag:FindFirstChild(attId)
		if not a or a.Slot ~= slot or not have or have.Value <= 0 then
			return
		end
		have.Value -= 1
	end
	local current = tool:GetAttribute("Att_" .. slot)
	if current then
		giveAttachment(player, current, 1)
	end
	tool:SetAttribute("Att_" .. slot, attId)
	local s = gunStats(tool)
	tool:SetAttribute("MagSize", s.Mag)
	local ammo = tool:GetAttribute("Ammo") or 0
	if ammo > s.Mag then
		addReserve(player, ammo - s.Mag) -- the extra rounds go back in your pocket
		tool:SetAttribute("Ammo", s.Mag)
	end
	buildAttachmentParts(tool)
end

local function dropMagazine(position)
	local mag = Instance.new("Part")
	mag.Name = "Magazine"
	mag.Size = Vector3.new(0.4, 0.8, 0.5)
	mag.Color = Color3.fromRGB(60, 60, 66)
	mag.Material = Enum.Material.Metal
	mag.CFrame = CFrame.new(position + Vector3.new(0, 1, 0))
	mag.Parent = workspace.Debris
	local taken = false
	mag.Touched:Connect(function(hit)
		local character = getCharacter(hit)
		local player = character and Players:GetPlayerFromCharacter(character)
		if player and not taken then
			taken = true
			addReserve(player, D("MagSize"))
			notify(player, ("+%d AMMO"):format(D("MagSize")))
			mag:Destroy()
		end
	end)
	Debris:AddItem(mag, 60)
end

local function hideGuns()
	local spots = {}
	for _, part in workspace.Store:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local isSpot = CollectionService:HasTag(part, "GunSpot")
		if not isSpot then
			for _, word in AUTO_SPOT_WORDS do
				if part.Name:find(word) then
					isSpot = true
				end
			end
		end
		if isSpot and not part:FindFirstAncestor("CashRegister") then -- (the pizzeria registers' cash drawers aren't hiding spots)
			table.insert(spots, part)
		end
	end

	for _, spot in spots do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "SearchPrompt"
		prompt.ActionText = "Search"
		prompt.ObjectText = spot.Name
		prompt.HoldDuration = 0.8
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = spot
		prompt.Triggered:Connect(function(player)
			prompt.Enabled = false
			if spot:GetAttribute("HasGun") then
				spot:SetAttribute("HasGun", nil)
				giveGun(player)
				notify(player, "YOU FOUND A COUCH BLASTER!")
				searchRemote:FireAllClients(spot, "Gun")
			elseif spot:GetAttribute("HasMag") then
				spot:SetAttribute("HasMag", nil)
				addReserve(player, D("MagSize"))
				notify(player, ("Found a magazine! +%d ammo"):format(D("MagSize")))
				searchRemote:FireAllClients(spot, "Mag")
			else
				notify(player, EMPTY_FINDS[math.random(#EMPTY_FINDS)])
				searchRemote:FireAllClients(spot, "Nothing")
			end
		end)
	end

	for _ = 1, math.min(D("GunsPerRound"), #spots) do
		local index = math.random(#spots)
		spots[index]:SetAttribute("HasGun", true)
		table.remove(spots, index)
	end
	for _ = 1, math.min(D("MagsPerRound"), #spots) do
		local index = math.random(#spots)
		spots[index]:SetAttribute("HasMag", true)
		table.remove(spots, index)
	end
end

-- smash a hiding spot that had a gun in it and the gun pops out
BreakKit.Broken.Event:Connect(function(part)
	if part:GetAttribute("HasGun") then
		local gun = makeGun()
		gun.Handle.CFrame = CFrame.new(part.Position + Vector3.new(0, 1, 0))
		gun.Parent = workspace
	elseif part:GetAttribute("HasMag") then
		dropMagazine(part.Position)
	end
end)

------------------------------------------------------------------
-- Minions
------------------------------------------------------------------

local PURPLE = Color3.fromRGB(130, 60, 210)
local BLACK = Color3.fromRGB(25, 20, 30)
local WHITE = Color3.fromRGB(250, 250, 250)

local function newPart(parent, name, size, color, round)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	if round then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Parent = parent
	return part
end

local OVERALLS = Color3.fromRGB(45, 80, 160)
local METAL_GRAY = Color3.fromRGB(150, 155, 165)
local VERTICAL = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder upright
local TOWARD_FRONT = CFrame.Angles(0, math.pi / 2, 0) -- turns a cylinder to face forward

-- joins two parts where they already sit, so the joint frame is upright and facing forward
local function link(name, part0, part1, at)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = part0.CFrame:Inverse() * at
	motor.C1 = part1.CFrame:Inverse() * at
	motor.Parent = part0
	return motor
end

local function cylinder(parent, name, length, diameter, color, cframe)
	local part = newPart(parent, name, Vector3.new(length, diameter, diameter), color)
	part.Shape = Enum.PartType.Cylinder
	part.CFrame = cframe
	return part
end

local function ball(parent, name, diameter, color, cframe)
	local part = newPart(parent, name, Vector3.new(diameter, diameter, diameter), color)
	part.Shape = Enum.PartType.Ball
	part.CFrame = cframe
	return part
end

-- welds a decoration onto a body part (Massless, so it never affects movement)
local function stick(base, part)
	part.Massless = true
	if part.Size.Magnitude < 1 then
		part.CastShadow = false
	end
	part.CanCollide = false
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = part
	weld.Parent = part
	return part
end

-- positions a decoration first, then welds it on
local function deco(base, name, size, color, cframe)
	local part = newPart(base, name, size, color)
	part.CFrame = cframe
	part.CastShadow = false -- decorations are tiny; skipping their shadows saves a lot of FPS
	part.CanQuery = false
	part.CanTouch = false
	return stick(base, part)
end

-- The tic-tac minion: a capsule body in 4 stacked segments (3 spine joints so it
-- folds and curls when it ragdolls), overalls, a goggle eye, elbows and wild hair.
local function buildMinion(position)
	local minion = Instance.new("Model")
	minion.Name = "Minion"
	local base = CFrame.new(position)
	local function at(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local D_BODY = 2.4

	local root = newPart(minion, "HumanoidRootPart", Vector3.new(2, 2, 1), PURPLE)
	root.Transparency = 1
	root.CFrame = base

	-- the capsule, bottom to top
	local pelvis = cylinder(minion, "Pelvis", 0.8, D_BODY, OVERALLS, at(0, -0.6, 0) * VERTICAL)
	local belly = cylinder(minion, "Torso", 0.8, D_BODY, PURPLE, at(0, 0.2, 0) * VERTICAL)
	local chest = cylinder(minion, "Chest", 0.8, D_BODY, PURPLE, at(0, 1.0, 0) * VERTICAL)
	local head = cylinder(minion, "Head", 0.9, D_BODY, PURPLE, at(0, 1.85, 0) * VERTICAL)
	for _, part in { pelvis, belly, chest, head } do
		part.CanCollide = true
	end
	stick(pelvis, ball(pelvis, "Bottom", D_BODY, OVERALLS, at(0, -1.0, 0)))
	stick(head, ball(head, "Dome", D_BODY, PURPLE, at(0, 2.3, 0)))

	link("Root", root, pelvis, at(0, -0.6, 0))
	link("Spine1", pelvis, belly, at(0, -0.2, 0))
	link("Spine2", belly, chest, at(0, 0.6, 0))
	link("Neck", chest, head, at(0, 1.4, 0))

	-- overalls: bib, straps, pocket, buttons
	deco(belly, "Overall Bib", Vector3.new(1.5, 0.9, 0.2), OVERALLS, at(0, 0.25, -1.13))
	deco(belly, "Pocket", Vector3.new(0.6, 0.35, 0.1), Color3.fromRGB(35, 65, 135), at(0, 0.15, -1.24))
	for _, side in { -1, 1 } do
		deco(chest, "Strap", Vector3.new(0.22, 1.1, 0.12), OVERALLS, at(side * 0.55, 0.95, -1.12) * CFrame.Angles(0, 0, side * math.rad(-12)))
		stick(belly, ball(belly, "Button", 0.2, Color3.fromRGB(30, 30, 30), at(side * 0.55, 0.62, -1.24)))
	end

	-- goggle band around the head, one big goggle, a crazy eye
	stick(head, cylinder(head, "Goggle Band", 0.32, D_BODY + 0.08, Color3.fromRGB(40, 40, 46), at(0, 1.95, 0) * VERTICAL))
	stick(head, cylinder(head, "Goggle Rim", 0.4, 1.35, METAL_GRAY, at(0, 1.95, -1.15) * TOWARD_FRONT)).Material = Enum.Material.Metal
	stick(head, ball(head, "Eye", 1.05, WHITE, at(0, 1.95, -1.22)))
	stick(head, ball(head, "Pupil", 0.42, BLACK, at(0.12, 1.98, -1.66)))
	deco(head, "Brow", Vector3.new(1.1, 0.18, 0.2), BLACK, at(0, 2.65, -1.12) * CFrame.Angles(0, 0, math.rad(14)))
	-- a wide, toothy, unhinged grin
	deco(head, "Mouth", Vector3.new(1.3, 0.4, 0.2), BLACK, at(0, 1.35, -1.12))
	for _, x in { -0.42, -0.14, 0.14, 0.42 } do
		deco(head, "Tooth", Vector3.new(0.2, 0.18, 0.08), WHITE, at(x, 1.47, -1.22))
	end
	-- wild spiky hair
	for i = 1, 7 do
		local angle = (i - 4) * 18
		deco(head, "Hair", Vector3.new(0.09, 0.9 + (i % 3) * 0.25, 0.09), BLACK, at(math.sin(math.rad(angle)) * 0.5, 3.75, math.cos(math.rad(i * 51)) * 0.3) * CFrame.Angles(math.rad((i % 2) * 20 - 10), 0, math.rad(-angle)))
	end

	-- arms with elbows, gloves
	for _, side in { -1, 1 } do
		local prefix = side < 0 and "Left" or "Right"
		local upper = newPart(minion, prefix .. "UpperArm", Vector3.new(0.42, 1.0, 0.42), PURPLE)
		upper.CFrame = at(side * 1.4, 0.75, 0)
		local lower = newPart(minion, prefix .. "LowerArm", Vector3.new(0.38, 0.9, 0.38), PURPLE)
		lower.CFrame = at(side * 1.4, -0.2, 0)
		stick(lower, ball(lower, "Glove", 0.62, BLACK, at(side * 1.4, -0.7, 0)))
		link(prefix .. "Shoulder", chest, upper, at(side * 1.3, 1.2, 0))
		link(prefix .. "Elbow", upper, lower, at(side * 1.4, 0.25, 0))

		local leg = newPart(minion, prefix .. "Leg", Vector3.new(0.6, 1.0, 0.6), OVERALLS)
		leg.CFrame = at(side * 0.6, -1.9, 0)
		deco(leg, "Shoe", Vector3.new(0.75, 0.38, 1.05), BLACK, at(side * 0.6, -2.31, -0.15))
		link(prefix .. "Hip", pelvis, leg, at(side * 0.6, -1.4, 0))
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 1.5 -- feet sit 2.5 below the root's centre
	humanoid.MaxHealth = D("MinionHealth")
	humanoid.Health = D("MinionHealth")
	humanoid.WalkSpeed = D("MinionSpeed")
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = minion

	minion.PrimaryPart = root
	if D("MinionSize") ~= 1 then
		minion:ScaleTo(D("MinionSize"))
	end
	return minion
end

local brains = {} -- [minion] = memory for the AI

local function minionRoot(minion)
	return minion:FindFirstChild("HumanoidRootPart")
end

local function isGround(minion, part)
	local root = minionRoot(minion)
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	local feet = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
	return part.Position.Y + part.Size.Y / 2 <= feet + 0.75
end

local function eat(minion, character)
	local player = Players:GetPlayerFromCharacter(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = minion:FindFirstChild("Head")
	character:SetAttribute("Eaten", true)
	popup(head, "CHOMP!", Color3.fromRGB(255, 80, 120))
	if player then
		notify(player, "You got EATEN!")
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
		end
	end
	task.spawn(function()
		local start = character:GetPivot()
		for i = 1, 12 do
			if not character.Parent or not head.Parent then
				break
			end
			local t = i / 12
			character:PivotTo(start:Lerp(head.CFrame, t))
			pcall(character.ScaleTo, character, math.max(1 - t * 0.95, 0.05))
			task.wait(0.03)
		end
		humanoid.Health = 0
		task.wait(0.1)
		character:Destroy()
		-- the minion gets a little bigger and fully healed. *burp*
		if minion.Parent and isAlive(minion) then
			pcall(minion.ScaleTo, minion, math.min(minion:GetScale() * 1.12, 1.8))
			local mh = minion:FindFirstChildOfClass("Humanoid")
			mh.Health = mh.MaxHealth
			popup(minion:FindFirstChild("Head"), "*burp*", Color3.fromRGB(200, 255, 120))
		end
	end)
end

-- SPLAT! The minion charges straight through you like you're a gummy bear.
-- You get launched, and a dark green cartoon splat of your body is left on the
-- wall behind you (or the floor). The hit that finishes you pulverizes you into goo.
local SPLAT_GREEN = Color3.fromRGB(28, 74, 30)
local MAX_SPLATS = 14
local splats = {}

local function splatPiece(model, size, cf, round)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = SPLAT_GREEN
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = 0.08 -- a little wet shine
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	if round then
		p.Shape = Enum.PartType.Cylinder
	end
	p.Parent = model
end

-- a flat body-shaped splat: arms and legs flung out, plus drips and droplets
local function splatMark(character, origin, direction)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, minionsFolder, workspace.Debris, splatsFolder() }
	local frame
	local wall = workspace:Raycast(origin, direction.Unit * 14, params)
	if wall and math.abs(wall.Normal.Y) < 0.5 then
		frame = CFrame.lookAt(wall.Position + wall.Normal * 0.04, wall.Position + wall.Normal * 2, Vector3.yAxis)
	else
		local floor = workspace:Raycast(origin, Vector3.new(0, -12, 0), params)
		if not floor then
			return
		end
		frame = CFrame.lookAt(floor.Position + floor.Normal * 0.04, floor.Position + floor.Normal * 2, direction)
	end
	frame *= CFrame.Angles(0, 0, (math.random() - 0.5) * 0.6)
	local model = Instance.new("Model")
	model.Name = "Splat"
	local flat = 0.05
	local round = CFrame.Angles(0, math.pi / 2, 0) -- cylinders lie flat against the surface
	local function at(x, y, angle)
		return frame * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, angle or 0)
	end
	splatPiece(model, Vector3.new(flat, 1.9, 1.9), at(0, 2.5) * round, true) -- head
	splatPiece(model, Vector3.new(2.1, 2.3, flat), at(0, 0.8)) -- body
	for _, side in { -1, 1 } do
		local wave = math.random() * 0.5
		splatPiece(model, Vector3.new(0.85, 2.4, flat), at(side * 1.75, 1.6, side * (0.9 + wave))) -- arms flung up
		splatPiece(model, Vector3.new(0.95, 2.4, flat), at(side * 0.75, -1.3, side * (0.25 + wave * 0.4))) -- legs
		splatPiece(model, Vector3.new(flat, 0.9, 0.9), at(side * 2.7, 2.6 + wave) * round, true) -- hand blobs
	end
	for _ = 1, 7 do -- splattered droplets all around
		local angle = math.random() * math.pi * 2
		local dist = 2.6 + math.random() * 2.4
		local d = 0.25 + math.random() * 0.7
		splatPiece(model, Vector3.new(flat, d, d), at(math.cos(angle) * dist, 0.8 + math.sin(angle) * dist) * round, true)
	end
	if math.abs(frame.LookVector.Y) < 0.5 then
		for _ = 1, 3 do -- drips running down the wall
			local len = 0.8 + math.random() * 1.8
			splatPiece(model, Vector3.new(0.22, len, flat), at((math.random() - 0.5) * 2, -0.4 - len / 2 - math.random()))
		end
	end
	model.Parent = splatsFolder()
	table.insert(splats, model)
	if #splats > MAX_SPLATS then
		local oldest = table.remove(splats, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	Debris:AddItem(model, D("SplatLifetime"))
end

local function splatThrough(minion, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local mroot = minionRoot(minion)
	if not root or not mroot then
		return
	end
	-- the way the minion is running (or from minion to you if it's standing still)
	local run = mroot.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local direction = run.Magnitude > 2 and run.Unit or (root.Position - mroot.Position) * Vector3.new(1, 0, 1)
	direction = direction.Magnitude > 0.01 and direction.Unit or mroot.CFrame.LookVector
	local fatal = humanoid.Health - D("HitDamage") <= 0
	gunFxRemote:FireAllClients("Splat", character, root.Position, direction, fatal)
	gunFxRemote:FireAllClients("Drama", root.Position, fatal and 120 or 80)
	splatMark(character, root.Position, direction)
	-- it keeps charging straight through you
	mroot.AssemblyLinearVelocity += direction * D("ChargeThrough")
	RagdollKit.Ragdoll(character, { FlingPower = D("HitFling"), FlingUp = 0.25, SpinPower = 10, GetUpAfter = 2.2 }, direction)
	humanoid:TakeDamage(D("HitDamage"))
	if fatal then
		-- pulverized: the body bursts into gummy goo (the bits fly on everyone's screen)
		task.delay(0.05, function()
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") or part:IsA("Decal") then
					part.Transparency = 1
				end
				if part:IsA("BasePart") then
					part.Anchored = true -- nothing left to fall out of the map
				end
			end
		end)
	end
end

local function attack(minion, character)
	if not isAlive(character) then
		return
	end
	if (character:GetAttribute("SafeUntil") or 0) > os.clock() then
		return
	end
	character:SetAttribute("SafeUntil", os.clock() + D("HitCooldown"))
	if math.random() < D("EatChance") then
		eat(minion, character)
	else
		splatThrough(minion, character)
	end
end

local function onMinionTouched(minion, hit)
	if not isAlive(minion) or RagdollKit.IsRagdolled(minion) then
		return
	end
	local character = getCharacter(hit)
	if character and Players:GetPlayerFromCharacter(character) then
		attack(minion, character)
		return
	end
	-- bowling: a ragdolled minion flying into this one knocks it flat too
	local other = hit:FindFirstAncestorOfClass("Model")
	while other and other.Parent ~= minionsFolder do
		other = other:FindFirstAncestorOfClass("Model")
	end
	if other and other ~= minion then
		local v = hit.AssemblyLinearVelocity
		local flying = os.clock() - (other:GetAttribute("KickedAt") or -99) < 1.5
		if flying and RagdollKit.IsRagdolled(other) and v.Magnitude > D("BodySlam") then
			minion:SetAttribute("KickedAt", os.clock()) -- chain reactions!
			minion:SetAttribute("LastHitDir", v.Unit)
			minion:SetAttribute("LastHitPower", v.Magnitude)
			minion:SetAttribute("LastHitHeadshot", false)
			RagdollKit.Ragdoll(minion, { FlingPower = v.Magnitude * 0.6, FlingUp = 0.2, SpinPower = 6, GetUpAfter = D("KickGetUp") }, v)
			local h = minion:FindFirstChildOfClass("Humanoid")
			if h then
				h.Health = math.max(math.min(h.Health, 1), h.Health - D("KickDamage") * 0.5) -- never a knockout
			end
			popup(minion:FindFirstChild("Head"), "STRIKE!", Color3.fromRGB(255, 160, 220))
		end
		return
	end
	if not BreakKit.IsBreakable(hit) or isGround(minion, hit) then
		return
	end
	local brain = brains[minion]
	if brain and os.clock() - brain.lastSmash < 0.15 then
		return
	end
	if brain then
		brain.lastSmash = os.clock()
	end
	local root = minionRoot(minion)
	local push = root.AssemblyLinearVelocity
	if push.Magnitude < 1 then
		push = root.CFrame.LookVector
	end
	if BreakKit.Impact(hit, hit.Position, push.Unit * D("WalkSmash"), D("WalkSmash")) and math.random() < D("StumbleChance") then
		RagdollKit.Ragdoll(minion, { FlingPower = 12, FlingUp = 0.1, SpinPower = 4, GetUpAfter = 1 }, push)
	end
end

local function onMinionDied(minion)
	local direction = minion:GetAttribute("LastHitDir")
	local power = minion:GetAttribute("LastHitPower") or 20
	local headshot = minion:GetAttribute("LastHitHeadshot")
	-- headshots: no flying across the room. A small push, the head snaps back, they drop.
	local dials = headshot and { FlingPower = power, FlingUp = 0, SpinPower = 0, GetUpAfter = 0 }
		or { FlingPower = power, FlingUp = 0.3, SpinPower = 12, GetUpAfter = 0 }
	if RagdollKit.IsRagdolled(minion) then
		RagdollKit.Fling(minion, dials, direction)
	else
		RagdollKit.Ragdoll(minion, dials, direction)
	end
	local head = minion:FindFirstChild("Head")
	if headshot and head then
		gunFxRemote:FireAllClients("Drama", head.Position, 70)
	end
	if headshot and head and direction then
		head.AssemblyLinearVelocity = direction.Unit * D("HeadWhip") + Vector3.new(0, 4, 0)
		head.AssemblyAngularVelocity = direction.Unit:Cross(Vector3.yAxis) * -12
	end
	brains[minion] = nil
	Debris:AddItem(minion, 8)
end

local function spawnMinion()
	local spawns = CollectionService:GetTagged("MinionSpawn")
	local valid = {}
	for _, s in spawns do
		if s:IsDescendantOf(workspace) then
			table.insert(valid, s)
		end
	end
	if #valid == 0 then
		warn("[MinionGame] No MinionSpawn parts found")
		return
	end
	local spot = valid[math.random(#valid)]
	local position = spot.Position + Vector3.new(math.random(-3, 3), 3, math.random(-3, 3))
	local minion = buildMinion(position)
	minion.Parent = minionsFolder
	BreakKit.MarkCharacter(minion)
	BreakKit.WatchBody(minion)
	for _, part in minion:GetDescendants() do
		if part:IsA("BasePart") then
			pcall(part.SetNetworkOwner, part, nil)
		end
	end
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	brains[minion] = {
		lastPos = position,
		lastCheck = os.clock(),
		nextLeap = 0,
		lastSmash = 0,
		fallStart = nil,
		speedMul = 1 + (math.random() * 2 - 1) * D("SpeedVariety"),
		flank = math.random() < D("FlankChance") and (math.random() < 0.5 and -1 or 1) or 0,
		lead = math.random() * 1.2, -- how much it tries to cut you off
		repath = 1.5 + math.random() * 1.5, -- seconds between route re-plans
		wobble = Vector3.zero,
		awareness = {}, -- [player] = 0..1 how sure it is that it saw you
		lastSeen = {}, -- [player] = time it last saw you
	}

	for _, name in { "Pelvis", "Torso", "Chest", "Head", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" } do
		minion[name].Touched:Connect(function(hit)
			onMinionTouched(minion, hit)
		end)
	end
	humanoid.Died:Connect(function()
		onMinionDied(minion)
	end)
	-- big falls end in a faceplant
	humanoid.StateChanged:Connect(function(_, new)
		local brain = brains[minion]
		if not brain then
			return
		end
		if new == Enum.HumanoidStateType.Freefall then
			brain.fallStart = os.clock()
		elseif new == Enum.HumanoidStateType.Landed and brain.fallStart then
			if os.clock() - brain.fallStart > D("FallRagdollTime") then
				RagdollKit.Ragdoll(minion, { FlingPower = 8, FlingUp = 0, SpinPower = 3, GetUpAfter = 1.2 })
			end
			brain.fallStart = nil
		end
	end)
	return minion
end

-- the middle of the mansion house (its hallway), for the first wave's big rush
local function houseCenter()
	local map = workspace:FindFirstChild("Store")
	local hall = map and (map:FindFirstChild("Hallway", true) or map:FindFirstChild("Building", true))
	if not hall then
		return nil
	end
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in hall:GetDescendants() do
		if part:IsA("BasePart") then
			low, high = low:Min(part.Position), high:Max(part.Position)
		end
	end
	if low.X == math.huge then
		return nil
	end
	return (low + high) / 2
end

local function aliveMinionCount()
	local count = 0
	for _, minion in minionsFolder:GetChildren() do
		if isAlive(minion) then
			count += 1
		end
	end
	return count
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function leapUp(minion, flat, rise)
	local root = minionRoot(minion)
	local head = minion:FindFirstChild("Head")
	rayParams.FilterDescendantsInstances = { minionsFolder, workspace.Debris }
	local result = workspace:Raycast(head.Position, Vector3.new(0, 22, 0), rayParams)
	if result and BreakKit.IsBreakable(result.Instance) then
		BreakKit.Break(result.Instance, result.Position, Vector3.new(0, 60, 0))
	end
	local height = math.clamp(rise + 6, 10, 26) -- clear the ceiling and land on the floor above
	local up = math.sqrt(2 * workspace.Gravity * height) * D("LeapPower")
	local sideways = flat.Magnitude > 0.1 and flat.Unit * 14 or Vector3.zero
	minion:FindFirstChildOfClass("Humanoid"):ChangeState(Enum.HumanoidStateType.Jumping)
	root.AssemblyLinearVelocity = sideways + Vector3.new(0, up, 0)
	popup(head, "HUP!", Color3.fromRGB(220, 180, 255))
end

local function groundPound(minion)
	local root = minionRoot(minion)
	rayParams.FilterDescendantsInstances = { minionsFolder, workspace.Debris }
	local result = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), rayParams)
	if result and BreakKit.IsBreakable(result.Instance) then
		BreakKit.Break(result.Instance, result.Position, Vector3.new(0, -40, 0))
		popup(minion:FindFirstChild("Head"), "STOMP!", Color3.fromRGB(220, 180, 255))
	end
end

------------------------------------------------------------------
-- STEALTH: minions only chase what they can see or hear
------------------------------------------------------------------

local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude

local function blocksSight(part)
	return part.CanCollide and part.Transparency < 0.3 and not part:GetAttribute("SeeThrough")
end

-- Can this minion's eye see this character? Ignores glass, chairs, tables and other see-through stuff.
local function canSee(minion, character)
	local head = minion:FindFirstChild("Head")
	if not head then
		return false
	end
	local eye = head.Position + head.CFrame.LookVector * 1.2
	for _, name in { "Head", "UpperTorso", "Torso", "LowerTorso" } do
		local point = character:FindFirstChild(name)
		if point then
			local ignore = { minionsFolder, workspace.Debris }
			for _ = 1, 5 do
				sightParams.FilterDescendantsInstances = ignore
				local result = workspace:Raycast(eye, point.Position - eye, sightParams)
				if not result or result.Instance:IsDescendantOf(character) then
					return true
				end
				if blocksSight(result.Instance) then
					break
				end
				table.insert(ignore, result.Instance)
			end
		end
	end
	return false
end

local function visibilityOf(character)
	local stance = character:GetAttribute("Stance") or "Stand"
	local v = D(stance .. "Visibility") or 1
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		local vel = root.AssemblyLinearVelocity
		if Vector3.new(vel.X, 0, vel.Z).Magnitude > 2 then
			v += D("MovingVisibility") * v
		end
	end
	return v
end

local function alivePlayers()
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and isAlive(character) then
			table.insert(list, { player = player, character = character, root = root })
		end
	end
	return list
end

-- A noise at a spot: minions in range come to check it out.
local function makeNoise(position, radius, player)
	for minion, brain in brains do
		local root = minion.Parent and minionRoot(minion)
		if root and isAlive(minion) then
			local dist = (root.Position - position).Magnitude
			if dist < radius then
				if not brain.chasing then
					brain.investigate = position
					brain.investigateUntil = os.clock() + 8
				end
				if player then
					-- a loud noise close by makes them very suspicious of you
					brain.awareness[player] = math.min(1, (brain.awareness[player] or 0) + 0.6 * (1 - dist / radius))
				end
			end
		end
	end
end

BreakKit.Broken.Event:Connect(function(_, point)
	makeNoise(point, D("SmashNoise"))
end)

local function setAlert(minion, level)
	if minion:GetAttribute("Alert") ~= level then
		minion:SetAttribute("Alert", level) -- 0 calm, 1 suspicious, 2 hunting (shows ? or ! above its head)
	end
end

------------------------------------------------------------------
-- ROUTES: minions plan a path through doors and hallways (instead of
-- bulldozing every wall), split up to come at you from different sides,
-- and still do something dumb every now and then.
------------------------------------------------------------------

local pathsInFlight = 0
local MAX_PATHS_AT_ONCE = 3 -- route planning is costly for the server: only a few at a time
local function planPath(brain, from, to)
	if brain.pathBusy or pathsInFlight >= MAX_PATHS_AT_ONCE then
		return
	end
	brain.pathBusy = true
	pathsInFlight += 1
	task.spawn(function()
		local path = brain.pathObject
		if not path then
			path = PathfindingService:CreatePath({
				AgentRadius = 2,
				AgentHeight = 5,
				AgentCanJump = true,
				WaypointSpacing = 6,
				Costs = { Window = 6, Door = 1.5 }, -- happy to bash doors, windows only when it's worth it
			})
			brain.pathObject = path
		end
		local ok = pcall(path.ComputeAsync, path, from, to)
		if ok and path.Status == Enum.PathStatus.Success then
			brain.waypoints = path:GetWaypoints()
			brain.waypointIndex = 2
			brain.pathFailed = false
		else
			brain.waypoints = nil
			brain.pathFailed = true
		end
		brain.pathGoal = to
		brain.pathAt = os.clock()
		brain.pathBusy = false
		pathsInFlight -= 1
	end)
end

-- where this minion actually aims: flankers swing wide to your side, others
-- try to cut you off where you're heading
local function aimPoint(brain, root, target, targetRoot)
	if not targetRoot then
		return target
	end
	local offset = target - root.Position
	local dist = offset.Magnitude
	local vel = targetRoot.AssemblyLinearVelocity
	local lead = Vector3.new(vel.X, 0, vel.Z) * math.clamp(dist / 40, 0, 0.8) * brain.lead
	local side = Vector3.zero
	if brain.flank ~= 0 and dist > 14 then
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > 0.1 then
			side = flat.Unit:Cross(Vector3.yAxis) * brain.flank * math.clamp(dist * 0.35, 0, 18)
		end
	end
	return target + lead + side
end

local function steer(minion, brain, humanoid, root, destination, targetRoot, urgent, now, hunting)
	-- every so often a minion gets distracted and runs off somewhere silly
	if brain.chaosUntil and now < brain.chaosUntil then
		humanoid:MoveTo(brain.chaosPoint)
		return
	end
	if math.random() < D("ChaosChance") * 0.15 then
		brain.chaosUntil = now + 0.6 + math.random() * 1.2
		brain.chaosPoint = root.Position + Vector3.new(math.random(-14, 14), 0, math.random(-14, 14))
	end
	local goal = aimPoint(brain, root, destination, targetRoot)
	local flatDist = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z).Magnitude
	-- close by, just wandering, or nothing in the way: just go for it (route planning is costly)
	if D("SmartPaths") < 0.5 or not hunting or (urgent and flatDist < 18) or flatDist < 8 then
		brain.waypoints = nil
		humanoid:MoveTo(goal)
		return
	end
	if now > (brain.clearCheckAt or 0) then
		brain.clearCheckAt = now + 0.5
		rayParams.FilterDescendantsInstances = { minionsFolder, workspace.Debris, targetRoot and targetRoot.Parent }
		local lift = Vector3.new(0, 1, 0)
		brain.clearShot = workspace:Raycast(root.Position + lift, goal + lift - root.Position - lift, rayParams) == nil
	end
	if brain.clearShot then
		brain.waypoints = nil
		humanoid:MoveTo(goal)
		return
	end
	-- re-plan when the target has moved a lot, or every so often (less often when far away)
	local interval = brain.repath * (flatDist > 80 and 2.5 or 1)
	local stale = not brain.pathGoal or (brain.pathGoal - goal).Magnitude > math.max(8, flatDist * 0.2) or now - (brain.pathAt or 0) > interval
	if stale then
		planPath(brain, root.Position, goal)
	end
	local waypoints = brain.waypoints
	if not waypoints then
		humanoid:MoveTo(goal) -- no route (yet): bulldoze in a straight line
		return
	end
	local point = waypoints[brain.waypointIndex]
	while point and Vector3.new(point.Position.X - root.Position.X, 0, point.Position.Z - root.Position.Z).Magnitude < 4 do
		brain.waypointIndex += 1
		point = waypoints[brain.waypointIndex]
	end
	if not point then
		humanoid:MoveTo(goal)
		return
	end
	if point.Action == Enum.PathWaypointAction.Jump then
		humanoid.Jump = true
	end
	-- a little wobble so they never move like a conga line
	humanoid:MoveTo(point.Position + brain.wobble)
end

local function think(minion, players, dt)
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	local root = minionRoot(minion)
	local brain = brains[minion]
	if not humanoid or not root or not brain or humanoid.Health <= 0 or RagdollKit.IsRagdolled(minion) then
		return
	end
	local now = os.clock()
	local limp = 1 - D("LimpPerLeg") * (minion:GetAttribute("BrokenLegs") or 0)
	local speedMul = brain.speedMul * math.max(limp, 0.3)

	-- RUSH: charge in a straight line to a spot, smashing through whatever's in the way
	if brain.rush then
		local flat = Vector3.new(brain.rush.X - root.Position.X, 0, brain.rush.Z - root.Position.Z)
		if flat.Magnitude < 6 or now > brain.rushUntil then
			brain.rush = nil -- made it: back to hunting normally
		else
			humanoid.WalkSpeed = D("ChargeSpeed") * speedMul
			humanoid:MoveTo(Vector3.new(brain.rush.X, root.Position.Y, brain.rush.Z))
			minion:SetAttribute("Charging", true)
			setAlert(minion, 2)
			rayParams.FilterDescendantsInstances = { minionsFolder, workspace.Debris }
			for _, height in { -1, 1.5 } do
				local result = workspace:Raycast(root.Position + Vector3.new(0, height, 0), flat.Unit * 5, rayParams)
				if result and BreakKit.IsBreakable(result.Instance) and not isGround(minion, result.Instance) then
					BreakKit.Break(result.Instance, result.Position, flat.Unit * 80)
				end
			end
			if (root.Position - brain.lastPos).Magnitude < 0.5 and now - brain.lastCheck > 0.8 then
				humanoid.Jump = true -- hop over anything that won't break
			end
			if now - brain.lastCheck > 0.8 then
				brain.lastPos = root.Position
				brain.lastCheck = now
			end
			return
		end
	end

	-- 1) LOOK: build up awareness of every player it can see
	local facing = root.CFrame.LookVector
	local cosHalf = math.cos(math.rad(D("ViewAngle") / 2))
	local best, bestAwareness = nil, 0
	for _, info in players do
		local offset = info.root.Position - root.Position
		local dist = offset.Magnitude
		local aware = brain.awareness[info.player] or 0
		local seen = false
		if dist < 5 then
			seen = true -- right next to you, it just knows
			aware = 1
		elseif dist < D("ViewRange") and facing:Dot(offset.Unit) > cosHalf and canSee(minion, info.character) then
			seen = true
			local closeness = 1 - dist / D("ViewRange")
			aware += D("DetectSpeed") * visibilityOf(info.character) * (0.3 + closeness * 1.4) * dt
		end
		if seen then
			brain.lastSeen[info.player] = now
		else
			aware -= 0.25 * dt
		end
		aware = math.clamp(aware, 0, 1)
		brain.awareness[info.player] = aware
		info.maxAware = math.max(info.maxAware or 0, aware)
		if seen and aware >= 1 then
			brain.chasing = info
			brain.lastKnown = info.root.Position
			info.hunted = true
		end
		if aware > bestAwareness then
			best, bestAwareness = info, aware
		end
	end

	-- 2) DECIDE: chase, investigate, or prowl
	local destination, speed, charging
	local chase = brain.chasing
	if chase and (not isAlive(chase.character) or now - (brain.lastSeen[chase.player] or 0) > D("ForgetTime")) then
		-- lost you. go check where you were last seen
		brain.chasing = nil
		chase = nil
		if brain.lastKnown then
			brain.investigate = brain.lastKnown
			brain.investigateUntil = now + 6
		end
	end
	if chase then
		local stillSeen = now - (brain.lastSeen[chase.player] or 0) < 0.3
		if stillSeen then
			brain.lastKnown = chase.root.Position
		end
		destination = brain.lastKnown
		charging = stillSeen and (destination - root.Position).Magnitude < D("ChargeRange")
		speed = charging and D("ChargeSpeed") or D("MinionSpeed")
		chase.hunted = true
		setAlert(minion, 2)
	elseif brain.investigate and now < brain.investigateUntil then
		destination = brain.investigate
		speed = D("MinionSpeed") * 0.75
		if (destination - root.Position).Magnitude < 4 then
			destination = root.Position -- stands there looking around
		end
		setAlert(minion, 1)
	else
		brain.investigate = nil
		if best and bestAwareness > 0.3 then
			-- suspicious: creep toward what it half-saw
			destination = best.root.Position
			speed = D("MinionSpeed") * 0.45
			setAlert(minion, 1)
		else
			-- prowl around the area where players are
			if not brain.prowl or now > brain.prowlUntil or (brain.prowl - root.Position).Magnitude < 4 then
				local anchor = #players > 0 and players[math.random(#players)].root.Position or root.Position
				brain.prowl = anchor + Vector3.new(math.random(-35, 35), 0, math.random(-35, 35))
				brain.prowlUntil = now + 8
			end
			destination = brain.prowl
			speed = D("MinionSpeed") * 0.5
			setAlert(minion, 0)
		end
	end
	minion:SetAttribute("Charging", charging == true)
	humanoid.WalkSpeed = speed * speedMul
	if now > (brain.wobbleAt or 0) then
		brain.wobble = Vector3.new(math.random() * 4 - 2, 0, math.random() * 4 - 2)
		brain.wobbleAt = now + 1 + math.random()
	end
	steer(minion, brain, humanoid, root, destination, chase and chase.root, charging, now, chase ~= nil or brain.investigate ~= nil)

	-- 3) GET THERE: leap through ceilings, stomp through floors, smash walls
	local offset = destination - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	-- ceilings and floors are tough: only smash through them after being stuck
	-- below/above you for a while with no route (stairs) to take instead
	if math.abs(offset.Y) > 7 and flat.Magnitude < 16 and (brain.pathFailed or D("SmartPaths") < 0.5) then
		brain.stuckBelow = brain.stuckBelow or now
	elseif math.abs(offset.Y) <= 7 or not brain.pathFailed then
		brain.stuckBelow = nil
	end
	local patient = brain.stuckBelow and now - brain.stuckBelow > D("CeilingPatience")
	if now > brain.nextLeap and (chase or brain.investigate) and patient then
		if offset.Y > 7 and flat.Magnitude < 16 then
			leapUp(minion, flat, offset.Y)
			brain.nextLeap = now + 2.5
		elseif offset.Y < -7 and flat.Magnitude < 12 then
			groundPound(minion)
			brain.nextLeap = now + 2
		end
	end
	if now - brain.lastCheck > 1.2 then
		if (root.Position - brain.lastPos).Magnitude < 1.5 and flat.Magnitude > 5 then
			rayParams.FilterDescendantsInstances = { minionsFolder, workspace.Debris }
			local result = workspace:Raycast(root.Position, flat.Unit * 6, rayParams)
			if result and BreakKit.IsBreakable(result.Instance) then
				BreakKit.Impact(result.Instance, result.Position, flat.Unit * D("WalkSmash"), D("WalkSmash"))
			else
				humanoid.Jump = true
			end
		end
		brain.lastPos = root.Position
		brain.lastCheck = now
	end
end

task.spawn(function()
	local last = os.clock()
	while true do
		local now = os.clock()
		local dt = now - last
		last = now
		local players = alivePlayers()
		for _, minion in minionsFolder:GetChildren() do
			think(minion, players, dt)
		end
		-- stealth indicator for each player: how close any minion is to spotting them
		for _, info in players do
			local detect = math.floor((info.maxAware or 0) * 20 + 0.5) / 20
			if info.player:GetAttribute("Detect") ~= detect then
				info.player:SetAttribute("Detect", detect)
			end
			if info.player:GetAttribute("Hunted") ~= (info.hunted == true) then
				info.player:SetAttribute("Hunted", info.hunted == true)
			end
			-- running footsteps can be heard
			local vel = info.root.AssemblyLinearVelocity
			if (info.character:GetAttribute("Stance") or "Stand") == "Stand" and Vector3.new(vel.X, 0, vel.Z).Magnitude > 20 then
				makeNoise(info.root.Position, D("SprintNoise"), info.player)
			end
		end
		task.wait(0.15)
	end
end)

------------------------------------------------------------------
-- Player actions: shooting, kicking, falling
------------------------------------------------------------------

local lastShot = {}
local lastKick = {}
local reload -- defined below

local function damageMinion(player, minion, hit, direction, mult)
	mult = mult or 1
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	if humanoid.Health <= 0 then
		RagdollKit.Fling(minion, { FlingPower = D("BodyFling"), FlingUp = 0.3, SpinPower = 6 }, direction)
		return
	end
	local headshot = hit.Name == "Head" or (hit.Parent and hit.Parent.Name == "Head")
	minion:SetAttribute("LastHitDir", direction)
	if headshot then
		minion:SetAttribute("LastHitPower", D("HeadshotFling"))
		minion:SetAttribute("LastHitHeadshot", true)
		if math.random() < D("HeadshotKillChance") then
			humanoid.Health = 0
			notify(player, "HEADSHOT!")
		else
			humanoid:TakeDamage(D("HeadshotDamage") * mult)
			notify(player, "Headshot... it's still standing?!")
		end
	else
		minion:SetAttribute("LastHitPower", D("BodyFling"))
		minion:SetAttribute("LastHitHeadshot", false)
		humanoid:TakeDamage(D("BodyDamage") * mult)
		if humanoid.Health > 0 and math.random() < D("StumbleChance") then
			RagdollKit.Ragdoll(minion, { FlingPower = D("BodyFling") * 0.5, FlingUp = 0.2, SpinPower = 6, GetUpAfter = 1.2 }, direction)
		end
	end
end

reload = function(player)
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool or not tool:GetAttribute("MinionGun") or tool:GetAttribute("Reloading") then
		return
	end
	local stats = gunStats(tool)
	local magSize = tool:GetAttribute("MagSize") or D("MagSize")
	local ammo = tool:GetAttribute("Ammo") or 0
	local rockets = stats and stats.Blast
	local reserve = rockets and (tool:GetAttribute("Spare") or 0) or (player:GetAttribute("Reserve") or 0)
	if ammo >= magSize then
		return
	end
	if reserve <= 0 then
		notify(player, rockets and "No rockets left." or "No spare ammo! Find some, or buy it.")
		return
	end
	local time = stats and stats.Reload or D("ReloadTime")
	tool:SetAttribute("Reloading", true)
	gunFxRemote:FireAllClients("Reload", tool, time)
	task.delay(time, function()
		if not tool.Parent then
			return
		end
		local now = tool:GetAttribute("Ammo") or 0
		if rockets then
			local take = math.min(magSize - now, tool:GetAttribute("Spare") or 0)
			tool:SetAttribute("Ammo", now + take)
			tool:SetAttribute("Spare", (tool:GetAttribute("Spare") or 0) - take)
		else
			local take = math.min(magSize - now, player:GetAttribute("Reserve") or 0)
			tool:SetAttribute("Ammo", now + take)
			addReserve(player, -take)
		end
		tool:SetAttribute("Reloading", nil)
	end)
end

-- a direction nudged randomly inside a cone of `degrees`
local function spreadDir(direction, degrees)
	if degrees <= 0 then
		return direction
	end
	local cf = CFrame.lookAt(Vector3.zero, direction)
	local r = math.rad(degrees) * math.sqrt(math.random())
	local t = math.random() * math.pi * 2
	return (cf * CFrame.Angles(math.sin(t) * r, math.cos(t) * r, 0)).LookVector
end

-- the RPG: a rocket that flies straight, then a blast that throws people (no gore) and
-- smashes walls and windows nearby
local rockets = {}
local function explode(player, position, direction, stats)
	local boom = Instance.new("Explosion")
	boom.Position = position
	boom.BlastRadius = stats.BlastRadius
	boom.BlastPressure = 0 -- we do the pushing ourselves
	boom.DestroyJointRadiusPercent = 0
	boom.ExplosionType = Enum.ExplosionType.NoCraters
	boom.Parent = workspace
	makeNoise(position, D("ShotNoise") * 2, player)
	gunFxRemote:FireAllClients("Drama", position, 120)
	local hurtHook = ServerStorage:FindFirstChild("HoodHurt")
	local warEvent = ServerStorage:FindFirstChild("WarEvent")
	local hitModels = {}
	local broken = 0
	for _, part in workspace:GetPartBoundsInRadius(position, stats.BlastRadius) do
		local model = getCharacter(part)
		if model and not hitModels[model] then
			hitModels[model] = true
			local hum = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart") or part
			local d = (root.Position - position).Magnitude
			local dmg = stats.Blast * math.clamp(1 - d / stats.BlastRadius, 0.25, 1)
			local away = root.Position - position
			away = away.Magnitude > 0.1 and away.Unit or direction
			local victim = Players:GetPlayerFromCharacter(model)
			if warEvent and model ~= player.Character then
				warEvent:Fire("Hit", player, model)
			end
			if victim and hurtHook then
				hurtHook:Fire(victim, dmg, away, { FlingPower = 60, FlingUp = 0.45, SpinPower = 6, GetUpAfter = 2.5 })
			elseif model.Parent == minionsFolder then
				RagdollKit.Ragdoll(model, { FlingPower = 70, FlingUp = 0.5, SpinPower = 8, GetUpAfter = 2 }, away)
				if hum then
					hum:TakeDamage(dmg)
				end
			elseif hum and hum.Health > 0 then
				hum:TakeDamage(dmg * 0.5)
			end
		elseif not model and broken < 40 and BreakKit.IsBreakable(part) and (part.Position - position).Magnitude < stats.BlastRadius * 0.7 then
			broken += 1
			BreakKit.Impact(part, position, (part.Position - position).Unit * 220, 220)
		elseif not model and not part.Anchored then
			pcall(part.ApplyImpulse, part, (part.Position - position).Unit * part.AssemblyMass * 60)
		end
	end
end
RunService.Heartbeat:Connect(function(dt)
	for r in rockets do
		if not r.part.Parent or os.clock() - r.born > 6 then
			rockets[r] = nil
			if r.part.Parent then
				r.part:Destroy()
			end
			continue
		end
		local from = r.part.Position
		local step = r.dir * 140 * dt
		local hit = workspace:Raycast(from, step, r.params)
		if hit or (from - r.start).Magnitude > r.stats.Range then
			rockets[r] = nil
			r.part:Destroy()
			explode(r.player, hit and hit.Position or from, r.dir, r.stats)
		else
			r.part.CFrame = CFrame.lookAt(from + step, from + step * 2)
		end
	end
end)

local function shoot(player, aimAt, aiming)
	if typeof(aimAt) ~= "Vector3" then
		return
	end
	local character = player.Character
	if not isAlive(character) or RagdollKit.IsRagdolled(character) then
		return
	end
	local tool = character:FindFirstChildOfClass("Tool")
	if not tool or not tool:GetAttribute("MinionGun") then
		return
	end
	local stats = gunStats(tool)
	local now = os.clock()
	if (lastShot[player] or 0) + (60 / stats.RPM) * 0.8 > now then
		return
	end
	lastShot[player] = now
	if tool:GetAttribute("Reloading") then
		return
	end
	local ammo = tool:GetAttribute("Ammo") or 0
	if ammo <= 0 then
		gunFxRemote:FireAllClients("Dry", tool)
		if (stats.Blast and (tool:GetAttribute("Spare") or 0) or (player:GetAttribute("Reserve") or 0)) > 0 then
			reload(player)
		else
			notify(player, "*click* Out of ammo!")
		end
		return
	end
	ammo -= 1
	tool:SetAttribute("Ammo", ammo)

	local head = character:FindFirstChild("Head")
	local direction = aimAt - head.Position
	if direction.Magnitude < 0.1 then
		return
	end
	direction = direction.Unit
	-- from the driver's seat: delivery drivers only, out the sides and front (not back through the cart)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local ignore = { character, workspace.Debris }
	if seat then
		table.insert(ignore, seat.Parent) -- (your own cart's roof and frame don't eat the shot)
	end
	if seat and seat.Name == "DriveSeat" then
		if player:GetAttribute("PizzaRole") ~= "Delivery" then
			tool:SetAttribute("Ammo", ammo + 1) -- (that one didn't fire)
			notify(player, "Only delivery drivers can shoot while driving.")
			return
		end
		local fwd = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z).Unit
		local flat = Vector3.new(direction.X, 0, direction.Z)
		if flat.Magnitude > 0.05 and math.deg(math.acos(math.clamp(flat.Unit:Dot(fwd), -1, 1))) > 120 then
			tool:SetAttribute("Ammo", ammo + 1)
			return -- can't twist round that far with one hand on the wheel
		end
	end
	makeNoise(head.Position, D("ShotNoise") * (stats.Silent and 0.3 or 1), player)
	-- the launcher fires a rocket
	if stats.Blast then
		local rocket = Instance.new("Part")
		rocket.Name = "Rocket"
		rocket.Size = Vector3.new(0.35, 0.35, 1.4)
		rocket.Color = Color3.fromRGB(80, 90, 60)
		rocket.Anchored, rocket.CanCollide, rocket.CanQuery = true, false, false
		local muzzle = tool:FindFirstChild("Handle") and tool.Handle:FindFirstChild("Muzzle")
		local start = muzzle and muzzle.WorldPosition or head.Position
		rocket.CFrame = CFrame.lookAt(start, start + direction)
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat = 2, 0
		fire.Parent = rocket
		rocket.Parent = workspace.Debris
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = ignore
		rockets[{ part = rocket, dir = direction, start = start, born = now, player = player, stats = stats, params = params }] = true
		gunFxRemote:FireAllClients("Fire", tool, start + direction * 2, direction, nil, nil, 1)
		return
	end
	-- bullets (a shotgun fires a spread of pellets)
	tool:SetAttribute("ShotDamage", stats.Damage)
	tool:SetAttribute("ShotHeadMult", stats.HeadMult)
	rayParams.FilterDescendantsInstances = ignore
	local pellets = stats.Pellets or 1
	local cone = aiming and stats.Ads or stats.Spread
	for i = 1, pellets do
		local dir = spreadDir(direction, cone)
		local result = workspace:Raycast(head.Position, dir * stats.Range, rayParams)
		-- every player's screen draws the tracer, slide, shell, flash and bullet holes (i = which pellet)
		gunFxRemote:FireAllClients("Fire", tool, result and result.Position or head.Position + dir * stats.Range, dir, result and result.Instance, result and result.Normal, i)
		if result then
			shotHook:Fire(player, result.Instance, result.Position, dir)
			local hit = result.Instance
			local target = getCharacter(hit)
			if target and target.Parent == minionsFolder then
				damageMinion(player, target, hit, dir, stats.Damage / 20)
			elseif BreakKit.IsBreakable(hit) then
				local power = D("BulletPower") * math.clamp(stats.Damage / 20, 0.6, 3)
				BreakKit.Impact(hit, result.Position, dir * power, power)
			elseif not hit.Anchored and not target then
				pcall(hit.ApplyImpulse, hit, dir * hit.AssemblyMass * 15)
			end
		end
	end
end

-- Which minions does a kick or swing actually connect with? Everything inside
-- a box in front of you. Remembers the body part closest to the impact point.
local hitOverlap = OverlapParams.new()
hitOverlap.FilterType = Enum.RaycastFilterType.Include

local function meleeTargets(box, size, impact)
	hitOverlap.FilterDescendantsInstances = { minionsFolder }
	local found = {}
	for _, part in workspace:GetPartBoundsInBox(box, size, hitOverlap) do
		local minion = part:FindFirstAncestorOfClass("Model")
		while minion and minion.Parent ~= minionsFolder do
			minion = minion:FindFirstAncestorOfClass("Model")
		end
		if minion and part.Name ~= "HumanoidRootPart" then
			local d = (part.Position - impact).Magnitude
			if not found[minion] or d < found[minion].d then
				found[minion] = { part = part, d = d }
			end
		end
	end
	return found
end

-- Paint the Town Red style hit: the whole body gets a share, but the exact
-- body part you hit takes the real blow and drags the rest after it.
local function hitMinion(minion, limb, look, power, damage, lift, attacker, melee)
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	minion:SetAttribute("LastHitDir", look)
	minion:SetAttribute("LastHitPower", power)
	minion:SetAttribute("LastHitHeadshot", false)
	minion:SetAttribute("KickedAt", os.clock()) -- freshly hit bodies can bowl others over
	local dials = { FlingPower = power * D("KickBodyShare"), FlingUp = 0.32, SpinPower = 3, GetUpAfter = D("KickGetUp") }
	if RagdollKit.IsRagdolled(minion) then
		RagdollKit.Fling(minion, dials, look) -- keep juggling it!
	else
		RagdollKit.Ragdoll(minion, dials, look)
	end
	local up = limb.Name:find("Leg") and 0.55 or lift -- hit legs get swept out from under it
	limb.AssemblyLinearVelocity = look * power * D("KickLimbShare") + Vector3.new(0, power * up, 0)
	limb.AssemblyAngularVelocity = look:Cross(Vector3.yAxis) * -power * 0.25
	local knockout = false
	if humanoid and humanoid.Health > 0 then
		if melee and math.random() < D("KnockoutChance") then
			-- lights out: only bats and chairs can do this, never kicks
			knockout = true
			minion:SetAttribute("LastHitPower", power * 0.6)
			humanoid.Health = 0
			popup(minion:FindFirstChild("Head") or limb, "KNOCKOUT!", Color3.fromRGB(255, 90, 90))
			gunFxRemote:FireAllClients("Drama", limb.Position, math.max(power, D("DramaPower")))
		else
			-- normal hits hurt, but never finish a minion off on their own
			local amount = damage * (limb.Name == "Head" and 2 or 1)
			humanoid.Health = math.max(1, humanoid.Health - amount)
		end
	end
	gunFxRemote:FireAllClients("KickHit", attacker, limb.Position, power)
	if power >= D("DramaPower") and not knockout then
		gunFxRemote:FireAllClients("Drama", limb.Position, power)
	end
	if limb.Name == "Head" and not knockout then
		popup(limb, "BONK!", Color3.fromRGB(255, 220, 90))
	end
end

-- smash or shove whatever's right in front (players are weak against walls and doors)
local function hitInFront(character, root, look, power, reach)
	if character:GetAttribute("ViewRoom") then
		local warDials = ReplicatedStorage:FindFirstChild("WarDials")
		power *= warDials and warDials:GetAttribute("ViewRoomKickMult") or 10 -- the viewing room: 10x kicks
	end
	rayParams.FilterDescendantsInstances = { character, minionsFolder, workspace.Debris }
	local result = workspace:Raycast(root.Position + Vector3.new(0, 0.5, 0), look * reach, rayParams)
	if not result then
		return false
	end
	if not BreakKit.PlayerImpact(result.Instance, result.Position, look * power, power) and not result.Instance.Anchored then
		pcall(result.Instance.ApplyImpulse, result.Instance, look * power * result.Instance.AssemblyMass * 0.6)
	end
	gunFxRemote:FireAllClients("KickHit", character, result.Position, power * 0.5)
	return true
end

local function kick(player)
	local character = player.Character
	if not isAlive(character) or RagdollKit.IsRagdolled(character) then
		return
	end
	local now = os.clock()
	if (lastKick[player] or 0) + 0.5 > now then
		return
	end
	lastKick[player] = now
	local root = character:FindFirstChild("HumanoidRootPart")
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local power = D("KickBase") + speed * D("KickMomentum")
	gunFxRemote:FireAllClients("KickAnim", character, power)
	-- wait for the leg to swing out before the hit lands
	task.wait(D("KickWindup"))
	if not isAlive(character) or RagdollKit.IsRagdolled(character) or not root.Parent then
		return
	end
	local look = root.CFrame.LookVector
	local depth = D("KickRange") * 0.7
	local box = root.CFrame * CFrame.new(0, -0.4, -(1 + depth / 2))
	local foot = (root.CFrame * CFrame.new(0, -0.8, -2.6)).Position
	local kickedSomething = false
	for minion, hit in meleeTargets(box, Vector3.new(4.6, 5.5, depth), foot) do
		kickedSomething = true
		hitMinion(minion, hit.part, look, power, D("KickDamage"), 0.25, character)
	end
	if hitInFront(character, root, look, power, 4) then
		kickedSomething = true
	end
	if kickedSomething then
		notify(player, power >= 70 and "MEGA KICK!" or "KICK!")
	end
end

------------------------------------------------------------------
-- Melee: baseball bats and chairs you pick up
------------------------------------------------------------------

local MELEE = {
	-- windup = seconds until the hit lands, box = the swing's hit area in front of you
	Bat = { power = "BatPower", damage = "BatDamage", windup = 0.4, cooldown = 1.0, size = Vector3.new(7, 5, 6), forward = 3.4, height = 0.8, lift = 0.3 },
	Chair = { power = "ChairPower", damage = "ChairDamage", windup = 0.24, cooldown = 0.9, size = Vector3.new(5.5, 7, 6), forward = 3.2, height = 0.6, lift = 0.12 },
}
local lastSwing = {}

local function makeBat()
	local tool = Instance.new("Tool")
	tool.Name = "Baseball Bat"
	tool.ToolTip = "Click to swing"
	tool.CanBeDropped = false
	tool:SetAttribute("Melee", "Bat")
	tool.Grip = (CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(0, 0.6, 0)):Inverse() -- held by the grip end, pointing forward
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.32, 1.6, 0.32)
	handle.Color = Color3.fromRGB(30, 28, 30)
	handle.Material = Enum.Material.Fabric -- grip tape
	handle.Parent = tool
	local function piece(name, size, offset, color, ball)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Wood
		p.CanCollide = false
		p.Massless = true
		p.CanQuery = false
		if ball then
			p.Shape = Enum.PartType.Ball
		end
		p.CFrame = handle.CFrame * offset
		p.Parent = tool
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = p
	end
	piece("Barrel", Vector3.new(0.5, 2.6, 0.5), CFrame.new(0, 2.05, 0), Color3.fromRGB(196, 150, 96))
	piece("Taper", Vector3.new(0.4, 0.8, 0.4), CFrame.new(0, 0.95, 0), Color3.fromRGB(196, 150, 96))
	piece("Knob", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, -0.8, 0), Color3.fromRGB(30, 28, 30), true)
	return tool
end

-- the manager's store sells the bat (PizzeriaEconomy gives out copies of this one)
do
	local shopTools = ServerStorage:FindFirstChild("ShopTools") or Instance.new("Folder")
	shopTools.Name = "ShopTools"
	shopTools.Parent = ServerStorage
	if not shopTools:FindFirstChild("BaseballBat") then
		local bat = makeBat()
		bat.Name = "BaseballBat"
		bat.CanBeDropped = true
		bat.Parent = shopTools
	end
end

-- WarArsenal hands out the Domino's guns / bats and the pizzeria bat crates through here
do
	local giveHook = ServerStorage:FindFirstChild("WarGive") or Instance.new("BindableFunction")
	giveHook.Name = "WarGive"
	giveHook.Parent = ServerStorage
	giveHook.OnInvoke = function(player, kind, extra) -- ("Gun", weaponId?) / ("Bat") / ("Attachment", id) / ("Ammo", rounds)
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then
			return false
		end
		if kind == "Gun" then
			giveGun(player, extra)
			return true
		elseif kind == "Attachment" then
			return giveAttachment(player, extra, 1)
		elseif kind == "Ammo" then
			addReserve(player, tonumber(extra) or 30)
			return true
		elseif kind == "Bat" then
			makeBat().Parent = backpack
			return true
		end
		return false
	end
end

-- bats get dropped onto random hiding spots (furniture) each round
local function placeBats()
	local spots = {}
	for _, part in workspace.Store:GetDescendants() do
		if part:IsA("BasePart") and CollectionService:HasTag(part, "GunSpot") then
			table.insert(spots, part)
		end
	end
	for _ = 1, math.min(D("BatsPerRound"), #spots) do
		local spot = table.remove(spots, math.random(#spots))
		local bat = makeBat()
		bat.Handle.CFrame = CFrame.new(spot.Position + Vector3.new(0, 2.5, 0)) * CFrame.Angles(math.pi / 2, math.random() * 6, 0)
		bat.Parent = workspace
	end
end

local function breakChair(tool, character)
	local handle = tool:FindFirstChild("Handle")
	for _, part in tool:GetChildren() do
		if part:IsA("BasePart") and part ~= handle then
			for _, child in part:GetChildren() do
				child:Destroy()
			end
			part.Parent = workspace.Debris
			part.CanCollide = true
			part.Massless = false
			part.CollisionGroup = "Debris"
			part.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 30, 10 + math.random() * 15, (math.random() - 0.5) * 30)
			part.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 20
			Debris:AddItem(part, 3)
		end
	end
	local head = character:FindFirstChild("Head")
	popup(head, "CRASH!", Color3.fromRGB(255, 190, 120))
	tool:Destroy()
end

local function pickUpChair(player, model)
	local character = player.Character
	if not isAlive(character) or RagdollKit.IsRagdolled(character) or not model.Parent then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if character:FindFirstChild("Chair") or (backpack and backpack:FindFirstChild("Chair")) then
		notify(player, "You can only carry one chair!")
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = "Chair"
	tool.ToolTip = "Click to smash"
	tool.CanBeDropped = false
	tool:SetAttribute("Melee", "Chair")
	tool:SetAttribute("Hits", 0)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.CFrame = CFrame.new()
	handle.Parent = tool
	local pivot = model:GetPivot()
	local _, size = model:GetBoundingBox()
	-- held by the top of its back, legs pointing forward-down
	local hold = CFrame.Angles(0, math.pi, 0) * CFrame.new(0, -(size.Y - 0.4), model.Name == "Chair" and 0.75 or 0)
	local hadGun = false
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part:GetAttribute("HasGun") then
			hadGun = true
		end
		local copy = part:Clone()
		for _, child in copy:GetChildren() do
			child:Destroy() -- no old welds or prompts
		end
		for _, tag in CollectionService:GetTags(copy) do
			CollectionService:RemoveTag(copy, tag)
		end
		copy.Anchored = false
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CanTouch = false
		copy.Massless = true
		copy.CFrame = hold * pivot:ToObjectSpace(part.CFrame)
		copy.Parent = tool
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = copy
		weld.Parent = copy
	end
	model:Destroy()
	tool.Parent = character -- equipped straight away
	if hadGun then
		giveGun(player)
		notify(player, "A COUCH BLASTER fell out of the chair!")
	end
end

local function setupChairs()
	for _, model in workspace.Store:GetDescendants() do
		if model:IsA("Model") and (model.Name == "Chair" or model.Name == "Stool") and model.PrimaryPart then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "PickupPrompt"
			prompt.ActionText = "Pick up"
			prompt.ObjectText = model.Name
			prompt.KeyboardKeyCode = Enum.KeyCode.Q
			prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.UIOffset = Vector2.new(0, 60) -- don't sit on top of the Search prompt
			prompt.Parent = model.PrimaryPart
			prompt.Triggered:Connect(function(player)
				pickUpChair(player, model)
			end)
		end
	end
end

local function swing(player)
	local character = player.Character
	if not isAlive(character) or RagdollKit.IsRagdolled(character) then
		return
	end
	local tool = character:FindFirstChildOfClass("Tool")
	local kind = tool and tool:GetAttribute("Melee")
	local info = kind and MELEE[kind]
	if not info then
		return
	end
	local now = os.clock()
	if (lastSwing[player] or 0) + info.cooldown > now then
		return
	end
	lastSwing[player] = now
	gunFxRemote:FireAllClients("SwingAnim", character, kind)
	task.wait(info.windup)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not isAlive(character) or RagdollKit.IsRagdolled(character) or tool.Parent ~= character or not root then
		return
	end
	local look = root.CFrame.LookVector
	local power = D(info.power)
	local box = root.CFrame * CFrame.new(0, info.height, -info.forward)
	local hitSomething = false
	for minion, hit in meleeTargets(box, info.size, box.Position) do
		hitSomething = true
		hitMinion(minion, hit.part, look, power, D(info.damage), info.lift, character, true)
	end
	if hitInFront(character, root, look, power, info.forward + 2) then
		hitSomething = true
	end
	if kind == "Chair" and hitSomething then
		local hits = (tool:GetAttribute("Hits") or 0) + 1
		tool:SetAttribute("Hits", hits)
		if hits >= D("ChairHits") then
			breakChair(tool, character)
		end
	end
end

actionRemote.OnServerEvent:Connect(function(player, action, arg, extra)
	if action == "Shoot" then
		shoot(player, arg, extra == true)
	elseif action == "FireMode" then
		local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
		local w = tool and Weapons.Get(tool:GetAttribute("WeaponId") or "")
		if w and #w.Modes > 1 then
			local at = table.find(w.Modes, tool:GetAttribute("Mode")) or 1
			tool:SetAttribute("Mode", w.Modes[at % #w.Modes + 1])
		end
	elseif action == "Attach" then
		setAttachment(player, arg, typeof(extra) == "string" and extra or nil)
	elseif action == "Kick" then
		kick(player)
	elseif action == "Swing" then
		swing(player)
	elseif action == "Reload" then
		reload(player)
	elseif action == "Stance" then
		if arg == "Stand" or arg == "Crouch" or arg == "Prone" then
			local character = player.Character
			if character then
				character:SetAttribute("Stance", arg)
			end
		end
	elseif action == "Flashlight" then
		local character = player.Character
		if character then
			character:SetAttribute("FlashlightOn", not character:GetAttribute("FlashlightOn"))
		end
	elseif action == "Fell" then
		local character = player.Character
		if isAlive(character) and not RagdollKit.IsRagdolled(character) then
			RagdollKit.Ragdoll(character, { FlingPower = 10, FlingUp = 0, SpinPower = 4, GetUpAfter = 1.5 })
		end
	end
end)

------------------------------------------------------------------
-- ANTI-CLIP: fast-flying minion bodies never pass through or sink into
-- walls, floors and furniture. Each frame we check the path every big body
-- part took; if it went through something solid it gets put back on the
-- surface and bounces off instead. (Things it hits hard enough still break.)
------------------------------------------------------------------

local CLIP_PARTS = { "Pelvis", "Torso", "Chest", "Head" }
local clipParams = RaycastParams.new()
clipParams.FilterType = Enum.RaycastFilterType.Exclude
local lastSpot = setmetatable({}, { __mode = "k" })

RunService.Heartbeat:Connect(function(dt)
	local ignore = { minionsFolder, workspace.Debris }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	clipParams.FilterDescendantsInstances = ignore
	local maxSpeed = D("MaxRagdollSpeed")
	for _, minion in minionsFolder:GetChildren() do
		if not RagdollKit.IsRagdolled(minion) then
			for _, name in CLIP_PARTS do
				local part = minion:FindFirstChild(name)
				if part then
					lastSpot[part] = nil
				end
			end
			continue
		end
		for _, name in CLIP_PARTS do
			local part = minion:FindFirstChild(name)
			if not part then
				continue
			end
			local v = part.AssemblyLinearVelocity
			if v.Magnitude > maxSpeed then
				v = v.Unit * maxSpeed
				part.AssemblyLinearVelocity = v
			end
			local here = part.Position
			local before = lastSpot[part]
			if before and (here - before).Magnitude > 0.4 then
				local hit = workspace:Raycast(before, here - before, clipParams)
				if hit and hit.Instance.CanCollide then
					local speed = (here - before).Magnitude / math.max(dt, 1 / 240)
					local breaksIt = BreakKit.IsBreakable(hit.Instance) and speed >= BreakKit.ToughnessOf(hit.Instance)
					if not breaksIt then
						-- went through something it shouldn't: sit it back on the surface and bounce
						local radius = math.min(part.Size.X, part.Size.Y, part.Size.Z) / 2 + 0.05
						local fixed = hit.Position + hit.Normal * radius
						part.CFrame = part.CFrame.Rotation + fixed
						local into = v:Dot(hit.Normal)
						if into < 0 then
							part.AssemblyLinearVelocity = (v - hit.Normal * into * 1.3) * 0.7
						end
						here = fixed
					end
				end
			end
			lastSpot[part] = here
		end
	end
end)

------------------------------------------------------------------
-- Broken bones
------------------------------------------------------------------

RagdollKit.BoneBroken.Event:Connect(function(character, limb)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if limb.Name:find("Leg") or limb.Name:find("Foot") then
		character:SetAttribute("BrokenLegs", (character:GetAttribute("BrokenLegs") or 0) + 1)
	elseif limb.Name:find("Arm") or limb.Name:find("Hand") then
		character:SetAttribute("BrokenArms", (character:GetAttribute("BrokenArms") or 0) + 1)
	end
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		humanoid.Health = math.max(1, humanoid.Health - D("BoneDamage")) -- hurts, never finishes you
		notify(player, ("CRACK! Your %s is broken!"):format(limb.Name:gsub("%u", function(c) return " " .. c:lower() end):sub(2)))
	else
		-- broken bones hurt minions too, but a kick that cracks one never knocks it out
		humanoid.Health = math.max(1, humanoid.Health - D("BoneDamage") * 2)
	end
end)

------------------------------------------------------------------
-- Players
------------------------------------------------------------------

-- (the old lobby room is gone: between shifts everyone waits in the viewing room - WarServer)

-- WarServer picks the spot: the viewing room, or your team's spawn while a shift is on
local function spawnPoint(player)
	local warSpawn = ServerStorage:FindFirstChild("WarSpawnFor")
	if warSpawn and player then
		local ok, cf = pcall(warSpawn.Invoke, warSpawn, player)
		if ok and typeof(cf) == "CFrame" then
			return cf
		end
	end
	if gameState:GetAttribute("Phase") == "Playing" then
		local map = workspace:FindFirstChild("Store")
		local spawn = map and map:FindFirstChild("PlayerSpawn", true)
		if spawn then
			return spawn.CFrame
		end
	end
	return nil
end

local function onCharacter(character)
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		player:SetAttribute("Reserve", 0) -- fresh life, no spare ammo
		if hoodMode() and gameState:GetAttribute("Phase") == "Playing" and player:GetAttribute("WarTeam") ~= "Dominos" then
			task.defer(giveGun, player) -- HOOD: the pizzeria starts the shift with a gun and a spare mag (Domino's has to find theirs)
		end
	end
	BreakKit.MarkCharacter(character)
	BreakKit.WatchBody(character)
	-- every player carries a flashlight; each player's screen draws the beams (MinionClient).
	-- Avatars swap in a new Head while they load, so the light is re-added whenever that happens.
	local function addHeadLight(head)
		if head.Name == "Head" and head:IsA("BasePart") and not head:FindFirstChild("Flashlight") then
			local light = Instance.new("SpotLight")
			light.Name = "Flashlight"
			light.Face = Enum.NormalId.Front
			light.Enabled = false
			light.Parent = head
		end
	end
	if character:GetAttribute("FlashlightOn") == nil then
		character:SetAttribute("FlashlightOn", true)
	end
	character.ChildAdded:Connect(addHeadLight)
	local head = character:FindFirstChild("Head")
	if head then
		addHeadLight(head)
	end
	task.defer(function()
		local root = character:WaitForChild("HumanoidRootPart", 5)
		local target = spawnPoint(player)
		if root and target then
			character:PivotTo(target * CFrame.new((math.random() - 0.5) * 4, 3.5, (math.random() - 0.5) * 4))
		end
	end)
end

local function onPlayer(player)
	player.CharacterAdded:Connect(onCharacter)
	-- no body until you've picked from the menu (WarServer loads you then)
	task.defer(function()
		if not player.Character and player:GetAttribute("InMatch") then
			player:LoadCharacter()
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerRemoving:Connect(function(player)
	lastShot[player] = nil
	lastKick[player] = nil
end)

local function anyPlayerAlive()
	for _, player in Players:GetPlayers() do
		if isAlive(player.Character) then
			return true
		end
	end
	return false
end

------------------------------------------------------------------
-- Rounds
------------------------------------------------------------------

local function clearMinions()
	minionsFolder:ClearAllChildren()
	table.clear(brains)
end

-- (the old lobby menu is gone: the viewing room's clock starts the shift - WarServer -> WarStart.
-- LobbyAction stays as a remote so nothing old errors, but it can't start anything any more.)
local startRequested = false

local function loadEveryone()
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InMatch") then
			player:LoadCharacter()
		end
	end
end

-- the viewing room's wait is over (WarServer): same as someone pressing START
do
	local warStart = ServerStorage:WaitForChild("WarStart", 10)
	if warStart then
		warStart.Event:Connect(function()
			if gameState:GetAttribute("Phase") == "Lobby" then
				startRequested = true
				gameState:SetAttribute("StartedBy", "the clock")
			end
		end)
	end
end

local function clock(seconds)
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

while #Players:GetPlayers() == 0 do
	task.wait(0.5)
end

while true do
	-- LOBBY: wait for someone to press START
	clearMinions()
	gameState:SetAttribute("Phase", "Lobby")
	gameState:SetAttribute("Wave", 0)
	gameState:SetAttribute("TimeLeft", 0)
	startRequested = false
	loadEveryone()
	while not startRequested do
		local left = gameState:GetAttribute("WarCountdown")
		setStatus(left and ("VIEWING ROOM  -  the shift starts in %s"):format(clock(left)) or "VIEWING ROOM  -  waiting for players")
		task.wait(0.25)
	end

	-- build the chosen map
	local mapName = gameState:GetAttribute("Map")
	setStatus(("Loading the %s..."):format(mapName == "Mansion" and "mansion" or "store"))
	if not resetMap(mapName) then
		setStatus("Couldn't build the map (see setup guide)")
		task.wait(5)
		continue
	end
	setupDoors()
	-- (chairs retired: the bat is the one melee weapon)
	hideGuns() -- search while the countdown runs
	placeBats()
	gameState:SetAttribute("HoodResult", nil)
	gameState:SetAttribute("Phase", "Playing")
	loadEveryone()

	for t = D("Intermission"), 1, -1 do
		setStatus((hoodMode() and "Your shift starts in %d... check your phone" or "Minions arrive in %d... grab a weapon and find a hiding spot!"):format(t))
		task.wait(1)
	end

	-- the round: waves keep coming until the timer runs out, every minion is dead, or you are
	local total = gameState:GetAttribute("MinionsPerRound")
	local roundEnd = os.clock() + gameState:GetAttribute("RoundTime")
	local spawned, wave, lastWave = 0, 0, -math.huge
	local survived
	while true do
		local timeLeft = roundEnd - os.clock()
		gameState:SetAttribute("TimeLeft", math.max(0, math.floor(timeLeft)))
		if gameState:GetAttribute("HoodResult") then
			survived = gameState:GetAttribute("HoodResult") == "Win" -- HOOD: HoodGame decides how the shift ends
			break
		elseif not anyPlayerAlive() then
			survived = false
			break
		elseif hoodMode() then
			task.wait(0.5)
			continue -- HOOD: no minion waves
		elseif timeLeft <= 0 or (spawned >= total and aliveMinionCount() == 0) then
			survived = true
			break
		end
		if spawned < total and (aliveMinionCount() == 0 or os.clock() - lastWave >= D("WaveTime")) then
			wave += 1
			lastWave = os.clock()
			gameState:SetAttribute("Wave", wave)
			local count = math.min(D("WaveSize") + (wave - 1) * D("WaveGrowth"), total - spawned)
			setStatus(("WAVE %d: %d minions incoming!"):format(wave, count))
			for _ = 1, count do
				if aliveMinionCount() < D("MaxMinions") then
					local minion = spawnMinion()
					spawned += 1
					if minion and wave == 1 and mapName == "Mansion" and D("MansionRush") > 0.5 then
						-- the first mansion wave bursts straight into the middle of the house
						local brain = brains[minion]
						local center = houseCenter()
						if center and brain then
							brain.rush = center
							brain.rushUntil = os.clock() + 25
						end
					end
				end
				task.wait(0.6)
			end
		end
		setStatus(("WAVE %d  -  %d minions left  -  %s"):format(wave, total - spawned + aliveMinionCount(), clock(timeLeft)))
		task.wait(0.5)
	end

	gameState:SetAttribute("Phase", "Ended")
	local where = mapName == "Mansion" and "THE MANSION" or "THE STORE"
	if hoodMode() then
		setStatus(gameState:GetAttribute("HoodText") or (survived and "You made it through the night." or "It got you."))
	else
		setStatus(survived and ("YOU SURVIVED " .. where .. "!") or "The minions won... *burp*")
	end
	notifyRemote:FireAllClients(survived and "VICTORY!" or "GAME OVER")
	task.wait(6)
end
