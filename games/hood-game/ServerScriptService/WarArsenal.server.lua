--[[
	WAR - the Domino's arsenal (Script, ServerScriptService)

	Every shift, scaled by N = players in the match (WarDials):
	- Guns       round(2N/16), at least 1
	- Bats       round(3N/12), at least 1, only from about 6 players up
	- Throwables round(4N/8), at least 3 (rocks and glass bottles)
	- Carts      round(N/2), 1 to 8, parked at the Domino's lot
	The gear is hold-prompt pickups spread around town OUTSIDE (never inside a building),
	for the Domino's team only. The pizzeria gets bat crates in the back storage room.

	Throwables: equip, click, and it flies in an arc. 10 damage and a short ragdoll on a
	player, bottles shatter, both can break windows.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")

local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))
local warDials = ReplicatedStorage:WaitForChild("WarDials")
local function W(name, default)
	local v = warDials:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end
local gameState = ReplicatedStorage:WaitForChild("GameState")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")
local function notify(player, text)
	notifyRemote:FireClient(player, text)
end

local throwRemote = ReplicatedStorage:FindFirstChild("WarThrow") or Instance.new("RemoteEvent")
throwRemote.Name = "WarThrow" -- client -> server: (aimPoint) while holding a rock or bottle
throwRemote.Parent = ReplicatedStorage

local live = workspace:FindFirstChild("WarLive") or Instance.new("Folder")
live.Name = "WarLive"
live.Parent = workspace

local function dominos(player)
	return player:GetAttribute("WarTeam") == "Dominos"
end

-- how much of each (the dials, N = players in the match)
local function amounts(n)
	local function r(x)
		return math.floor(x + 0.5)
	end
	local bats = n >= W("BatsMinPlayers", 6) and math.max(W("BatsMin", 1), r(W("BatsPer12", 3) * n / 12)) or 0
	return {
		guns = math.max(W("GunsMin", 1), r(W("GunsPer16", 2) * n / 16)),
		bats = bats,
		throwables = math.max(W("ThrowablesMin", 3), r(W("ThrowablesPer8", 4) * n / 8)),
		carts = math.clamp(r(W("CartsPerPlayer", 0.5) * n), W("CartsMin", 1), W("CartsMax", 8)),
	}
end

------------------------------------------------------------------
-- Throwables (the tools)
------------------------------------------------------------------

local ROCK = Color3.fromRGB(120, 116, 110)
local BOTTLE = Color3.fromRGB(70, 140, 80)

local function makeThrowable(kind)
	local tool = Instance.new("Tool")
	tool.Name = kind == "Bottle" and "Glass Bottle" or "Rock"
	tool.ToolTip = "Click to throw"
	tool.CanBeDropped = false
	tool:SetAttribute("Throwable", kind)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	if kind == "Bottle" then
		handle.Shape = Enum.PartType.Cylinder
		handle.Size = Vector3.new(1.3, 0.45, 0.45)
		handle.Color = BOTTLE
		handle.Material = Enum.Material.Glass
		handle.Transparency = 0.35
		tool.Grip = CFrame.Angles(0, 0, math.pi / 2)
	else
		handle.Shape = Enum.PartType.Ball
		handle.Size = Vector3.new(0.8, 0.8, 0.8)
		handle.Color = ROCK
		handle.Material = Enum.Material.Slate
	end
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	return tool
end

-- a thrown thing flies on its own little ballistic path (a raycast each frame, no
-- physics parts flying around): cheap, and it can't tunnel through people or walls
local flying = {}
local lastThrow = {}

local function shatter(at, velocity)
	for _ = 1, 6 do
		local s = Instance.new("Part")
		s.Size = Vector3.new(0.25, 0.08, 0.3)
		s.Color = BOTTLE
		s.Material = Enum.Material.Glass
		s.Transparency = 0.3
		s.CanCollide = true
		s.CanQuery = false
		s.CanTouch = false
		s.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		s.Parent = live
		s.AssemblyLinearVelocity = velocity * 0.15 + Vector3.new(math.random(-8, 8), math.random(4, 12), math.random(-8, 8))
		Debris:AddItem(s, 3)
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/glassbreak.wav"
	sound.Volume = 0.8
	sound.RollOffMaxDistance = 120
	local holder = Instance.new("Attachment")
	holder.WorldPosition = at
	holder.Parent = workspace.Terrain
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 3)
end

