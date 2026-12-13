--[[
	INVADERS (Script, ServerScriptService)

	During the shift, blank doppelgangers - faceless, pale, too tall and too thin - keep
	showing up around the pizzeria and get in any way they can: through the front door,
	smashing doors and windows, climbing and jumping over whatever's in the way. Inside,
	they go for the nearest player and hit (damage + knock down, through HoodGame).
	Shoot them, kick them, bat them, run them over (ShopNPCs does the hits); they drop dead.
	Dials in ReplicatedStorage > HoodDials: InvaderEvery, InvaderMax, InvaderDamage.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))
local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))

-- invaders walk straight through furniture; walls, unbroken doors/windows and work stations still stop them
for _, group in { "InvaderGhost", "Furniture", "Debris" } do
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
end
PhysicsService:CollisionGroupSetCollidable("InvaderGhost", "Furniture", false)
PhysicsService:CollisionGroupSetCollidable("InvaderGhost", "Debris", false)
local hoodDials = ReplicatedStorage:WaitForChild("HoodDials")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")
local hurtHook = ServerStorage:WaitForChild("HoodHurt")

local DEFAULTS = {
	InvaderEvery = 30, -- seconds between waves (give or take a third)
	InvaderMax = 5, -- most alive at once
	InvaderDamage = 20, -- per hit
	InvaderGraceTime = 150, -- seconds of peace at the start of each shift, to get working
	InvaderRampTime = 180, -- then the most allowed at once climbs from 1 to InvaderMax over this long
}
for name, value in DEFAULTS do
	if hoodDials:GetAttribute(name) == nil then
		hoodDials:SetAttribute(name, value)
	end
end
local function V(name)
	local v = hoodDials:GetAttribute(name)
	return v == nil and DEFAULTS[name] or v
end

local SKIN = Color3.fromRGB(232, 205, 182)
local SHOP = Vector3.new(630, 4, -40)
-- where they come from: all round the outside of the pizzeria
local SPAWNS = {
	Vector3.new(518, 4, -80), Vector3.new(518, 4, 10), Vector3.new(600, 4, -150), Vector3.new(700, 4, -140),
	Vector3.new(805, 4, -60), Vector3.new(805, 4, 0), Vector3.new(655, 4, 15),
}

local folder = workspace:FindFirstChild("Invaders") or Instance.new("Folder")
folder.Name = "Invaders"
folder.Parent = workspace
local invaders = {}
local rayParams = RaycastParams.new()
local groundParams = RaycastParams.new()
local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Include

local function onShift()
	return gameState:GetAttribute("Phase") == "Playing" and gameState:GetAttribute("ShiftOn") == true and hoodDials:GetAttribute("JobMode") == "Pizza"
end

local function building()
	local map = workspace:FindFirstChild("Store")
	return map and map:FindFirstChild("Work at a  Pizza Place Building")
end

-- the stuff players work at keeps its collision; everything small that isn't a wall becomes Furniture
local STATIONS = { ["Cash Register"] = true, ["Kitchen Convyer"] = true, ["Oven door"] = true, ["Door"] = true, ["Front Door"] = true, ["Front Window"] = true, ["Window Left Side"] = true, ["Hall Window"] = true }
local function markFurniture(b)
	if b:GetAttribute("FurnitureMarked") then
		return
	end
	b:SetAttribute("FurnitureMarked", true)
	for _, p in b:GetDescendants() do
		if p:IsA("BasePart") and p.CollisionGroup == "Default" and not CollectionService:HasTag(p, "Breakable") then
			local station = false
			local a = p.Parent
			while a and a ~= b do
				station = station or STATIONS[a.Name] == true
				a = a.Parent
			end
			local s = p.Size
			local long, thin = math.max(s.X, s.Z), math.min(s.X, s.Z)
			local wall = long >= 10 or s.Y >= 6 or p:IsA("TrussPart") or (s.Y >= 3 and thin < 1.2 and long >= 3)
			if not station and not wall then
				p.CollisionGroup = "Furniture"
			end
		end
	end
end

-- the front doors' push pads go flying with the glass
BreakKit.Broken.Event:Connect(function(part, _, velocity)
	local door = part.Parent
	if not door or door.Name ~= "Front Door" then
		return
	end
	for _, pad in door:GetChildren() do
		if pad:IsA("BasePart") and pad ~= part and not CollectionService:HasTag(pad, "Breakable") then
			pad.Anchored = false
			pad.CollisionGroup = "Debris"
			pad.AssemblyLinearVelocity = velocity * 0.6 + Vector3.new(math.random(-6, 6), 14, math.random(-6, 6))
			pad.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
			Debris:AddItem(pad, 10)
		end
	end
end)

