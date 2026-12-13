--[[
	HOOD GAME - the night shift (Script, goes in ServerScriptService)

	You don't need to edit this. Every number lives in ReplicatedStorage > HoodDials.

	The shift:
	  - Every in-game hour you have to hit the QUOTA: hand off enough packages.
	  - The Boss texts your phone at random times: a PICKUP (grab the package at a
	    house before it's gone) or a SALE (meet the buyer at a corner or alley).
	    You can text the Boss for work, or ask where the job is.
	  - Your NERVE drains all the time. Grabbing packages fills it back up.
	    Hit zero and you pass out (ragdolled for 15-50 seconds). The third time, it's over.
	  - Your SKINWALKER DOUBLE hunts you. It looks like you. It shows up far away and
	    creeps toward you, slowly at first, faster and faster as your nerve drains.
	    When it gets within 14 studs it CHARGES. Shoot it (it vanishes and comes back
	    from far away) or kick it to knock it down for a moment.
	  - Doors open with E, or kick them down (3 kicks). Windows smash.
]]

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local Money = require(game:GetService("ServerScriptService"):WaitForChild("Money"))
local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))

------------------------------------------------------------------
-- Dials
------------------------------------------------------------------

local DEFAULT_DIALS = {
	PlayerScale = 0.88, -- everyone's a bit smaller so doorways feel roomy (the double scales with you)
	-- "Pizza" = the pizza shop job (PizzaShift script runs it). "Packages" = the old timed pickups and sales
	JobMode = "Pizza",
	-- the shift
	HourLength = 240, -- real seconds per in-game hour (the lobby's round time sets how many hours); 4 min so there's time to explore
	Quota = 1, -- handoffs needed per hour, per player
	CashPerSale = 67,
	-- jobs
	JobGapMin = 6, -- seconds between the Boss's texts
	JobGapMax = 30,
	PickupTime = 91, -- seconds to grab a pickup before it's gone
	SaleTime = 91, -- seconds before a buyer gives up
	PackagesPerPickup = 2,
	JobMinDistance = 60, -- jobs are at least this far away, so you have to move
	JobMaxDistance = 220,
	AskCooldown = 2, -- seconds between "got any work?" texts
	-- nerve (off by default since the pizzeria update: no drain, no passing out, no meter)
	NerveOn = false,
	NerveDrain = 0.75, -- % per second (100% lasts a bit over 2 minutes)
	NervePerPickup = 45,
	NervePerSale = 10,
	PassOutMin = 15, -- seconds you're out cold
	PassOutMax = 50,
	WakeNerve = 40,
	-- the skinwalker
	StalkerDelay = 35, -- seconds into the shift before it shows up
	-- the build-up: early in each hour it hangs back and peeks around corners
	LurkMinDist = 60, -- how close it lurks by the end of the build-up (studs)
	LurkMaxDist = 120, -- how far back it lurks at the start of each hour
	BuildUpTime = 320,
	DoubleSpeedMult = 0.5, -- your own double creeps at this fraction of its old speed -- seconds into each hour before it stops hiding and closes in (sooner as your nerve drops)
	PeekChance = 0.25, -- chance per second it steps out from cover to peek at you
	SpawnDistanceMin = 170, -- it shows up this far away... (studs)
	SpawnDistanceMax = 230, -- ...up to this far, somewhere you're not looking
	CreepSpeedFull = 10, -- creeping speed while your nerve is full (a slow walk is 16)
	CreepSpeedEmpty = 20, -- creeping speed when your nerve is empty (it speeds up as nerve drains)
	ChargeRange = 14, -- once it's this close, it charges
	RushSpeed = 28, -- charging speed (you sprint at about 30)
	ChargeTime = 6, -- once it charges it doesn't stop for this many seconds, even if you get away
	CatchRange = 4.5,
	ViewAngle = 38, -- how wide your eyes are for "seeing" it (degrees from the centre of your screen)
	StunTime = 12, -- seconds it's gone after you shoot it (then it starts far away again)
	StaggerTime = 2.5, -- seconds a kick or bat hit knocks it down
	NoiseBoost = 1.6, -- kicking doors is loud: it creeps this much faster for a few seconds
	NoiseTime = 5,
	TeleportDistance = 320, -- you got THIS far ahead? it shows up far away again (SpawnDistance)
	-- doors
	DoorKicks = 3,
	-- PvP: players can shoot, kick and hit each other
	PvPBodyDamage = 20, -- 5 body shots take a full health bar
	PvPHeadshotDamage = 100, -- a headshot is a kill
	PvPKickDamage = 10,
	PvPKickGetUp = 2.5, -- seconds a kicked player stays down
	PvPMeleeDamage = 20, -- bats and chairs
	-- golf carts run people over
	CartHitMinSpeed = 12, -- slower than this and the cart just bumps you
	CartHitDamageMin = 15, -- damage at CartHitMinSpeed...
	CartHitDamageMax = 60, -- ...up to this at the cart's top speed
	CartHitCooldown = 1, -- seconds before the same cart hit can land on you again
	CartCrackSpeed = 24, -- 15 mph: this fast or faster and you hear bones crack (and it really hurts)
	CartCrackBonus = 20, -- extra damage on a crack hit
	-- kicks and swings hit anything in a box out in front of where you're looking
	KickReach = 7,
	KickWidth = 6,
	KickHeight = 6,
	KickAngle = 70, -- degrees: how wide the cone in front of you is
	-- a hit that would kill you in a fight puts you DOWN instead; someone can give you CPR
	ReviveTime = 6, -- seconds of holding E to bring someone back
	BleedOutTime = 30, -- seconds a downed player has before they die
	ReviveHealth = 35, -- % health you get back up with
}
local dials = ReplicatedStorage:FindFirstChild("HoodDials") or Instance.new("Configuration")
dials.Name = "HoodDials"
for name, default in DEFAULT_DIALS do
	if dials:GetAttribute(name) == nil then
		dials:SetAttribute(name, default)
	end
end
dials.Parent = ReplicatedStorage
local function V(name)
	local value = dials:GetAttribute(name)
	if value == nil then
		value = DEFAULT_DIALS[name]
	end
	return value
end

-- the shared game script runs in hood mode: no minions, no door prompts, 14-round pistol
local gameDials = ReplicatedStorage:WaitForChild("MinionDials")
for name, value in { HoodMode = 1, MagSize = 7, GunSpareAmmo = 7, GunsPerRound = 0, MagsPerRound = 2, BatsPerRound = 0, Intermission = 6 } do -- bats: bought from the manager's store
	gameDials:SetAttribute(name, value)
end

local SOUNDS = {
	Text = "rbxasset://sounds/electronicpingshort.wav",
	DoorHit = "rbxasset://sounds/action_jump_land.mp3",
	Grab = "rbxasset://sounds/action_get_up.mp3",
	Sale = "rbxasset://sounds/electronicpingshort.wav",
	Scream = "rbxasset://sounds/uuhhh.mp3",
	PassOut = "rbxasset://sounds/action_falling.mp3",
	CartHit = "rbxasset://sounds/action_jump_land.mp3",
	BoneCrack = "rbxassetid://9113546532",
	CartCrash = "rbxassetid://9116546593",
	BodyHit = "rbxassetid://9113569832",
}
local SOUND_PITCH = { Sale = 1.6, Scream = 0.35, DoorHit = 0.6, PassOut = 0.6, CartHit = 0.38, BoneCrack = 1, CartCrash = 1.1, BodyHit = 0.9 }
local SOUND_VOLUME = { BoneCrack = 2.5, CartCrash = 1.3, BodyHit = 1.5, CartHit = 1 } -- the crack is loud on purpose
local SOUND_RANGE = { BoneCrack = 220, CartCrash = 260 } -- studs you can hear it from
local sounds = ReplicatedStorage:FindFirstChild("HoodSounds") or Instance.new("Configuration")
sounds.Name = "HoodSounds"
for name, id in SOUNDS do
	if sounds:GetAttribute(name) == nil then
		sounds:SetAttribute(name, id)
		sounds:SetAttribute(name .. "Pitch", SOUND_PITCH[name] or 1)
	end
end
for name, volume in SOUND_VOLUME do
	if sounds:GetAttribute(name .. "Volume") == nil then
		sounds:SetAttribute(name .. "Volume", volume)
	end
end
for name, range in SOUND_RANGE do
	if sounds:GetAttribute(name .. "Range") == nil then
		sounds:SetAttribute(name .. "Range", range)
	end
end
sounds.Parent = ReplicatedStorage

------------------------------------------------------------------
-- Remotes and shared state
------------------------------------------------------------------

local function remote(name)
	local r = ReplicatedStorage:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = ReplicatedStorage
	end
	return r
end
local phoneRemote = remote("HoodPhone") -- server -> client: texts and jobs. client -> server: "Ask", "Where"
local hoodRemote = remote("HoodAction") -- client -> server: ("Look", cameraLookVector)
local fxRemote = remote("HoodFx") -- server -> client: ("Sound", name, position) ("PassOut", seconds) ("Eaten")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local actionRemote = ReplicatedStorage:WaitForChild("MinionAction")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")
local shotHook = ServerStorage:WaitForChild("ShotHit", 15)

local stalkersFolder = workspace:FindFirstChild("Stalkers") or Instance.new("Folder")
stalkersFolder.Name = "Stalkers"
stalkersFolder.Parent = workspace
local jobsFolder = workspace:FindFirstChild("HoodJobs") or Instance.new("Folder")
jobsFolder.Name = "HoodJobs"
jobsFolder.Parent = workspace

local function now()
	return workspace:GetServerTimeNow()
end
local function sound(name, position, player)
	if player then
		fxRemote:FireClient(player, "Sound", name, position)
	else
		fxRemote:FireAllClients("Sound", name, position)
	end
end
local function notify(player, text)
	notifyRemote:FireClient(player, text)
end
local function text(player, from, message)
	phoneRemote:FireClient(player, "Text", from, message)
	sound("Text", nil, player)
end

local function onShift()
	return gameState:GetAttribute("Phase") == "Playing" and gameState:GetAttribute("ShiftOn") == true
end

local function isUp(character)
	local humanoid = character and character.Parent and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and not character:GetAttribute("Eaten")
end

-- only the store map exists in the hood
gameState:GetAttributeChangedSignal("Map"):Connect(function()
	if gameState:GetAttribute("Map") ~= "Store" then
		gameState:SetAttribute("Map", "Store")
	end
end)
gameState:SetAttribute("Map", "Store")

local state = {} -- [player] = per-player shift data

local function newState(player)
	local s = {
		nerve = 100,
		strikes = 0,
		packages = 0,
		sold = 0,
		job = nil,
		nextJobAt = math.huge,
		lastAsk = -math.huge,
		anchorPos = nil,
		anchorAt = now(),
		boldUntil = 0,
		look = nil,
		stalker = nil,
	}
	state[player] = s
	return s
end

local function publish(player)
	local s = state[player]
	if not s then
		return
	end
	player:SetAttribute("Nerve", math.floor(s.nerve + 0.5))
	player:SetAttribute("Strikes", s.strikes)
	player:SetAttribute("Packages", s.packages)
	player:SetAttribute("SoldThisHour", s.sold)
end

------------------------------------------------------------------
-- Jobs: pickups and sales
------------------------------------------------------------------

local BUYERS = { "Tiny", "Nae", "Big Mike", "Shay", "Lil Ray", "Dre", "Keisha", "Smokey" }
local PICKUP_LINES = {
	"Pickup at %s. Don't take forever.",
	"Package waiting at %s. Move.",
	"Got one for you. %s. Clock's ticking.",
	"%s. Grab it and get out.",
}
local SALE_LINES = {
	"%s wants one. Meet at %s.",
	"%s is waiting at %s. Don't be late.",
	"Buyer: %s. Spot: %s. Go.",
}

local function map()
	return workspace:FindFirstChild("Store")
end

local function spotsTagged(tagName)
	local list = {}
	local m = map()
	for _, p in CollectionService:GetTagged(tagName) do
		if m and p:IsDescendantOf(m) then
			table.insert(list, p)
		end
	end
	return list
end

local function pickSpot(tagName, from)
	local list = spotsTagged(tagName)
	local good = {}
	for _, p in list do
		local d = (p.Position - from).Magnitude
		if d >= V("JobMinDistance") and d <= V("JobMaxDistance") then
			table.insert(good, p)
		end
	end
	if #good == 0 then
		good = list
	end
	return #good > 0 and good[math.random(#good)] or nil
end

local function clearJob(player)
	local s = state[player]
	if s and s.job then
		if s.job.marker then
			s.job.marker:Destroy()
		end
		s.job = nil
		phoneRemote:FireClient(player, "JobClear")
	end
end

local function sendJob(player)
	local s = state[player]
	local job = s and s.job
	if job then
		phoneRemote:FireClient(player, "Job", job.kind, job.place, job.position, job.expires)
	end
end

local function scheduleNext(player, minGap, maxGap)
	local s = state[player]
	if s then
		s.nextJobAt = now() + math.random(minGap or V("JobGapMin"), maxGap or V("JobGapMax"))
	end
end

local function makeBag(position)
	local bag = Instance.new("Part")
	bag.Name = "Package"
	bag.Size = Vector3.new(2.2, 1.2, 1.4)
	bag.Color = Color3.fromRGB(30, 30, 34)
	bag.Material = Enum.Material.Fabric
	bag.Anchored = true
	bag.CanCollide = false
	bag.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local strap = Instance.new("Part")
	strap.Name = "Strap"
	strap.Size = Vector3.new(0.2, 0.7, 1.45)
	strap.Color = Color3.fromRGB(160, 30, 30)
	strap.Anchored, strap.CanCollide, strap.CanQuery = true, false, false
	strap.CFrame = bag.CFrame * CFrame.new(0, 0.3, 0)
	strap.Parent = bag
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 80, 80)
	glow.Range = 6
	glow.Brightness = 0.6
	glow.Parent = bag
	return bag
