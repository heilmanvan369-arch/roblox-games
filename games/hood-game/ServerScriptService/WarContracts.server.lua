--[[
	WAR - Domino's contracts and the pizzeria's BUSINESS bar (Script, ServerScriptService)

	- The Domino's boss stands in the Domino's. Domino's players hold E on him for the contract
	  board: 3 offers, at most 2 taken at once. Finishing one pays its reward into your Cash
	  (Money module).
	- Hurting the pizzeria pays a little on its own too (glass, doors, boards, equipment),
	  added up and paid every 30 s.
	- BUSINESS (0-100, everyone's HUD): falls with damage, stolen crates / products / money,
	  downed and killed staff, and no power or water; climbs back with deliveries, crates
	  stored and boards nailed up. At 0 the pizzeria is SHUT DOWN and Domino's wins. Make it to
	  the end of the shift and the pizzeria wins. All the numbers: ReplicatedStorage > ContractDials.

	Nothing here re-detects anything: it listens to what already happens -
	ShotHit (bullets), NPCHit (hits on NPCs), BreakKit.Broken (anything smashed), the
	Downed / Ragdolled / Died markers on bodies, GameState Sold (deliveries), and
	ServerStorage > WarEvent, which the other scripts fire:
	  ("Hit", attacker, victimModel)  ("MoneyStolen", player, amount)
	  ("CrateStolen", player, info)   ("CrateStored", nil, info)   ("Repair", nil, what)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CollectionService = game:GetService("CollectionService")

local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))
local Money = require(ServerScriptService:WaitForChild("Money"))
local gameState = ReplicatedStorage:WaitForChild("GameState")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")

local DEFAULTS = {
	-- contract pay
	PayDown = 15, -- per worker downed
	PayWindow = 10, -- per window
	PayDoor = 20, -- per door
	PayKillMin = 75,
	PayKillMax = 150,
	PayManager = 200,
	MoneyCut = 0.5, -- you're paid this share of the money you took...
	MoneyCap = 200, -- ...up to this
	CrateMin = 60, -- a stolen crate pays by size, between these
	CrateMax = 200,
	CratePerUnit = 6,
	ProductPay = 12, -- per product
	MaxActive = 2,
	-- damage pay without a contract (added up, paid every PassiveEvery seconds)
	PassiveGlass = 5,
	PassiveDoor = 10,
	PassiveBoard = 5,
	PassiveEquipMin = 15,
	PassiveEquipMax = 40,
	PassiveProp = 2,
	PassiveEvery = 30,
	-- BUSINESS bar (0-100): what knocks it down
	BizGlass = 1,
	BizDoor = 2,
	BizBoard = 0.5,
	BizEquip = 3,
	BizProp = 0.3,
	BizCrate = 4,
	BizProduct = 0.15, -- per product in a stolen crate
	BizMoneyPer10 = 1, -- per $10 stolen
	BizDown = 2,
	BizKill = 6,
	BizKillManager = 12,
	BizNoPower = 0.2, -- per second with the power out
	BizNoWater = 0.1,
	-- ...and what brings it back
	BizDelivered = 3,
	BizCrateStored = 1.5,
	BizRepair = 0.5,
	BizRegen = 0.02, -- per second, always
}
local dials = ReplicatedStorage:FindFirstChild("ContractDials") or Instance.new("Folder")
dials.Name = "ContractDials"
for k, v in DEFAULTS do
	if dials:GetAttribute(k) == nil then
		dials:SetAttribute(k, v)
	end
end
dials.Parent = ReplicatedStorage
local function C(name)
	local v = dials:GetAttribute(name)
	if v == nil then
		return DEFAULTS[name]
	end
	return v
end

local warEvent = ServerStorage:FindFirstChild("WarEvent") or Instance.new("BindableEvent")
warEvent.Name = "WarEvent"
warEvent.Parent = ServerStorage

local remote = ReplicatedStorage:FindFirstChild("WarContract") or Instance.new("RemoteFunction")
remote.Name = "WarContract" -- the board: ("Board") / ("Take", index)
remote.Parent = ReplicatedStorage
local boardOpen = ReplicatedStorage:FindFirstChild("WarContractOpen") or Instance.new("RemoteEvent")
boardOpen.Name = "WarContractOpen" -- server -> client: open the board
boardOpen.Parent = ReplicatedStorage

local function notify(p, text)
	notifyRemote:FireClient(p, text)
end
local function dominos(p)
	return p and p:IsA("Player") and p:GetAttribute("WarTeam") == "Dominos"
end
local function playing()
	return gameState:GetAttribute("Phase") == "Playing"
end

------------------------------------------------------------------
-- BUSINESS
------------------------------------------------------------------

local function business(delta, why)
	if not playing() or gameState:GetAttribute("WarWinner") then
		return
	end
	local now = math.clamp((gameState:GetAttribute("Business") or 100) + delta, 0, 100)
	gameState:SetAttribute("Business", now)
	if now <= 0 then
		-- SHUT DOWN: Domino's wins the round (MinionGame ends it like any other shift end)
		gameState:SetAttribute("WarWinner", "Dominos")
		gameState:SetAttribute("HoodText", "THE PIZZERIA IS SHUT DOWN. DOMINO'S WINS!")
		gameState:SetAttribute("HoodResult", "Lose")
	end
end

------------------------------------------------------------------
-- Contracts
------------------------------------------------------------------

-- event = what moves it on; target = how much; pay(n) = the reward
local TYPES = {
	{ id = "Down", event = "Down", min = 2, max = 3, text = "Down %d pizzeria workers", pay = function(n) return C("PayDown") * n end },
	{ id = "Windows", event = "Glass", min = 3, max = 5, text = "Break %d pizzeria windows", pay = function(n) return math.min(50, C("PayWindow") * n) end },
	{ id = "Doors", event = "Door", min = 1, max = 2, text = "Break %d pizzeria doors or boards", pay = function(n) return math.min(50, C("PayDoor") * n) end },
	{ id = "Crate", event = "Crate", min = 1, max = 1, text = "Steal a supply crate", pay = nil }, -- paid by the crate's size
	{ id = "Kill", event = "Kill", min = 1, max = 1, text = "Kill a pizzeria worker", pay = function() return math.random(C("PayKillMin"), C("PayKillMax")) end },
	{ id = "Manager", event = "KillManager", min = 1, max = 1, text = "Kill the manager", pay = function() return C("PayManager") end },
	{ id = "Money", event = "Money", min = 60, max = 200, step = 20, text = "Take $%d from a register or the safe", pay = function(n) return math.min(C("MoneyCap"), math.floor(n * C("MoneyCut"))) end },
	{ id = "Products", event = "Products", min = 5, max = 15, text = "Steal %d products", pay = function(n) return math.clamp(n * C("ProductPay"), 60, 200) end },
}

local offers = {} -- [player] = { contract x3 }
local active = {} -- [player] = { contract }

local function roll(exclude)
	for _ = 1, 20 do
		local t = TYPES[math.random(#TYPES)]
		if not exclude[t.id] then
			local n = t.step and math.random(t.min / t.step, t.max / t.step) * t.step or math.random(t.min, t.max)
			return { id = t.id, event = t.event, target = n, done = 0, text = t.text:format(n), reward = t.pay and t.pay(n) or nil }
		end
	end
end
local function refill(p)
	local list = offers[p] or {}
	offers[p] = list
	local have = {}
	for _, c in list do
		have[c.id] = true
	end
	for _, c in active[p] or {} do
		have[c.id] = true
	end
	while #list < 3 do
		local c = roll(have)
		if not c then
			break
		end
		have[c.id] = true
		table.insert(list, c)
	end
end
local function view(c)
	return { text = c.text, done = c.done, target = c.target, reward = c.reward or "by size" }
end
local function boardFor(p)
	refill(p)
	local o, a = {}, {}
	for _, c in offers[p] do
		table.insert(o, view(c))
	end
	for _, c in active[p] or {} do
		table.insert(a, view(c))
	end
	local gunDials = ReplicatedStorage:FindFirstChild("GunDials")
	return { offers = o, active = a, max = C("MaxActive"), ammoPrice = gunDials and gunDials:GetAttribute("DominosAmmoPrice") or 30, ammoRounds = gunDials and gunDials:GetAttribute("DominosAmmoRounds") or 30 }
end

remote.OnServerInvoke = function(p, action, index)
	if not dominos(p) then
		return false, "Only Domino's takes contracts."
	end
	if action == "Ammo" then
		-- ammo from the boss, paid out of your Cash (GunDials)
		local gunDials = ReplicatedStorage:FindFirstChild("GunDials")
		local price = gunDials and gunDials:GetAttribute("DominosAmmoPrice") or 30
		local rounds = gunDials and gunDials:GetAttribute("DominosAmmoRounds") or 30
		if not Money.Take(p, price) then -- (cash only: never the pizzeria's store money)
			return false, ("Ammo's $%d. You're short."):format(price), boardFor(p)
		end
		local giveHook = ServerStorage:FindFirstChild("WarGive")
		if giveHook then
			giveHook:Invoke(p, "Ammo", rounds)
		end
		return true, ("+%d rounds for $%d."):format(rounds, price), boardFor(p)
	elseif action == "Take" then
		active[p] = active[p] or {}
		local c = offers[p] and offers[p][tonumber(index) or 0]
		if not c then
			return false, "That contract's gone.", boardFor(p)
		elseif #active[p] >= C("MaxActive") then
			return false, ("You can only run %d at once."):format(C("MaxActive")), boardFor(p)
		end
		table.remove(offers[p], index)
		table.insert(active[p], c)
		return true, "Contract taken: " .. c.text, boardFor(p)
	end
	return true, nil, boardFor(p)
end

-- something happened that a Domino's player gets credit for
local function progress(p, event, amount, info)
	if not dominos(p) or not active[p] then
		return
	end
	for i = #active[p], 1, -1 do
		local c = active[p][i]
		if c.event == event or (event == "KillManager" and c.event == "Kill") then
			c.done = math.min(c.target, c.done + (amount or 1))
			if c.id == "Crate" and info then
				c.reward = math.clamp(C("CrateMin") + (info.amount or 1) * C("CratePerUnit"), C("CrateMin"), C("CrateMax"))
			end
			if c.done >= c.target then
				table.remove(active[p], i)
				local pay = c.reward or C("CrateMin")
				Money.Give(p, pay)
				notify(p, ("CONTRACT DONE: %s  +$%d"):format(c.text, pay))
			else
				notify(p, ("%s  (%d/%d)"):format(c.text, c.done, c.target))
			end
		end
	end
end

-- pay for damage, no contract needed: added up and paid in one go every 30 s
local pending = {}
local function passive(p, amount)
	if dominos(p) and amount > 0 then
		pending[p] = (pending[p] or 0) + amount
	end
end
task.spawn(function()
	while true do
		task.wait(C("PassiveEvery"))
		for p, amount in pending do
			if p.Parent and amount >= 1 then
				Money.Give(p, math.floor(amount))
				notify(p, ("Damage pay: +$%d"):format(math.floor(amount)))
			end
		end
		table.clear(pending)
	end
end)

------------------------------------------------------------------
-- Who did it: the last Domino's player to hit a body (10 s), or for broken
-- things, the nearest Domino's player
------------------------------------------------------------------

local lastHit = setmetatable({}, { __mode = "k" }) -- [model] = { player, at }
local function bodyOf(part)
	local m = part and part:FindFirstAncestorOfClass("Model")
	while m and not m:FindFirstChildOfClass("Humanoid") do
		m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
	end
	return m
end
local function markHit(attacker, model)
	if dominos(attacker) and model then
		lastHit[model] = { player = attacker, at = os.clock() }
	end
end
local function culprit(model)
	local h = lastHit[model]
	return h and os.clock() - h.at < 10 and h.player.Parent and h.player or nil
end
local function nearestDominos(point, range)
	local best, bestD
	for _, p in Players:GetPlayers() do
		local r = dominos(p) and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r then
			local d = (r.Position - point).Magnitude
			if d < (range or 40) and (not bestD or d < bestD) then
				best, bestD = p, d
			end
		end
	end
	return best
end

local shotHook = ServerStorage:WaitForChild("ShotHit", 15)
if shotHook then
	shotHook.Event:Connect(function(shooter, hitPart)
		markHit(shooter, bodyOf(hitPart))
	end)
end
local npcHook = ServerStorage:WaitForChild("NPCHit", 15)
if npcHook then
	npcHook.Event:Connect(function(model, _, _, _, player)
		markHit(player, model)
	end)
end

-- pizzeria staff: pizzeria-team players, and the shop's NPCs (workers, the mover)
local function staffInfo(model)
	local p = Players:GetPlayerFromCharacter(model)
	if p then
		if p:GetAttribute("WarTeam") == "Pizzeria" then
			return true, p:GetAttribute("PizzaRole") == "Manager" or p:GetAttribute("IsManager") == true
		end
		return false
	end
	local pizzaLive, storageLive = workspace:FindFirstChild("PizzaLive"), workspace:FindFirstChild("StorageLive")
	if (pizzaLive and model:IsDescendantOf(pizzaLive)) or (storageLive and model:IsDescendantOf(storageLive)) then
		return model.Name ~= "Customer", model.Name == "Worker Manager"
	end
	return false
end

local watched = setmetatable({}, { __mode = "k" })
local function watchBody(model)
	if watched[model] then
		return
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	watched[model] = true
	local lastDown = 0
	local function downed()
		if not playing() or os.clock() - lastDown < 5 then
			return
		end
		local staff = staffInfo(model)
		if not staff then
			return
		end
		lastDown = os.clock()
		business(-C("BizDown"))
		local p = culprit(model)
		if p then
			progress(p, "Down")
		end
	end
	model:GetAttributeChangedSignal("Downed"):Connect(function()
		if model:GetAttribute("Downed") then
			downed()
		end
	end)
	model:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if model:GetAttribute("Ragdolled") and not Players:GetPlayerFromCharacter(model) and culprit(model) then
			downed() -- an NPC knocked off its feet by a Domino's hit
		end
	end)
	hum.Died:Connect(function()
		if not playing() then
			return
		end
		local staff, manager = staffInfo(model)
		if not staff then
			return
		end
		business(-(manager and C("BizKillManager") or C("BizKill")))
		local p = culprit(model)
		if p then
			progress(p, manager and "KillManager" or "Kill")
		end
	end)
end
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Humanoid") and d.Parent and d.Parent:IsA("Model") then
		task.defer(watchBody, d.Parent)
	end
end)
for _, p in Players:GetPlayers() do
	if p.Character then
		watchBody(p.Character)
	end
end

------------------------------------------------------------------
-- Smashed things
------------------------------------------------------------------

local function pizzeriaKind(part)
	local map = workspace:FindFirstChild("Store")
	local building = map and map:FindFirstChild("Work at a  Pizza Place Building")
	local job = map and map:FindFirstChild("PizzaJob")
	local storage = workspace:FindFirstChild("StorageLive")
	if storage and part:IsDescendantOf(storage) and part.Name == "Board" then
		return "Board"
	end
	local inJob = job and part:IsDescendantOf(job)
	if not inJob and not (building and part:IsDescendantOf(building)) then
		return nil
	end
	local kind = BreakKit.KindOf(part)
	if kind == "Glass" then
		return "Glass"
	elseif kind == "Door" or CollectionService:HasTag(part, "Door") then
		return "Door"
	elseif inJob or part.Name:lower():find("oven") or part.Name:lower():find("register") then
		return "Equip"
	end
	return "Prop"
end

BreakKit.Broken.Event:Connect(function(part, point)
	if not playing() or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return
	end
	local kind = pizzeriaKind(part)
	if not kind then
		return
	end
	business(-C("Biz" .. kind))
	local p = nearestDominos(typeof(point) == "Vector3" and point or part.Position, 45)
	if not p then
		return
	end
	if kind == "Equip" then
		passive(p, math.random(C("PassiveEquipMin"), C("PassiveEquipMax")))
	else
		passive(p, C("Passive" .. kind))
	end
	if kind == "Glass" then
		progress(p, "Glass")
	elseif kind == "Door" or kind == "Board" then
		progress(p, "Door")
	end
end)

------------------------------------------------------------------
-- Thefts, repairs, deliveries (fired by the other scripts)
------------------------------------------------------------------

warEvent.Event:Connect(function(kind, p, a)
	if kind == "Hit" then
		markHit(p, typeof(a) == "Instance" and (a:IsA("Player") and a.Character or a) or nil)
	elseif kind == "MoneyStolen" then
		local n = tonumber(a) or 0
		business(-C("BizMoneyPer10") * n / 10)
		progress(p, "Money", n)
	elseif kind == "CrateStolen" then
		local units = typeof(a) == "table" and a.amount or 1
		business(-(C("BizCrate") + C("BizProduct") * units))
		progress(p, "Crate", 1, a)
		progress(p, "Products", units)
	elseif kind == "CrateStored" then
		business(C("BizCrateStored"))
	elseif kind == "Repair" then
		business(C("BizRepair"))
	end
end)

local lastSold = 0
gameState:GetAttributeChangedSignal("Sold"):Connect(function()
	local sold = gameState:GetAttribute("Sold") or 0
	if sold > lastSold then
		business(C("BizDelivered") * (sold - lastSold))
	end
	lastSold = sold
end)

-- power / water out bleed it; a trickle back always (once a second: cheap)
task.spawn(function()
	while true do
		task.wait(1)
		if playing() then
			local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
			local values = shared and shared:FindFirstChild("Values")
			local d = C("BizRegen")
			if values and values:FindFirstChild("Power") and values.Power.Value <= 0 then
				d -= C("BizNoPower")
			end
			if values and values:FindFirstChild("Water") and values.Water.Value <= 0 then
				d -= C("BizNoWater")
			end
			business(d)
		end
	end
end)

------------------------------------------------------------------
-- Each round: a full bar, fresh boards, and who won
------------------------------------------------------------------

local lastPhase = gameState:GetAttribute("Phase")
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = gameState:GetAttribute("Phase")
	if phase == "Playing" and lastPhase ~= "Playing" then
		gameState:SetAttribute("WarWinner", nil)
		gameState:SetAttribute("Business", 100)
		lastSold = 0
		table.clear(offers)
		table.clear(active)
		table.clear(pending)
	elseif phase == "Ended" and not gameState:GetAttribute("WarWinner") then
		-- made it to the end of the shift with the doors open: the pizzeria wins
		local survived = gameState:GetAttribute("HoodResult") == "Win" and (gameState:GetAttribute("Business") or 0) > 0
		gameState:SetAttribute("WarWinner", survived and "Pizzeria" or "Dominos")
	end
	lastPhase = phase
end)

------------------------------------------------------------------
-- The Domino's boss (stands in the Domino's, never fights)
------------------------------------------------------------------