-- every way in on the ground floor: doors and window panes (smash or dive through)
local function entrances()
	local list = {}
	local b = building()
	for _, p in (b and b:GetDescendants() or {}) do
		if p:IsA("BasePart") and CollectionService:HasTag(p, "Breakable") and p.Position.Y - p.Size.Y / 2 < 8 then
			table.insert(list, { pos = p.Position, part = p })
		end
	end
	if #list == 0 then
		table.insert(list, { pos = Vector3.new(547, 5, -34) })
	end
	return list
end
-- fastest way to the target; or any other way in when this one's no good
local function pickEntrance(pos, target, avoid)
	local list = entrances()
	if avoid then
		local others = {}
		for _, e in list do
			if (e.pos - avoid).Magnitude > 8 then
				table.insert(others, e)
			end
		end
		if #others > 0 then
			return others[math.random(#others)]
		end
	end
	local best, bd
	for _, e in list do
		local d = (e.pos - pos).Magnitude + (e.pos - target).Magnitude
		if not bd or d < bd then
			best, bd = e, d
		end
	end
	return best
end
local function isInside(pos)
	local b = building()
	if not b then
		return false
	end
	-- under the building's ceiling = inside
	roofParams.FilterDescendantsInstances = { b }
	return workspace:Raycast(pos, Vector3.new(0, 30, 0), roofParams) ~= nil
end

local function makeInvader(pos)
	local desc = Instance.new("HumanoidDescription")
	for _, key in { "HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor" } do
		desc[key] = SKIN
	end
	desc.HeightScale, desc.WidthScale, desc.DepthScale = 1.15, 0.8, 0.85 -- too tall, too thin
	local ok, m = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not m then
		return nil
	end
	m.Name = "Invader"
	for _, d in m:GetDescendants() do
		if d:IsA("Decal") or d:IsA("Clothing") or d:IsA("Accessory") or d:IsA("LuaSourceContainer") then
			d:Destroy() -- no face, no clothes, nothing
		elseif d:IsA("BasePart") then
			d.Color = SKIN
			d.Material = Enum.Material.SmoothPlastic
		end
	end
	local humanoid = m:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	pcall(m.ScaleTo, m, hoodDials:GetAttribute("PlayerScale") or 0.88)
	groundParams.FilterDescendantsInstances = { folder }
	local ground = workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), groundParams)
	m:PivotTo(CFrame.new((ground and ground.Position or pos) + Vector3.new(0, 4, 0), SHOP))
	m:SetAttribute("Invader", true)
	m:SetAttribute("NoIdle", true)
	CollectionService:AddTag(m, "ShopNPC") -- shots, kicks, swings, carts (ShopNPCs)
	m.Parent = folder
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CollisionGroup = "InvaderGhost"
			pcall(p.SetNetworkOwner, p, nil)
		end
	end
	-- the normal walk, played wrong
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://913402848"
	local okTrack, track = pcall(animator.LoadAnimation, animator, anim)
	if okTrack then
		track.Looped = true
		track:Play()
	end
	return { model = m, humanoid = humanoid, root = m.HumanoidRootPart, track = okTrack and track or nil, phase = "Approach", entry = nil, lastPos = pos, lastCheck = os.clock(), stuckSince = nil, stuckLevel = 0, lastHit = 0, nextTwitch = 0, diveUntil = 0 }
end

local function nearestPlayer(pos)
	local best, bestRoot, bd
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r and h and h.Health > 0 and not c:GetAttribute("Eaten") and (r.Position - SHOP).Magnitude < 110 then
			local d = (r.Position - pos).Magnitude
			if not bd or d < bd then
				best, bestRoot, bd = p, r, d
			end
		end
	end
	return best, bestRoot
end

local function ignoreList()
	local ignore = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	return ignore
end

-- can any player see this spot? (close enough and nothing in between)
local function seen(pos)
	rayParams.FilterDescendantsInstances = ignoreList()
	for _, p in Players:GetPlayers() do
		local head = p.Character and p.Character:FindFirstChild("Head")
		if head and (head.Position - pos).Magnitude < 90 and not workspace:Raycast(head.Position, pos - head.Position, rayParams) then
			return true
		end
	end
	return false
