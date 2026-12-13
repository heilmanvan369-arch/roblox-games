--[[ ChaosConfig (ModuleScript, ReplicatedStorage)
     Every number for Chaos 1-5 in one place. Change these freely. ]]
local C = {}
local rgb = Color3.fromRGB

C.MATCH_PLACE_ID = 0 -- paste the match place's ID here after publishing (used by the lobby place)
C.LOBBY_PLACE_ID = 0 -- paste the lobby place's ID here (players go back after a match)
C.MAX_PLAYERS = 15

-- Dials = the MinionDials numbers this level uses. Feel: easy, not so easy, not easy, difficult, HARD.
-- Reach is the same at every level (a forgiving hitbox); higher levels grab more, lunge more,
-- see further, notice faster and need faster key mashing (QteMash presses in QteTime seconds).
C.Levels = {
	{ Name = "SUGAR RUSH", Rounds = 5, Waves = 2, WaveSize = 3, Grow = 1, RoundTime = 75, Elite = 0, PlayerDamage = 1, Color = rgb(255, 150, 200),
		Info = "Base map, base weapons, light minions",
		Dials = { MinionSpeed = 18, ChargeSpeed = 23, MinionHealth = 50, HitDamage = 15, EatChance = 0.02, MaxMinions = 12, Darkness = 0.1,
			Reach = 3.4, GrabChance = 0.3, ShoveChance = 0.45, LungeChance = 0.04, QteMash = 5, QteTime = 3.0, DodgeWindow = 0.75, GrabGap = 8, ViewRange = 60, DetectSpeed = 1.0, Craziness = 1.0 } },
	{ Name = "SOUR DROP", Rounds = 6, Waves = 2, WaveSize = 4, Grow = 1, RoundTime = 80, Elite = 0, PlayerDamage = 1, SkyDrops = true, Color = rgb(255, 200, 90),
		Info = "Sky drops rain weapons",
		Dials = { MinionSpeed = 20, ChargeSpeed = 26, MinionHealth = 60, HitDamage = 20, EatChance = 0.04, MaxMinions = 16, Darkness = 0.2,
			Reach = 3.4, GrabChance = 0.32, ShoveChance = 0.42, LungeChance = 0.08, QteMash = 7, QteTime = 2.8, DodgeWindow = 0.65, GrabGap = 7, ViewRange = 75, DetectSpeed = 1.3, Craziness = 1.2 } },
	{ Name = "BUBBLE TROUBLE", Rounds = 7, Waves = 3, WaveSize = 4, Grow = 1, RoundTime = 90, Elite = 0.05, PlayerDamage = 1, SkyDrops = true, GunGame = true, Tweaks = true, Color = rgb(110, 225, 180),
		Info = "Gun Game rounds and map changes",
		Dials = { MinionSpeed = 23, ChargeSpeed = 30, MinionHealth = 60, HitDamage = 25, EatChance = 0.07, MaxMinions = 22, Darkness = 0.3,
			Reach = 3.4, GrabChance = 0.35, ShoveChance = 0.38, LungeChance = 0.12, QteMash = 9, QteTime = 2.6, DodgeWindow = 0.55, GrabGap = 6, ViewRange = 90, DetectSpeed = 1.6, Craziness = 1.4 } },
	{ Name = "GRAPE PANIC", Rounds = 8, Waves = 3, WaveSize = 6, Grow = 1, RoundTime = 95, Elite = 0.2, PlayerDamage = 1.25, SkyDrops = true, GunGame = true, Tweaks = true, Color = rgb(170, 120, 255),
		Info = "Big hordes, elites, everyone hits harder",
		Dials = { MinionSpeed = 25, ChargeSpeed = 33, MinionHealth = 75, HitDamage = 34, EatChance = 0.1, MaxMinions = 28, Darkness = 0.4,
			Reach = 3.4, GrabChance = 0.38, ShoveChance = 0.34, LungeChance = 0.16, QteMash = 11, QteTime = 2.4, DodgeWindow = 0.48, GrabGap = 5, ViewRange = 105, DetectSpeed = 2.0, Craziness = 1.7 } },
	{ Name = "JAWBREAKER", Rounds = 10, Waves = 3, WaveSize = 7, Grow = 1, RoundTime = 100, Elite = 0.3, PlayerDamage = 1, Hardcore = true, SkyDrops = true, GunGame = true, Tweaks = true, Color = rgb(255, 85, 105),
		Info = "Hardcore: headshots kill, 3 body shots kill, rockets kill in 1 hit",
		Dials = { MinionSpeed = 27, ChargeSpeed = 36, MinionHealth = 90, HitDamage = 45, EatChance = 0.12, MaxMinions = 30, Darkness = 0.5,
			Reach = 3.4, GrabChance = 0.42, ShoveChance = 0.3, LungeChance = 0.22, QteMash = 14, QteTime = 2.2, DodgeWindow = 0.4, GrabGap = 4, ViewRange = 120, DetectSpeed = 2.6, Craziness = 2.0 } },
}