local BOSS_AT = Vector3.new(-374, 0, 72)
local function makeBoss()
	local old = workspace:FindFirstChild("Domino's Boss")
	if old then
		old:Destroy()
	end
	local desc = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(200, 150, 110)
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
	desc.TorsoColor = Color3.fromRGB(0, 100, 170) -- Domino's blue
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(30, 30, 35), Color3.fromRGB(30, 30, 35)
	desc.WidthScale, desc.DepthScale, desc.HeightScale = 1.2, 1.15, 1.05
	local ok, m = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not m then
		warn("[War] couldn't build the Domino's boss")
		return
	end
	m.Name = "Domino's Boss"
	local hum = m:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = "THE BOSS"
	hum.MaxHealth, hum.Health = math.huge, math.huge
	local ray = RaycastParams.new()
	ray.FilterDescendantsInstances = { m }
	local hit = workspace:Raycast(BOSS_AT + Vector3.new(0, 9, 0), Vector3.new(0, -20, 0), ray)
	local floor = hit and hit.Position.Y or 3.4
	m:PivotTo(CFrame.lookAt(Vector3.new(BOSS_AT.X, floor + hum.HipHeight + m.HumanoidRootPart.Size.Y / 2, BOSS_AT.Z), Vector3.new(BOSS_AT.X - 10, floor + 3, BOSS_AT.Z)))
	for _, part in m:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true -- he doesn't move and can't be knocked about
		end
	end
	m:SetAttribute("NoIdle", true)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Contracts"
	prompt.ObjectText = "The Boss"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = m.HumanoidRootPart
	prompt.Triggered:Connect(function(p)
		if not dominos(p) then
			notify(p, "\"You're not one of mine.\"")
			return
		end
		boardOpen:FireClient(p, boardFor(p))
	end)
	m.Parent = workspace
end
makeBoss()

Players.PlayerRemoving:Connect(function(p)
	offers[p], active[p], pending[p] = nil, nil, nil
end)

print("[War] Contracts and the BUSINESS bar are ready")
