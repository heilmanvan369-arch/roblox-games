--[[
	STORAGE + MOVER (Script, ServerScriptService)

	Supply drops: everything the manager orders (except nitro) falls out of the sky as a crate
	behind the pizzeria (it shows up ~8 studs over the ground and drops). The mover carries
	them one at a time through the roll-up shutter into the storage room (Store > StorageYard);
	a crate only counts once it's stacked in there. Bringing crates in always comes first.
	Domino's players can steal a crate off the ground (hold E): they carry it, slowly, and it's
	gone if they get it back to the Domino's. Knock them down and they drop it.
	Nothing to bring in: he walks round the pizzeria nailing boards over the windows, one
	window at a time (~8 s each, WarDials > BoardTime). Boards break like doors (kicks, bats,
	bullets). He can be shot, kicked, swung at and run over like any NPC (ShopNPCs) - knock
	him over mid-job and he has to start that window again. A new one every round.

	Other scripts order things with ServerStorage > PizzeriaEvents > OrderSupplies:Fire(key, amount, kind, name)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local warDials = ReplicatedStorage:WaitForChild("WarDials")
local function W(name, default)
	local v = warDials:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end

local events = ServerStorage:FindFirstChild("PizzeriaEvents") or Instance.new("Folder")
events.Name = "PizzeriaEvents"
events.Parent = ServerStorage
local orderHook = events:FindFirstChild("OrderSupplies") or Instance.new("BindableEvent")
orderHook.Name = "OrderSupplies"
orderHook.Parent = events

local PALLET_AT = Vector3.new(763, 0, -52) -- on the yard ground beside the dock
local OUTSIDE_DOOR = Vector3.new(770, 0, -20)
local INSIDE_DOOR = Vector3.new(781, 0, -20)
local BOX_COLOR = Color3.fromRGB(176, 136, 90)

local live = workspace:FindFirstChild("StorageLive") or Instance.new("Folder")
live.Name = "StorageLive"
live.Parent = workspace

local DOMINOS_AT = Vector3.new(-391, 0, 79) -- a stolen crate is gone once it gets this close
local onStored -- (set further down) a crate made it into storage: (info)
local function inStorage(pos)
	return pos.X > 777 and pos.X < 815 and pos.Z > -45 and pos.Z < 3 and pos.Y < 20
end
local waiting = {} -- crates on the ground out back: [part] = { key, amount, kind, name }
local stolen = {} -- crates a Domino's player is running off with: [part] = { player = , info = }
local mover -- { model, humanoid, root, box }
local boards = nil -- the boards folder for this round

local function yard()
	local map = workspace:FindFirstChild("Store")
	return map and map:FindFirstChild("StorageYard")
end
local function ground(pos)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { live }
	local hit = workspace:Raycast(Vector3.new(pos.X, 40, pos.Z), Vector3.new(0, -80, 0), params)
	return Vector3.new(pos.X, hit and hit.Position.Y or 4, pos.Z)
end

------------------------------------------------------------------
-- The pallet at the dock
------------------------------------------------------------------

local function notifyAll(text)
	notifyRemote:FireAllClients(text)
end

-- a crate lying on the ground: the mover's next job, or Domino's loot
local function setWaiting(crate, info)
	waiting[crate] = info
	local prompt = crate:FindFirstChild("StealPrompt")
	if prompt then
		prompt.Enabled = true
	end
end

local function weldTo(crate, root, offset)
	crate.Anchored = false
	crate.CanCollide = false
	crate.Massless = true
	crate.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0, weld.Part1 = root, crate
	weld.Parent = crate
end

local function letGo(crate)
	for _, j in crate:GetChildren() do
		if j:IsA("WeldConstraint") then
			j:Destroy()
		end
	end
	crate.Massless = false
	crate.CanCollide = true
	crate.Anchored = false
	task.delay(2, function()
		if crate.Parent and waiting[crate] then
			crate.Anchored = true -- settled
		end
	end)
end

local function dropStolen(crate)
	local s = stolen[crate]
	stolen[crate] = nil
	if s and s.player.Character then
		s.player.Character:SetAttribute("CrateSlow", nil)
	end
	if crate.Parent and s then
		letGo(crate)
		setWaiting(crate, s.info)
	end
end

local function makeCrate(info)
	local crate = Instance.new("Part")
	crate.Name = "SupplyCrate"
	crate.Size = Vector3.new(2.6, 2.2, 2.6)
	crate.Color = info.kind == "Utility" and Color3.fromRGB(70, 110, 160) or info.kind == "Tool" and Color3.fromRGB(120, 80, 50) or BOX_COLOR
	crate.Material = Enum.Material.WoodPlanks
	crate:SetAttribute("Supply", info.name)
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(110, 18)
	tag.StudsOffset = Vector3.new(0, 2.2, 0)
	tag.MaxDistance = 45
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	label.TextColor3 = Color3.fromRGB(255, 225, 150)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = info.name:upper()
	label.Parent = tag
	tag.Parent = crate
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "StealPrompt"
	prompt.ActionText = "Grab Crate"
	prompt.ObjectText = info.name
	prompt.HoldDuration = 1.5
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = crate
	prompt.Triggered:Connect(function(player)
		-- Domino's steal it; pizzeria staff carry it into storage themselves (any time, mover or not)
		local thief = player:GetAttribute("WarTeam") == "Dominos"
		if not thief and not player:GetAttribute("InMatch") then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local item = waiting[crate]
		if not root or not item or character:GetAttribute("CrateSlow") then
			return
		end
		waiting[crate] = nil
		prompt.Enabled = false
		weldTo(crate, root, CFrame.new(0, 0.4, -1.9))
		stolen[crate] = { player = player, info = item, staff = not thief }
		character:SetAttribute("CrateSlow", W("CrateStealSlow", 0.6)) -- MinionClient slows you down
		notifyRemote:FireClient(player, thief and ("Got the " .. item.name .. " crate! Get it back to the Domino's.") or ("Carry the " .. item.name .. " crate into the storage room."))
	end)
	return crate
end

orderHook.Event:Connect(function(key, amount, kind, name)
	if typeof(key) ~= "string" then
		return
	end
	local info = { key = key, amount = tonumber(amount) or 1, kind = kind or "Stock", name = typeof(name) == "string" and name or key }
	local crate = makeCrate(info)
	local spot = ground(PALLET_AT + Vector3.new(math.random(-7, 7), 0, math.random(-6, 6)))
	crate.CFrame = CFrame.new(spot + Vector3.new(0, W("CrateDropHeight", 8), 0)) * CFrame.Angles(0, math.random() * 6, 0)
	crate.Parent = live
	pcall(crate.SetNetworkOwner, crate, nil)
	setWaiting(crate, info)
	letGo(crate) -- falls, then settles
	task.delay(0.7, function()
		if crate.Parent then
			fxRemote:FireAllClients("Sound", "DoorHit", crate.Position) -- thud
		end
	end)
end)

-- crates on the run: dropped if the thief goes down, gone if they make it to the Domino's
local stealClock = 0
RunService.Heartbeat:Connect(function(dt)
	stealClock += dt
	if stealClock < 0.25 or next(stolen) == nil then
		return
	end
	stealClock = 0
	for crate, s in stolen do
		local character = s.player.Parent and s.player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if not crate.Parent then
			stolen[crate] = nil
		elseif not root or not hum or hum.Health <= 0 or RagdollKit.IsRagdolled(character) or character:GetAttribute("Downed") or not crate:FindFirstChild("CarryWeld") then
			dropStolen(crate)
		elseif s.staff and inStorage(root.Position) then
			-- a pizzeria worker carried it in: it counts, same as the mover doing it
			stolen[crate] = nil
			character:SetAttribute("CrateSlow", nil)
			crate:Destroy()
			notifyRemote:FireClient(s.player, s.info.name .. " is in storage.")
			if onStored then
				onStored(s.info)
			end
		elseif not s.staff and (Vector3.new(root.Position.X, 0, root.Position.Z) - DOMINOS_AT).Magnitude < 40 then
			stolen[crate] = nil
			character:SetAttribute("CrateSlow", nil)
			crate:Destroy()
			notifyAll("Domino's stole a crate of " .. s.info.name .. "!")
			local warEvent = ServerStorage:FindFirstChild("WarEvent")
			if warEvent then
				warEvent:Fire("CrateStolen", s.player, s.info) -- contracts + the BUSINESS bar
			end
		end
	end
end)

------------------------------------------------------------------
-- The mover
------------------------------------------------------------------

local function makeMover(spot)
	local desc = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(165, 120, 85)
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
	desc.TorsoColor = Color3.fromRGB(60, 85, 120) -- work coveralls
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(60, 85, 120), Color3.fromRGB(60, 85, 120)
	desc.WidthScale, desc.DepthScale = 1.15, 1.1
	local ok, m = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not m then
		return nil
	end
	m.Name = "Mover"
	local humanoid = m:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.WalkSpeed = 9
	local head = m:FindFirstChild("Head")
	if head then
		local cap = Instance.new("Part")
		cap.Name = "Cap"
		cap.Size = Vector3.new(1.3, 0.45, 1.4)
		cap.Color = Color3.fromRGB(200, 120, 30)
		cap.CanCollide, cap.Massless = false, true
		cap.CFrame = head.CFrame * CFrame.new(0, 0.55, -0.05)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = head, cap
		w.Parent = cap
		cap.Parent = m
	end
	pcall(m.ScaleTo, m, (ReplicatedStorage:FindFirstChild("HoodDials") and ReplicatedStorage.HoodDials:GetAttribute("PlayerScale")) or 0.88)
	m:PivotTo(CFrame.new(spot + Vector3.new(0, 4, 0)))
	m:SetAttribute("NoIdle", true)
	CollectionService:AddTag(m, "ShopNPC") -- shots, kicks, swings, carts
	m.Parent = live
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			pcall(p.SetNetworkOwner, p, nil)
		end
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://913402848"
	local okTrack, track = pcall(animator.LoadAnimation, animator, anim)
	return { model = m, humanoid = humanoid, root = m.HumanoidRootPart, walkTrack = okTrack and track or nil }
end

local function down(w)
	return not w.model.Parent or w.humanoid.Health <= 0 or RagdollKit.IsRagdolled(w.model)
end

-- walk somewhere; false if he got knocked over or couldn't get there
local function walkTo(w, pos)
	local target = ground(pos)
	w.humanoid.PlatformStand = false
	if w.walkTrack and not w.walkTrack.IsPlaying then
		w.walkTrack:Play()
	end
	local deadline = os.clock() + (target - w.root.Position).Magnitude / math.max(w.humanoid.WalkSpeed, 1) + 4
	local last, lastAt = w.root.Position, os.clock()
	while os.clock() < deadline do
		if down(w) then
			return false
		end
		w.humanoid:MoveTo(target)
		local flat = Vector3.new(target.X - w.root.Position.X, 0, target.Z - w.root.Position.Z)
		if flat.Magnitude < 2 then
			if w.walkTrack then
				w.walkTrack:Stop(0.2)
			end
			return true
		end
		if os.clock() - lastAt > 1.2 then
			if (w.root.Position - last).Magnitude < 1 then
				w.humanoid.Jump = true
			end
			last, lastAt = w.root.Position, os.clock()
		end
		task.wait(0.2)
	end
	if w.walkTrack then
		w.walkTrack:Stop(0.2)
	end
	return false
end

-- knocked over with a crate: it falls where he dropped it and waits there (stealable)
local function dropBox(w)
	local box = w.box
	local info = w.boxInfo
	w.box, w.boxInfo = nil, nil
	if box and box.Parent then
		letGo(box)
		if info then
			setWaiting(box, info)
		else
			game:GetService("Debris"):AddItem(box, 8)
		end
	end
end

-- around the OUTSIDE of the pizzeria: a fixed walkway (a pathfinder happily cuts through the
-- building's back rooms and gets him wedged). From the dock, south onto the grass, west along
-- the back, up the front by the lot, round to the north side.
local ROUTE = {
	Vector3.new(770, 0, -56), -- 1 the dock / where crates land
	Vector3.new(770, 0, -102), -- 2
	Vector3.new(690, 0, -102), -- 3
	Vector3.new(648, 0, -100), -- 4 below the hall windows
	Vector3.new(575, 0, -100), -- 5 below the side windows
	Vector3.new(535, 0, -82), -- 6
	Vector3.new(536, 0, -48), -- 7 the front
	Vector3.new(536, 0, -19), -- 8
	Vector3.new(536, 0, 8), -- 9
	Vector3.new(575, 0, 8), -- 10 the north side
}
local function nearestStop(pos)
	local best, bestD = 1, math.huge
	for i, p in ROUTE do
		local d = (Vector3.new(pos.X, 0, pos.Z) - p).Magnitude
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end
local function pathTo(w, pos, stopIf)
	local flatFrom = Vector3.new(w.root.Position.X, 0, w.root.Position.Z)
	if (flatFrom - Vector3.new(pos.X, 0, pos.Z)).Magnitude < 30 then
		return walkTo(w, pos) -- close by: straight there
	end
	local from = nearestStop(flatFrom)
	local to = nearestStop(pos)
	local step = to >= from and 1 or -1
	for i = from, to, step do
		if (stopIf and stopIf()) or not walkTo(w, ROUTE[i]) then
			return false
		end
	end
	return walkTo(w, pos)
end

-- the lowest stack that still has room (rows you can reach from the middle aisle)
local function freeSlot()
	local y = yard()
	local slots = y and y:FindFirstChild("Slots")
	local best
	for _, s in (slots and slots:GetChildren() or {}) do
		local z = s.Position.Z
		if (z > -33 and z < -29) or (z > -5 and z < -1) then
			if (s:GetAttribute("Stack") or 0) < 4 and (not best or s:GetAttribute("Stack") < best:GetAttribute("Stack")) then
				best = s
			end
		end
	end
	return best
end

local function stockUp(key, amount)
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	local v = shared and shared:FindFirstChild("Stock") and shared.Stock:FindFirstChild(key)
	if v then
		v.Value += amount
	end
end

-- inside the storage room? out through the shutter first (the walls are in the way otherwise)
local function leaveRoom(w)
	if w.root.Position.X < 776.5 then
		return true
	end
	return walkTo(w, Vector3.new(784, 0, -17)) and walkTo(w, INSIDE_DOOR) and walkTo(w, OUTSIDE_DOOR)
end

-- what a crate turns into once it's in storage
local function unpack(info)
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	if info.kind == "Utility" then
		local v = shared and shared:FindFirstChild("Values") and shared.Values:FindFirstChild(info.key)
		if v then
			v.Value = math.min(100, v.Value + info.amount)
		end
	elseif info.kind == "Gun" or info.kind == "Attachment" then
		local armory = ServerStorage:FindFirstChild("WarArmory") -- WarArsenal: into the armory locker
		if armory then
			armory:Fire(info.kind, info.key, info.name)
		end
	elseif info.kind == "Tool" then
		local batHook = ServerStorage:FindFirstChild("WarAddBats") -- WarArsenal: into the bat crate
		if batHook then
			batHook:Fire(info.amount)
		end
	else
		stockUp(info.key, info.amount)
	end
end

local function nearestCrate(w)
	local best, bestD
	for crate in waiting do
		if crate.Parent and (crate.Position - PALLET_AT).Magnitude < 160 then
			local d = (crate.Position - w.root.Position).Magnitude
			if not bestD or d < bestD then
				best, bestD = crate, d
			end
		end
	end
	return best
end

-- one trip: the crate out back -> shutter -> the stack
local function haul(w)
	local crate = nearestCrate(w)
	if not crate or not leaveRoom(w) then
		return
	end
	local away = (w.root.Position - crate.Position) * Vector3.new(1, 0, 1)
	if not pathTo(w, crate.Position + (away.Magnitude > 0.1 and away.Unit or Vector3.xAxis) * 2.5) then
		return
	end
	local info = waiting[crate]
	if not info or not crate.Parent or (crate.Position - w.root.Position).Magnitude > 7 then
		return -- somebody beat him to it
	end
	waiting[crate] = nil
	crate.StealPrompt.Enabled = false
	weldTo(crate, w.root, CFrame.new(0, 0.6, -1.7))
	w.box, w.boxInfo = crate, info
	w.humanoid.WalkSpeed = 7
	local ok = pathTo(w, OUTSIDE_DOOR) and walkTo(w, INSIDE_DOOR)
	local slot = ok and freeSlot()
	if slot then
		local aisleZ = slot.Position.Z < -15 and -26.5 or -7
		ok = walkTo(w, Vector3.new(784, 0, aisleZ)) and walkTo(w, Vector3.new(slot.Position.X, 0, aisleZ))
	elseif ok then
		ok = walkTo(w, Vector3.new(790, 0, -18)) -- shelves full: it goes on the floor
	end
	w.humanoid.WalkSpeed = 9
	if not ok or not w.box then
		dropBox(w) -- knocked over on the way: it's on the ground where he fell
		return
	end
	-- in storage: now it counts
	w.box, w.boxInfo = nil, nil
	crate:Destroy()
	if slot then
		local y = yard()
		local stack = Instance.new("Part")
		stack.Name = "Crate"
		stack.Anchored = true
		stack.Size = Vector3.new(4, 4, 4)
		stack.Color = Color3.fromRGB(150, 110, 70)
		stack.Material = Enum.Material.WoodPlanks
		stack.CFrame = CFrame.new(slot.Position + Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, math.rad(math.random(-6, 6)), 0)
		stack.Parent = y and y:FindFirstChild("Crates") or live
		slot:SetAttribute("Stack", (slot:GetAttribute("Stack") or 0) + 1)
		slot.Position += Vector3.new(0, 4.2, 0)
	end
	fxRemote:FireAllClients("Sound", "BoxFold", w.root.Position)
	onStored(info)
end

-- in storage (the mover or a worker brought it): now it counts, and BUSINESS climbs back a little
onStored = function(info)
	unpack(info)
	local warEvent = ServerStorage:FindFirstChild("WarEvent")
	if warEvent then
		warEvent:Fire("CrateStored", nil, info)
	end
end

------------------------------------------------------------------
-- Boarding up: the pizzeria's outside windows, one at a time
------------------------------------------------------------------

-- (the front door stays clear: customers come in that way)
local OPENINGS = {
	{ at = Vector3.new(546.9, 0, -19.1), width = 12.7, out = Vector3.new(-1, 0, 0) }, -- front windows
	{ at = Vector3.new(546.9, 0, -48.2), width = 12.7, out = Vector3.new(-1, 0, 0) },
	{ at = Vector3.new(559.9, 0, -61.7), width = 11, out = Vector3.new(0, 0, -1) }, -- side windows
	{ at = Vector3.new(590.9, 0, -61.7), width = 11, out = Vector3.new(0, 0, -1) },
	{ at = Vector3.new(559.9, 0, -6.4), width = 11, out = Vector3.new(0, 0, 1) },
	{ at = Vector3.new(591.1, 0, -6.4), width = 11, out = Vector3.new(0, 0, 1) },
	{ at = Vector3.new(641.4, 0, -70.2), width = 6.7, out = Vector3.new(0, 0, -1) }, -- hall windows
	{ at = Vector3.new(656.1, 0, -70.2), width = 6.7, out = Vector3.new(0, 0, -1) },
}
local BOARD_ROWS = { 2.6, 4.6, 6.6, 8.6 } -- heights above the ground

local function boardsOn(i)
	local n = 0
	for _, b in (boards and boards:GetChildren() or {}) do
		if b:GetAttribute("Opening") == i and b.Parent and not b:GetAttribute("Breaking") then
			n += 1
		end
	end
	return n
end

local function nailBoard(i, row)
	local o = OPENINGS[i]
	local g = ground(o.at + o.out * 2)
	local side = Vector3.new(-o.out.Z, 0, o.out.X)
	local center = Vector3.new(o.at.X, g.Y + BOARD_ROWS[row], o.at.Z) + o.out * 0.7
	local b = Instance.new("Part")
	b.Name = "Board"
	b.Size = Vector3.new(o.width + 0.8, 0.9, 0.25)
	b.Color = Color3.fromRGB(135 + math.random(-12, 12), 98, 62)
	b.Material = Enum.Material.WoodPlanks
	b.Anchored = true
	b.CFrame = CFrame.lookAt(center, center + o.out) * CFrame.Angles(0, 0, math.rad(math.random(-7, 7)))
	b:SetAttribute("Opening", i)
	b:SetAttribute("Row", row)
	b:SetAttribute("Kind", "Door") -- kicks / bats / bullets break it like a door
	b:SetAttribute("KicksNeeded", W("BoardKicks", 2))
	CollectionService:AddTag(b, BreakKit.TAG)
	b.Parent = boards
	fxRemote:FireAllClients("Sound", "DoorHit", center) -- bang bang
	local warEvent = ServerStorage:FindFirstChild("WarEvent")
	if warEvent then
		warEvent:Fire("Repair", nil, "Board")
	end
end

-- boards come from the store ("Level 1 Fence/Boards": Stock > Boards = windows' worth on hand).
-- A window uses one the first time it's boarded this round; fixing its broken boards is free.
local paid = {}
local function boardStock()
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	return shared and shared:FindFirstChild("Stock") and shared.Stock:FindFirstChild("Boards")
end

-- the next window that's missing boards (nearest first) - only ones we have boards for
local function nextOpening(w)
	local best, bestD
	local stock = boardStock()
	local canPay = stock and stock.Value > 0
	for i, o in OPENINGS do
		if boardsOn(i) < #BOARD_ROWS and (paid[i] or canPay) then
			local d = (o.at - w.root.Position).Magnitude
			if not bestD or d < bestD then
				best, bestD = i, d
			end
		end
	end
	return best
end

-- one window: walk there, then a board every couple of seconds. Stops for crates, and if
-- he's knocked down the job's not done (he'll come back to it).
local function boardUp(w)
	local i = nextOpening(w)
	if not i or not leaveRoom(w) then
		return false
	end
	if not paid[i] then
		local stock = boardStock()
		if not stock or stock.Value <= 0 then
			return false
		end
		stock.Value -= 1
		paid[i] = true
	end
	local o = OPENINGS[i]
	if not pathTo(w, o.at + o.out * 3, function()
		return next(waiting) ~= nil -- a crate landed: that comes first
	end) then
		return true
	end
	w.root.CFrame = CFrame.lookAt(w.root.Position, Vector3.new(o.at.X, w.root.Position.Y, o.at.Z))
	local perBoard = W("BoardTime", 8) / #BOARD_ROWS
	for row = 1, #BOARD_ROWS do
		local have = false
		for _, b in boards:GetChildren() do
			if b:GetAttribute("Opening") == i and b:GetAttribute("Row") == row then
				have = true
			end
		end
		if not have then
			local t = os.clock() + perBoard
			while os.clock() < t do
				if down(w) or next(waiting) ~= nil then
					return true -- hurt, or a crate landed: drop the hammer
				end
				task.wait(0.25)
			end
			nailBoard(i, row)
		end
	end
	return true
end

-- nap time: flat on the mattress
local function nap(w)
	local y = yard()
	local mattress = y and y:FindFirstChild("MoverMattress")
	if not mattress then
		return
	end
	local cf, size = mattress:GetBoundingBox()
	if not w.napping then
		if not leaveRoom(w) or not walkTo(w, cf.Position + Vector3.new(-3.5, 0, 0)) then
			return
		end
		w.napping = true
		w.humanoid.PlatformStand = true
		w.root.CFrame = CFrame.new(cf.Position + Vector3.new(0, size.Y / 2 + 0.7, 0)) * CFrame.Angles(math.rad(-90), math.rad(90), 0)
		w.root.AssemblyLinearVelocity = Vector3.zero
	end
end
local function wake(w)
	if w.napping then
		w.napping = false
		w.humanoid.PlatformStand = false
		if not RagdollKit.IsRagdolled(w.model) then
			w.root.CFrame = CFrame.new(w.root.Position + Vector3.new(-3, 2.5, 0))
		end
	end
end

local function brain(w)
	while w.model.Parent and w.humanoid.Health > 0 do
		if RagdollKit.IsRagdolled(w.model) then
			w.napping = false
			dropBox(w)
			task.wait(0.5)
		elseif next(waiting) ~= nil then
			wake(w) -- crates first, always
			haul(w)
			task.wait(0.3)
		elseif gameState:GetAttribute("Phase") == "Playing" and boards and nextOpening(w) then
			wake(w)
			boardUp(w)
			task.wait(0.3)
		else
			nap(w)
			task.wait(1)
		end
	end
	dropBox(w)
end

------------------------------------------------------------------
-- The roll-up shutter: a curtain of metal slats. Opening, the whole curtain rises and
-- each slat disappears into the drum housing at the top as it gets there (about 1.5s,
-- with a rattle). The mover opens it himself; players hold E. It closes behind you.
------------------------------------------------------------------

local SLAT = 0.8
local shutter = nil -- { slats = { {part, baseY} }, top, lift (NumberValue), open, prompt, center }
local function buildShutter(y)
	local panel = y:FindFirstChild("Shutter")
	if not panel then
		return nil
	end
	panel.Transparency, panel.CanCollide, panel.CanQuery = 1, false, false
	local old = y:FindFirstChild("ShutterSlats")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "ShutterSlats"
	local h = panel:GetAttribute("Height") or panel.Size.Y
	local bottom = (panel:GetAttribute("ClosedY") or panel.Position.Y) - h / 2
	local s = { slats = {}, top = bottom + h, open = false, center = panel.Position }
	for i = 0, math.floor(h / SLAT) - 1 do
		local slat = Instance.new("Part")
		slat.Name = "Slat"
		slat.Anchored = true
		slat.Size = Vector3.new(panel.Size.X, SLAT - 0.04, panel.Size.Z)
		slat.Color = i % 2 == 0 and Color3.fromRGB(176, 181, 186) or Color3.fromRGB(160, 165, 170)
		slat.Material = Enum.Material.CorrodedMetal
		local baseY = bottom + SLAT * (i + 0.5)
		slat.CFrame = CFrame.new(panel.Position.X, baseY, panel.Position.Z)
		slat.Parent = model
		table.insert(s.slats, { part = slat, baseY = baseY })
	end
	model.Parent = y
	s.lift = Instance.new("NumberValue")
	s.lift.Changed:Connect(function(lift)
		for _, sl in s.slats do
			local yPos = sl.baseY + lift
			local hidden = yPos > s.top - SLAT * 0.5 -- rolled up into the drum
			sl.part.CFrame = CFrame.new(s.center.X, math.min(yPos, s.top), s.center.Z)
			sl.part.Transparency = hidden and 1 or 0
			sl.part.CanCollide = not hidden
		end
	end)
	-- players open and close it by hand (from either side)
	s.prompt = Instance.new("ProximityPrompt")
	s.prompt.ActionText = "Open Shutter"
	s.prompt.ObjectText = "Storage"
	s.prompt.HoldDuration = 0.5
	s.prompt.MaxActivationDistance = 12
	s.prompt.RequiresLineOfSight = false
	s.prompt.Parent = panel
	return s
end

local nearSince = 0
local function setShutter(open)
	local s = shutter
	if not s or open == s.open then
		return
	end
	s.open = open
	s.prompt.ActionText = open and "Close Shutter" or "Open Shutter"
	local h = s.top - (s.slats[1] and s.slats[1].baseY - SLAT / 2 or s.top)
	TweenService:Create(s.lift, TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = open and h or 0 }):Play()
	fxRemote:FireAllClients("Sound", "Shutter", s.center)
	if open then
		nearSince = os.clock()
	end
end

local shutClock = 0
RunService.Heartbeat:Connect(function(dt)
	shutClock += dt
	if shutClock < 0.25 or not shutter then
		return
	end
	shutClock = 0
	local center = shutter.center
	local moverNear = mover and mover.model.Parent and mover.humanoid.Health > 0 and not mover.napping and (mover.root.Position - center).Magnitude < 12
	local anyoneNear = moverNear
	for _, p in Players:GetPlayers() do
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r and (r.Position - center).Magnitude < 10 then
			anyoneNear = true
		end
	end
	if moverNear then
		setShutter(true)
	end
	if anyoneNear then
		nearSince = os.clock()
	elseif shutter.open and os.clock() - nearSince > 3 then
		setShutter(false) -- shuts behind you
	end
end)

------------------------------------------------------------------
-- A fresh mover (and a closed shutter) every round
------------------------------------------------------------------

local function setup(map)
	task.wait(1)
	if map.Parent ~= workspace or not map:FindFirstChild("StorageYard") then
		return
	end
	if mover and mover.model.Parent then
		mover.model:Destroy()
	end
	shutter = buildShutter(map.StorageYard)
	if shutter then
		shutter.prompt.Triggered:Connect(function()
			setShutter(not shutter.open)
		end)
	end
	local mattress = map.StorageYard:FindFirstChild("MoverMattress")
	local spot = mattress and mattress:GetBoundingBox().Position + Vector3.new(-3.5, 0, 0) or OUTSIDE_DOOR
	-- a fresh round: last round's crates and boards are gone
	for crate in waiting do
		crate:Destroy()
	end
	for crate in stolen do
		dropStolen(crate)
		crate:Destroy()
	end
	table.clear(waiting)
	if boards then
		boards:Destroy()
	end
	boards = Instance.new("Folder")
	boards.Name = "Boards"
	boards.Parent = live
	-- no free boarding: a new round starts with no boards up and none on hand
	table.clear(paid)
	local stock = boardStock()
	if stock then
		stock.Value = 0
	end
	mover = makeMover(ground(spot))
	if mover then
		task.spawn(brain, mover)
	end
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "Store" then
		setup(child)
	end
end)
if workspace:FindFirstChild("Store") then
	task.spawn(setup, workspace.Store)
end
