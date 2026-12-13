--[[
	GOLF CARTS - server side (Script, goes in ServerScriptService)

	Every model tagged "GolfCart" can be driven. Walk up and press E:
	"Drive" on the driver's seat, "Ride" on the passenger seat.
	Driving: W/S gas and brake, A/D steer, SPACE handbrake, E to get out.
	The driver's own computer does the physics (smooth, no lag); this script just
	seats people, hands the cart over when someone drives and takes it back after.
	Tune it in ReplicatedStorage > CartDials while play-testing.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DEFAULT_DIALS = {
	TopSpeed = 40, -- studs per second (you sprint at about 30)
	ReverseSpeed = 14,
	Acceleration = 24, -- how hard it pulls off the line (it eases off toward top speed)
	Braking = 55,
	Coast = 9, -- how fast it slows with your foot off the gas
	HandbrakeDecel = 30,
	TurnRate = 2.3, -- radians per second at full steer (less at high speed)
	BailSpeed = 24, -- jump out faster than this (about 15 mph) and you hit the road rolling; slower and you just step out
}
local dials = ReplicatedStorage:FindFirstChild("CartDials") or Instance.new("Configuration")
dials.Name = "CartDials"
for name, value in DEFAULT_DIALS do
	if dials:GetAttribute(name) == nil then
		dials:SetAttribute(name, value)
	end
end
dials.Parent = ReplicatedStorage

local remote = ReplicatedStorage:FindFirstChild("CartAction") or Instance.new("RemoteEvent")
remote.Name = "CartAction" -- client -> server: ("Exit"). server -> client: ("StepOut")
remote.Parent = ReplicatedStorage

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))

-- someone just left a seat (E, jumping out, anything): slow = a clean step out,
-- fast = they bail and tumble along the road
local function leftSeat(cart, humanoid)
	local character = humanoid.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	local chassis = cart:FindFirstChild("Chassis")
	if not player or not chassis or humanoid.Health <= 0 then
		return
	end
	if workspace:GetServerTimeNow() - (character:GetAttribute("LeftCartAt") or 0) < 0.6 then
		return -- already handled this exit
	end
	character:SetAttribute("LeftCartAt", workspace:GetServerTimeNow()) -- the cart can't run you over as you get out
	local v = chassis.AssemblyLinearVelocity
	local flat = Vector3.new(v.X, 0, v.Z)
	local speed = flat.Magnitude
	local bail = dials:GetAttribute("BailSpeed") or DEFAULT_DIALS.BailSpeed
	if speed >= bail and not RagdollKit.IsRagdolled(character) then
		local over = speed - bail
		RagdollKit.Ragdoll(character, { FlingPower = speed * 0.85, FlingUp = 0.12, SpinPower = 3 + over * 0.15, GetUpAfter = 1.6 + over * 0.08 }, flat.Unit)
		humanoid:TakeDamage(math.min(5 + over * 0.8, humanoid.Health - 1)) -- scrapes and bruises, never a kill
	else
		remote:FireClient(player, "StepOut") -- their computer drops the cart's speed so they don't slide off
	end
end

local function canSit(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil
		and humanoid.Health > 0
		and humanoid.SeatPart == nil
		and not character:GetAttribute("Ragdolled")
		and not character:GetAttribute("Downed")
		and not character:GetAttribute("PassedOut"),
		humanoid
end

local function addPrompt(seat, text)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SeatPrompt"
	prompt.ActionText = text
	prompt.ObjectText = "Golf Cart"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.7 -- hold E: no falling into a cart by accident
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = seat
	local occupant = seat.Occupant
	seat.Disabled = seat.Occupant == nil -- touching the seat does nothing; only the prompt seats you
	local function refresh()
		prompt.Enabled = seat.Occupant == nil
		if not seat.Occupant then
			seat.Disabled = true
		end
		if occupant and not seat.Occupant and seat.Parent then
			leftSeat(seat.Parent, occupant)
		end
		occupant = seat.Occupant
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(refresh)
	refresh()
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local ok, humanoid = canSit(character)
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if ok and root and not seat.Occupant and (root.Position - seat.Position).Magnitude < 14 then
			seat.Disabled = false
			seat:Sit(humanoid)
		end
	end)
end