-- minions are a bit smaller than players (1 = the old size)
C.MinionSize = 0.8
for _, level in C.Levels do
	level.Dials.MinionSize = level.Dials.MinionSize or C.MinionSize
end

C.Intermission = 12
C.PerkTime = 12
C.EscapeTime = 150
C.LastStandTime = 300
C.EarlyEscapeChance = 0.25 -- from round 3 on, the lucky block can roll an escape early

function C.Slots(players)
	return math.max(1, math.ceil(players / 3))
end

-- Real-feeling guns. Damage, wall damage and how far a round punches through walls
-- all come from the caliber. Pen is spent per wall: drywall 1, wood 2, sheet metal 3, brick 6.
C.Calibers = {
	["9mm"] = { Damage = 22, Wall = 14, Pen = 2, Range = 120, Knock = 1, Crack = 1.05, Body = 0.9 },
	[".45 ACP"] = { Damage = 15, Wall = 16, Pen = 2, Range = 90, Knock = 1.2, Crack = 0.9, Body = 0.75 },
	["5.56"] = { Damage = 26, Wall = 20, Pen = 4, Range = 220, Knock = 1.1, Crack = 1.2, Body = 0.8 },
	["12 gauge"] = { Damage = 11, Wall = 12, Pen = 1, Range = 45, Knock = 1.6, Crack = 0.7, Body = 0.55 },
	[".308"] = { Damage = 70, Wall = 45, Pen = 7, Range = 400, Knock = 2.2, Crack = 0.85, Body = 0.5 },
	["40mm"] = { Damage = 120, Wall = 220, Pen = 0, Range = 300, Knock = 3, Crack = 0.5, Body = 0.4 },
}
C.WallStop = { Drywall = 1, Wood = 2, Metal = 3, Brick = 6 }
local GUNMETAL = rgb(48, 50, 56)
C.Weapons = {
	Pistol = { Name = "9mm Service Pistol", Caliber = "9mm", Damage = 22, Mag = 15, Gap = 0.14, Pellets = 1, Spread = 0.004, Recoil = 1.6, Color = GUNMETAL, Size = 1 , Zoom = 52, MinGap = 0.07 },
	SMG = { Name = ".45 Sub-Gun", Caliber = ".45 ACP", Damage = 15, Mag = 25, Gap = 0.075, Pellets = 1, Spread = 0.02, Recoil = 0.9, Auto = true, Color = rgb(40, 42, 46), Size = 1.25 , Zoom = 52, MinGap = 0.075 },
	Shotgun = { Name = "12 Gauge Pump", Caliber = "12 gauge", Damage = 11, Mag = 6, Gap = 0.8, Pellets = 9, Spread = 0.055, Recoil = 5, Color = rgb(92, 64, 44), Size = 1.7 , Zoom = 58, MinGap = 0.5 },
	AR = { Name = "5.56 Carbine", Caliber = "5.56", Damage = 26, Mag = 30, Gap = 0.09, Pellets = 1, Spread = 0.008, Recoil = 1.1, Auto = true, Color = rgb(70, 66, 54), Size = 1.9 , Zoom = 42, MinGap = 0.09 },
	Rifle = { Name = ".308 Bolt Rifle", Caliber = ".308", Damage = 70, Mag = 5, Gap = 1.1, Pellets = 1, Spread = 0, Recoil = 6, Color = rgb(88, 70, 50), Size = 2.2 , Zoom = 28, MinGap = 0.85 },
	Rocket = { Name = "40mm Launcher", Caliber = "40mm", Damage = 120, Mag = 1, Gap = 1.2, Pellets = 1, Spread = 0, Recoil = 6, Explosive = 14, Color = rgb(64, 72, 52), Size = 2.2 , Zoom = 50, MinGap = 1.2 },
}
-- Zoom = field of view while aiming (right mouse). MinGap = fastest you can pull the trigger
-- (semi-auto fires as fast as you click; recoil and heat make spam wild).
C.GunGameOrder = { "Pistol", "SMG", "Shotgun", "AR", "Rifle", "Rocket" }
C.GunGameKills = 2 -- kills per weapon

