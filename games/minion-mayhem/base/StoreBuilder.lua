--[[
	StoreBuilder  (ModuleScript)
	WHERE: ReplicatedStorage  ->  name it exactly "StoreBuilder"

	Builds the whole home-goods store for you: 5 model rooms with
	furniture, windows, doors, ceilings, stairs and hiding spots.
	Run it ONCE from the Command Bar (View > Command Bar):

	  require(game.ReplicatedStorage.StoreBuilder).Build()

	NOW: if ReplicatedStorage > Maps has a "Store" (or "Mansion" / "Lobby"),
	Build() just copies that into Workspace, so edit the maps there by hand.
	Use .GenerateStore() / .GenerateMansion() / .GenerateLobby() to make a
	brand new copy from scratch with the code below.

	It makes a model called "Store" in Workspace. After that it's a normal
	build: move furniture, recolour things, delete stuff, add your own models.
	Running Build() again replaces the whole store (Ctrl+Z undoes it).

	STORY TIME: the room list below is plain words. Rename rooms, change
	colours, switch a room to 2 floors, or move furniture around, then Build() again.
	Furniture you can use:
	  Couch, Armchair, CoffeeTable, TVStand, Bookshelf, FloorLamp, Plant, Rug,
	  Bed, Nightstand, Dresser, Desk, Chair, DiningTable, KitchenIsland,
	  CounterRow, Fridge, Stool, BunkBed, ToyBox, Beanbag
	Each entry is { "Furniture", left/right, back/front, floor, turn-degrees }.
	Rooms are 36 wide (left/right -17 to 17) and 30 deep (back/front -14 to 14).
	On 2-floor rooms keep the back-right corner clear for the stairs.
]]

local CollectionService = game:GetService("CollectionService")

local StoreBuilder = {}

local rgb = Color3.fromRGB