local function setup(cart)
	if not cart:IsDescendantOf(workspace) or cart:GetAttribute("CartReady") then
		return
	end
	local seat = cart:FindFirstChild("DriveSeat")
	local chassis = cart:FindFirstChild("Chassis")
	if not seat or not chassis then
		return
	end
	cart:SetAttribute("CartReady", true)
	for _, s in cart:GetDescendants() do
		if s:IsA("VehicleSeat") then
			addPrompt(s, "Drive")
		elseif s:IsA("Seat") then
			addPrompt(s, "Ride")
		end
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = seat.Occupant
		local player = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			pcall(chassis.SetNetworkOwner, chassis, player)
		else
			-- nobody driving: the server takes it back and it rolls to a stop (the brake is built in)
			task.delay(0.3, function()
				if chassis.Parent and not seat.Occupant then
					pcall(chassis.SetNetworkOwner, chassis, nil)
				end
			end)
		end
	end)
end

------------------------------------------------------------------
-- Rough driving: crashes, flying junk, burnouts, skid marks, screeching
-- (the driver's computer spots them and tells us; everyone sees and hears it)
------------------------------------------------------------------

local RunService = game:GetService("RunService")
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")
local SCREECH_ID = "rbxassetid://109487442763183"
local MAX_SKIDS = 200
local skidParts, lastMark, screechUntil, lastFx = {}, {}, {}, {}
local skidParams = RaycastParams.new()
local propOverlap = OverlapParams.new()
propOverlap.FilterType = Enum.RaycastFilterType.Include

local function drivenCart(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local cart = seat and seat.Name == "DriveSeat" and seat.Parent
	if cart and CollectionService:HasTag(cart, "GolfCart") and cart:FindFirstChild("Chassis") then
		return cart
	end
end

-- a strip of rubber under a back wheel, joined to the last one
local function skid(cart, wheelName)
	local wheel = cart:FindFirstChild(wheelName)
	if not wheel then
		return
	end
	local ignore = { cart }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	skidParams.FilterDescendantsInstances = ignore
	local ground = workspace:Raycast(wheel.Position, Vector3.new(0, -4, 0), skidParams)
	lastMark[cart] = lastMark[cart] or {}
	local prev = lastMark[cart][wheelName]
	if not ground then
		lastMark[cart][wheelName] = nil
		return
	end
	local pos = ground.Position + ground.Normal * 0.03
	lastMark[cart][wheelName] = { pos = pos, t = os.clock() }
	if not prev or os.clock() - prev.t > 0.4 then
		return
	end
	local seg = pos - prev.pos
	if seg.Magnitude < 0.25 or seg.Magnitude > 14 then
		return
	end
	local mark = Instance.new("Part")
	mark.Name = "Skid"
	mark.Anchored, mark.CanCollide, mark.CanQuery, mark.CanTouch, mark.CastShadow = true, false, false, false, false
	mark.Color = Color3.fromRGB(16, 16, 16)
	mark.Material = Enum.Material.SmoothPlastic
	mark.Transparency = 0.2
	mark.Size = Vector3.new(0.55, 0.02, seg.Magnitude + 0.25)
	mark.CFrame = CFrame.lookAt(prev.pos + seg / 2, pos)
	mark.Parent = workspace:FindFirstChild("Debris") or workspace
	table.insert(skidParts, mark)
	while #skidParts > MAX_SKIDS do
		local old = table.remove(skidParts, 1)
		if old.Parent then
			old:Destroy()
		end
	end
	task.delay(12, function()
		if mark.Parent then
			game:GetService("TweenService"):Create(mark, TweenInfo.new(2), { Transparency = 1 }):Play()
			game:GetService("Debris"):AddItem(mark, 2.1)
		end
	end)
end

-- tyres squealing (and smoking on a burnout)
local function screech(cart, amount, burnout)
	local ch = cart.Chassis
	local s = ch:FindFirstChild("Screech")
	if not s then
		s = Instance.new("Sound")
		s.Name = "Screech"
		s.SoundId = SCREECH_ID
		s.Looped = true
		s.RollOffMinDistance = 12
		s.RollOffMaxDistance = 180
		s.Parent = ch
	end
	s.Volume = 0.3 + amount * 0.9
	s.PlaybackSpeed = 0.85 + amount * 0.3
	if not s.IsPlaying then
		s:Play()
	end
	screechUntil[cart] = os.clock() + 0.3
	for _, name in { "WheelBL", "WheelBR" } do
		local w = cart:FindFirstChild(name)
		if w then
			local smoke = w:FindFirstChild("BurnSmoke")
			if not smoke then
				smoke = Instance.new("ParticleEmitter")
				smoke.Name = "BurnSmoke"
				smoke.Color = ColorSequence.new(Color3.fromRGB(205, 205, 205))
				smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 5) })
				smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
				smoke.Lifetime = NumberRange.new(1, 2.2)
				smoke.Speed = NumberRange.new(2, 5)
				smoke.SpreadAngle = Vector2.new(40, 40)
				smoke.Acceleration = Vector3.new(0, 3, 0)
				smoke.Drag = 1
				smoke.Rate = 0
				smoke.Parent = w
			end
			smoke.Rate = amount > 0.55 and (burnout and 40 or 16) or 0
		end
	end