C.Modes = {
	Horde = { Title = "HORDE RUSH", Text = "Survive the waves!" },
	Bonk = { Title = "BONK BRAWL", Text = "Bats for everyone, no guns. Swing hard!" },
	Moon = { Title = "MOON BOUNCE", Text = "Low gravity. Everything floats!" },
	Blackout = { Title = "LIGHTS OUT", Text = "Dark round. Watch for glowing eyes..." },
	SkyDrop = { Title = "SKY DROPS", Text = "Crates are raining weapons!" },
	GunGame = { Title = "GUN GAME", Text = "Every 2 kills upgrades your gun!" },
}

-- Game-mode modifiers: picked at the slot machine on a HOME path, played ON TOP of the
-- level's difficulty for the whole match. "None" (the default) plays the level straight.
C.HomePlatforms = 10 -- platforms per HOME path; every 10th one has a slot machine with a chair
C.ModifierOrder = { "None", "Moon", "Blackout", "Bonk", "GunGame", "SkyDrop", "Frenzy" }
C.Modifiers = {
	None = { Title = "NO MODIFIER", Text = "Just the level, played straight", Color = rgb(235, 235, 235) },
	Moon = { Title = "MOON BOUNCE", Text = "Low gravity the whole match", Color = rgb(150, 200, 255) },
	Blackout = { Title = "LIGHTS OUT", Text = "Every round is pitch dark", Color = rgb(140, 120, 200) },
	Bonk = { Title = "BONK BRAWL", Text = "Bats only in every fight round", Color = rgb(255, 160, 90) },
	GunGame = { Title = "GUN GAME", Text = "Every fight round is Gun Game", Color = rgb(255, 210, 90) },
	SkyDrop = { Title = "SKY DROPS", Text = "Weapon crates rain all match", Color = rgb(120, 230, 140) },
	Frenzy = { Title = "HORDE FRENZY", Text = "Minion waves are 50% bigger", Color = rgb(255, 90, 110) },
}

C.Escapes = {
	DNA = { Title = "PERFECT DNA", Text = "Land heavy hits to drop a syringe, then reach the golden minion" },
	Chopper = { Title = "GYRO-CHOPPER", Text = "Push the chopper to the pad, keep it alive, grab a seat" },
	Switches = { Title = "ROOFTOP SWITCHES", Text = "Climb the ladders, flip every roof switch, then reach the beam" },
	LastStand = { Title = "LAST STAND", Text = "Hold out against the mega-wave, then reach the beam" },
	Skylight = { Title = "SKYLIGHT CLIMB", Text = "Find 3 rocket parts or the bomb, break the glass, climb out" },
}

C.Perks = {
	Sugar = { Title = "Sugar Rush", Text = "Run 12% faster", Icon = "S", Color = rgb(255, 150, 200), Attr = "SpeedMul", Add = 0.12 },
	Thick = { Title = "Jelly Skin", Text = "Take 15% less damage", Icon = "J", Color = rgb(110, 225, 180), Attr = "Armor", Add = 0.15, Max = 0.6 },
	Heavy = { Title = "Heavy Hands", Text = "Melee and kicks launch 25% harder", Icon = "H", Color = rgb(255, 160, 90), Attr = "MeleeMul", Add = 0.25 },
	Knock = { Title = "Lights Out", Text = "+15% knockout chance with bats and chairs", Icon = "K", Color = rgb(255, 110, 110), Attr = "Knockout", Add = 0.15 },
	Gun = { Title = "Sharp Sprinkles", Text = "Guns do 20% more damage", Icon = "G", Color = rgb(255, 210, 90), Attr = "GunMul", Add = 0.2 },
	Ammo = { Title = "Deep Pockets", Text = "+24 spare ammo now and every round", Icon = "A", Color = rgb(120, 190, 255), Attr = "BonusAmmo", Add = 24 },
	Heal = { Title = "Sweet Tooth", Text = "Heal 4 health whenever you take a minion down", Icon = "+", Color = rgb(255, 130, 160), Attr = "KillHeal", Add = 4 },
	Wind = { Title = "Second Helping", Text = "Survive one deadly hit", Icon = "2", Color = rgb(190, 140, 255), Attr = "SecondWind", Add = 1 },
	Jump = { Title = "Bouncy Shoes", Text = "Jump 15% higher", Icon = "B", Color = rgb(150, 230, 120), Attr = "JumpMul", Add = 0.15 },
	Quick = { Title = "Quick Fingers", Text = "Reload 25% faster", Icon = "Q", Color = rgb(100, 220, 230), Attr = "ReloadMul", Add = 0.25, Max = 0.6 },
}
C.PerkAttrs = {}
for _, p in C.Perks do C.PerkAttrs[p.Attr] = true end

return C
