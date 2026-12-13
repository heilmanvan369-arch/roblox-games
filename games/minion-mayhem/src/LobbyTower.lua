--[[ LobbyTower (ModuleScript, ServerScriptService): builds the RAT RACE lobby.
     A derelict rusted warehouse. In the middle a stepped steel tower: level 1 is the
     warehouse floor, levels 2-5 are rusty decks stacked on top, each one smaller.
     Climb junk piles (beds, dressers, desks, fridges, old cars), broken ladders with
     steel beams to jump to, and vines. Casino slot machines pick a game mode.
     Everything is saved in the place, so it can all be moved and edited in Studio. ]]
local CollectionService = game:GetService("CollectionService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("ChaosConfig"))
local T = {}
local rgb, V = Color3.fromRGB, Vector3.new
local M = Enum.Material
T.GAP = 30 -- studs between levels
T.FLOOR = 140 -- warehouse half size
T.DECK = { 110, 60, 50, 40, 30 } -- half size of each level (1 = the warehouse floor area)
T.ORIGIN = V(0, 0, 900)
T.SPAWN = V(0, 4, 112)
T.MODES = { "Horde", "Bonk", "Moon", "Blackout", "SkyDrop", "GunGame" }
T.ESCAPES = { "DNA", "Chopper", "Switches", "LastStand", "Skylight" }

local RUST, RUST2, RUST3 = rgb(118, 64, 38), rgb(86, 48, 32), rgb(150, 86, 48)
local STEEL, DARK, GRIME = rgb(84, 88, 92), rgb(34, 32, 36), rgb(66, 60, 50)
local CONCRETE = rgb(96, 92, 86)
local WHITE = Color3.new(1, 1, 1)
local NEON = { rgb(255, 40, 140), rgb(40, 230, 255), rgb(255, 220, 40), rgb(120, 255, 90), rgb(190, 80, 255), rgb(255, 120, 30) }

function T.Build()
	local rng = Random.new(7)
	local root = Instance.new("Model")
	root.Name = "Lobby"
	root:SetAttribute("Tower", true)
	root:SetAttribute("Style", "RatRace")
	local O = CFrame.new(T.ORIGIN)
	local GAP, DECK = T.GAP, T.DECK
	local groups = {}
	local function group(name)
		if not groups[name] then
			local m = Instance.new("Model")
			m.Name = name
			m.Parent = root
			groups[name] = m
		end
		return groups[name]
	end
	local current = group("Shell")
	local function cfOf(cf)
		return typeof(cf) == "Vector3" and CFrame.new(cf) or cf
	end
	-- every position below is relative to the lobby origin
	local function part(name, size, cf, color, mat, props)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color, p.Anchored = name, size, color, true
		p.CFrame = O * cfOf(cf)
		p.Material = mat or M.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		for k, v in props or {} do
			p[k] = v
		end
		p.Parent = current
		return p
	end
	local DECO = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	local function deco(name, size, cf, color, mat, extra)
		local props = table.clone(DECO)
		for k, v in extra or {} do
			props[k] = v
		end
		return part(name, size, cf, color, mat, props)
	end
	local function cyl(name, length, dia, cf, color, mat, props)
		props = props and table.clone(props) or {}
		props.Shape = Enum.PartType.Cylinder
		return part(name, V(length, dia, dia), cfOf(cf), color, mat, props)
	end
	local function vcyl(name, height, dia, pos, color, mat, props) -- standing cylinder
		return cyl(name, height, dia, CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), color, mat, props)
	end
	local function side(i) -- frame whose +Z points out through side i
		return CFrame.Angles(0, i * math.pi / 2, 0)
	end
	local function rustTone()
		return ({ RUST, RUST2, RUST3, GRIME, STEEL })[rng:NextInteger(1, 5)]
	end

	------------------------------------------------------------ flashing bulbs and signs
	local flashIndex = 0
	local function bulb(pos, set)
		flashIndex += 1
		local b = deco("Bulb", V(0.7, 0.7, 0.7), pos, NEON[flashIndex % #NEON + 1], M.Neon, { Shape = Enum.PartType.Ball })
		b:SetAttribute("I", flashIndex)
		b:SetAttribute("Set", set or 1)
		CollectionService:AddTag(b, "Flash")
		return b
	end
	-- a Vegas marquee bolted onto rusty metal: chasing bulbs round the edge, glowing text
	local function marquee(size, cf, text, opts)
		opts = opts or {}
		cf = cfOf(cf)
		local board = part(opts.name or "Marquee", size, cf, opts.board or RUST2, M.DiamondPlate, opts.solid and {} or DECO)
		local faces = opts.both and { Enum.NormalId.Front, Enum.NormalId.Back } or { Enum.NormalId.Front }
		for _, face in faces do
			local g = Instance.new("SurfaceGui")
			g.Face, g.LightInfluence, g.Brightness = face, 0, 2.2
			g.SizingMode, g.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, size.Y > 10 and 12 or 24
			g.Parent = board
			local l = Instance.new("TextLabel")
			l.Size, l.Position = UDim2.fromScale(0.92, 0.8), UDim2.fromScale(0.04, 0.1)
			l.BackgroundTransparency, l.Font, l.TextScaled = 1, opts.font or Enum.Font.Bangers, true
			l.Text, l.TextColor3 = text, WHITE
			l.TextStrokeTransparency, l.TextStrokeColor3 = 0.2, opts.stroke or rgb(40, 0, 30)
			local grad = Instance.new("UIGradient")
			local c = opts.colors or { NEON[1], NEON[3], NEON[2] }
			grad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c[1]), ColorSequenceKeypoint.new(0.5, c[2]), ColorSequenceKeypoint.new(1, c[3]) })
			grad.Parent = l
			l.Parent = g
		end
		CollectionService:AddTag(board, "Blink")
		if size.X >= 14 then -- the neon spills coloured light onto the rust around it
			local l = Instance.new("SurfaceLight")
			l.Face, l.Range, l.Brightness, l.Angle = Enum.NormalId.Front, math.clamp(size.X * 1.1, 18, 60), size.X >= 30 and 3 or 2, 140
			l.Color = (opts.colors or NEON)[1]
			l.Parent = board
		end
		if opts.flicker then
			board:SetAttribute("Flicker", true)
		end
		-- bulbs round the frame
		local w, h, step = size.X, size.Y, opts.step or 2.6
		local out = -size.Z / 2 - 0.3
		local set = opts.set or rng:NextInteger(1, 3)
		local nx, ny = math.max(2, math.floor(w / step)), math.max(1, math.floor(h / step))
		for i = 0, nx do
			local x = -w / 2 + w * i / nx
			bulb((cf * CFrame.new(x, h / 2 + 0.2, out)).Position, set)
			bulb((cf * CFrame.new(x, -h / 2 - 0.2, out)).Position, set)
			if opts.both then
				bulb((cf * CFrame.new(x, h / 2 + 0.2, -out)).Position, set)
			end
		end
		for j = 1, ny - 1 do
			local y = -h / 2 + h * j / ny
			bulb((cf * CFrame.new(-w / 2 - 0.2, y, out)).Position, set)
			bulb((cf * CFrame.new(w / 2 + 0.2, y, out)).Position, set)
		end
		return board
	end
	local function facing(pos, dir)
		return CFrame.lookAt(pos, pos + dir)
	end

	------------------------------------------------------------ the warehouse
	current = group("Shell")
	local F, H = T.FLOOR, GAP * 5 + 40
	part("Warehouse Floor", V(F * 2, 2, F * 2), V(0, -1, 0), CONCRETE, M.Concrete)
	for i = 1, 26 do -- oil stains, puddles and rust bleeding into the concrete
		local s = rng:NextNumber(4, 16)
		local at = V(rng:NextNumber(-F + 10, F - 10), 0.03 + i * 0.002, rng:NextNumber(-F + 10, F - 10))
		if i % 3 == 0 then
			deco("Puddle", V(0.06, s, s * rng:NextNumber(0.5, 1)), CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi / 2), rgb(20, 22, 26), M.Glass, { Shape = Enum.PartType.Cylinder, Reflectance = 0.35, Transparency = 0.1 })
		else
			deco("Stain", V(0.06, s, s * 0.7), CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi / 2), i % 2 == 0 and rgb(40, 34, 28) or RUST2, M.Slate, { Shape = Enum.PartType.Cylinder })
		end
	end
	for i = 0, 3 do
		local f = side(i)
		part("Warehouse Wall", V(F * 2 + 4, H, 2), f * CFrame.new(0, H / 2, F + 1), rgb(92, 70, 58), M.CorrodedMetal)
		for x = -F + 5, F - 5, 10 do -- corrugated ribs
			deco("Rib", V(1.2, H, 0.8), f * CFrame.new(x, H / 2, F - 0.2), rustTone(), M.CorrodedMetal)
		end
		for x = -F + 20, F - 20, 40 do -- big steel columns
			part("Wall Column", V(3, H, 3), f * CFrame.new(x, H / 2, F - 1.5), DARK, M.Metal)
		end
		deco("Rust Bleed", V(F * 2, 14, 0.2), f * CFrame.new(0, 7, F - 0.1), RUST2, M.Slate, { Transparency = 0.25 })
	end
	-- roof: panels with a few torn out, so dusty light falls through
	local holes = { [9] = true, [17] = true, [31] = true, [23] = true }
	local n = 0
	for x = -F + 20, F - 20, 40 do
		for z = -F + 20, F - 20, 40 do
			n += 1
			if not holes[n] then
				part("Roof Panel", V(40, 1.5, 40), V(x, H, z), rgb(52, 44, 40), M.CorrodedMetal)
			end
		end
	end
	for x = -F + 20, F - 20, 40 do
		part("Roof Girder", V(2, 3, F * 2), V(x, H - 2.5, 0), DARK, M.Metal)
	end
	-- hanging industrial lamps (few lights, kept cheap)
	local LAMPS = { V(-70, 40, -70), V(70, 40, -70), V(-70, 40, 70), V(70, 40, 70), V(0, 40, 100), V(-100, 40, 0), V(100, 40, 0), V(0, 40, -100), V(-96, 30, 80), V(70, 30, 96) }
	for i, at in LAMPS do
		local cable = H - at.Y
		deco("Lamp Cable", V(0.2, cable, 0.2), at + V(0, cable / 2, 0), DARK)
		local shade = deco("Lamp Shade", V(5, 1.6, 5), at, DARK, M.Metal)
		local glow = deco("Lamp Bulb", V(2, 0.6, 2), at - V(0, 1, 0), rgb(255, 210, 150), M.Neon)
		local l = Instance.new("SpotLight")
		l.Face, l.Angle, l.Range, l.Brightness, l.Color = Enum.NormalId.Bottom, 80, 60, 3.5, rgb(255, 205, 160)
		l.Parent = glow
		shade.Name = "Lamp " .. i
	end

	-- giant RAT RACE signs: dopamine on a dead factory wall
	current = group("Signs")
	marquee(V(96, 26, 1), facing(V(0, 98, -F + 3), V(0, 0, 1)), "RAT RACE", { step = 3, colors = { NEON[1], NEON[3], NEON[1] }, set = 1 })
	marquee(V(70, 18, 1), facing(V(F - 3, 70, -10), V(-1, 0, 0)), "RAT RACE", { step = 3, colors = { NEON[2], NEON[5], NEON[2] }, set = 2 })
	marquee(V(70, 18, 1), facing(V(-F + 3, 70, 10), V(1, 0, 0)), "RAT RACE", { step = 3, colors = { NEON[4], NEON[3], NEON[4] }, set = 3, flicker = true })
	marquee(V(40, 9, 1), facing(V(0, 70, F - 3), V(0, 0, -1)), "KEEP CLIMBING", { colors = { NEON[3], NEON[6], NEON[3] } })
	local CHEESE = {
		{ "JACKPOT!", V(-F + 3, 26, -60), V(1, 0, 0), V(22, 6, 1) },
		{ "777", V(F - 3, 22, 60), V(-1, 0, 0), V(16, 7, 1) },
		{ "YOU'RE A WINNER", V(-F + 3, 40, 70), V(1, 0, 0), V(30, 5, 1) },
		{ "HAPPY HOUR", V(F - 3, 44, -70), V(-1, 0, 0), V(24, 6, 1) },
		{ "OPEN 24/7", V(60, 30, -F + 3), V(0, 0, 1), V(22, 6, 1) },
		{ "DON'T STOP", V(-60, 36, -F + 3), V(0, 0, 1), V(22, 6, 1) },
		{ "SMILE :)", V(70, 18, F - 3), V(0, 0, -1), V(16, 5, 1) },
		{ "ALMOST THERE", V(-70, 24, F - 3), V(0, 0, -1), V(24, 5, 1) },
	}
	for i, s in CHEESE do
		marquee(s[4], facing(s[2], s[3]), s[1], { colors = { NEON[i % #NEON + 1], WHITE, NEON[(i + 2) % #NEON + 1] }, flicker = i % 3 == 0 })
	end

	------------------------------------------------------------ junk: real-looking props
	local WOODS = { rgb(104, 70, 44), rgb(86, 58, 40), rgb(122, 88, 58), rgb(70, 50, 36) }
	local FABRIC = { rgb(150, 140, 112), rgb(120, 96, 90), rgb(96, 110, 120), rgb(140, 120, 80) }
	local CAR = { rgb(120, 40, 36), rgb(60, 82, 96), rgb(150, 130, 80), rgb(70, 90, 60) }
	local function pick(list)
		return list[rng:NextInteger(1, #list)]
	end
	-- each prop sits on base (a CFrame at its bottom centre) and returns its height
	local PROPS = {}
	PROPS.crate = { h = 3.6, w = 5, d = 5, make = function(b)
		local wood = pick(WOODS)
		part("Crate", V(5, 3.6, 5), b * CFrame.new(0, 1.8, 0), wood, M.WoodPlanks)
		for _, y in { 0.5, 3.1 } do
			deco("Crate Band", V(5.1, 0.4, 5.1), b * CFrame.new(0, y, 0), wood:Lerp(DARK, 0.4), M.Wood)
		end
	end }
	PROPS.bed = { h = 2.4, w = 5.2, d = 9, make = function(b)
		part("Bed Frame", V(5.2, 1.2, 9), b * CFrame.new(0, 0.6, 0), pick(WOODS), M.Wood)
		local cloth = pick(FABRIC)
		part("Mattress", V(4.8, 1.2, 8.6), b * CFrame.new(0, 1.8, 0), cloth, M.Fabric)
		deco("Stain", V(2.4, 0.05, 2), b * CFrame.new(rng:NextNumber(-1, 1), 2.42, rng:NextNumber(-2, 2)), cloth:Lerp(RUST2, 0.6), M.Fabric)
		deco("Pillow", V(3.2, 0.6, 1.6), b * CFrame.new(0, 2.6, 3.4) * CFrame.Angles(0.1, 0, 0), cloth:Lerp(WHITE, 0.3), M.Fabric)
		for _, x in { -2.4, 2.4 } do
			for _, z in { -4.3, 4.3 } do
				deco("Bed Leg", V(0.4, 0.5, 0.4), b * CFrame.new(x, -0.05, z), DARK, M.Wood)
			end
		end
	end }
	PROPS.dresser = { h = 4.2, w = 6, d = 3, make = function(b)
		local wood = pick(WOODS)
		part("Dresser", V(6, 4.2, 3), b * CFrame.new(0, 2.1, 0), wood, M.Wood)
		for j = 0, 2 do
			local open = rng:NextNumber() < 0.25 and 0.6 or 0
			deco("Drawer", V(5.4, 1.1, 0.2), b * CFrame.new(0, 0.7 + j * 1.3, -1.55 - open), wood:Lerp(WHITE, 0.08), M.Wood)
			deco("Knob", V(0.3, 0.3, 0.3), b * CFrame.new(-1.4, 0.7 + j * 1.3, -1.7 - open), rgb(160, 140, 90), M.Metal)
			deco("Knob", V(0.3, 0.3, 0.3), b * CFrame.new(1.4, 0.7 + j * 1.3, -1.7 - open), rgb(160, 140, 90), M.Metal)
		end
	end }
	PROPS.cabinet = { h = 5, w = 3.2, d = 3.4, make = function(b)
		local c = pick({ rgb(96, 100, 88), rgb(110, 96, 70), rgb(80, 86, 92) })
		part("Filing Cabinet", V(3.2, 5, 3.4), b * CFrame.new(0, 2.5, 0), c, M.Metal)
		for j = 0, 3 do
			deco("Drawer Line", V(3, 0.08, 0.1), b * CFrame.new(0, 1.25 * j + 1.2, -1.72), DARK, M.Metal)
			deco("Handle", V(1, 0.2, 0.2), b * CFrame.new(0, 1.25 * j + 0.7, -1.78), STEEL, M.Metal)
		end
		deco("Rust", V(3.25, 1.4, 3.45), b * CFrame.new(0, 0.6, 0), RUST, M.CorrodedMetal, { Transparency = 0.35 })
	end }
	PROPS.desk = { h = 3.2, w = 6.5, d = 3.4, make = function(b)
		local wood = pick(WOODS)
		part("Desk Top", V(6.5, 0.4, 3.4), b * CFrame.new(0, 3, 0), wood, M.Wood)
		for _, x in { -3, 3 } do
			for _, z in { -1.5, 1.5 } do
				part("Desk Leg", V(0.4, 2.8, 0.4), b * CFrame.new(x, 1.4, z), wood:Lerp(DARK, 0.3), M.Wood)
			end
		end
		part("Desk Drawers", V(2, 2.4, 3), b * CFrame.new(2, 1.6, 0), wood, M.Wood)
	end }
	PROPS.fridge = { h = 6.4, w = 3.4, d = 3.2, make = function(b)
		local c = pick({ rgb(196, 190, 162), rgb(170, 176, 160), rgb(150, 160, 150) })
		part("Fridge", V(3.4, 6.4, 3.2), b * CFrame.new(0, 3.2, 0), c, M.SmoothPlastic)
		deco("Fridge Line", V(3.3, 0.08, 0.1), b * CFrame.new(0, 4.4, -1.62), DARK)
		deco("Fridge Handle", V(0.25, 1.6, 0.3), b * CFrame.new(1.2, 5.2, -1.75), STEEL, M.Metal)
		deco("Grime", V(3.45, 2, 3.25), b * CFrame.new(0, 1, 0), rgb(90, 70, 40), M.Slate, { Transparency = 0.5 })
	end }
	PROPS.drum = { h = 3.4, w = 3, d = 3, make = function(b)
		local c = pick({ RUST, rgb(40, 70, 110), rgb(150, 120, 40), RUST3 })
		vcyl("Oil Drum", 3.4, 3, (b * CFrame.new(0, 1.7, 0)).Position, c, M.CorrodedMetal)
		for _, y in { 0.9, 2.5 } do
			vcyl("Drum Ring", 0.2, 3.1, (b * CFrame.new(0, y, 0)).Position, c:Lerp(DARK, 0.4), M.Metal, DECO)
		end
	end }
	PROPS.couch = { h = 1.8, w = 7, d = 3.2, make = function(b)
		local cloth = pick(FABRIC)
		part("Couch Seat", V(7, 1.8, 3.2), b * CFrame.new(0, 0.9, 0), cloth, M.Fabric)
		part("Couch Back", V(7, 1.6, 0.9), b * CFrame.new(0, 2.6, 1.15), cloth, M.Fabric)
		for _, x in { -3.3, 3.3 } do
			part("Couch Arm", V(0.9, 1.0, 3.2), b * CFrame.new(x, 2.3, 0), cloth:Lerp(DARK, 0.15), M.Fabric)
		end
		deco("Torn Cushion", V(2.6, 0.3, 2.2), b * CFrame.new(-1.6, 1.9, -0.3) * CFrame.Angles(0, 0.2, 0.08), cloth:Lerp(WHITE, 0.2), M.Fabric)
	end }
	PROPS.car = { h = 4.6, w = 7, d = 14, make = function(b)
		local paint = pick(CAR)
		part("Car Body", V(7, 2.2, 14), b * CFrame.new(0, 1.9, 0), paint, M.CorrodedMetal)
		part("Car Cabin", V(6.4, 2.0, 7), b * CFrame.new(0, 3.6, 0.5), paint:Lerp(DARK, 0.15), M.CorrodedMetal)
		for _, z in { -3.05, 4.05 } do
			deco("Car Glass", V(5.6, 1.5, 0.1), b * CFrame.new(0, 3.6, z), rgb(40, 50, 55), M.Glass, { Transparency = 0.3, Reflectance = 0.2 })
		end
		for _, x in { -3.25, 3.25 } do
			deco("Car Side Glass", V(0.1, 1.4, 6), b * CFrame.new(x, 3.6, 0.5), rgb(40, 50, 55), M.Glass, { Transparency = 0.3 })
			for _, z in { -4.5, 4.5 } do
				cyl("Tire", 1, 2.6, b * CFrame.new(x, 1.0, z), rgb(22, 22, 22), M.Rubber)
			end
		end
		deco("Bumper", V(7.2, 0.6, 0.6), b * CFrame.new(0, 1.2, -7.2), STEEL, M.Metal)
		deco("Bumper", V(7.2, 0.6, 0.6), b * CFrame.new(0, 1.2, 7.2), STEEL, M.Metal)
		for _, x in { -2.4, 2.4 } do
			deco("Headlight", V(1.2, 0.8, 0.2), b * CFrame.new(x, 2.2, -7.05), rgb(200, 190, 150), M.Glass)
		end
	end }
	local STACKABLE = { "crate", "bed", "dresser", "cabinet", "desk", "fridge", "drum", "crate", "bed", "dresser" }
	-- pile junk from the floor up until the top is exactly at height
	local function pile(name, base, height, allowCar)
		local before = current
		local model = Instance.new("Model")
		model.Name = name
		model.Parent = before
		current = model
		local y = 0
		local first = true
		while height - y > 2.4 do
			local key
			if first and allowCar and height >= 4.6 and rng:NextNumber() < 0.6 then
				key = "car"
			else
				for _ = 1, 8 do
					key = pick(STACKABLE)
					if PROPS[key].h <= height - y + 0.2 then
						break
					end
				end
			end
			local p = PROPS[key]
			if p.h > height - y + 0.2 then
				break
			end
			local jitter = first and 0 or 0.4
			p.make(base * CFrame.new(rng:NextNumber(-jitter, jitter), y, rng:NextNumber(-jitter, jitter)) * CFrame.Angles(0, rng:NextNumber(-0.15, 0.15) + (key == "car" and 0 or (rng:NextNumber() < 0.5 and math.pi / 2 or 0)), 0))
			y += p.h
			first = false
		end
		local rest = height - y
		if rest > 0.15 then -- a pallet or plywood board makes up the last bit, and gives a wide top
			local wood = pick(WOODS)
			part("Pallet", V(5.6, rest, 5.6), base * CFrame.new(0, y + rest / 2, 0) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), wood, M.WoodPlanks)
		end
		current = before
		return model
	end

	------------------------------------------------------------ the levels
	local arrivals = {} -- [level][side] = list of x positions where a climb lands
	local function arrive(level, s, x)
		arrivals[level] = arrivals[level] or {}
		arrivals[level][s] = arrivals[level][s] or {}
		table.insert(arrivals[level][s], x)
	end

	-- steel I-beam stubs sticking out of the deck edge: the straight props you jump between
	-- a rusty standpipe with steel beam pegs sticking out left and right: jump peg to peg
	local function beam(f, x, y, S)
		part("Steel Beam", V(5.2, 1.2, 1.8), f * CFrame.new(x, y - 0.6, S + 3.2), rustTone(), M.CorrodedMetal)
		deco("Beam Flange", V(5.3, 0.2, 1.9), f * CFrame.new(x, y - 1.3, S + 3.2), DARK, M.Metal)
	end
	local function standpipe(f, x, y0, y1, S)
		vcyl("Standpipe", y1 - y0, 1.4, (f * CFrame.new(x, (y0 + y1) / 2, S + 3.2)).Position, RUST2, M.CorrodedMetal)
		for y = y0 + 4, y1 - 2, 7 do
			vcyl("Pipe Joint", 0.6, 1.8, (f * CFrame.new(x, y, S + 3.2)).Position, DARK, M.Metal, DECO)
		end
	end
	-- climbable: Roblox climbs TrussParts, so ladders and vines hide one inside
	local function climbable(f, x, y0, height, z)
		local t = Instance.new("TrussPart")
		t.Name = "Climb"
		t.Size = V(2, math.max(2, math.ceil(height / 2) * 2), 2)
		t.Anchored, t.Transparency, t.Style = true, 1, Enum.Style.NoSupports
		t.CFrame = O * f * CFrame.new(x, y0 + t.Size.Y / 2, z)
		t.Parent = current
		return t
	end
	local function ladder(f, x, y0, height, z, broken)
		for _, s in { -1.1, 1.1 } do
			local h = height + (s > 0 and -1.2 or 0.8)
			deco("Ladder Rail", V(0.35, h, 0.35), f * CFrame.new(x + s, y0 + h / 2, z), rgb(120, 110, 96), M.CorrodedMetal)
		end
		for y = 1, height - 0.5, 1.5 do
			if not (broken and y > height - 4 and rng:NextNumber() < 0.5) then
				deco("Rung", V(2.2, 0.25, 0.25), f * CFrame.new(x, y0 + y, z), rgb(130, 118, 100), M.CorrodedMetal)
			end
		end
		if broken then -- the snapped-off top half hangs from one bolt
			deco("Broken Rail", V(0.35, 5, 0.35), f * CFrame.new(x + 1.6, y0 + height + 2.2, z + 0.6) * CFrame.Angles(0.3, 0, -0.6), rgb(120, 110, 96), M.CorrodedMetal)
		end
		climbable(f, x, y0, height, z)
	end
	local function vines(f, x, y0, height, S)
		climbable(f, x, y0, height + 1, S + 1)
		local leaf = rgb(58, 82, 40)
		for i = -2, 2 do
			local h = height - rng:NextNumber(0, 6)
			deco("Vine", V(0.35, h, 0.35), f * CFrame.new(x + i * 0.7, y0 + height - h / 2 + 0.5, S + 0.4 + (i % 2) * 0.4) * CFrame.Angles(0, 0, rng:NextNumber(-0.05, 0.05)), leaf:Lerp(rgb(30, 40, 20), rng:NextNumber()), M.Grass)
		end
		for _ = 1, 14 do
			deco("Leaves", V(rng:NextNumber(1, 2.2), rng:NextNumber(1, 2), 0.3), f * CFrame.new(x + rng:NextNumber(-2, 2), y0 + rng:NextNumber(1, height), S + 0.7) * CFrame.Angles(0, 0, rng:NextNumber(0, 3)), leaf, M.Grass)
		end
		deco("Vine Mass", V(7, 3, 1.4), f * CFrame.new(x, y0 + height - 0.5, S + 0.4), leaf:Lerp(DARK, 0.3), M.Grass)
	end

	local zones = {}
	for k = 1, 5 do
		local y = (k - 1) * GAP
		local S = DECK[k]
		local level = Config.Levels[k]
		local color = level.Color
		current = group("Level " .. k)
		if k > 1 then
			-- the deck: rusty diamond plate on girders and I-beam columns
			part("Deck", V(S * 2, 2, S * 2), V(0, y - 1, 0), RUST2, M.DiamondPlate)
			for i = 0, 3 do
				local f = side(i)
				deco("Deck Edge", V(S * 2, 2.2, 0.4), f * CFrame.new(0, y - 1, S + 0.1), RUST, M.CorrodedMetal)
				for _ = 1, 3 do
					local w = rng:NextNumber(1.2, 3)
					deco("Rust Drip", V(w, rng:NextNumber(4, 12), 0.2), f * CFrame.new(rng:NextNumber(-S + 4, S - 4), y - 5, S + 0.15), RUST3, M.Slate, { Transparency = 0.2 })
				end
			end
			for gx = -S + 6, S - 6, 12 do
				deco("Girder", V(1.4, 2.4, S * 2), V(gx, y - 3.2, 0), DARK, M.Metal)
			end
			local below = (k - 2) * GAP
			for _, cx in { -1, 0, 1 } do
				for _, cz in { -1, 0, 1 } do
					if not (cx == 0 and cz == 0) then
						part("Column", V(2.4, GAP - 2, 2.4), V(cx * (S - 1.5), below + (GAP - 2) / 2, cz * (S - 1.5)), DARK:Lerp(RUST, 0.3), M.Metal)
					end
				end
			end
			-- hanging lamp under every deck so the levels read in the dark
			local lamp = deco("Cage Lamp", V(2.4, 1.6, 2.4), V(0, y - 5, 0), rgb(255, 200, 140), M.Neon)
			local l = Instance.new("PointLight")
			l.Color, l.Range, l.Brightness = rgb(255, 180, 120), 45, 2
			l.Parent = lamp
		end
		-- level sign hanging under the next deck (or over the roof of the top deck)
		local busy = {}
		local route = ({ { 0, 1, 3 }, { 1, 2, 0 }, { 2, 3 }, { 3, 0, 1 } })[k] or {}
		for _, i in route do
			busy[i] = true
		end
		for _, i in (k < 5 and { 0, 1, 2, 3 } or { 0, 2 }) do
			if busy[i] then
				continue
			end
			local f = side(i)
			local at = k < 5 and f * CFrame.new(0, y + GAP - 6, DECK[k + 1] + 0.6) * CFrame.Angles(0, math.pi, 0) or f * CFrame.new(0, y + 9, 0)
			marquee(V(k < 5 and 30 or 34, 5, 0.8), at, ("LEVEL %d   %s"):format(k, level.Name), { colors = { color, WHITE, color }, both = k == 5, flicker = i == 3 })
		end
		-- the two homes of this level: under the next deck, or on top of the last one
		local inner = k < 5 and DECK[k + 1] or DECK[5]
		for s = 1, 2 do
			local x = (s == 1 and -1 or 1) * inner * 0.5
			local c = s == 1 and color or color:Lerp(rgb(70, 150, 255), 0.7)
			local w, d = math.min(22, inner * 0.6), math.min(38, inner * 1.2)
			local rug = deco("Home Rug", V(w + 2, 0.12, d + 2), V(x, y + 0.06, 0), rgb(60, 20, 40), M.Fabric)
			rug.Name = "Home Rug"
			local pad = part("Zone", V(w, 0.3, d), V(x, y + 0.15, 0), c:Lerp(DARK, 0.45), M.Fabric, { CanCollide = false, CanQuery = false })
			for _, e in { { V(w + 1, 0.4, 0.5), V(0, 0, d / 2) }, { V(w + 1, 0.4, 0.5), V(0, 0, -d / 2) }, { V(0.5, 0.4, d + 1), V(w / 2, 0, 0) }, { V(0.5, 0.4, d + 1), V(-w / 2, 0, 0) } } do
				deco("Zone Edge", e[1], V(x, y + 0.25, 0) + e[2], c, M.Neon)
			end
			local name = ("%d%s"):format(k, s == 1 and "A" or "B")
			pad.Name = "Home " .. name
			pad:SetAttribute("Home", name)
			pad:SetAttribute("Level", k)
			local bill = Instance.new("BillboardGui")
			bill.Size, bill.StudsOffsetWorldSpace, bill.MaxDistance = UDim2.fromScale(16, 4), V(0, 8, 0), 110
			bill.Parent = pad
			local l = Instance.new("TextLabel")
			l.Size, l.BackgroundTransparency, l.Font, l.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.Bangers, true
			l.TextColor3, l.TextStrokeTransparency, l.TextStrokeColor3 = WHITE, 0, rgb(40, 0, 30)
			l.Parent = bill
			table.insert(zones, { name = name, level = k, pad = pad, label = l, seats = {}, color = c })
		end
	end

	------------------------------------------------------------ the climbs between levels
	local ROUTES = { -- side for the junk pile, the broken ladder, and the vines (if any)
		{ pile = 0, ladder = 1, vines = 3 },
		{ pile = 1, ladder = 2, vines = 0 },
		{ pile = 2, ladder = 3 },
		{ pile = 3, ladder = 0, vines = 1 },
	}
	local fold -- level 1's fold-out ladder spot
	local keepClear = {}
	for k, r in ROUTES do
		current = group("Climb " .. k .. " to " .. (k + 1))
		local y = (k - 1) * GAP
		local S = DECK[k + 1] -- the face we climb up to
		-- 1) junk pile chain: each pile 5 studs higher than the last
		do
			local f = side(r.pile)
			local steps = 5
			local x0 = k == 1 and -26 or -22
			for j = 1, steps do
				local h = (GAP - 3.5) * j / steps -- the last one is a short hop below the deck
				local x = x0 + (j - 1) * 7.6
				local z = S + (j == steps and 3.4 or (k == 1 and 5 or 4.2)) -- the top pile leans on the deck edge
				if k == 1 then
					table.insert(keepClear, (f * CFrame.new(x, 0, z)).Position)
				end
				pile("Junk Pile", f * CFrame.new(x, y, z) * CFrame.Angles(0, rng:NextNumber(-0.1, 0.1), 0), h, k == 1 and j <= 2)
			end
			arrive(k + 1, r.pile, x0 + (steps - 1) * 7.6)
		end
		-- 2) broken ladder up a rusty boiler tank, then beams to the top
		do
			local f = side(r.ladder)
			local x = 16
			local tankH = GAP * 0.5
			local px = x + 5 -- the standpipe with the pegs
			if k == 1 then
				table.insert(keepClear, (f * CFrame.new(x, 0, S + 8)).Position)
			end
			if k == 1 then
				-- level 1: the fold-out ladder stands here instead of a tank
				fold = { frame = f, x = x, z = S + 9, y = y, top = 12 }
				standpipe(f, px, y, y + GAP, S)
				for j, h in { 17, 21.8, 26.5 } do
					beam(f, px + (j % 2 == 1 and -2.7 or 2.7), y + h, S)
				end
			else
				part("Boiler Tank", V(6, tankH, 6), f * CFrame.new(x, y + tankH / 2, S + 3.4), RUST, M.CorrodedMetal)
				for b = 3, tankH - 1, 4 do
					deco("Tank Band", V(6.2, 0.4, 6.2), f * CFrame.new(x, y + b, S + 3.4), DARK, M.Metal)
				end
				deco("Tank Gauge", V(1.4, 1.4, 0.3), f * CFrame.new(x - 1.8, y + tankH - 3, S + 6.5), rgb(220, 210, 180), M.Glass)
				ladder(f, x, y, tankH, S + 7.1, true)
				standpipe(f, px, y, y + GAP, S)
				for j, h in { tankH + 4.5, tankH + 8, tankH + 11.5 } do
					beam(f, px + (j % 2 == 1 and 2.7 or -2.7), y + h, S)
				end
			end
			arrive(k + 1, r.ladder, px)
		end
		-- 3) vines hanging off the deck edge
		if r.vines then
			local f = side(r.vines)
			if k == 1 then
				table.insert(keepClear, (f * CFrame.new(-10, 0, S + 3)).Position)
			end
			vines(f, -10, y, GAP, S)
			arrive(k + 1, r.vines, -10)
		end
	end

	-- broken railings on every deck edge, open where a climb lands
	for k = 2, 5 do
		current = group("Level " .. k)
		local y = (k - 1) * GAP
		local S = DECK[k]
		for i = 0, 3 do
			local f = side(i)
			local open = arrivals[k] and arrivals[k][i] or {}
			for x = -S + 3, S - 3, 6 do
				local blocked = false
				for _, ax in open do
					if math.abs(x - ax) < 8 then
						blocked = true
					end
				end
				if not blocked and rng:NextNumber() < 0.75 then
					part("Rail Post", V(0.4, 3.4, 0.4), f * CFrame.new(x, y + 1.7, S - 0.4), STEEL:Lerp(RUST, 0.5), M.CorrodedMetal)
					if rng:NextNumber() < 0.85 then
						part("Rail", V(6, 0.3, 0.3), f * CFrame.new(x + 3, y + 3.3, S - 0.4) * CFrame.Angles(0, 0, rng:NextNumber() < 0.15 and 0.25 or 0), STEEL:Lerp(RUST, 0.5), M.CorrodedMetal)
					end
				end
			end
		end
	end

	-- extra junk everywhere: some piles go nowhere, so you can't tell what leads up
	current = group("Junk")
	for i = 1, 22 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(66, 125)
		local at = V(math.cos(a) * d, 0, math.sin(a) * d)
		local clear = (at - T.SPAWN).Magnitude > 18 and not (at.X < -55 and at.Z > 40) and (at - V(70, 0, 96)).Magnitude > 14
		for _, c in keepClear do
			if (at - c).Magnitude < 22 then
				clear = false
			end
		end
		if clear then
			pile("Junk", CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), rng:NextNumber(3, 14), true)
		end
	end
	for k = 2, 4 do -- clutter on the decks
		for i = 1, 4 do
			local S, y = DECK[k], (k - 1) * GAP
			local key = pick({ "couch", "desk", "drum", "crate", "fridge", "bed" })
			local a = i * math.pi / 2 + 0.6
			PROPS[key].make(CFrame.new(math.cos(a) * (S - 5), y, math.sin(a) * (S - 5)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
		end
	end
	for i = 1, 8 do -- couches and beds lying around the floor
		local a = i / 8 * math.pi * 2 + 0.3
		local key = pick({ "couch", "bed", "desk", "drum" })
		PROPS[key].make(CFrame.new(math.cos(a) * 80, 0, math.sin(a) * 80) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
	end

	------------------------------------------------------------ level 1's fold-out ladder
	do
		current = group("Climb 1 to 2")
		local f = fold.frame
		local model = Instance.new("Model")
		model.Name = "FoldLadder"
		model.Parent = current
		local before = current
		current = model
		-- built standing: its pivot is the middle of its feet; the climb side faces out (+Z of the frame)
		local base = f * CFrame.new(fold.x, fold.y, fold.z)
		local yellow = rgb(196, 160, 60)
		local function strut(a, b, size)
			local mid = (a + b) / 2
			local p = part("Ladder Leg", V(size, (b - a).Magnitude, size), base * CFrame.lookAt(mid, b) * CFrame.Angles(-math.pi / 2, 0, 0), yellow, M.Metal, DECO)
			return p
		end
		local top = fold.top
		for _, s in { -1.7, 1.7 } do
			strut(V(s, 0, 2.6), V(s, top, 0.3), 0.45) -- front rails
			strut(V(s, 0, -2.6), V(s, top, -0.3), 0.45) -- back legs
			deco("Ladder Foot", V(0.7, 0.3, 0.9), base * CFrame.new(s, 0.15, 2.6), rgb(30, 30, 30), M.Rubber)
			deco("Ladder Foot", V(0.7, 0.3, 0.9), base * CFrame.new(s, 0.15, -2.6), rgb(30, 30, 30), M.Rubber)
		end
		for j = 1, 8 do
			local h = j * top / 9
			local z = 2.6 - 2.3 * h / top
			part("Ladder Step", V(3.4, 0.25, 1.1), base * CFrame.new(0, h, z), rgb(170, 170, 160), M.DiamondPlate, DECO)
		end
		part("Ladder Cap", V(4, 0.6, 1.8), base * CFrame.new(0, top + 0.3, 0), rgb(150, 30, 30), M.SmoothPlastic)
		deco("Spreader", V(0.2, 0.2, 4.6), base * CFrame.new(-1.7, top * 0.45, 0), DARK, M.Metal)
		deco("Spreader", V(0.2, 0.2, 4.6), base * CFrame.new(1.7, top * 0.45, 0), DARK, M.Metal)
		local climb = climbable(f, fold.x, fold.y, top, fold.z + 1.2)
		climb.Name = "LadderClimb"
		climb.Parent = model
		local hinge = part("LadderBase", V(4, 0.2, 1), base * CFrame.new(0, 0.1, 0), yellow, M.Metal, { Transparency = 1, CanCollide = false, CanQuery = false })
		model.PrimaryPart = hinge
		model:SetAttribute("Standing", true)
		model:SetAttribute("StandCF", hinge.CFrame)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "SetUpPrompt"
		prompt.ActionText, prompt.ObjectText = "Set it up", "Fold-out ladder"
		prompt.MaxActivationDistance, prompt.HoldDuration, prompt.RequiresLineOfSight = 9, 0, false
		prompt.Enabled = false
		prompt.Parent = hinge
		current = before
	end

	------------------------------------------------------------ the casino corner: slot machines pick the game
	current = group("Casino")
	local CX, CZ = -96, 80
	deco("Casino Carpet", V(60, 0.1, 64), V(CX, 0.05, CZ), rgb(90, 20, 40), M.Fabric)
	for i = 1, 30 do -- burnt and torn carpet
		deco("Carpet Burn", V(0.06, rng:NextNumber(1, 4), rng:NextNumber(1, 4)), CFrame.new(CX + rng:NextNumber(-28, 28), 0.1 + i * 0.001, CZ + rng:NextNumber(-30, 30)) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi / 2), rgb(40, 14, 20), M.Fabric, { Shape = Enum.PartType.Cylinder })
	end
	marquee(V(40, 8, 1), facing(V(CX + 6, 22, CZ - 34), V(0, 0, 1)), "PICK YOUR POISON", { colors = { NEON[1], NEON[3], NEON[1] }, set = 2 })
	for j, z in { 60, 72, 84, 96, 108 } do
		local base = CFrame.lookAt(V(-64, 0, z), V(0, 0, z)) -- facing +X, toward the spawn path
		local cab = Instance.new("Model")
		cab.Name = "Slot Machine"
		cab.Parent = current
		local before = current
		current = cab
		part("Slot Base", V(6, 3, 4.6), base * CFrame.new(0, 1.5, 0), rgb(120, 16, 30), M.SmoothPlastic)
		local body = part("Slot Body", V(5.6, 7.5, 3.8), base * CFrame.new(0, 6.75, 0.3), rgb(150, 22, 40), M.SmoothPlastic)
		deco("Slot Trim", V(5.9, 0.4, 4), base * CFrame.new(0, 3.1, 0.3), rgb(230, 180, 60), M.Metal)
		deco("Slot Trim", V(5.9, 0.4, 4), base * CFrame.new(0, 10.5, 0.3), rgb(230, 180, 60), M.Metal)
		local screen = deco("Slot Screen", V(4.4, 3, 0.2), base * CFrame.new(0, 7.4, -1.62), rgb(10, 10, 14), M.Glass)
		local g = Instance.new("SurfaceGui")
		g.Face, g.LightInfluence, g.Brightness = Enum.NormalId.Front, 0, 2
		g.CanvasSize = Vector2.new(300, 200)
		g.Parent = screen
		local reels = Instance.new("TextLabel")
		reels.Size, reels.BackgroundTransparency, reels.Font, reels.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.Bangers, true
		reels.Text, reels.TextColor3 = ({ "7 7 7", "RAT RAT RAT", "$ $ $", "BAR BAR 7", "? ? ?" })[j], rgb(255, 220, 90)
		reels.Parent = g
		CollectionService:AddTag(screen, "SlotScreen")
		deco("Slot Tray", V(4, 0.6, 1.6), base * CFrame.new(0, 3.6, -1.9), rgb(230, 180, 60), M.Metal)
		cyl("Lever Arm", 3.6, 0.35, base * CFrame.new(3.1, 9, 0.3) * CFrame.Angles(0, 0, math.pi / 2 - 0.25), STEEL, M.Metal, DECO)
		deco("Lever Ball", V(1.2, 1.2, 1.2), base * CFrame.new(3.55, 10.8, 0.3), rgb(230, 30, 40), M.SmoothPlastic, { Shape = Enum.PartType.Ball })
		marquee(V(5.6, 2.2, 0.6), base * CFrame.new(0, 12, 0.3), "LUCKY RAT", { step = 1.4, colors = { NEON[3], WHITE, NEON[3] }, set = j % 3 + 1 })
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "SlotPrompt"
		prompt.ActionText, prompt.ObjectText = "Pick a game", "Rat Race Slots"
		prompt.MaxActivationDistance, prompt.HoldDuration, prompt.RequiresLineOfSight = 9, 0, false
		prompt.Parent = body
		cab:SetAttribute("Slot", j)
		current = before
	end
	-- the launch tiles: the slot machine drops you on one of these, then hold your ground
	local function modePad(key, info, x, z, color)
		local pad = part("Mode " .. key, V(9, 0.4, 9), V(x, 0.2, z), color:Lerp(DARK, 0.3), M.Neon, { CanCollide = false, CanQuery = false, Transparency = 0.2 })
		pad:SetAttribute("Home", info.Title)
		pad:SetAttribute("Level", 3)
		pad:SetAttribute("Mode", key)
		deco("Mode Rim", V(10, 0.3, 10), V(x, 0.12, z), rgb(230, 180, 60), M.Metal)
		local bill = Instance.new("BillboardGui")
		bill.Size, bill.StudsOffsetWorldSpace, bill.MaxDistance = UDim2.fromScale(8, 2), V(0, 5, 0), 60
		bill.Parent = pad
		local l = Instance.new("TextLabel")
		l.Size, l.BackgroundTransparency, l.Font, l.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.Bangers, true
		l.TextColor3, l.TextStrokeTransparency, l.TextStrokeColor3 = WHITE, 0, rgb(40, 0, 30)
		l.Text = info.Title
		l.Parent = bill
		return pad
	end
	local all = {}
	for _, key in T.MODES do
		table.insert(all, { key, Config.Modes[key] })
	end
	for _, key in T.ESCAPES do
		table.insert(all, { key, Config.Escapes[key] })
	end
	table.insert(all, { "Endless", { Title = "ENDLESS" } })
	for i, m in all do
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local pad = modePad(m[1], m[2], -114 + col * 12, 56 + row * 12, NEON[i % #NEON + 1])
		if m[1] == "Endless" then
			pad:SetAttribute("Level", 2)
			pad:SetAttribute("Pass", "Endless")
		end
	end

	------------------------------------------------------------ lucky station (the water pill replaces it in stage 3)
	current = group("Lucky")
	local base = part("Lucky Pedestal", V(9, 1.2, 9), V(70, 0.6, 96), rgb(60, 60, 64), M.DiamondPlate)
	deco("Lucky Pedestal Rim", V(10, 0.6, 10), V(70, 0.3, 96), rgb(230, 180, 60), M.Metal)
	local block = part("Lucky Block", V(6, 6, 6), V(70, 5.2, 96), rgb(255, 208, 72), M.SmoothPlastic, { CanCollide = false })
	for _, face in Enum.NormalId:GetEnumItems() do
		local sg = Instance.new("SurfaceGui")
		sg.Face, sg.CanvasSize, sg.LightInfluence = face, Vector2.new(200, 200), 0.4
		sg.Parent = block
		local q = Instance.new("TextLabel")
		q.Size, q.BackgroundTransparency, q.Font, q.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.Bangers, true
		q.Text, q.TextColor3, q.TextStrokeTransparency, q.TextStrokeColor3 = "?", WHITE, 0, rgb(150, 90, 20)
		q.Parent = sg
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LuckyPrompt"
	prompt.ActionText, prompt.ObjectText = "Open", "Lucky Block"
	prompt.MaxActivationDistance, prompt.HoldDuration, prompt.RequiresLineOfSight = 12, 0, false
	prompt.Parent = base

	------------------------------------------------------------ spawn
	current = root
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Size, spawn.CFrame, spawn.Anchored, spawn.Neutral = V(24, 0.4, 12), O * CFrame.lookAt(T.SPAWN - V(0, 3.8, 0), T.SPAWN - V(0, 3.8, 10)), true, true
	spawn.Color, spawn.Material, spawn.Duration, spawn.Transparency = rgb(60, 58, 54), M.DiamondPlate, 3, 0
	spawn.Parent = root
	current = group("Signs")
	marquee(V(44, 10, 1), facing(V(0, 4 * GAP + 26, 0), V(0, 0, 1)), "RAT RACE", { both = true, step = 3, colors = { NEON[1], NEON[3], NEON[2] }, set = 1, solid = false })
	root.Parent = workspace
	return root, zones
end

return T
