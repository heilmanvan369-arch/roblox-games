--[[
	MONEY SERVER (Script, ServerScriptService)

	Every place money is kept opens the same "exact amount" window (MoneyUI on your screen):
		ATMs, the phone's STORE tab and the office safe   cash <-> store money (only the manager takes out)
		the registers                                     cash <-> that register's drawer
		G with nothing in your hands                      drop an exact amount as a pickup anyone can grab
	Dying drops part of your cash (MoneyDials > DeathDropPct). Robbers take your cash.
	Money itself lives in the Money module.

	Other scripts: ServerStorage > CashEvents
		GiveCash:Invoke(player, amount)  -> into their wallet
		TakeCash:Invoke(player)          -> empties their wallet (a robbery), returns the amount
		RegisterCash:Fire(position, amount) / RegisterScreen:Fire(position, text)  -> nearest register
		OpenMoney:Fire(player, "Drop")   -> the drop-cash window (CarryServer's G)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Money = require(ServerScriptService:WaitForChild("Money"))
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")

local remote = ReplicatedStorage:FindFirstChild("MoneyAction") or Instance.new("RemoteEvent")
remote.Name = "MoneyAction" -- server -> client: ("Open", info) / ("Close")   client -> server: ("In" | "Out", amount) / ("Close") / ("Bank")
remote.Parent = ReplicatedStorage

local events = ServerStorage:FindFirstChild("CashEvents") or Instance.new("Folder")
events.Name = "CashEvents"
events.Parent = ServerStorage
local function hook(className, name)
	local h = events:FindFirstChild(name) or Instance.new(className)
	h.Name = name
	h.Parent = events
	return h
end
local giveHook = hook("BindableFunction", "GiveCash")
local takeHook = hook("BindableFunction", "TakeCash")
local registerHook = hook("BindableEvent", "RegisterCash")
local screenHook = hook("BindableEvent", "RegisterScreen")
local openHook = hook("BindableEvent", "OpenMoney")

giveHook.OnInvoke = function(p, n)
	return Money.Give(p, n)
end
takeHook.OnInvoke = function(p)
	return Money.TakeAll(p)
end

local function notify(p, text)
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	if shared then
		shared.Remotes.Notify:FireClient(p, text)
	end
end

------------------------------------------------------------------
-- Cash on the ground
------------------------------------------------------------------

local function dropPile(position, amount)
	amount = Money.Exact(amount)
	if not amount then
		return
	end
	local pile = Instance.new("Part")
	pile.Name = "CashPile"
	pile.Size = Vector3.new(1.1, 0.35, 0.7)
	pile.Color = Color3.fromRGB(110, 165, 100)
	pile.Material = Enum.Material.SmoothPlastic
	pile.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * 6, 0)
	pile.Parent = workspace
	pile.AssemblyLinearVelocity = Vector3.new(math.random(-5, 5), 8, math.random(-5, 5))
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = ("Pick Up $%d"):format(amount)
	prompt.ObjectText = "Cash"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = pile
	local taken = false
	prompt.Triggered:Connect(function(p)
		if taken then
			return
		end
		taken = true
		Money.Give(p, amount)
		fxRemote:FireClient(p, "Sound", "Grab", nil)
		notify(p, ("+$%d"):format(amount))
		pile:Destroy()
	end)
	game:GetService("Debris"):AddItem(pile, 300)
end

-- die with money on you and some of it hits the ground
local function onPlayer(p)
	p.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.Died:Connect(function()
				local root = character:FindFirstChild("HumanoidRootPart")
				local amount = math.floor(Money.Cash(p) * math.clamp(Money.Dial("DeathDropPct"), 0, 100) / 100)
				if root and amount > 0 and Money.Take(p, amount) then
					dropPile(root.Position, amount)
				end
			end)
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	onPlayer(p)
end

------------------------------------------------------------------
-- The exact-amount window: one session per player
------------------------------------------------------------------

local sessions = {} -- [player] = { kind, part, reg, title, ... }
local registers = {}
local wired = setmetatable({}, { __mode = "k" })

local function balances(p, s)
	if s.kind == "Store" then
		return Money.Store(), "STORE"
	elseif s.kind == "Register" then
		return s.reg:GetAttribute("Cash") or 0, "REGISTER"
	end
	return nil, nil
end
local VERBS = {
	Store = { "DEPOSIT", "WITHDRAW" },
	Register = { "PUT IN", "TAKE OUT" },
	Drop = { "DROP", nil },
}
local function push(p, message)
	local s = sessions[p]
	if not s then
		return
	end
	local other, otherName = balances(p, s)
	remote:FireClient(p, "Open", {
		title = s.title,
		wallet = Money.Cash(p),
		other = other,
		otherName = otherName,
		inVerb = VERBS[s.kind][1],
		outVerb = VERBS[s.kind][2],
		message = message,
	})
end
local function open(p, kind, part, extra)
	sessions[p] = { kind = kind, part = part, title = extra and extra.title or kind:upper(), reg = extra and extra.reg, onClose = extra and extra.onClose }
	push(p)
end
local function close(p)
	local s = sessions[p]
	sessions[p] = nil
	if s and s.onClose then
		s.onClose()
	end
	remote:FireClient(p, "Close")
end
openHook.Event:Connect(function(p, kind)
	if kind == "Drop" then
		open(p, "Drop", nil, { title = "DROP CASH" })
	end
end)
Players.PlayerRemoving:Connect(function(p)
	sessions[p] = nil
end)

-- a register's drawer slides open while money moves
local function drawer(reg)
	local parts = { reg:FindFirstChild("CashDrawer"), reg:FindFirstChild("DrawerFace"), reg:FindFirstChild("Bills") }
	if reg:GetAttribute("Busy") or not parts[1] then
		return
	end
	reg:SetAttribute("Busy", true)
	for _, part in parts do
		if part then
			local home = part.CFrame
			TweenService:Create(part, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = home + Vector3.new(1.1, 0, 0) }):Play()
			task.delay(0.9, function()
				TweenService:Create(part, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = home }):Play()
			end)
		end
	end
	fxRemote:FireAllClients("Sound", "RegisterBeep", parts[1].Position)
	task.delay(1.15, function()
		reg:SetAttribute("Busy", nil)
		local bills = reg:FindFirstChild("Bills")
		if bills then
			bills.Transparency = (reg:GetAttribute("Cash") or 0) > 0 and 0 or 1
		end
	end)