local function characterOf(part)
	local model = part:FindFirstAncestorOfClass("Model")
	while model and not model:FindFirstChildOfClass("Humanoid") do
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model")
	end
	return model
end

local function land(f, result)
	local at = result and result.Position or f.part.Position
	if f.kind == "Bottle" then
		f.part:Destroy()
		shatter(at, f.velocity)
	else
		-- the rock drops and rolls, then goes away
		f.part.Anchored = false
		f.part.CanCollide = true
		f.part.CFrame = CFrame.new(at + (result and result.Normal * 0.5 or Vector3.zero))
		f.part.AssemblyLinearVelocity = f.velocity * 0.25
		Debris:AddItem(f.part, 6)
	end
end

local function hitSomething(f, result)
	local part = result.Instance
	local model = characterOf(part)
	local dir = f.velocity.Unit
	if model and model ~= f.thrower.Character then
		local warEvent = ServerStorage:FindFirstChild("WarEvent")
		if warEvent then
			warEvent:Fire("Hit", f.thrower, model) -- credit for a down / kill (WarContracts)
		end
		local victim = Players:GetPlayerFromCharacter(model)
		if victim then
			local hurtHook = ServerStorage:FindFirstChild("HoodHurt")
			if hurtHook then
				hurtHook:Fire(victim, W("ThrowDamage", 10), dir, { FlingPower = 12, FlingUp = 0.15, SpinPower = 2, GetUpAfter = W("ThrowRagdollTime", 1.2) })
			end
			notify(f.thrower, f.kind == "Bottle" and "BOTTLED!" or "ROCKED!")
		elseif CollectionService:HasTag(model, "ShopNPC") then
			local npcHook = ServerStorage:FindFirstChild("NPCHit")
			if npcHook then
				npcHook:Fire(model, "Kick", Vector3.new(dir.X, 0, dir.Z).Unit, result.Position, f.thrower)
			end
		else
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hum:TakeDamage(W("ThrowDamage", 10))
			end
		end
		land(f, result)
		return true
	end
	-- windows give
	if BreakKit.KindOf(part) == "Glass" and BreakKit.IsBreakable(part) then
		BreakKit.Break(part, result.Position, f.velocity * 0.5)
		if f.kind == "Rock" then
			f.velocity *= 0.6 -- a rock keeps going
			return false
		end
		land(f, result)
		return true
	end
	land(f, result)
	return true
end

RunService.Heartbeat:Connect(function(dt)
	if next(flying) == nil then
		return
	end
	local gravity = Vector3.new(0, -workspace.Gravity * 0.6, 0)
	for f in flying do
		if not f.part.Parent or os.clock() - f.born > 5 then
			flying[f] = nil
			if f.part.Parent then
				f.part:Destroy()
			end
			continue
		end
		local from = f.part.Position
		f.velocity += gravity * dt
		local step = f.velocity * dt
		local result = workspace:Raycast(from, step, f.params)
		if result then
			if hitSomething(f, result) then
				flying[f] = nil
				continue
			end
			-- (went through a window: carry on from there)
			f.part.CFrame = CFrame.new(result.Position + f.velocity.Unit * 0.3)
		else
			f.part.CFrame = CFrame.new(from + step) * CFrame.Angles(os.clock() * 9, os.clock() * 7, 0)
		end
	end
end)

throwRemote.OnServerEvent:Connect(function(player, aim)
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local kind = tool and tool:GetAttribute("Throwable")
	local head = character and character:FindFirstChild("Head")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not kind or not head or not hum or hum.Health <= 0 or typeof(aim) ~= "Vector3" or aim ~= aim then
		return
	end
	if character:GetAttribute("Ragdolled") or character:GetAttribute("Downed") then
		return
	end
	if (lastThrow[player] or 0) + 0.6 > os.clock() then
		return
	end
	lastThrow[player] = os.clock()
	local origin = head.Position + Vector3.new(0, 0.3, 0)
	local offset = aim - origin
	if offset.Magnitude < 1 then
		return
	end
	-- an arc that lands near where you aimed (thrown up a little to cover the distance)
	local speed = W("ThrowSpeed", 75)
	local dist = math.min(offset.Magnitude, 160)
	local t = dist / speed
	local velocity = offset.Unit * speed + Vector3.new(0, 0.5 * workspace.Gravity * 0.6 * t, 0)
	local part = tool.Handle:Clone()
	part.Name = "Thrown" .. kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CFrame = CFrame.new(origin + offset.Unit * 1.5)
	part.Parent = live
	tool:Destroy() -- it's in the air now
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, live }
	flying[{ part = part, kind = kind, velocity = velocity, thrower = player, params = params, born = os.clock() }] = true
