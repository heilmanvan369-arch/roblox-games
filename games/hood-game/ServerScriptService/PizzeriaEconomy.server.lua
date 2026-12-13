--[[
	PIZZERIA ECONOMY (Script, ServerScriptService) - from the Hood Pizzeria update, merged in

	- Store money (Funds), POWER and WATER (drain while a shift is on). Power at 0 kills the
	  ovens and the shop lights; out of water just warns everyone.
	- Stock: dough, sauce, cheese, pepperoni, sausage, pizza boxes (+ ammo, defense units, nitro).
	  Making pizzas uses it up (PizzaShift calls ServerStorage.PizzeriaEvents.UseStock).
	- The MANAGER (picked in the viewing room before the shift; if nobody does, the first pizzeria player is) buys
	  supplies on the computer in the office (Store > PizzaJob > ManagerComputer).
	- Golf cart NITRO bought from the computer (N while driving).
	Shift and quota stay HoodGame's (Boss pizzas per hour); meeting an hour's quota pays a bonus.
	Prices are in ReplicatedStorage > ShopCatalog, the rest in CONFIG below.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("ShopCatalog"))
local gameState = ReplicatedStorage:WaitForChild("GameState")

local CONFIG = {
	PayPerPizza = 25, -- store money per delivered pizza
	QuotaBonus = 150, -- store money when an hour's quota is met
	PowerDrainPerSecond = 0.15, -- % per second during a shift
	WaterDrainPerSecond = 0.10,
	NitroDuration = 3,
	NitroSpeed = 70,
	NitroCooldown = 6,
	MaxUseDistance = 16, -- studs from the computer to buy
}

------------------------------------------------------------------
-- Shared state (clients read these)
------------------------------------------------------------------

local old = ReplicatedStorage:FindFirstChild("PizzeriaShared")
if old then
	old:Destroy()
end
local shared = Instance.new("Folder")
shared.Name = "PizzeriaShared"
local Values = Instance.new("Folder")
Values.Name = "Values"
Values.Parent = shared
local function value(className, name, initial)
	local v = Instance.new(className)
	v.Name = name
	v.Value = initial
	v.Parent = Values
	return v
end
local Funds = value("IntValue", "Funds", Catalog.StartingFunds)
local Power = value("NumberValue", "Power", 100)
local Water = value("NumberValue", "Water", 100)

local Stock = Instance.new("Folder")
Stock.Name = "Stock"
Stock.Parent = shared
-- what's already on the storage room shelves when the night starts (the rest comes by pallet)
local STARTING_STOCK = { Dough = 10, Sauce = 10, Cheese = 10, Pepperoni = 10, Sausage = 10, PizzaBoxes = 20 }
for _, key in Catalog.StockKeys() do
	local v = Instance.new("IntValue")
	v.Name = key
	v.Value = STARTING_STOCK[key] or 0
	v.Parent = Stock
end

local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = shared
local function remote(className, name)
	local r = Instance.new(className)
	r.Name = name
	r.Parent = Remotes
	return r
end
local Notify = remote("RemoteEvent", "Notify")
local OpenShop = remote("RemoteEvent", "OpenShop")
local BuyItem = remote("RemoteFunction", "BuyItem")
remote("RemoteEvent", "DropItem") -- CarryServer answers this
local UseNitro = remote("RemoteEvent", "UseNitro")
shared.Parent = ReplicatedStorage

-- hooks for the other server scripts
local events = ServerStorage:FindFirstChild("PizzeriaEvents") or Instance.new("Folder")
events.Name = "PizzeriaEvents"
events.Parent = ServerStorage
local function hook(className, name)
	local e = events:FindFirstChild(name) or Instance.new(className)
	e.Name = name
	e.Parent = events
	return e
end
local UseStock = hook("BindableFunction", "UseStock")
local AddFunds = hook("BindableEvent", "AddFunds")
local PizzaDelivered = hook("BindableEvent", "PizzaDelivered")

local function notifyAll(message)
	Notify:FireAllClients(message)
end

------------------------------------------------------------------
-- Manager
------------------------------------------------------------------

local function hasManagerRole(p)
	local role = p:GetAttribute("PizzaRole") or p:GetAttribute("Role")
	if typeof(role) == "string" and role:lower() == "manager" then
		return true
	end
	return p.Team ~= nil and p.Team.Name:lower():find("manager") ~= nil
end
local function refreshManagers()
	local any = false
	local first
	for _, p in Players:GetPlayers() do
		local staff = p:GetAttribute("WarTeam") ~= "Dominos" and p:GetAttribute("InMatch") == true -- never a Domino's player
		local m = staff and hasManagerRole(p)
		p:SetAttribute("IsManager", m)
		any = any or m
		if staff and not first then
			first = p
		end
	end
	if not any and first then
		first:SetAttribute("IsManager", true) -- nobody picked manager: the first pizzeria player is (an NPC manager approves their orders)
	end
end
local function watch(p)
	p:GetAttributeChangedSignal("PizzaRole"):Connect(refreshManagers)
	p:GetAttributeChangedSignal("Role"):Connect(refreshManagers)
	p:GetPropertyChangedSignal("Team"):Connect(refreshManagers)
	p:GetAttributeChangedSignal("WarTeam"):Connect(refreshManagers)
	p:GetAttributeChangedSignal("InMatch"):Connect(refreshManagers)
	refreshManagers()
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerRemoving:Connect(function()
	task.defer(refreshManagers)
end)

------------------------------------------------------------------
-- Power / water
------------------------------------------------------------------

local function shopBuilding()
	local map = workspace:FindFirstChild("Store")
	return map and map:FindFirstChild("Work at a  Pizza Place Building")
end
local function setShopLights(on)
	local b = shopBuilding()
	for _, d in (b and b:GetDescendants() or {}) do
		if d:IsA("Light") then
			d.Enabled = on
		end
	end
end
local powerOut, waterOut = false, false
Power.Changed:Connect(function(v)
	local out = v <= 0
	if out ~= powerOut then
		powerOut = out
		setShopLights(not out)
		notifyAll(out and "The power is OUT. The ovens are dead until the manager buys power." or "Power restored.")
	end
end)
Water.Changed:Connect(function(v)
	local out = v <= 0
	if out ~= waterOut then
		waterOut = out
		if out then
			notifyAll("The water is out. The manager needs to buy water.")
		end
	end
end)
-- a fresh map each round: put its lights back the way the power says
workspace.ChildAdded:Connect(function(child)
	if child.Name == "Store" then
		task.wait(1)
		setShopLights(Power.Value > 0)
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		if gameState:GetAttribute("Phase") == "Playing" and gameState:GetAttribute("ShiftOn") == true then
			Power.Value = math.max(0, Power.Value - CONFIG.PowerDrainPerSecond)
			Water.Value = math.max(0, Water.Value - CONFIG.WaterDrainPerSecond)
		end
	end
end)

-- an hour's quota met (HoodGame moves on to the next hour) = bonus for the store
local lastHour = 0
gameState:GetAttributeChangedSignal("Hour"):Connect(function()
	local hour = gameState:GetAttribute("Hour") or 0
	if hour > lastHour and lastHour > 0 then
		Funds.Value += CONFIG.QuotaBonus
		notifyAll(("QUOTA MET  (+$%d for the store)"):format(CONFIG.QuotaBonus))
	end
	lastHour = hour
end)
gameState:GetAttributeChangedSignal("ShiftOn"):Connect(function()
	if not gameState:GetAttribute("ShiftOn") then
		lastHour = 0
	end
end)

------------------------------------------------------------------
-- Hooks
------------------------------------------------------------------

UseStock.OnInvoke = function(key, amount)
	amount = amount or 1
	if Power.Value <= 0 then
		return false, "The power is out."
	end
	local v = Stock:FindFirstChild(key)
	if not v or v.Value < amount then
		return false, ("Out of %s."):format(key)
	end
	v.Value -= amount
	return true
end
AddFunds.Event:Connect(function(amount)
	Funds.Value += math.floor(tonumber(amount) or 0)
end)
PizzaDelivered.Event:Connect(function(n)
	Funds.Value += CONFIG.PayPerPizza * (tonumber(n) or 1)
end)

------------------------------------------------------------------
-- The office computer (shop)
------------------------------------------------------------------

local computer = nil
local function hookComputer(map)
	local part = map:WaitForChild("PizzaJob", 10)
	part = part and part:WaitForChild("ManagerComputer", 10)
	if not part then
		warn("[PizzeriaEconomy] No ManagerComputer in Store > PizzaJob")
		return
	end
	computer = part
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Use Computer"
	prompt.ObjectText = "Supply Store"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		if not player:GetAttribute("IsManager") then
			Notify:FireClient(player, "Only the manager can use the store computer.")
			return
		end
		OpenShop:FireClient(player, part)
	end)
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "Store" then
		hookComputer(child)
	end