local W, D = 36, 30 -- room size
local LEVEL_H = 17 -- height of one floor (high enough that players can't reach the ceiling)
local WALL_T = 0.8
local PANEL_W, PANEL_H = 6, 6.5 -- walls are made of panels so smashes punch holes
local FLOOR_TOP = 0.4

StoreBuilder.ROOMS = {
	{
		Name = "Cozy Living Room",
		Floors = 1,
		Windows = { "Front", "Left" },
		Theme = { Wall = rgb(238, 230, 216), Floor = rgb(160, 118, 84), Accent = rgb(86, 140, 162), Accent2 = rgb(236, 172, 92), Wood = rgb(120, 84, 58) },
		Furniture = {
			{ "Rug", 0, -4, 1, 0 },
			{ "Couch", 0, -11, 1, 0 },
			{ "CoffeeTable", 0, -4, 1, 0 },
			{ "Armchair", -11, -4, 1, 60 },
			{ "TVStand", 4, 12, 1, 180 },
			{ "Bookshelf", -16.2, 4, 1, 90 },
			{ "FloorLamp", 9, -12, 1, 0 },
			{ "Plant", 15, -12, 1, 0 },
			{ "Plant", 15, 11, 1, 0 },
		},
	},
	{
		Name = "Loft Bedroom",
		Floors = 2,
		Windows = { "Front", "Left", "Back" },
		Theme = { Wall = rgb(226, 232, 240), Floor = rgb(196, 160, 120), Accent = rgb(140, 120, 200), Accent2 = rgb(250, 210, 220), Wood = rgb(176, 136, 96) },
		Furniture = {
			{ "Desk", -8, -12, 1, 0 },
			{ "Chair", -8, -9.4, 1, 180 },
			{ "Bookshelf", -16.2, 0, 1, 90 },
			{ "Armchair", 0, 6, 1, 180 },
			{ "Rug", -4, 2, 1, 0 },
			{ "Plant", -15, 12, 1, 0 },
			{ "Bed", -6, -9, 2, 0 },
			{ "Nightstand", -11.6, -13, 2, 0 },
			{ "Nightstand", -0.4, -13, 2, 0 },
			{ "Dresser", -6, 12.6, 2, 180 },
			{ "FloorLamp", -15, 12, 2, 0 },
			{ "Rug", -6, 1, 2, 0 },
			{ "Plant", 14, 11, 2, 0 },
		},
	},
	{
		Name = "Showroom Kitchen",
		Floors = 1,
		Windows = { "Front", "Right" },
		Theme = { Wall = rgb(245, 245, 242), Floor = rgb(210, 205, 196), Accent = rgb(70, 120, 100), Accent2 = rgb(230, 120, 90), Wood = rgb(150, 110, 75) },
		Furniture = {
			{ "CounterRow", 0, -13, 1, 0 },
			{ "Fridge", -14.5, -12.8, 1, 0 },
			{ "KitchenIsland", 0, -3, 1, 0 },
			{ "Stool", -2.6, 1, 1, 180 },
			{ "Stool", 0, 1, 1, 180 },
			{ "Stool", 2.6, 1, 1, 180 },
			{ "DiningTable", 9, 8, 1, 0 },
			{ "Chair", 9, 5.3, 1, 0 },
			{ "Chair", 9, 10.7, 1, 180 },
			{ "Plant", 15.5, -12.5, 1, 0 },
		},
	},
	{
		Name = "Kids Room",
		Floors = 1,
		Windows = { "Front", "Back" },
		Theme = { Wall = rgb(255, 236, 200), Floor = rgb(130, 190, 220), Accent = rgb(255, 110, 120), Accent2 = rgb(110, 200, 140), Wood = rgb(255, 255, 255) },
		Furniture = {
			{ "BunkBed", -12, -9, 1, 0 },
			{ "ToyBox", 0, -12.6, 1, 0 },
			{ "Beanbag", 8, -6, 1, 0 },
			{ "Beanbag", 12.5, -9, 1, 0 },
			{ "Dresser", 16, 2, 1, -90 },
			{ "Rug", 0, 2, 1, 0 },
			{ "Bookshelf", -16.2, 7, 1, 90 },
			{ "FloorLamp", 15, 12, 1, 0 },
		},
	},
	{
		Name = "Two-Story Townhouse",
		Floors = 2,
		Windows = { "Front", "Left", "Back" },
		Theme = { Wall = rgb(214, 222, 214), Floor = rgb(110, 80, 60), Accent = rgb(180, 70, 70), Accent2 = rgb(240, 220, 160), Wood = rgb(90, 64, 48) },
		Furniture = {
			{ "DiningTable", -6, -5, 1, 0 },
			{ "Chair", -6, -7.7, 1, 0 },
			{ "Chair", -6, -2.3, 1, 180 },
			{ "Couch", 1, 10, 1, 180 },
			{ "Bookshelf", -16.2, -9, 1, 90 },
			{ "FloorLamp", 9, 11, 1, 0 },
			{ "Plant", -15, 12, 1, 0 },
			{ "Bed", -6, -9, 2, 0 },
			{ "Nightstand", -11.6, -13, 2, 0 },
			{ "Dresser", -6, 12.6, 2, 180 },
			{ "Desk", 5, 12, 2, 180 },
			{ "Chair", 5, 9.4, 2, 0 },
			{ "Rug", -6, 1, 2, 0 },
		},
	},
}

-- The 6 buildings around the store (same rules as rooms above).
-- WallMaterial in the theme changes what the walls are made of.
StoreBuilder.BUILDINGS = {
	{
		Name = "Corner Diner",
		Floors = 1,
		Windows = { "Front", "Left", "Right" },
		Theme = { Wall = rgb(170, 70, 60), WallMaterial = Enum.Material.Brick, Floor = rgb(235, 235, 230), Accent = rgb(220, 60, 60), Accent2 = rgb(250, 220, 120), Wood = rgb(150, 40, 40) },
		Furniture = {
			{ "CounterRow", 0, -13, 1, 0 },
			{ "Stool", -6, -10, 1, 0 },
			{ "Stool", -3, -10, 1, 0 },
			{ "Stool", 0, -10, 1, 0 },
			{ "Stool", 3, -10, 1, 0 },
			{ "Stool", 6, -10, 1, 0 },
			{ "Fridge", 14.5, -12.8, 1, 0 },
			{ "DiningTable", -8, 3, 1, 0 },
			{ "Chair", -8, 0.3, 1, 0 },
			{ "Chair", -8, 5.7, 1, 180 },
			{ "DiningTable", 8, 3, 1, 0 },
			{ "Chair", 8, 0.3, 1, 0 },
			{ "Chair", 8, 5.7, 1, 180 },
			{ "Plant", 15.5, 12, 1, 0 },
		},
	},
	{
		Name = "Mattress Outlet",
		Floors = 1,
		Windows = { "Front", "Back" },
		Theme = { Wall = rgb(90, 120, 170), WallMaterial = Enum.Material.Concrete, Floor = rgb(200, 200, 205), Accent = rgb(90, 150, 230), Accent2 = rgb(255, 255, 255), Wood = rgb(110, 110, 120) },
		Furniture = {
			{ "Bed", -13, -8, 1, 0 },
			{ "Bed", -3.5, -8, 1, 0 },
			{ "Bed", 6, -8, 1, 0 },
			{ "Bed", 11.5, 4, 1, -90 },
			{ "Rug", -4, 6, 1, 0 },
			{ "FloorLamp", -15, 12, 1, 0 },
		},
	},
	{
		Name = "Old Apartments",
		Floors = 2,
		Windows = { "Front", "Left", "Back" },
		Theme = { Wall = rgb(150, 110, 90), WallMaterial = Enum.Material.Brick, Floor = rgb(140, 100, 70), Accent = rgb(110, 130, 90), Accent2 = rgb(220, 190, 140), Wood = rgb(100, 70, 50) },
		Furniture = {
			{ "Couch", -6, -11, 1, 0 },
			{ "CoffeeTable", -6, -4, 1, 0 },
			{ "TVStand", -6, 12, 1, 180 },
			{ "Armchair", 4, -2, 1, -60 },
			{ "Rug", -6, -3, 1, 0 },
			{ "Bed", -6, -9, 2, 0 },
			{ "Dresser", -6, 12.6, 2, 180 },
			{ "Desk", 6, 12, 2, 180 },
			{ "Chair", 6, 9.4, 2, 0 },
			{ "TrashBag", -15, 12, 2, 0 },
		},
	},
	{
		Name = "Office Space",
		Floors = 2,
		Windows = { "Front", "Left", "Right", "Back" },
		Theme = { Wall = rgb(200, 205, 210), WallMaterial = Enum.Material.Concrete, Floor = rgb(120, 125, 135), Accent = rgb(60, 90, 140), Accent2 = rgb(230, 230, 235), Wood = rgb(80, 80, 90) },
		Furniture = {
			{ "Desk", -12, -10, 1, 0 },
			{ "Chair", -12, -7.4, 1, 180 },
			{ "Desk", -3, -10, 1, 0 },
			{ "Chair", -3, -7.4, 1, 180 },
			{ "Desk", -12, 4, 1, 0 },
			{ "Chair", -12, 6.6, 1, 180 },
			{ "Desk", -3, 4, 1, 0 },
			{ "Chair", -3, 6.6, 1, 180 },
			{ "Bookshelf", 8, 13.4, 1, 180 },
			{ "Plant", 15, 12, 1, 0 },
			{ "DiningTable", -6, 2, 2, 0 },
			{ "Chair", -6, -0.7, 2, 0 },
			{ "Chair", -6, 4.7, 2, 180 },
			{ "Bookshelf", -16.2, -8, 2, 90 },
			{ "FloorLamp", 6, 12, 2, 0 },
		},
	},
	{
		Name = "Daycare",
		Floors = 1,
		Windows = { "Front", "Left", "Right" },
		Theme = { Wall = rgb(255, 210, 120), WallMaterial = Enum.Material.SmoothPlastic, Floor = rgb(120, 200, 150), Accent = rgb(255, 120, 160), Accent2 = rgb(120, 180, 255), Wood = rgb(255, 255, 255) },
		Furniture = {
			{ "BunkBed", -12, -9, 1, 0 },
			{ "BunkBed", -3, -9, 1, 0 },
			{ "ToyBox", 6, -12.6, 1, 0 },
			{ "ToyBox", 12, -12.6, 1, 0 },
			{ "Beanbag", 6, 0, 1, 0 },
			{ "Beanbag", 10, 3, 1, 0 },
			{ "Beanbag", 3, 4, 1, 0 },
			{ "Rug", 6, 2, 1, 0 },
			{ "Bookshelf", -16.2, 6, 1, 90 },
		},
	},
	{
		Name = "Furniture Warehouse",
		Floors = 1,
		Windows = {},
		Theme = { Wall = rgb(120, 125, 130), WallMaterial = Enum.Material.CorrodedMetal, Floor = rgb(150, 150, 145), Accent = rgb(200, 150, 80), Accent2 = rgb(160, 160, 170), Wood = rgb(140, 100, 60) },
		Furniture = {
			{ "Couch", -10, -11, 1, 0 },
			{ "Couch", 4, -11, 1, 0 },
			{ "Armchair", 13, -11, 1, 0 },
			{ "Dresser", -13, 0, 1, 90 },
			{ "Dresser", -13, 8, 1, 90 },
			{ "Fridge", 15, 0, 1, -90 },
			{ "Fridge", 15, 4, 1, -90 },
			{ "KitchenIsland", 2, 2, 1, 0 },
			{ "Crate", -5, 11, 1, 0 },
			{ "Crate", -1.6, 11, 1, 15 },
			{ "Crate", 1.8, 11, 1, 0 },
		},
	},
}

-- Alley & street props, in store coordinates: { "Prop", x, z, turn-degrees }
StoreBuilder.STREET_PROPS = {
	-- back alley (north)
	{ "Dumpster", -50, -61, 0 },
	{ "Dumpster", 30, -62, 0 },
	{ "TrashBag", -45.5, -62, 0 },
	{ "TrashBag", -44, -60, 0 },
	{ "TrashBag", 34.5, -63, 0 },
	{ "Crate", 8, -63, 0 },
	{ "Crate", 11, -63.5, 20 },
	{ "PassedOutMinion", -10, -58, 30 },
	{ "PassedOutMinion", 55, -60, 120 },
	{ "StreetLamp", -40, -53.5, 180 },
	{ "StreetLamp", 40, -53.5, 180 },
	-- narrow alleyways between the north buildings
	{ "PassedOutMinion", -21, -80, 90 },
	{ "TrashBag", 21, -75, 0 },
	{ "TrashBag", 21, -88, 0 },
	{ "Crate", -21, -92, 0 },
	-- front alley (south)
	{ "Dumpster", 50, 61, 180 },
	{ "Dumpster", -30, 62, 180 },
	{ "TrashBag", 45.5, 62, 0 },
	{ "TrashBag", -34.5, 63, 0 },
	{ "Crate", -8, 63, 0 },
	{ "PassedOutMinion", 10, 58, 200 },
	{ "PassedOutMinion", -55, 60, 300 },
	{ "StreetLamp", -40, 53.5, 0 },
	{ "StreetLamp", 40, 53.5, 0 },
	-- narrow alleyways between the south buildings
	{ "PassedOutMinion", 21, 80, 270 },
	{ "TrashBag", -21, 76, 0 },
	{ "Crate", 21, 92, 0 },
	-- side streets
	{ "Dumpster", 82, -30, 90 },
	{ "Dumpster", -82, 30, 270 },
	{ "PassedOutMinion", 85, 10, 45 },
	{ "PassedOutMinion", -84, -15, 160 },
	{ "TrashBag", 84, -24, 0 },
	{ "Crate", -84, 24, 0 },
	{ "StreetLamp", 70, 0, 90 },
	{ "StreetLamp", -70, 0, 270 },
}

------------------------------------------------------------------
-- Part helpers
------------------------------------------------------------------

local function makePart(parent, name, size, cframe, color, material, kind)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	if kind then
		CollectionService:AddTag(part, "Breakable")
		part:SetAttribute("Kind", kind)
	end
	part.Parent = parent
	return part
end

------------------------------------------------------------------
-- Furniture. Built facing front (+Z), origin on the floor.
------------------------------------------------------------------

local Furniture = {}

-- box(name, size x,y,z, position x, BOTTOM y, z, colour, material, options)
local function newFurniture(name)
	local model = Instance.new("Model")
	model.Name = name
	local function box(partName, sx, sy, sz, x, y, z, color, material, opts)
		opts = opts or {}
		local part = makePart(model, partName, Vector3.new(sx, sy, sz), CFrame.new(x, y + sy / 2, z), color, material, "Prop")
		if opts.shape then
			part.Shape = opts.shape
		end
		if opts.gun then
			CollectionService:AddTag(part, "GunSpot")
		end
		if opts.transparency then
			part.Transparency = opts.transparency
		end
		return part
	end
	return model, box
end

local FABRIC = Enum.Material.Fabric
local WOOD = Enum.Material.Wood
local SMOOTH = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal
local MARBLE = Enum.Material.Marble
local WHITE = rgb(248, 248, 246)
local BLACK = rgb(30, 30, 34)

function Furniture.Couch(t)
	local m, box = newFurniture("Couch")
	box("Base", 9, 1.6, 3.4, 0, 0.3, 0, t.Accent, FABRIC)
	box("Back", 9, 2.8, 1, 0, 1.9, -1.2, t.Accent, FABRIC)
	box("ArmLeft", 1, 2.4, 3.4, -4.5, 0.3, 0, t.Accent, FABRIC)
	box("ArmRight", 1, 2.4, 3.4, 4.5, 0.3, 0, t.Accent, FABRIC)
	for i, x in { -2.7, 0, 2.7 } do
		box("Seat Cushion " .. i, 2.6, 0.8, 2.6, x, 1.9, 0.3, t.Accent, FABRIC, { gun = true })
	end
	box("Throw Pillow", 1.8, 1.6, 0.6, -2.6, 2.7, -0.5, t.Accent2, FABRIC, { gun = true })
	box("Throw Pillow", 1.8, 1.6, 0.6, 2.6, 2.7, -0.5, t.Accent2, FABRIC, { gun = true })
	for _, x in { -4.2, 4.2 } do
		for _, z in { -1.4, 1.4 } do
			box("Leg", 0.4, 0.3, 0.4, x, 0, z, t.Wood, WOOD)
		end
	end
	return m
end

function Furniture.Armchair(t)
	local m, box = newFurniture("Armchair")
	box("Base", 3.8, 1.6, 3.4, 0, 0.3, 0, t.Accent2, FABRIC)
	box("Back", 3.8, 2.8, 1, 0, 1.9, -1.2, t.Accent2, FABRIC)
	box("ArmLeft", 0.8, 2.4, 3.4, -2.3, 0.3, 0, t.Accent2, FABRIC)
	box("ArmRight", 0.8, 2.4, 3.4, 2.3, 0.3, 0, t.Accent2, FABRIC)
	box("Seat Cushion", 3, 0.8, 2.6, 0, 1.9, 0.3, t.Accent2, FABRIC, { gun = true })
	box("Leg", 3.6, 0.3, 3, 0, 0, 0, t.Wood, WOOD)
	return m
end

function Furniture.CoffeeTable(t)
	local m, box = newFurniture("CoffeeTable")
	box("Top", 6, 0.4, 3.4, 0, 1.8, 0, t.Wood, WOOD)
	box("Body", 5.4, 0.9, 3, 0, 0.9, 0, t.Wood, WOOD)
	box("Drawer", 2.6, 0.7, 0.2, 0, 1, 1.55, WHITE, SMOOTH, { gun = true })
	for _, x in { -2.7, 2.7 } do
		for _, z in { -1.4, 1.4 } do
			box("Leg", 0.4, 0.9, 0.4, x, 0, z, t.Wood, WOOD)
		end
	end
	box("Magazine", 1.6, 0.1, 1.2, -1.5, 2.2, 0.4, t.Accent, SMOOTH)
	return m
end

function Furniture.TVStand(t)
	local m, box = newFurniture("TVStand")
	box("Cabinet", 8, 2.2, 2, 0, 0, 0, t.Wood, WOOD)
	box("Drawer", 3.6, 1.6, 0.2, -2, 0.3, 1.05, WHITE, SMOOTH, { gun = true })
	box("Drawer", 3.6, 1.6, 0.2, 2, 0.3, 1.05, WHITE, SMOOTH, { gun = true })
	box("TV", 6.4, 3.6, 0.3, 0, 2.6, -0.2, BLACK, SMOOTH)
	box("Screen", 6, 3.2, 0.05, 0, 2.8, -0.03, rgb(40, 60, 90), Enum.Material.Glass)
	box("TV Foot", 1.6, 0.4, 0.8, 0, 2.2, -0.2, BLACK, SMOOTH)
	return m
end

local BOOK_COLORS = { rgb(200, 70, 70), rgb(70, 120, 200), rgb(240, 200, 80), rgb(90, 170, 110), rgb(150, 90, 180), rgb(240, 240, 235) }

function Furniture.Bookshelf(t)
	local m, box = newFurniture("Bookshelf")
	box("SideLeft", 0.3, 8, 1.6, -2.35, 0, 0, t.Wood, WOOD)
	box("SideRight", 0.3, 8, 1.6, 2.35, 0, 0, t.Wood, WOOD)
	box("BackPanel", 5, 8, 0.2, 0, 0, -0.7, t.Wood, WOOD)
	for shelf = 0, 4 do
		box("Shelf", 4.4, 0.25, 1.5, 0, shelf * 1.9, 0, t.Wood, WOOD)
	end
	for shelf = 0, 3 do
		local x = -1.9
		for book = 1, 6 do
			local height = 1.1 + ((shelf * 7 + book * 3) % 5) * 0.12
			local name = (shelf == 1 and book == 3) and "Hollow Book" or "Book"
			box(name, 0.5, height, 1.1, x, shelf * 1.9 + 0.25, 0.1, BOOK_COLORS[(shelf + book) % #BOOK_COLORS + 1], SMOOTH, { gun = name == "Hollow Book" })
			x += 0.65
		end
	end
	return m
end

function Furniture.FloorLamp(t)
	local m, box = newFurniture("FloorLamp")
	box("Base", 1.6, 0.3, 1.6, 0, 0, 0, BLACK, METAL)
	box("Pole", 0.3, 5.6, 0.3, 0, 0.3, 0, BLACK, METAL)
	local shade = box("Shade", 2.2, 1.6, 2.2, 0, 5.6, 0, t.Accent2, FABRIC, { transparency = 0.15 })
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 214, 160)
	light.Brightness = 0.9
	light.Range = 14
	light.Shadows = true
	CollectionService:AddTag(light, "ShadowLight") -- players' screens only shade the closest few
	light.Parent = shade
	return m
end

function Furniture.Plant(t)
	local m, box = newFurniture("Plant")
	box("Plant Pot", 1.8, 1.8, 1.8, 0, 0, 0, WHITE, SMOOTH, { gun = true })
	box("Leaves", 2.6, 2.6, 2.6, 0, 1.8, 0, rgb(70, 150, 80), Enum.Material.Grass, { shape = Enum.PartType.Ball })
	box("Leaves", 1.8, 1.8, 1.8, 0.6, 3.6, 0.3, rgb(90, 170, 95), Enum.Material.Grass, { shape = Enum.PartType.Ball })
	return m
end

function Furniture.Rug(t)
	local m, box = newFurniture("Rug")
	local rug = box("Rug", 11, 0.12, 7.5, 0, 0, 0, t.Accent2, FABRIC, { gun = true })
	rug.Name = "Rug" -- search under the rug!
	rug:SetAttribute("Unbreakable", true)
	rug:SetAttribute("StayAnchored", true)
	return m
end

function Furniture.Bed(t)
	local m, box = newFurniture("Bed")
	box("Frame", 6.4, 1.2, 9, 0, 0, 0, t.Wood, WOOD)
	box("Headboard", 6.4, 4, 0.5, 0, 0, -4.5, t.Wood, WOOD)
	box("Mattress", 6, 1, 8.4, 0, 1.2, 0.1, WHITE, FABRIC)
	box("Blanket", 6.1, 0.3, 5.8, 0, 2.2, 1.4, t.Accent, FABRIC)
	box("Pillow", 2.5, 0.7, 1.5, -1.5, 2.2, -3.2, WHITE, FABRIC, { gun = true })
	box("Pillow", 2.5, 0.7, 1.5, 1.5, 2.2, -3.2, WHITE, FABRIC, { gun = true })
	return m
end

function Furniture.Nightstand(t)
	local m, box = newFurniture("Nightstand")
	box("Body", 2.2, 2.2, 2, 0, 0, 0, t.Wood, WOOD)
	box("Drawer", 1.8, 0.8, 0.2, 0, 1.1, 1.05, WHITE, SMOOTH, { gun = true })
	box("Lamp Base", 0.6, 0.8, 0.6, 0, 2.2, 0, BLACK, METAL)
	local shade = box("Lamp Shade", 1.2, 0.8, 1.2, 0, 3, 0, t.Accent2, FABRIC, { transparency = 0.15 })
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 214, 160)
	light.Brightness = 0.6
	light.Range = 9
	light.Parent = shade
	return m
end

function Furniture.Dresser(t)
	local m, box = newFurniture("Dresser")
	box("Body", 6, 4, 2.2, 0, 0, 0, t.Wood, WOOD)
	for row = 0, 2 do
		for col = 0, 1 do
			box("Drawer", 2.7, 1.1, 0.2, -1.45 + col * 2.9, 0.3 + row * 1.25, 1.15, WHITE, SMOOTH, { gun = true })
		end
	end
	box("Mirror", 4, 3, 0.2, 0, 4, -0.9, rgb(200, 220, 230), Enum.Material.Glass)
	return m
end

function Furniture.Desk(t)
	local m, box = newFurniture("Desk")
	box("Top", 6, 0.3, 3, 0, 2.8, 0, t.Wood, WOOD)
	box("LegLeft", 0.3, 2.8, 2.8, -2.8, 0, 0, t.Wood, WOOD)
	box("DrawerUnit", 1.8, 2.8, 2.8, 2, 0, 0, t.Wood, WOOD)
	box("Drawer", 1.5, 0.8, 0.2, 2, 1.8, 1.45, WHITE, SMOOTH, { gun = true })
	box("Drawer", 1.5, 0.8, 0.2, 2, 0.8, 1.45, WHITE, SMOOTH, { gun = true })
	box("Laptop", 1.8, 0.1, 1.3, -0.8, 3.1, 0.2, rgb(180, 180, 186), METAL)
	box("Laptop Screen", 1.8, 1.2, 0.08, -0.8, 3.15, -0.45, BLACK, SMOOTH)
	return m
end

function Furniture.Chair(t)
	local m, box = newFurniture("Chair")
	box("Seat", 1.8, 0.3, 1.8, 0, 1.6, 0, t.Wood, WOOD)
	box("Back", 1.8, 2, 0.3, 0, 1.9, -0.75, t.Wood, WOOD)
	for _, x in { -0.75, 0.75 } do
		for _, z in { -0.75, 0.75 } do
			box("Leg", 0.25, 1.6, 0.25, x, 0, z, t.Wood, WOOD)
		end
	end
	box("Seat Cushion", 1.6, 0.25, 1.6, 0, 1.9, 0.05, t.Accent, FABRIC, { gun = true })
	return m
end

function Furniture.DiningTable(t)
	local m, box = newFurniture("DiningTable")
	box("Top", 8, 0.4, 4, 0, 2.6, 0, t.Wood, WOOD)
	for _, x in { -3.6, 3.6 } do
		for _, z in { -1.6, 1.6 } do
			box("Leg", 0.4, 2.6, 0.4, x, 0, z, t.Wood, WOOD)
		end
	end
	box("Vase", 0.6, 1, 0.6, 0, 3, 0, t.Accent2, SMOOTH)
	box("Placemat", 1.6, 0.05, 1.1, -2.2, 3, 1, WHITE, FABRIC)
	box("Placemat", 1.6, 0.05, 1.1, 2.2, 3, -1, WHITE, FABRIC)
	return m
end

function Furniture.KitchenIsland(t)
	local m, box = newFurniture("KitchenIsland")
	box("Cabinet", 8, 3, 3.4, 0, 0, 0, t.Accent, SMOOTH)
	box("Counter", 8.6, 0.4, 3.8, 0, 3, 0, WHITE, MARBLE)
	for i, x in { -2.6, 0, 2.6 } do
		box("Drawer", 2.3, 1, 0.2, x, 1.7, 1.75, WHITE, SMOOTH, { gun = true })
		box("Cabinet Door", 2.3, 1.2, 0.2, x, 0.3, 1.75, WHITE, SMOOTH)
	end
	box("Fruit Bowl", 1.4, 0.4, 1.4, 1.5, 3.4, 0, t.Wood, WOOD)
	box("Orange", 0.5, 0.5, 0.5, 1.4, 3.7, 0.1, rgb(255, 150, 40), SMOOTH, { shape = Enum.PartType.Ball })
	box("Orange", 0.5, 0.5, 0.5, 1.7, 3.7, -0.2, rgb(255, 150, 40), SMOOTH, { shape = Enum.PartType.Ball })
	return m
end

function Furniture.CounterRow(t)
	local m, box = newFurniture("CounterRow")
	box("Base", 16, 3, 2.4, 0, 0, 0, t.Accent, SMOOTH)
	box("Counter", 16.2, 0.4, 2.6, 0, 3, 0.1, WHITE, MARBLE)
	box("Sink", 2.6, 0.2, 1.6, 3, 3.3, 0.2, rgb(190, 195, 200), METAL)
	box("Faucet", 0.25, 1.2, 0.25, 3, 3.4, -0.6, rgb(190, 195, 200), METAL)
	box("Stove", 3, 0.1, 2, -4, 3.4, 0.1, BLACK, SMOOTH)
	for i, x in { -6, -2, 2, 6 } do
		box("Cabinet", 3.6, 3, 1.4, x, 6.6, -0.5, t.Accent, SMOOTH, { gun = true })
		box("Drawer", 3.4, 0.9, 0.2, x, 1.9, 1.25, WHITE, SMOOTH, { gun = i % 2 == 0 })
	end
	return m
end

function Furniture.Fridge(t)
	local m, box = newFurniture("Fridge")
	box("Fridge", 3.4, 7.4, 3, 0, 0, 0, rgb(225, 228, 232), METAL, { gun = true })
	box("Door Line", 3.42, 0.08, 3.02, 0, 4.8, 0, rgb(160, 165, 170), METAL)
	box("Handle", 0.2, 2, 0.3, 1.3, 5.2, 1.6, rgb(160, 165, 170), METAL)
	box("Handle", 0.2, 2, 0.3, 1.3, 2.2, 1.6, rgb(160, 165, 170), METAL)
	return m
end

function Furniture.Stool(t)
	local m, box = newFurniture("Stool")
	box("Seat", 1.4, 0.3, 1.4, 0, 2.6, 0, t.Accent2, SMOOTH)
	box("Pole", 0.3, 2.6, 0.3, 0, 0, 0, BLACK, METAL)
	box("Foot", 1.2, 0.2, 1.2, 0, 0, 0, BLACK, METAL)
	return m
end

function Furniture.BunkBed(t)
	local m, box = newFurniture("BunkBed")
	for _, x in { -3, 3 } do
		for _, z in { -4.3, 4.3 } do
			box("Post", 0.4, 9, 0.4, x, 0, z, t.Accent2, WOOD)
		end
	end
	box("Lower Frame", 6.4, 0.6, 9, 0, 0.8, 0, t.Accent2, WOOD)
	box("Lower Mattress", 5.8, 0.8, 8.4, 0, 1.4, 0, WHITE, FABRIC)
	box("Lower Blanket", 5.9, 0.25, 5.5, 0, 2.2, 1.4, t.Accent, FABRIC)
	box("Pillow", 2.6, 0.6, 1.4, 0, 2.2, -3.3, WHITE, FABRIC, { gun = true })
	box("Upper Frame", 6.4, 0.6, 9, 0, 5.2, 0, t.Accent2, WOOD)
	box("Upper Mattress", 5.8, 0.8, 8.4, 0, 5.8, 0, WHITE, FABRIC)
	box("Upper Blanket", 5.9, 0.25, 5.5, 0, 6.6, 1.4, t.Accent, FABRIC)
	box("Pillow", 2.6, 0.6, 1.4, 0, 6.6, -3.3, WHITE, FABRIC, { gun = true })
	box("Rail", 6.4, 0.4, 0.3, 0, 7.6, 4.4, t.Accent2, WOOD)
	for step = 1, 4 do
		box("Ladder Rung", 0.3, 0.25, 1.6, 3.4, step * 1.5, 2.6, t.Accent2, WOOD)
	end
	return m
end

function Furniture.ToyBox(t)
	local m, box = newFurniture("ToyBox")
	box("Toy Box", 4, 2, 2.4, 0, 0, 0, t.Accent, WOOD, { gun = true })
	box("Lid", 4.2, 0.3, 2.6, 0, 2, 0, t.Accent2, WOOD)
	box("Toy Ball", 0.9, 0.9, 0.9, -1.2, 2.3, 0.4, rgb(255, 210, 60), SMOOTH, { shape = Enum.PartType.Ball })
	box("Toy Block", 0.8, 0.8, 0.8, 2.6, 0, 1.4, rgb(90, 160, 255), SMOOTH)
	return m
end

function Furniture.Beanbag(t)
	local m, box = newFurniture("Beanbag")
	box("Beanbag", 3.6, 3.6, 3.6, 0, 0, 0, t.Accent, FABRIC, { gun = true, shape = Enum.PartType.Ball })
	return m
end

-- Street & alley props ------------------------------------------

function Furniture.Dumpster(t)
	local m, box = newFurniture("Dumpster")
	local body = box("Dumpster", 6, 4, 3.6, 0, 0.5, 0, rgb(50, 110, 70), METAL, { gun = true })
	body:SetAttribute("Toughness", 90) -- only a big hit smashes a dumpster
	body.CustomPhysicalProperties = PhysicalProperties.new(3, 0.6, 0.1)
	local lid = box("Lid", 6.2, 0.3, 3.8, 0, 4.5, 0, rgb(35, 80, 50), METAL)
	lid.CFrame = lid.CFrame * CFrame.new(0, 0.4, -0.6) * CFrame.Angles(math.rad(18), 0, 0)
	box("Garbage", 2.4, 2.4, 2.4, -1.2, 3.2, 0.2, rgb(80, 85, 70), Enum.Material.Slate, { shape = Enum.PartType.Ball })
	for _, x in { -2.5, 2.5 } do
		for _, z in { -1.4, 1.4 } do
			box("Wheel", 0.5, 0.5, 0.5, x, 0, z, BLACK, SMOOTH, { shape = Enum.PartType.Ball })
		end
	end
	return m
end

function Furniture.TrashBag(t)
	local m, box = newFurniture("TrashBag")
	box("Trash Bag", 2.2, 2.2, 2.2, 0, 0, 0, rgb(28, 28, 32), Enum.Material.Plastic, { gun = true, shape = Enum.PartType.Ball })
	box("Knot", 0.5, 0.6, 0.5, 0, 2.1, 0, rgb(28, 28, 32), Enum.Material.Plastic)
	return m
end

function Furniture.Crate(t)
	local m, box = newFurniture("Crate")
	box("Crate", 3, 3, 3, 0, 0, 0, rgb(170, 125, 75), WOOD, { gun = true })
	box("Slat", 3.1, 0.4, 3.1, 0, 1.3, 0, rgb(130, 92, 55), WOOD)
	return m
end

function Furniture.StreetLamp(t)
	local m, box = newFurniture("StreetLamp")
	local pole = box("Pole", 0.6, 16, 0.6, 0, 0, 0, rgb(45, 48, 55), METAL)
	local arm = box("Arm", 0.4, 0.4, 4, 0, 15.6, 1.8, rgb(45, 48, 55), METAL)
	local head = box("Lamp", 1.8, 0.6, 1.8, 0, 15.2, 3.6, rgb(255, 230, 170), Enum.Material.Neon)
	head:SetAttribute("Kind", "Glass") -- shoot the lamp out!
	-- sickly orange street light, casting long scary shadows. Some of them flicker.
	head.Color = rgb(255, 170, 90)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 110
	light.Color = rgb(255, 160, 80)
	light.Brightness = 2.2
	light.Range = 34
	light.Shadows = true
	CollectionService:AddTag(light, "ShadowLight") -- players' screens only shade the closest few
	light.Parent = head
	CollectionService:AddTag(light, "FlickerLight")
	for _, part in { pole, arm, head } do
		part:SetAttribute("StayAnchored", true)
	end
	pole:SetAttribute("Unbreakable", true)
	arm:SetAttribute("Unbreakable", true)
	return m
end

local GOO = rgb(140, 255, 90)

local function gooDrip(parent, rate)
	local drip = Instance.new("ParticleEmitter")
	drip.Color = ColorSequence.new(GOO)
	drip.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	drip.Lifetime = NumberRange.new(0.6, 1)
	drip.Rate = rate
	drip.Speed = NumberRange.new(1, 2)
	drip.SpreadAngle = Vector2.new(35, 35)
	drip.Acceleration = Vector3.new(0, -25, 0)
	drip.LightEmission = 0.3
	drip.Parent = parent
end

-- A minion that's passed out on the floor, leaking goo. Kick it around!
function Furniture.PassedOutMinion(t)
	local m = Instance.new("Model")
	m.Name = "PassedOutMinion"
	local purple = rgb(130, 60, 210)
	local function ball(name, d, x, y, z, color)
		local p = makePart(m, name, Vector3.new(d, d, d), CFrame.new(x, y, z), color, SMOOTH)
		p.Shape = Enum.PartType.Ball
		return p
	end
	local function block(name, sx, sy, sz, x, y, z, color, rot)
		return makePart(m, name, Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * (rot or CFrame.new()), color, SMOOTH)
	end
	-- a tic-tac minion lying on its back
	local body = makePart(m, "Body", Vector3.new(3.2, 2.4, 2.4), CFrame.new(0.6, 1.2, 0), purple, SMOOTH)
	body.Shape = Enum.PartType.Cylinder
	local head = ball("Head", 2.4, 2.2, 1.2, 0, purple)
	ball("Bottom", 2.4, -1.0, 1.2, 0, rgb(45, 80, 160))
	local overalls = makePart(m, "Overalls", Vector3.new(1.6, 2.46, 2.46), CFrame.new(-0.4, 1.2, 0), rgb(45, 80, 160), SMOOTH)
	overalls.Shape = Enum.PartType.Cylinder
	local band = makePart(m, "Goggle Band", Vector3.new(0.35, 2.46, 2.46), CFrame.new(1.7, 1.2, 0), rgb(40, 40, 46), SMOOTH)
	band.Shape = Enum.PartType.Cylinder
	ball("Eye", 1.05, 1.7, 2.35, 0, WHITE)
	block("X Eye", 0.9, 0.12, 0.12, 1.7, 2.9, 0, BLACK, CFrame.Angles(0, math.rad(45), 0))
	block("X Eye", 0.9, 0.12, 0.12, 1.7, 2.9, 0, BLACK, CFrame.Angles(0, math.rad(-45), 0))
	block("Tongue", 0.7, 0.15, 0.5, 3.35, 0.9, 0.1, rgb(255, 120, 160))
	block("Arm", 0.45, 0.45, 1.9, 0.9, 0.5, 1.9, purple, CFrame.Angles(0, math.rad(25), 0))
	block("Arm", 0.45, 0.45, 1.9, 0.7, 0.5, -1.9, purple, CFrame.Angles(0, math.rad(-40), 0))
	ball("Glove", 0.6, 1.3, 0.45, 2.8, BLACK)
	ball("Glove", 0.6, 1.3, 0.45, -2.75, BLACK)
	block("Leg", 1.2, 0.6, 0.6, -2.5, 0.4, 0.6, rgb(45, 80, 160))
	block("Leg", 1.2, 0.6, 0.6, -2.4, 0.4, -0.7, rgb(45, 80, 160), CFrame.Angles(0, math.rad(20), 0))
	block("Shoe", 0.45, 1.0, 0.8, -3.2, 0.5, 0.6, BLACK)
	block("Shoe", 0.45, 1.0, 0.8, -3.1, 0.5, -0.95, BLACK)
	local puddle = makePart(m, "Goo Puddle", Vector3.new(0.08, 7, 7.5), CFrame.new(2, 0.06, 0.4) * CFrame.Angles(0, 0, math.rad(90)), GOO, SMOOTH)
	puddle.Shape = Enum.PartType.Cylinder
	puddle.Reflectance = 0.25
	puddle.Transparency = 0.15
	puddle.CanCollide = false
	puddle:SetAttribute("StayAnchored", true)
	local splat = makePart(m, "Goo Splat", Vector3.new(0.08, 2.4, 2.4), CFrame.new(-1.5, 0.06, 3) * CFrame.Angles(0, 0, math.rad(90)), GOO, SMOOTH)
	splat.Shape = Enum.PartType.Cylinder
	splat.Reflectance = 0.25
	splat.CanCollide = false
	splat:SetAttribute("StayAnchored", true)
	gooDrip(head, 3)
	gooDrip(body, 2)
	local glow = Instance.new("PointLight") -- the goo glows faintly in the dark
	glow.Color = GOO
	glow.Brightness = 0.8
	glow.Range = 9
	glow.Shadows = false
	glow.Parent = puddle
	return m
end

------------------------------------------------------------------
-- Mansion furniture
------------------------------------------------------------------

local function glassify(part)
	part.Transparency = 0.55
	part.Reflectance = 0.15
	part:SetAttribute("Kind", "Glass")
	part:SetAttribute("SeeThrough", true)
end

-- a walk-in glass shower: tiled back, three glass panes, chrome shower head
function Furniture.GlassShower(t)
	local m, box = newFurniture("GlassShower")
	box("Tray", 5, 0.4, 5, 0, 0, 0, WHITE, MARBLE)
	box("Tile Wall", 5, 8, 0.4, 0, 0.4, -2.3, rgb(205, 215, 215), Enum.Material.Marble)
	glassify(box("Glass", 0.2, 7.4, 4.6, -2.4, 0.4, 0, rgb(200, 230, 240), Enum.Material.Glass))
	glassify(box("Glass", 0.2, 7.4, 4.6, 2.4, 0.4, 0, rgb(200, 230, 240), Enum.Material.Glass))
	glassify(box("Glass Door", 4.6, 7.4, 0.2, 0, 0.4, 2.4, rgb(200, 230, 240), Enum.Material.Glass))
	box("Shower Pipe", 0.2, 1.4, 0.2, 0, 6.6, -1.95, rgb(200, 205, 210), METAL)
	box("Shower Head", 1, 0.25, 1, 0, 7.6, -1.5, rgb(200, 205, 210), METAL)
	box("Soap Shelf", 1.4, 0.2, 0.5, 1.5, 3.6, -1.9, rgb(200, 205, 210), METAL)
	box("Shampoo Bottle", 0.4, 0.9, 0.4, 1.3, 3.8, -1.9, rgb(120, 60, 140), SMOOTH, { gun = true })
	return m
end

function Furniture.Toilet(t)
	local m, box = newFurniture("Toilet")
	box("Bowl", 1.8, 1.6, 2.4, 0, 0, 0.3, WHITE, SMOOTH)
	box("Seat", 1.9, 0.2, 2.4, 0, 1.6, 0.3, WHITE, SMOOTH)
	box("Tank", 2, 2, 0.9, 0, 1.2, -1.2, WHITE, SMOOTH)
	box("Tank Lid", 2.1, 0.2, 1, 0, 3.2, -1.2, WHITE, SMOOTH, { gun = true })
	return m
end

function Furniture.Sink(t)
	local m, box = newFurniture("Sink")
	box("Vanity", 4, 3, 2, 0, 0, 0, t.Wood, WOOD)
	box("Drawer", 3.4, 0.8, 0.2, 0, 1.8, 1.05, WHITE, SMOOTH, { gun = true })
	box("Basin Top", 4.2, 0.3, 2.2, 0, 3, 0, WHITE, MARBLE)
	box("Basin", 1.8, 0.1, 1.2, 0, 3.3, 0.1, rgb(190, 195, 200), METAL)
	box("Faucet", 0.2, 0.8, 0.2, 0, 3.3, -0.7, rgb(200, 205, 210), METAL)
	box("Mirror", 3.2, 3.4, 0.15, 0, 4.4, -0.95, rgb(190, 205, 215), Enum.Material.Glass)
	return m
end

-- brick fireplace with glowing embers (the glow flickers)
function Furniture.Fireplace(t)
	local m, box = newFurniture("Fireplace")
	local brick = rgb(110, 50, 40)
	box("Surround Left", 1.4, 5, 1.6, -2.8, 0, 0, brick, Enum.Material.Brick)
	box("Surround Right", 1.4, 5, 1.6, 2.8, 0, 0, brick, Enum.Material.Brick)
	box("Surround Top", 7, 1.4, 1.6, 0, 3.6, 0, brick, Enum.Material.Brick)
	box("Firebox", 4.2, 3.6, 0.4, 0, 0, -0.6, rgb(20, 18, 18), SMOOTH)
	box("Mantel", 7.6, 0.4, 2, 0, 5, 0.1, t.Wood, WOOD)
	box("Log", 3, 0.5, 0.5, 0, 0.1, 0, rgb(70, 45, 30), WOOD)
	local embers = box("Embers", 2.6, 0.3, 0.8, 0, 0.6, 0, rgb(255, 120, 40), Enum.Material.Neon)
	local glow = Instance.new("PointLight")
	glow.Color = rgb(255, 130, 60)
	glow.Brightness = 1.6
	glow.Range = 16
	glow.Parent = embers
	CollectionService:AddTag(glow, "FlickerLight")
	box("Candlestick", 0.3, 1, 0.3, -2.8, 5.4, 0.2, rgb(210, 180, 90), METAL, { gun = true })
	box("Candlestick", 0.3, 1, 0.3, 2.8, 5.4, 0.2, rgb(210, 180, 90), METAL)
	return m
end

function Furniture.Piano(t)
	local m, box = newFurniture("Piano")
	box("Body", 5.6, 2.8, 2.4, 0, 0.6, 0, BLACK, SMOOTH)
	box("Lid", 5.6, 0.2, 2.4, 0, 3.4, -0.1, BLACK, SMOOTH)
	box("Keys", 5, 0.2, 0.8, 0, 2.6, 1.5, WHITE, SMOOTH)
	box("Legs", 5.2, 0.6, 2, 0, 0, 0, BLACK, SMOOTH)
	box("Music Stand", 2.4, 1, 0.1, 0, 3.6, 0.6, BLACK, SMOOTH)
	box("Bench Seat", 3, 0.4, 1.2, 0, 1.6, 3.2, BLACK, FABRIC, { gun = true })
	box("Bench Legs", 2.6, 1.6, 0.9, 0, 0, 3.2, BLACK, SMOOTH)
	return m
end

function Furniture.GrandfatherClock(t)
	local m, box = newFurniture("GrandfatherClock")
	box("Case", 1.8, 6.6, 1.2, 0, 0, 0, t.Wood, WOOD)
	box("Face", 1.3, 1.3, 0.1, 0, 5, 0.62, rgb(235, 225, 195), SMOOTH)
	box("Pendulum Door", 1.2, 3, 0.1, 0, 1, 0.62, rgb(150, 110, 60), Enum.Material.Glass, { gun = true })
	box("Crown", 2, 0.4, 1.4, 0, 6.6, 0, t.Wood, WOOD)
	return m
end

function Furniture.Statue(t)
	local m, box = newFurniture("Statue")
	local stone = rgb(170, 168, 160)
	box("Plinth", 2.6, 2.6, 2.6, 0, 0, 0, stone, MARBLE)
	box("Body", 1.4, 3, 1, 0, 2.6, 0, stone, MARBLE)
	box("Head", 1, 1, 1, 0, 5.6, 0, stone, MARBLE, { shape = Enum.PartType.Ball })
	box("Arm", 0.4, 2.4, 0.4, -0.95, 3, 0, stone, MARBLE)
	box("Arm", 0.4, 2.4, 0.4, 0.95, 3.2, 0.2, stone, MARBLE)
	return m
end

-- a low cabinet for display cases (glass top)
function Furniture.DisplayCase(t)
	local m, box = newFurniture("DisplayCase")
	box("Cabinet", 5, 3, 2, 0, 0, 0, t.Wood, WOOD)
	box("Drawer", 4.4, 0.8, 0.2, 0, 1.6, 1.05, rgb(210, 180, 90), METAL, { gun = true })
	glassify(box("Glass Top", 5, 2, 2, 0, 3, 0, rgb(210, 230, 240), Enum.Material.Glass))
	box("Trophy", 0.6, 1.2, 0.6, -1.2, 3.1, 0, rgb(230, 190, 70), METAL)
	box("Trophy", 0.6, 1, 0.6, 1.2, 3.1, 0, rgb(200, 200, 210), METAL)
	return m
end

-- a dead tree for the mansion grounds
function Furniture.DeadTree(t)
	local m, box = newFurniture("DeadTree")
	local bark = rgb(50, 40, 34)
	box("Trunk", 1.4, 12, 1.4, 0, 0, 0, bark, WOOD)
	local b1 = box("Branch", 0.5, 6, 0.5, 1.4, 9, 0, bark, WOOD)
	b1.CFrame *= CFrame.Angles(0, 0, math.rad(-40))
	local b2 = box("Branch", 0.5, 5, 0.5, -1.2, 10.5, 0.5, bark, WOOD)
	b2.CFrame *= CFrame.Angles(math.rad(15), 0, math.rad(45))
	local b3 = box("Branch", 0.4, 4, 0.4, 0, 12.5, -1, bark, WOOD)
	b3.CFrame *= CFrame.Angles(math.rad(-35), 0, 0)
	for _, part in m:GetChildren() do
		part:SetAttribute("StayAnchored", true)
		part:SetAttribute("Unbreakable", true)
		CollectionService:RemoveTag(part, "Breakable")
	end
	return m
end

StoreBuilder.Furniture = Furniture

-- STEALTH: big solid furniture is scaled up so a crouching or lying-down
-- player really is hidden behind it. Change a number to resize that furniture.
StoreBuilder.HIDE_SCALE = {
	Piano = 1.1,
	DisplayCase = 1.1,
	Couch = 1.3,
	Armchair = 1.25,
	Bed = 1.25,
	TVStand = 1.3,
	Dresser = 1.25,
	CounterRow = 1.2,
	KitchenIsland = 1.25,
	Fridge = 1.1,
	Bookshelf = 1.15,
	Dumpster = 1.2,
	Crate = 1.3,
	ToyBox = 1.2,
}

-- Minions can see straight through these (open frames, legs, glass). They never hide you.
StoreBuilder.SEE_THROUGH = {
	Statue = true,
	DeadTree = true,
	Chair = true,
	Stool = true,
	DiningTable = true,
	CoffeeTable = true,
	Desk = true,
	FloorLamp = true,
	Plant = true,
	Rug = true,
	Nightstand = true,
	StreetLamp = true,
	TrashBag = true,
}

local function prepareFurniture(piece, kind)
	piece.WorldPivot = CFrame.new()
	local scale = StoreBuilder.HIDE_SCALE[kind]
	if scale and scale ~= 1 then
		piece:ScaleTo(scale)
	end
	if StoreBuilder.SEE_THROUGH[kind] then
		for _, part in piece:GetDescendants() do
			if part:IsA("BasePart") then
				part:SetAttribute("SeeThrough", true)
			end
		end
	end
end

-- Weld a piece of furniture together and unanchor it so it can be knocked around
local function finishFurniture(model)
	local main
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			main = main or part
		end
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			if part.Size.Magnitude < 2.5 then
				part.CastShadow = false -- tiny bits don't need shadows (big FPS win at night)
			end
			if part:GetAttribute("StayAnchored") then
				continue
			end
			if part ~= main then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = main
				weld.Part1 = part
				weld.Parent = part
			end
		end
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and not part:GetAttribute("StayAnchored") then
			part.Anchored = false
		end
	end
	model.PrimaryPart = main
end

------------------------------------------------------------------
-- Walls, floors, ceilings, stairs
------------------------------------------------------------------

local function panelColumn(parent, frame, a, b, y0, y1, color, style)
	if y1 - y0 < 0.05 then
		return
	end
	style = style or {}
	local nu = math.ceil((b - a) / (style.PanelW or PANEL_W) - 0.001)
	local nv = math.ceil((y1 - y0) / (style.PanelH or PANEL_H) - 0.001)
	local du, dv = (b - a) / nu, (y1 - y0) / nv
	for i = 0, nu - 1 do
		for j = 0, nv - 1 do
			local u = a + du * (i + 0.5)
			local y = y0 + dv * (j + 0.5)
			makePart(parent, "Wall", Vector3.new(du, dv, style.Thickness or WALL_T), frame * CFrame.new(u, y, 0), color, style.Material or SMOOTH, "Wall")
		end
	end
end

-- frame: CFrame at the bottom-centre of the wall, wall runs along its X axis
local function buildWall(parent, frame, length, height, openings, theme, style)
	style = style or { Material = theme.WallMaterial }
	local cuts = { -length / 2, length / 2 }
	for _, o in openings do
		table.insert(cuts, o.u - o.w / 2)
		table.insert(cuts, o.u + o.w / 2)
	end
	table.sort(cuts)
	for i = 1, #cuts - 1 do
		local a, b = cuts[i], cuts[i + 1]
		if b - a < 0.05 then
			continue
		end
		local mid = (a + b) / 2
		local opening
		for _, o in openings do
			if math.abs(mid - o.u) < o.w / 2 then
				opening = o
			end
		end
		if not opening then
			panelColumn(parent, frame, a, b, 0, height, theme.Wall, style)
			continue
		end
		panelColumn(parent, frame, a, b, 0, opening.bottom, theme.Wall, style)
		panelColumn(parent, frame, a, b, opening.top, height, theme.Wall, style)
		local h = opening.top - opening.bottom
		local center = frame * CFrame.new(mid, opening.bottom + h / 2, 0)
		if opening.kind == "Window" then
			local glass = makePart(parent, "Window", Vector3.new(b - a, h, 0.3), center, rgb(190, 225, 245), Enum.Material.Glass, "Glass")
			glass.Transparency = 0.55
			glass.Reflectance = 0.1
			glass:SetAttribute("SeeThrough", true)
			makePart(parent, "Window Sill", Vector3.new(b - a + 0.4, 0.3, WALL_T + 0.6), frame * CFrame.new(mid, opening.bottom - 0.15, 0), WHITE, SMOOTH, "Prop")
		elseif opening.kind == "Door" then
			local door = makePart(parent, "Door", Vector3.new(b - a - 0.2, h - 0.1, 0.4), center, theme.Wood, WOOD, "Door")
			CollectionService:AddTag(door, "Door")
			local knob = makePart(door, "Knob", Vector3.new(0.4, 0.4, 0.4), center * CFrame.new((b - a) / 2 - 0.7, -0.5, 0.35), rgb(220, 190, 90), METAL)
			knob.Shape = Enum.PartType.Ball
			knob.Anchored = false
			knob.CanCollide = false
			knob.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = door
			weld.Part1 = knob
			weld.Parent = knob
		end
	end
end

-- A floor/ceiling slab made of tiles. hole = {x0, x1, z0, z1} to leave open (stairs).
local function buildSlab(parent, roomCF, topY, color, material, kind, hole)
	local nx, nz = 5, 4
	local tx, tz = W / nx, D / nz
	for i = 0, nx - 1 do
		for k = 0, nz - 1 do
			local x = -W / 2 + tx * (i + 0.5)
			local z = -D / 2 + tz * (k + 0.5)
			if hole and x > hole[1] and x < hole[2] and z > hole[3] and z < hole[4] then
				continue
			end
			makePart(parent, kind == "Ceiling" and "Ceiling" or "Floor", Vector3.new(tx, 1, tz), roomCF * CFrame.new(x, topY - 0.5, z), color, material, kind)
		end
	end
end

local STAIR_HOLE = { W / 2 - W / 5, W / 2, -D / 2, 0 } -- back-right corner

local function buildStairs(parent, roomCF, baseY, color)
	local steps = 17
	local run = (D / 2) / steps
	local x0, x1 = STAIR_HOLE[1] + 0.3, W / 2 - WALL_T / 2
	for i = 1, steps do
		local height = i * (LEVEL_H / steps)
		local z = -D / 2 + run * (i - 0.5)
		local step = makePart(parent, "Stair", Vector3.new(x1 - x0, height, run), roomCF * CFrame.new((x0 + x1) / 2, baseY + height / 2, z), color, WOOD)
		step:SetAttribute("Unbreakable", true)
	end
end

local function ceilingLight(parent, roomCF, y)
	local fixture = makePart(parent, "Ceiling Light", Vector3.new(3, 0.3, 3), roomCF * CFrame.new(-4, y - 0.15, 2), rgb(255, 244, 225), Enum.Material.Neon, "Prop")
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 228, 190)
	light.Brightness = 1.1
	light.Range = 24
	light.Shadows = true
	CollectionService:AddTag(light, "ShadowLight") -- players' screens only shade the closest few
	light.Parent = fixture
	if math.random() < 0.35 then
		CollectionService:AddTag(light, "FlickerLight") -- about a third of the rooms have a dodgy light
	end