end)

------------------------------------------------------------------
-- Pickups
------------------------------------------------------------------

local Weapons = require(ReplicatedStorage:WaitForChild("Weapons"))
local gunDials = ReplicatedStorage:WaitForChild("GunDials")
local function G(name, default)
	local v = gunDials:GetAttribute(name)
	return v == nil and default or v
end

local PICKUP_LOOK = {
	Gun = { text = "GUN", color = Color3.fromRGB(60, 130, 255), action = "Take Gun" },
	Attachment = { text = "ATTACHMENT", color = Color3.fromRGB(60, 130, 255), action = "Take" },
	Bat = { text = "BAT", color = Color3.fromRGB(60, 130, 255), action = "Take Bat" },
	Rock = { text = "ROCK", color = Color3.fromRGB(60, 130, 255), action = "Take Rock" },
	Bottle = { text = "BOTTLE", color = Color3.fromRGB(60, 130, 255), action = "Take Bottle" },
}

local function give(player, kind, extra)
	if kind == "Rock" or kind == "Bottle" then
		makeThrowable(kind).Parent = player:FindFirstChildOfClass("Backpack")
		return true
	end
	local giveHook = ServerStorage:FindFirstChild("WarGive")
	return giveHook and giveHook:Invoke(player, kind, extra)
end

-- extra: which gun (a Weapons id) or which attachment
local function pickup(kind, position, extra)
	local look = table.clone(PICKUP_LOOK[kind])
	if kind == "Gun" and Weapons.Get(extra or "") then
		look.text = Weapons.Get(extra).Name:upper()
		look.action = "Take " .. Weapons.Get(extra).Name
	elseif kind == "Attachment" and Weapons.Attachments[extra or ""] then
		look.text = Weapons.Attachments[extra].Name:upper()
		look.action = "Take " .. Weapons.Attachments[extra].Name
	end
	local base = Instance.new("Part")
	base.Name = "WarPickup"
	base.Size = Vector3.new(2.4, 0.8, 1.6)
	base.Color = Color3.fromRGB(28, 34, 60)
	base.Material = Enum.Material.Fabric
	base.Anchored = true
	base.CanCollide = false
	base.CFrame = CFrame.new(position + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, math.random() * 6, 0)
	base:SetAttribute("Kind", kind)
	-- what's on it
	local item = Instance.new("Part")
	item.Name = "Item"
	item.Anchored = true
	item.CanCollide = false
	item.CanQuery = false
	if kind == "Gun" then
		item.Size = Vector3.new(1.4, 0.35, 0.9)
		item.Color = Color3.fromRGB(35, 35, 38)
		item.Material = Enum.Material.Metal
	elseif kind == "Bat" then
		item.Size = Vector3.new(3.2, 0.4, 0.4)
		item.Color = Color3.fromRGB(196, 150, 96)
		item.Material = Enum.Material.Wood
	elseif kind == "Attachment" then
		item.Size = Vector3.new(0.6, 0.35, 0.8)
		item.Color = Color3.fromRGB(30, 30, 34)
		item.Material = Enum.Material.Metal
	elseif kind == "Bottle" then
		item.Shape = Enum.PartType.Cylinder
		item.Size = Vector3.new(1.3, 0.45, 0.45)
		item.Color = BOTTLE
		item.Material = Enum.Material.Glass
		item.Transparency = 0.35
	else
		item.Shape = Enum.PartType.Ball
		item.Size = Vector3.new(0.9, 0.9, 0.9)
		item.Color = ROCK
		item.Material = Enum.Material.Slate
	end
	item.CFrame = base.CFrame * CFrame.new(0, 0.4 + item.Size.Y / 2, 0)
	item.Parent = base
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(80, 20)
	tag.StudsOffset = Vector3.new(0, 2.2, 0)
	tag.MaxDistance = 60
	tag.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = look.color
	label.BackgroundTransparency = 0.2
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = look.text
	label.Parent = tag
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)
	tag.Parent = base
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = look.action
	prompt.ObjectText = "Domino's gear"
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	local taken = false
	prompt.Triggered:Connect(function(player)
		if taken then
			return
		end
		if not dominos(player) then
			notify(player, "That's Domino's gear.")
			return
		end
		if give(player, kind, extra) then
			taken = true
			base:Destroy()
			notify(player, "Got: " .. look.text .. (kind == "Attachment" and "  (hold T with a gun out)" or ""))
		end
	end)
	base.Parent = live
	return base
