--[[
	STREET JACKINGS (Script, ServerScriptService)

	Some deliveries go bad: a crew is waiting along the way. A few have guns (they can't
	aim), the rest just run at you swinging. They're ordinary NPCs to fight: kick them, bat
	them, shoot them, run them over. They may leave a banana peel or a spike strip on the road
	ahead; drive a cart over one and it wrecks (you're thrown out).
	They're gone when the delivery ends (or the round does).
	Dials in ReplicatedStorage > HoodDials: JackChance, JackMin, JackMax, JackDamage.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local hoodDials = ReplicatedStorage:WaitForChild("HoodDials")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")
local hurtHook = ServerStorage:WaitForChild("HoodHurt")
local runHook = ServerStorage:WaitForChild("DeliveryRun")

local DEFAULTS = {
	JackChance = 0.3, -- chance a delivery gets jumped
	JackMin = 2,
	JackMax = 6, -- (also the most alive at once)
	JackDamage = 7, -- per bullet that lands (a punch is a bit more)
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

local folder = workspace:FindFirstChild("Jackers") or Instance.new("Folder")
folder.Name = "Jackers"
folder.Parent = workspace
local runs = {} -- [order id] = { player, crew = {}, traps = {}, started }
local rayParams = RaycastParams.new()

local function ground(pos)
	rayParams.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(Vector3.new(pos.X, pos.Y + 40, pos.Z), Vector3.new(0, -90, 0), rayParams)
	return hit and hit.Position
end
local function seenBy(player, pos)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head then
		return false
	end
	rayParams.FilterDescendantsInstances = { folder, player.Character }
	return workspace:Raycast(head.Position, pos + Vector3.new(0, 2, 0) - head.Position, rayParams) == nil and (head.Position - pos).Magnitude < 120
end

local function makeJacker(pos, armed)
	local desc = Instance.new("HumanoidDescription")
	local skin = ({ Color3.fromRGB(105, 70, 50), Color3.fromRGB(150, 105, 75), Color3.fromRGB(80, 55, 40), Color3.fromRGB(200, 160, 120) })[math.random(4)]
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
	local hoodie = ({ Color3.fromRGB(30, 30, 34), Color3.fromRGB(70, 20, 25), Color3.fromRGB(25, 40, 70), Color3.fromRGB(60, 60, 60) })[math.random(4)]
	desc.TorsoColor = hoodie
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(35, 35, 40), Color3.fromRGB(35, 35, 40)
	local ok, m = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not m then
		return nil
	end
	m.Name = "Jacker"
	local humanoid = m:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.WalkSpeed = armed and 12 or 17
	pcall(m.ScaleTo, m, hoodDials:GetAttribute("PlayerScale") or 0.88)
	m:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0)))
	if armed then
		local hand = m:FindFirstChild("RightHand")
		if hand then
			local gun = Instance.new("Part")
			gun.Name = "Gun"
			gun.Size = Vector3.new(0.25, 0.45, 1.1)
			gun.Color = Color3.fromRGB(25, 25, 28)
			gun.CanCollide, gun.Massless = false, true
			gun.CFrame = hand.CFrame * CFrame.new(0, -0.2, -0.5)
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = hand, gun
			w.Parent = gun
			gun.Parent = m
		end
	end
	m:SetAttribute("NoIdle", true)
	CollectionService:AddTag(m, "ShopNPC") -- the usual hits, ragdolls and goo
	m.Parent = folder
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			pcall(p.SetNetworkOwner, p, nil)
		end
	end
	return { model = m, humanoid = humanoid, root = m.HumanoidRootPart, armed = armed, nextShot = 0, nextHit = 0, awake = false }
end

-- a banana peel or a spike strip across the road
local function makeTrap(pos, across)
	local trap = Instance.new("Model")
	local spikes = math.random() < 0.5
	trap.Name = spikes and "SpikeStrip" or "BananaPeel"
	local function piece(size, cf, color, mat)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery = true, false, false
		p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or Enum.Material.SmoothPlastic
		p.Parent = trap
		return p
	end
	local base = CFrame.lookAt(pos, pos + across)
	if spikes then
		piece(Vector3.new(0.5, 0.15, 10), base * CFrame.new(0, 0.08, 0), Color3.fromRGB(40, 40, 44), Enum.Material.Metal)
		for i = -4, 4 do
			piece(Vector3.new(0.12, 0.45, 0.12), base * CFrame.new(0, 0.3, i * 1.1) * CFrame.Angles(math.rad(25), 0, 0), Color3.fromRGB(190, 190, 195), Enum.Material.Metal)
		end
	else
		local peel = Color3.fromRGB(240, 210, 60)
		piece(Vector3.new(1.4, 0.15, 0.5), base * CFrame.new(0, 0.08, 0), peel)
		for a = 0, 2 do
			piece(Vector3.new(0.4, 0.1, 1.1), base * CFrame.Angles(0, math.rad(a * 120), 0) * CFrame.new(0, 0.07, 0.6), peel)
		end
	end
	trap.Parent = folder
	return trap
end

local function endRun(id)
	local run = runs[id]
	if not run then
		return
	end
	runs[id] = nil
	for _, j in run.crew do
		if j.model.Parent then
			j.model:Destroy()
		end
	end
	for _, t in run.traps do
		if t.Parent then
			t:Destroy()
		end
	end
end

local function aliveCount()
	local n = 0
	for _, run in runs do
		for _, j in run.crew do
			if j.model.Parent and j.humanoid.Health > 0 then
				n += 1
			end
		end
	end
	return n
end

runHook.Event:Connect(function(kind, player, id, house)
	if kind == "End" then
		endRun(id)
		return
	end
	if kind ~= "Start" or runs[id] or typeof(house) ~= "Vector3" or math.random() >= V("JackChance") then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	-- the ambush: somewhere along the way, a bit past halfway
	local from = root.Position
	local route = Vector3.new(house.X - from.X, 0, house.Z - from.Z)
	if route.Magnitude < 60 then
		return
	end
	local ahead = route.Unit
	local side = Vector3.new(-ahead.Z, 0, ahead.X)
	local spot = from + route * (0.55 + math.random() * 0.2)
	local run = { player = player, crew = {}, traps = {}, started = os.clock() }
	runs[id] = run
	local count = math.min(math.random(V("JackMin"), V("JackMax")), V("JackMax") - aliveCount())
	for i = 1, count do
		-- off to the sides of the street, out of sight if we can manage it
		local pos
		for _ = 1, 6 do
			local try = ground(spot + side * (math.random() < 0.5 and -1 or 1) * (10 + math.random() * 10) + ahead * (math.random() * 16 - 8))
			if try then
				pos = try
				if not seenBy(player, try) then
					break
				end
			end
		end
		local j = pos and makeJacker(pos, i % 2 == 1)
		if j then
			table.insert(run.crew, j)
		end
	end
	-- something nasty on the road before the ambush
	if math.random() < 0.7 then
		local at = ground(spot - ahead * (12 + math.random() * 10))
		if at then
			table.insert(run.traps, makeTrap(at, side))
		end
	end
end)

------------------------------------------------------------------
-- Brains (four times a second) and the traps
------------------------------------------------------------------

local function shoot(j, target)
	local from = j.root.Position + Vector3.new(0, 1.5, 0)
	local aim = target.Position - from
	j.root.CFrame = CFrame.lookAt(j.root.Position, Vector3.new(target.Position.X, j.root.Position.Y, target.Position.Z))
	fxRemote:FireAllClients("Sound", "GunShot", from)
	-- terrible aim: a wide spray, worse the further away
	local spread = 0.08 + aim.Magnitude * 0.006
	local dir = (aim.Unit + Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.5, math.random() - 0.5) * spread * 2).Unit
	rayParams.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(from, dir * 150, rayParams)
	local to = hit and hit.Position or from + dir * 150
	local tracer = Instance.new("Part")
	tracer.Anchored, tracer.CanCollide, tracer.CanQuery, tracer.CanTouch = true, false, false, false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 220, 140)
	tracer.Size = Vector3.new(0.06, 0.06, (to - from).Magnitude)
	tracer.CFrame = CFrame.lookAt((from + to) / 2, to)
	tracer.Parent = folder
	game:GetService("Debris"):AddItem(tracer, 0.06)
	if hit then
		local victim = Players:GetPlayerFromCharacter(hit.Instance:FindFirstAncestorOfClass("Model"))
		if victim then
			hurtHook:Fire(victim, V("JackDamage"), Vector3.new(dir.X, 0, dir.Z).Unit)
		else
			fxRemote:FireAllClients("Sound", "BulletImpact", hit.Position)
		end
	end
