--[[
	SHOP NPCs - the Domino's cashier and cook (Script, goes in ServerScriptService)

	Two workers spawn in the Domino's every round (Store > DominosNPCs). Shoot, kick,
	hit or run them over and they go down hard (RagdollKit, pushed from where they
	were hit); they get back up after a few seconds unless they're done for, and stay
	down until the next round. Gunshots spray stylized purple goo out the far side,
	the way the bullet was going, onto whatever's behind them.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")

local PURPLE = Color3.fromRGB(122, 44, 255)
local MAX_SPLATS = 10
local WORKERS = {
	{ name = "Cashier", pos = Vector3.new(-384.5, 3.4, 81), face = Vector3.xAxis, cap = Color3.fromRGB(200, 30, 45) },
	{ name = "Cook", pos = Vector3.new(-396.5, 3.4, 92), face = -Vector3.xAxis, cap = Color3.fromRGB(240, 240, 240), apron = true },
}
local DAMAGE = { Gun = 34, Head = 100, Kick = 15, Swing = 25, SwingHigh = 35 }

local splats = {}

------------------------------------------------------------------
-- The workers
------------------------------------------------------------------

local function weldTo(part, to, offset)
	part.CFrame = to.CFrame * offset
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = to, part
	w.Parent = part
	part.Parent = to.Parent
end

-- a slow back-and-forth arm motion (wiping the counter / stirring)
local function idle(model)
	local shoulder = model:FindFirstChild("RightShoulder", true)
	if not shoulder or not shoulder:IsA("Motor6D") then
		return
	end
	local base = shoulder:GetAttribute("BaseC0") or shoulder.C0
	shoulder:SetAttribute("BaseC0", base)
	shoulder.C0 = base * CFrame.Angles(math.rad(55), 0, math.rad(-10))
	local tween = TweenService:Create(shoulder, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { C0 = base * CFrame.Angles(math.rad(55), 0, math.rad(25)) })
	tween:Play()
	model:SetAttribute("Idling", true)
	return tween
end

local tweens = {}
local function makeWorker(info, folder)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = Color3.fromRGB(150, 105, 75)
	desc.LeftArmColor, desc.RightArmColor = desc.HeadColor, desc.HeadColor
	desc.TorsoColor = Color3.fromRGB(0, 85, 160)
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(30, 32, 40), Color3.fromRGB(30, 32, 40)
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		warn("[ShopNPCs] couldn't build " .. info.name)
		return
	end
	model.Name = info.name
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayName = info.name
	humanoid.BreakJointsOnDeath = false
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.MaxHealth, humanoid.Health = 100, 100
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local root = model.HumanoidRootPart
	local y = info.pos.Y + humanoid.HipHeight + root.Size.Y / 2
	model:PivotTo(CFrame.lookAt(Vector3.new(info.pos.X, y, info.pos.Z), Vector3.new(info.pos.X, y, info.pos.Z) + info.face))
	-- uniform: a cap, and an apron for the cook
	local head = model:FindFirstChild("Head")
	local cap = Instance.new("Part")
	cap.Name = "Cap"
	cap.Size = Vector3.new(1.25, 0.45, 1.3)
	cap.Color = info.cap
	cap.Material = Enum.Material.Fabric
	weldTo(cap, head, CFrame.new(0, 0.55, 0))
	if info.apron then
		local torso = model:FindFirstChild("UpperTorso")
		local apron = Instance.new("Part")
		apron.Name = "Apron"
		apron.Size = Vector3.new(1.7, 1.8, 0.1)
		apron.Color = Color3.fromRGB(245, 245, 240)
		apron.Material = Enum.Material.Fabric
		weldTo(apron, torso, CFrame.new(0, -0.3, -0.55))
	end
	CollectionService:AddTag(model, "ShopNPC")
	model.Parent = folder
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			pcall(p.SetNetworkOwner, p, nil) -- the server runs their physics (steadier ragdolls)
		end
	end
	tweens[model] = idle(model)
	return model
end

local function spawnWorkers(map)
	local folder = map:FindFirstChild("DominosNPCs") or Instance.new("Folder")
	folder.Name = "DominosNPCs"
	folder:ClearAllChildren()
	folder.Parent = map
	for _, info in WORKERS do
		makeWorker(info, folder)
	end
end

------------------------------------------------------------------
-- Purple goo (gunshots only)
------------------------------------------------------------------

-- one purple splat on the wall behind them, the way the bullet was going.
-- No wall within reach = no splat. (Stylized goo, not a wound.)
local function goo(model, hitPart, point, direction)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.05 then
		return
	end
	flat = flat.Unit
	-- where the bullet comes out the far side of the body
	local inside = RaycastParams.new()
	inside.FilterType = Enum.RaycastFilterType.Include
	inside.FilterDescendantsInstances = { model }
	local back = workspace:Raycast(point + flat * 4, -flat * 4, inside)
	local exit = back and back.Position or point
	local params = RaycastParams.new()
	local debris = workspace:FindFirstChild("Debris") or workspace
	local ignore = { debris }
	for _, npc in CollectionService:GetTagged("ShopNPC") do
		table.insert(ignore, npc)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local wall = workspace:Raycast(exit, flat * 12, params)
	if not wall or math.abs(wall.Normal.Y) > 0.35 then
		return -- only walls
	end
	local n = wall.Normal
	local up = (Vector3.yAxis - n * n.Y).Unit
	local side = up:Cross(n)
	local spin = math.random() * math.pi * 2
	local u = side * math.cos(spin) + up * math.sin(spin)
	local v = n:Cross(u)
	local center = wall.Position + n * 0.03
	local size = 1.6 + math.random() * 1.2
	local splat = Instance.new("Model")
	splat.Name = "PurpleSplat"
	local function piece(cf, s3, round)
		local p = Instance.new("Part")
		p.Name = "Goo"
		p.Color = PURPLE
		p.Material = Enum.Material.SmoothPlastic
		p.Reflectance = 0.1
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		if round then
			p.Shape = Enum.PartType.Cylinder
		end
		p.Size = s3
		p.CFrame = cf
		p.Parent = splat
		return p
	end
	-- the blob: a few overlapping round shapes so the edge isn't a perfect circle
	piece(CFrame.fromMatrix(center, n, u), Vector3.new(0.04, size, size), true)
	for i = 1, 3 do
		local a2 = math.random() * math.pi * 2
		local off = (u * math.cos(a2) + v * math.sin(a2)) * size * 0.28
		local d = size * (0.55 + math.random() * 0.25)
		piece(CFrame.fromMatrix(center + off + n * 0.002 * i, n, u), Vector3.new(0.04, d, d), true)
	end
	-- spikes shooting out, longer on the side the bullet was heading
	local push = (flat - n * flat:Dot(n))
	push = push.Magnitude > 0.05 and push.Unit or u
	for i = 1, 8 do
		local a2 = (i / 8) * math.pi * 2 + math.random() * 0.5
		local dir = u * math.cos(a2) + v * math.sin(a2)
		local len = size * (0.35 + math.random() * 0.45) * (1 + math.max(0, dir:Dot(push)) * 0.8)
		local width = size * (0.08 + math.random() * 0.07)
		local mid = center + dir * (size * 0.38 + len / 2) + n * 0.001
		piece(CFrame.fromMatrix(mid, dir, n), Vector3.new(len, 0.04, width), false)
		-- a droplet at the tip of some spikes
		if math.random() < 0.6 then
			local dot = width * (1.3 + math.random() * 0.8)
			piece(CFrame.fromMatrix(center + dir * (size * 0.38 + len + dot * 0.6) + n * 0.001, n, u), Vector3.new(0.04, dot, dot), true)
		end
	end
	splat.Parent = debris
	-- it lands with a quick splash-out
	for _, p in splat:GetChildren() do
		local full = p.Size
		p.Size = Vector3.new(full.X, full.Y * 0.3, full.Z * 0.3)
		if p.Shape == Enum.PartType.Cylinder then
			p.Size = Vector3.new(full.X, full.Y * 0.3, full.Z * 0.3)
		end
		TweenService:Create(p, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Size = full }):Play()
	end
	table.insert(splats, splat)
	while #splats > MAX_SPLATS do
		local old = table.remove(splats, 1)
		if old.Parent then
			old:Destroy()
		end
	end
	task.delay(20, function()
		if splat.Parent then
			for _, p in splat:GetChildren() do
				TweenService:Create(p, TweenInfo.new(2), { Transparency = 1 }):Play()
			end
			task.delay(2.1, function()
				splat:Destroy()
			end)
		end
	end)
end

------------------------------------------------------------------
-- Getting hit
------------------------------------------------------------------

-- back to work after getting up
local function finishHit(model, humanoid, dead)
	if not dead then
		task.delay(4.3, function()
			if model.Parent and humanoid.Health > 0 and not RagdollKit.IsRagdolled(model) and not model:GetAttribute("NoIdle") then
				tweens[model] = idle(model)
			end
		end)
	end
end

local function hit(model, kind, direction, point, part)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		-- already down for good: just shove the body
		if part and part:IsA("BasePart") and direction then
			part:ApplyImpulseAtPosition(direction.Unit * 60 * part.AssemblyMass, point or part.Position)
		end
		return
	end
	direction = Vector3.new(direction.X, direction.Y * 0.3, direction.Z)
	direction = direction.Magnitude > 0.01 and direction.Unit or root.CFrame.LookVector
	local head = part and part.Name == "Head"
	local damage = kind == "Gun" and (head and DAMAGE.Head or DAMAGE.Gun) or (DAMAGE[kind] or 40)
	humanoid.Health = math.max(0, humanoid.Health - damage)
	local dead = humanoid.Health <= 0
	-- a light gunshot that doesn't drop them: a sharp flinch, then they steady
	if kind == "Gun" and not dead and humanoid.Health > 40 then
		root:ApplyImpulse(direction * 18 * root.AssemblyMass)
		return
	end
	-- the bat doesn't launch anyone: they crumble where they stand (RagdollKit.Crumble below)
	local melee = kind == "Swing" or kind == "SwingHigh"
	local power = ({ Gun = 28, Kick = 46, Swing = 4, SwingHigh = 4, Cart = 70 })[kind] or 40
	if tweens[model] then
		tweens[model]:Cancel()
		tweens[model] = nil
	end
	if RagdollKit.IsRagdolled(model) then
		RagdollKit.Unragdoll(model) -- fresh ragdoll so the get-up timer restarts
	end
	RagdollKit.Ragdoll(model, {
		FlingPower = power,
		FlingUp = kind == "Cart" and 0.25 or melee and 0 or 0.18,
		SpinPower = kind == "Gun" and 3 or melee and 1 or 6,
		Floppiness = 0.85,
		Bounciness = 0.04,
		Heaviness = 1.3,
		GetUpAfter = dead and 0 or 4,
	}, direction)
	if melee then
		-- a high hit turns them a bit more as they go down
		RagdollKit.Crumble(model, direction, kind == "SwingHigh" and (math.random() < 0.5 and -3 or 3) or 0.8)
		return finishHit(model, humanoid, dead)
	end
	-- push the limb that was actually hit, so the body twists from the impact
	task.defer(function()
		if part and part.Parent and part:IsA("BasePart") and not part.Anchored then
			part:ApplyImpulseAtPosition(direction * power * 0.6 * part:GetMass(), point or part.Position)
		end
	end)
	finishHit(model, humanoid, dead)
end

local function npcOf(part)
	local m = part and part:FindFirstAncestorOfClass("Model")
	while m do
		if CollectionService:HasTag(m, "ShopNPC") then
			return m
		end
		m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
	end
end

-- gunshots (MinionGame passes every shot through here)
local shotHook = ServerStorage:WaitForChild("ShotHit", 30)
if shotHook then
	shotHook.Event:Connect(function(_, hitPart, position, direction)
		local model = npcOf(hitPart)
		if model and typeof(direction) == "Vector3" and typeof(position) == "Vector3" then
			goo(model, hitPart, position, direction)
			hit(model, "Gun", direction, position, hitPart)
			fxRemote:FireAllClients("Sound", "BodyHit", position)
		end
	end)
end

-- kicks and swings (HoodGame's shared hit test sends them here)
local npcHook = ServerStorage:FindFirstChild("NPCHit") or Instance.new("BindableEvent")
npcHook.Name = "NPCHit"
npcHook.Parent = ServerStorage
npcHook.Event:Connect(function(model, action, look, point)
	local root = model:FindFirstChild("HumanoidRootPart")
	local near, bestD = nil, math.huge
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and point then
			local d = (p.Position - point).Magnitude
			if d < bestD then
				near, bestD = p, d
			end
		end
	end
	if action == "SwingHigh" then
		-- bat to the head/chest: the head snaps round and they drop sideways where they stand (kicks shove low and forward)
		local side = Vector3.new(-look.Z, 0, look.X) * (math.random() < 0.5 and -1 or 1)
		hit(model, "SwingHigh", look * 0.55 + side * 0.85, point, model:FindFirstChild("Head") or near or root)
		local head = model:FindFirstChild("Head")
		task.defer(function()
			if head and head.Parent and not head.Anchored then
				local axis = look:Cross(Vector3.yAxis)
				head:ApplyAngularImpulse((axis * -1.2 + Vector3.yAxis * (math.random() - 0.5) * 2.5) * head.AssemblyMass * 14)
			end
		end)
		return
	end
	hit(model, action == "Kick" and "Kick" or "Swing", look + Vector3.new(0, 0.25, 0), point, near or root)
end)

-- golf carts run them over too
local cartClock = 0
local lastCartHit = setmetatable({}, { __mode = "k" })
RunService.Heartbeat:Connect(function(dt)
	cartClock += dt
	if cartClock < 0.1 then
		return
	end
	cartClock = 0
	local npcs = CollectionService:GetTagged("ShopNPC")
	if #npcs == 0 then
		return
	end
	for _, cart in CollectionService:GetTagged("GolfCart") do
		local chassis = cart:IsDescendantOf(workspace) and cart:FindFirstChild("Chassis")
		if chassis then
			local v = chassis.AssemblyLinearVelocity
			local flat = Vector3.new(v.X, 0, v.Z)
			if flat.Magnitude > 12 then
				for _, npc in npcs do
					local root = npc:FindFirstChild("HumanoidRootPart")
					if root and (root.Position - chassis.Position).Magnitude < 5 and os.clock() - (lastCartHit[npc] or 0) > 1 then
						lastCartHit[npc] = os.clock()
						hit(npc, "Cart", flat, root.Position, root)
						fxRemote:FireAllClients("Sound", "CartCrash", root.Position)
					end
				end
			end
		end
	end
end)

-- fresh workers every round (the map is rebuilt each round)
local function watchMap(child)
	if child.Name == "Store" then
		task.wait(1)
		if child.Parent == workspace then
			spawnWorkers(child)
		end
	end
end
workspace.ChildAdded:Connect(watchMap)
if workspace:FindFirstChild("Store") then
	task.spawn(watchMap, workspace.Store)
end