end

local function makeBuyer(position, name)
	local model = Instance.new("Model")
	model.Name = "Buyer " .. name
	local hoodie = Color3.fromRGB(math.random(25, 70), math.random(25, 70), math.random(25, 80))
	local function p(n, size, cf, color, material)
		local part = Instance.new("Part")
		part.Name = n
		part.Size = size
		part.CFrame = cf
		part.Color = color
		part.Material = material or Enum.Material.Fabric
		part.Anchored = true
		part.CanCollide = false
		part.Parent = model
		return part
	end
	local base = CFrame.new(position) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	p("Legs", Vector3.new(1.8, 2.6, 1), base * CFrame.new(0, 1.3, 0), Color3.fromRGB(30, 30, 40), Enum.Material.Fabric)
	local body = p("Hoodie", Vector3.new(2.2, 2.4, 1.2), base * CFrame.new(0, 3.8, 0), hoodie)
	p("Hood", Vector3.new(1.4, 1.5, 1.4), base * CFrame.new(0, 5.7, 0.05), hoodie)
	p("Face", Vector3.new(1, 0.9, 0.1), base * CFrame.new(0, 5.6, -0.66), Color3.fromRGB(10, 10, 12), Enum.Material.SmoothPlastic)
	model.PrimaryPart = body
	model.Parent = jobsFolder
	return model, body
end

