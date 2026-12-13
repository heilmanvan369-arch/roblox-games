--[[
	Weapons (ModuleScript, ReplicatedStorage) - every gun in the game, 24 of them.
	The one gun system (MinionGame shoots, MinionClient draws) reads everything from here.

	Class / Sub     what it is (Light: Pistol, SMG - Medium: Rifle, Shotgun, DMR - Heavy: LMG, Sniper, Launcher)
	Model           ServerStorage > GunModels > [Model] (made from the Carbon Engine meshes, models only)
	Damage          per bullet (per pellet for shotguns) against players (100 health); HeadMult for headshots
	RPM             rounds per minute;  Modes: Semi / Auto / Burst / Pump / Bolt (first one is the default)
	Mag, Reload     magazine size, seconds to reload
	RecoilV / H     camera kick per shot (degrees up, degrees of side wobble)
	Spread, Ads     cone in degrees from the hip / while aiming (right mouse, first person)
	Range           studs;  Pellets: shotguns;  Blast / BlastRadius: the launcher
	Slots           which attachment slots it takes (Sight, Muzzle, Grip, Laser, Mag)
	Weight          how likely it turns up as a Domino's pickup within its class
	Sound           the shot (rbxassetid); Volume
]]

local ALL = { Sight = true, Muzzle = true, Grip = true, Laser = true, Mag = true }
local PISTOL = { Sight = true, Muzzle = true, Laser = true, Mag = true }
local SHOTGUN = { Sight = true, Laser = true, Grip = true, Mag = true }