end

remote.OnServerEvent:Connect(function(p, action, amount)
	if action == "Bank" then
		open(p, "Store", nil, { title = "STORE ACCOUNT" }) -- the phone's STORE tab works anywhere
		return
	end
	local s = sessions[p]
	if not s then
		return
	end
	if action == "Close" then
		close(p)
		return
	end
	-- still standing at it? (the phone bank and dropping cash go anywhere)
	local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if s.part and (not root or not s.part.Parent or (root.Position - s.part.Position).Magnitude > 14) then
		close(p)
		return
	end
	local n = Money.Exact(amount)
	if not n then
		push(p, "Enter an amount (whole dollars).")
		return
	end
	local ok, why = false, nil
	local warEvent = ServerStorage:FindFirstChild("WarEvent")
	local robber = p:GetAttribute("WarTeam") == "Dominos"
	if s.kind == "Store" and robber and s.title == "OFFICE SAFE" then
		-- Domino's cracking the pizzeria's safe: it comes straight out of the store's money
		local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
		local funds = shared and shared.Values:FindFirstChild("Funds")
		if action == "Out" and funds then
			if n > funds.Value then
				why = ("The safe only has $%d."):format(funds.Value)
			else
				funds.Value -= n
				ok = Money.Give(p, n) > 0
				if ok and warEvent then
					warEvent:Fire("MoneyStolen", p, n)
				end
			end
		else
			why = "You're here to take, not give."
		end
	elseif s.kind == "Store" then
		if action == "In" then
			ok, why = Money.Deposit(p, n)
		elseif action == "Out" then
			ok, why = Money.Withdraw(p, n)
		end
	elseif s.kind == "Register" then
		local held = s.reg:GetAttribute("Cash") or 0
		if action == "In" then
			ok = Money.Take(p, n)
			if ok then
				s.reg:SetAttribute("Cash", held + n)
			else
				why = ("You only have $%d on you."):format(Money.Cash(p))
			end
		elseif action == "Out" then
			if n > held then
				why = ("The register only has $%d."):format(held)
			else
				s.reg:SetAttribute("Cash", held - n)
				ok = Money.Give(p, n) > 0
				-- Domino's emptying a pizzeria register (WarContracts: contracts + the BUSINESS bar)
				local map = workspace:FindFirstChild("Store")
				local building = map and map:FindFirstChild("Work at a  Pizza Place Building")
				if ok and robber and warEvent and building and s.reg:IsDescendantOf(building) then
					warEvent:Fire("MoneyStolen", p, n)
				end
			end
		end
		if ok then
			drawer(s.reg)
		end
	elseif s.kind == "Drop" and action == "In" then
		ok = root ~= nil and Money.Take(p, n)
		if ok then
			dropPile(root.Position + root.CFrame.LookVector * 2.5, n)
			close(p)
			return
		end
		why = ("You only have $%d on you."):format(Money.Cash(p))
	end
	if ok then
		fxRemote:FireClient(p, "Sound", "Sale", nil)
	end
	push(p, ok and ((action == "In" and "Done: $%d in." or "Done: $%d out."):format(n)) or why)
end)