end

-- spots out in the open: a ray from the sky that hits ground (not a roof) first
local function outdoorSpots(count, minGap)
	local list = {}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { live }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local map = workspace:FindFirstChild("Store")
	local function okSpot(hit)
		if not hit or hit.Normal.Y < 0.9 or hit.Position.Y > 7 or hit.Position.Y < -2 then
			return false -- a roof, a wall top, or a hole
		end
		local inst = hit.Instance
		if inst == workspace.Terrain then
			return true
		end
		if not map or not inst:IsDescendantOf(map) then
			return false
		end
		-- never a floor inside a building
		local name = inst.Name:lower()
		if name:find("floor") or name:find("carpet") or name:find("tile") then
			return false
		end
		return true
	end
	for _ = 1, count * 40 do
		if #list >= count then
			break
		end
		local x = math.random(-370, 640)
		local z = math.random(-290, 330)
		local hit = workspace:Raycast(Vector3.new(x, 160, z), Vector3.new(0, -200, 0), params)
		if okSpot(hit) then
			-- open sky above a few steps around it too (so not tucked under an awning)
			local open = true
			for _, d in { Vector3.new(3, 0, 0), Vector3.new(-3, 0, 0), Vector3.new(0, 0, 3), Vector3.new(0, 0, -3) } do
				local up = workspace:Raycast(hit.Position + d + Vector3.new(0, 1, 0), Vector3.new(0, 60, 0), params)
				if up then
					open = false
					break
				end
			end
			local far = true
			for _, other in list do
				if (other - hit.Position).Magnitude < minGap then
					far = false
					break
				end
			end
			if open and far then
				table.insert(list, hit.Position)
			end
		end
	end
	return list
end

------------------------------------------------------------------
-- Domino's carts and the pizzeria's bat crates
------------------------------------------------------------------

local DOMINOS_STALLS = {}
for _, x in { -379.5, -369.5 } do
	for _, z in { 114, 121, 128, 135 } do
		table.insert(DOMINOS_STALLS, Vector3.new(x, 0, z))
	end
end