end

-- loose junk in the cart's way goes flying (dumpsters stay put)
local function knockProps(cart, reach, radius)
	local map = workspace:FindFirstChild("Store")
	local fill = map and map:FindFirstChild("Infill") and map.Infill:FindFirstChild("Core Fill")
	local props = fill and fill:FindFirstChild("Props")
	if not props then
		return
	end
	local ch = cart.Chassis
	local v = ch.AssemblyLinearVelocity
	local speed = v.Magnitude
	propOverlap.FilterDescendantsInstances = { props }
	local seen = {}
	for _, part in workspace:GetPartBoundsInRadius(ch.Position + ch.CFrame.LookVector * reach, radius, propOverlap) do
		local m = part
		while m and m.Parent ~= props do
			m = m.Parent
		end
		if m and not seen[m] and m.Name ~= "Dumpster" and m:GetAttribute("Knocked") == nil then
			seen[m] = true
			m:SetAttribute("Knocked", true)
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.Anchored = false
					p.CanCollide = true
					p.AssemblyLinearVelocity = v * 0.7 + Vector3.new((math.random() - 0.5) * 8, 8 + speed * 0.2, (math.random() - 0.5) * 8)
					p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 14
				end
			end
			fxRemote:FireAllClients("Sound", "DoorHit", part.Position)
		end
	end
end

