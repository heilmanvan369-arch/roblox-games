--[[
	CARRY SERVER (Script, ServerScriptService) - from the Hood Pizzeria update, merged in

	Everything you can pick up can be dropped (G, or the DROP button):
	  - tools (guns, bats): always droppable (Backspace works too)
	  - props tagged "Pickup" (or inside a Workspace folder named "Pickups") get a
	    "Pick Up" prompt; carry one at a time
	  - dough, pizzas, packages and boxes from the pizza job (PizzaShift handles those)
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local StarterPack = game:GetService("StarterPack")

local shared = ReplicatedStorage:WaitForChild("PizzeriaShared")
local Remotes = shared:WaitForChild("Remotes")

local TAG = "Pickup"
local carrying = {} -- [player] = { item, root, prompt, saved }

local function notify(player, message)
	Remotes.Notify:FireClient(player, message)
end

-- tools: always droppable
local function makeDroppable(inst)
	if inst:IsA("Tool") then
		inst.CanBeDropped = true
	end
end
for _, t in StarterPack:GetChildren() do
	makeDroppable(t)
end
StarterPack.ChildAdded:Connect(makeDroppable)

local function rootPartOf(item)
	if item:IsA("BasePart") then
		return item
	end
	if item:IsA("Model") then
		return item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart", true)
	end
end
local function partsOf(item)
	local parts = {}
	if item:IsA("BasePart") then
		table.insert(parts, item)
	end
	for _, d in item:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	return parts
end
local function itemHeight(item)
	return item:IsA("Model") and item:GetExtentsSize().Y or item.Size.Y
end
-- a spot on the floor about 3 studs in front of you
local function dropCFrame(character, item)
	local root = character.HumanoidRootPart
	local ahead = root.CFrame * CFrame.new(0, 0, -3)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character, item }
	local hit = workspace:Raycast(ahead.Position + Vector3.new(0, 2, 0), Vector3.new(0, -20, 0), params)
	local y = hit and hit.Position.Y or (root.Position.Y - 3)
	local flatLook = CFrame.lookAt(Vector3.zero, root.CFrame.LookVector * Vector3.new(1, 0, 1))
	return CFrame.new(ahead.Position.X, y + itemHeight(item) / 2 + 0.1, ahead.Position.Z) * flatLook.Rotation
end

local function pickUp(player, item, prompt)
	local character = player.Character
	if carrying[player] or (character and character:GetAttribute("Carry")) then
		notify(player, "Your hands are full. Press G to drop what you're holding.")
		return
	end
	if item:GetAttribute("CarriedBy") then
		return
	end
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not hrp or not humanoid or humanoid.Health <= 0 then
		return
	end
	humanoid:UnequipTools()
	local root = rootPartOf(item)
	local parts = partsOf(item)
	local saved = {}
	for _, p in parts do
		for _, w in p:GetChildren() do
			if w.Name == "CarryWeld" or w.Name == "CarryWeldRoot" then
				w:Destroy()
			end
		end
	end
	item:PivotTo(hrp.CFrame * CFrame.new(0, 0.5, -2.5))
	for _, p in parts do
		saved[p] = { CanCollide = p.CanCollide, Massless = p.Massless, Anchored = p.Anchored }
		p.Anchored = false
		p.CanCollide = false
		p.Massless = true
		if p ~= root then
			local w = Instance.new("WeldConstraint")
			w.Name = "CarryWeld"
			w.Part0, w.Part1 = root, p
			w.Parent = p
		end
	end
	local hold = Instance.new("WeldConstraint")
	hold.Name = "CarryWeldRoot"
	hold.Part0, hold.Part1 = hrp, root
	hold.Parent = root
	pcall(root.SetNetworkOwner, root, player)
	carrying[player] = { item = item, root = root, prompt = prompt, saved = saved }
	item:SetAttribute("CarriedBy", player.UserId)
	prompt.Enabled = false
	player:SetAttribute("Carrying", item.Name)
end

local function dropCarried(player)
	local data = carrying[player]
	if not data then
		return false
	end
	carrying[player] = nil
	player:SetAttribute("Carrying", nil)
	local item = data.item
	if not item.Parent then
		return true
	end
	local hold = data.root:FindFirstChild("CarryWeldRoot")
	if hold then
		hold:Destroy()
	end
	local character = player.Character
	if character and character:FindFirstChild("HumanoidRootPart") then
		item:PivotTo(dropCFrame(character, item))
	end
	for p, s in data.saved do
		if p.Parent then
			p.CanCollide = s.CanCollide
			p.Massless = s.Massless
			p.AssemblyLinearVelocity = Vector3.zero
		end
	end
	pcall(data.root.SetNetworkOwner, data.root, nil)
	item:SetAttribute("CarriedBy", nil)
	data.prompt.Enabled = true
	return true
end

local function dropTool(player)
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool then
		return false
	end
	local handle = tool:FindFirstChild("Handle")
	tool.CanBeDropped = true
	tool.Parent = workspace
	if handle and handle:IsA("BasePart") then
		handle.CFrame = dropCFrame(character, tool)
	end
	return true
end

-- a dropped tool lying in the world: no walking over it to grab it, you hold E
local function holdToPickUp(tool)
	local handle = tool:IsA("Tool") and tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") or handle:FindFirstChild("PickupPrompt") then
		return
	end
	handle.CanTouch = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickupPrompt"
	prompt.ActionText = "Pick Up"
	prompt.ObjectText = tool.Name
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
	prompt.Triggered:Connect(function(player)
		local backpack = player:FindFirstChildOfClass("Backpack")
		if tool.Parent ~= workspace or not backpack then
			return
		end
		prompt:Destroy()
		handle.CanTouch = true
		tool.Parent = backpack
	end)
end
workspace.ChildAdded:Connect(function(child)
	if child:IsA("Tool") then
		task.defer(holdToPickUp, child)
	end
end)
for _, child in workspace:GetChildren() do
	holdToPickUp(child)
end

local function setupPickup(item)
	if item:IsA("Tool") then
		return
	end
	local root = rootPartOf(item)
	if not root or root:FindFirstChild("PickupPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickupPrompt"
	prompt.ActionText = "Pick Up"
	prompt.ObjectText = item.Name
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		pickUp(player, item, prompt)
	end)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(setupPickup)
for _, item in CollectionService:GetTagged(TAG) do
	setupPickup(item)
end
local pickups = workspace:FindFirstChild("Pickups")
if pickups then
	for _, item in pickups:GetChildren() do
		item:AddTag(TAG)
	end
	pickups.ChildAdded:Connect(function(item)
		item:AddTag(TAG)
	end)
end

-- G / the DROP button: a carried prop, else whatever the pizza job has you holding, else your tool,
-- else (empty hands) the drop-cash window
Remotes.DropItem.OnServerEvent:Connect(function(player)
	if dropCarried(player) then
		return
	end
	local pizzaDrop = ServerStorage:FindFirstChild("PizzaDrop")
	if pizzaDrop and pizzaDrop:Invoke(player) then
		return
	end
	if not dropTool(player) then
		local cash = ServerStorage:FindFirstChild("CashEvents")
		local openMoney = cash and cash:FindFirstChild("OpenMoney")
		if openMoney then
			openMoney:Fire(player, "Drop")
		end
	end
end)

local function onPlayer(player)
	player.CharacterRemoving:Connect(function()
		dropCarried(player)
	end)
	player.CharacterAdded:Connect(function(character)
		local backpack = player:WaitForChild("Backpack")
		for _, t in backpack:GetChildren() do
			makeDroppable(t)
		end
		backpack.ChildAdded:Connect(makeDroppable)
		character.ChildAdded:Connect(makeDroppable)
		character:WaitForChild("Humanoid").Died:Connect(function()
			dropCarried(player)
		end)
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	onPlayer(p)
end
Players.PlayerRemoving:Connect(function(player)
	dropCarried(player)
end)
