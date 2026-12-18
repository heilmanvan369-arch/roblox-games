--[[ PlayRewards: play-time Lucky Block spins, daily streaks, skins, trails, lobby boosts,
     extra lives, map remixes and the Endless pass. Saves with DataStoreService. ]]
local DataStoreService = game:GetService("DataStoreService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local R = require(ReplicatedStorage:WaitForChild("RewardsConfig"))
local Farm = require(ReplicatedStorage:WaitForChild("FarmData"))
local state = ReplicatedStorage:WaitForChild("GameState")
local STUDIO = RunService:IsStudio()

local remote = Instance.new("RemoteEvent")
remote.Name = "Rewards"
remote.Parent = ReplicatedStorage

---------------------------------------------------------------- saving
local store
pcall(function()
	store = DataStoreService:GetDataStore("MinionRewards_v1")
end)
local data, loaded = {}, {}

local function blank()
	return { spins = 0, secs = 0, owned = {}, equip = {}, boosts = {}, lives = 0, passes = {}, day = 0, streak = 0, receipts = {}, remix = nil, wins = 0, kos = 0, matches = 0 }
end

-- Session lock: only one server may own a player's save at a time. The lock lives inside the saved
-- table as _lock = { job = JobId, at = os.time() }. Without it, a lobby and a match server can both hold
-- a player during a teleport and the slower save wipes the newer one (lost spins, wins, farm items).
local LOCK_STALE = 150 -- a lock not refreshed for this long belongs to a dead server (autosave refreshes it every 90 s)
local LOAD_TRIES, LOAD_GAP = 8, 1.5 -- ~10 s waiting for the last server to finish its leave save, then take over
local owned = {} -- [player] = true while this server holds the lock

local function liveForeignLock(v)
	local lock = typeof(v) == "table" and v._lock
	return typeof(lock) == "table" and typeof(lock.job) == "string" and typeof(lock.at) == "number"
		and lock.job ~= game.JobId and os.time() - lock.at <= LOCK_STALE
end

local function copyOf(v, withLock)
	local out = {}
	if typeof(v) == "table" then
		for k, x in v do
			out[k] = x
		end
	end
	out._lock = withLock or nil
	return out
end

-- returns ok, savedTable. ok = false means the DataStore could not be read: play on, but never save,
-- so a blank table can't overwrite real progress.
local function load(player)
	if not store then
		return true, nil
	end
	local key = "p" .. player.UserId
	for try = 1, LOAD_TRIES do
		local waiting = false
		local ok, result = pcall(store.UpdateAsync, store, key, function(current)
			if liveForeignLock(current) and try < LOAD_TRIES then
				waiting = true
				return nil -- another server still owns this save: change nothing, ask again shortly
			end
			waiting = false
			return copyOf(current, { job = game.JobId, at = os.time() })
		end)
		if ok and not waiting then
			return true, copyOf(result, nil)
		end
		if not player.Parent then
			return false, nil
		end
		task.wait(ok and LOAD_GAP or try)
	end
	return false, nil
end

local function save(player, release)
	local d = data[player]
	if not (d and store and loaded[player] and owned[player]) then
		return false
	end
	local key = "p" .. player.UserId
	for try = 1, 3 do
		local refused = false
		local ok = pcall(store.UpdateAsync, store, key, function(current)
			if typeof(current) == "table" and typeof(current._lock) == "table" and current._lock.job ~= game.JobId then
				refused = true
				return nil -- another server took this player over: our copy is older, never write it
			end
			refused = false
			return copyOf(d, not release and { job = game.JobId, at = os.time() } or nil)
		end)
		if ok then
			if refused then
				owned[player] = nil -- stop saving from here for good
				warn(("[PlayRewards] %s's save belongs to another server now; not overwriting it"):format(player.Name))
				return false
			end
			if release then
				owned[player] = nil
			end
			return true
		end
		task.wait(try)
	end
	return false
end

---------------------------------------------------------------- sending state to the player
local function now()
	return os.time()
end

local function activeBoosts(d)
	local list = {}
	for key, ends in d.boosts do
		if ends > now() and R.Items[key] then
			list[key] = ends
		end
	end
	return list
end

local function push(player)
	local d = data[player]
	if not d then
		return
	end
	local boosts = activeBoosts(d)
	for key in R.Items do
		if R.Items[key].Slot == "Boost" then
			player:SetAttribute("Boost" .. key, boosts[key] ~= nil)
		end
	end
	player:SetAttribute("Lives", d.lives)
	player:SetAttribute("PassEndless", d.passes.Endless == true)
	remote:FireClient(player, "State", {
		spins = d.spins,
		progress = d.secs / R.SPIN_EVERY,
		owned = d.owned,
		equip = d.equip,
		boosts = boosts,
		lives = d.lives,
		passes = d.passes,
		streak = d.streak,
		quests = d.quests and d.quests.list or {},
		remix = d.remix,
		farm = d.farm, -- the client works out each plot's stage from serverTime with the same FarmData math
		friend = player:GetAttribute("FriendBoost") == true,
		serverTime = now(),
	})
end

---------------------------------------------------------------- skins and trails
local function skinTool(player, tool)
	local d = data[player]
	if not (d and tool:IsA("Tool")) then
		return
	end
	local slot = tool:GetAttribute("MinionGun") and "Gun" or tool:GetAttribute("Melee") == "Bat" and "Bat"
	local item = slot and R.Items[d.equip[slot] or ""]
	if not item or tool:GetAttribute("Skin") == d.equip[slot] then
		return
	end
	tool:SetAttribute("Skin", d.equip[slot])
	for _, p in tool:GetDescendants() do
		if p:IsA("BasePart") then
			if slot == "Gun" then
				if p.Name == "Handle" or p.Name == "Sight" or p.Name == "Long Barrel" then
					p.Color, p.Material = item.Color, item.Material or Enum.Material.SmoothPlastic
				elseif p.Name == "Slide" or p.Name == "Grip" then
					p.Color = item.Dark
				end
			elseif p.Name ~= "Handle" then
				p.Color, p.Material = item.Color, item.Material or p.Material
			end
		end
	end
	for _, old in tool:GetChildren() do
		if old.Name == "Stripe" then
			old:Destroy()
		end
	end
	if slot == "Bat" and d.equip.Bat == "CandyCane" then -- white stripes on the candy cane
		local barrel = tool:FindFirstChild("Barrel")
		if barrel then
			for i = -1, 1 do
				local band = Instance.new("Part")
				band.Name = "Stripe"
				band.Size = Vector3.new(barrel.Size.X + 0.04, 0.22, barrel.Size.Z + 0.04)
				band.Color, band.Material = Color3.new(1, 1, 1), Enum.Material.SmoothPlastic
				band.CanCollide, band.Massless, band.CanQuery = false, true, false
				band.CFrame = barrel.CFrame * CFrame.new(0, i * 0.7, 0) * CFrame.Angles(0, 0, math.rad(18))
				band.Parent = tool
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = barrel, band
				w.Parent = band
			end
		end
	end
end

local function skinAll(player)
	for _, holder in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		if holder then
			for _, t in holder:GetChildren() do
				skinTool(player, t)
			end
		end
	end
end

local function inLobby()
	return state:GetAttribute("Phase") == "Lobby"
end

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 120)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 90)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(120, 230, 140)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(110, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 120, 255)),
})