local function parkCarts(count)
	local map = workspace:FindFirstChild("Store")
	local carts = map and map:FindFirstChild("GolfCarts")
	local template = carts and (carts:FindFirstChild("ParkedCart1") or carts:FindFirstChild("GolfCart"))
	if not template then
		return 0
	end
	local rot = template:GetPivot().Rotation
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = { live }
	local made = 0
	for i = 1, math.min(count, #DOMINOS_STALLS) do
		local stall = DOMINOS_STALLS[i]
		local hit = workspace:Raycast(Vector3.new(stall.X, 40, stall.Z), Vector3.new(0, -60, 0), ray)
		local groundY = hit and hit.Position.Y or 2.2
		local cart = template:Clone()
		cart.Name = "DominosCart" .. i
		cart:SetAttribute("WarTeam", "Dominos")
		cart:PivotTo(CFrame.new(stall.X, groundY + 2.3, stall.Z) * rot)
		cart.Parent = live
		made += 1
	end
	return made
end

local BAT_CRATE_SPOTS = { Vector3.new(800, 0, -12), Vector3.new(806, 0, -12), Vector3.new(794, 0, -12) }

local function batCrate(position, bats)
	local crate = Instance.new("Part")
	crate.Name = "BatCrate"
	crate.Size = Vector3.new(4, 2.4, 2.6)
	crate.Color = Color3.fromRGB(150, 110, 70)
	crate.Material = Enum.Material.WoodPlanks
	crate.Anchored = true
	crate.CFrame = CFrame.new(position + Vector3.new(0, 1.2, 0))
	local lid = Instance.new("Part")
	lid.Name = "Bats"
	lid.Size = Vector3.new(3.4, 0.4, 0.4)
	lid.Color = Color3.fromRGB(196, 150, 96)
	lid.Material = Enum.Material.Wood
	lid.Anchored = true
	lid.CanCollide = false
	lid.CFrame = crate.CFrame * CFrame.new(0, 1.4, 0) * CFrame.Angles(0, 0.3, 0)
	lid.Parent = crate
	crate:SetAttribute("Bats", bats)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = ("Take Bat (%d)"):format(bats)
	prompt.ObjectText = "Bat crate"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = crate
	prompt.Triggered:Connect(function(player)
		if dominos(player) then
			notify(player, "The pizzeria's bats. Not yours.")
			return
		end
		local left = crate:GetAttribute("Bats") or 0
		if left <= 0 then
			return
		end
		local character = player.Character
		local backpack = player:FindFirstChildOfClass("Backpack")
		for _, holder in { character, backpack } do
			for _, t in holder and holder:GetChildren() or {} do
				if t:IsA("Tool") and t:GetAttribute("Melee") == "Bat" then
					notify(player, "You've already got a bat.")
					return
				end
			end
		end
		if give(player, "Bat") then
			left -= 1
			crate:SetAttribute("Bats", left)
			prompt.ActionText = ("Take Bat (%d)"):format(left)
			if left <= 0 then
				prompt.Enabled = false
				lid:Destroy()
			end
		end
	end)
	crate.Parent = live
end

-- a bat the manager bought: once its crate is in storage it goes into a bat crate (StorageMover)
do
	local addBats = ServerStorage:FindFirstChild("WarAddBats") or Instance.new("BindableEvent")
	addBats.Name = "WarAddBats"
	addBats.Parent = ServerStorage
	addBats.Event:Connect(function(count)
		count = math.max(1, math.floor(tonumber(count) or 1))
		for _, crate in live:GetChildren() do
			if crate.Name == "BatCrate" then
				local left = (crate:GetAttribute("Bats") or 0) + count
				crate:SetAttribute("Bats", left)
				local prompt = crate:FindFirstChildOfClass("ProximityPrompt")
				if prompt then
					prompt.Enabled = true
					prompt.ActionText = ("Take Bat (%d)"):format(left)
				end
				return
			end
		end
		batCrate(Vector3.new(BAT_CRATE_SPOTS[1].X, 4.06, BAT_CRATE_SPOTS[1].Z), count)
	end)
end

------------------------------------------------------------------
-- The pizzeria's armory: a locker in the storage room. Guns and attachments bought on
-- PIZZANET land in it once their crate is stored (StorageMover -> WarArmory). Hold E to take
-- the next thing in it; the ammo shelf beside it hands out rounds from Stock > Ammo.
------------------------------------------------------------------

local ARMORY_AT = Vector3.new(810, 0, -14)
local armory = { items = {}, prompt = nil, part = nil }
local function armoryText()
	local nextItem = armory.items[1]
	if armory.prompt then
		armory.prompt.Enabled = nextItem ~= nil
		armory.prompt.ActionText = nextItem and ("Take %s (%d in locker)"):format(nextItem.name, #armory.items) or "Empty"
	end
end
local function buildArmory(position)
	local locker = Instance.new("Part")
	locker.Name = "ArmoryLocker"
	locker.Size = Vector3.new(3.4, 6, 1.6)
	locker.Color = Color3.fromRGB(70, 80, 70)
	locker.Material = Enum.Material.DiamondPlate
	locker.Anchored = true
	locker.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
	local sign = Instance.new("SurfaceGui")
	sign.Face = Enum.NormalId.Front
	sign.PixelsPerStud = 30
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0.25, 0)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 220, 120)
	t.Text = "ARMORY"
	t.Parent = sign
	sign.Parent = locker
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Armory"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = locker
	prompt.Triggered:Connect(function(player)
		if dominos(player) then
			notify(player, "The pizzeria's armory. Not yours.")
			return
		end
		local item = armory.items[1]
		if item and give(player, item.kind, item.key) then
			table.remove(armory.items, 1)
			notify(player, "Took the " .. item.name .. (item.kind == "Attachment" and "  (hold T with a gun out)" or ""))
			armoryText()
		end
	end)
	locker.Parent = live
	-- the ammo shelf next to it
	local shelf = Instance.new("Part")
	shelf.Name = "AmmoShelf"
	shelf.Size = Vector3.new(3, 2.4, 1.4)
	shelf.Color = Color3.fromRGB(90, 85, 60)
	shelf.Material = Enum.Material.WoodPlanks
	shelf.Anchored = true
	shelf.CFrame = CFrame.new(position + Vector3.new(-4.2, 1.2, 0))
	local ammoPrompt = Instance.new("ProximityPrompt")
	ammoPrompt.ObjectText = "Ammo shelf"
	ammoPrompt.HoldDuration = 0.5
	ammoPrompt.MaxActivationDistance = 7
	ammoPrompt.RequiresLineOfSight = false
	ammoPrompt.Parent = shelf
	local function stock()
		local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
		return shared and shared:FindFirstChild("Stock") and shared.Stock:FindFirstChild("Ammo")
	end
	local function shelfText()
		local s = stock()
		ammoPrompt.ActionText = ("Take Ammo (%d in stock)"):format(s and s.Value or 0)
	end
	shelfText()
	local s = stock()
	if s then
		s.Changed:Connect(shelfText)
	end
	ammoPrompt.Triggered:Connect(function(player)
		if dominos(player) then
			return
		end
		local st = stock()
		local n = math.min(G("ArmoryAmmoRounds", 30), st and st.Value or 0)
		if n <= 0 then
			notify(player, "No ammo in stock - the manager can order some.")
			return
		end
		if give(player, "Ammo", n) then
			st.Value -= n
			notify(player, ("+%d rounds"):format(n))
		end
	end)
	shelf.Parent = live
	armory.prompt = prompt
	armory.part = locker
	armoryText()
