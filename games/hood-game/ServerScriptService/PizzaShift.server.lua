--[[
	PIZZA SHIFT - the pizza shop job (Script, goes in ServerScriptService)

	When ReplicatedStorage > HoodDials > JobMode is "Pizza", the night shift is a pizza shop
	(the place with the trees, east side). Three jobs - pick one on the board by the door:
	  CLERK     customers walk up to the register: ring up exactly what they ask for.
	  CHEF      dough -> flatten -> sauce -> cheese -> topping -> oven (don't let it burn)
	            -> box it at the box table. The box lands on the ready rack.
	  DELIVERY  take a box off the rack and get it to the house on your phone's GPS.
	BOSS ORDERS (the star) need a package from the loading dock out back put on the pizza
	before it's boxed. Delivering Boss pizzas is the hourly quota; normal pizzas pay cash.
	With fewer than 3 players anyone can work any station.

	The stations live in the map: Store > PizzaJob. Every number is in ReplicatedStorage > PizzaDials.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DEFAULT_DIALS = {
	BakeTime = 8, -- seconds in the oven
	BurnTime = 12, -- seconds after it's done before it burns
	CustomerGapMin = 18, -- seconds between walk-in customers
	CustomerGapMax = 32,
	FirstBossOrder = 20, -- seconds into the shift before the Boss's first runner shows up
	BossOrderGapMin = 60,
	BossOrderGapMax = 90,
	CustomerPatience = 120, -- seconds a customer waits at the register before leaving
	DockStock = 6, -- packages on the pallet
	DockRestock = 15, -- seconds per package restocked
	PayNormal = 25,
	PayBoss = 150,
	PayStep = 5, -- taking an order or boxing a pizza
	FastTip = 15, -- extra if it's delivered within FastTime
	FastTime = 150,
	NervePerStep = 4,
	NervePerPackage = 15,
	NervePerDelivery = 10,
	NervePerBossDelivery = 30,
	DeliveryMinDistance = 60, -- how far from the shop the houses are
	DeliveryMaxDistance = 450,
	-- cash in hand (it only counts as store money once it's in the office safe: CashServer)
	CounterPrice = 15, -- what a walk-in pays at the register
	CounterBossPrice = 30,
	DeliveryPrice = 25, -- what the house pays on the doorstep
	DeliveryBossPrice = 50,
	RobChance = 0.1, -- the house pulls a gun instead of paying
}
local dials = ReplicatedStorage:FindFirstChild("PizzaDials") or Instance.new("Configuration")
dials.Name = "PizzaDials"
for name, value in DEFAULT_DIALS do
	if dials:GetAttribute(name) == nil then
		dials:SetAttribute(name, value)
	end
end
dials.Parent = ReplicatedStorage
local function V(name)
	local v = dials:GetAttribute(name)
	return v == nil and DEFAULT_DIALS[name] or v
end

local hoodDials = ReplicatedStorage:WaitForChild("HoodDials")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local phoneRemote = ReplicatedStorage:WaitForChild("HoodPhone")
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")
local rewardHook = ServerStorage:WaitForChild("HoodReward")
local remote = ReplicatedStorage:FindFirstChild("PizzaAction") or Instance.new("RemoteEvent")
remote.Name = "PizzaAction" -- server -> client: ("Register", info). client -> server: ("Ring", spot, id, topping, special)
remote.Parent = ReplicatedStorage

local sounds = ReplicatedStorage:WaitForChild("HoodSounds")
for name, s in { OvenDing = { "rbxasset://sounds/electronicpingshort.wav", 2.2 }, RegisterBeep = { "rbxasset://sounds/electronicpingshort.wav", 3 }, BoxFold = { "rbxasset://sounds/action_get_up.mp3", 1.8 }, Squish = { "rbxasset://sounds/action_jump_land.mp3", 1.6 } } do
	if sounds:GetAttribute(name) == nil then
		sounds:SetAttribute(name, s[1])
		sounds:SetAttribute(name .. "Pitch", s[2])
	end
end

local TOPPINGS = { "Cheese", "Pepperoni", "Sausage" }
local ROLE_COLORS = { Chef = Color3.fromRGB(230, 70, 60), Clerk = Color3.fromRGB(70, 140, 240), Delivery = Color3.fromRGB(60, 190, 100), Manager = Color3.fromRGB(230, 180, 50) }
-- what the specials (the orders that need a package) are called on the menu
local SPECIALS = { "Midnight Supreme", "Boss Special", "Night Shift Deluxe", "Big Tony's Classic", "Back Door Bianca", "The Usual", "Corner Store Combo", "Late Night Double" }
local NAMES = { "Tasha", "Marcus", "Dee", "Jamal", "Rita", "Lil Mo", "Kev", "Brianna", "Old Man Pete", "Tony", "Precious", "Andre" }

local function now()
	return workspace:GetServerTimeNow()
end
local function pizzaMode()
	return hoodDials:GetAttribute("JobMode") == "Pizza"
end
local function onShift()
	return gameState:GetAttribute("Phase") == "Playing" and gameState:GetAttribute("ShiftOn") == true
end
local function notify(player, message)
	notifyRemote:FireClient(player, message)
end
local function sound(name, position)
	fxRemote:FireAllClients("Sound", name, position)
end
local function textAll(from, message)
	for _, p in Players:GetPlayers() do
		phoneRemote:FireClient(p, "Text", from, message)
		fxRemote:FireClient(p, "Sound", "Text")
	end
end
local function reward(player, cash, nerve, boss)
	rewardHook:Fire(player, cash or 0, nerve or 0, boss == true)
end
local cashEvents = ServerStorage:WaitForChild("CashEvents", 10)
local function cashHook(name)
	return cashEvents and cashEvents:FindFirstChild(name)
end
local deliveryHook = ServerStorage:FindFirstChild("DeliveryRun") or Instance.new("BindableEvent")
deliveryHook.Name = "DeliveryRun" -- ("Start" | "End", player, order id, house position): the Jackers script listens
deliveryHook.Parent = ServerStorage
local function canWork(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and not character:GetAttribute("Ragdolled") and not character:GetAttribute("Downed") and not character:GetAttribute("PassedOut") and not character:GetAttribute("Eaten")
end

------------------------------------------------------------------
-- State
------------------------------------------------------------------

local live = workspace:FindFirstChild("PizzaLive") or Instance.new("Folder")
live.Name = "PizzaLive" -- pizzas, boxes, customers (cleared every shift)
live.Parent = workspace

local st = nil -- this map's stations
local orders = {} -- [id] = { id, topping, boss, place, position, status, box, slot, carrier, outAt, recipient }
local nextOrderId = 1
local customers = {} -- [spot number] = customer
local carry = {} -- [player] = { kind = "Dough" | "Pizza" | "Package" | "Box", model, order }
local ovens = {} -- [anchor] = { pizza, start, state }
local dockStock, nextRestock = 0, 0
local nextCustomer, nextBoss = math.huge, math.huge
local boardDirty = true
local sentBlip = {} -- [player] = key of the GPS blip we last sent
local running = false

-- holding something already? (pizza-job items here, or a prop from CarryServer)
local function handsFull(player)
	return carry[player] ~= nil or player:GetAttribute("Carrying") ~= nil
end
-- the pizzeria store's stock (PizzeriaEconomy): false + a message if it's run out
local function useStock(player, key)
	local events = ServerStorage:FindFirstChild("PizzeriaEvents")
	local fn = events and events:FindFirstChild("UseStock")
	if not fn then
		return true
	end
	local ok, reason = fn:Invoke(key, 1)
	if not ok then
		notify(player, (reason or ("Out of " .. key .. ".")) .. " The manager can buy more on the office computer.")
	end
	return ok
end
local function pizzaEvent(name, ...)
	local events = ServerStorage:FindFirstChild("PizzeriaEvents")
	local e = events and events:FindFirstChild(name)
	if e then
		e:Fire(...)
	end
end

------------------------------------------------------------------
-- Things you carry: welded in front of you
------------------------------------------------------------------

local function newModel(name)
	local m = Instance.new("Model")
	m.Name = name
	return m
end
local function part(model, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end
local UP = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder so it lies flat

local function setAnchored(model, anchored)
	for _, d in model:GetDescendants() do
		if d:IsA("WeldConstraint") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = anchored
			d.Massless = not anchored
		end
	end
end
-- hold it out in front, at chest height
local function attach(player, model)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		model:Destroy()
		return false
	end
	setAnchored(model, true) -- (also clears any old welds)
	local hold = root.CFrame * CFrame.new(0, -0.1, -1.9)
	if model:GetAttribute("Flat") then
		hold *= UP
	end
	model:PivotTo(hold)
	local main = model.PrimaryPart
	local function weld(a, b)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = a, b
		w.Parent = b
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Massless = true
			if p ~= main then
				weld(main, p)
			end
		end
	end
	weld(root, main)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	model.Parent = live
	return true
end
-- set it down somewhere (anchored)
local function putDown(model, cf)
	setAnchored(model, true)
	model:PivotTo(cf)
	model.Parent = live
end
local function setCarry(player, kind, model, order)
	local c = carry[player]
	if c and c.model and c.model.Parent and c.model ~= model then
		c.model:Destroy()
	end
	if kind then
		carry[player] = { kind = kind, model = model, order = order }
		if model then
			attach(player, model)
		end
	else
		carry[player] = nil
	end
	if player.Character then
		player.Character:SetAttribute("Carry", kind)
	end
	boardDirty = true
end

------------------------------------------------------------------
-- What things look like
------------------------------------------------------------------

local DOUGH = Color3.fromRGB(242, 220, 168)
local BAKED = Color3.fromRGB(222, 170, 95)
local BURNT = Color3.fromRGB(45, 32, 25)

local function makeDough()
	local m = newModel("Dough")
	m.PrimaryPart = part(m, "Main", Vector3.new(1.7, 1.7, 1.7), CFrame.new(), DOUGH, Enum.Material.Sand, Enum.PartType.Ball)
	return m
end
local function makePackage()
	local m = newModel("Package")
	local box = part(m, "Main", Vector3.new(1.6, 1.1, 1.6), CFrame.new(), Color3.fromRGB(160, 120, 75), Enum.Material.Cardboard)
	part(m, "Tape", Vector3.new(0.4, 1.12, 1.62), CFrame.new(), Color3.fromRGB(205, 180, 130), Enum.Material.SmoothPlastic)
	m.PrimaryPart = box
	return m
end
-- redraw a pizza from its attributes (only while it's sitting still)
local function dress(pizza)
	for _, p in pizza:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "Main" then
			p:Destroy()
		end
	end
	local main = pizza.PrimaryPart
	local baked = pizza:GetAttribute("Baked")
	local burnt = baked == "Burnt"
	if pizza:GetAttribute("Stage") == "Dough" then
		main.Shape = Enum.PartType.Ball
		main.Size = Vector3.new(1.7, 1.7, 1.7)
		main.Color = DOUGH
		return
	end
	main.Shape = Enum.PartType.Cylinder
	main.Size = Vector3.new(0.3, 3.6, 3.6)
	main.Color = burnt and BURNT or (baked == "Baked" and BAKED or DOUGH)
	local flat = main.CFrame * UP:Inverse()
	local function layer(name, dia, y, color, material)
		part(pizza, name, Vector3.new(0.06, dia, dia), flat * CFrame.new(0, y, 0) * UP, color, material)
	end
	if pizza:GetAttribute("Sauce") then
		layer("Sauce", 3.15, 0.17, burnt and BURNT or Color3.fromRGB(190, 40, 30))
	end
	if pizza:GetAttribute("Cheese") then
		layer("Cheese", 2.95, 0.21, burnt and BURNT or (baked == "Baked" and Color3.fromRGB(250, 205, 90) or Color3.fromRGB(255, 240, 170)), Enum.Material.Sand)
	end
	local topping = pizza:GetAttribute("Topping")
	if topping == "Pepperoni" or topping == "Sausage" then
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2
			local r = i == 7 and 0 or 0.95
			local pos = flat * CFrame.new(math.cos(a) * r, 0.26, math.sin(a) * r)
			if topping == "Pepperoni" then
				part(pizza, "Pepperoni", Vector3.new(0.08, 0.6, 0.6), pos * UP, burnt and BURNT or Color3.fromRGB(165, 35, 30))
			else
				part(pizza, "Sausage", Vector3.new(0.35, 0.25, 0.35), pos, burnt and BURNT or Color3.fromRGB(120, 70, 40), Enum.Material.Sand)
			end
		end
	end
end
local function makePizza()
	local m = newModel("Pizza")
	m:SetAttribute("Flat", true)
	m:SetAttribute("Stage", "Dough")
	m:SetAttribute("Topping", "None")
	m:SetAttribute("Baked", "Raw")
	m.PrimaryPart = part(m, "Main", Vector3.new(1.7, 1.7, 1.7), CFrame.new(), DOUGH, Enum.Material.Sand, Enum.PartType.Ball)
	return m
end
local function pizzaName(pizza)
	local t = pizza:GetAttribute("Topping")
	return (t == "None" and "Cheese" or t) .. " pizza"
end
local function pizzaReady(pizza)
	return pizza:GetAttribute("Stage") == "Base" and pizza:GetAttribute("Sauce") and pizza:GetAttribute("Cheese")
end
local function makeBox(order)
	local m = newModel("PizzaBox")
	local box = part(m, "Main", Vector3.new(3.4, 0.7, 3.4), CFrame.new(), Color3.fromRGB(235, 222, 195), Enum.Material.Cardboard)
	part(m, "Logo", Vector3.new(1.8, 0.72, 1.8), CFrame.new(), Color3.fromRGB(200, 45, 40), Enum.Material.SmoothPlastic)
	m.PrimaryPart = box
	local tag = Instance.new("BillboardGui")
	tag.Name = "Tag"
	tag.Size = UDim2.fromOffset(110, 34)
	tag.StudsOffset = Vector3.new(0, 1.2, 0)
	tag.MaxDistance = 40
	tag.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 0.3
	t.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = ("#%d %s%s"):format(order.id, order.topping:upper(), order.boss and (" ★ " .. (order.special or "SPECIAL"):upper()) or "")
	t.Parent = tag
	tag.Parent = box
	return m
end

------------------------------------------------------------------
-- Customers: walk in, order at the register, walk out
------------------------------------------------------------------

local function makePerson(boss)
	local m = newModel(boss and "Boss Runner" or "Customer")
	local shirt = boss and Color3.fromRGB(25, 25, 28) or Color3.fromHSV(math.random(), 0.45, 0.75)
	local skin = ({ Color3.fromRGB(105, 70, 50), Color3.fromRGB(150, 105, 75), Color3.fromRGB(200, 160, 120), Color3.fromRGB(80, 55, 40) })[math.random(4)]
	local legs = part(m, "Legs", Vector3.new(1.8, 2.6, 1), CFrame.new(0, 1.3, 0), Color3.fromRGB(35, 40, 55), Enum.Material.Fabric)
	part(m, "Torso", Vector3.new(2.2, 2.4, 1.2), CFrame.new(0, 3.8, 0), shirt, Enum.Material.Fabric)
	local head = part(m, "Head", Vector3.new(1.25, 1.3, 1.25), CFrame.new(0, 5.65, 0), skin)
	if boss then
		part(m, "Hood", Vector3.new(1.5, 1.5, 1.45), CFrame.new(0, 5.75, 0.08), shirt, Enum.Material.Fabric)
	end
	for _, p in m:GetChildren() do
		p.CanCollide = false
	end
	m.PrimaryPart = legs
	local bubble = Instance.new("BillboardGui")
	bubble.Name = "Bubble"
	bubble.Size = UDim2.fromOffset(230, 60)
	bubble.StudsOffset = Vector3.new(0, 2.4, 0)
	bubble.MaxDistance = 60
	bubble.Enabled = false
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.new(1, 1, 1)
	t.TextColor3 = Color3.fromRGB(20, 20, 20)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.Parent = bubble
	Instance.new("UICorner", t).CornerRadius = UDim.new(0, 10)
	bubble.Parent = head
	return m
end
local function say(person, message)
	local bubble = person:FindFirstChild("Head") and person.Head:FindFirstChild("Bubble")
	if bubble then
		bubble.TextLabel.Text = message or ""
		bubble.Enabled = message ~= nil and message ~= ""
	end
end
local function walk(person, to, speed)
	local from = person:GetPivot().Position
	local target = Vector3.new(to.X, from.Y, to.Z)
	local dist = (target - from).Magnitude
	if dist < 0.1 then
		return
	end
	local dir = (target - from).Unit
	local t0 = os.clock()
	local dur = dist / (speed or 9)
	while person.Parent and not person:GetAttribute("Hit") do
		local a = math.min(1, (os.clock() - t0) / dur)
		local pos = from:Lerp(target, a) + Vector3.new(0, math.abs(math.sin((os.clock() - t0) * 9)) * 0.12, 0)
		person:PivotTo(CFrame.lookAt(pos, pos + dir))
		if a >= 1 then
			break
		end
		task.wait()
	end
end

-- a house to deliver to (the same DropSpots the GPS already knew about)
local function pickAddress()
	local shop = st and st.shopCenter.Position or Vector3.new(600, 6, -35)
	local good, all = {}, {}
	local map = workspace:FindFirstChild("Store")
	for _, spot in CollectionService:GetTagged("DropSpot") do
		if spot:IsA("BasePart") and map and spot:IsDescendantOf(map) then
			table.insert(all, spot)
			local d = (spot.Position - shop).Magnitude
			if d >= V("DeliveryMinDistance") and d <= V("DeliveryMaxDistance") then
				table.insert(good, spot)
			end
		end
	end
	local list = #good > 0 and good or all
	local spot = list[math.random(#list)]
	if not spot then
		return "the corner", shop + Vector3.new(-80, 0, 0)
	end
	return spot:GetAttribute("Place") or "the drop", spot.Position
end

local refreshRegisters -- defined below
local function orderLine(c)
	if c.runner then
		return ("Boss sent me. %s... the %s. Take it to %s."):format(c.want, c.special, c.place)
	elseif c.boss then
		return ("One %s, and make it the %s. Deliver to %s."):format(c.want:lower(), c.special, c.place)
	end
	return ("One %s, delivered to %s."):format(c.want:lower(), c.place)
end
-- runner = the Boss's guy in the dark hoodie (always a special); regular customers order specials half the time
local function spawnCustomer(runner)
	if not st then
		return false
	end
	local spot
	for i = 1, #st.registers do
		if not customers[i] then
			spot = i
			break
		end
	end
	if not spot then
		return false
	end
	local boss = runner or math.random() < 0.5
	local person = makePerson(runner)
	local want = TOPPINGS[math.random(#TOPPINGS)]
	local place, position = pickAddress()
	local c = { person = person, want = want, boss = boss, runner = runner, special = boss and SPECIALS[math.random(#SPECIALS)] or nil, place = place, position = position, ready = false, id = math.random(1, 1e6), name = NAMES[math.random(#NAMES)] }
	customers[spot] = c
	-- they come from the street, outside the front door
	person:PivotTo(CFrame.new(st.door.Position + Vector3.new(-18, 1.3, math.random(-6, 6))))
	person.Parent = live
	task.spawn(function()
		walk(person, st.door.Position + Vector3.new(0, 1.3, 0), 9)
		local stand = st.customerSpots[spot].Position + Vector3.new(0, 1.3, 0)
		walk(person, Vector3.new(stand.X - 8, stand.Y, st.door.Position.Z), 9)
		walk(person, stand, 9)
		if not person.Parent or customers[spot] ~= c then
			return
		end
		person:PivotTo(CFrame.lookAt(stand, stand + Vector3.xAxis))
		c.ready = true
		c.since = now()
		say(person, orderLine(c))
		refreshRegisters()
	end)
	return true
end
local function customerLeaves(spot, message)
	local c = customers[spot]
	if not c then
		return
	end
	customers[spot] = nil
	refreshRegisters()
	say(c.person, message)
	task.spawn(function()
		task.wait(1.2)
		say(c.person, nil)
		local p = c.person:GetPivot().Position
		walk(c.person, Vector3.new(p.X - 8, p.Y, st and st.door.Position.Z or p.Z), 10)
		if st then
			walk(c.person, st.door.Position + Vector3.new(0, 1.3, 0), 10)
			walk(c.person, st.door.Position + Vector3.new(-18, 1.3, 0), 10)
		end
		if not c.person:GetAttribute("Hit") then
			c.person:Destroy()
		end
	end)
end

-- golf carts run customers over too: they go flying and the order walks with them
local custClock = 0
RunService.Heartbeat:Connect(function(dt)
	custClock += dt
	if custClock < 0.1 then
		return
	end
	custClock = 0
	for _, cart in CollectionService:GetTagged("GolfCart") do
		local ch = cart:IsDescendantOf(workspace) and cart:FindFirstChild("Chassis")
		local v = ch and ch.AssemblyLinearVelocity
		if v and Vector3.new(v.X, 0, v.Z).Magnitude > 12 then
			for _, person in live:GetChildren() do
				local legs = person:IsA("Model") and person.PrimaryPart
				if legs and not person:GetAttribute("Hit") and (legs.Position - ch.Position).Magnitude < 5 and (person.Name == "Customer" or person.Name == "Boss Runner") then
					person:SetAttribute("Hit", true)
					for spot, c in customers do
						if c.person == person then
							customers[spot] = nil
							refreshRegisters()
						end
					end
					say(person, nil)
					for _, p in person:GetChildren() do
						if p:IsA("BasePart") then
							if p ~= legs then
								local w = Instance.new("WeldConstraint")
								w.Part0, w.Part1 = legs, p
								w.Parent = p
							end
							p.CanCollide = true
							p.Anchored = false
						end
					end
					legs.AssemblyLinearVelocity = v * 1.1 + Vector3.new(0, 14, 0)
					legs.AssemblyAngularVelocity = Vector3.new(math.random(-9, 9), math.random(-9, 9), math.random(-9, 9))
					sound("CartCrash", legs.Position)
					game:GetService("Debris"):AddItem(person, 12)
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- The order board
------------------------------------------------------------------

local STATUS_TEXT = { Open = "MAKE IT", Ready = "ON THE RACK", Out = "OUT FOR DELIVERY" }
local function refreshBoard()
	boardDirty = false
	if not st then
		return
	end
	local list = {}
	for _, o in orders do
		table.insert(list, o)
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	for _, gui in st.boardGuis do
		local holder = gui.Rows
		for _, r in holder:GetChildren() do
			if r:IsA("TextLabel") then
				r:Destroy()
			end
		end
		if #list == 0 then
			local r = Instance.new("TextLabel")
			r.Size = UDim2.new(1, 0, 0, 40)
			r.BackgroundTransparency = 1
			r.TextScaled = true
			r.Font = Enum.Font.GothamBold
			r.TextColor3 = Color3.fromRGB(150, 150, 160)
			r.Text = "No orders yet - customers order at the register"
			r.Parent = holder
		end
		for i, o in list do
			if i > 7 then
				break
			end
			local r = Instance.new("TextLabel")
			r.Size = UDim2.new(1, 0, 0, 44)
			r.BackgroundTransparency = 1
			r.TextScaled = true
			r.Font = Enum.Font.GothamBold
			r.TextXAlignment = Enum.TextXAlignment.Left
			r.LayoutOrder = o.id
			local extra = ""
			if o.boss and o.status == "Open" then
				extra = "  (needs a package)"
			end
			r.Text = ("#%d  %s%s  -  %s  -  %s%s"):format(o.id, o.topping:upper(), o.boss and (" ★ " .. (o.special or "SPECIAL"):upper()) or "", o.place, STATUS_TEXT[o.status] or o.status, extra)
			r.TextColor3 = o.status == "Open" and Color3.fromRGB(255, 225, 120) or (o.status == "Ready" and Color3.fromRGB(120, 240, 150) or Color3.fromRGB(150, 190, 255))
			r.Parent = holder
		end
	end
end
local function makeBoardGui(board, face)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 60
	g.LightInfluence = 0
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 52)
	title.BackgroundColor3 = Color3.fromRGB(190, 35, 30)
	title.TextScaled = true
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Text = "ORDERS"
	title.Parent = g
	local rows = Instance.new("Frame")
	rows.Name = "Rows"
	rows.Size = UDim2.new(1, -24, 1, -64)
	rows.Position = UDim2.fromOffset(12, 58)
	rows.BackgroundTransparency = 1
	rows.Parent = g
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = rows
	g.Parent = board
	return g
end

------------------------------------------------------------------
-- Stations
------------------------------------------------------------------

local function prompt(parent, action, object, hold, distance)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object or ""
	p.HoldDuration = hold or 0
	-- the stations sit close together: a short reach so only the one you're at shows up
	-- (people out on the street - the doorstep - keep their longer reach)
	p.MaxActivationDistance = parent:IsDescendantOf(live) and (distance or 8) or math.min(distance or 8, 5)
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	p.Parent = parent
	return p
end

-- the pizza on the table nearest you that's ready for this step
local function nearestPizza(player, test)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not st then
		return nil
	end
	local best, bestD
	for _, spot in st.prep do
		local pz = spot.pizza
		if pz and pz.Parent and test(pz) then
			local d = (spot.anchor.Position - root.Position).Magnitude
			if d < 22 and (not bestD or d < bestD) then
				best, bestD = spot, d
			end
		end
	end
	return best
end

local function prepText(spot)
	local pz = spot.pizza
	if not pz then
		return "Put Dough Here", spot.package and "package waiting here" or "Prep spot"
	elseif pz:GetAttribute("Stage") == "Dough" then
		return "Flatten", "Dough"
	elseif pizzaReady(pz) then
		return "Pick Up", pizzaName(pz) .. (pz:GetAttribute("HasPackage") and " (+package)" or "")
	else
		return "Pick Up", "needs " .. (pz:GetAttribute("Sauce") and "cheese" or "sauce")
	end
end
local function refreshPrep(spot)
	local action, object = prepText(spot)
	spot.prompt.ActionText = action
	spot.prompt.ObjectText = object
end

local function ovenText(oven)
	if not oven.pizza then
		return "Bake Pizza", "Oven", true
	elseif oven.state == "Cooking" then
		return "Baking...", "Oven", false
	elseif oven.state == "Done" then
		return "Take Out", pizzaName(oven.pizza) .. " - done!", true
	else
		return "Take Out", "BURNT", true
	end
end
local function refreshOven(oven)
	local action, object, enabled = ovenText(oven)
	oven.prompt.ActionText = action
	oven.prompt.ObjectText = object
	oven.prompt.Enabled = enabled
	oven.bar.Visible = oven.pizza ~= nil
end

function refreshRegisters()
	if not st then
		return
	end
	for i, reg in st.registers do
		local c = customers[i]
		reg.prompt.Enabled = c ~= nil and c.ready
		reg.prompt.ObjectText = c and c.ready and ((c.boss and "★ " or "") .. c.name) or "Register"
	end
end

-- pallet of packages at the dock
local function refreshDock()
	if not st then
		return
	end
	for _, p in st.palletStack:GetChildren() do
		p:Destroy()
	end
	local base = st.pallet.CFrame * CFrame.new(0, 0.25 + 0.55, 0)
	for i = 1, dockStock do
		local col = (i - 1) % 4
		local row = (i - 1) // 4
		local pkg = makePackage()
		pkg:PivotTo(base * CFrame.new((col % 2) * 1.7 - 0.85, row * 1.12, (col // 2) * 1.7 - 0.85))
		pkg.Parent = st.palletStack
	end
	st.dockPrompt.ObjectText = ("Packages (%d)"):format(dockStock)
	st.dockPrompt.Enabled = dockStock > 0
	-- the bin by the prep spots shows (up to 4 of) the same stock
	if st.shelf then
		st.shelfStack:ClearAllChildren()
		for i = 1, math.min(dockStock, 4) do
			local pkg = makePackage()
			pkg:PivotTo(st.shelf.CFrame * CFrame.new(((i - 1) % 2) * 1.7 - 0.85, 0.65, ((i - 1) // 2) * 1.7 - 0.85))
			pkg.Parent = st.shelfStack
		end
		st.shelfPrompt.ObjectText = ("Package bin (%d)"):format(dockStock)
		st.shelfPrompt.Enabled = dockStock > 0
	end
end

-- where a finished box goes: the first free slot on the ready rack
local function freeSlot()
	for i, slot in st.rack do
		if not slot.order then
			return i, slot
		end
	end
end
------------------------------------------------------------------
-- The doorstep: a quick chat, the money changes hands, the box changes hands.
-- Now and then they pull a gun instead (RobChance).
------------------------------------------------------------------

local dialogs = {} -- [player] = { order, step }
local function openDialog(player, order, text, options)
	dialogs[player] = { order = order, options = options }
	remote:FireClient(player, "Dialog", { id = order.id, npc = order.residentName or "Customer", text = text, options = options })
end
local function closeDialog(player)
	dialogs[player] = nil
	remote:FireClient(player, "DialogClose")
end

local function makeResident(order)
	local desc = Instance.new("HumanoidDescription")
	local skin = ({ Color3.fromRGB(105, 70, 50), Color3.fromRGB(150, 105, 75), Color3.fromRGB(200, 160, 120), Color3.fromRGB(80, 55, 40) })[math.random(4)]
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
	desc.TorsoColor = Color3.fromHSV(math.random(), 0.4, 0.6)
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(40, 45, 60), Color3.fromRGB(40, 45, 60)
	local ok, m = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not m then
		return nil
	end
	m.Name = "Resident"
	order.residentName = NAMES[math.random(#NAMES)]
	local humanoid = m:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	pcall(m.ScaleTo, m, hoodDials:GetAttribute("PlayerScale") or 0.88)
	local ground = workspace:Raycast(order.position + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0))
	local feet = ground and ground.Position or order.position
	m:PivotTo(CFrame.new(feet + Vector3.new(0, 3, 0)))
	m:SetAttribute("NoIdle", true)
	CollectionService:AddTag(m, "ShopNPC") -- shots, kicks, the bat, carts
	m.Parent = live
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			pcall(p.SetNetworkOwner, p, nil)
		end
	end
	local talk = prompt(m.HumanoidRootPart, "Talk", "#" .. order.id .. " - " .. order.residentName, 0.3, 10)
	talk.Triggered:Connect(function(who)
		if humanoid.Health <= 0 or order.status ~= "Out" then
			return
		end
		if order.carrier ~= who or not carry[who] or carry[who].order ~= order then
			notify(who, "That's not your delivery (or you're not holding it).")
			return
		end
		local price = order.boss and V("DeliveryBossPrice") or V("DeliveryPrice")
		openDialog(who, order, "Pizza for me?", { ("Here's your order. That's $%d."):format(price), "Never mind." })
		dialogs[who].step = "Greet"
	end)
	-- knocked out or killed: the delivery's off
	humanoid.HealthChanged:Connect(function(hp)
		if hp <= 0 and order.status == "Out" then
			order.robbing = nil
		end
	end)
	return m
end

local function finishDelivery(who, order)
	local person = order.recipient
	local fast = now() - order.outAt <= V("FastTime")
	local pay = (order.boss and V("PayBoss") or V("PayNormal")) + (fast and V("FastTip") or 0)
	local price = order.boss and V("DeliveryBossPrice") or V("DeliveryPrice")
	order.status = "Done"
	orders[order.id] = nil
	setCarry(who, nil)
	reward(who, pay, order.boss and V("NervePerBossDelivery") or V("NervePerDelivery"), order.boss)
	local give = cashHook("GiveCash")
	if give then
		give:Invoke(who, price) -- the store's money, in your hand: get it to the office safe
	end
	deliveryHook:Fire("End", who, order.id)
	if person and person:FindFirstChild("HumanoidRootPart") then
		sound("Sale", person.HumanoidRootPart.Position)
	end
	notify(who, ("Delivered #%d  +$%d for you. $%d cash for the shop - put it in the office safe."):format(order.id, pay, price))
	if order.boss then
		textAll("Boss", ("Boss order #%d made it. That's how it's done."):format(order.id))
	end
	task.delay(4, function()
		if person and person.Parent then
			person:Destroy()
		end
	end)
	boardDirty = true
end

-- the gun comes out
local function pullGun(person)
	local hand = person:FindFirstChild("RightHand")
	if not hand or person:FindFirstChild("Gun") then
		return
	end
	local gun = Instance.new("Part")
	gun.Name = "Gun"
	gun.Size = Vector3.new(0.25, 0.45, 1.1)
	gun.Color = Color3.fromRGB(25, 25, 28)
	gun.Material = Enum.Material.Metal
	gun.CanCollide, gun.Massless = false, true
	gun.CFrame = hand.CFrame * CFrame.new(0, -0.2, -0.5)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = hand, gun
	w.Parent = gun
	gun.Parent = person
	-- arm up, pointing
	local shoulder = person:FindFirstChild("RightShoulder", true)
	if shoulder and shoulder:IsA("Motor6D") then
		shoulder.C0 = shoulder.C0 * CFrame.Angles(math.rad(85), 0, 0)
	end
end
local hurtHook = ServerStorage:FindFirstChild("HoodHurt")
local function robberShoots(order, who)
	local person = order.recipient
	local hum = person and person:FindFirstChildOfClass("Humanoid")
	for _ = 1, 3 do
		if not hum or hum.Health <= 0 or person:GetAttribute("Ragdolled") then
			return
		end
		local root = who.Character and who.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
		local from = person.HumanoidRootPart.Position
		person.HumanoidRootPart.CFrame = CFrame.lookAt(from, Vector3.new(root.Position.X, from.Y, root.Position.Z))
		sound("GunShot", from)
		if math.random() < 0.6 and (root.Position - from).Magnitude < 60 then
			local dir = root.Position - from
			hurtHook = hurtHook or ServerStorage:FindFirstChild("HoodHurt")
			if hurtHook then
				hurtHook:Fire(who, 25, Vector3.new(dir.X, 0, dir.Z).Unit)
			end
		end
		task.wait(0.55)
	end
end

local function handOver(who, order)
	-- robbed: the pizza and every bill you had on you
	local take = cashHook("TakeCash")
	local lost = take and take:Invoke(who) or 0
	order.robbing = nil
	order.status = "Done"
	orders[order.id] = nil
	setCarry(who, nil)
	deliveryHook:Fire("End", who, order.id)
	notify(who, lost > 0 and ("Robbed. They took the pizza and your $%d."):format(lost) or "Robbed. They took the pizza.")
	local person = order.recipient
	if person and person.Parent then
		say(person, nil)
		local hum = person:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:MoveTo(person.HumanoidRootPart.Position + Vector3.new(math.random(-40, 40), 0, math.random(-40, 40)))
		end
		task.delay(6, function()
			if person.Parent then
				person:Destroy()
			end
		end)
	end
	boardDirty = true
end

local function onDialogPick(who, id, choice)
	local d = dialogs[who]
	if not d or d.order.id ~= id then
		return
	end
	local order = d.order
	local person = order.recipient
	local hum = person and person:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or order.status ~= "Out" then
		closeDialog(who)
		return
	end
	if d.step == "Greet" then
		if choice ~= 1 then
			closeDialog(who)
			return
		end
		if order.robber then
			pullGun(person)
			sound("Grab", person.HumanoidRootPart.Position)
			local root = who.Character and who.Character:FindFirstChild("HumanoidRootPart")
			order.robbing = { who = who, at = root and root.Position }
			openDialog(who, order, "Nah. Hand it over. The pizza AND your cash. Don't move.", { "Hand it over.", "Walk away." })
			dialogs[who].step = "Robbed"
		else
			openDialog(who, order, "Thanks, here's the money.", { "(Take the cash, hand over the box)" })
			dialogs[who].step = "Pay"
		end
	elseif d.step == "Pay" then
		closeDialog(who)
		finishDelivery(who, order)
		say(person, order.boss and "...The Boss says thanks." or "Enjoy your night.")
	elseif d.step == "Robbed" then
		closeDialog(who)
		if choice == 1 then
			handOver(who, order)
		end
		-- "Walk away": the gun stays on you. Move before you hand it over and they shoot.
	end
end

-- a robber watching you: move and they shoot (only then)
RunService.Heartbeat:Connect(function()
	for _, order in orders do
		local r = order.robbing
		if r and r.at and not r.shot then
			local root = r.who.Character and r.who.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - r.at).Magnitude > 5 then
				r.shot = true
				closeDialog(r.who)
				if order.recipient then
					say(order.recipient, "I SAID DON'T MOVE.")
				end
				task.spawn(robberShoots, order, r.who)
			end
		end
	end
end)

-- a box knocked out of your hands: it tumbles off, and anyone on the job can pick it back up
local function looseBox(player, velocity)
	local c = carry[player]
	if not c or c.kind ~= "Box" or not c.model or not c.model.Parent then
		return
	end
	local model, order = c.model, c.order
	carry[player] = nil
	if player.Character then
		player.Character:SetAttribute("Carry", nil)
	end
	local main = model.PrimaryPart
	for _, d in model:GetDescendants() do
		if d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Massless = false
			p.CanCollide = p == main
			p.CanQuery = true
			if p ~= main then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = main, p
				w.Parent = p
			end
			p.Anchored = false
		end
	end
	main.AssemblyLinearVelocity = velocity + Vector3.new(math.random(-6, 6), 14, math.random(-6, 6))
	main.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
	if order then
		order.status = "Loose"
		order.carrier = nil
	end
	if dialogs[player] then
		closeDialog(player)
	end
	local pick = prompt(main, "Pick Up Box", order and ("#%d to %s"):format(order.id, order.place) or "Pizza box", 0.6, 8)
	pick.Triggered:Connect(function(who)
		if not canWork(who) or handsFull(who) or (order and order.status ~= "Loose") then
			return
		end
		pick:Destroy()
		if order then
			order.status = "Out"
			order.carrier = who
		end
		setCarry(who, "Box", model, order)
		sound("Grab", main.Position)
	end)
	sound("BoxFold", main.Position)
	boardDirty = true
end

local function shelve(order)
	local i, slot = freeSlot()
	if not slot then
		return false
	end
	slot.order = order
	order.slot = i
	order.status = "Ready"
	local box = order.box or makeBox(order)
	order.box = box
	putDown(box, slot.anchor.CFrame * CFrame.new(0, 0.45, 0))
	local p = box.PrimaryPart:FindFirstChildOfClass("ProximityPrompt") or prompt(box.PrimaryPart, "Take Order", "", 0.3, 8)
	p.ObjectText = ("#%d to %s"):format(order.id, order.place)
	p.Enabled = true
	if not order.promptHooked then
		order.promptHooked = true
		p.Triggered:Connect(function(player)
			if order.status ~= "Ready" or not canWork(player) then
				return
			end
			if carry[player] then
				notify(player, "Your hands are full.")
				return
			end
			st.rack[order.slot].order = nil
			order.slot = nil
			order.status = "Out"
			order.carrier = player
			order.outAt = order.outAt or now()
			p.Enabled = false
			setCarry(player, "Box", box, order)
			-- the customer comes out to meet you (a real person: you can talk to them, or fight them)
			if not order.recipient then
				order.robber = math.random() < V("RobChance")
				order.recipient = makeResident(order)
			end
			deliveryHook:Fire("Start", player, order.id, order.position)
			boardDirty = true
		end)
	end
	boardDirty = true
	return true
end

-- someone dropped what they were holding (died, went down, left)
local function dropCarry(player)
	local c = carry[player]
	if not c then
		return
	end
	carry[player] = nil
	if c.kind == "Box" and c.order and c.order.status == "Out" then
		-- the box goes back on the rack for someone else
		if not shelve(c.order) then
			c.model:Destroy()
			orders[c.order.id] = nil
		end
		c.order.carrier = nil
		if c.order.recipient then
			c.order.recipient:Destroy()
			c.order.recipient = nil
		end
	elseif c.model and c.model.Parent then
		c.model:Destroy()
	end
	if player.Character then
		player.Character:SetAttribute("Carry", nil)
	end
	boardDirty = true
end

-- which order does a finished pizza fill? Boss orders need the package on it.
local function matchOrder(pizza)
	local topping = pizza:GetAttribute("Topping")
	if topping == "None" then
		topping = "Cheese"
	end
	local hasPackage = pizza:GetAttribute("HasPackage") == true
	local best, waitingBoss
	for _, o in orders do
		if o.status == "Open" and o.topping == topping then
			if o.boss and not hasPackage then
				waitingBoss = o
			elseif not best or (o.boss and hasPackage and not best.boss) or ((o.boss == best.boss) and o.id < best.id) then
				best = o
			end
		end
	end
	return best, waitingBoss
end

local function wire(folder)
	st = {
		folder = folder,
		prep = {},
		ovens = {},
		registers = {},
		customerSpots = {},
		rack = {},
		boardGuis = {},
	}
	st.door = folder:WaitForChild("CustomerDoor")
	st.shopCenter = folder:WaitForChild("ShopCenter")
	st.pallet = folder:WaitForChild("PackagePallet")
	st.palletStack = Instance.new("Model")
	st.palletStack.Name = "PackageStack"
	st.palletStack.Parent = folder

	-- dough: the machine drops balls onto the belt (see the belt loop below); grab them at the end
	st.doughStation = folder:WaitForChild("DoughStation")

	-- the restaurant's doors: stay shut, open with E, and kick down (HoodGame) - no more swinging open on touch
	local building = folder.Parent:FindFirstChild("Work at a  Pizza Place Building")
	for _, door in (building and building:GetChildren() or {}) do
		local parts = door.Name == "Door" and door:FindFirstChild("DoorParts")
		local main = parts and parts:FindFirstChild("MainPart")
		if main then
			local old = door:FindFirstChild("DoorScript")
			if old then
				old.Enabled = false
			end
			parts.PrimaryPart = main
			local closed = parts:GetPivot()
			local open = false
			local p = prompt(main, "Open", "Door", 0, 7)
			p.MaxActivationDistance = 9 -- (not the 5-stud station reach: an open door swings away, and you still have to close it)
			p.Triggered:Connect(function()
				if not main.Parent or not main.Anchored then
					return -- kicked off its hinges
				end
				open = not open
				parts:PivotTo(open and closed * CFrame.new(3, 0, 3) * CFrame.Angles(0, math.pi / 2, 0) or closed)
				p.ActionText = open and "Close" or "Open"
				local s = main:FindFirstChild(open and "DoorSound" or "DoorCloseSound")
				if s then
					s:Play()
				end
			end)
		end
	end

	-- the three prep spots on the table
	for i = 1, 3 do
		local a = folder:WaitForChild("PrepSpot" .. i)
		local spot = { anchor = a, pizza = nil }
		spot.prompt = prompt(a, "Put Dough Here", "Prep spot", 0, 9)
		st.prep[i] = spot
		spot.prompt.Triggered:Connect(function(player)
			if not canWork(player) then
				return
			end
			local c = carry[player]
			local pz = spot.pizza
			if not pz and c and c.kind == "Package" and not spot.package then
				-- set the package down here; the next pizza made on this spot gets it
				local pkg = c.model
				carry[player] = nil
				if player.Character then
					player.Character:SetAttribute("Carry", nil)
				end
				spot.package = pkg
				putDown(pkg, a.CFrame * CFrame.new(1.6, 0.65, 1.6))
				sound("Grab", a.Position)
				notify(player, "Package set down. Make the Boss pizza on this spot.")
			elseif not pz then
				if not c or c.kind ~= "Dough" then
					notify(player, "Grab dough from the dough machine first.")
					return
				end
				setCarry(player, nil)
				pz = makePizza()
				spot.pizza = pz
				if spot.package then
					spot.package:Destroy()
					spot.package = nil
					pz:SetAttribute("HasPackage", true)
				end
				putDown(pz, a.CFrame * CFrame.new(0, 0.95, 0) * UP)
				dress(pz)
				sound("Squish", a.Position)
				reward(player, 0, V("NervePerStep"))
			elseif c and c.kind == "Package" and not pz:GetAttribute("HasPackage") then
				-- tuck the package in (it doesn't show)
				setCarry(player, nil)
				pz:SetAttribute("HasPackage", true)
				sound("Grab", a.Position)
				notify(player, "Package is in. Finish it and box it for the Boss order.")
			elseif pz:GetAttribute("Stage") == "Dough" then
				pz:SetAttribute("Stage", "Base")
				putDown(pz, a.CFrame * CFrame.new(0, 0.25, 0) * UP)
				dress(pz)
				sound("Squish", a.Position)
				reward(player, 0, V("NervePerStep"))
			elseif pizzaReady(pz) then
				if c then
					notify(player, "Your hands are full.")
					return
				end
				spot.pizza = nil
				setCarry(player, "Pizza", pz)
			else
				notify(player, "Add " .. (pz:GetAttribute("Sauce") and "cheese" or "sauce") .. " first.")
				return
			end
			refreshPrep(spot)
			boardDirty = true
		end)
	end

	-- sauce, cheese and topping bins: they go on the nearest pizza that needs them
	local BINS = {
		SauceBin = { "Add Sauce", function(pz) return pz:GetAttribute("Stage") == "Base" and not pz:GetAttribute("Sauce") end, function(pz) pz:SetAttribute("Sauce", true) end, "Flatten some dough first." },
		CheeseBin = { "Add Cheese", function(pz) return pz:GetAttribute("Sauce") and not pz:GetAttribute("Cheese") end, function(pz) pz:SetAttribute("Cheese", true) end, "Sauce goes on before cheese." },
		PepperoniBin = { "Add Pepperoni", function(pz) return pz:GetAttribute("Cheese") and pz:GetAttribute("Topping") == "None" end, function(pz) pz:SetAttribute("Topping", "Pepperoni") end, "Toppings go on after the cheese." },
		SausageBin = { "Add Sausage", function(pz) return pz:GetAttribute("Cheese") and pz:GetAttribute("Topping") == "None" end, function(pz) pz:SetAttribute("Topping", "Sausage") end, "Toppings go on after the cheese." },
	}
	for name, bin in BINS do
		local a = folder:WaitForChild(name)
		prompt(a, bin[1], "", 0, 18).Triggered:Connect(function(player) -- (the bins sit at the far end of the table)
			if not canWork(player) then
				return
			end
			local spot = nearestPizza(player, bin[2])
			if not spot then
				notify(player, bin[4])
				return
			end
			if not useStock(player, ({ SauceBin = "Sauce", CheeseBin = "Cheese", PepperoniBin = "Pepperoni", SausageBin = "Sausage" })[name]) then
				return
			end
			bin[3](spot.pizza)
			dress(spot.pizza)
			refreshPrep(spot)
			sound("Squish", spot.anchor.Position)
			reward(player, 0, V("NervePerStep"))
		end)
	end

	-- ovens: in, about 8 seconds, out before it burns
	for i = 1, 8 do
		local a = folder:WaitForChild("Oven" .. i)
		local oven = { anchor = a, pizza = nil, start = 0, state = nil }
		oven.prompt = prompt(a, "Bake Pizza", "Oven", 0, 7)
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(80, 14)
		gui.StudsOffset = Vector3.new(0, 2.2, 0)
		gui.MaxDistance = 40
		gui.Parent = a
		local back = Instance.new("Frame")
		back.Size = UDim2.fromScale(1, 1)
		back.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
		back.Visible = false
		back.Parent = gui
		Instance.new("UICorner", back).CornerRadius = UDim.new(1, 0)
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(255, 170, 60)
		fill.Parent = back
		Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
		oven.bar, oven.fill = back, fill
		st.ovens[i] = oven
		oven.prompt.Triggered:Connect(function(player)
			if not canWork(player) then
				return
			end
			local c = carry[player]
			if not oven.pizza then
				if not c or c.kind ~= "Pizza" or c.model:GetAttribute("Baked") ~= "Raw" then
					notify(player, "Bring a raw pizza from the prep table.")
					return
				end
				local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
				if shared and shared.Values.Power.Value <= 0 then
					notify(player, "The power is out - the oven's dead. The manager needs to buy power.")
					return
				end
				local pz = c.model
				carry[player] = nil
				if player.Character then
					player.Character:SetAttribute("Carry", nil)
				end
				oven.pizza, oven.start, oven.state = pz, now(), "Cooking"
				putDown(pz, CFrame.new(a.Position.X, a:GetAttribute("CavityY"), -21.8) * UP)
				dress(pz)
				sound("Squish", a.Position)
				reward(player, 0, V("NervePerStep"))
			else
				if c then
					notify(player, "Your hands are full.")
					return
				end
				local pz = oven.pizza
				oven.pizza, oven.state = nil, nil
				setCarry(player, "Pizza", pz)
				if pz:GetAttribute("Baked") == "Burnt" then
					notify(player, "It's burnt. Throw it in the trash.")
				end
			end
			refreshOven(oven)
		end)
		refreshOven(oven)
	end

	-- trash
	local trash = folder:WaitForChild("TrashCan")
	prompt(trash, "Throw Away", "Trash", 0, 8).Triggered:Connect(function(player)
		local c = carry[player]
		if not c then
			return
		end
		if c.kind == "Box" then
			notify(player, "That's somebody's order. Deliver it.")
			return
		end
		setCarry(player, nil)
		sound("Grab", trash.Position)
	end)

	-- box table: box the pizza for the right order and send it to the rack
	local boxTable = folder:WaitForChild("BoxTable")
	prompt(boxTable, "Box Pizza", "Box table", 0.4, 9).Triggered:Connect(function(player)
		if not canWork(player) then
			return
		end
		local c = carry[player]
		if not c or c.kind ~= "Pizza" then
			notify(player, "Bring a baked pizza from the oven.")
			return
		end
		local baked = c.model:GetAttribute("Baked")
		if baked ~= "Baked" then
			notify(player, baked == "Burnt" and "Nobody's paying for that. Trash it." or "Bake it first.")
			return
		end
		local order, waitingBoss = matchOrder(c.model)
		if not order then
			if waitingBoss then
				notify(player, ("Order #%d is a Boss order - it needs a package from the loading dock."):format(waitingBoss.id))
			else
				notify(player, "Nobody ordered a " .. pizzaName(c.model):lower() .. ". Check the board.")
			end
			return
		end
		if not freeSlot() then
			notify(player, "The ready rack is full - deliveries first!")
			return
		end
		if c.model:GetAttribute("HasPackage") and not order.boss then
			notify(player, "You wasted a package on a normal order...")
		end
		if not useStock(player, "PizzaBoxes") then
			return
		end
		setCarry(player, nil)
		order.box = makeBox(order)
		shelve(order)
		sound("BoxFold", boxTable.Position)
		reward(player, V("PayStep"), V("NervePerStep") * 2)
		notify(player, ("Order #%d boxed and on the rack."):format(order.id))
	end)

	-- ready rack slots
	for i = 1, 6 do
		st.rack[i] = { anchor = folder:WaitForChild("RackSlot" .. i), order = nil }
	end

	-- registers: the clerk rings up what the customer asked for
	for i = 1, 2 do
		local a = folder:WaitForChild("Register" .. i)
		local reg = { anchor = a }
		reg.prompt = prompt(a, "Take Order", "Register", 0, 9)
		reg.prompt.Enabled = false
		st.registers[i] = reg
		st.customerSpots[i] = folder:WaitForChild("CustomerSpot" .. i)
		reg.prompt.Triggered:Connect(function(player)
			local c = customers[i]
			if not c or not c.ready or not canWork(player) then
				return
			end
			sound("RegisterBeep", a.Position)
			remote:FireClient(player, "Register", { spot = i, id = c.id, name = c.name, boss = c.boss, said = c.person.Head.Bubble.TextLabel.Text })
		end)
	end

	-- the loading dock, and the package bin by the prep spots (same stock: the dock feeds the bin)
	st.dockPrompt = prompt(st.pallet, "Grab Package", "Packages", 0.5, 9)
	st.shelf = folder:FindFirstChild("PackageShelf")
	st.shelfStack = Instance.new("Model")
	st.shelfStack.Name = "ShelfStack"
	st.shelfStack.Parent = folder
	local function grab(player)
		if not canWork(player) or dockStock <= 0 then
			return
		end
		if carry[player] then
			notify(player, "Your hands are full.")
			return
		end
		dockStock -= 1
		if dockStock < V("DockStock") and nextRestock <= now() then
			nextRestock = now() + V("DockRestock")
		end
		refreshDock()
		setCarry(player, "Package", makePackage())
		sound("Grab", st.pallet.Position)
		reward(player, 0, V("NervePerPackage"))
		notify(player, "Got a package. Put it on the Boss order's pizza before it's boxed.")
	end
	st.dockPrompt.Triggered:Connect(grab)
	if st.shelf then
		st.shelfPrompt = prompt(st.shelf, "Grab Package", "Package bin", 0.5, 9)
		st.shelfPrompt.Triggered:Connect(grab)
	end

	-- the order board (both sides)
	local board = folder:WaitForChild("OrderBoard")
	table.insert(st.boardGuis, makeBoardGui(board, Enum.NormalId.Left))
	table.insert(st.boardGuis, makeBoardGui(board, Enum.NormalId.Right))

	-- (jobs are picked in the viewing room before the shift and locked; the manager
	-- reassigns people from the Staff page on the office computer)

	refreshDock()
	refreshRegisters()
	refreshBoard()
end

------------------------------------------------------------------
-- Roles: a name tag over your head
------------------------------------------------------------------

local function tagRole(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local role = player:GetAttribute("PizzaRole")
	local tag = head:FindFirstChild("RoleTag")
	if not role or not pizzaMode() then
		if tag then
			tag:Destroy()
		end
		return
	end
	if not tag then
		tag = Instance.new("BillboardGui")
		tag.Name = "RoleTag"
		tag.Size = UDim2.fromOffset(90, 22)
		tag.StudsOffset = Vector3.new(0, 2.1, 0)
		tag.MaxDistance = 70
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 0.25
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Parent = tag
		Instance.new("UICorner", t).CornerRadius = UDim.new(0, 6)
		tag.Parent = head
	end
	tag.TextLabel.Text = role:upper()
	tag.TextLabel.BackgroundColor3 = ROLE_COLORS[role] or Color3.fromRGB(80, 80, 90)
end
-- shift start: the job you picked in the viewing room is yours (PizzaRole is the one source of
-- truth; after this only the manager's STAFF page changes it). Only people who didn't pick get
-- one handed out. One manager at most: anyone else still marked Manager gets a normal job.
local function assignRoles()
	local managerTaken = false
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("PizzaRole") == "Manager" and p:GetAttribute("WarTeam") ~= "Dominos" and p:GetAttribute("InMatch") then
			if managerTaken then
				p:SetAttribute("PizzaRole", nil)
			else
				managerTaken = true
			end
		end
	end
	local counts = { Chef = 0, Clerk = 0, Delivery = 0, Manager = 0 }
	for _, p in Players:GetPlayers() do
		local r = p:GetAttribute("PizzaRole")
		if counts[r] then
			counts[r] += 1
		end
	end
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("WarTeam") == "Dominos" or not p:GetAttribute("InMatch") then
			continue -- Domino's players attack the shop, they don't work in it
		end
		if not counts[p:GetAttribute("PizzaRole") or ""] then -- (Manager counts as picked: it's kept)
			-- delivery first (NPCs can't drive the pizzas out), then whatever's emptiest
			local pick = "Delivery"
			for _, r in { "Delivery", "Chef", "Clerk" } do
				if counts[r] < counts[pick] then
					pick = r
				end
			end
			counts[pick] += 1
			p:SetAttribute("PizzaRole", pick)
		end
	end
end
local function watchPlayer(player)
	player:GetAttributeChangedSignal("PizzaRole"):Connect(function()
		tagRole(player)
	end)
	player.CharacterAdded:Connect(function(character)
		dropCarry(player)
		character:WaitForChild("Head", 10)
		tagRole(player)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.Died:Connect(function()
				dropCarry(player)
			end)
		end
		-- knocked over, thrown from a cart or slammed in a crash: a box flies out of your hands
		local function knocked()
			local root = character:FindFirstChild("HumanoidRootPart")
			looseBox(player, root and root.AssemblyLinearVelocity * 0.8 or Vector3.zero)
		end
		character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
			if character:GetAttribute("Ragdolled") then
				knocked()
			end
		end)
		character:GetAttributeChangedSignal("Jolted"):Connect(knocked)
		character:GetAttributeChangedSignal("Downed"):Connect(function()
			if character:GetAttribute("Downed") then
				knocked()
				dropCarry(player)
			end
		end)
	end)
end
Players.PlayerAdded:Connect(watchPlayer)
for _, p in Players:GetPlayers() do
	watchPlayer(p)
end
Players.PlayerRemoving:Connect(function(player)
	dropCarry(player)
	sentBlip[player] = nil
end)

------------------------------------------------------------------
-- The register screen answers here
------------------------------------------------------------------

-- a rung-up order goes on the board (player = whoever rang it up; nil for the NPC clerk)
local function placeOrder(spot, c, player)
	local reg = st.registers[spot]
	local order = { id = nextOrderId, topping = c.want, boss = c.boss, special = c.special, place = c.place, position = c.position, status = "Open" }
	nextOrderId += 1
	orders[order.id] = order
	sound("RegisterBeep", reg.anchor.Position)
	-- they pay: bills into your hand (or straight into the drawer when the NPC clerk rang it up)
	local price = c.boss and V("CounterBossPrice") or V("CounterPrice")
	local screen = cashHook("RegisterScreen")
	if screen then
		screen:Fire(reg.anchor.Position, ("#%d  %s%s\nTOTAL  $%d\nPAID"):format(order.id, order.topping:upper(), order.boss and " *" or "", price))
		task.delay(6, function()
			screen:Fire(reg.anchor.Position, "WELCOME")
		end)
	end
	if player then
		reward(player, V("PayStep"), V("NervePerStep") * 2)
		local give = cashHook("GiveCash")
		if give then
			give:Invoke(player, price)
		end
		notify(player, ("Order #%d in: %s%s. They paid $%d - put it in the register."):format(order.id, order.topping, order.boss and (" - " .. order.special) or "", price))
	else
		local drawer = cashHook("RegisterCash")
		if drawer then
			drawer:Fire(reg.anchor.Position, price)
		end
	end
	if order.boss then
		textAll("Boss", ("#%d is a %s (%s). You know what goes in it - the dock has it. Deliver to %s."):format(order.id, order.special, order.topping, order.place))
	end
	customerLeaves(spot, c.runner and "Don't keep him waiting." or "Thanks!")
	boardDirty = true
end

local PICKABLE = { Chef = true, Clerk = true, Delivery = true, Manager = true }
remote.OnServerEvent:Connect(function(player, action, spot, id, topping, special)
	if action == "DialogPick" then
		onDialogPick(player, spot, id) -- (order id, option number)
		return
	end
	if action == "PickRole" then
		-- the job picker in the lobby (only there: once the shift starts, your job is locked)
		if PICKABLE[spot] and gameState:GetAttribute("Phase") == "Lobby" and player:GetAttribute("WarTeam") ~= "Dominos" then
			if spot == "Manager" then
				for _, other in Players:GetPlayers() do
					if other ~= player and other:GetAttribute("PizzaRole") == "Manager" and other:GetAttribute("WarTeam") ~= "Dominos" then
						notify(player, "Manager is taken - pick another job.")
						return
					end
				end
			end
			player:SetAttribute("PizzaRole", spot)
		end
		return
	end
	if action ~= "Ring" or not st then
		return
	end
	local c = customers[spot]
	local reg = st.registers[spot]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not c or c.id ~= id or not c.ready or not reg or not root or (root.Position - reg.anchor.Position).Magnitude > 14 then
		return
	end
	if topping ~= c.want or (special == true) ~= c.boss then
		if topping ~= c.want then
			say(c.person, "I said " .. c.want:lower() .. ".")
		elseif c.boss then
			say(c.person, "No - I said the " .. c.special .. "!")
		else
			say(c.person, "Just a regular pizza. Nothing special.")
		end
		sound("Text", reg.anchor.Position)
		task.delay(2.5, function()
			if customers[spot] == c then
				say(c.person, orderLine(c))
			end
		end)
		return
	end
	placeOrder(spot, c, player)
end)

------------------------------------------------------------------
-- Per-player: the GPS blip and the task line on your HUD
------------------------------------------------------------------

local function packageInPlay()
	for _, c in carry do
		if c.kind == "Package" or (c.kind == "Pizza" and c.model:GetAttribute("HasPackage")) then
			return true
		end
	end
	if st then
		for _, spot in st.prep do
			if spot.package or (spot.pizza and spot.pizza:GetAttribute("HasPackage")) then
				return true
			end
		end
		for _, oven in st.ovens do
			if oven.pizza and oven.pizza:GetAttribute("HasPackage") and oven.pizza:GetAttribute("Baked") ~= "Burnt" then
				return true
			end
		end
	end
	return false
end
local function openBossOrder()
	for _, o in orders do
		if o.boss and o.status == "Open" then
			return o
		end
	end
end
local function blipFor(player)
	local c = carry[player]
	if c and c.kind == "Box" and c.order then
		return "Delivery", c.order.place, c.order.position, c.order.outAt + V("FastTime")
	end
	if openBossOrder() and not packageInPlay() then
		return "Dock", "Loading dock", st.pallet.Position, 0
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and (root.Position - st.shopCenter.Position).Magnitude > 90 then
		return "Shop", "Pizza shop", st.shopCenter.Position, 0
	end
end
-- where the floor arrows (TaskArrows) lead this player next
local function nearestNamed(root, prefix)
	local best, bd
	for _, p in st.folder:GetChildren() do
		if p:IsA("BasePart") and p.Name:sub(1, #prefix) == prefix then
			local d = (p.Position - root.Position).Magnitude
			if not bd or d < bd then
				best, bd = p, d
			end
		end
	end
	return best and best.Position
end
local function guideFor(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not st or not root then
		return nil
	end
	local c = carry[player]
	if c then
		if c.kind == "Box" and c.order then
			return c.order.position
		elseif c.kind == "Package" or c.kind == "Dough" then
			return nearestNamed(root, "PrepSpot")
		end
		local baked = c.model and c.model:GetAttribute("Baked")
		if baked == "Raw" then
			return nearestNamed(root, "Oven")
		end
		return baked == "Burnt" and nearestNamed(root, "TrashCan") or nearestNamed(root, "BoxTable")
	end
	if openBossOrder() and not packageInPlay() then
		return (st.shelf and dockStock > 0) and st.shelf.Position or st.pallet.Position
	end
	local role = player:GetAttribute("PizzaRole")
	if role == "Manager" then
		local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
		local low = shared and shared.Values.Power.Value < 20
		for _, key in { "Dough", "Sauce", "Cheese", "PizzaBoxes" } do
			local s = shared and shared.Stock:FindFirstChild(key)
			low = low or (s ~= nil and s.Value < 3)
		end
		return low and nearestNamed(root, "ManagerComputer") or nil
	elseif role == "Clerk" then
		for spot, cu in customers do
			if cu.ready and st.registers[spot] then
				return st.registers[spot].anchor.Position
			end
		end
	elseif role == "Delivery" then
		for _, o in orders do
			if o.status == "Ready" then
				return nearestNamed(root, "ReadyRack") or nearestNamed(root, "RackSlot")
			end
		end
	else
		for _, o in orders do
			if o.status == "Open" then
				return st.doughStation.Position
			end
		end
	end
	return nil
end
local function taskFor(player)
	local c = carry[player]
	if c then
		if c.kind == "Box" then
			return ("Deliver #%d to %s"):format(c.order.id, c.order.place)
		elseif c.kind == "Package" then
			return "Set it on a prep spot (or on a raw pizza) for the Boss order"
		elseif c.kind == "Dough" then
			return "Put the dough on a prep spot"
		else
			local baked = c.model:GetAttribute("Baked")
			return baked == "Raw" and "Bake it in an oven" or (baked == "Burnt" and "Burnt! Throw it in the trash" or "Box it at the box table")
		end
	end
	local role = player:GetAttribute("PizzaRole")
	local open, ready = {}, {}
	for _, o in orders do
		if o.status == "Open" then
			table.insert(open, o.topping .. (o.boss and " ★" or ""))
		elseif o.status == "Ready" then
			table.insert(ready, "#" .. o.id)
		end
	end
	local waiting = false
	for _, cu in customers do
		if cu.ready then
			waiting = true
		end
	end
	if role == "Manager" then
		local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
		if shared then
			if shared.Values.Power.Value < 20 then
				return "Power's low - buy power on the office computer"
			end
			for _, key in { "Dough", "Sauce", "Cheese", "PizzaBoxes" } do
				local s = shared.Stock:FindFirstChild(key)
				if s and s.Value < 3 then
					return "Low on " .. key .. " - restock on the office computer"
				end
			end
		end
		return "Keep the shop stocked (office computer)"
	elseif role == "Clerk" then
		return waiting and "A customer is waiting at the register" or "Wait for customers at the register"
	elseif role == "Delivery" then
		if #ready > 0 then
			return "Pick up " .. table.concat(ready, ", ") .. " from the ready rack"
		end
		if openBossOrder() and not packageInPlay() then
			return "Grab a package from the loading dock for the Boss order"
		end
		return "Wait for pizzas on the ready rack"
	else
		if #open > 0 then
			return "Make: " .. table.concat(open, ", ")
		end
		return waiting and "Nothing to cook - a customer is at the register" or "Waiting on orders"
	end
end

------------------------------------------------------------------
-- The shift
------------------------------------------------------------------

-- dough balls riding the belt from the machine to the end, where they wait to be grabbed
local belt = {} -- front of the line first: { model, x }
local BELT_START, BELT_END, BELT_Z, BELT_Y = 659, 648.6, -56.7, 6.47
local nextDough = 0
local function spawnBeltDough()
	local ball = makeDough()
	local entry = { model = ball, x = BELT_START }
	ball:PivotTo(CFrame.new(BELT_START, BELT_Y, BELT_Z))
	ball.Parent = live
	table.insert(belt, entry)
	prompt(ball.PrimaryPart, "Grab Dough", "Dough belt", 0, 9).Triggered:Connect(function(player)
		if not canWork(player) or not table.find(belt, entry) then
			return
		end
		if carry[player] then
			notify(player, "Your hands are full.")
			return
		end
		if not useStock(player, "Dough") then
			return
		end
		table.remove(belt, table.find(belt, entry))
		ball.PrimaryPart:FindFirstChildOfClass("ProximityPrompt"):Destroy()
		setCarry(player, "Dough", ball)
		sound("Squish", ball.PrimaryPart.Position)
	end)
end
RunService.Heartbeat:Connect(function(dt)
	if not running or not st then
		return
	end
	-- the machine feeds a ball every few seconds while there's room
	if #belt < 4 and now() >= nextDough and (#belt == 0 or belt[#belt].x < BELT_START - 2.2) then
		nextDough = now() + 3
		spawnBeltDough()
	end
	-- each ball rolls to the end, or up behind the one in front
	for i, entry in belt do
		local stop = i == 1 and BELT_END or belt[i - 1].x + 2.1
		if entry.x > stop then
			entry.x = math.max(stop, entry.x - 3 * dt)
			if entry.model.PrimaryPart then
				entry.model:PivotTo(CFrame.new(entry.x, BELT_Y, BELT_Z) * CFrame.Angles(0, 0, entry.x * 1.2))
			end
		end
	end
end)

------------------------------------------------------------------
-- NPC workers: any job no player took (chef, clerk, manager) gets a slow NPC who does
-- the real work. Knock them over / beat them up / kill them like the Domino's crew
-- (ShopNPCs handles the hits). Dead ones stay down; a player can take the job.
------------------------------------------------------------------

local Catalog = require(ReplicatedStorage:WaitForChild("ShopCatalog"))
local WORKER_SPEED = 7 -- they take their time
local workers = {} -- [role] = { role, model, humanoid, root, holding }
local WORKER_HOME = { Chef = Vector3.new(640, 4, -45), Clerk = Vector3.new(613, 4, -36), Manager = Vector3.new(686, 4, -54), Delivery = Vector3.new(621, 4, -30) }
local WORKER_SHIRT = { Chef = Color3.fromRGB(240, 240, 240), Clerk = Color3.fromRGB(200, 40, 40), Manager = Color3.fromRGB(40, 40, 46), Delivery = Color3.fromRGB(60, 150, 70) }

local function roleTaken(role)
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("PizzaRole") == role then
			return true
		end
	end
	return false
end

local function makeWorker(role)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = ({ Color3.fromRGB(150, 105, 75), Color3.fromRGB(200, 160, 120), Color3.fromRGB(100, 70, 50) })[math.random(3)]
	desc.LeftArmColor, desc.RightArmColor = desc.HeadColor, desc.HeadColor
	desc.TorsoColor = WORKER_SHIRT[role]
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(30, 32, 40), Color3.fromRGB(30, 32, 40)
	local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		return nil
	end
	model.Name = "Worker " .. role
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayName = role .. " (NPC)"
	humanoid.BreakJointsOnDeath = false
	humanoid.WalkSpeed = WORKER_SPEED
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	pcall(model.ScaleTo, model, hoodDials:GetAttribute("PlayerScale") or 0.88)
	model:PivotTo(CFrame.new(WORKER_HOME[role] + Vector3.new(0, 3, 0)))
	model:SetAttribute("Worker", role)
	CollectionService:AddTag(model, "ShopNPC") -- kicks, shots, carts, the purple splat
	model.Parent = live
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			pcall(p.SetNetworkOwner, p, nil)
		end
	end
	-- the standard walk, so they don't slide around
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local walkAnim = Instance.new("Animation")
	walkAnim.AnimationId = "rbxassetid://913402848"
	local okTrack, track = pcall(animator.LoadAnimation, animator, walkAnim)
	if okTrack then
		track.Looped = true
		humanoid.Running:Connect(function(speed)
			if speed > 0.5 then
				if not track.IsPlaying then
					track:Play(0.2)
				end
				track:AdjustSpeed(speed / 14)
			else
				track:Stop(0.2)
			end
		end)
	end
	return { role = role, model = model, humanoid = humanoid, root = model.HumanoidRootPart }
end

local function alive(w)
	return running and workers[w.role] == w and w.model.Parent ~= nil and w.humanoid.Health > 0
end
-- wait out a knock-down; false if they're done for
local function settle(w)
	while alive(w) and w.model:GetAttribute("Ragdolled") do
		task.wait(0.5)
	end
	return alive(w)
end
local function walkTo(w, pos)
	for _ = 1, 3 do
		if not settle(w) then
			return false
		end
		local t0 = os.clock()
		while alive(w) and not w.model:GetAttribute("Ragdolled") do
			local flat = Vector3.new(pos.X - w.root.Position.X, 0, pos.Z - w.root.Position.Z)
			if flat.Magnitude < 2.2 then
				return true
			end
			if os.clock() - t0 > 12 then
				break
			end
			w.humanoid:MoveTo(pos)
			task.wait(0.3)
		end
	end
	return alive(w)
end
-- stand at a station doing the thing, slowly
local function work(w, seconds)
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if not settle(w) then
			return false
		end
		task.wait(0.25)
	end
	return alive(w)
end
local function face(w, target)
	if alive(w) and not w.model:GetAttribute("Ragdolled") then
		local p = w.root.Position
		w.root.CFrame = CFrame.lookAt(p, Vector3.new(target.X, p.Y, target.Z))
	end
end
local function hold(w, model)
	setAnchored(model, true)
	local at = w.root.CFrame * CFrame.new(0, -0.1, -1.6)
	if model:GetAttribute("Flat") then
		at *= UP
	end
	model:PivotTo(at)
	local main = model.PrimaryPart
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Massless, p.CanCollide = true, false
			if p ~= main then
				local wc = Instance.new("WeldConstraint")
				wc.Part0, wc.Part1 = main, p
				wc.Parent = p
			end
		end
	end
	local wc = Instance.new("WeldConstraint")
	wc.Part0, wc.Part1 = w.root, main
	wc.Parent = main
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	model.Parent = live
	w.holding = model
end
local function letGo(w)
	if w.holding and w.holding.Parent then
		w.holding:Destroy()
	end
	w.holding = nil
end
local function stockOk(key)
	local events = ServerStorage:FindFirstChild("PizzeriaEvents")
	local fn = events and events:FindFirstChild("UseStock")
	return not fn or fn:Invoke(key, 1) == true
end

-- CHEF: belt -> prep spot -> dough, sauce, cheese, topping -> oven -> box table
local function pizzasInProgress()
	local n = 0
	for _, s in st.prep do
		if s.pizza then
			n += 1
		end
	end
	for _, o in st.ovens do
		if o.pizza and o.pizza:GetAttribute("Baked") ~= "Burnt" then
			n += 1
		end
	end
	for _, c in carry do
		if c.kind == "Pizza" then
			n += 1
		end
	end
	return n
end
local function orderToCook()
	local open = {}
	for _, o in orders do
		if o.status == "Open" then
			table.insert(open, o)
		end
	end
	table.sort(open, function(a, b)
		return a.id < b.id
	end)
	local busy = pizzasInProgress()
	for i = busy + 1, #open do
		local o = open[i]
		if not o.boss then
			return o, nil
		end
		-- Boss orders only if somebody's put a package on a prep spot
		for _, s in st.prep do
			if s.package and not s.pizza then
				return o, s
			end
		end
	end
end
local function chefBrain(w)
	while alive(w) do
		local order, spot = orderToCook()
		if order and not spot then
			for _, s in st.prep do
				if not s.pizza and not s.package then
					spot = s
					break
				end
			end
		end
		local oven
		for _, o in st.ovens do
			if not o.pizza and o.anchor:GetAttribute("CavityY") < 7 then
				oven = o
				break
			end
		end
		if not (order and spot and oven) then
			walkTo(w, WORKER_HOME.Chef)
			work(w, 2)
			continue
		end
		-- dough off the end of the belt
		if not walkTo(w, Vector3.new(645, 4, -56.7)) then
			break
		end
		face(w, Vector3.new(BELT_END, 6, BELT_Z))
		local t0 = os.clock()
		while alive(w) and not (belt[1] and belt[1].x <= BELT_END + 0.2) and os.clock() - t0 < 12 do
			task.wait(0.5)
		end
		if not belt[1] or not stockOk("Dough") then
			work(w, 3)
			continue
		end
		local entry = table.remove(belt, 1)
		local p = entry.model.PrimaryPart and entry.model.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
		if p then
			p:Destroy()
		end
		hold(w, entry.model)
		work(w, 1)
		-- build it on the prep spot
		if not walkTo(w, Vector3.new(645, 4, spot.anchor.Position.Z)) then
			letGo(w)
			break
		end
		face(w, spot.anchor.Position)
		work(w, 1.2)
		letGo(w)
		if spot.pizza or not alive(w) then
			continue
		end
		local pz = makePizza()
		spot.pizza = pz
		if spot.package then
			spot.package:Destroy()
			spot.package = nil
			pz:SetAttribute("HasPackage", true)
		end
		putDown(pz, spot.anchor.CFrame * CFrame.new(0, 0.95, 0) * UP)
		dress(pz)
		refreshPrep(spot)
		sound("Squish", spot.anchor.Position)
		local steps = {
			function()
				pz:SetAttribute("Stage", "Base")
				putDown(pz, spot.anchor.CFrame * CFrame.new(0, 0.25, 0) * UP)
			end,
			function()
				if stockOk("Sauce") then
					pz:SetAttribute("Sauce", true)
				end
			end,
			function()
				if stockOk("Cheese") then
					pz:SetAttribute("Cheese", true)
				end
			end,
			function()
				if order.topping ~= "Cheese" and stockOk(order.topping) then
					pz:SetAttribute("Topping", order.topping)
				end
			end,
		}
		for _, step in steps do
			if not work(w, 2) or spot.pizza ~= pz then
				break
			end
			step()
			dress(pz)
			refreshPrep(spot)
			sound("Squish", spot.anchor.Position)
		end
		if not alive(w) or spot.pizza ~= pz or not pizzaReady(pz) then
			continue -- out of something, or someone took it: leave it for a player
		end
		work(w, 1)
		spot.pizza = nil
		refreshPrep(spot)
		hold(w, pz)
		-- into the oven, and wait for the ding
		if not walkTo(w, Vector3.new(oven.anchor.Position.X, 4, -29.5)) then
			letGo(w)
			break
		end
		face(w, oven.anchor.Position)
		work(w, 1.2)
		if oven.pizza or not alive(w) then
			letGo(w)
			continue
		end
		w.holding = nil
		oven.pizza, oven.start, oven.state = pz, now(), "Cooking"
		putDown(pz, CFrame.new(oven.anchor.Position.X, oven.anchor:GetAttribute("CavityY"), -21.8) * UP)
		dress(pz)
		refreshOven(oven)
		while alive(w) and oven.pizza == pz and oven.state == "Cooking" do
			task.wait(0.5)
		end
		if not alive(w) or oven.pizza ~= pz then
			continue
		end
		work(w, 1.5)
		if oven.pizza ~= pz then
			continue
		end
		oven.pizza, oven.state = nil, nil
		refreshOven(oven)
		hold(w, pz)
		-- box it (or bin it if it burnt / nobody wants it)
		local target = matchOrder(pz)
		if pz:GetAttribute("Baked") ~= "Baked" or not target or not freeSlot() then
			walkTo(w, Vector3.new(630, 4, -55))
			work(w, 1)
			letGo(w)
			continue
		end
		if not walkTo(w, Vector3.new(631.5, 4, -39)) then
			letGo(w)
			break
		end
		face(w, Vector3.new(627.6, 6, -39))
		work(w, 2)
		target = matchOrder(pz)
		letGo(w)
		if target and freeSlot() and stockOk("PizzaBoxes") then
			target.box = makeBox(target)
			shelve(target)
			sound("BoxFold", Vector3.new(627.6, 6, -39))
		end
	end
	letGo(w)
end

-- CLERK: rings up whoever's waiting
local function clerkBrain(w)
	while alive(w) do
		local spot
		for i, c in customers do
			if c.ready then
				spot = i
				break
			end
		end
		if spot then
			local reg = st.registers[spot]
			if walkTo(w, Vector3.new(613, 4, reg.anchor.Position.Z)) then
				face(w, reg.anchor.Position)
				local c = customers[spot]
				if c and work(w, 4) and customers[spot] == c and c.ready then
					placeOrder(spot, c, nil)
				end
			end
		else
			work(w, 1)
		end
	end
end

-- MANAGER: keeps the store stocked from the office computer
local function buy(itemId)
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	local item = Catalog.FindItem(itemId)
	if not shared or not item or shared.Values.Funds.Value < item.Price then
		return false
	end
	if item.Kind == "Utility" and shared.Values[item.Key].Value >= 100 then
		return false
	end
	shared.Values.Funds.Value -= item.Price
	local order = ServerStorage:FindFirstChild("PizzeriaEvents") and ServerStorage.PizzeriaEvents:FindFirstChild("OrderSupplies")
	if order and item.Id ~= "Nitro" then
		order:Fire(item.Key, item.Amount, item.Kind, item.Name) -- a crate drops out back; the mover brings it in
	elseif item.Kind == "Utility" then
		shared.Values[item.Key].Value = math.min(100, shared.Values[item.Key].Value + item.Amount)
	else
		shared.Stock[item.Key].Value += item.Amount
	end
	return true
end

-- what the NPC manager decided, on the office computer's screen (and ReplicatedStorage > ManagerLog)
local managerLines = {}
local logValue = ReplicatedStorage:FindFirstChild("ManagerLog") or Instance.new("StringValue")
logValue.Name = "ManagerLog"
logValue.Parent = ReplicatedStorage
local function managerLog(text)
	local clock = gameState:GetAttribute("TimeLeft") or 0
	table.insert(managerLines, ("[%d:%02d] %s"):format(clock // 60, clock % 60, text))
	while #managerLines > 7 do
		table.remove(managerLines, 1)
	end
	logValue.Value = table.concat(managerLines, "\n")
	local computer = st and st.folder and st.folder:FindFirstChild("ManagerComputer")
	if computer and computer:IsA("BasePart") then
		local gui = computer:FindFirstChild("ManagerLogGui")
		if not gui then
			gui = Instance.new("SurfaceGui")
			gui.Name = "ManagerLogGui"
			gui.Face = Enum.NormalId.Back
			gui.PixelsPerStud = 120
			gui.LightInfluence = 0
			local label = Instance.new("TextLabel")
			label.Name = "Log"
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundColor3 = Color3.fromRGB(10, 20, 14)
			label.Font = Enum.Font.Code
			label.TextScaled = true
			label.TextWrapped = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextColor3 = Color3.fromRGB(120, 255, 150)
			label.Parent = gui
			gui.Parent = computer
		end
		gui.Log.Text = "MANAGER LOG\n" .. logValue.Value
	end
end

-- The NPC manager rolls a skill each shift: 0 = terrible, 1 = great. A good one tops up
-- power and water early, buys only what's running low and approves the staff's store
-- orders fast. A bad one waits until things are nearly out, forgets items, wastes money on
-- stuff nobody needs and sits on orders. Everything it decides goes on the computer log.
local STOCK_KEYS = { "Dough", "Sauce", "Cheese", "Pepperoni", "Sausage", "PizzaBoxes" }
local WASTE = { "Nitro", "DefenseSystem", "Ammo", "PizzaBoxes", "Sausage" }
local function managerBrain(w)
	local skill = math.random()
	w.skill = skill
	gameState:SetAttribute("NPCManagerSkill", skill)
	local grade = skill > 0.75 and "great" or skill > 0.5 and "decent" or skill > 0.25 and "sloppy" or "terrible"
	table.clear(managerLines)
	managerLog(("New manager on shift. Skill %d%% (%s)."):format(math.floor(skill * 100), grade))
	local function lerp(bad, good)
		return bad + (good - bad) * skill
	end
	while alive(w) do
		local computer = st.folder:FindFirstChild("ManagerComputer")
		if computer and walkTo(w, Vector3.new(689, 4, -52)) then
			face(w, computer.Position)
			work(w, lerp(6, 2))
			local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
			if shared and alive(w) then
				-- power and water: on time (a good one tops up at half) or late (a bad one waits for ~10%)
				local topUpAt = lerp(10, 50)
				for _, key in { "Power", "Water" } do
					local level = shared.Values[key].Value
					if level < topUpAt then
						if buy(key) then
							managerLog(("%s at %d%%: ordered a refill%s."):format(key, math.floor(level), level < 15 and " (late!)" or ""))
							sound("RegisterBeep", computer.Position)
							work(w, 1.5)
						else
							managerLog(("%s at %d%%: can't afford a refill."):format(key, math.floor(level)))
						end
					elseif level < 50 and math.random() < 0.3 then
						managerLog(("%s at %d%%. It'll do for now."):format(key, math.floor(level)))
					end
				end
				-- supplies: what's actually running low (a bad one forgets some)
				local lowAt = lerp(2, 8)
				for _, key in STOCK_KEYS do
					if shared.Stock[key].Value < lowAt then
						if math.random() < (1 - skill) * 0.5 then
							managerLog(("Forgot to order %s (%d left)."):format(key, shared.Stock[key].Value))
						elseif buy(key) then
							managerLog(("Ordered %s (%d left)."):format(key, shared.Stock[key].Value))
							sound("RegisterBeep", computer.Position)
							work(w, 1.5)
						end
					end
				end
				-- and the waste
				if math.random() < (1 - skill) * 0.6 then
					local id = WASTE[math.random(#WASTE)]
					if buy(id) then
						local item = Catalog.FindItem(id)
						managerLog(("Bought %s ($%d). Nobody asked for it."):format(item and item.Name or id, item and item.Price or 0))
						work(w, 1)
					end
				end
			end
		end
		walkTo(w, WORKER_HOME.Manager)
		work(w, lerp(22, 6)) -- a bad manager checks the computer a lot less often
	end
	if gameState:GetAttribute("NPCManagerSkill") == skill then
		gameState:SetAttribute("NPCManagerSkill", nil)
		managerLog("The manager is gone.")
	end
end
local managerLogHook = ServerStorage:FindFirstChild("ManagerLogLine") or Instance.new("BindableEvent")
managerLogHook.Name = "ManagerLogLine" -- PizzeriaEconomy logs the order approvals through here
managerLogHook.Parent = ServerStorage
managerLogHook.Event:Connect(managerLog)

-- DELIVERY (NPC): only when the whole match is Domino's. He can't drive the pizzas out, so he
-- works the floor: boxes at the ready rack, a walk to the front door and back, over and over.
local function deliveryBrain(w)
	local rounds = { Vector3.new(621, 4, -34), Vector3.new(600, 4, -32), Vector3.new(560, 4, -34), Vector3.new(600, 4, -38) }
	local i = 1
	while alive(w) do
		if walkTo(w, rounds[i]) then
			work(w, i == 1 and 4 or 1.5)
		end
		i = i % #rounds + 1
	end
end

local BRAINS = { Chef = chefBrain, Clerk = clerkBrain, Manager = managerBrain, Delivery = deliveryBrain }
-- how many NPCs: 1-4 players in the match, every empty job gets one; more than that,
-- just one NPC on the pizzas (the chef)
local function spawnWorkers()
	local n = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InMatch") then
			n += 1
		end
	end
	local soloMax = ReplicatedStorage:FindFirstChild("WarDials") and ReplicatedStorage.WarDials:GetAttribute("NPCFillMaxPlayers") or 4
	-- everyone picked Domino's: the pizzeria gets a full NPC staff to terrorize (chef, clerk,
	-- delivery, manager); otherwise the usual fill (and no NPC delivery - players drive)
	local staffPlayers = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InMatch") and p:GetAttribute("WarTeam") ~= "Dominos" then
			staffPlayers += 1
		end
	end
	local allDominos = n > 0 and staffPlayers == 0
	for role, brain in BRAINS do
		if role == "Delivery" and not allDominos then
			continue
		end
		if not allDominos and n > soloMax and role ~= "Chef" then
			continue
		end
		if not roleTaken(role) and not workers[role] then
			local w = makeWorker(role)
			if w then
				workers[role] = w
				task.spawn(brain, w)
			end
		end
	end
end
-- a player took the job: the NPC clocks out
local function checkWorkers()
	for role, w in workers do
		if roleTaken(role) then
			workers[role] = nil
			letGo(w)
			if w.model.Parent then
				w.model:Destroy()
			end
		end
	end
end
local function clearWorkers()
	for _, w in workers do
		letGo(w)
		if w.model.Parent then
			w.model:Destroy()
		end
	end
	table.clear(workers)
end

local function resetShop()
	clearWorkers()
	table.clear(belt)
	for player in carry do
		if player.Character then
			player.Character:SetAttribute("Carry", nil)
		end
	end
	table.clear(carry)
	table.clear(orders)
	table.clear(customers)
	live:ClearAllChildren()
	nextOrderId = 1
	dockStock = V("DockStock")
	nextRestock = math.huge
	if st then
		for _, spot in st.prep do
			spot.pizza, spot.package = nil, nil
			refreshPrep(spot)
		end
		for _, oven in st.ovens do
			oven.pizza, oven.state = nil, nil
			refreshOven(oven)
		end
		for _, slot in st.rack do
			slot.order = nil
		end
		refreshDock()
		refreshRegisters()
	end
	for _, p in Players:GetPlayers() do
		if sentBlip[p] then
			phoneRemote:FireClient(p, "JobClear")
		end
		sentBlip[p] = nil
		p:SetAttribute("PizzaTask", nil)
		p:SetAttribute("GuideTarget", nil)
	end
	boardDirty = true
end

local function startShift()
	if not pizzaMode() then
		return
	end
	running = true
	resetShop()
	assignRoles()
	for _, p in Players:GetPlayers() do
		tagRole(p)
	end
	task.spawn(spawnWorkers) -- NPCs take the jobs nobody picked
	nextCustomer = now() + 5
	nextBoss = now() + V("FirstBossOrder")
	textAll("Boss", "Shop's open. Clerk takes orders, chef makes them, delivery runs them. The manager can move people between jobs on the office computer's STAFF page.")
end
local function stopShift()
	running = false
	resetShop()
	nextCustomer, nextBoss = math.huge, math.huge
	for _, p in Players:GetPlayers() do
		tagRole(p)
	end
end
gameState:GetAttributeChangedSignal("ShiftOn"):Connect(function()
	if onShift() then
		startShift()
	else
		stopShift()
	end
end)

-- every round builds a fresh map: hook up its stations
local function watchMap(child)
	if child.Name ~= "Store" then
		return
	end
	local folder = child:WaitForChild("PizzaJob", 10)
	if folder and child.Parent == workspace then
		wire(folder)
		resetShop()
		if onShift() and not running then
			startShift()
		end
	end
end
workspace.ChildAdded:Connect(watchMap)
if workspace:FindFirstChild("Store") then
	task.spawn(watchMap, workspace.Store)
end

local clock, playerClock = 0, 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	if clock < 0.1 then
		return
	end
	clock = 0
	if not st or not st.folder.Parent or not running or not onShift() then
		return
	end
	local t = now()
	-- customers: Boss runners on their own schedule, everyone else every so often
	if t >= nextBoss then
		if spawnCustomer(true) then
			nextBoss = t + math.random(V("BossOrderGapMin"), V("BossOrderGapMax"))
		else
			nextBoss = t + 5
		end
	elseif t >= nextCustomer then
		spawnCustomer(false)
		nextCustomer = t + math.random(V("CustomerGapMin"), V("CustomerGapMax"))
	end
	for spot, c in customers do
		if c.ready and t - c.since > V("CustomerPatience") then
			customerLeaves(spot, "Forget it. I'm going to the other place.")
		end
	end
	-- ovens
	for _, oven in st.ovens do
		if oven.pizza then
			local age = t - oven.start
			if oven.state == "Cooking" and age >= V("BakeTime") then
				oven.state = "Done"
				oven.pizza:SetAttribute("Baked", "Baked")
				dress(oven.pizza)
				sound("OvenDing", oven.anchor.Position)
				refreshOven(oven)
			elseif oven.state == "Done" and age >= V("BakeTime") + V("BurnTime") then
				oven.state = "Burnt"
				oven.pizza:SetAttribute("Baked", "Burnt")
				dress(oven.pizza)
				local smoke = Instance.new("Smoke")
				smoke.Color = Color3.fromRGB(40, 40, 40)
				smoke.Size = 1
				smoke.RiseVelocity = 3
				smoke.Parent = oven.pizza.PrimaryPart
				refreshOven(oven)
			end
			local f
			if oven.state == "Cooking" then
				f = age / V("BakeTime")
				oven.fill.BackgroundColor3 = Color3.fromRGB(255, 170, 60)
			elseif oven.state == "Done" then
				f = 1 - (age - V("BakeTime")) / V("BurnTime")
				oven.fill.BackgroundColor3 = Color3.fromRGB(90, 230, 110):Lerp(Color3.fromRGB(240, 60, 50), 1 - f)
			else
				f = 1
				oven.fill.BackgroundColor3 = Color3.fromRGB(60, 50, 45)
			end
			oven.fill.Size = UDim2.fromScale(math.clamp(f, 0, 1), 1)
		end
	end
	-- the dock restocks a package at a time
	if dockStock < V("DockStock") and t >= nextRestock then
		dockStock += 1
		nextRestock = dockStock < V("DockStock") and t + V("DockRestock") or math.huge
		refreshDock()
	end
	if boardDirty then
		refreshBoard()
	end
	-- per player, twice a second: GPS blip and task line
	playerClock += 1
	if playerClock % 5 ~= 0 then
		return
	end
	checkWorkers()
	for _, p in Players:GetPlayers() do
		local kind, place, position, expires = blipFor(p)
		local key = kind and (kind .. "|" .. place) or nil
		if key ~= sentBlip[p] then
			sentBlip[p] = key
			if kind then
				phoneRemote:FireClient(p, "Job", kind, place, position, expires)
			else
				phoneRemote:FireClient(p, "JobClear")
			end
		end
		p:SetAttribute("PizzaTask", taskFor(p))
		p:SetAttribute("GuideTarget", guideFor(p))
	end
end)

-- G / DROP (CarryServer asks here): set what you're holding on the floor; anyone can pick it back up
local dropHook = ServerStorage:FindFirstChild("PizzaDrop") or Instance.new("BindableFunction")
dropHook.Name = "PizzaDrop"
dropHook.Parent = ServerStorage
-- the chef's table is a work surface: a grid of spots (so nothing ends up inside anything else)
local TABLE_CENTER = Vector3.new(658, 6.08, -44)
local TABLE_SLOTS = {}
for _, x in { 655, 658, 661 } do
	for _, z in { -51, -48, -45, -42, -39 } do
		table.insert(TABLE_SLOTS, Vector3.new(x, 6.08, z))
	end
end
local slotHeld = {} -- [slot index] = model
local function freeTableSlot(from)
	local best, bd
	for i, pos in TABLE_SLOTS do
		local m = slotHeld[i]
		if m and (not m.Parent or m:GetAttribute("OnSlot") ~= i) then
			slotHeld[i] = nil -- picked up, binned or cleaned away
		end
		if not slotHeld[i] then
			local d = (pos - from).Magnitude
			if not bd or d < bd then
				best, bd = i, d
			end
		end
	end
	return best
end

-- set down what you're holding: on the chef's table if you're at it (in a free spot), else on the floor in front of you
local function setDown(player)
	local c = carry[player]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not c or not c.model or not c.model.Parent or not root then
		return false
	end
	local model, kind, order = c.model, c.kind, c.order
	local atTable = (Vector3.new(root.Position.X, TABLE_CENTER.Y, root.Position.Z) - TABLE_CENTER).Magnitude < 10
	local slot = atTable and freeTableSlot(root.Position)
	if atTable and not slot then
		notify(player, "The table's full.")
		return true
	end
	carry[player] = nil
	player.Character:SetAttribute("Carry", nil)
	local cf
	if slot then
		cf = CFrame.new(TABLE_SLOTS[slot] + Vector3.new(0, 0.55, 0))
		slotHeld[slot] = model
		model:SetAttribute("OnSlot", slot)
	else
		local ahead = root.CFrame * CFrame.new(0, 0, -3)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { player.Character, model }
		local hit = workspace:Raycast(ahead.Position + Vector3.new(0, 2, 0), Vector3.new(0, -20, 0), params)
		cf = CFrame.new(ahead.Position.X, (hit and hit.Position.Y or root.Position.Y - 3) + 0.5, ahead.Position.Z)
		model:SetAttribute("OnSlot", nil)
	end
	if model:GetAttribute("Flat") then
		cf *= UP
	end
	putDown(model, cf)
	local p = prompt(model.PrimaryPart, "Pick Up", kind == "Box" and order and ("#" .. order.id) or kind, 0.6, 8)
	p.Name = "DroppedPrompt"
	p.Triggered:Connect(function(who)
		if not model.Parent or not canWork(who) then
			return
		end
		if handsFull(who) then
			notify(who, "Your hands are full.")
			return
		end
		p:Destroy()
		model:SetAttribute("OnSlot", nil)
		if order then
			order.carrier = who
		end
		setCarry(who, kind, model, order)
	end)
	boardDirty = true
	return true
end
dropHook.OnInvoke = setDown

-- or hold E at the table to put it down there
task.spawn(function()
	while true do
		if st and st.folder.Parent and not st.folder:FindFirstChild("ChefTableSurface") then
			local surface = Instance.new("Part")
			surface.Name = "ChefTableSurface"
			surface.Anchored, surface.CanCollide, surface.CanQuery, surface.CanTouch = true, false, false, false
			surface.Transparency = 1
			surface.Size = Vector3.new(9, 0.2, 15)
			surface.Position = TABLE_CENTER + Vector3.new(0, 0.2, 0)
			surface.Parent = st.folder
			table.clear(slotHeld)
			local p = prompt(surface, "Put Down Here", "Chef's table", 0.4, 8)
			p.MaxActivationDistance = 10 -- (a long table: reach it from either end)
			p.Triggered:Connect(function(who)
				if carry[who] then
					setDown(who)
				end
			end)
			-- only offer it while you're holding something
			task.spawn(function()
				while surface.Parent do
					p.Enabled = next(carry) ~= nil
					task.wait(0.3)
				end
			end)
		end
		task.wait(1)
	end
end)

------------------------------------------------------------------
-- STAFF (the manager's office computer, Staff page): who's on which job, reassigning
-- people (not to or from Manager, not yourself), and hiring an NPC for an empty job
-- (MoneyDials > NPCHirePrice, paid from the store; one NPC per job, none if a player has it)
------------------------------------------------------------------

local moneyDials = ReplicatedStorage:WaitForChild("MoneyDials", 10)
if moneyDials and moneyDials:GetAttribute("NPCHirePrice") == nil then
	moneyDials:SetAttribute("NPCHirePrice", 100)
end
local ASSIGNABLE = { Chef = true, Clerk = true, Delivery = true }
local staffRemote = ReplicatedStorage:FindFirstChild("StaffAction") or Instance.new("RemoteFunction")
staffRemote.Name = "StaffAction"
staffRemote.Parent = ReplicatedStorage

local function staffList()
	local people = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("WarTeam") == "Dominos" or not p:GetAttribute("InMatch") then
			continue -- only your own staff
		end
		table.insert(people, { id = p.UserId, name = p.DisplayName, role = p:GetAttribute("PizzaRole") or "None", manager = p:GetAttribute("IsManager") == true })
	end
	local jobs = {}
	for role in BRAINS do
		if role ~= "Manager" then
			local w = workers[role]
			jobs[role] = { player = roleTaken(role), npc = w ~= nil and alive(w) }
		end
	end
	return { people = people, jobs = jobs, price = moneyDials and moneyDials:GetAttribute("NPCHirePrice") or 100 }
end

staffRemote.OnServerInvoke = function(player, action, a, b)
	if not player:GetAttribute("IsManager") then
		return false, "Only the manager can use the Staff page."
	end
	if action == "List" then
		return true, staffList()
	elseif action == "Assign" then
		local target = typeof(a) == "number" and Players:GetPlayerByUserId(a)
		if not target then
			return false, "They're not here."
		elseif target == player then
			return false, "You can't change your own job."
		elseif target:GetAttribute("WarTeam") == "Dominos" then
			return false, "They work for Domino's."
		elseif not ASSIGNABLE[b] then
			return false, "That's not a job you can give out."
		elseif target:GetAttribute("PizzaRole") == "Manager" then
			return false, "You can't move another manager."
		end
		target:SetAttribute("PizzaRole", b)
		checkWorkers() -- an NPC on that job clocks out
		notify(target, ("The manager moved you to %s."):format(b:upper()))
		return true, ("%s is on %s now."):format(target.DisplayName, b:lower()), staffList()
	elseif action == "Hire" then
		local role = a
		if not BRAINS[role] or role == "Manager" then
			return false, "No one to hire for that."
		elseif not running then
			return false, "The shift hasn't started."
		elseif roleTaken(role) then
			return false, "A player already has that job."
		elseif workers[role] and alive(workers[role]) then
			return false, "There's already someone on that job."
		end
		local price = moneyDials and moneyDials:GetAttribute("NPCHirePrice") or 100
		local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
		local funds = shared and shared.Values.Funds
		if not funds or funds.Value < price then
			return false, ("The store needs $%d to hire."):format(price)
		end
		local old = workers[role]
		if old and old.model.Parent then
			old.model:Destroy() -- the body goes; the new hire walks in
		end
		local w = makeWorker(role)
		if not w then
			return false, "Nobody answered the ad. Try again."
		end
		funds.Value -= price
		workers[role] = w
		task.spawn(BRAINS[role], w)
		return true, ("Hired a new %s for $%d."):format(role:lower(), price), staffList()
	end
	return false, "?"
end

print("[Pizza] Pizza shop is ready")