local function refreshTrail(player)
	local character = player.Character
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart"))
	local d = data[player]
	if not (torso and d) then
		return
	end
	local colors, kind
	if inLobby() and activeBoosts(d).Rainbow then
		colors, kind = RAINBOW, "Rainbow"
	elseif R.Items[d.equip.Trail or ""] then
		local item = R.Items[d.equip.Trail]
		colors, kind = ColorSequence.new(item.Color, item.Color2), d.equip.Trail
	end
	local old = character:FindFirstChild("RewardTrail")
	if old and old:GetAttribute("Kind") == kind then
		return
	elseif old then
		old:Destroy()
	end
	if not colors then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "RewardTrail"
	folder:SetAttribute("Kind", kind)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Name, a1.Name = "TrailTop", "TrailBottom"
	a0.Position, a1.Position = Vector3.new(0, 0.6, 0.4), Vector3.new(0, -0.9, 0.4)
	a0.Parent, a1.Parent = torso, torso
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = colors
	trail.Lifetime, trail.MinLength = 0.55, 0.1
	trail.LightEmission, trail.LightInfluence = 0.6, 0.3
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.FaceCamera = true
	trail.Parent = folder
	folder.Parent = character
	folder.Destroying:Connect(function()
		a0:Destroy()
		a1:Destroy()
	end)
