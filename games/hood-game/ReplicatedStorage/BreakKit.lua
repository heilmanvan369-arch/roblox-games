--[[
	BreakKit  (ModuleScript)
	WHERE: ReplicatedStorage  ->  name it exactly "BreakKit"

	Makes things smash. Any part with the tag "Breakable" shatters into
	chunks when something hits it hard enough. How hard is "hard enough"
	depends on what it is (its "Kind"):

	  Glass   - windows, shatters easily
	  Door    - doors
	  Prop    - furniture, lamps, cushions
	  Ceiling - ceilings and upstairs floors
	  Wall    - walls (toughest)

	DIALS: while play-testing, click ReplicatedStorage > BreakDials and
	change the toughness numbers. Lower = easier to smash.
	One part tougher than the rest? Give it a number attribute "Toughness".
	Never want a part to break? Give it a true/false attribute "Unbreakable".

	Imported a model from the Toolbox? Make it all smashable from the Command Bar:
	  require(game.ReplicatedStorage.BreakKit).TagAll(workspace.MyModel)
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BreakKit = {}

BreakKit.TAG = "Breakable"

BreakKit.DEFAULT_DIALS = {
	GlassToughness = 20, -- speed needed to smash a window
	DoorToughness = 40,
	PropToughness = 35,
	CeilingToughness = 150, -- ceilings are MUCH tougher than walls (55), so minions only go through when they have to
	WallToughness = 55,
	DebrisLifetime = 3, -- seconds before broken bits disappear
	MaxDebris = 120, -- cap on broken bits at once (lower = higher FPS)
	OverkillRadius = 4, -- really big hits also break things this close by
	-- how much of a PLAYER's kick/swing/shove counts against each kind of thing
	-- (lower = harder for players to break it; minions are unaffected)
	PlayerGlassPower = 0.5, -- windows: semi-difficult (needs a short run-up kick)
	PlayerDoorPower = 0.55, -- doors: very hard (full sprint kick)
	PlayerWallPower = 0.5, -- walls: incredibly hard (basically never)
	PlayerCeilingPower = 0.5,
	PlayerPropPower = 1, -- furniture and props break normally
	KickedBodyPower = 0.75, -- a minion you kicked flying into things hits this much softer
}

-- Fires (part, hitPoint, velocity) right before a part shatters
BreakKit.Broken = Instance.new("BindableEvent")

local DIALS_NAME = "BreakDials"

local function dial(name)
	local folder = ReplicatedStorage:FindFirstChild(DIALS_NAME)
	local value = folder and folder:GetAttribute(name)
	if value == nil then
		value = BreakKit.DEFAULT_DIALS[name]
	end
	return value
end

local function getDebrisFolder()
	local folder = workspace:FindFirstChild("Debris")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Debris"
		folder.Parent = workspace
	end
	return folder
end

function BreakKit.KindOf(part)
	local kind = part:GetAttribute("Kind")
	if kind then
		return kind
	end
	local material = part.Material
	if material == Enum.Material.Glass or material == Enum.Material.ForceField then
		return "Glass"
	elseif material == Enum.Material.Wood or material == Enum.Material.WoodPlanks or material == Enum.Material.Fabric then
		return "Prop"
	end
	return "Wall"
end

function BreakKit.ToughnessOf(part)
	local custom = part:GetAttribute("Toughness")
	if custom then
		return custom
	end
	return dial(BreakKit.KindOf(part) .. "Toughness") or dial("WallToughness")
end

function BreakKit.IsBreakable(part)
	return part
		and part:IsA("BasePart")
		and part.Parent ~= nil
		and CollectionService:HasTag(part, BreakKit.TAG)
		and not part:GetAttribute("Unbreakable")
		and not part:GetAttribute("Breaking")
end

local function randomVector()
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2
end

-- Shatter a part right now, no questions asked
function BreakKit.Break(part, point, velocity)
	if not part.Parent or part:GetAttribute("Breaking") then
		return
	end
	part:SetAttribute("Breaking", true)
	velocity = velocity or Vector3.zero
	BreakKit.Broken:Fire(part, point or part.Position, velocity)

	local folder = getDebrisFolder()
	local kind = BreakKit.KindOf(part)
	local chunkSize = kind == "Glass" and 1.2 or 2.5
	local size = part.Size
	local nx = math.clamp(math.round(size.X / chunkSize), 1, 3)
	local ny = math.clamp(math.round(size.Y / chunkSize), 1, 3)
	local nz = math.clamp(math.round(size.Z / chunkSize), 1, 3)
	local budget = dial("MaxDebris") - #folder:GetChildren()
	if nx * ny * nz > budget then
		nx, ny, nz = 1, 1, 1
	end

	if budget > 0 then
		local piece = Vector3.new(size.X / nx, size.Y / ny, size.Z / nz)
		local speed = math.min(velocity.Magnitude * 0.5, 50)
		local direction = velocity.Magnitude > 0.01 and velocity.Unit or Vector3.zero
		local inherited = part.Anchored and Vector3.zero or part.AssemblyLinearVelocity
		local lifetime = dial("DebrisLifetime")
		for ix = 0, nx - 1 do
			for iy = 0, ny - 1 do
				for iz = 0, nz - 1 do
					local offset = Vector3.new(
						(ix + 0.5) * piece.X - size.X / 2,
						(iy + 0.5) * piece.Y - size.Y / 2,
						(iz + 0.5) * piece.Z - size.Z / 2
					)
					local chunk = Instance.new("Part")
					chunk.Name = "Chunk"
					chunk.Size = piece * (0.75 + math.random() * 0.2)
					chunk.CFrame = part.CFrame * CFrame.new(offset) * CFrame.Angles(math.random() * 0.4, math.random() * 0.4, math.random() * 0.4)
					-- see-through door panels carry the color of their wood (ChunkColor/ChunkMaterial)
					local chunkColor = part:GetAttribute("ChunkColor")
					local chunkMaterial = part:GetAttribute("ChunkMaterial")
					chunk.Color = typeof(chunkColor) == "Color3" and chunkColor or part.Color
					chunk.Material = (chunkMaterial and Enum.Material[chunkMaterial]) or part.Material
					chunk.Transparency = chunkColor and 0 or part.Transparency
					chunk.Reflectance = part.Reflectance
					chunk.TopSurface = Enum.SurfaceType.Smooth
					chunk.BottomSurface = Enum.SurfaceType.Smooth
					chunk.CanTouch = false
					chunk.CanQuery = false
					chunk.CastShadow = false
					chunk.CollisionGroup = "Debris"
					chunk.Parent = folder
					chunk.AssemblyLinearVelocity = inherited + direction * speed * (0.6 + math.random() * 0.6) + randomVector() * 8
					chunk.AssemblyAngularVelocity = randomVector() * 10
					Debris:AddItem(chunk, lifetime + math.random())
				end
			end
		end
	end
	part:Destroy()
end

-- Something hit this part at this speed. Breaks it if the hit was hard enough.
-- Returns true + the part's toughness if it broke.
function BreakKit.Impact(part, point, velocity, speedOverride)
	if not BreakKit.IsBreakable(part) then
		return false
	end
	local speed = speedOverride or velocity.Magnitude
	local toughness = BreakKit.ToughnessOf(part)
	if speed < toughness then
		return false
	end
	BreakKit.Break(part, point, velocity)

	-- huge hits take neighbours with them
	if speed >= toughness * 2 then
		for _, other in workspace:GetPartBoundsInRadius(point, dial("OverkillRadius")) do
			if BreakKit.IsBreakable(other) and BreakKit.ToughnessOf(other) <= speed / 2 then
				BreakKit.Break(other, point, velocity * 0.7)
			end
		end
	end
	return true, toughness
end

-- A player hitting something: walls, doors and windows are much harder for players to break.
function BreakKit.PlayerImpact(part, point, velocity, speedOverride, extraScale)
	if not BreakKit.IsBreakable(part) then
		return false
	end
	local kind = part:GetAttribute("Kind") or "Prop"
	local scale = (dial("Player" .. kind .. "Power") or 1) * (extraScale or 1)
	local speed = (speedOverride or velocity.Magnitude) * scale
	return BreakKit.Impact(part, point, velocity * scale, speed)
end

-- Tag everything inside a model so it can smash. Skips parts named "Floor".
function BreakKit.TagAll(container, kind)
	local count = 0
	local list = container:GetDescendants()
	if container:IsA("BasePart") then
		table.insert(list, container)
	end
	for _, part in list do
		if part:IsA("BasePart") and part.Name ~= "Floor" and not part:GetAttribute("Unbreakable") then
			CollectionService:AddTag(part, BreakKit.TAG)
			if kind then
				part:SetAttribute("Kind", kind)
			end
			count += 1
		end
	end
	print(("[BreakKit] %d parts can now be smashed"):format(count))
end

------------------------------------------------------------------
-- Flying bodies smash through things (server only)
------------------------------------------------------------------

local watched = setmetatable({}, { __mode = "k" })
local loopStarted = false

local function minToughness()
	return math.min(dial("GlassToughness"), dial("DoorToughness"), dial("PropToughness"), dial("CeilingToughness"), dial("WallToughness"))
end

local function startLoop()
	if loopStarted then
		return
	end
	loopStarted = true
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	RunService.Heartbeat:Connect(function(dt)
		local slowest = minToughness()
		for model in watched do
			if not model.Parent then
				watched[model] = nil
				continue
			end
			if not model:GetAttribute("Ragdolled") then
				continue
			end
			params.FilterDescendantsInstances = { model, getDebrisFolder() }
			local isPlayer = Players:GetPlayerFromCharacter(model) ~= nil
			for _, part in model:GetChildren() do
				if not part:IsA("BasePart") then
					continue
				end
				local velocity = part.AssemblyLinearVelocity
				local speed = velocity.Magnitude
				if speed < slowest then
					continue
				end
				local reach = speed * dt * 1.5 + part.Size.Magnitude * 0.5 + 0.5
				local result = workspace:Raycast(part.Position, velocity.Unit * reach, params)
				if result then
					-- bodies a player just kicked or swung at count as the player's hit (much weaker on walls/doors)
					local kicked = os.clock() - (model:GetAttribute("KickedAt") or -99) < 2
					local broke, toughness
					if kicked then
						broke, toughness = BreakKit.PlayerImpact(result.Instance, result.Position, velocity, nil, dial("KickedBodyPower"))
					else
						broke, toughness = BreakKit.Impact(result.Instance, result.Position, velocity)
					end
					if broke and not isPlayer then
						-- smashing through something slows you down a bit
						local keep = math.clamp(1 - toughness / (speed * 2), 0.35, 0.9)
						for _, p in model:GetChildren() do
							if p:IsA("BasePart") then
								p.AssemblyLinearVelocity *= keep
							end
						end
					end
				end
			end
		end
	end)
end

-- Call once per character/NPC. Whenever it is ragdolled and flying fast,
-- it smashes through anything breakable in its path.
function BreakKit.WatchBody(model)
	assert(RunService:IsServer(), "BreakKit.WatchBody must be called from a server Script")
	startLoop()
	watched[model] = true
end

-- Collision groups so flying debris never trips up players or minions
function BreakKit.SetupServer()
	if not PhysicsService:IsCollisionGroupRegistered("Debris") then
		PhysicsService:RegisterCollisionGroup("Debris")
	end
	if not PhysicsService:IsCollisionGroupRegistered("Characters") then
		PhysicsService:RegisterCollisionGroup("Characters")
	end
	PhysicsService:CollisionGroupSetCollidable("Debris", "Characters", false)
	PhysicsService:CollisionGroupSetCollidable("Debris", "Debris", false)

	local folder = ReplicatedStorage:FindFirstChild(DIALS_NAME)
	if not folder then
		folder = Instance.new("Configuration")
		folder.Name = DIALS_NAME
		folder.Parent = ReplicatedStorage
	end
	for name, default in BreakKit.DEFAULT_DIALS do
		if folder:GetAttribute(name) == nil then
			folder:SetAttribute(name, default)
		end
	end
	getDebrisFolder()
end

-- Put every part of a character into the "Characters" collision group
function BreakKit.MarkCharacter(model)
	local function mark(part)
		if part:IsA("BasePart") then
			part.CollisionGroup = "Characters"
		end
	end
	for _, part in model:GetDescendants() do
		mark(part)
	end
	model.DescendantAdded:Connect(mark)
end

return BreakKit