end
do
	local armoryHook = ServerStorage:FindFirstChild("WarArmory") or Instance.new("BindableEvent")
	armoryHook.Name = "WarArmory"
	armoryHook.Parent = ServerStorage
	armoryHook.Event:Connect(function(kind, key, name)
		if kind == "Gun" and Weapons.Get(key) or kind == "Attachment" and Weapons.Attachments[key] then
			table.insert(armory.items, { kind = kind, key = key, name = name or key })
			armoryText()
		end
	end)
end

------------------------------------------------------------------
-- Each shift
------------------------------------------------------------------

local function setUp()
	live:ClearAllChildren()
	table.clear(flying)
	table.clear(armory.items)
	local n = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InMatch") then
			n += 1
		end
	end
	n = math.max(n, 1)
	local want = amounts(n)
	local kinds, extras = {}, {}
	local weights = { Light = G("WeightLight", 50), Medium = G("WeightMedium", 35), Heavy = G("WeightHeavy", 15) }
	for _ = 1, want.guns do
		table.insert(kinds, "Gun")
		extras[#kinds] = Weapons.Random(weights)
	end
	local attIds = {}
	for id in Weapons.Attachments do
		table.insert(attIds, id)
	end
	for _ = 1, G("AttachmentPickups", 3) do
		table.insert(kinds, "Attachment")
		extras[#kinds] = attIds[math.random(#attIds)]
	end
	for _ = 1, want.bats do
		table.insert(kinds, "Bat")
	end
	for i = 1, want.throwables do
		table.insert(kinds, i % 2 == 1 and "Rock" or "Bottle")
	end
	local spots = outdoorSpots(#kinds, 30)
	for i, kind in kinds do
		if spots[i] then
			pickup(kind, spots[i], extras[i])
		end
	end
	local carts = parkCarts(want.carts)
	-- the pizzeria's bats: crates in the storage room, next to the ammo
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = { live }
	local pizzeria = n - math.floor(n / 2)
	for i = 1, math.min(W("PizzeriaBatCrates", 2), #BAT_CRATE_SPOTS) do
		local s = BAT_CRATE_SPOTS[i]
		local hit = workspace:Raycast(Vector3.new(s.X, 18, s.Z), Vector3.new(0, -30, 0), ray)
		batCrate(Vector3.new(s.X, hit and hit.Position.Y or 4, s.Z), math.max(2, math.ceil(pizzeria / W("PizzeriaBatCrates", 2)) + 1))
	end
	local lockerHit = workspace:Raycast(Vector3.new(ARMORY_AT.X, 18, ARMORY_AT.Z), Vector3.new(0, -30, 0), ray)
	buildArmory(Vector3.new(ARMORY_AT.X, lockerHit and lockerHit.Position.Y or 4, ARMORY_AT.Z))
	print(("[War] Arsenal for %d players: %d guns, %d bats, %d throwables (%d placed), %d carts"):format(n, want.guns, want.bats, want.throwables, math.min(#spots, #kinds), carts))
end

local lastPhase = gameState:GetAttribute("Phase")
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = gameState:GetAttribute("Phase")
	if phase == "Playing" and lastPhase ~= "Playing" then
		task.delay(0.5, setUp)
	elseif phase == "Lobby" then
		live:ClearAllChildren()
		table.clear(flying)
	end
	lastPhase = phase
end)

Players.PlayerRemoving:Connect(function(player)
	lastThrow[player] = nil
end)