end

local function sign(parent, roomCF, text, theme, y)
	local board = makePart(parent, "Sign", Vector3.new(14, 2.4, 0.4), roomCF * CFrame.new(0, y, D / 2 + WALL_T / 2 + 0.3), WHITE, SMOOTH, "Prop")
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = theme.Accent
	label.Parent = gui
end

local function wallOpenings(def, side, level)
	local list = {}
	local hasWindow = table.find(def.Windows or {}, side) ~= nil
	if side == "Front" and level == 1 then
		table.insert(list, { u = -10, w = 5, bottom = 0, top = 9, kind = "Door" })
		if hasWindow then
			table.insert(list, { u = 5, w = 14, bottom = 1.5, top = 11, kind = "Window" })
		end
	elseif hasWindow then
		table.insert(list, { u = side == "Back" and -4 or 2, w = 8, bottom = 3.5, top = 11, kind = "Window" })
	end
	return list
end

local function buildRoom(def, roomCF, parent)
	local model = Instance.new("Model")
	model.Name = def.Name
	model.Parent = parent
	local theme = def.Theme
	local floors = def.Floors or 1

	local shell = Instance.new("Folder")
	shell.Name = "Walls & Ceilings"
	shell.Parent = model

	-- ground floor (never breaks, it's the store floor)
	local ground = makePart(shell, "Floor", Vector3.new(W, FLOOR_TOP, D), roomCF * CFrame.new(0, FLOOR_TOP / 2, 0), theme.Floor, Enum.Material.WoodPlanks)
	ground:SetAttribute("Unbreakable", true)

	local wallFrames = {
		Front = { CFrame.new(0, 0, D / 2), W + WALL_T },
		Back = { CFrame.new(0, 0, -D / 2), W + WALL_T },
		Left = { CFrame.new(-W / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), D - WALL_T },
		Right = { CFrame.new(W / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), D - WALL_T },
	}

	for level = 1, floors do
		local baseY = FLOOR_TOP + (level - 1) * LEVEL_H
		local wallH = LEVEL_H - 1
		for side, info in wallFrames do
			buildWall(shell, roomCF * CFrame.new(0, baseY, 0) * info[1], info[2], wallH, wallOpenings(def, side, level), theme)
		end
		local isTop = level == floors
		local slabColor = isTop and WHITE or theme.Floor
		local slabMaterial = isTop and SMOOTH or Enum.Material.WoodPlanks
		buildSlab(shell, roomCF, baseY + LEVEL_H, slabColor, slabMaterial, "Ceiling", (not isTop) and STAIR_HOLE or nil)
		ceilingLight(shell, roomCF, baseY + wallH)
		if not isTop then
			buildStairs(shell, roomCF, baseY, theme.Wood)
		end
	end

	sign(model, roomCF, def.Name, theme, FLOOR_TOP + LEVEL_H * floors - 2.3)

	local furnitureFolder = Instance.new("Folder")
	furnitureFolder.Name = "Furniture"
	furnitureFolder.Parent = model
	for _, entry in def.Furniture or {} do
		local kind, x, z, level, rot = entry[1], entry[2], entry[3], entry[4] or 1, entry[5] or 0
		local builder = Furniture[kind]
		if not builder then
			warn("[StoreBuilder] Unknown furniture: " .. tostring(kind))
			continue
		end
		local piece = builder(theme)
		prepareFurniture(piece, kind)
		local y = FLOOR_TOP + (level - 1) * LEVEL_H + 0.02
		piece:PivotTo(roomCF * CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(rot), 0))
		finishFurniture(piece)
		piece.Parent = furnitureFolder
	end
	return model