local function driverFx(player, action, amount, burnout, cartOverride)
	local cart = cartOverride or drivenCart(player)
	if not cart or os.clock() - (lastFx[player] or 0) < 0.08 then
		return
	end
	lastFx[player] = os.clock()
	amount = math.clamp(tonumber(amount) or 0, 0, action == "Crash" and 90 or 1)
	if action == "Crash" then
		local ch = cart.Chassis
		-- a hard hit jolts whatever you're holding (a pizza box flies: PizzaShift)
		if amount >= 16 then
			for _, seat in cart:GetDescendants() do
				local occupant = (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant
				if occupant and occupant.Parent then
					occupant.Parent:SetAttribute("Jolted", os.clock())
				end
			end
		end
		-- louder the faster you were going; a real wreck gets the full metal crunch on top
		fxRemote:FireAllClients("Sound", "CartCrash", ch.Position, math.clamp(amount / 28, 0.35, 1.6))
		if amount >= 24 then
			fxRemote:FireAllClients("Sound", "CartCrunch", ch.Position, math.clamp(amount / 40, 0.5, 1.4))
		end
		fxRemote:FireClient(player, "CartJolt", math.clamp(amount / 30, 0.4, 1.4))
		knockProps(cart, 3, 7)
		-- a flat-out wreck: everyone aboard goes over the front and keeps the cart's speed; the cart stays put
		local top = dials:GetAttribute("TopSpeed") or DEFAULT_DIALS.TopSpeed
		if amount >= top * 0.85 then
			local ahead = Vector3.new(ch.CFrame.LookVector.X, 0, ch.CFrame.LookVector.Z).Unit
			for _, seat in cart:GetDescendants() do
				local humanoid = (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant or nil
				local character = humanoid and humanoid.Parent
				if character then
					character:SetAttribute("LeftCartAt", workspace:GetServerTimeNow())
					local weld = seat:FindFirstChild("SeatWeld")
					if weld then
						weld:Destroy()
					end
					humanoid.Sit = false
					local root = character:FindFirstChild("HumanoidRootPart")
					if root then
						root.CFrame = root.CFrame + ahead * 2.5 + Vector3.new(0, 2, 0) -- clear of the windshield
					end
					local over = amount - top * 0.85
					RagdollKit.Ragdoll(character, { FlingPower = amount * 1.05, FlingUp = 0.22, SpinPower = 5 + over * 0.2, GetUpAfter = 2.5 + over * 0.06 }, ahead)
					humanoid:TakeDamage(12 + over * 2.2)
				end
			end
			ch.AssemblyLinearVelocity = Vector3.zero
		end
	else
		screech(cart, amount, burnout == true)
		skid(cart, "WheelBL")
		skid(cart, "WheelBR")
	end
end

-- road traps (Jackers): ServerStorage > CartWreck:Fire(cart, speed) wrecks a cart like a flat-out crash
local wreckHook = game:GetService("ServerStorage"):FindFirstChild("CartWreck") or Instance.new("BindableEvent")
wreckHook.Name = "CartWreck"
wreckHook.Parent = game:GetService("ServerStorage")
wreckHook.Event:Connect(function(cart, speed)
	local seat = cart and cart:FindFirstChild("DriveSeat")
	local driver = seat and seat.Occupant and Players:GetPlayerFromCharacter(seat.Occupant.Parent)
	if driver then
		lastFx[driver] = 0
		driverFx(driver, "Crash", math.max(tonumber(speed) or 0, (dials:GetAttribute("TopSpeed") or DEFAULT_DIALS.TopSpeed) * 0.9), nil, cart)
	end
end)

-- driving through junk knocks it flying even without a crash; stop the squeal when the sliding stops
local fxClock = 0
RunService.Heartbeat:Connect(function(dt)
	for cart, t in screechUntil do
		if os.clock() > t or not cart.Parent then
			screechUntil[cart] = nil
			local ch = cart:FindFirstChild("Chassis")
			local s = ch and ch:FindFirstChild("Screech")
			if s then
				s:Stop()
			end
			for _, name in { "WheelBL", "WheelBR" } do
				local smoke = cart:FindFirstChild(name) and cart[name]:FindFirstChild("BurnSmoke")
				if smoke then
					smoke.Rate = 0
				end
			end
			lastMark[cart] = nil
		end
	end
	fxClock += dt
	if fxClock < 0.1 then
		return
	end
	fxClock = 0
	for _, cart in CollectionService:GetTagged("GolfCart") do
		local ch = cart:IsDescendantOf(workspace) and cart:FindFirstChild("Chassis")
		if ch and ch.AssemblyLinearVelocity.Magnitude > 9 then
			knockProps(cart, 3.5, 4)
		end
	end
end)

-- E while seated: climb out on whichever side is clear.
-- ("Left", cart): your computer saw you leave a seat some other way (jumped out)
remote.OnServerEvent:Connect(function(player, action, which, extra)
	if action == "Slip" or action == "Crash" then
		driverFx(player, action, which, extra)
		return
	end
	if action == "Left" then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local chassis = typeof(which) == "Instance" and CollectionService:HasTag(which, "GolfCart") and which:FindFirstChild("Chassis")
		if humanoid and root and chassis and not humanoid.SeatPart and (root.Position - chassis.Position).Magnitude < 20 then
			leftSeat(which, humanoid)
		end
		return
	end
	if action ~= "Exit" then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local cart = seat and seat.Parent
	if not cart or not CollectionService:HasTag(cart, "GolfCart") then
		return
	end
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	humanoid.Sit = false
	local root = character:FindFirstChild("HumanoidRootPart")
	local chassis = cart:FindFirstChild("Chassis")
	local moving = chassis and Vector3.new(chassis.AssemblyLinearVelocity.X, 0, chassis.AssemblyLinearVelocity.Z).Magnitude or 0
	if moving >= (dials:GetAttribute("BailSpeed") or DEFAULT_DIALS.BailSpeed) then
		leftSeat(cart, humanoid) -- too fast to step out: you bail where you are
		return
	end
	if root and chassis then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { cart, character }
		local sideOfSeat = chassis.CFrame:PointToObjectSpace(seat.Position).X >= 0 and 1 or -1
		for _, side in { sideOfSeat, -sideOfSeat } do
			local out = chassis.CFrame.RightVector * side
			local from = seat.Position + Vector3.new(0, 1.5, 0)
			if not workspace:Raycast(from, out * 4.5, params) then
				local spot = from + out * 4
				root.CFrame = CFrame.lookAt(spot, spot + chassis.CFrame.LookVector * Vector3.new(1, 0, 1))
				break
			end
		end
	end
	leftSeat(cart, humanoid) -- a clean step out
end)

CollectionService:GetInstanceAddedSignal("GolfCart"):Connect(setup)
for _, cart in CollectionService:GetTagged("GolfCart") do
	setup(cart)
end
-- the map is rebuilt each round, so watch for fresh carts
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Model") and CollectionService:HasTag(d, "GolfCart") then
		task.defer(setup, d)
	end
end)