end

---------------------------------------------------------------- earning
local friendCache = {}
local function hasFriendHere(player)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local key = player.UserId .. ":" .. other.UserId
			if friendCache[key] == nil then
				local ok, yes = pcall(player.IsFriendsWith, player, other.UserId)
				friendCache[key] = ok and yes or false
			end
			if friendCache[key] then
				return true
			end
		end
	end
	return false
end

local function dayNumber()
	return math.floor(now() / 86400)
end

---------------------------------------------------------------- daily quests: 3 a day, each pays a Lucky Block spin
local QUEST_POOL = {
	{ id = "kos10", text = "Get 10 KOs", stat = "kos", goal = 10 },
	{ id = "kos30", text = "Get 30 KOs", stat = "kos", goal = 30 },
	{ id = "hs5", text = "Land 5 headshots", stat = "hs", goal = 5 },
	{ id = "hs15", text = "Land 15 headshots", stat = "hs", goal = 15 },
	{ id = "win1", text = "Win a match", stat = "wins", goal = 1 },
	{ id = "win3", text = "Win 3 matches", stat = "wins", goal = 3 },
	{ id = "play3", text = "Play 3 matches", stat = "matches", goal = 3 },
}
local function ensureQuests(d)
	local today = dayNumber()
	if d.quests and d.quests.day == today then
		return
	end
	local pool, list, usedStat = table.clone(QUEST_POOL), {}, {}
	while #list < 3 and #pool > 0 do
		local q = table.remove(pool, math.random(#pool))
		if not usedStat[q.stat] then -- three different kinds of goal each day
			usedStat[q.stat] = true
			table.insert(list, { id = q.id, text = q.text, stat = q.stat, goal = q.goal, p = 0, done = false })
		end
	end
	d.quests = { day = today, list = list }
end
local function questBump(player, stat, n)
	local d = data[player]
	if not d or n <= 0 then
		return
	end
	ensureQuests(d)
	local changed = false
	for _, q in d.quests.list do
		if q.stat == stat and not q.done then
			q.p = math.min(q.goal, q.p + n)
			changed = true
			if q.p >= q.goal then
				q.done = true
				d.spins += 1
				remote:FireClient(player, "Toast", "QUEST DONE: " .. q.text .. "! +1 spin")
			end
		end
	end
	if changed then
		push(player)
	end
end

local function daily(player)
	local d = data[player]
	local today = dayNumber()
	if d.day == today then
		return
	end
	d.streak = (d.day == today - 1) and d.streak + 1 or 1
	d.day = today
	local gift = R.DAILY_SPINS + (R.STREAK_BONUS[d.streak] or 0)
	d.spins += gift
	task.delay(4, function()
		if player.Parent then
			remote:FireClient(player, "Toast", ("Day %d streak! +%d free spin%s"):format(d.streak, gift, gift > 1 and "s" or ""))
		end
	end)
end

---------------------------------------------------------------- the Lucky Block roll
local function roll()
	local pick = math.random() * R.TotalWeight
	for key, item in R.Items do
		pick -= item.Weight
		if pick <= 0 then
			return key
		end
	end
	return "DoubleJump"
end

local function grantBoost(d, key)
	d.boosts[key] = math.max(d.boosts[key] or 0, now()) + R.BOOST_HOURS * 3600
end

local function open(player)
	local d = data[player]
	if not (d and loaded[player]) or d.spins < 1 then
		return
	end
	d.spins -= 1
	local key = roll()
	local item = R.Items[key]
	local result = { key = key }
	if item.Slot == "Boost" then
		grantBoost(d, key)
	elseif table.find(d.owned, key) then
		-- already have it: turn it into a random lobby boost instead
		local boosts = {}
		for k, it in R.Items do
			if it.Slot == "Boost" then
				table.insert(boosts, k)
			end
		end
		table.sort(boosts)
		local swap = boosts[math.random(#boosts)]
		grantBoost(d, swap)
		result.duplicate, result.swap = true, swap
	else
		table.insert(d.owned, key)
		d.equip[item.Slot] = d.equip[item.Slot] or key -- first one of a kind goes on straight away
		result.new = true
	end
	remote:FireClient(player, "Rolled", result)
	push(player)
	skinAll(player)
	refreshTrail(player)
end

---------------------------------------------------------------- shop
local function ownsPass(player, key)
	local d = data[player]
	if d and d.passes[key] then
		return true
	end
	local info = R.Shop[key]
	if info.Id ~= 0 and not STUDIO then
		local ok, yes = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, info.Id)
		if ok and yes and d then
			d.passes[key] = true
			return true
		end
	end
	return false
end

local function grant(player, key)
	local d, info = data[player], R.Shop[key]
	if not (d and info) then
		return
	end
	if info.Kind == "Pass" then
		d.passes[key] = true
	else
		d.lives += info.Lives
	end
	remote:FireClient(player, "Bought", key)
	push(player)
	task.spawn(save, player)
end

local function buy(player, key)
	local info = R.Shop[key]
	if not info then
		return
	end
	if STUDIO then
		grant(player, key) -- Studio test purchase, no Robux involved
	elseif info.Id == 0 then
		remote:FireClient(player, "Toast", info.Title .. " is coming soon!")
	elseif info.Kind == "Pass" then
		if ownsPass(player, key) then
			push(player)
		else
			MarketplaceService:PromptGamePassPurchase(player, info.Id)
		end
	else
		MarketplaceService:PromptProductPurchase(player, info.Id)
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
	if not bought then
		return
	end
	for key, info in R.Shop do
		if info.Kind == "Pass" and info.Id == passId then
			grant(player, key)
		end
	end
end)

MarketplaceService.ProcessReceipt = function(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local d = player and data[player]
	if not (d and loaded[player]) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if table.find(d.receipts, receipt.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	for key, info in R.Shop do
		if info.Kind == "Product" and info.Id == receipt.ProductId then
			d.lives += info.Lives
			table.insert(d.receipts, receipt.PurchaseId)
			while #d.receipts > 40 do
				table.remove(d.receipts, 1)
			end
			if store and not save(player) then
				d.lives -= info.Lives
				table.remove(d.receipts)
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			remote:FireClient(player, "Bought", key)
			push(player)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

---------------------------------------------------------------- extra lives
local livesUsed = {}
local function watchDeath(player, character)
	local h = character:WaitForChild("Humanoid", 10)
	if not h then
		return
	end
	h.Died:Connect(function()
		if state:GetAttribute("Phase") ~= "Playing" or player:GetAttribute("Escaped") then
			return
		end
		local d = data[player]
		local used = livesUsed[player] or 0
		if d and d.lives > 0 and used < R.MAX_LIVES_PER_MATCH then
			d.lives -= 1
			livesUsed[player] = used + 1
			push(player)
			remote:FireClient(player, "Comeback", 4, d.lives)
			player:SetAttribute("ComingBack", true) -- keeps the match going while you wait
			task.delay(4, function()
				player:SetAttribute("ComingBack", nil)
				if player.Parent and state:GetAttribute("Phase") == "Playing" and player.Character == character then
					player:LoadCharacter()
					for _, p in Players:GetPlayers() do
						remote:FireClient(p, "Toast", player.DisplayName .. " used an Extra Life!")
					end
				end
			end)
		else
			local capped = used >= R.MAX_LIVES_PER_MATCH
			remote:FireClient(player, "Down", d and d.lives or 0, capped)
			local info = R.Shop.Life1
			if not capped and (STUDIO or info.Id ~= 0) then
				-- a short window to grab an Extra Life before the match ends
				player:SetAttribute("ComingBack", true)
				task.delay(10, function()
					if player.Character == character or not player.Parent then
						player:SetAttribute("ComingBack", nil)
					end
				end)
			end
		end
	end)
end

remote.OnServerEvent:Connect(function(player, action, arg)
	local d = data[player]
	if not d then
		return
	end
	if action == "Open" then
		open(player)
	elseif action == "Equip" and typeof(arg) == "string" and table.find(d.owned, arg) then
		local slot = R.Items[arg].Slot
		d.equip[slot] = d.equip[slot] ~= arg and arg or nil -- clicking the equipped one takes it off
		push(player)
		skinAll(player)
		refreshTrail(player)
	elseif action == "Buy" and typeof(arg) == "string" then
		buy(player, arg)
	elseif action == "Settings" and typeof(arg) == "table" then
		-- only these four, only sane values
		local clean = {}
		if typeof(arg.SfxVolume) == "number" then clean.SfxVolume = math.clamp(arg.SfxVolume, 0, 1) end
		if typeof(arg.Fov) == "number" then clean.Fov = math.clamp(math.floor(arg.Fov), 60, 100) end
		if typeof(arg.CandyGore) == "boolean" then clean.CandyGore = arg.CandyGore end
		if typeof(arg.NoShake) == "boolean" then clean.NoShake = arg.NoShake end
		d.settings = clean
		for k, v in clean do
			player:SetAttribute(k, v)
		end
	elseif action == "Remix" and d.passes.Remix and (arg == nil or typeof(arg) == "string") then
		d.remix = arg
		if arg then
			state:SetAttribute("MapRemix", arg) -- the last owner to pick sets the next match's look
			state:SetAttribute("MapRemixBy", player.DisplayName)
		end
		push(player)
	elseif action == "UseLife" and d.lives > 0 and state:GetAttribute("Phase") == "Playing" and not player:GetAttribute("Escaped") then
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local used = livesUsed[player] or 0
		if (not h or h.Health <= 0) and used < R.MAX_LIVES_PER_MATCH then
			d.lives -= 1
			livesUsed[player] = used + 1
			push(player)
			player:SetAttribute("ComingBack", nil)
			player:LoadCharacter()
		end
	elseif action == "Plant" and loaded[player] and typeof(arg) == "table" then
		local ok, why = Farm.plant(d.farm, arg.slot, arg.seed, now())
		if ok then
			push(player)
		else
			remote:FireClient(player, "Toast", "Can't plant: " .. tostring(why))
		end
	elseif action == "Harvest" and loaded[player] then
		local got = {}
		if arg == "All" then
			got = Farm.harvestAll(d.farm, now())
		else
			local ok, reward = Farm.harvest(d.farm, arg, now())
			if ok then
				got = { reward }
			end
		end
		if #got > 0 then
			for _, r in got do
				remote:FireClient(player, "Toast", ("Harvested %dx %s!"):format(r.count, r.weapon))
			end
			push(player)
			task.spawn(save, player) -- harvests are worth saving right away
		end
	elseif action == "Hello" then
		push(player)
	end
end)

---------------------------------------------------------------- the farm yard (lobby only)
do
	local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
	local inMatchServer = Config.MATCH_PLACE_ID ~= 0 and game.PlaceId == Config.MATCH_PLACE_ID
	local yardModule = script.Parent:FindFirstChild("FarmYard")
	if yardModule and not inMatchServer then
		require(yardModule).Start({
			getFarm = function(player)
				local d = data[player]
				return d and loaded[player] and d.farm or nil
			end,
			changed = function(player)
				push(player)
				task.spawn(save, player)
			end,
			toast = function(player, text)
				remote:FireClient(player, "Toast", text)
			end,
			now = now,
		})
	end
end

---------------------------------------------------------------- map remix
local REMIX_FOLDER = "MapRemixFx"
local function clearRemix()
	for _, holder in { Lighting, workspace } do
		local f = holder:FindFirstChild(REMIX_FOLDER)
		if f then
			f:Destroy()
		end
	end
end

local function applyRemix(key)
	clearRemix()
	local store = workspace:FindFirstChild("Store")
	if not (store and key) then
		return
	end
	local fxLight = Instance.new("Folder")
	fxLight.Name = REMIX_FOLDER
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Parent = fxLight
	local fxWorld = Instance.new("Folder")
	fxWorld.Name = REMIX_FOLDER
	local cf, size = store:GetBoundingBox()
	local floors = {}
	for _, p in store:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Floor" and p.Position.Y < cf.Position.Y then
			table.insert(floors, p)
			for _, t in p:GetChildren() do -- carpet textures would hide the new look
				if t:IsA("Texture") or t:IsA("Decal") or t:IsA("SurfaceAppearance") then
					t:Destroy()
				end
			end
		end
	end
	if key == "Snow" then
		cc.TintColor, cc.Brightness, cc.Saturation = Color3.fromRGB(225, 240, 255), 0.05, -0.15
		for _, p in floors do
			p.Color, p.Material = Color3.fromRGB(240, 246, 255), Enum.Material.Snow
		end
		local sky = Instance.new("Part")
		sky.Name = "SnowCloud"
		sky.Anchored, sky.CanCollide, sky.CanQuery, sky.CanTouch, sky.Transparency = true, false, false, false, 1
		sky.Size = Vector3.new(size.X, 1, size.Z)
		sky.CFrame = cf * CFrame.new(0, size.Y / 2 + 6, 0)
		sky.Parent = fxWorld
		local snow = Instance.new("ParticleEmitter")
		snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
		snow.Size = NumberSequence.new(0.35)
		snow.Rate, snow.Lifetime, snow.Speed = 120, NumberRange.new(6, 9), NumberRange.new(4, 7)
		snow.EmissionDirection = Enum.NormalId.Bottom
		snow.SpreadAngle = Vector2.new(12, 12)
		snow.LightEmission = 0.3
		snow.Parent = sky
	elseif key == "Disco" then
		cc.TintColor, cc.Contrast, cc.Saturation = Color3.fromRGB(225, 205, 255), 0.12, 0.3
		for i, p in floors do
			p.Color = i % 2 == 0 and Color3.fromRGB(150, 80, 210) or Color3.fromRGB(235, 110, 190)
			p.Material = Enum.Material.SmoothPlastic
		end
		local colors = { Color3.fromRGB(255, 80, 200), Color3.fromRGB(80, 200, 255), Color3.fromRGB(255, 220, 80), Color3.fromRGB(120, 255, 140) }
		for i = 1, 6 do
			local bulb = Instance.new("Part")
			bulb.Name = "DiscoLight"
			bulb.Shape = Enum.PartType.Ball
			bulb.Size = Vector3.new(1.4, 1.4, 1.4)
			bulb.Anchored, bulb.CanCollide, bulb.CanQuery, bulb.CanTouch = true, false, false, false
			bulb.Material = Enum.Material.Neon
			bulb.Color = colors[(i - 1) % #colors + 1]
			local x = (i - 3.5) / 3 * size.X * 0.4
			local z = (i % 2 == 0 and 1 or -1) * size.Z * 0.2
			bulb.CFrame = cf * CFrame.new(x, size.Y / 2 - 3, z)
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness, light.Shadows = bulb.Color, 40, 2.5, false
			light.Parent = bulb
			bulb.Parent = fxWorld
		end
		task.spawn(function() -- the lights swap colours on the beat
			local beat = 0
			while fxWorld.Parent do
				beat += 1
				for i, bulb in fxWorld:GetChildren() do
					local c = colors[(i + beat) % #colors + 1]
					bulb.Color = c
					bulb.PointLight.Color = c
				end
				task.wait(0.5)
			end
		end)
	elseif key == "Sunset" then
		cc.TintColor, cc.Brightness, cc.Saturation = Color3.fromRGB(255, 215, 180), 0.03, 0.2
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity, bloom.Size, bloom.Threshold = 0.5, 30, 1.2
		bloom.Parent = fxLight
	end
	fxLight.Parent = Lighting
	fxWorld.Parent = workspace
end

local lastPhase = state:GetAttribute("Phase")
state:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = state:GetAttribute("Phase")
	for _, p in Players:GetPlayers() do
		p:SetAttribute("ComingBack", nil)
	end
	if phase == "Playing" and lastPhase ~= "Playing" then
		table.clear(livesUsed)
		local key = state:GetAttribute("MapRemix")
		-- only remix while an owner is still here
		local ok = false
		for _, p in Players:GetPlayers() do
			if data[p] and data[p].passes.Remix and data[p].remix then
				ok = true
			end
		end
		if key and ok then
			task.wait(0.2) -- after the map is dressed
			applyRemix(key)
			for _, p in Players:GetPlayers() do
				remote:FireClient(p, "Toast", ("MAP REMIX: %s  (thanks %s!)"):format(key:upper(), state:GetAttribute("MapRemixBy") or "a friend"))
			end
		end
	elseif phase ~= "Playing" then
		clearRemix()
	end
	lastPhase = phase
	for _, p in Players:GetPlayers() do
		refreshTrail(p)
	end
end)

---------------------------------------------------------------- players
local function watchTools(player, holder)
	holder.ChildAdded:Connect(function(t)
		task.defer(skinTool, player, t)
	end)
	for _, t in holder:GetChildren() do
		skinTool(player, t)
	end
end

local function onPlayer(player)
	local readOk, saved = load(player)
	if not player.Parent then
		return
	end
	local d = blank()
	if typeof(saved) == "table" then
		for k, v in saved do
			d[k] = v
		end
	end
	d.farm = Farm.sanitize(d.farm, now()) -- saved farms are never trusted as-is
	if not d.farmStarter then -- first visit: a few seeds to learn on (farm is safe from raids for 10 matches)
		d.farmStarter = true
		Farm.addSeeds(d.farm, "PistolBean", 2)
		Farm.addSeeds(d.farm, "AmmoSprout", 2)
		Farm.addSeeds(d.farm, "SmgVine", 1)
	end
	data[player] = d
	loaded[player] = true
	owned[player] = readOk and store ~= nil or nil
	if store and not readOk then
		remote:FireClient(player, "Toast", "Couldn't load your progress. Playing on, but this visit won't save. Rejoin to try again.")
	end
	for k, v in data[player].settings or {} do
		player:SetAttribute(k, v) -- SETTINGS menu choices come back every visit
	end
	daily(player)
	ensureQuests(data[player])
	-- lifetime Wins and KOs on the player list, like the big games show
	local d0 = data[player]
	local ls = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	ls.Name = "leaderstats"
	local function stat(name, value)
		local v = ls:FindFirstChild(name) or Instance.new("IntValue")
		v.Name, v.Value = name, value
		v.Parent = ls
		return v
	end
	local winsStat, kosStat = stat("Wins", d0.wins or 0), stat("KOs", d0.kos or 0)
	ls.Parent = player
	local lastKills = player:GetAttribute("Kills") or 0
	player:GetAttributeChangedSignal("Kills"):Connect(function()
		local k = player:GetAttribute("Kills") or 0
		if k > lastKills then
			d0.kos = (d0.kos or 0) + (k - lastKills)
			kosStat.Value = d0.kos
			questBump(player, "kos", k - lastKills)
		end
		lastKills = k
	end)
	local lastHs = player:GetAttribute("Headshots") or 0
	player:GetAttributeChangedSignal("Headshots"):Connect(function()
		local h = player:GetAttribute("Headshots") or 0
		if h > lastHs then
			questBump(player, "hs", h - lastHs)
		end
		lastHs = h
	end)
	player:GetAttributeChangedSignal("MatchWon"):Connect(function()
		if player:GetAttribute("MatchWon") then
			d0.wins = (d0.wins or 0) + 1
			winsStat.Value = d0.wins
			questBump(player, "wins", 1)
		end
	end)
	player:SetAttribute("FriendBoost", hasFriendHere(player))
	player.ChildAdded:Connect(function(c)
		if c:IsA("Backpack") then
			watchTools(player, c)
		end
	end)
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then
		watchTools(player, bp)
	end
	local function onCharacter(character)
		watchTools(player, character)
		task.defer(refreshTrail, player)
		task.spawn(watchDeath, player, character)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
	push(player)
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end
Players.PlayerAdded:Connect(function()
	for _, p in Players:GetPlayers() do -- someone new might be a friend
		task.spawn(function()
			p:SetAttribute("FriendBoost", hasFriendHere(p))
		end)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	save(player, true) -- release the lock so the next server (match or lobby) can load at once
	data[player], loaded[player], livesUsed[player], owned[player] = nil, nil, nil, nil
	for _, p in Players:GetPlayers() do
		if p ~= player then
			p:SetAttribute("FriendBoost", hasFriendHere(p))
		end
	end
end)
game:BindToClose(function()
	local left = 0
	for _, p in Players:GetPlayers() do
		left += 1
		task.spawn(function() -- in parallel: shutdown only gives about 30 s
			save(p, true)
			left -= 1
		end)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 25 do
		task.wait(0.2)
	end
end)

-- Studio test hooks (run in the command bar while playing): _G.Rewards.give(player, spins) / .fast(seconds)
if STUDIO then
	-- command bar: player:SetAttribute("TestSpins", 5) adds 5 spins
	local function hook(p)
		p:GetAttributeChangedSignal("TestSpins"):Connect(function()
			local n = p:GetAttribute("TestSpins")
			if n and data[p] then
				data[p].spins += n
				p:SetAttribute("TestSpins", nil)
				push(p)
			end
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	_G.Rewards = {
		give = function(player, n)
			data[player].spins += n
			push(player)
		end,
		data = data,
		push = push,
		fast = function(s)
			R.SPIN_EVERY = s
		end,
	}
end

local saveClock, boostClock = 0, 0
-- first matches: three quick coach tips for new players (uses the toast slot, so it never covers other HUD)
local COACH = {
	"TIP: Minions hunt by sight. Hide to lose them!",
	"TIP: Grabbed? Hit the key on screen fast!",
	"TIP: Grab weapons, then find the way out!",
}
local coached = {}
state:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = state:GetAttribute("Phase")
	if phase == "Playing" then
		for _, p in Players:GetPlayers() do
			local d = data[p]
			if d and (d.matches or 0) < 2 and not coached[p] then
				coached[p] = true
				task.spawn(function()
					task.wait(5)
					for _, tip in COACH do
						if state:GetAttribute("Phase") ~= "Playing" or not p.Parent then
							break
						end
						remote:FireClient(p, "Toast", tip)
						task.wait(8)
					end
				end)
			end
		end
	elseif phase == "Ended" then
		for _, p in Players:GetPlayers() do
			local d = data[p]
			if d then
				d.matches = (d.matches or 0) + 1
				questBump(p, "matches", 1)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	coached[p] = nil
end)

while true do
	local dt = task.wait(1)
	saveClock += dt
	boostClock += dt
	for player, d in data do
		if player.Parent and loaded[player] then
			local mul = player:GetAttribute("FriendBoost") and R.FRIEND_BONUS or 1
			d.secs += dt * mul
			if d.secs >= R.SPIN_EVERY then
				d.secs -= R.SPIN_EVERY
				d.spins += 1
				remote:FireClient(player, "Toast", "You earned a Lucky Block spin!")
				push(player)
			end
		end
	end
	if boostClock >= 15 then -- keep progress bars honest and expire old boosts
		boostClock = 0
		for player in data do
			push(player)
			refreshTrail(player)
		end
	end
	if saveClock >= 90 then
		saveClock = 0
		for player in data do
			task.spawn(save, player)
		end
	end
end