local Weapons = {
	-- LIGHT: pistols
	{ Id = "CouchBlaster", Name = "Couch Blaster", Class = "Light", Sub = "Pistol", Model = "CouchBlaster", Damage = 20, HeadMult = 5, RPM = 300, Modes = { "Semi" }, Mag = 7, Reload = 1.2, RecoilV = 2.2, RecoilH = 0.6, Spread = 2.2, Ads = 0.8, Range = 300, Slots = PISTOL, Weight = 4, Sound = "381603666", Volume = 0.7 },
	{ Id = "M9", Name = "M9", Class = "Light", Sub = "Pistol", Model = "M9", Damage = 18, HeadMult = 4, RPM = 380, Modes = { "Semi" }, Mag = 15, Reload = 1.3, RecoilV = 1.8, RecoilH = 0.5, Spread = 2, Ads = 0.7, Range = 300, Slots = PISTOL, Weight = 4, Sound = "381603666", Volume = 0.7 },
	{ Id = "HandCannon", Name = "Hand Cannon", Class = "Light", Sub = "Pistol", Model = "HandCannon", Damage = 42, HeadMult = 2.5, RPM = 140, Modes = { "Semi" }, Mag = 6, Reload = 2, RecoilV = 6, RecoilH = 1.5, Spread = 2.6, Ads = 0.6, Range = 320, Slots = { Sight = true, Laser = true }, Weight = 2, Sound = "988205199", Volume = 0.6 },
	-- LIGHT: SMGs
	{ Id = "MP5", Name = "MP5", Class = "Light", Sub = "SMG", Model = "MP5", Damage = 15, HeadMult = 3, RPM = 800, Modes = { "Auto", "Semi" }, Mag = 30, Reload = 1.8, RecoilV = 1.1, RecoilH = 0.7, Spread = 3, Ads = 1.2, Range = 220, Slots = ALL, Weight = 3, Sound = "283876003", Volume = 0.6 },
	{ Id = "MP7", Name = "MP7A1", Class = "Light", Sub = "SMG", Model = "MP7A1", Damage = 13, HeadMult = 3, RPM = 950, Modes = { "Auto", "Semi" }, Mag = 40, Reload = 1.9, RecoilV = 0.9, RecoilH = 0.8, Spread = 3.2, Ads = 1.3, Range = 200, Slots = ALL, Weight = 3, Sound = "283876003", Volume = 0.55 },
	{ Id = "UMP45", Name = "UMP45", Class = "Light", Sub = "SMG", Model = "UMP45", Damage = 19, HeadMult = 3, RPM = 600, Modes = { "Auto", "Semi" }, Mag = 25, Reload = 2, RecoilV = 1.4, RecoilH = 0.6, Spread = 2.8, Ads = 1.1, Range = 230, Slots = ALL, Weight = 3, Sound = "283876003", Volume = 0.65 },
	{ Id = "Vector", Name = "Vector", Class = "Light", Sub = "SMG", Model = "KRISS VECTOR", Damage = 12, HeadMult = 3, RPM = 1100, Modes = { "Auto", "Burst" }, Mag = 25, Reload = 1.8, RecoilV = 0.8, RecoilH = 0.9, Spread = 3.4, Ads = 1.3, Range = 190, Slots = ALL, Weight = 2, Sound = "283876003", Volume = 0.55 },
	{ Id = "PDW", Name = "SCAR PDW", Class = "Light", Sub = "SMG", Model = "SCAR PDW", Damage = 16, HeadMult = 3, RPM = 750, Modes = { "Auto", "Semi" }, Mag = 30, Reload = 1.9, RecoilV = 1.2, RecoilH = 0.6, Spread = 2.9, Ads = 1.1, Range = 230, Slots = ALL, Weight = 3, Sound = "283876003", Volume = 0.6 },
	-- MEDIUM: rifles
	{ Id = "M4A1", Name = "M4A1", Class = "Medium", Sub = "Rifle", Model = "M4A1", Damage = 22, HeadMult = 3, RPM = 750, Modes = { "Auto", "Burst", "Semi" }, Mag = 30, Reload = 2.2, RecoilV = 1.5, RecoilH = 0.5, Spread = 2.6, Ads = 0.6, Range = 400, Slots = ALL, Weight = 3, Sound = "3017057413", Volume = 0.7 },
	{ Id = "AK47", Name = "AK-47", Class = "Medium", Sub = "Rifle", Model = "AK47", Damage = 27, HeadMult = 3, RPM = 600, Modes = { "Auto", "Semi" }, Mag = 30, Reload = 2.4, RecoilV = 2.1, RecoilH = 0.9, Spread = 2.9, Ads = 0.7, Range = 400, Slots = ALL, Weight = 3, Sound = "3017057413", Volume = 0.75 },
	{ Id = "HK416", Name = "HK416", Class = "Medium", Sub = "Rifle", Model = "HK416", Damage = 23, HeadMult = 3, RPM = 800, Modes = { "Auto", "Semi" }, Mag = 30, Reload = 2.2, RecoilV = 1.4, RecoilH = 0.5, Spread = 2.5, Ads = 0.55, Range = 420, Slots = ALL, Weight = 3, Sound = "3017057413", Volume = 0.7 },
	{ Id = "FAMAS", Name = "FAMAS", Class = "Medium", Sub = "Rifle", Model = "FAMAS", Damage = 21, HeadMult = 3, RPM = 950, Modes = { "Burst", "Auto" }, Mag = 25, Reload = 2.3, RecoilV = 1.3, RecoilH = 0.7, Spread = 2.6, Ads = 0.6, Range = 380, Slots = ALL, Weight = 2, Sound = "3017057413", Volume = 0.7 },
	{ Id = "L85", Name = "L85A2", Class = "Medium", Sub = "Rifle", Model = "L85A2", Damage = 22, HeadMult = 3, RPM = 700, Modes = { "Auto", "Semi" }, Mag = 30, Reload = 2.4, RecoilV = 1.3, RecoilH = 0.4, Spread = 2.4, Ads = 0.5, Range = 420, Slots = ALL, Weight = 2, Sound = "3017057413", Volume = 0.7 },
	{ Id = "SCARH", Name = "SCAR-H", Class = "Medium", Sub = "Rifle", Model = "SCAR-H", Damage = 31, HeadMult = 3, RPM = 600, Modes = { "Auto", "Semi" }, Mag = 20, Reload = 2.4, RecoilV = 2.4, RecoilH = 0.8, Spread = 2.6, Ads = 0.5, Range = 450, Slots = ALL, Weight = 2, Sound = "3017057413", Volume = 0.8 },
	-- MEDIUM: shotguns (Damage is per pellet)
	{ Id = "Pump", Name = "Hood Pump", Class = "Medium", Sub = "Shotgun", Model = "Pump", Damage = 11, Pellets = 8, HeadMult = 1.5, RPM = 70, Modes = { "Pump" }, Mag = 6, Reload = 2.8, RecoilV = 5, RecoilH = 1.2, Spread = 6, Ads = 4.5, Range = 90, Slots = SHOTGUN, Weight = 3, Sound = "988205199", Volume = 0.8 },
	{ Id = "Auto12", Name = "Auto-12", Class = "Medium", Sub = "Shotgun", Model = "Auto12", Damage = 9, Pellets = 8, HeadMult = 1.5, RPM = 200, Modes = { "Semi" }, Mag = 8, Reload = 2.6, RecoilV = 4, RecoilH = 1.2, Spread = 6.5, Ads = 5, Range = 80, Slots = SHOTGUN, Weight = 2, Sound = "988205199", Volume = 0.75 },
	{ Id = "SawedOff", Name = "Sawed-Off", Class = "Medium", Sub = "Shotgun", Model = "SawedOff", Damage = 13, Pellets = 8, HeadMult = 1.5, RPM = 150, Modes = { "Semi" }, Mag = 2, Reload = 2, RecoilV = 7, RecoilH = 2, Spread = 9, Ads = 7, Range = 55, Slots = { Laser = true }, Weight = 3, Sound = "988205199", Volume = 0.85 },
	-- MEDIUM: marksman
	{ Id = "M110", Name = "M110", Class = "Medium", Sub = "DMR", Model = "M110", Damage = 45, HeadMult = 2.5, RPM = 300, Modes = { "Semi" }, Mag = 20, Reload = 2.6, RecoilV = 3.2, RecoilH = 0.6, Spread = 2.8, Ads = 0.25, Range = 600, Slots = ALL, Weight = 2, Sound = "3017057413", Volume = 0.85 },
	-- HEAVY: LMGs
	{ Id = "M240", Name = "M240B", Class = "Heavy", Sub = "LMG", Model = "M240B", Damage = 28, HeadMult = 2.5, RPM = 650, Modes = { "Auto" }, Mag = 100, Reload = 5, RecoilV = 1.9, RecoilH = 1.1, Spread = 3.8, Ads = 1.2, Range = 450, Slots = { Sight = true, Grip = true, Laser = true }, Weight = 2, Sound = "3017057413", Volume = 0.85 },
	{ Id = "Mk48", Name = "Mk 48", Class = "Heavy", Sub = "LMG", Model = "Mk48Mod0", Damage = 26, HeadMult = 2.5, RPM = 700, Modes = { "Auto" }, Mag = 100, Reload = 5, RecoilV = 1.8, RecoilH = 1.1, Spread = 3.6, Ads = 1.1, Range = 450, Slots = { Sight = true, Grip = true, Laser = true }, Weight = 2, Sound = "3017057413", Volume = 0.85 },
	{ Id = "M27", Name = "M27 IAR", Class = "Heavy", Sub = "LMG", Model = "M27", Damage = 24, HeadMult = 2.5, RPM = 750, Modes = { "Auto", "Semi" }, Mag = 50, Reload = 3.2, RecoilV = 1.5, RecoilH = 0.8, Spread = 3, Ads = 0.8, Range = 450, Slots = ALL, Weight = 2, Sound = "3017057413", Volume = 0.8 },
	-- HEAVY: snipers
	{ Id = "M82", Name = "Barrett M82", Class = "Heavy", Sub = "Sniper", Model = "Barret M82", Damage = 95, HeadMult = 2, RPM = 80, Modes = { "Semi" }, Mag = 10, Reload = 3.5, RecoilV = 9, RecoilH = 1.5, Spread = 6, Ads = 0.05, Range = 900, Slots = { Sight = true, Muzzle = true, Mag = true }, Weight = 1, Sound = "988205199", Volume = 1 },
	{ Id = "Hunter", Name = "Hunter Bolt", Class = "Heavy", Sub = "Sniper", Model = "BEOWULF TCR", Damage = 80, HeadMult = 2.5, RPM = 45, Modes = { "Bolt" }, Mag = 5, Reload = 3, RecoilV = 7, RecoilH = 1, Spread = 5, Ads = 0.04, Range = 900, Slots = { Sight = true, Muzzle = true, Mag = true }, Weight = 1.5, Sound = "988205199", Volume = 0.95 },
	-- HEAVY: launcher (rare)
	{ Id = "RPG", Name = "RPG", Class = "Heavy", Sub = "Launcher", Model = "RPG", Damage = 0, Blast = 85, BlastRadius = 14, HeadMult = 1, RPM = 30, Modes = { "Semi" }, Mag = 1, Reload = 3.5, RecoilV = 8, RecoilH = 1, Spread = 1.5, Ads = 0.5, Range = 500, Slots = {}, Weight = 0.25, Sound = "4635487897", Volume = 1 },
}