end)
if workspace:FindFirstChild("Store") then
	task.spawn(hookComputer, workspace.Store)
end

local function nearComputer(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root and computer and computer.Parent and (root.Position - computer.Position).Magnitude <= CONFIG.MaxUseDistance
end

-- Everything except nitro is shipped: one crate per pack drops out of the sky behind the
-- pizzeria and only counts once the back NPC carries it into the storage room (StorageMover).
-- Domino's can steal crates off the ground.
local function shipCrates(item, quantity)
	local order = events:FindFirstChild("OrderSupplies")
	if not order then
		return false
	end
	for _ = 1, quantity do
		order:Fire(item.Key, item.Amount, item.Kind, item.Name)
	end
	return true
end

local function placeOrder(player, item, quantity)
	local cost = item.Price * quantity
	if item.Kind == "Utility" then
		local level = Values:FindFirstChild(item.Key)
		if level.Value >= 100 then
			return false, item.Name .. " is already full."
		end
		if Funds.Value < cost then
			return false, ("Not enough money. Need $%d."):format(cost)
		end
		Funds.Value -= cost
		if not shipCrates(item, quantity) then
			level.Value = math.min(100, level.Value + item.Amount * quantity)
		end
		return true, ("Ordered %s. The crate's dropping out back - it counts once it's in storage."):format(item.Name)
	end
	if item.Kind == "Tool" then
		local tools = ServerStorage:FindFirstChild("ShopTools")
		local template = tools and tools:FindFirstChild(item.Key)
		if not template then
			return false, "Out of stock."
		end
		-- a tool is for you, so your cash pays first; the store covers the rest
		local Money = require(game:GetService("ServerScriptService"):WaitForChild("Money"))
		if not Money.Spend(player, item.Price) then
			return false, ("Not enough money. Need $%d (your cash + the store)."):format(item.Price)
		end
		if shipCrates(item, 1) then
			return true, ("Ordered a %s. It'll be in the bat crate in storage once the crate's brought in."):format(item.Name)
		end
		local tool = template:Clone()
		tool.Name = item.Name
		tool.Parent = player:FindFirstChildOfClass("Backpack")
		return true, ("Bought a %s. It's in your backpack."):format(item.Name)
	end
	local stock = Stock:FindFirstChild(item.Key)
	if Funds.Value < cost then
		return false, ("Not enough money. Need $%d."):format(cost)
	end
	Funds.Value -= cost
	if item.Id ~= "Nitro" and shipCrates(item, quantity) then
		return true, ("Ordered %s. The crate's dropping out back - it counts once it's in storage."):format(item.Name)
	end
	stock.Value += item.Amount * quantity
	return true, ("Bought %s. You now have %d."):format(item.Name, stock.Value)
end

BuyItem.OnServerInvoke = function(player, itemId, quantity)
	if not player:GetAttribute("IsManager") then
		return false, "Only the manager can buy supplies."
	end
	if not nearComputer(player) then
		return false, "You need to be at the office computer."
	end
	local item = typeof(itemId) == "string" and Catalog.FindItem(itemId)
	if not item then
		return false, "That item doesn't exist."
	end
	quantity = math.clamp(math.floor(tonumber(quantity) or 1), 1, 10)
	-- an NPC manager is running the shop: your order waits for its OK (a good one is quick)
	local skill = gameState:GetAttribute("NPCManagerSkill")
	if skill and player:GetAttribute("PizzaRole") ~= "Manager" then
		local logHook = ServerStorage:FindFirstChild("ManagerLogLine")
		local function log(text)
			if logHook then
				logHook:Fire(text)
			end
		end
		local warDials = ReplicatedStorage:FindFirstChild("WarDials")
		local fast = warDials and warDials:GetAttribute("ManagerApproveFast") or 3
		local slow = warDials and warDials:GetAttribute("ManagerApproveSlow") or 40
		local waitTime = fast + (1 - skill) * (slow - fast)
		log(("%s asked for %s x%d."):format(player.DisplayName, item.Name, quantity))
		task.delay(waitTime, function()
			if not player.Parent then
				return
			end
			if math.random() < (1 - skill) * 0.25 then
				log(("Turned down %s's %s."):format(player.DisplayName, item.Name))
				Notify:FireClient(player, "The manager turned down your order for " .. item.Name .. ".")
				return
			end
			local ok, message = placeOrder(player, item, quantity)
			log(ok and ("Approved %s's %s after %ds."):format(player.DisplayName, item.Name, math.floor(waitTime)) or ("Couldn't fill %s's %s."):format(player.DisplayName, item.Name))
			Notify:FireClient(player, (ok and "Approved: " or "Not approved: ") .. message)
		end)
		return true, ("Sent to the manager for approval (about %ds)."):format(math.floor(waitTime))
	end
	return placeOrder(player, item, quantity)
end

------------------------------------------------------------------
-- Golf cart nitro (the driver's computer gives the push: CartClient)
------------------------------------------------------------------

local onCooldown = {}
UseNitro.OnServerEvent:Connect(function(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not seat or not seat:IsA("VehicleSeat") then
		Notify:FireClient(player, "Only the driver can use nitro.")
		return
	end
	if onCooldown[seat] then
		Notify:FireClient(player, "Nitro is recharging...")
		return
	end
	local nitro = Stock:FindFirstChild("Nitro")
	if not nitro or nitro.Value <= 0 then
		Notify:FireClient(player, "No nitro left. The manager can buy more on the office computer.")
		return
	end
	nitro.Value -= 1
	onCooldown[seat] = true
	UseNitro:FireClient(player, CONFIG.NitroDuration, CONFIG.NitroSpeed)
	task.delay(CONFIG.NitroCooldown, function()
		onCooldown[seat] = nil
	end)
end)
