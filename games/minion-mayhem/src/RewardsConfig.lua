--[[ RewardsConfig (ModuleScript, ReplicatedStorage)
     Lucky Block rewards, play-time spins and the Robux shop. Nothing here changes damage,
     health or speed inside a match: skins and trails are looks only, boosts work in the lobby only. ]]
local R = {}
local rgb = Color3.fromRGB

R.SPIN_EVERY = 600 -- seconds of play (lobby or match) for one Lucky Block spin
R.FRIEND_BONUS = 1.5 -- playing with a friend in the server fills the bar this much faster
R.DAILY_SPINS = 1 -- free spin for the first visit each day
R.STREAK_BONUS = { [3] = 1, [7] = 2 } -- extra spins on day 3 and day 7 of a streak
R.BOOST_HOURS = 24
R.MAX_LIVES_PER_MATCH = 3

-- Robux shop. Paste the real IDs after publishing. While an ID is 0 the button says COMING SOON,
-- and in Studio every button gives the item for free so you can test it.
R.Shop = {
	Remix = { Kind = "Pass", Id = 0, Price = 99, Title = "MAP REMIX", Text = "Turn the store into Disco Night, Snow Day or Sunset Glow for everyone in your match." },
	Endless = { Kind = "Pass", Id = 0, Price = 149, Title = "ENDLESS WAVES", Text = "Unlocks the ENDLESS pad. Free roam, waves forever. Friends ride with you for free." },
	Life1 = { Kind = "Product", Id = 0, Price = 15, Lives = 1, Title = "EXTRA LIFE", Text = "Come back 4 seconds after you go down. Up to 3 per match." },
	Life3 = { Kind = "Product", Id = 0, Price = 35, Lives = 3, Title = "3 EXTRA LIVES", Text = "Three comebacks, saved until you need them." },
}
R.ShopOrder = { "Remix", "Endless", "Life1", "Life3" }

R.Remixes = {
	{ Key = "Disco", Name = "DISCO NIGHT", Color = rgb(190, 110, 255) },
	{ Key = "Snow", Name = "SNOW DAY", Color = rgb(170, 220, 255) },
	{ Key = "Sunset", Name = "SUNSET GLOW", Color = rgb(255, 160, 90) },
}

R.Rarity = {
	Common = { Color = rgb(170, 225, 255), Order = 1 },
	Rare = { Color = rgb(110, 225, 160), Order = 2 },
	Epic = { Color = rgb(200, 120, 255), Order = 3 },
	Legendary = { Color = rgb(255, 200, 60), Order = 4 },
}

-- Slot: Boost (24h, lobby only), Gun / Bat (skin), Trail
R.Items = {
	-- lobby boosts
	DoubleJump = { Slot = "Boost", Name = "Double Jump", Weight = 14, Rarity = "Common", Color = rgb(150, 230, 120), Text = "Jump again in mid-air" },
	Glider = { Slot = "Boost", Name = "Gum Glider", Weight = 12, Rarity = "Common", Color = rgb(255, 150, 200), Text = "Hold jump while falling to float down" },
	Speedy = { Slot = "Boost", Name = "Sugar Shoes", Weight = 12, Rarity = "Common", Color = rgb(255, 210, 90), Text = "Run faster around the tower" },
	MegaShove = { Slot = "Boost", Name = "Mega Shove", Weight = 8, Rarity = "Rare", Color = rgb(255, 120, 90), Text = "Your shoves launch 50% further" },
	Rainbow = { Slot = "Boost", Name = "Rainbow Trail", Weight = 6, Rarity = "Rare", Color = rgb(120, 200, 255), Text = "Leave a rainbow behind you" },
	-- gun skins
	Bubblegum = { Slot = "Gun", Name = "Bubblegum", Weight = 7, Rarity = "Common", Color = rgb(255, 130, 200), Dark = rgb(120, 40, 90) },
	MintChip = { Slot = "Gun", Name = "Mint Chip", Weight = 7, Rarity = "Common", Color = rgb(150, 240, 200), Dark = rgb(70, 45, 35) },
	GrapeSoda = { Slot = "Gun", Name = "Grape Soda", Weight = 6, Rarity = "Rare", Color = rgb(160, 100, 255), Dark = rgb(50, 25, 90) },
	Lava = { Slot = "Gun", Name = "Lava Pop", Weight = 4, Rarity = "Rare", Color = rgb(255, 90, 40), Dark = rgb(40, 20, 20), Material = Enum.Material.Neon },
	Frost = { Slot = "Gun", Name = "Frostbite", Weight = 3, Rarity = "Epic", Color = rgb(190, 235, 255), Dark = rgb(90, 140, 190), Material = Enum.Material.Glass },
	GoldGun = { Slot = "Gun", Name = "Golden Blaster", Weight = 2, Rarity = "Epic", Color = rgb(255, 200, 60), Dark = rgb(150, 105, 30), Material = Enum.Material.Foil },
	Galaxy = { Slot = "Gun", Name = "Galaxy", Weight = 1, Rarity = "Legendary", Color = rgb(90, 70, 220), Dark = rgb(20, 15, 50), Material = Enum.Material.Neon },
	-- bat skins
	CandyCane = { Slot = "Bat", Name = "Candy Cane Bat", Weight = 4, Rarity = "Rare", Color = rgb(255, 80, 90), Material = Enum.Material.SmoothPlastic },
	IcePop = { Slot = "Bat", Name = "Ice Pop Bat", Weight = 3, Rarity = "Rare", Color = rgb(120, 210, 255), Material = Enum.Material.Glass },
	NeonBat = { Slot = "Bat", Name = "Glow Stick Bat", Weight = 2, Rarity = "Epic", Color = rgb(120, 255, 140), Material = Enum.Material.Neon },
	GoldBat = { Slot = "Bat", Name = "Golden Slugger", Weight = 1, Rarity = "Legendary", Color = rgb(255, 200, 60), Material = Enum.Material.Foil },
	-- trails (show in the lobby and in matches)
	Sprinkles = { Slot = "Trail", Name = "Sprinkle Trail", Weight = 4, Rarity = "Rare", Color = rgb(255, 170, 220), Color2 = rgb(140, 220, 255) },
	MintMist = { Slot = "Trail", Name = "Mint Mist", Weight = 3, Rarity = "Rare", Color = rgb(150, 255, 210), Color2 = rgb(255, 255, 255) },
	Starfall = { Slot = "Trail", Name = "Starfall", Weight = 1, Rarity = "Legendary", Color = rgb(255, 230, 120), Color2 = rgb(150, 110, 255) },
}

R.SlotNames = { Boost = "24h LOBBY BOOST", Gun = "GUN SKIN", Bat = "BAT SKIN", Trail = "TRAIL" }
R.SlotOrder = { "Boost", "Gun", "Bat", "Trail" }

R.TotalWeight = 0
for _, item in R.Items do
	R.TotalWeight += item.Weight
end

function R.Odds(slot) -- chance (0-100) of rolling anything in this slot
	local sum = 0
	for _, item in R.Items do
		if item.Slot == slot then
			sum += item.Weight
		end
	end
	return sum / R.TotalWeight * 100
end

return R