-- snipers come with a scope on
for _, w in Weapons do
	if w.Sub == "Sniper" then
		w.Default = { Sight = "Scope4x" }
	end
end

local byId = {}
for _, w in Weapons do
	byId[w.Id] = w
end

local M = { List = Weapons }
function M.Get(id)
	return byId[id]
end

-- Attachments: one per slot. Effects are multipliers (or flags) on the gun's stats.
M.Attachments = {
	RedDot = { Slot = "Sight", Name = "Red Dot", Zoom = 1.25, AdsSpread = 0.8 },
	Holo = { Slot = "Sight", Name = "Holo Sight", Zoom = 1.4, AdsSpread = 0.75 },
	Scope4x = { Slot = "Sight", Name = "4x Scope", Zoom = 4, AdsSpread = 0.4, AdsTime = 1.4 },
	Suppressor = { Slot = "Muzzle", Name = "Suppressor", Silent = true, Damage = 0.9 },
	Compensator = { Slot = "Muzzle", Name = "Compensator", Recoil = 0.7 },
	VertGrip = { Slot = "Grip", Name = "Vertical Grip", RecoilV = 0.65 },
	AngledGrip = { Slot = "Grip", Name = "Angled Grip", AdsTime = 0.6 },
	Laser = { Slot = "Laser", Name = "Laser", HipSpread = 0.6 },
	ExtMag = { Slot = "Mag", Name = "Extended Mag", Mag = 1.5, Reload = 1.25 },
}
M.SlotOrder = { "Sight", "Muzzle", "Grip", "Laser", "Mag" }