------------------------------------------------------------------
-- Registers, the safe, ATMs: hold E to open the window
------------------------------------------------------------------

local function prompt(part, action, object)
	for _, old in part:GetChildren() do
		if old:IsA("ProximityPrompt") then
			old:Destroy() -- (copied over from an earlier round's map)
		end
	end
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0.4
	p.MaxActivationDistance = 6
	p.RequiresLineOfSight = false
	p.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	p.Parent = part
	return p
end

local function setupRegister(reg)
	local part = reg:FindFirstChild("CashDrawer")
	if wired[reg] or not (part and part:IsA("BasePart")) or not reg:FindFirstChild("CustomerScreen") then
		return
	end
	wired[reg] = true
	reg:SetAttribute("Busy", nil)
	table.insert(registers, reg)
	prompt(part, "Use Register", "Cash drawer").Triggered:Connect(function(p)
		open(p, "Register", part, { reg = reg, title = "REGISTER" })
	end)
end

local function setupSafe(safe)
	local door, hinge = safe:FindFirstChild("SafeDoor"), safe:FindFirstChild("Hinge")
	if wired[safe] or not door or not hinge then
		return
	end
	wired[safe] = true
	local offset = door:GetAttribute("HingeOffset") or hinge.CFrame:ToObjectSpace(door.CFrame)
	local angle = Instance.new("NumberValue")
	angle.Changed:Connect(function(a)
		door.CFrame = hinge.CFrame * CFrame.Angles(0, -math.rad(a), 0) * offset
	end)
	local users = 0
	local function swing(openIt)
		TweenService:Create(angle, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = openIt and 100 or 0 }):Play()
		fxRemote:FireAllClients("Sound", openIt and "Shutter" or "DoorHit", door.Position, 0.5)
	end
	prompt(door, "Open Safe", "Office safe").Triggered:Connect(function(p)
		if sessions[p] and sessions[p].part == door then
			return
		end
		users += 1
		if users == 1 then
			swing(true)
		end
		open(p, "Store", door, {
			title = "OFFICE SAFE",
			onClose = function()
				users = math.max(0, users - 1)
				if users == 0 then
					swing(false)
				end
			end,
		})
	end)
end

local function setupAtm(atm)
	local screen = atm:FindFirstChild("Screen")
	if wired[atm] or not screen then
		return
	end
	wired[atm] = true
	prompt(screen, "Use ATM", "Store account").Triggered:Connect(function(p)
		open(p, "Store", screen, { title = "ATM - STORE ACCOUNT" })
	end)
end

local function nearestRegister(pos)
	local best, bd
	for i = #registers, 1, -1 do
		local reg = registers[i]
		if not reg.Parent then
			table.remove(registers, i)
		else
			local d = (reg.CashDrawer.Position - pos).Magnitude
			if not bd or d < bd then
				best, bd = reg, d
			end
		end
	end
	return best
end
registerHook.Event:Connect(function(pos, amount)
	local reg = typeof(pos) == "Vector3" and nearestRegister(pos)
	local n = Money.Exact(amount)
	if reg and n then
		reg:SetAttribute("Cash", (reg:GetAttribute("Cash") or 0) + n)
		drawer(reg)
	end
end)
screenHook.Event:Connect(function(pos, text)
	local reg = typeof(pos) == "Vector3" and nearestRegister(pos)
	local label = reg and reg:FindFirstChild("CustomerScreen") and reg.CustomerScreen:FindFirstChild("Display") and reg.CustomerScreen.Display:FindFirstChild("Text")
	if label then
		label.Text = text or "WELCOME"
	end
end)

-- the map is rebuilt every round
local function setupMap(map)
	task.wait(1)
	if map.Parent ~= workspace then
		return
	end
	for _, d in map:GetDescendants() do
		if d:IsA("Model") then
			if d.Name == "CashRegister" then
				setupRegister(d)
			elseif d.Name == "Safe" then
				setupSafe(d)
			elseif d.Name == "ATM" then
				setupAtm(d)
			end
		end
	end
end
workspace.ChildAdded:Connect(function(child)
	if child.Name == "Store" then
		setupMap(child)
	end
end)
if workspace:FindFirstChild("Store") then
	task.spawn(setupMap, workspace.Store)
end