end

local function think(j, player)
	if j.humanoid.Health <= 0 or j.model:GetAttribute("Ragdolled") then
		return
	end
	local character = player.Character
	local target = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not target or not hum or hum.Health <= 0 then
		return
	end
	local dist = (target.Position - j.root.Position).Magnitude
	if not j.awake then
		j.awake = dist < 55
		return
	end
	local t = os.clock()
	if j.armed then
		-- keep some distance and blast away (slowly)
		if dist > 30 then
			j.humanoid:MoveTo(target.Position)
		elseif dist < 14 then
			j.humanoid:MoveTo(j.root.Position + (j.root.Position - target.Position).Unit * 8)
		else
			j.humanoid:MoveTo(j.root.Position)
		end
		if t >= j.nextShot and dist < 90 then
			j.nextShot = t + 1.6 + math.random() * 1.2
			shoot(j, target)
		end
	else
		j.humanoid:MoveTo(target.Position)
		if dist < 4.2 and t >= j.nextHit then
			j.nextHit = t + 1.4 + math.random() * 0.6
			local dir = target.Position - j.root.Position
			hurtHook:Fire(player, V("JackDamage") + 2, Vector3.new(dir.X, 0, dir.Z).Unit)
			fxRemote:FireAllClients("Sound", "BodyHit", target.Position)
		end
	end
end

local wreckHook = ServerStorage:WaitForChild("CartWreck", 10)
local clock = 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	if clock < 0.25 then
		return
	end
	clock = 0
	if gameState:GetAttribute("Phase") ~= "Playing" then
		for id in runs do
			endRun(id)
		end
		return
	end
	for id, run in runs do
		if not run.player.Parent or os.clock() - run.started > 240 then
			endRun(id)
		else
			for _, j in run.crew do
				if j.model.Parent then
					think(j, run.player)
				end
			end
			-- a cart over a trap: it spins out and wrecks
			for i = #run.traps, 1, -1 do
				local trap = run.traps[i]
				local at = trap:GetPivot().Position
				for _, cart in CollectionService:GetTagged("GolfCart") do
					local ch = cart:IsDescendantOf(workspace) and cart:FindFirstChild("Chassis")
					local v = ch and ch.AssemblyLinearVelocity
					if v and Vector3.new(v.X, 0, v.Z).Magnitude > 10 and (Vector3.new(ch.Position.X - at.X, 0, ch.Position.Z - at.Z)).Magnitude < (trap.Name == "SpikeStrip" and 5.5 or 3) then
						fxRemote:FireAllClients("Sound", trap.Name == "SpikeStrip" and "CartCrunch" or "Squish", at)
						if wreckHook then
							wreckHook:Fire(cart, v.Magnitude)
						end
						trap:Destroy()
						table.remove(run.traps, i)
						break
					end
				end
			end
		end
	end
end)