-- the gun's numbers with its attachments on (attachments = { Sight = "RedDot", ... })
function M.Stats(id, attachments)
	local w = byId[id]
	if not w then
		return nil
	end
	local s = table.clone(w)
	s.Zoom, s.AdsTime, s.Silent = 1, 1, false
	for slot, attId in attachments or {} do
		local a = M.Attachments[attId]
		if a and a.Slot == slot and w.Slots[slot] then
			s.Zoom = a.Zoom or s.Zoom
			s.Ads *= a.AdsSpread or 1
			s.AdsTime *= a.AdsTime or 1
			s.Silent = s.Silent or a.Silent == true
			s.Damage *= a.Damage or 1
			s.RecoilV *= (a.Recoil or 1) * (a.RecoilV or 1)
			s.RecoilH *= a.Recoil or 1
			s.Spread *= a.HipSpread or 1
			s.Mag = math.floor(s.Mag * (a.Mag or 1) + 0.5)
			s.Reload *= a.Reload or 1
		end
	end
	return s
end

-- a weighted random pick (Domino's pickups): first the class, then a gun in it
function M.Random(classWeights)
	classWeights = classWeights or { Light = 50, Medium = 35, Heavy = 15 }
	local total = 0
	for _, v in classWeights do
		total += v
	end
	local r, class = math.random() * total, "Light"
	for c, v in classWeights do
		r -= v
		if r <= 0 then
			class = c
			break
		end
	end
	local pool, sum = {}, 0
	for _, w in Weapons do
		if w.Class == class then
			table.insert(pool, w)
			sum += w.Weight
		end
	end
	local pick = math.random() * sum
	for _, w in pool do
		pick -= w.Weight
		if pick <= 0 then
			return w.Id
		end
	end
	return pool[1].Id
end

return M
