--[[ FarmData (ModuleScript, ReplicatedStorage): the weapon-growing farm. Seeds, growth stages and the rules
     for planting and harvesting. Growth is pure timestamp math (planted-at + grow time), so a farm keeps
     growing while its owner is offline or in a match, and nothing runs every frame. The server owns the
     real farm (saved with the player's rewards data); the client may require this to draw stages.
     Drafted with FreeLLMAPI (gpt-oss-120b seeds, north-mini-code logic), reviewed and fixed by Claude. ]]
local Farm = {}
local rgb = Color3.fromRGB
local Seeds = {
	["PistolBean"] = {
		Name = "Pocket Pistol Bean",
		Kind = "Pistol",
		Rarity = "Common",
		GrowSeconds = 300,
		Weapon = "Pistol",
		Count = 1,
		Color = rgb(255, 0, 0),
	},
	["AmmoSprout"] = {
		Name = "Ammo Sprout",
		Kind = "Ammo",
		Rarity = "Common",
		GrowSeconds = 400,
		Weapon = "Ammo",
		Count = 30,
		Color = rgb(255, 165, 0),
	},
	["SmgVine"] = {
		Name = "SMG Vine",
		Kind = "SMG",
		Rarity = "Common",
		GrowSeconds = 250,
		Weapon = "SMG",
		Count = 1,
		Color = rgb(0, 255, 0),
	},
	["ShotgunGourd"] = {
		Name = "Shotgun Gourd",
		Kind = "Shotgun",
		Rarity = "Rare",
		GrowSeconds = 1200,
		Weapon = "Shotgun",
		Count = 1,
		Color = rgb(0, 255, 255),
	},
	["GripRoot"] = {
		Name = "Grip Root",
		Kind = "Attachment",
		Rarity = "Common",
		GrowSeconds = 1300,
		Weapon = "Grip",
		Count = 1,
		Color = rgb(128, 0, 128),
	},
	["SightBulb"] = {
		Name = "Sight Bulb",
		Kind = "Attachment",
		Rarity = "Rare",
		GrowSeconds = 1100,
		Weapon = "Sight",
		Count = 1,
		Color = rgb(255, 255, 0),
	},
	["ArStalk"] = {
		Name = "AR Stalk",
		Kind = "AR",
		Rarity = "Rare",
		GrowSeconds = 1150,
		Weapon = "AR",
		Count = 1,
		Color = rgb(0, 0, 255),
	},
	["LaserLily"] = {
		Name = "Laser Lily",
		Kind = "Attachment",
		Rarity = "Epic",
		GrowSeconds = 3000,
		Weapon = "Laser",
		Count = 1,
		Color = rgb(255, 0, 255),
	},
	["ExtMagMelon"] = {
		Name = "ExtMag Melon",
		Kind = "Attachment",
		Rarity = "Epic",
		GrowSeconds = 3200,
		Weapon = "ExtMag",
		Count = 1,
		Color = rgb(127, 255, 0),
	},
	["RifleTree"] = {
		Name = "Rifle Tree",
		Kind = "Rifle",
		Rarity = "Epic",
		GrowSeconds = 3500,
		Weapon = "Rifle",
		Count = 1,
		Color = rgb(0, 255, 127),
	},
	["RocketPod"] = {
		Name = "Rocket Pod",
		Kind = "Rocket",
		Rarity = "Legendary",
		GrowSeconds = 8000,
		Weapon = "Rocket",
		Count = 1,
		Color = rgb(255, 215, 0),
	},
	["GoldenAmmoCorn"] = {
		Name = "Golden Ammo Corn",
		Kind = "Ammo",
		Rarity = "Legendary",
		GrowSeconds = 9000,
		Weapon = "Ammo",
		Count = 120,
		Color = rgb(255, 223, 0),
	},
}
Farm.Seeds = Seeds

Farm.START_SLOTS = 4
Farm.MAX_SLOTS = 12
Farm.STAGES = { "Seed", "Sprout", "Developing", "Mature", "Harvestable" }
local STAGE_AT = { 0, 0.15, 0.45, 0.8, 1 }

function Farm.new()
	local self = {
		slots = Farm.START_SLOTS,
		plots = {},
		seeds = {},
		arsenal = {},
		harvested = 0
	}
	return self
end

function Farm.sanitize(f, now)
	local out = Farm.new()
	if typeof(f) == "table" then
		if typeof(f.slots) == "number" then
			out.slots = math.clamp(math.floor(f.slots), Farm.START_SLOTS, Farm.MAX_SLOTS)
		end
		if typeof(f.plots) == "table" then
			for key, plot in pairs(f.plots) do
				if typeof(key) == "string" then
					local slot = tonumber(key)
					if slot and slot >= 1 and slot <= out.slots then
						if typeof(plot) == "table" and typeof(plot.seed) == "string" and typeof(plot.at) == "number" then
							if Seeds[plot.seed] then
								local at = math.min(plot.at, now)
								out.plots[key] = { seed = plot.seed, at = at }
							end
						end
					end
				end
			end
		end
		if typeof(f.seeds) == "table" then
			for id, cnt in pairs(f.seeds) do
				if typeof(id) == "string" and Seeds[id] and typeof(cnt) == "number" and cnt == cnt then
					local c = math.floor(cnt)
					if c > 0 then
						out.seeds[id] = c
					end
				end
			end
		end
		if typeof(f.arsenal) == "table" then
			for weapon, cnt in pairs(f.arsenal) do
				if typeof(weapon) == "string" and typeof(cnt) == "number" and cnt == cnt then
					local c = math.floor(cnt)
					if c > 0 then
						out.arsenal[weapon] = c
					end
				end
			end
		end
		if typeof(f.harvested) == "number" and f.harvested >= 0 then
			out.harvested = math.floor(f.harvested)
		end
	end
	return out
end

function Farm.progress(plot, now)
	local grow = Seeds[plot.seed].GrowSeconds
	local elapsed = now - plot.at
	local prog = elapsed / grow
	return math.clamp(prog, 0, 1)
end

function Farm.stageOf(plot, now)
	local prog = Farm.progress(plot, now)
	for i = #Farm.STAGES, 1, -1 do -- highest stage reached wins
		if prog >= STAGE_AT[i] then
			return i, Farm.STAGES[i]
		end
	end
	return 1, Farm.STAGES[1]
end

function Farm.secondsLeft(plot, now)
	local grow = Seeds[plot.seed].GrowSeconds
	local remaining = plot.at + grow - now
	return math.max(0, math.ceil(remaining))
end

function Farm.addSeeds(f, seedId, n)
	if Seeds[seedId] and typeof(n) == "number" and n == n and n < 1e6 then
		local add = math.floor(n)
		if add > 0 then
			f.seeds[seedId] = (f.seeds[seedId] or 0) + add
			return true
		end
	end
	return false
end

function Farm.plant(f, slot, seedId, now)
	if typeof(slot) == "number" and slot == math.floor(slot) then
		if slot < 1 or slot > f.slots then
			return false, "Invalid slot"
		end
		local key = tostring(slot)
		if f.plots[key] then
			return false, "Slot occupied"
		end
		if not Seeds[seedId] then
			return false, "Unknown seed"
		end
		if not f.seeds[seedId] or f.seeds[seedId] < 1 then
			return false, "Not enough seeds"
		end
		f.seeds[seedId] = f.seeds[seedId] - 1
		if f.seeds[seedId] == 0 then
			f.seeds[seedId] = nil
		end
		f.plots[key] = { seed = seedId, at = now }
		return true
	end
	return false, "Invalid slot type"
end

function Farm.harvest(f, slot, now)
	if typeof(slot) == "number" and slot == math.floor(slot) then
		local key = tostring(slot)
		local plot = f.plots[key]
		if not plot then
			return false, "No plot"
		end
		local stage, _ = Farm.stageOf(plot, now)
		if stage ~= 5 then
			return false, "Not ready"
		end
		local seedId = plot.seed
		local weapon = Seeds[seedId].Weapon
		local count = Seeds[seedId].Count
		f.plots[key] = nil
		f.arsenal[weapon] = (f.arsenal[weapon] or 0) + count
		f.harvested += 1
		return true, { weapon = weapon, count = count, seed = seedId }
	end
	return false, "Invalid slot"
end

function Farm.harvestAll(f, now)
	local rewards = {}
	for key, plot in pairs(f.plots) do
		local stage, _ = Farm.stageOf(plot, now)
		if stage == 5 then
			local slot = tonumber(key)
			local success, reward = Farm.harvest(f, slot, now)
			if success then
				table.insert(rewards, reward)
			end
		end
	end
	return rewards
end

return Farm