local function startJob(player, kind)
	local s = state[player]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not s or not root or s.job then
		return
	end
	local spot = pickSpot(kind == "Pickup" and "StashSpot" or "DropSpot", root.Position)
	if not spot then
		warn("[Hood] No " .. (kind == "Pickup" and "StashSpot" or "DropSpot") .. " parts on the map - run the HoodMap script")
		return
	end
	local place = spot:GetAttribute("Place") or "the spot"
	local duration = kind == "Pickup" and V("PickupTime") or V("SaleTime")
	local job = { kind = kind, place = place, position = spot.Position, expires = now() + duration }
	local prompt = Instance.new("ProximityPrompt")
	prompt.HoldDuration = kind == "Pickup" and 1 or 1.5
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow -- never hidden behind a pillow's search prompt
	prompt.UIOffset = Vector2.new(0, 60)
	if kind == "Pickup" then
		local bag = makeBag(spot.Position)
		bag.Parent = jobsFolder
		prompt.ActionText = "Grab"
		prompt.ObjectText = "Package"
		prompt.Parent = bag
		job.marker = bag
		text(player, "Boss", PICKUP_LINES[math.random(#PICKUP_LINES)]:format(place))
	else
		local buyer = BUYERS[math.random(#BUYERS)]
		local model, body = makeBuyer(spot.Position - Vector3.new(0, 0.5, 0), buyer)
		prompt.ActionText = "Hand off"
		prompt.ObjectText = buyer
		prompt.Parent = body
		job.marker = model
		job.buyer = buyer
		text(player, "Boss", SALE_LINES[math.random(#SALE_LINES)]:format(buyer, place))
	end
	s.job = job
	sendJob(player)
	prompt.Triggered:Connect(function(who)
		if who ~= player or s.job ~= job or not onShift() or not isUp(player.Character) then
			if who ~= player then
				notify(who, "That's not your job.")
			end
			return
		end
		if kind == "Pickup" then
			s.packages += V("PackagesPerPickup")
			s.nerve = math.min(100, s.nerve + V("NervePerPickup"))
			sound("Grab", job.position, player)
			clearJob(player)
			text(player, "Boss", ("Good. You're holding %d. Buyers are coming."):format(s.packages))
			scheduleNext(player, 4, 9)
		else
			if s.packages <= 0 then
				notify(player, "You've got nothing to hand off. Get a pickup first.")
				return
			end
			s.packages -= 1
			s.sold += 1
			s.nerve = math.min(100, s.nerve + V("NervePerSale"))
			Money.Give(player, V("CashPerSale"))
			gameState:SetAttribute("Sold", (gameState:GetAttribute("Sold") or 0) + 1)
			sound("Sale", job.position, player)
			clearJob(player)
			phoneRemote:FireClient(player, "Text", job.buyer, "appreciate you.")
			scheduleNext(player, 5, 12)
		end
		publish(player)
	end)
end

local function updateJobs(player, s)
	if V("JobMode") == "Pizza" then
		return -- the pizza shop hands out the work (ServerScriptService > PizzaShift)
	end
	local t = now()
	if s.job then
		if t > s.job.expires then
			local kind = s.job.kind
			clearJob(player)
			text(player, "Boss", kind == "Pickup" and "Too slow. Somebody else got it." or "Buyer walked. Don't make me look bad.")
			scheduleNext(player)
		end
		return
	end
	if t >= s.nextJobAt then
		startJob(player, s.packages > 0 and "Sale" or "Pickup")
	end
end

-- the pizza shop pays out through here: cash, nerve, and Boss pizzas count toward the quota
local rewardHook = ServerStorage:FindFirstChild("HoodReward") or Instance.new("BindableEvent")
rewardHook.Name = "HoodReward"
rewardHook.Parent = ServerStorage
rewardHook.Event:Connect(function(player, cash, nerve, bossDelivered)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	if cash and cash ~= 0 then
		Money.Give(player, cash) -- wages and pay go to the wallet
	end
	local s = state[player]
	if s then
		s.nerve = math.clamp(s.nerve + (nerve or 0), 0, 100)
		if bossDelivered then
			s.sold += 1
		end
		publish(player)
	end
	if bossDelivered and onShift() then
		gameState:SetAttribute("Sold", (gameState:GetAttribute("Sold") or 0) + 1)
	end
end)

phoneRemote.OnServerEvent:Connect(function(player, action)
	local s = state[player]
	if not s or not onShift() then
		phoneRemote:FireClient(player, "Text", "Boss", "Shift hasn't started. Be ready.")
		return
	end
	if V("JobMode") == "Pizza" then
		text(player, "Boss", "Check the order board. Get those pizzas out.")
		return
	end
	if action == "Ask" then
		if s.job then
			text(player, "Boss", "You already got a job. Handle it.")
			sendJob(player)
		elseif now() - s.lastAsk < V("AskCooldown") then
			text(player, "Boss", "Stop blowing up my phone.")
		else
			s.lastAsk = now()
			startJob(player, s.packages > 0 and "Sale" or "Pickup") -- the job lands right away
		end
	elseif action == "Where" then
		if s.job then
			text(player, "Boss", ("%s. I already told you."):format(s.job.place))
			sendJob(player)
		else
			text(player, "Boss", "Nothing right now. Keep moving.")
		end
	end
end)

------------------------------------------------------------------
-- The skinwalker double
------------------------------------------------------------------

local function headOf(model)
	return model and model:FindFirstChild("Head")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

-- can this player see this point right now? (in front of their eyes, nothing in the way)
local function canSee(player, s, point, ignoreModel)
	local character = player.Character
	local head = headOf(character)
	if not head then
		return false
	end
	local look = s.look or head.CFrame.LookVector
	local to = point - head.Position
	local dist = to.Magnitude
	if dist > 160 then
		return false -- lost in the fog
	end
	if dist < 3 then
		return true
	end
	if look:Dot(to.Unit) < math.cos(math.rad(V("ViewAngle"))) then
		return false
	end
	rayParams.FilterDescendantsInstances = { character, stalkersFolder, jobsFolder, workspace:FindFirstChild("Debris"), ignoreModel }
	local hit = workspace:Raycast(head.Position, to, rayParams)
	return hit == nil or (hit.Position - point).Magnitude < 1.5
end

local function groundAt(position)
	rayParams.FilterDescendantsInstances = { stalkersFolder, jobsFolder }
	local hit = workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -80, 0), rayParams)
	return hit and hit.Position
end

local farSpot -- defined further down

-- a spot near the player that the player can't see
local function hiddenSpot(player, s, around, radius, count)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bestScore
	for _ = 1, count or 16 do
		local a = math.random() * math.pi * 2
		local r = radius * (0.7 + math.random() * 0.6)
		local candidate = groundAt(around + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		if candidate then
			local eye = candidate + Vector3.new(0, 4.5, 0)
			if not canSee(player, s, eye) then
				local score = (candidate - root.Position).Magnitude
				if not bestScore or score < bestScore then
					best, bestScore = candidate, score
				end
			end
		end
	end
	return best
end

local function playerLook(player, s)
	local head = headOf(player.Character)
	return s.look or (head and head.CFrame.LookVector) or Vector3.zAxis
end

local function loadAnims(stalker, character)
	local humanoid = stalker:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid))
	local animate = character and character:FindFirstChild("Animate")
	local tracks = {}
	if not animator or not animate then
		return tracks
	end
	-- it moves exactly like you, because it uses your own animations
	for key, path in { walk = { "walk", "WalkAnim" }, run = { "run", "RunAnim" }, idle = { "idle", "Animation1" } } do
		local holder = animate:FindFirstChild(path[1])
		local anim = holder and holder:FindFirstChild(path[2])
		if anim and anim:IsA("Animation") then
			local ok, track = pcall(animator.LoadAnimation, animator, anim)
			if ok then
				track.Looped = true
				tracks[key] = track
			end
		end
	end
	return tracks
end

local function buildStalker(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local ok, desc = pcall(humanoid.GetAppliedDescription, humanoid)
	if not ok or not desc then
		desc = Instance.new("HumanoidDescription")
	end
	desc.HeightScale = (desc.HeightScale or 1) * 1.12 -- just a little too tall
	desc.WidthScale = (desc.WidthScale or 1) * 0.92
	local okModel, stalker = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not okModel or not stalker then
		warn("[Hood] Couldn't build the skinwalker: " .. tostring(stalker))
		return nil
	end
	stalker.Name = player.DisplayName
	pcall(stalker.ScaleTo, stalker, V("PlayerScale")) -- same scale as the players, so it stays just a bit too tall
	local sh = stalker:FindFirstChildOfClass("Humanoid")
	sh.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	sh.BreakJointsOnDeath = false
	sh.MaxHealth = 1e6
	sh.Health = 1e6
	stalker:SetAttribute("Stalker", true)
	stalker:SetAttribute("Owner", player.UserId)
	-- dead white eyes
	local head = headOf(stalker)
	if head then
		for _, side in { -1, 1 } do
			local eye = Instance.new("Part")
			eye.Name = "Eye"
			eye.Shape = Enum.PartType.Ball
			eye.Size = Vector3.one * head.Size.X * 0.16
			eye.Color = Color3.fromRGB(235, 240, 255)
			eye.Material = Enum.Material.Neon
			eye.CanCollide, eye.CanQuery, eye.CanTouch, eye.Massless = false, false, false, true
			eye.CFrame = head.CFrame * CFrame.new(side * head.Size.X * 0.2, head.Size.Y * 0.08, -head.Size.Z * 0.48)
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = head, eye
			weld.Parent = eye
			eye.Parent = stalker
		end
		local face = head:FindFirstChildOfClass("Decal")
		if face then
			face.Transparency = 0.6
		end
	end
	for _, d in stalker:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = true
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	return stalker
end

local stalkerOf = {} -- [stalker model] = player

local function despawnStalker(player)
	local s = state[player]
	if s and s.stalker then
		stalkerOf[s.stalker.model] = nil
		s.stalker.model:Destroy()
		s.stalker = nil
	end
end

-- the map's walkable area (the town's edge walls), so it never spawns off the world
local function mapBounds()
	local m = map()
	local edges = m and m:FindFirstChild("Edges")
	if not edges then
		return nil
	end
	local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
	for _, wall in edges:GetChildren() do
		if wall:IsA("BasePart") then
			lo = lo:Min(wall.Position)
			hi = hi:Max(wall.Position)
		end
	end
	return lo + Vector3.new(8, 0, 8), hi - Vector3.new(8, 0, 8)
end

-- doubles never appear indoors: they have to find their own way in
local roofParams = RaycastParams.new()
local function underRoof(spot)
	local m = map()
	local shop = m and m:FindFirstChild("Work at a  Pizza Place Building")
	if not shop then
		return false
	end
	roofParams.FilterType = Enum.RaycastFilterType.Include
	roofParams.FilterDescendantsInstances = { shop }
	return workspace:Raycast(spot + Vector3.new(0, 2, 0), Vector3.new(0, 40, 0), roofParams) ~= nil
end

-- a spot far away from the player (behind them if possible), on the ground, out of sight
farSpot = function(player, s)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local lo, hi = mapBounds()
	local look = playerLook(player, s) * Vector3.new(1, 0, 1)
	look = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
	local backAngle = math.atan2(-look.Z, -look.X)
	local fallback
	for attempt = 1, 40 do
		-- start behind the player, widen the search the more tries fail
		local spread = math.rad(40 + attempt * 6)
		local a = backAngle + (math.random() * 2 - 1) * spread
		local r = V("SpawnDistanceMin") + math.random() * (V("SpawnDistanceMax") - V("SpawnDistanceMin"))
		local flat = root.Position + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if lo and (flat.X < lo.X or flat.X > hi.X or flat.Z < lo.Z or flat.Z > hi.Z) then
			continue
		end
		local ground = groundAt(Vector3.new(flat.X, 60, flat.Z) - Vector3.new(0, 6, 0))
		if ground and ground.Y < root.Position.Y + 6 and not underRoof(ground) then
			if not canSee(player, s, ground + Vector3.new(0, 4.5, 0)) then
				return ground
			end
			fallback = fallback or ground
		end
	end
	return fallback
end

local function spawnStalker(player, s, near)
	despawnStalker(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local model = buildStalker(player)
	if not model then
		return
	end
	local spot
	if near then
		spot = hiddenSpot(player, s, near, 20, 30) or groundAt(near)
		if spot and underRoof(spot) then
			spot = farSpot(player, s)
		end
	else
		spot = farSpot(player, s)
	end
	spot = spot or groundAt(root.Position - playerLook(player, s) * 60) or (root.Position + Vector3.new(60, 0, 0))
	model:PivotTo(CFrame.new(spot + Vector3.new(0, 4, 0), root.Position * Vector3.new(1, 0, 1) + Vector3.new(0, spot.Y + 4, 0)))
	model.Parent = stalkersFolder
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			pcall(d.SetNetworkOwner, d, nil)
		end
	end
	local stalker = {
		model = model,
		humanoid = model:FindFirstChildOfClass("Humanoid"),
		root = model:FindFirstChild("HumanoidRootPart"),
		tracks = loadAnims(model, player.Character),
		mode = "Lurk",
		modeUntil = 0,
		seenFor = 0,
		target = nil,
		waypoints = nil,
		wpIndex = 0,
		nextPlan = 0,
		stuckSince = now(),
		lastPos = spot,
		downUntil = 0,
	}
	s.stalker = stalker
	stalkerOf[model] = player
end

local function setAnim(stalker, speed)
	local tracks = stalker.tracks
	local want = speed < 1 and "idle" or (speed > 18 and tracks.run and "run" or "walk")
	if stalker.anim ~= want then
		if stalker.anim and tracks[stalker.anim] then
			tracks[stalker.anim]:Stop(0.2)
		end
		if tracks[want] then
			tracks[want]:Play(0.2)
		end
		stalker.anim = want
	end
	local track = tracks[want]
	if track and want ~= "idle" then
		track:AdjustSpeed(want == "walk" and speed / 16 * 0.8 or speed / 24) -- a little too slow and stiff
	end
end

local function eat(player, s)
	local character = player.Character
	local stalker = s.stalker
	if not character or not stalker or character:GetAttribute("Eaten") then
		return
	end
	character:SetAttribute("Eaten", true)
	gameState:SetAttribute("HoodText", player.DisplayName .. " got eaten by their double.")
	clearJob(player)
	fxRemote:FireClient(player, "Eaten")
	sound("Scream", stalker.root.Position)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
		end
	end
	stalker.mode = "Eating"
	stalker.root.Anchored = true
	local head = headOf(stalker.model)
	task.spawn(function()
		local start = character:GetPivot()
		local startScale = character:GetScale()
		for i = 1, 16 do
			if not character.Parent or not head or not head.Parent then
				break
			end
			local t = i / 16
			character:PivotTo(start:Lerp(head.CFrame, t))
			pcall(character.ScaleTo, character, math.max(startScale * (1 - t * 0.95), 0.05))
			task.wait(0.04)
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = 0
		end
		task.wait(0.2)
		character:Destroy()
		task.wait(2)
		despawnStalker(player)
	end)
end

local function knockDown(player, s, direction, seconds, vanish)
	local stalker = s.stalker
	if not stalker or stalker.mode == "Down" or stalker.mode == "Eating" then
		return
	end
	stalker.mode = "Down"
	stalker.downUntil = now() + seconds
	stalker.waypoints = nil
	RagdollKit.Ragdoll(stalker.model, { FlingPower = 30, FlingUp = 0.3, SpinPower = 6, GetUpAfter = vanish and 0 or seconds }, direction)
	sound("Scream", stalker.root.Position)
	if vanish then
		-- shot: it drops, then it's simply gone... for now
		task.delay(1.6, function()
			if s.stalker == stalker then
				despawnStalker(player)
				s.respawnAt = now() + V("StunTime")
			end
		end)
	end
end

-- how fast it creeps right now: slow while your nerve is full, faster and faster as it drains
local function creepSpeed(s)
	local nerve = math.clamp(s.nerve or 100, 0, 100)
	local drained = 1 - nerve / 100
	if not V("NerveOn") then
		-- no nerve meter: it just gets faster as the hour wears on
		local left = (gameState:GetAttribute("HourEndsAt") or now()) - now()
		drained = math.clamp(1 - left / V("HourLength"), 0, 1)
	end
	local speed = (V("CreepSpeedFull") + (V("CreepSpeedEmpty") - V("CreepSpeedFull")) * drained) * V("DoubleSpeedMult")
	if now() < (s.noiseUntil or 0) then
		speed *= V("NoiseBoost")
	end
	return speed
end

-- 0 at the start of the hour, 1 once the build-up is over (low nerve speeds it up)
local function buildUp(s)
	local hourLeft = (gameState:GetAttribute("HourEndsAt") or now()) - now()
	local elapsed = V("HourLength") - hourLeft
	local nerve = math.clamp(s.nerve or 100, 0, 100)
	return math.clamp(math.max(elapsed / V("BuildUpTime"), V("NerveOn") and 1 - nerve / 100 or 0), 0, 1)
end

-- the build-up: keep its distance, slip between cover, peek around corners, duck when seen.
-- Returns true if it decided where to go this tick.
local function lurk(player, s, stalker, dist, heat)
	local t = now()
	local humanoid = stalker.humanoid
	local pos = stalker.root.Position
	local head = headOf(stalker.model) or stalker.root
	local seen = canSee(player, s, head.Position, stalker.model)
	local hold = V("LurkMaxDist") - (V("LurkMaxDist") - V("LurkMinDist")) * heat
	humanoid.WalkSpeed = creepSpeed(s) * 0.85
	local state = stalker.lurkState or "Hide"
	if state == "Peek" then
		-- stepped half out where you can see it... once you've noticed, it slips back
		if seen then
			stalker.seenSince = stalker.seenSince or t
		end
		if (stalker.seenSince and t - stalker.seenSince > 1.1) or t > (stalker.peekUntil or 0) then
			state = "Duck"
			stalker.duckTo = hiddenSpot(player, s, pos, 10, 16) or stalker.hideFrom
			stalker.duckUntil = t + 4
		else
			humanoid:MoveTo(stalker.peekTo)
		end
	end
	if state == "Duck" then
		if not stalker.duckTo or t > stalker.duckUntil or (stalker.duckTo - pos).Magnitude < 3 then
			state = "Hide"
			stalker.peekCooldown = t + 4 + math.random() * 4
		else
			humanoid:MoveTo(stalker.duckTo)
		end
	end
	if state == "Hide" then
		stalker.seenSince = nil
		if seen then
			-- caught in the open: get out of sight
			state = "Duck"
			stalker.duckTo = hiddenSpot(player, s, pos, 12, 16)
			stalker.duckUntil = t + 4
			if stalker.duckTo then
				humanoid:MoveTo(stalker.duckTo)
			end
		elseif dist > hold + 10 then
			stalker.lurkState = "Hide"
			return false -- unseen and too far back: creep closer (normal route)
		elseif t > (stalker.peekCooldown or 0) and math.random() < V("PeekChance") * 0.15 then
			-- find a spot just around the corner where you'd be able to see it
			for _ = 1, 12 do
				local a = math.random() * math.pi * 2
				local r = 5 + math.random() * 6
				local spot = groundAt(pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
				if spot and canSee(player, s, spot + Vector3.new(0, 4.5, 0), stalker.model) then
					state = "Peek"
					stalker.hideFrom = pos
					stalker.peekTo = spot
					stalker.peekUntil = t + 7
					humanoid:MoveTo(spot)
					break
				end
			end
			stalker.peekCooldown = t + 3
		else
			humanoid:MoveTo(pos) -- wait in cover
		end
	end
	stalker.lurkState = state
	return true
end

-- what the stalker does each tick
local function thinkStalker(player, s, dt)
	local stalker = s.stalker
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not stalker or not stalker.model.Parent or not root or not stalker.root then
		return
	end
	if stalker.mode == "Eating" then
		return
	end
	local t = now()
	if stalker.mode == "Down" then
		if t < stalker.downUntil then
			return
		end
		stalker.mode = "Creep" -- gets back up and keeps coming
		stalker.waypoints = nil
	end
	local pos = stalker.root.Position
	local dist = (root.Position - pos).Magnitude

	-- you got way ahead of it: it turns up far away again (never closer than SpawnDistanceMin)
	if dist > V("TeleportDistance") and stalker.mode ~= "Charge" then
		local spot = farSpot(player, s)
		if spot then
			stalker.model:PivotTo(CFrame.new(spot + Vector3.new(0, 4, 0)))
			stalker.waypoints = nil
			return
		end
	end

	-- caught you
	if dist < V("CatchRange") then
		eat(player, s)
		return
	end

	-- close enough: it stops creeping and CHARGES
	if stalker.mode ~= "Charge" and dist <= V("ChargeRange") then
		stalker.mode = "Charge"
		stalker.chargeUntil = t + V("ChargeTime")
		stalker.waypoints = nil
		stalker.nextPlan = 0
		fxRemote:FireClient(player, "Charge")
		sound("Scream", pos)
	elseif stalker.mode == "Charge" and t > (stalker.chargeUntil or 0) and dist > V("ChargeRange") then
		stalker.mode = "Creep" -- you got away... for now
		stalker.waypoints = nil
	elseif stalker.mode ~= "Charge" then
		stalker.mode = "Creep"
	end

	if RagdollKit.IsRagdolled(stalker.model) then
		return
	end
	-- the build-up: it hangs back and peeks before it really comes for you
	if stalker.mode ~= "Charge" then
		local heat = buildUp(s)
		if heat >= 1 and not stalker.bold then
			stalker.bold = true
			stalker.lurkState = nil
			fxRemote:FireClient(player, "Bold")
		elseif heat < 0.9 then
			stalker.bold = nil
		end
		-- even after the build-up it waits for its moment: you're not looking, and you're
		-- alone or busy (carrying something, giving CPR)
		local moment = false
		if heat >= 1 then
			local head = headOf(stalker.model) or stalker.root
			local busy = character:GetAttribute("Carry") ~= nil or character:GetAttribute("GivingCPR") ~= nil
			local alone = true
			for _, other in Players:GetPlayers() do
				local oc = other ~= player and other.Character
				local orp = oc and oc:FindFirstChild("HumanoidRootPart")
				if orp and (orp.Position - root.Position).Magnitude < 35 then
					alone = false
				end
			end
			moment = not canSee(player, s, head.Position, stalker.model) and (alone or busy)
		end
		if (heat < 1 or not moment) and lurk(player, s, stalker, dist, math.min(heat, 1)) then
			setAnim(stalker, stalker.root.AssemblyLinearVelocity.Magnitude)
			return
		end
	end

	local speed = stalker.mode == "Charge" and V("RushSpeed") or creepSpeed(s)
	local goal = root.Position

	local humanoid = stalker.humanoid
	humanoid.WalkSpeed = speed
	-- straight line if it's clear, otherwise plan a route
	rayParams.FilterDescendantsInstances = { stalkersFolder, character, jobsFolder }
	local flat = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
	local clear = flat.Magnitude < 1 or not workspace:Raycast(pos, flat, rayParams)
	if clear then
		stalker.waypoints = nil
		humanoid:MoveTo(goal)
	else
		-- re-plan every so often, since you keep moving
		if t > stalker.nextPlan then
			stalker.nextPlan = t + (stalker.mode == "Charge" and 1 or 1.5) -- (pathfinding at most once a second)
			local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 6, AgentCanJump = true, Costs = { Door = 2, Window = 6 } })
			local ok = pcall(path.ComputeAsync, path, pos, goal)
			if ok and path.Status == Enum.PathStatus.Success then
				stalker.waypoints = path:GetWaypoints()
				stalker.wpIndex = 2
			end
		end
		local wps = stalker.waypoints
		if wps and wps[stalker.wpIndex] then
			local wp = wps[stalker.wpIndex]
			humanoid:MoveTo(wp.Position)
			if wp.Action == Enum.PathWaypointAction.Jump then
				humanoid.Jump = true
			end
			if (wp.Position - pos).Magnitude < 4 then
				stalker.wpIndex += 1
			end
		else
			humanoid:MoveTo(goal)
		end
	end
	-- stuck against something breakable (a door, a window)? it shoves through
	if (pos - stalker.lastPos).Magnitude > 1 then
		stalker.lastPos, stalker.stuckSince = pos, t
	elseif t - stalker.stuckSince > (stalker.mode == "Charge" and 0.8 or 2.5) then
		stalker.stuckSince = t
		local dir = flat.Magnitude > 0 and flat.Unit or stalker.root.CFrame.LookVector
		local hit = workspace:Raycast(pos, dir * 5, rayParams)
		if hit and BreakKit.IsBreakable(hit.Instance) then
			BreakKit.Break(hit.Instance, hit.Position, dir * 40)
		else
			stalker.waypoints = nil
			stalker.nextPlan = 0
		end
	end
	setAnim(stalker, stalker.root.AssemblyLinearVelocity.Magnitude)
end

------------------------------------------------------------------
-- Getting hit: bullets, kicks and bats
------------------------------------------------------------------

local function stalkerFromPart(part)
	local model = part and part:FindFirstAncestorOfClass("Model")
	while model and not stalkerOf[model] do
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model")
	end
	return model, model and stalkerOf[model]
end

-- PvP: which other player (if any) does this part belong to?
local function victimOf(part, attacker)
	local model = part and part:FindFirstAncestorOfClass("Model")
	while model and not Players:GetPlayerFromCharacter(model) do
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model")
	end
	local victim = model and Players:GetPlayerFromCharacter(model)
	if not victim or victim == attacker then
		return nil -- you can never hurt yourself
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or model:GetAttribute("Eaten") then
		return nil
	end
	return victim, model, humanoid
end
-- the head, or anything worn on it (hats, hair, masks)
local function isHeadPart(part, character)
	if part.Name == "Head" then
		return true
	end
	local accessory = part:FindFirstAncestorOfClass("Accessory")
	if accessory then
		local handle = accessory:FindFirstChild("Handle")
		local weld = handle and handle:FindFirstChildWhichIsA("JointInstance")
		if weld and (weld.Part0 == character:FindFirstChild("Head") or weld.Part1 == character:FindFirstChild("Head")) then
			return true
		end
		local rigid = handle and handle:FindFirstChildWhichIsA("RigidConstraint")
		local attach = rigid and (rigid.Attachment1 or rigid.Attachment0)
		if attach and attach.Parent and attach.Parent.Name == "Head" then
			return true
		end
		for _, a in (handle and handle:GetChildren() or {}) do
			if a:IsA("Attachment") and (a.Name:find("Hat") or a.Name:find("Hair") or a.Name:find("Face")) then
				return true
			end
		end
	end
	return false
end

------------------------------------------------------------------
-- Downed and CPR: a fight hit that would kill you drops you instead.
-- Anyone else can hold E on you to give CPR. Nobody comes: you bleed out.
-- (Getting eaten by your double is still instant.)
------------------------------------------------------------------

local downed = {} -- [victim player] = { model, humanoid, endsAt, prompt, board, timer, reviver, reviveStart, reviverPos }
local lastHurtAt = {} -- [player] = when they last took a hit (a hit stops them giving CPR)
local DOWNED_RAGDOLL = { FlingPower = 0, FlingUp = 0, SpinPower = 0, GetUpAfter = 0, Floppiness = 0.8, Bounciness = 0, Heaviness = 2 }

local function isDowned(character)
	return character ~= nil and character:GetAttribute("Downed") == true
end
local function torsoOf(model)
	return model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
end

-- knock someone over, or (already on the ground) shove the body; their own computer moves it
local function knock(model, throw, direction)
	if not throw then
		return
	end
	if RagdollKit.IsRagdolled(model) then
		local flat = direction and Vector3.new(direction.X, 0, direction.Z) or Vector3.zero
		flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.zero
		local up = throw.FlingUp or 0.2
		local push = (flat * (1 - up) + Vector3.yAxis * up) * (throw.FlingPower or 20)
		model:SetAttribute("RagdollHit", push + Vector3.new(0, math.random() * 0.01, 0)) -- RagdollClient applies it
	else
		RagdollKit.Ragdoll(model, throw, direction)
	end
end

local function stopCPR(info)
	local reviver = info.reviver
	info.reviver = nil
	info.cancel = nil
	if info.model.Parent then
		info.model:SetAttribute("ReviveStart", nil)
		info.model:SetAttribute("RevivedBy", nil)
	end
	if reviver and reviver.Character then
		reviver.Character:SetAttribute("GivingCPR", nil)
	end
end

local function clearDowned(victim)
	local info = downed[victim]
	if not info then
		return
	end
	downed[victim] = nil
	stopCPR(info)
	if info.prompt then
		info.prompt:Destroy()
	end
	if info.board then
		info.board:Destroy()
	end
	if info.model.Parent then
		info.model:SetAttribute("Downed", nil)
		info.model:SetAttribute("DownedUntil", nil)
	end
end

local function revive(victim, reviver)
	local info = downed[victim]
	if not info then
		return
	end
	local model, humanoid = info.model, info.humanoid
	clearDowned(victim)
	if model.Parent and humanoid.Health > 0 then
		humanoid.Health = math.max(1, humanoid.MaxHealth * V("ReviveHealth") / 100)
		if RagdollKit.IsRagdolled(model) then
			RagdollKit.Unragdoll(model)
		end
		notify(victim, reviver.DisplayName .. " brought you back!")
		notify(reviver, "You brought " .. victim.DisplayName .. " back.")
		fxRemote:FireClient(victim, "Revived")
	end
end

local function bleedOut(victim)
	local info = downed[victim]
	if not info then
		return
	end
	local model, humanoid = info.model, info.humanoid
	clearDowned(victim)
	if model.Parent and humanoid.Health > 0 then
		model:SetAttribute("BledOut", true)
		humanoid.Health = 0
	end
end

local function startCPR(victim, p)
	local info = downed[victim]
	if not info or info.reviver or p == victim then
		return
	end
	local character = p.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or isDowned(character) or RagdollKit.IsRagdolled(character) or character:GetAttribute("PassedOut") then
		return
	end
	-- kneel beside their chest, facing them. The reviver's own computer moves them there
	-- (setting their position from here gets snapped back and looked like they walked off)
	local chest = torsoOf(info.model).Position
	local away = Vector3.new(root.Position.X - chest.X, 0, root.Position.Z - chest.Z)
	away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
	local spot = Vector3.new(chest.X, root.Position.Y, chest.Z) + away * 1.8
	fxRemote:FireClient(p, "CPRKneel", CFrame.lookAt(spot, Vector3.new(chest.X, spot.Y, chest.Z)))
	info.reviver = p
	info.reviveStart = now()
	info.reviverPos = nil -- taken once they've settled into the kneel
	info.settleAt = now() + 0.8
	info.model:SetAttribute("ReviveStart", info.reviveStart)
	info.model:SetAttribute("RevivedBy", p.DisplayName)
	character:SetAttribute("GivingCPR", info.reviveStart) -- every client plays the chest compressions
end

local function goDown(victim, model, humanoid, throw, direction)
	if downed[victim] then
		return
	end
	humanoid.Health = 1
	local info = { model = model, humanoid = humanoid, endsAt = now() + V("BleedOutTime") }
	downed[victim] = info
	model:SetAttribute("Downed", true)
	model:SetAttribute("DownedUntil", info.endsAt)
	-- hit the floor and stay there (a fresh ragdoll, so an old get-up timer can't stand you up)
	local fall = table.clone(throw or DOWNED_RAGDOLL)
	for k, v in DOWNED_RAGDOLL do
		if fall[k] == nil then
			fall[k] = v
		end
	end
	fall.GetUpAfter = 0
	if RagdollKit.IsRagdolled(model) then
		RagdollKit.Unragdoll(model)
	end
	RagdollKit.Ragdoll(model, fall, direction)
	local torso = torsoOf(model)
	-- what everyone sees over the body
	local board = Instance.new("BillboardGui")
	board.Name = "DownedBoard"
	board.Size = UDim2.fromOffset(220, 50)
	board.StudsOffsetWorldSpace = Vector3.new(0, 2.8, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 120
	board.Adornee = torso
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0.55, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 80, 80)
	title.TextStrokeTransparency = 0.3
	title.Text = "DOWNED - needs CPR"
	title.Parent = board
	local timer = Instance.new("TextLabel")
	timer.Size = UDim2.new(1, 0, 0.45, 0)
	timer.Position = UDim2.fromScale(0, 0.55)
	timer.BackgroundTransparency = 1
	timer.Font = Enum.Font.GothamBold
	timer.TextScaled = true
	timer.TextColor3 = Color3.new(1, 1, 1)
	timer.TextStrokeTransparency = 0.3
	timer.Text = ""
	timer.Parent = board
	board.Parent = model
	info.board, info.timer = board, timer
	-- the CPR prompt (the downed player's own screen hides it)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CPRPrompt"
	prompt.ActionText = "Give CPR"
	prompt.ObjectText = victim.DisplayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = V("ReviveTime")
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	prompt.Parent = torso
	info.prompt = prompt
	prompt.PromptButtonHoldBegan:Connect(function(p)
		startCPR(victim, p)
	end)
	-- the hold finishing can end the hold before Triggered arrives, so either one revives
	local function finished(p)
		return downed[victim] == info and info.reviver == p and now() - info.reviveStart >= V("ReviveTime") - 0.5
	end
	prompt.PromptButtonHoldEnded:Connect(function(p)
		if finished(p) then
			revive(victim, p)
		elseif info.reviver == p then
			stopCPR(info)
		end
	end)
	prompt.Triggered:Connect(function(p)
		if finished(p) then
			revive(victim, p)
		end
	end)
	notify(victim, "You're DOWN! Someone has to give you CPR.")
	fxRemote:FireClient(victim, "Downed")
end

-- every fight hit (shots, kicks, swings, carts) goes through here. Returns true if it put them down.
local hurt
local hurtHook = ServerStorage:FindFirstChild("HoodHurt") or Instance.new("BindableEvent")
hurtHook.Name = "HoodHurt" -- other scripts (the invaders, thrown rocks) hit players through here: (player, damage, direction, throw?)
hurtHook.Parent = ServerStorage
hurtHook.Event:Connect(function(victim, damage, direction, throw)
	local model = victim and victim.Character
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and not model:GetAttribute("Eaten") then
		hurt(victim, model, humanoid, damage, typeof(throw) == "table" and throw or { FlingPower = 28, FlingUp = 0.25, SpinPower = 4, GetUpAfter = 2.5 }, direction)
	end
end)
function hurt(victim, model, humanoid, damage, throw, direction)
	if model:GetAttribute("ViewRoom") then
		knock(model, throw, direction) -- the viewing room: you fly, but nothing hurts
		return false
	end
	lastHurtAt[victim] = now()
	if isDowned(model) then
		knock(model, throw, direction) -- already down: just bleeding out
		return false
	end
	if humanoid.Health - damage > 0 then
		humanoid:TakeDamage(damage)
		knock(model, throw, direction)
		return false
	end
	goDown(victim, model, humanoid, throw, direction)
	return true
end

local downClock = 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	downClock += dt
	if downClock < 0.1 then
		return
	end
	local step = downClock
	downClock = 0
	for victim, info in downed do
		local model, humanoid = info.model, info.humanoid
		if not model.Parent or humanoid.Health <= 0 or model:GetAttribute("Eaten") or victim.Character ~= model then
			clearDowned(victim)
			continue
		end
		humanoid.Health = 1 -- no healing back up on your own
		if info.reviver then
			local p = info.reviver
			local character = p.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			if root and not info.reviverPos and now() >= info.settleAt then
				info.reviverPos = root.Position
			end
			local drift = 0
			if not root then
				drift = math.huge
			elseif info.reviverPos then
				drift = Vector3.new(root.Position.X - info.reviverPos.X, 0, root.Position.Z - info.reviverPos.Z).Magnitude
			end
			if p.Parent == nil or not hum or hum.Health <= 0 or isDowned(character) or RagdollKit.IsRagdolled(character) or drift > 3 or info.cancel or (lastHurtAt[p] or 0) > info.reviveStart then
				info.cancel = nil
				-- moved or got hit: CPR stops, and their hold on the prompt is cancelled
				stopCPR(info)
				notify(p, "CPR interrupted!")
				local prompt = info.prompt
				prompt.Enabled = false
				task.delay(0.25, function()
					if prompt.Parent then
						prompt.Enabled = true
					end
				end)
			else
				info.endsAt += step -- nobody bleeds out in the middle of CPR
			end
		end
		model:SetAttribute("DownedUntil", info.endsAt)
		local left = info.endsAt - now()
		if left <= 0 then
			bleedOut(victim)
			continue
		end
		info.timer.Text = info.reviver and ("CPR: " .. info.reviver.DisplayName) or ("bleeding out  %ds"):format(math.ceil(left))
		if not RagdollKit.IsRagdolled(model) then
			RagdollKit.Ragdoll(model, DOWNED_RAGDOLL)
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	clearDowned(p)
	lastHurtAt[p] = nil
end)

if shotHook then
	shotHook.Event:Connect(function(shooter, hitPart, _, direction)
		local _, owner = stalkerFromPart(hitPart)
		if owner and state[owner] then
			knockDown(owner, state[owner], direction, 2, true)
			notify(shooter, "It dropped... it'll be back.")
			return
		end
		-- PvP shots
		local victim, model, humanoid = victimOf(hitPart, shooter)
		if victim then
			-- each gun hits as hard as its line in ReplicatedStorage > Weapons says (MinionGame puts it on the tool)
			local gun = shooter.Character and shooter.Character:FindFirstChildOfClass("Tool")
			local body = gun and gun:GetAttribute("ShotDamage") or V("PvPBodyDamage")
			local headMult = gun and gun:GetAttribute("ShotHeadMult")
			if isHeadPart(hitPart, model) then
				hurt(victim, model, humanoid, headMult and body * headMult or V("PvPHeadshotDamage"))
				notify(shooter, "HEADSHOT!")
			else
				hurt(victim, model, humanoid, body)
			end
			sound("BodyHit", hitPart.Position)
		end
	end)
end

------------------------------------------------------------------
-- Golf carts: get hit by one and you go flying
------------------------------------------------------------------

local cartHitAt = {} -- [victim player] = time of their last cart hit
local cartOverlap = OverlapParams.new()
cartOverlap.FilterType = Enum.RaycastFilterType.Include
local function cartRiders(cart)
	local riders = {}
	for _, seat in cart:GetDescendants() do
		if seat:IsA("Seat") or seat:IsA("VehicleSeat") then
			local occupant = seat.Occupant
			local p = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
			if p then
				riders[p] = true
			end
		end
	end
	return riders
end
local cartClock = 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	cartClock += dt
	if cartClock < 0.05 then
		return
	end
	cartClock = 0
	local characters = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(characters, p.Character)
		end
	end
	if #characters == 0 then
		return
	end
	local topSpeed = 40
	local cartDials = ReplicatedStorage:FindFirstChild("CartDials")
	if cartDials and cartDials:GetAttribute("TopSpeed") then
		topSpeed = cartDials:GetAttribute("TopSpeed")
	end
	for _, cart in CollectionService:GetTagged("GolfCart") do
		local chassis = cart:IsDescendantOf(workspace) and cart:FindFirstChild("Chassis")
		if not chassis then
			continue
		end
		local v = chassis.AssemblyLinearVelocity
		local flat = Vector3.new(v.X, 0, v.Z)
		local speed = flat.Magnitude
		if speed < V("CartHitMinSpeed") then
			continue
		end
		-- the doubles get run over too
		for owner, s in state do
			local st = s.stalker
			if st and st.root and st.model.Parent and (st.root.Position - chassis.Position).Magnitude < 5.5 and now() - (st.cartHitAt or 0) > 1.5 then
				st.cartHitAt = now()
				knockDown(owner, s, flat.Unit, 2 + speed / 20, false)
				sound(speed >= V("CartCrackSpeed") and "BoneCrack" or "CartHit", st.root.Position)
			end
		end
		local riders = cartRiders(cart)
		local driver = nil
		local seat = cart:FindFirstChild("DriveSeat")
		if seat and seat.Occupant then
			driver = Players:GetPlayerFromCharacter(seat.Occupant.Parent)
		end
		cartOverlap.FilterDescendantsInstances = characters
		local cf, size = cart:GetBoundingBox()
		-- the cart's body, nudged forward in the direction it's going
		local box = cf + flat.Unit * math.clamp(speed * 0.04, 0.5, 2)
		local seen = {}
		for _, part in workspace:GetPartBoundsInBox(box, size + Vector3.new(1, 0.5, 1), cartOverlap) do
			local victim, model, humanoid = victimOf(part, driver)
			if victim and not seen[victim] and not riders[victim] then
				seen[victim] = true
				-- (someone who just climbed out of a cart can't be run over by it on the way out)
				if humanoid.SeatPart == nil and now() - (cartHitAt[victim] or 0) >= V("CartHitCooldown") and now() - (model:GetAttribute("LeftCartAt") or 0) > 1.2 then
					cartHitAt[victim] = now()
					local t = math.clamp((speed - V("CartHitMinSpeed")) / math.max(topSpeed - V("CartHitMinSpeed"), 1), 0, 1)
					local crack = speed >= V("CartCrackSpeed")
					local damage = V("CartHitDamageMin") + (V("CartHitDamageMax") - V("CartHitDamageMin")) * t + (crack and V("CartCrackBonus") or 0)
					-- a low, heavy throw: mostly along the cart's path, glancing off the side it caught you on
					local root = model:FindFirstChild("HumanoidRootPart")
					local side = root and Vector3.new(root.Position.X - cf.Position.X, 0, root.Position.Z - cf.Position.Z) or Vector3.zero
					local dir = flat.Unit + (side.Magnitude > 0.1 and side.Unit * 0.35 or Vector3.zero)
					dir = Vector3.new(dir.X, 0, dir.Z).Unit
					local throw = {
						FlingPower = speed * (crack and 1.35 or 0.95),
						FlingUp = crack and 0.14 or 0.08,
						SpinPower = crack and 5 or 2.5,
						GetUpAfter = crack and (4 + 2 * t) or 1.8,
						Floppiness = 0.85,
						Bounciness = 0.02,
						Heaviness = 1.8,
					}
					hurt(victim, model, humanoid, damage, throw, dir)
					local at = root and root.Position or part.Position
					if crack then
						sound("BoneCrack", at)
						sound("CartCrash", at)
					else
						sound("CartHit", at)
						sound("BodyHit", at)
					end
					fxRemote:FireClient(victim, "CartHit", t, crack)
					if driver then
						fxRemote:FireClient(driver, "CartJolt", crack and 1 or 0.4)
					end
					cart:SetAttribute("HitBump", now()) -- the driver's cart jolts and slows (CartClient)
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- Kicks and swings: a generous box out in front of where you're looking,
-- trimmed to a cone. People and the skinwalker win over doors and windows,
-- then the nearest thing wins. You can't kick through walls.
------------------------------------------------------------------

local kickOverlap = OverlapParams.new()
kickOverlap.FilterType = Enum.RaycastFilterType.Exclude
local function closestPoint(part, point)
	local rel = part.CFrame:PointToObjectSpace(point)
	local h = part.Size / 2
	return part.CFrame:PointToWorldSpace(Vector3.new(math.clamp(rel.X, -h.X, h.X), math.clamp(rel.Y, -h.Y, h.Y), math.clamp(rel.Z, -h.Z, h.Z)))
end
local RANK = { Stalker = 1, Player = 1, NPC = 1, Door = 2, Glass = 3 }
-- the Domino's cashier and cook (ShopNPCs script) take kicks and swings too
local npcHook = ServerStorage:FindFirstChild("NPCHit") or Instance.new("BindableEvent")
npcHook.Name = "NPCHit"
npcHook.Parent = ServerStorage
local function shopNpcOf(part)
	local m = part:FindFirstAncestorOfClass("Model")
	while m do
		if CollectionService:HasTag(m, "ShopNPC") then
			return m
		end
		m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
	end
end
local function kickTarget(attacker, character, root, facing, reach)
	local origin = root.Position
	local filter = { character, jobsFolder }
	local debris = workspace:FindFirstChild("Debris")
	if debris then
		table.insert(filter, debris)
	end
	kickOverlap.FilterDescendantsInstances = filter
	rayParams.FilterDescendantsInstances = filter
	local box = CFrame.lookAt(origin + facing * (reach / 2), origin + facing * reach)
	local cosLimit = math.cos(math.rad(V("KickAngle") / 2))
	local best
	for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(V("KickWidth"), V("KickHeight"), reach), kickOverlap) do
		local kind, key
		local _, owner = stalkerFromPart(part)
		if owner and state[owner] then
			kind, key = "Stalker", owner
		else
			local victim = victimOf(part, attacker)
			local npc = not victim and shopNpcOf(part)
			if npc then
				kind, key = "NPC", npc
			elseif victim then
				kind, key = "Player", victim
			elseif (CollectionService:HasTag(part, "Door") or part:GetAttribute("Kind") == "Door") and part.Anchored then
				kind, key = "Door", part
			elseif BreakKit.KindOf(part) == "Glass" and BreakKit.IsBreakable(part) then
				kind, key = "Glass", part
			end
		end
		if kind then
			local point = closestPoint(part, origin)
			local offset = point - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local dist = flat.Magnitude
			if dist < 2.5 or flat.Unit:Dot(facing) >= cosLimit then
				-- aim a touch inside the part so a door's own frame doesn't count as a wall
				local aim = point:Lerp(part.Position, 0.15) - origin
				local blocker = aim.Magnitude > 0.5 and workspace:Raycast(origin, aim, rayParams)
				local clear = not blocker or blocker.Instance == part or blocker.Instance:IsDescendantOf(part)
				if not clear and kind == "Player" then
					clear = victimOf(blocker.Instance, attacker) == key
				elseif not clear and kind == "NPC" then
					clear = blocker.Instance:IsDescendantOf(key)
				elseif not clear and kind == "Stalker" then
					local _, o = stalkerFromPart(blocker.Instance)
					clear = o == key
				end
				if clear and (not best or RANK[kind] < RANK[best.kind] or (RANK[kind] == RANK[best.kind] and dist < best.dist)) then
					best = { kind = kind, key = key, part = part, point = point, dist = dist }
				end
			end
		end
	end
	return best
end

-- what pops up when a kick lands (people get two extra lines)
local KICK_WORDS = { "FORGET ABOUT IT!", "DOWN GOES IT!", "TIME TO GET SHIFTY!" }
local BODY_WORDS = { "NUT CRACKER!", "FRIG OFF!" }
local function callout(point, body)
	local pool = table.clone(KICK_WORDS)
	if body then
		for _, w in BODY_WORDS do
			table.insert(pool, w)
		end
	end
	fxRemote:FireAllClients("KickWord", pool[math.random(#pool)], point)
end
-- a door coming apart: the rest of the door flies with it, plus a puff of dust
local function smashDoor(part, point, look)
	local group = part:GetAttribute("DoorGroup") and part.Parent
	BreakKit.Break(part, point, look * 70)
	if group then
		for _, s in group:GetChildren() do
			if s:IsA("BasePart") and s ~= part then
				s.Anchored = false
				s.CanCollide = true
				s.AssemblyLinearVelocity = look * (30 + math.random() * 15) + Vector3.new(0, 10, 0)
				s.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 12
				game:GetService("Debris"):AddItem(s, 15)
			end
		end
	end
	local dust = Instance.new("Part")
	dust.Transparency, dust.Anchored, dust.CanCollide, dust.CanQuery = 1, true, false, false
	dust.Size = Vector3.new(4, 6, 1)
	dust.CFrame = CFrame.new(point)
	dust.Parent = workspace
	local puff = Instance.new("ParticleEmitter")
	puff.Color = ColorSequence.new(Color3.fromRGB(170, 160, 145))
	puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	puff.Speed = NumberRange.new(4, 9)
	puff.SpreadAngle = Vector2.new(180, 180)
	puff.Lifetime = NumberRange.new(0.8, 1.4)
	puff.Drag = 3
	puff.Enabled = false
	puff.Parent = dust
	puff:Emit(26)
	game:GetService("Debris"):AddItem(dust, 2)
	sound("BoneCrack", point) -- the wood cracking
end

-- what a part belongs to, for a hit: the double, a player, a shop NPC, a door, a window
local function hitKind(part, attacker)
	local _, owner = stalkerFromPart(part)
	if owner and state[owner] then
		return "Stalker", owner
	end
	local victim = victimOf(part, attacker)
	local npc = not victim and shopNpcOf(part)
	if npc then
		return "NPC", npc
	elseif victim then
		return "Player", victim
	elseif (CollectionService:HasTag(part, "Door") or part:GetAttribute("Kind") == "Door") and part.Anchored then
		return "Door", part
	elseif BreakKit.KindOf(part) == "Glass" and BreakKit.IsBreakable(part) then
		return "Glass", part
	end
end

-- the bat's real path: loaded over the right shoulder, a flat fast arc across the front,
-- round to the left. A few points along the bat are checked at every step of the swing;
-- the first touch on each target is the hit.
local batOverlap = OverlapParams.new()
local function batSweep(attacker, character, root, facing, onHit)
	local right = facing:Cross(Vector3.yAxis)
	local filter = { character, jobsFolder }
	local debris = workspace:FindFirstChild("Debris")
	if debris then
		table.insert(filter, debris)
	end
	batOverlap.FilterDescendantsInstances = filter
	local done = {}
	local STEPS = 10
	for i = 0, STEPS do
		if not root.Parent or RagdollKit.IsRagdolled(character) then
			return
		end
		local t = i / STEPS
		local a = math.rad(-115 + 195 * t)
		local dir = facing * math.cos(a) - right * math.sin(a)
		local shoulder = root.Position + Vector3.new(0, 1.2 - t, 0) + right * 0.35
		for _, along in { 1.6, 2.6, 3.6, 4.5 } do
			local at = shoulder + dir * along
			for _, part in workspace:GetPartBoundsInRadius(at, 0.75, batOverlap) do
				local kind, key = hitKind(part, attacker)
				if kind and not done[key] then
					done[key] = true
					onHit({ kind = kind, key = key, part = part, point = at, dist = along })
				end
			end
		end
		task.wait(0.018)
	end
end

local lastKick = {}
actionRemote.OnServerEvent:Connect(function(player, action, aim)
	if action ~= "Kick" and action ~= "Swing" then
		return
	end
	local character = player.Character
	if not isUp(character) or character:GetAttribute("PassedOut") or isDowned(character) then
		return
	end
	if (lastKick[player] or 0) + 0.45 > os.clock() then
		return
	end
	lastKick[player] = os.clock()
	task.wait(action == "Kick" and (gameDials:GetAttribute("KickWindup") or 0.1) or 0.34) -- the bat is heavy: it lands late
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not isUp(character) or isDowned(character) or RagdollKit.IsRagdolled(character) then
		return
	end
	-- which way you're facing: your camera (sent with the kick), else your body
	local facing = typeof(aim) == "Vector3" and aim or root.CFrame.LookVector
	facing = Vector3.new(facing.X, 0, facing.Z)
	if facing.Magnitude < 0.1 or facing.X ~= facing.X then
		facing = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	facing = facing.Unit
	local function resolve(target)
	if not target then
		return
	end
	local point = target.point
	local look = Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z)
	look = look.Magnitude > 0.1 and look.Unit or facing
	-- the skinwalker: knocked down, then it backs off
	if target.kind == "Stalker" then
		knockDown(target.key, state[target.key], look, V("StaggerTime"), false)
		sound("BodyHit", point)
		fxRemote:FireClient(player, "KickImpact", 0.8)
		if action == "Kick" then
			callout(point, true)
		end
		return
	end
	-- a bat to the head or chest spins them round and drops them backward or sideways
	local high = false
	if action == "Swing" and (target.kind == "NPC" or target.kind == "Player") then
		local victimModel = target.kind == "NPC" and target.key or target.key.Character
		local vroot = victimModel and victimModel:FindFirstChild("HumanoidRootPart")
		high = vroot ~= nil and point.Y > vroot.Position.Y + 0.6
	end
	if target.kind == "NPC" then
		npcHook:Fire(target.key, high and "SwingHigh" or action, look, point, player)
		sound("BodyHit", point)
		fxRemote:FireClient(player, "KickImpact", 1)
		if action == "Kick" then
			callout(point, true)
		end
		return
	end
	-- PvP: kicks and bat/chair swings knock other players down
	if target.kind == "Player" then
		local victim = target.key
		local victimModel = victim.Character
		local victimHumanoid = victimModel and victimModel:FindFirstChildOfClass("Humanoid")
		if victimHumanoid then
			-- a kick shoves you; the bat drops you where you stand (just a small push and a slight turn)
			local throw, dir = { FlingPower = 30, FlingUp = 0.22, SpinPower = 3, GetUpAfter = V("PvPKickGetUp") }, look
			if action == "Swing" then
				throw = { FlingPower = 7, FlingUp = 0, SpinPower = 1.5, Bounciness = 0, Floppiness = 1, GetUpAfter = V("PvPKickGetUp") }
			end
			if high then
				local side = Vector3.new(-look.Z, 0, look.X) * (math.random() < 0.5 and -1 or 1)
				dir = (look * 0.55 + side * 0.85).Unit
				throw = { FlingPower = 8, FlingUp = 0, SpinPower = 4, Bounciness = 0, Floppiness = 1, GetUpAfter = V("PvPKickGetUp") + 0.8 }
			end
			if character:GetAttribute("ViewRoom") then
				-- the viewing room: kicks send people flying (WarDials ViewRoomKickMult), no damage (see hurt)
				local warDials = ReplicatedStorage:FindFirstChild("WarDials")
				throw.FlingPower *= warDials and warDials:GetAttribute("ViewRoomKickMult") or 10
				throw.FlingUp = math.max(throw.FlingUp, 0.3)
			end
			local warEvent = ServerStorage:FindFirstChild("WarEvent")
			if warEvent then
				warEvent:Fire("Hit", player, victimModel) -- who gets the credit if they go down (WarContracts)
			end
			hurt(victim, victimModel, victimHumanoid, action == "Kick" and V("PvPKickDamage") or V("PvPMeleeDamage"), throw, dir)
			sound("BodyHit", point)
			fxRemote:FireClient(player, "KickImpact", 1)
			fxRemote:FireClient(victim, "KickImpact", 1.5)
			if action == "Kick" then
				callout(point, true)
			end
		end
		return
	end
	-- doors: no prompts, just keep kicking (a bat hit counts as two kicks)
	local part = target.part
	if target.kind == "Door" then
		local kicks = (part:GetAttribute("Kicks") or 0) + (action == "Swing" and 2 or 1)
		part:SetAttribute("Kicks", kicks)
		sound("DoorHit", point)
		fxRemote:FireClient(player, "KickImpact", 0.7)
		local s = state[player]
		if s then
			s.noiseUntil = now() + V("NoiseTime") -- loud. it heard that.
		end
		-- every door needs its own random 1-5 kicks (rolled fresh each round with the map)
		local needed = part:GetAttribute("KicksNeeded")
		if not needed then
			needed = math.random(1, 5)
			part:SetAttribute("KicksNeeded", needed)
		end
		callout(point, false)
		if kicks >= needed then
			smashDoor(part, point, look)
			fxRemote:FireClient(player, "KickImpact", 1.4)
		else
			local home = part.CFrame
			part.CFrame = home * CFrame.new(0, 0, 0.25) * CFrame.Angles(math.rad(2), 0, 0)
			task.delay(0.08, function()
				if part.Parent and part.Anchored then
					part.CFrame = home
				end
			end)
		end
	elseif target.kind == "Glass" then
		BreakKit.Break(part, point, look * 40)
	end
	end
	if action == "Swing" then
		batSweep(player, character, root, facing, resolve) -- everything the bat passes through, once each
	else
		resolve(kickTarget(player, character, root, facing, V("KickReach")))
	end
end)

hoodRemote.OnServerEvent:Connect(function(player, action, look)
	if action == "CancelCPR" then
		-- the reviver tried to walk away
		for _, info in downed do
			if info.reviver == player then
				info.cancel = true
			end
		end
		return
	end
	if action == "Look" and typeof(look) == "Vector3" and look.Magnitude > 0.5 then
		local s = state[player]
		if s then
			s.look = look.Unit
		end
	end
end)

------------------------------------------------------------------
-- Nerve and passing out
------------------------------------------------------------------

local function passOut(player, s)
	local character = player.Character
	if not character or character:GetAttribute("PassedOut") then
		return
	end
	s.strikes += 1
	publish(player)
	sound("PassOut", nil, player)
	if s.strikes >= 3 then
		-- third time: it's already there
		character:SetAttribute("PassedOut", true)
		fxRemote:FireClient(player, "PassOut", 0, s.strikes)
		RagdollKit.Ragdoll(character, { FlingPower = 2, FlingUp = 0, SpinPower = 0, GetUpAfter = 0 })
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			if not s.stalker then
				spawnStalker(player, s, root.Position)
			end
			if s.stalker then
				s.stalker.model:PivotTo(CFrame.new(root.Position + Vector3.new(3, 3, 0), root.Position))
				task.wait(1.2)
				eat(player, s)
			end
		end
		return
	end
	local seconds = math.random(V("PassOutMin"), V("PassOutMax"))
	character:SetAttribute("PassedOut", true)
	fxRemote:FireClient(player, "PassOut", seconds, s.strikes)
	notify(player, ("You passed out! (%d/3)"):format(s.strikes))
	RagdollKit.Ragdoll(character, { FlingPower = 3, FlingUp = 0, SpinPower = 1, GetUpAfter = seconds })
	task.delay(seconds, function()
		if character.Parent and not character:GetAttribute("Eaten") then
			character:SetAttribute("PassedOut", nil)
			s.nerve = math.max(s.nerve, V("WakeNerve"))
			publish(player)
			if RagdollKit.IsRagdolled(character) then
				RagdollKit.Unragdoll(character)
			end
		end
	end)
end

------------------------------------------------------------------
-- The shift
------------------------------------------------------------------

local shiftToken = 0

local function endShift(result, words)
	gameState:SetAttribute("HoodText", words)
	gameState:SetAttribute("HoodResult", result)
end

local function cleanup()
	gameState:SetAttribute("ShiftOn", nil)
	for player in state do
		clearJob(player)
		despawnStalker(player)
	end
	jobsFolder:ClearAllChildren()
	stalkersFolder:ClearAllChildren()
	table.clear(stalkerOf)
end

local function runShift()
	shiftToken += 1
	local token = shiftToken
	cleanup()
	gameState:SetAttribute("HoodText", nil)
	task.wait((gameDials:GetAttribute("Intermission") or 6) + 0.5)
	if token ~= shiftToken or gameState:GetAttribute("Phase") ~= "Playing" then
		return
	end
	local hours = math.max(1, math.floor((gameState:GetAttribute("RoundTime") or 240) / V("HourLength") + 0.5))
	gameState:SetAttribute("Hours", hours)
	gameState:SetAttribute("ShiftOn", true)
	local shiftStart = now()
	for _, player in Players:GetPlayers() do
		local s = newState(player)
		s.nextJobAt = now() -- first job lands as the shift starts
		-- one double per player in the match, each turning up at its own random time
		-- (WarDials DoubleStartMin..Max, 60-300 s) so they don't all arrive at once
		local warDials = ReplicatedStorage:FindFirstChild("WarDials")
		local lo = warDials and warDials:GetAttribute("DoubleStartMin") or V("StalkerDelay")
		local hi = warDials and warDials:GetAttribute("DoubleStartMax") or lo
		s.respawnAt = player:GetAttribute("InMatch") and shiftStart + math.random(math.floor(lo), math.max(math.floor(lo), math.floor(hi))) or math.huge
		-- (your wallet carries over between shifts now: Money module)
		publish(player)
		if V("JobMode") == "Pizza" then
			text(player, "Boss", ("You're at the pizza shop tonight. %d Boss pizzas an hour, no excuses."):format(V("Quota")))
		else
			text(player, "Boss", ("You're on tonight. %d handoffs an hour, no excuses."):format(V("Quota")))
		end
	end
	for hour = 1, hours do
		local hourEnd = now() + V("HourLength")
		local playersOn = 0
		for _, player in Players:GetPlayers() do
			if isUp(player.Character) then
				playersOn += 1
			end
		end
		local needed = V("Quota") * math.max(1, playersOn)
		gameState:SetAttribute("Hour", hour)
		gameState:SetAttribute("HourEndsAt", hourEnd)
		gameState:SetAttribute("QuotaNeeded", needed)
		gameState:SetAttribute("Sold", 0)
		for _, s in state do
			s.sold = 0
		end
		local last = now()
		while now() < hourEnd do
			task.wait(0.15)
			if token ~= shiftToken or gameState:GetAttribute("Phase") ~= "Playing" then
				return
			end
			local dt = now() - last
			last = now()
			for player, s in state do
				if not player.Parent then
					state[player] = nil
					continue
				end
				local character = player.Character
				if not isUp(character) then
					continue
				end
				-- nerve (only while the NerveOn dial is on)
				if V("NerveOn") and not character:GetAttribute("PassedOut") then
					s.nerve = math.max(0, s.nerve - V("NerveDrain") * dt)
					if s.nerve <= 0 then
						task.spawn(passOut, player, s)
					end
				end
				-- jobs
				updateJobs(player, s)
				-- the double
				if not s.stalker and now() >= (s.respawnAt or math.huge) then
					s.respawnAt = nil
					spawnStalker(player, s)
				end
				if s.stalker then
					thinkStalker(player, s, dt)
					local stalkerRoot = s.stalker and s.stalker.root
					local root = character:FindFirstChild("HumanoidRootPart")
					if stalkerRoot and root then
						player:SetAttribute("StalkerDist", math.floor((stalkerRoot.Position - root.Position).Magnitude))
					end
				end
				publish(player)
			end
		end
		-- (no pizzeria players at all - everyone's Domino's: the NPC staff has no quota; it's
		-- the BUSINESS bar that decides it)
		local staffPlayers = 0
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("InMatch") and p:GetAttribute("WarTeam") ~= "Dominos" then
				staffPlayers += 1
			end
		end
		if staffPlayers > 0 and (gameState:GetAttribute("Sold") or 0) < needed then
			endShift("Lose", ("Hour %d: you missed the quota (%d/%d). The Boss cut you off."):format(hour, gameState:GetAttribute("Sold") or 0, needed))
			cleanup()
			return
		end
		for _, player in Players:GetPlayers() do
			if state[player] then
				text(player, "Boss", hour < hours and ("Hour %d done. Keep it up."):format(hour) or "That's the night. Go home.")
			end
		end
	end
	endShift("Win", "You made quota all night. You survived your double... for now.")
	cleanup()
end

gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = gameState:GetAttribute("Phase")
	if phase == "Playing" then
		task.spawn(runShift)
	else
		shiftToken += 1
		cleanup()
	end
end)

-- the starting pistol is just a pistol here (the other 23 guns keep their names - ReplicatedStorage > Weapons)
local function namePistol(tool)
	if tool:IsA("Tool") and tool:GetAttribute("MinionGun") and tool.Name ~= "Pistol" and (tool:GetAttribute("WeaponId") or "CouchBlaster") == "CouchBlaster" then
		tool.Name = "Pistol"
		tool.ToolTip = "Click to shoot, R to reload"
	end
end
local function watchTools(player)
	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			child.ChildAdded:Connect(namePistol)
		end
	end)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		backpack.ChildAdded:Connect(namePistol)
		for _, tool in backpack:GetChildren() do
			namePistol(tool)
		end
	end
	player.CharacterAdded:Connect(function(character)
		character.ChildAdded:Connect(namePistol)
	end)
end
-- everyone spawns a bit smaller (HoodDials > PlayerScale)
local function shrink(character)
	character:WaitForChild("Humanoid", 10)
	task.wait()
	if character.Parent and math.abs(character:GetScale() - V("PlayerScale")) > 0.001 then
		pcall(character.ScaleTo, character, V("PlayerScale"))
	end
end
local function watchScale(player)
	player.CharacterAdded:Connect(shrink)
	if player.Character then
		task.spawn(shrink, player.Character)
	end
end
Players.PlayerAdded:Connect(watchScale)
for _, player in Players:GetPlayers() do
	watchScale(player)
end

Players.PlayerAdded:Connect(watchTools)
for _, player in Players:GetPlayers() do
	watchTools(player)
end

Players.PlayerRemoving:Connect(function(player)
	clearJob(player)
	despawnStalker(player)
	state[player] = nil
	lastKick[player] = nil
end)

print("[Hood] Night shift is ready")
