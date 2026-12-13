-- ShopCatalog (ModuleScript, ReplicatedStorage)
-- Everything the manager's office computer sells. Change prices / amounts here.
-- Kind = "Stock"   -> adds Amount to ReplicatedStorage.PizzeriaShared.Stock[Key]
-- Kind = "Utility" -> refills ReplicatedStorage.PizzeriaShared.Values[Key] (0-100%)
-- Delivered = true -> shipped to the back dock; only counts once the mover stores it
-- Kind = "Tool"    -> a tool from ServerStorage > ShopTools[Key] goes in the buyer's backpack

local Catalog = {}

-- window boards: price and how many windows one crate covers live in ReplicatedStorage > DefenseDials
local defenseDials = script.Parent:FindFirstChild("DefenseDials")
local BOARD_PRICE = defenseDials and defenseDials:GetAttribute("BoardPrice") or 80
local BOARD_WINDOWS = defenseDials and defenseDials:GetAttribute("WindowsPerCrate") or 2

Catalog.StartingFunds = 500

Catalog.Sections = {
	{
		Id = "Clientele",
		Title = "Clientele Product",
		Subtitle = "Pizza stuff and product stuff",
		Items = {
			{ Id = "Dough", Name = "Dough", Desc = "Pack of 10 dough balls", Price = 20, Amount = 10, Kind = "Stock", Key = "Dough", Delivered = true },
			{ Id = "Sauce", Name = "Sauce", Desc = "10 servings of pizza sauce", Price = 15, Amount = 10, Kind = "Stock", Key = "Sauce", Delivered = true },
			{ Id = "Cheese", Name = "Cheese", Desc = "10 bags of shredded cheese", Price = 25, Amount = 10, Kind = "Stock", Key = "Cheese", Delivered = true },
			{ Id = "Pepperoni", Name = "Pepperoni", Desc = "10 servings of pepperoni", Price = 30, Amount = 10, Kind = "Stock", Key = "Pepperoni", Delivered = true },
			{ Id = "Sausage", Name = "Sausage", Desc = "10 servings of sausage", Price = 30, Amount = 10, Kind = "Stock", Key = "Sausage", Delivered = true },
			{ Id = "PizzaBoxes", Name = "Pizza Boxes", Desc = "Stack of 20 product boxes", Price = 10, Amount = 20, Kind = "Stock", Key = "PizzaBoxes", Delivered = true },
		},
	},
	{
		Id = "Upkeep",
		Title = "Store Upkeep",
		Subtitle = "Keep the lights on and the doubles out",
		Items = {
			{ Id = "Power", Name = "Power", Desc = "Restores 50% power", Price = 50, Amount = 50, Kind = "Utility", Key = "Power" },
			{ Id = "Water", Name = "Water", Desc = "Restores 50% water", Price = 30, Amount = 50, Kind = "Utility", Key = "Water" },
			{ Id = "DefenseSystem", Name = "Defense System", Desc = "1 anti-doppelganger defense unit", Price = 150, Amount = 1, Kind = "Stock", Key = "DefenseSystems" },
			{ Id = "Ammo", Name = "Ammo", Desc = "Box of 30 rounds", Price = 40, Amount = 30, Kind = "Stock", Key = "Ammo" },
			-- the mover only boards up windows you've bought boards for (one per window, StorageMover)
			{ Id = "Boards", Name = "Level 1 Fence/Boards", Desc = ("Boards for %d windows - the mover nails them up"):format(BOARD_WINDOWS), Price = BOARD_PRICE, Amount = BOARD_WINDOWS, Kind = "Stock", Key = "Boards", Delivered = true },
		},
	},
	{
		Id = "Fun",
		Title = "Dumb Stuff",
		Subtitle = "Not essential. At all.",
		Items = {
			{ Id = "Nitro", Name = "Golf Cart Nitro", Desc = "3 nitro boosts, usable in any golf cart", Price = 75, Amount = 3, Kind = "Stock", Key = "Nitro" },
			{ Id = "BaseballBat", Name = "Baseball Bat", Desc = "Heavy wooden bat. Swing it.", Price = 60, Amount = 1, Kind = "Tool", Key = "BaseballBat" },
		},
	},
}

-- the ARMORY (all 24 guns) and GEAR (attachments), built from ReplicatedStorage > Weapons.
-- Prices: ReplicatedStorage > GunDials (heavy is expensive). Each one ships as a crate; once it's
-- in storage it waits in the armory locker there (WarArsenal).
do
	local gunDials = script.Parent:FindFirstChild("GunDials")
	local function price(name, default)
		return gunDials and gunDials:GetAttribute(name) or default
	end
	local weaponsModule = script.Parent:FindFirstChild("Weapons")
	local ok, Weapons = pcall(require, weaponsModule)
	if ok and Weapons then
		local guns = {}
		for _, w in Weapons.List do
			table.insert(guns, { Id = "Gun_" .. w.Id, Name = w.Name, Desc = ("%s %s  -  %d dmg%s, %d rpm, %d rounds"):format(w.Class, w.Sub, w.Damage > 0 and w.Damage or w.Blast or 0, w.Pellets and (" x" .. w.Pellets) or "", w.RPM, w.Mag), Price = price("Price" .. w.Sub, 400), Amount = 1, Kind = "Gun", Key = w.Id, Delivered = true })
		end
		local gear = {}
		for _, slot in Weapons.SlotOrder do
			for id, a in Weapons.Attachments do
				if a.Slot == slot then
					table.insert(gear, { Id = "Att_" .. id, Name = a.Name, Desc = slot .. " attachment (hold T with a gun out)", Price = id == "Scope4x" and price("PriceScope", 160) or price("Price" .. slot, 90), Amount = 1, Kind = "Attachment", Key = id, Delivered = true })
				end
			end
		end
		table.insert(Catalog.Sections, { Id = "Armory", Title = "Armory", Subtitle = "Guns for the staff - delivered to the storage room", Items = guns })
		table.insert(Catalog.Sections, { Id = "Gear", Title = "Gun Gear", Subtitle = "Sights, muzzles, grips, lasers, mags", Items = gear })
	end
end

function Catalog.FindItem(id)
	for _, section in ipairs(Catalog.Sections) do
		for _, item in ipairs(section.Items) do
			if item.Id == id then
				return item
			end
		end
	end
	return nil
end

-- every Stock key, once each (used to build the Stock folder)
function Catalog.StockKeys()
	local keys, seen = {}, {}
	for _, section in ipairs(Catalog.Sections) do
		for _, item in ipairs(section.Items) do
			if item.Kind == "Stock" and not seen[item.Key] then
				seen[item.Key] = true
				table.insert(keys, item.Key)
			end
		end
	end
	return keys
end

return Catalog