end

-- throw itself through: smash whatever's there, ragdoll through the gap, get up ~1s later
local function dive(v, toward, part)
	local pos = v.root.Position
	local flat = Vector3.new(toward.X - pos.X, 0, toward.Z - pos.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	if part and part.Parent and BreakKit.IsBreakable(part) then
		BreakKit.Break(part, part.Position, flat.Unit * 60)
		fxRemote:FireAllClients("Sound", "DoorHit", part.Position)
	end
	v.diveUntil = os.clock() + 1.6
	v.root.CFrame = CFrame.lookAt(pos + Vector3.new(0, 1, 0), pos + Vector3.new(0, 1, 0) + flat)
	pcall(RagdollKit.Ragdoll, v.model, { FlingPower = 30 + math.min(flat.Magnitude, 12) * 2.5, FlingUp = 0.28, SpinPower = 2, GetUpAfter = 1 }, flat.Unit)
	task.delay(1.1, function()
		if v.model.Parent and v.humanoid.Health > 0 and RagdollKit.IsRagdolled(v.model) then
			pcall(RagdollKit.Unragdoll, v.model)
		end
	end)
end

local function think(v)
	if os.clock() < v.diveUntil or RagdollKit.IsRagdolled(v.model) or v.model:GetAttribute("Ragdolled") then
		v.lastPos, v.lastCheck = v.root.Position, os.clock()
		return
	end
	local pos = v.root.Position
	local player, proot = nearestPlayer(pos)
	local target = proot and proot.Position or SHOP
	local inside = isInside(pos)
	if inside then
		v.phase = "Inside"
	elseif v.phase == "Inside" and not (proot and (proot.Position - pos).Magnitude < 12) then
		v.phase = "Approach" -- knocked back out, or chasing someone who left
	end
	local goal
	if v.phase == "Approach" then
		if not v.entry or (v.entry.part and not v.entry.part.Parent and (v.entry.pos - pos).Magnitude > 12) then
			v.entry = pickEntrance(pos, target)
		end
		goal = v.entry.pos
		local flat = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
		-- at a window/door: dive straight through it when that's the quick way in
		if flat.Magnitude < 7 and not v.dived then
			v.dived = true
			local through = goal + (Vector3.new(target.X - goal.X, 0, target.Z - goal.Z).Unit * 4)
			if math.random() < 0.65 then
				dive(v, through, v.entry.part)
				return
			end
		end
		if flat.Magnitude < 3 then
			-- in the gap: keep walking in, toward the player
			goal = target
		end
	else
		goal = target
	end
	-- jerky: lurch, freeze, lurch (no freezing while it's trying to get unstuck)
	if os.clock() > v.nextTwitch then
		v.nextTwitch = os.clock() + 0.25 + math.random() * 0.9
		local still = v.stuckLevel == 0 and math.random() < 0.2
		v.humanoid.WalkSpeed = still and 0 or 10 + math.random() * 12
		if v.track then
			v.track:AdjustSpeed(still and 0 or 0.6 + math.random() * 1.4)
		end
	end
	-- following a path around a wall it got stuck on
	if v.path then
		local wp = v.path[v.pathIndex]
		if not wp or os.clock() > v.pathUntil then
			v.path = nil
		else
			if (Vector3.new(wp.Position.X - pos.X, 0, wp.Position.Z - pos.Z)).Magnitude < 3 then
				v.pathIndex += 1
				wp = v.path[v.pathIndex] or wp
			end
			if wp.Action == Enum.PathWaypointAction.Jump then
				v.humanoid.Jump = true
			end
			goal = wp.Position
		end
	end
	if v.backUntil and os.clock() < v.backUntil then
		goal = v.backTo
		v.humanoid.WalkSpeed = 14
	end
	v.humanoid:MoveTo(goal)
	-- hit
	if proot and (proot.Position - pos).Magnitude < 4.2 and os.clock() - v.lastHit > 1.3 then
		v.lastHit = os.clock()
		local dir = proot.Position - pos
		hurtHook:Fire(player, V("InvaderDamage"), Vector3.new(dir.X, 0, dir.Z).Unit)
		fxRemote:FireAllClients("Sound", "BodyHit", proot.Position)
	end
	-- stuck watchdog: every 2s it must have moved 2 studs (unless it's busy hitting someone)
	if os.clock() - v.lastCheck < 2 then
		return
	end
	local moved = (pos - v.lastPos).Magnitude
	v.lastPos, v.lastCheck = pos, os.clock()
	for _, p in v.model:GetDescendants() do
		if p:IsA("BasePart") and p.CollisionGroup ~= "InvaderGhost" then
			p.CollisionGroup = "InvaderGhost" -- getting up can reset it
		end
	end
	if moved >= 2 or (proot and (proot.Position - pos).Magnitude < 5) then
		v.stuckSince, v.stuckLevel = nil, 0
		return
	end
	v.stuckSince = v.stuckSince or os.clock()
	v.stuckLevel += 1
	local flat = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
	local dir = flat.Magnitude > 0.1 and flat.Unit or v.root.CFrame.LookVector
	rayParams.FilterDescendantsInstances = ignoreList()
	local hit = workspace:Raycast(pos, dir * 6, rayParams) or workspace:Raycast(pos + Vector3.new(0, 2, 0), dir * 6, rayParams)
	if hit and BreakKit.IsBreakable(hit.Instance) then
		-- something breakable in the way: through it
		dive(v, pos + dir * 8, hit.Instance)
	elseif v.stuckLevel == 1 then
		v.humanoid.Jump = true -- vault it
	elseif v.stuckLevel == 2 then
		-- find a way round (only when stuck, so it stays cheap)
		v.path = nil
		v.humanoid.Jump = true
		local to = v.phase == "Inside" and target or goal
		task.spawn(function()
			local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
			local ok = pcall(path.ComputeAsync, path, pos, to)
			if ok and path.Status == Enum.PathStatus.Success and v.model.Parent then
				v.path, v.pathIndex, v.pathUntil = path:GetWaypoints(), 2, os.clock() + 10
			end
		end)
	elseif v.stuckLevel == 3 or v.stuckLevel == 5 then
		-- back off and take another way in
		v.backTo, v.backUntil = pos - dir * 6, os.clock() + 0.9
		v.phase = inside and "Inside" or "Approach"
		v.entry = pickEntrance(pos, target, v.entry and v.entry.pos)
		v.dived = false
	else
		v.humanoid.Jump = true
		dive(v, pos + dir * 8, nil)
	end
	-- still stuck after ~10s: slip away where nobody's looking (a fresh one comes from outside)
	if os.clock() - v.stuckSince > 10 and not seen(pos) then
		v.model:Destroy()
	end
end

local function clear()
	table.clear(invaders)
	folder:ClearAllChildren()
end

local nextWave = 0
local clock = 0
local shiftStart
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	if clock < 0.3 then
		return
	end
	clock = 0
	if not onShift() then
		if #invaders > 0 or #folder:GetChildren() > 0 then
			clear()
		end
		nextWave = os.clock() + 15
		shiftStart = nil
		return
	end
	shiftStart = shiftStart or os.clock()
	local into = os.clock() - shiftStart - V("InvaderGraceTime")
	local ramp = math.clamp(into / math.max(V("InvaderRampTime"), 1), 0, 1)
	local b = building()
	if b then
		markFurniture(b)
	end
	-- the dead lie there a while, then go
	for i = #invaders, 1, -1 do
		local v = invaders[i]
		if not v.model.Parent then
			table.remove(invaders, i)
			if not v.diedAt then
				nextWave = math.min(nextWave, os.clock() + 4) -- one slipped away: send a fresh one
			end
		elseif v.humanoid.Health <= 0 then
			v.diedAt = v.diedAt or os.clock()
			if os.clock() - v.diedAt > 20 then
				v.model:Destroy()
				table.remove(invaders, i)
			end
		else
			think(v)
		end
	end
	-- a new wave every so often
	if into >= 0 and os.clock() >= nextWave then
		-- slower waves early on: twice the gap at the start of the ramp
		local every = V("InvaderEvery") * (2 - ramp)
		nextWave = os.clock() + every * (0.67 + math.random() * 0.66)
		local alive = 0
		for _, v in invaders do
			if v.humanoid.Health > 0 then
				alive += 1
			end
		end
		local cap = math.floor(1 + (V("InvaderMax") - 1) * ramp)
		for _ = 1, math.random(1, 2) do
			if alive < cap then
				local v = makeInvader(SPAWNS[math.random(#SPAWNS)])
				if v then
					table.insert(invaders, v)
					alive += 1
				end
			end
		end
	end
end)