end

------------------------------------------------------------------
-- The store itself
------------------------------------------------------------------

local BUILDING_SLOTS = {
	CFrame.new(-42, 0, -81),
	CFrame.new(0, 0, -81),
	CFrame.new(42, 0, -81),
	CFrame.new(-42, 0, 81) * CFrame.Angles(0, math.pi, 0),
	CFrame.new(0, 0, 81) * CFrame.Angles(0, math.pi, 0),
	CFrame.new(42, 0, 81) * CFrame.Angles(0, math.pi, 0),
}

local ROOM_SLOTS = {
	CFrame.new(-40, 0, -25),
	CFrame.new(0, 0, -25),
	CFrame.new(40, 0, -25),
	CFrame.new(-20, 0, 25) * CFrame.Angles(0, math.pi, 0),
	CFrame.new(20, 0, 25) * CFrame.Angles(0, math.pi, 0),
}

function StoreBuilder.GenerateStore(origin)
	origin = origin or CFrame.new()
	local old = workspace:FindFirstChild("Store")
	if old then
		old:Destroy()
	end
	local store = Instance.new("Model")
	store.Name = "Store"

	local shell = Instance.new("Folder")
	shell.Name = "Building"
	shell.Parent = store

	local SX, SZ, SH = 128, 100, 42
	local concrete = rgb(215, 215, 212)
	local floor = makePart(shell, "Floor", Vector3.new(SX, 1, SZ), origin * CFrame.new(0, -0.5, 0), rgb(200, 198, 192), Enum.Material.Concrete)
	floor:SetAttribute("Unbreakable", true)
	-- outer walls: smashable big panels, with doorways out to the alleys
	local storeTheme = { Wall = concrete }
	local storeStyle = { PanelW = 8, PanelH = 8.5, Thickness = 2, Material = Enum.Material.Concrete }
	local backDoors = { { u = -20, w = 10, bottom = 0, top = 12, kind = "Doorway" }, { u = 20, w = 10, bottom = 0, top = 12, kind = "Doorway" } }
	local loadingDock = { { u = 0, w = 14, bottom = 0, top = 14, kind = "Doorway" } }
	buildWall(shell, origin * CFrame.new(0, 0, -SZ / 2 - 1), SX + 4, SH, backDoors, storeTheme, storeStyle)
	buildWall(shell, origin * CFrame.new(0, 0, SZ / 2 + 1), SX + 4, SH, backDoors, storeTheme, storeStyle)
	buildWall(shell, origin * CFrame.new(-SX / 2 - 1, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), SZ, SH, loadingDock, storeTheme, storeStyle)
	buildWall(shell, origin * CFrame.new(SX / 2 + 1, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), SZ, SH, loadingDock, storeTheme, storeStyle)
	-- roof with skylights
	local strips = 8
	local stripW = SX / strips
	for i = 0, strips - 1 do
		local x = -SX / 2 + stripW * (i + 0.5)
		local isGlass = i % 2 == 1
		local roof = makePart(shell, isGlass and "Skylight" or "Roof", Vector3.new(stripW, 1, SZ + 4), origin * CFrame.new(x, SH + 0.5, 0), isGlass and rgb(220, 235, 245) or concrete, isGlass and Enum.Material.Glass or SMOOTH)
		roof:SetAttribute("Unbreakable", true)
		if isGlass then
			roof.Transparency = 0.6
		end
	end
	-- aisle stripes
	for _, z in { -9, 9 } do
		makePart(shell, "Aisle Stripe", Vector3.new(SX - 6, 0.05, 0.6), origin * CFrame.new(0, 0.03, z), rgb(250, 200, 60), SMOOTH)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "PlayerSpawn"
	spawn.Size = Vector3.new(8, 0.4, 8)
	spawn.CFrame = origin * CFrame.new(0, 0.2, 0)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Enabled = false -- the game puts players here itself (everyone spawns in the lobby)
	spawn.Color = rgb(250, 200, 60)
	spawn.Material = SMOOTH
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = shell

	-- minions come from the stockroom gaps, the aisle ends and the side streets
	local spawnSpots = {
		Vector3.new(0, 3, -45), Vector3.new(-45, 3, 45), Vector3.new(45, 3, 45), Vector3.new(-60, 3, 0), Vector3.new(60, 3, 0),
		Vector3.new(90, 3, -60), Vector3.new(-90, 3, 60), Vector3.new(90, 3, 60), Vector3.new(-90, 3, -60),
	}
	for _, pos in spawnSpots do
		local marker = makePart(shell, "MinionSpawn", Vector3.new(4, 1, 4), origin * CFrame.new(pos), rgb(140, 70, 220), Enum.Material.Neon)
		marker.Transparency = 0.7
		marker.CanCollide = false
		marker.CanQuery = false
		CollectionService:AddTag(marker, "MinionSpawn")
	end

	local rooms = Instance.new("Folder")
	rooms.Name = "Rooms"
	rooms.Parent = store
	for i, def in StoreBuilder.ROOMS do
		local slot = ROOM_SLOTS[i]
		if not slot then
			warn("[StoreBuilder] Only 5 room spots in the store, skipping " .. def.Name)
			continue
		end
		buildRoom(def, origin * slot, rooms)
	end

	-- the neighbourhood: streets, alleys, 6 more buildings
	local outside = Instance.new("Folder")
	outside.Name = "Neighbourhood"
	outside.Parent = store
	local BX, BZ = 200, 200
	local street = makePart(outside, "Floor", Vector3.new(BX, 1, BZ), origin * CFrame.new(0, -0.55, 0), rgb(60, 62, 68), Enum.Material.Asphalt)
	street:SetAttribute("Unbreakable", true)
	for _, z in { -59, 59 } do
		for x = -90, 90, 12 do
			makePart(outside, "Road Line", Vector3.new(5, 0.05, 0.4), origin * CFrame.new(x, 0.0, z), rgb(240, 220, 120), SMOOTH)
		end
	end
	local edge = {
		{ Vector3.new(BX + 4, 40, 2), CFrame.new(0, 20, -BZ / 2 - 1) },
		{ Vector3.new(BX + 4, 40, 2), CFrame.new(0, 20, BZ / 2 + 1) },
		{ Vector3.new(2, 40, BZ), CFrame.new(-BX / 2 - 1, 20, 0) },
		{ Vector3.new(2, 40, BZ), CFrame.new(BX / 2 + 1, 20, 0) },
	}
	for _, e in edge do
		local wall = makePart(outside, "Boundary Wall", e[1], origin * e[2], rgb(120, 70, 60), Enum.Material.Brick)
		wall:SetAttribute("Unbreakable", true)
	end
	local buildings = Instance.new("Folder")
	buildings.Name = "Buildings"
	buildings.Parent = outside
	for i, def in StoreBuilder.BUILDINGS do
		local slot = BUILDING_SLOTS[i]
		if not slot then
			warn("[StoreBuilder] Only 6 building spots, skipping " .. def.Name)
			continue
		end
		buildRoom(def, origin * slot, buildings)
	end
	local props = Instance.new("Folder")
	props.Name = "Street Props"
	props.Parent = outside
	for _, entry in StoreBuilder.STREET_PROPS do
		local builder = Furniture[entry[1]]
		if builder then
			local piece = builder({})
			prepareFurniture(piece, entry[1])
			piece:PivotTo(origin * CFrame.new(entry[2], 0.02, entry[3]) * CFrame.Angles(0, math.rad(entry[4] or 0), 0))
			finishFurniture(piece)
			piece.Parent = props
		end
	end

	store.Parent = workspace
	local count = 0
	for _, d in store:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	print(("[StoreBuilder] Built the store: %d rooms, %d parts"):format(#rooms:GetChildren(), count))
	return store
end

------------------------------------------------------------------
-- MAP 2: the mansion. 10 rooms off one long hallway, Resident Evil style:
-- red wallpaper, dark wood, a marble foyer, candle-dim lights.
-- Room furniture uses the same { "Furniture", left/right, back/front, 1, turn } list.
-- Rooms are 24 wide (-11 to 11) and 30 deep (-14 to 14). Back (-14) is the hallway door side.
------------------------------------------------------------------

local MW, MD = 24, 30 -- mansion room size
local RE = {
	Red = { Wall = rgb(112, 32, 36), Floor = rgb(70, 46, 34), Accent = rgb(120, 28, 30), Accent2 = rgb(210, 190, 140), Wood = rgb(64, 40, 28) },
	Cream = { Wall = rgb(196, 182, 150), Floor = rgb(70, 46, 34), Accent = rgb(96, 70, 52), Accent2 = rgb(150, 30, 34), Wood = rgb(64, 40, 28) },
	Green = { Wall = rgb(44, 70, 54), Floor = rgb(62, 42, 30), Accent = rgb(60, 90, 70), Accent2 = rgb(200, 180, 120), Wood = rgb(58, 38, 26) },
	Tile = { Wall = rgb(190, 196, 192), Floor = rgb(150, 150, 146), Accent = rgb(90, 110, 120), Accent2 = rgb(220, 220, 215), Wood = rgb(90, 64, 46) },
	Blue = { Wall = rgb(48, 56, 86), Floor = rgb(66, 44, 32), Accent = rgb(70, 80, 130), Accent2 = rgb(210, 200, 170), Wood = rgb(60, 40, 28) },
}

StoreBuilder.MANSION_ROOMS = {
	-- north row (left to right)
	{ Name = "Dining Hall", Theme = RE.Red, Windows = 2, Furniture = {
		{ "DiningTable", -4, 0, 1, 90 }, { "DiningTable", 4, 0, 1, 90 },
		{ "Chair", -6.6, -3, 1, 90 }, { "Chair", -6.6, 3, 1, 90 }, { "Chair", 6.6, -3, 1, -90 }, { "Chair", 6.6, 3, 1, -90 },
		{ "Chair", -1.5, -3.2, 1, 90 }, { "Chair", 1.5, 3.2, 1, -90 },
		{ "Fireplace", 0, 13.2, 1, 180 }, { "GrandfatherClock", -10, -12, 1, 90 }, { "Plant", 10, -12, 1, 0 },
	} },
	{ Name = "Kitchen", Theme = RE.Tile, Windows = 1, Furniture = {
		{ "CounterRow", 0, 13, 1, 180 }, { "Fridge", -9.5, 12.5, 1, 180 }, { "KitchenIsland", 0, 2, 1, 0 },
		{ "Stool", -2.6, -1.4, 1, 0 }, { "Stool", 2.6, -1.4, 1, 0 }, { "Chair", 8, -8, 1, 30 }, { "DisplayCase", -9, -6, 1, 90 },
	} },
	{ Name = "Library", Theme = RE.Green, Windows = 2, Furniture = {
		{ "Bookshelf", -10.6, -6, 1, 90 }, { "Bookshelf", -10.6, 4, 1, 90 }, { "Bookshelf", 10.6, -6, 1, -90 }, { "Bookshelf", 10.6, 4, 1, -90 },
		{ "Bookshelf", 0, 13.4, 1, 180 }, { "Desk", 0, 3, 1, 180 }, { "Chair", 0, 5.6, 1, 180 },
		{ "Rug", 0, -2, 1, 0 }, { "Armchair", -4, -7, 1, 30 }, { "FloorLamp", 5, -9, 1, 0 },
	} },
	{ Name = "Study", Theme = RE.Cream, Windows = 1, Furniture = {
		{ "Desk", 0, 9, 1, 180 }, { "Chair", 0, 11.6, 1, 180 }, { "Bookshelf", -10.6, 2, 1, 90 }, { "Bookshelf", 10.6, 2, 1, -90 },
		{ "Fireplace", -9.5, -9, 1, 90 }, { "Armchair", -3, -6, 1, -60 }, { "Rug", 0, -2, 1, 0 }, { "Statue", 8, -10, 1, -45 },
	} },
	{ Name = "Piano Lounge", Theme = RE.Blue, Windows = 2, Furniture = {
		{ "Piano", -5, 8, 1, 180 }, { "Couch", 4, -2, 1, 180 }, { "Armchair", 9, 5, 1, -120 }, { "Armchair", -1, 4, 1, 140 },
		{ "CoffeeTable", 4, 2, 1, 0 }, { "Rug", 3, 2, 1, 0 }, { "FloorLamp", 10, 12, 1, 0 }, { "GrandfatherClock", -10, -12, 1, 90 },
	} },
	-- south row (left to right as seen from the hallway... they face the hallway too)
	{ Name = "Master Bedroom", Theme = RE.Red, Windows = 2, Furniture = {
		{ "Bed", 0, 9, 1, 180 }, { "Nightstand", -4.6, 12.6, 1, 180 }, { "Nightstand", 4.6, 12.6, 1, 180 },
		{ "Dresser", -10, 0, 1, 90 }, { "Armchair", 7, -6, 1, -140 }, { "Rug", 0, 2, 1, 0 }, { "Chair", -6, -9, 1, 45 }, { "FloorLamp", 10, 12, 1, 0 },
	} },
	{ Name = "Bathroom", Theme = RE.Tile, Windows = 1, Furniture = {
		{ "GlassShower", -8, 11, 1, 180 }, { "Toilet", 2, 12.5, 1, 180 }, { "Sink", 8, 12.8, 1, 180 },
		{ "Sink", 10, 0, 1, -90 }, { "Rug", -2, 2, 1, 0 }, { "Plant", -10, -12, 1, 0 },
	} },
	{ Name = "Grand Foyer", Theme = RE.Cream, Windows = 0, Foyer = true, Furniture = {
		{ "Statue", -7, 2, 1, 30 }, { "Statue", 7, 2, 1, -30 }, { "Armchair", -9, 10, 1, 120 }, { "Armchair", 9, 10, 1, -120 },
		{ "Plant", -10, -12, 1, 0 }, { "Plant", 10, -12, 1, 0 }, { "GrandfatherClock", 10, 4, 1, -90 }, { "FloorLamp", -10, 4, 1, 0 },
	} },
	{ Name = "Guest Bedroom", Theme = RE.Green, Windows = 2, Furniture = {
		{ "Bed", -5, 9, 1, 180 }, { "Nightstand", -9.8, 12.6, 1, 180 }, { "Dresser", 7, 12.6, 1, 180 },
		{ "Desk", 9, -4, 1, -90 }, { "Chair", 6.4, -4, 1, 90 }, { "Rug", -3, 0, 1, 0 },
	} },
	{ Name = "Trophy Room", Theme = RE.Blue, Windows = 1, Furniture = {
		{ "DisplayCase", -6, 12.6, 1, 180 }, { "DisplayCase", 6, 12.6, 1, 180 }, { "DisplayCase", 0, 0, 1, 0 },
		{ "Bookshelf", -10.6, -2, 1, 90 }, { "Armchair", 7, -6, 1, -140 }, { "Statue", -7, -8, 1, 30 }, { "Crate", 9, 5, 1, 20 },
	} },
}

local function slab(parent, cf, sx, sz, tile, color, material, kind, name)
	local nx, nz = math.max(1, math.round(sx / tile)), math.max(1, math.round(sz / tile))
	local tx, tz = sx / nx, sz / nz
	for i = 0, nx - 1 do
		for k = 0, nz - 1 do
			local part = makePart(parent, name, Vector3.new(tx, 1, tz), cf * CFrame.new(-sx / 2 + tx * (i + 0.5), -0.5, -sz / 2 + tz * (k + 0.5)), color, material, kind)
			if not kind then
				part:SetAttribute("Unbreakable", true)
			end
		end
	end
end

local function dimLight(parent, cf, range)
	local fixture = makePart(parent, "Chandelier", Vector3.new(2.4, 0.6, 2.4), cf, rgb(255, 210, 150), Enum.Material.Neon, "Prop")
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 196, 130) -- candle-warm
	light.Brightness = 0.9
	light.Range = range or 22
	light.Shadows = true
	CollectionService:AddTag(light, "ShadowLight")
	light.Parent = fixture
	if math.random() < 0.5 then
		CollectionService:AddTag(light, "FlickerLight")
	end
	return fixture
end

-- hang a painting on whatever wall panel is behind this spot (it falls with the wall)
local PAINT_COLORS = { rgb(90, 60, 40), rgb(40, 50, 70), rgb(70, 30, 30), rgb(50, 60, 40) }
local function hangPainting(model, from, direction)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { model }
	local hit = workspace:Raycast(from, direction, params)
	if not hit or hit.Instance.Name ~= "Wall" then
		return
	end
	local panel = hit.Instance
	local cf = CFrame.lookAt(hit.Position + hit.Normal * 0.15, hit.Position + hit.Normal * 2)
	local frame = makePart(panel, "Painting Frame", Vector3.new(4.2, 3.2, 0.2), cf, rgb(150, 115, 50), WOOD)
	local canvas = makePart(panel, "Painting", Vector3.new(3.6, 2.6, 0.08), cf * CFrame.new(0, 0, -0.12), PAINT_COLORS[math.random(#PAINT_COLORS)], Enum.Material.Fabric)
	frame.CastShadow = false
	canvas.CastShadow = false
end

local function placeFurniture(list, roomCF, folder, theme)
	for _, entry in list do
		local kind, x, z, rot = entry[1], entry[2], entry[3], entry[5] or 0
		local builder = Furniture[kind]
		if not builder then
			warn("[StoreBuilder] Unknown furniture: " .. tostring(kind))
			continue
		end
		local piece = builder(theme)
		prepareFurniture(piece, kind)
		piece:PivotTo(roomCF * CFrame.new(x, FLOOR_TOP + 0.02, z) * CFrame.Angles(0, math.rad(rot), 0))
		finishFurniture(piece)
		piece.Parent = folder
	end
end

function StoreBuilder.GenerateMansion(origin)
	origin = origin or CFrame.new()
	local old = workspace:FindFirstChild("Store")
	if old then
		old:Destroy()
	end
	local store = Instance.new("Model")
	store.Name = "Store"
	store:SetAttribute("Map", "Mansion")
	store.Parent = workspace -- parented early so paintings can find their walls

	local shell = Instance.new("Folder")
	shell.Name = "Building"
	shell.Parent = store

	local COLS, LEFT = 5, -60
	local HALL = 10 -- hallway width (z -5 to 5)
	local wallH = LEVEL_H - 1
	local topY = FLOOR_TOP + LEVEL_H
	local LX, LZ = COLS * MW, HALL + 2 * MD -- 120 x 70

	-- ground floor (dark wood), red hallway runner
	slab(shell, origin * CFrame.new(0, FLOOR_TOP, 0), LX + 2, LZ + 2, 30, rgb(62, 40, 28), Enum.Material.WoodPlanks, nil, "Floor")
	makePart(shell, "Hall Runner", Vector3.new(LX - 6, 0.06, 4), origin * CFrame.new(0, FLOOR_TOP + 0.03, 0), rgb(120, 20, 24), FABRIC)
	-- unbreakable roof above the breakable ceilings
	slab(shell, origin * CFrame.new(0, topY + 3, 0), LX + 4, LZ + 4, 40, rgb(40, 32, 30), SMOOTH, nil, "Roof")

	local rooms = Instance.new("Folder")
	rooms.Name = "Rooms"
	rooms.Parent = store

	for index, def in StoreBuilder.MANSION_ROOMS do
		local north = index <= COLS
		local col = (index - 1) % COLS
		local cx = LEFT + MW * (col + 0.5)
		local cz = (HALL / 2 + MD / 2) * (north and 1 or -1)
		-- local -Z always faces the hallway
		local roomCF = origin * CFrame.new(cx, 0, cz) * (north and CFrame.new() or CFrame.Angles(0, math.pi, 0))
		local model = Instance.new("Model")
		model.Name = def.Name
		model.Parent = rooms
		local walls = Instance.new("Folder")
		walls.Name = "Walls & Ceilings"
		walls.Parent = model
		local theme = def.Theme

		-- hallway wall with a door (the foyer gets a wide open archway)
		local hallOpen = def.Foyer and { { u = 0, w = 10, bottom = 0, top = 12, kind = "Doorway" } } or { { u = 0, w = 5, bottom = 0, top = 9, kind = "Door" } }
		buildWall(walls, roomCF * CFrame.new(0, FLOOR_TOP, -MD / 2), MW + WALL_T, wallH, hallOpen, theme)
		-- outside wall: windows, and the foyer has the front doors
		local outside = {}
		if def.Foyer then
			table.insert(outside, { u = 0, w = 7, bottom = 0, top = 11, kind = "Door" })
		else
			if def.Windows >= 1 then
				table.insert(outside, { u = def.Windows == 2 and -5.5 or 0, w = 5, bottom = 4, top = 12, kind = "Window" })
			end
			if def.Windows >= 2 then
				table.insert(outside, { u = 5.5, w = 5, bottom = 4, top = 12, kind = "Window" })
			end
		end
		buildWall(walls, roomCF * CFrame.new(0, FLOOR_TOP, MD / 2), MW + WALL_T, wallH, outside, theme)
		-- side walls: each room builds its world-left wall, the last in a row builds the right one too.
		-- Some neighbours get a connecting door (bedroom <-> bathroom, dining <-> kitchen).
		local worldLeft = origin * CFrame.new(cx - MW / 2, FLOOR_TOP, cz) * CFrame.Angles(0, math.pi / 2, 0)
		local connect = def.Name == "Kitchen" or def.Name == "Bathroom"
		buildWall(walls, worldLeft, MD - WALL_T, wallH, connect and { { u = 6, w = 4.5, bottom = 0, top = 9, kind = "Door" } } or {}, theme)
		if col == COLS - 1 then
			local worldRight = origin * CFrame.new(cx + MW / 2, FLOOR_TOP, cz) * CFrame.Angles(0, math.pi / 2, 0)
			buildWall(walls, worldRight, MD - WALL_T, wallH, { { u = 0, w = 5, bottom = 4, top = 12, kind = "Window" } }, theme)
		end
		-- breakable ceiling and a dim chandelier
		slab(walls, roomCF * CFrame.new(0, topY, 0), MW, MD, 6, theme.Wall:Lerp(rgb(30, 25, 25), 0.5), SMOOTH, "Ceiling", "Ceiling")
		dimLight(walls, roomCF * CFrame.new(0, topY - 1.5, 0))
		if def.Foyer then
			-- black and white marble floor
			local tile = 6
			for i = 0, MW / tile - 1 do
				for k = 0, MD / tile - 1 do
					local color = (i + k) % 2 == 0 and rgb(225, 222, 214) or rgb(40, 38, 40)
					local t = makePart(walls, "Marble Tile", Vector3.new(tile, 0.06, tile), roomCF * CFrame.new(-MW / 2 + tile * (i + 0.5), FLOOR_TOP + 0.03, -MD / 2 + tile * (k + 0.5)), color, MARBLE)
					t:SetAttribute("Unbreakable", true)
				end
			end
			local spawn = Instance.new("SpawnLocation")
			spawn.Name = "PlayerSpawn"
			spawn.Size = Vector3.new(6, 0.2, 6)
			spawn.CFrame = roomCF * CFrame.new(0, FLOOR_TOP + 0.12, 4)
			spawn.Anchored = true
			spawn.Neutral = true
			spawn.Enabled = false -- the game puts players here itself
			spawn.Transparency = 1
			spawn.CanCollide = false
			spawn.Parent = shell
		end
		local furniture = Instance.new("Folder")
		furniture.Name = "Furniture"
		furniture.Parent = model
		placeFurniture(def.Furniture, roomCF, furniture, theme)
		-- a couple of creepy paintings on the side walls
		local eye = (roomCF * CFrame.new(0, FLOOR_TOP + 8, 3)).Position
		hangPainting(walls, eye, roomCF:VectorToWorldSpace(Vector3.new(-30, 0, 0)))
		hangPainting(walls, eye, roomCF:VectorToWorldSpace(Vector3.new(30, 0, 0)))
	end

	-- hallway: end windows, ceiling, chandeliers, paintings, clocks
	local hall = Instance.new("Model")
	hall.Name = "Hallway"
	hall.Parent = rooms
	local hallTheme = RE.Red
	for _, side in { -1, 1 } do
		buildWall(hall, origin * CFrame.new(side * LX / 2, FLOOR_TOP, 0) * CFrame.Angles(0, math.pi / 2, 0), HALL - WALL_T, wallH, { { u = 0, w = 4, bottom = 4, top = 12, kind = "Window" } }, hallTheme)
	end
	slab(hall, origin * CFrame.new(0, topY, 0), LX, HALL, 8, rgb(60, 30, 30), SMOOTH, "Ceiling", "Ceiling")
	for x = -45, 45, 30 do
		dimLight(hall, origin * CFrame.new(x, topY - 1.5, 0), 20)
	end
	local hallFurniture = Instance.new("Folder")
	hallFurniture.Name = "Furniture"
	hallFurniture.Parent = hall
	placeFurniture({ { "GrandfatherClock", -54, -3.6, 1, 0 }, { "Plant", 54, 3.6, 1, 0 }, { "Statue", 54, -3.4, 1, 0 }, { "Plant", -54, 3.6, 1, 0 } }, origin, hallFurniture, hallTheme)

	-- the grounds: dead grass, an iron fence, dead trees, lamp posts
	local outside = Instance.new("Folder")
	outside.Name = "Grounds"
	outside.Parent = store
	local GX, GZ = 200, 200
	local grass = makePart(outside, "Floor", Vector3.new(GX, 1, GZ), origin * CFrame.new(0, -0.55, 0), rgb(46, 52, 36), Enum.Material.Grass)
	grass:SetAttribute("Unbreakable", true)
	makePart(outside, "Path", Vector3.new(8, 0.06, 64), origin * CFrame.new(0, 0, -LZ / 2 - 32), rgb(90, 86, 80), Enum.Material.Cobblestone):SetAttribute("Unbreakable", true)
	local fence = {
		{ Vector3.new(GX + 4, 14, 1), CFrame.new(0, 7, -GZ / 2 - 0.5) },
		{ Vector3.new(GX + 4, 14, 1), CFrame.new(0, 7, GZ / 2 + 0.5) },
		{ Vector3.new(1, 14, GZ), CFrame.new(-GX / 2 - 0.5, 7, 0) },
		{ Vector3.new(1, 14, GZ), CFrame.new(GX / 2 + 0.5, 7, 0) },
	}
	for _, f in fence do
		local wall = makePart(outside, "Iron Fence", f[1], origin * f[2], rgb(25, 25, 28), Enum.Material.DiamondPlate)
		wall:SetAttribute("Unbreakable", true)
	end
	local props = Instance.new("Folder")
	props.Name = "Grounds Props"
	props.Parent = outside
	placeFurniture({
		{ "DeadTree", -30, -55, 1, 20 }, { "DeadTree", 34, -62, 1, 80 }, { "DeadTree", -78, 20, 1, 140 }, { "DeadTree", 80, -10, 1, 200 },
		{ "DeadTree", -40, 70, 1, 260 }, { "DeadTree", 55, 72, 1, 310 },
		{ "StreetLamp", -8, -48, 1, 90 }, { "StreetLamp", 8, -62, 1, -90 },
		{ "PassedOutMinion", -20, -45, 1, 30 }, { "PassedOutMinion", 70, 50, 1, 160 },
		{ "Crate", -70, -40, 1, 10 }, { "TrashBag", 72, -42, 1, 0 },
	}, origin, props, RE.Cream)

	-- minions come from the woods, round the back and through the side windows
	local spawnSpots = {
		Vector3.new(0, 3, -85), Vector3.new(-80, 3, -70), Vector3.new(80, 3, -70), Vector3.new(-85, 3, 0), Vector3.new(85, 3, 0),
		Vector3.new(-60, 3, 80), Vector3.new(60, 3, 80), Vector3.new(0, 3, 85),
	}
	for _, pos in spawnSpots do
		local marker = makePart(shell, "MinionSpawn", Vector3.new(4, 1, 4), origin * CFrame.new(pos), rgb(140, 70, 220), Enum.Material.Neon)
		marker.Transparency = 0.7
		marker.CanCollide = false
		marker.CanQuery = false
		CollectionService:AddTag(marker, "MinionSpawn")
	end

	local count = 0
	for _, d in store:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	print(("[StoreBuilder] Built the mansion: %d rooms, %d parts"):format(#StoreBuilder.MANSION_ROOMS, count))
	return store
end

------------------------------------------------------------------
-- The lobby: where everyone waits and picks the next round's settings.
-- It sits far away from the maps and never gets reset.
------------------------------------------------------------------

StoreBuilder.LOBBY_CFRAME = CFrame.new(0, 0, 420)

function StoreBuilder.GenerateLobby()
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	local origin = StoreBuilder.LOBBY_CFRAME
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	local S, H = 48, 20
	local dark, trim = rgb(28, 22, 38), rgb(150, 70, 230)
	local function solid(name, size, cf, color, material)
		local p = makePart(lobby, name, size, origin * cf, color, material or SMOOTH)
		p:SetAttribute("Unbreakable", true)
		return p
	end
	solid("Floor", Vector3.new(S, 1, S), CFrame.new(0, -0.5, 0), rgb(40, 34, 52), Enum.Material.Slate)
	solid("Ceiling", Vector3.new(S, 1, S), CFrame.new(0, H + 0.5, 0), dark)
	for _, w in {
		{ Vector3.new(S, H, 1), CFrame.new(0, H / 2, -S / 2) },
		{ Vector3.new(S, H, 1), CFrame.new(0, H / 2, S / 2) },
		{ Vector3.new(1, H, S), CFrame.new(-S / 2, H / 2, 0) },
		{ Vector3.new(1, H, S), CFrame.new(S / 2, H / 2, 0) },
	} do
		solid("Wall", w[1], w[2], dark)
	end
	-- glowing purple trim around the floor and a ring in the middle
	for _, t in {
		{ Vector3.new(S, 0.3, 0.4), CFrame.new(0, 0.15, -S / 2 + 0.7) },
		{ Vector3.new(S, 0.3, 0.4), CFrame.new(0, 0.15, S / 2 - 0.7) },
		{ Vector3.new(0.4, 0.3, S), CFrame.new(-S / 2 + 0.7, 0.15, 0) },
		{ Vector3.new(0.4, 0.3, S), CFrame.new(S / 2 - 0.7, 0.15, 0) },
	} do
		solid("Trim", t[1], t[2], trim, Enum.Material.Neon)
	end
	local pad = solid("Ring", Vector3.new(0.2, 14, 14), CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2), trim, Enum.Material.Neon)
	pad.Shape = Enum.PartType.Cylinder
	pad.Transparency = 0.6
	-- big title on the back wall
	local board = solid("Title", Vector3.new(30, 7, 0.4), CFrame.new(0, 13, -S / 2 + 0.8), dark)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 1
	title.Text = "MINION MAYHEM"
	title.TextScaled = true
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = rgb(190, 120, 255)
	title.Parent = gui
	-- a few minions in display tubes for fun
	for _, x in { -16, 16 } do
		local tube = solid("Display Tube", Vector3.new(10, 4.4, 4.4), CFrame.new(x, 5, -S / 2 + 4) * CFrame.Angles(0, 0, math.pi / 2), rgb(180, 220, 255), Enum.Material.Glass)
		tube.Shape = Enum.PartType.Cylinder
		tube.Transparency = 0.7
		local m = Furniture.PassedOutMinion({})
		m.WorldPivot = CFrame.new()
		m:PivotTo(origin * CFrame.new(x, 1.3, -S / 2 + 4) * CFrame.Angles(0, 0, math.pi / 2))
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p:SetAttribute("Unbreakable", true)
			elseif p:IsA("ParticleEmitter") then
				p:Destroy()
			end
		end
		m.Parent = lobby
	end
	for _, pos in { Vector3.new(-12, H - 1, -12), Vector3.new(12, H - 1, -12), Vector3.new(-12, H - 1, 12), Vector3.new(12, H - 1, 12) } do
		local lamp = solid("Lobby Light", Vector3.new(3, 0.4, 3), CFrame.new(pos), rgb(220, 200, 255), Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = rgb(200, 170, 255)
		light.Brightness = 1.4
		light.Range = 30
		light.Parent = lamp
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Size = Vector3.new(8, 0.2, 8)
	spawn.CFrame = origin * CFrame.new(0, 0.1, 8)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Parent = lobby
	lobby.Parent = workspace
	return lobby
end

------------------------------------------------------------------
-- MAPS FOLDER: the real maps now live in ReplicatedStorage > Maps
-- (Store, Mansion and, if you add one, Lobby). Build(), BuildMansion()
-- and BuildLobby() just copy those into Workspace, so whatever you build
-- or change by hand in that folder is exactly what spawns in the game.
--
-- The part-by-part generators above are kept as GenerateStore(),
-- GenerateMansion() and GenerateLobby(), in case you ever want a fresh
-- copy to start over from.
------------------------------------------------------------------

local function mapsFolder()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local folder = ReplicatedStorage:FindFirstChild("Maps") or workspace:FindFirstChild("Maps")
	if not folder then
		-- during a game the server tucks the folder into ServerStorage
		local ok, serverStorage = pcall(game.GetService, game, "ServerStorage")
		folder = ok and serverStorage and serverStorage:FindFirstChild("Maps")
	end
	return folder
end

-- copies a map out of the Maps folder into Workspace under the given name
function StoreBuilder.SpawnMap(mapName, asName)
	local folder = mapsFolder()
	local source = folder and folder:FindFirstChild(mapName)
	if not source then
		return nil
	end
	asName = asName or mapName
	local old = workspace:FindFirstChild(asName)
	if old and old ~= source then
		old:Destroy()
	end
	local map = source:Clone()
	map.Name = asName
	map:SetAttribute("Map", mapName)
	map.Parent = workspace
	return map
end

function StoreBuilder.Build(origin)
	return StoreBuilder.SpawnMap("Store", "Store") or StoreBuilder.GenerateStore(origin)
end

function StoreBuilder.BuildMansion(origin)
	-- the mansion plays as workspace.Store too, so the game finds it the same way
	return StoreBuilder.SpawnMap("Mansion", "Store") or StoreBuilder.GenerateMansion(origin)
end

function StoreBuilder.BuildLobby()
	return StoreBuilder.SpawnMap("Lobby", "Lobby") or StoreBuilder.GenerateLobby()
end

return StoreBuilder
