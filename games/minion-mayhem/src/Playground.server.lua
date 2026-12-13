-- ================================================================== PLAYGROUND (test place only)
-- Replaces the match loop in MinionMayhem-Playground.rbxlx. Every real game system is loaded
-- exactly as in the game (guns, melee, kicks, grabs, props, fire, climbing, destruction, sounds),
-- but there are no rounds and no hunting minions. You spawn in an open yard with:
--   * a BUTTON WALL (walk up, press E): weapons, abilities, dummies, world controls
--   * a climbing course, a vault lane, a row of breakable walls (drywall / wood / brick / metal)
--   * a bonfire pile to test fire, and the full store next door to loot and wreck
-- Dummies are real minions/people with their brains removed: they stand still, or walk / run
-- a fixed lane. They never hunt, grab or hurt you.
;(function()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local CollectionService = game:GetService("CollectionService")
	local ServerStorage = game:GetService("ServerStorage")
	local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("ChaosConfig"))
	local state = Core.state

	-- what the match loop would have set up
	for _, n in { "ChaosRemote", "PerkPick", "GrappleFire" } do
		Core.makeRemote(n)
	end
	Core.scaryFace = Core.scaryFace or function() end
	Core.makeElite = Core.makeElite or function(m)
		m:SetAttribute("Elite", true)
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then
			h.MaxHealth *= 2
			h.Health = h.MaxHealth
		end
	end
	local level = Config.Levels[2] or Config.Levels[1]
	for name, value in level.Dials do
		Core.dials:SetAttribute(name, value)
	end
	Core.dials:SetAttribute("Darkness", 0)
	state:SetAttribute("ChaosLevel", 2)
	state:SetAttribute("PlayerDamage", 1)
	state:SetAttribute("Hardcore", false)
	state:SetAttribute("Rounds", 0)
	state:SetAttribute("Playground", true)

	-- dummies never attack, grab or eat anyone
	local onAttack = Core.onAttack
	Core.onAttack = function(minion, character)
		if minion:GetAttribute("Dummy") then
			return true
		end
		return onAttack and onAttack(minion, character)
	end

	Core.setStatus("Building the playground...")
	local okMap = Core.prepareMap()
	state:SetAttribute("Phase", "Playing")
	local store = workspace:FindFirstChild("Store")

	------------------------------------------------------------------ the yard
	local cf0, size0 = CFrame.new(), Vector3.new(100, 20, 100)
	if store then
		cf0, size0 = store:GetBoundingBox()
	end
	local floorY = cf0.Position.Y - size0.Y / 2
	local spawnFloor = store and store:FindFirstChild("PlayerSpawn", true)
	if spawnFloor then
		floorY = spawnFloor.Position.Y - spawnFloor.Size.Y / 2
	end
	local O = Vector3.new(cf0.Position.X + size0.X / 2 + 140, floorY, cf0.Position.Z) -- yard centre, east of the store
	local yard = Instance.new("Folder")
	yard.Name = "Playground"
	yard.Parent = workspace

	local function part(name, size, pos, color, material, parent)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = typeof(pos) == "CFrame" and pos or CFrame.new(pos)
		p.Color = color or Color3.fromRGB(210, 210, 220)
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = parent or yard
		return p
	end
	local function sign(p, face, text, color, textSize)
		local g = Instance.new("SurfaceGui")
		g.Face = face or Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 40
		g.LightInfluence = 0
		g.Parent = p
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.TextColor3 = color or Color3.new(1, 1, 1)
		l.TextScaled = textSize == nil
		if textSize then
			l.TextSize = textSize
		end
		l.Font = Enum.Font.FredokaOne
		l.Text = text
		l.TextWrapped = true
		l.TextStrokeTransparency = 0.4
		l.Parent = g
		return l
	end

	local ground = part("Ground", Vector3.new(260, 2, 260), O - Vector3.new(0, 1, 0), Color3.fromRGB(116, 170, 120), Enum.Material.Grass)
	ground:SetAttribute("Unbreakable", true)
	for x = -120, 120, 40 do -- lane lines, so speeds and distances read on video
		part("Line", Vector3.new(0.3, 0.05, 260), O + Vector3.new(x, 0.03, 0), Color3.fromRGB(240, 240, 240)).CanCollide = false
	end
	local spawnPad = part("YardSpawn", Vector3.new(10, 0.2, 10), O + Vector3.new(0, 0.1, 40), Color3.fromRGB(255, 220, 120), Enum.Material.Neon)
	spawnPad.CanCollide = false
	sign(part("SpawnSign", Vector3.new(14, 3, 0.4), O + Vector3.new(0, 6, 34), Color3.fromRGB(40, 40, 60)), Enum.NormalId.Back, "MINION MAYHEM PLAYGROUND", Color3.fromRGB(255, 230, 120))

	------------------------------------------------------------------ climbing course (west side)
	local C = O + Vector3.new(-80, 0, 0)
	local grey = Color3.fromRGB(190, 186, 200)
	part("LedgeWall", Vector3.new(16, 8, 2), C + Vector3.new(0, 4, -12), grey, Enum.Material.Concrete)
	part("LedgeTop", Vector3.new(16, 1, 10), C + Vector3.new(0, 7.5, -18), grey, Enum.Material.Concrete)
	part("TallWall", Vector3.new(16, 16, 2), C + Vector3.new(20, 8, -12), grey, Enum.Material.Concrete)
	part("TallLedge", Vector3.new(16, 0.6, 1.4), C + Vector3.new(20, 8.3, -10.3), Color3.fromRGB(150, 140, 160), Enum.Material.Concrete)
	part("TallTop", Vector3.new(16, 1, 10), C + Vector3.new(20, 15.5, -18), grey, Enum.Material.Concrete)
	part("VaultLow", Vector3.new(10, 3.8, 1.4), C + Vector3.new(-20, 1.9, -6), Color3.fromRGB(205, 140, 90), Enum.Material.Wood)
	part("VaultHigh", Vector3.new(10, 4.4, 1.4), C + Vector3.new(-20, 2.2, -16), Color3.fromRGB(205, 140, 90), Enum.Material.Wood)
	part("ClimbBox", Vector3.new(10, 5.6, 7), C + Vector3.new(-38, 2.8, -10), Color3.fromRGB(110, 140, 220), Enum.Material.Concrete)
	part("ClimbBox2", Vector3.new(10, 5.6, 7), C + Vector3.new(-38, 8.4, -17), Color3.fromRGB(110, 140, 220), Enum.Material.Concrete)
	sign(part("ClimbSign", Vector3.new(30, 3, 0.4), C + Vector3.new(-10, 10, 0), Color3.fromRGB(40, 40, 60)), Enum.NormalId.Back, "CLIMB: jump at a ledge to grab it - A/D shimmy - SPACE pull up - C drop.  VAULT: run + SPACE", Color3.new(1, 1, 1))

	------------------------------------------------------------------ breakable walls (east side)
	local W = O + Vector3.new(70, 0, -10)
	local WALLS = {
		{ "Drywall", Color3.fromRGB(235, 230, 222), Enum.Material.SmoothPlastic },
		{ "Wood", Color3.fromRGB(160, 116, 80), Enum.Material.WoodPlanks },
		{ "Brick", Color3.fromRGB(170, 84, 66), Enum.Material.Brick },
		{ "Metal", Color3.fromRGB(150, 156, 164), Enum.Material.DiamondPlate },
	}
	local wallFolder
	local function buildWalls()
		if wallFolder then
			wallFolder:Destroy()
		end
		wallFolder = Instance.new("Folder")
		wallFolder.Name = "TestWalls"
		wallFolder.Parent = yard
		for i, w in WALLS do
			local p = part("Wall", Vector3.new(12, 10, 1), W + Vector3.new((i - 2.5) * 16, 5, 0), w[2], w[3], wallFolder)
			p:SetAttribute("Kind", "Wall")
			p:SetAttribute("Mat", w[1])
			CollectionService:AddTag(p, "Breakable")
			local s = part("WallSign", Vector3.new(8, 1.6, 0.3), W + Vector3.new((i - 2.5) * 16, 11.2, 0), Color3.fromRGB(40, 40, 60), nil, wallFolder)
			s:SetAttribute("Unbreakable", true)
			sign(s, Enum.NormalId.Back, w[1]:upper(), Color3.new(1, 1, 1))
		end
	end
	buildWalls()

	------------------------------------------------------------------ fire pile (south-east)
	local F = O + Vector3.new(70, 0, 40)
	local fireFolder
	local function buildFirePile()
		if fireFolder then
			fireFolder:Destroy()
		end
		fireFolder = Instance.new("Folder")
		fireFolder.Name = "FirePile"
		fireFolder.Parent = yard
		local couch = part("Couch", Vector3.new(8, 2, 3.5), F + Vector3.new(-6, 1, 0), Color3.fromRGB(150, 70, 70), Enum.Material.Fabric, fireFolder)
		part("Cushion", Vector3.new(7, 0.8, 3), F + Vector3.new(-6, 2.4, 0), Color3.fromRGB(190, 90, 90), Enum.Material.Fabric, fireFolder)
		part("Curtain", Vector3.new(5, 8, 0.3), F + Vector3.new(4, 4, -4), Color3.fromRGB(220, 200, 120), Enum.Material.Fabric, fireFolder)
		for i = 0, 5 do
			part("Crate", Vector3.new(2.5, 2.5, 2.5), F + Vector3.new(4 + (i % 3) * 2.7, 1.25 + math.floor(i / 3) * 2.5, 3), Color3.fromRGB(170, 120, 70), Enum.Material.WoodPlanks, fireFolder)
		end
		part("Rug", Vector3.new(14, 0.2, 10), F + Vector3.new(0, 0.1, 0), Color3.fromRGB(120, 60, 120), Enum.Material.Fabric, fireFolder)
		part("SteelBench", Vector3.new(5, 3, 3), F + Vector3.new(-12, 1.5, 6), Color3.fromRGB(160, 165, 175), Enum.Material.Metal, fireFolder)
		local s = part("FireSign", Vector3.new(14, 2, 0.3), F + Vector3.new(0, 9, -6), Color3.fromRGB(40, 40, 60), nil, fireFolder)
		s:SetAttribute("Unbreakable", true)
		sign(s, Enum.NormalId.Back, "FIRE PILE: fabric and wood burn - the steel table needs 4 lenses", Color3.new(1, 1, 1))
		_ = couch
	end
	buildFirePile()

	------------------------------------------------------------------ dummies
	local brains = Core.brains
	local dummies = {} -- [model] = { mode, a, b, speed, toB }
	local DUMMY_SPOT = O + Vector3.new(0, 0, -30)
	local lane = 0
	local function nextSpot()
		lane = (lane % 9) + 1
		return DUMMY_SPOT + Vector3.new((lane - 5) * 7, 0, 0)
	end
	local function track(model, mode, speed)
		local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
		if not root then
			return
		end
		model:SetAttribute("Dummy", true)
		local at = root.Position
		dummies[model] = { mode = mode, a = at + Vector3.new(0, 0, -18), b = at + Vector3.new(0, 0, 18), speed = speed, toB = true, home = at }
	end
	local function spawnMinionDummy(mode, speed, elite)
		local spot = nextSpot()
		local m = Core.spawnMinion({ position = spot + Vector3.new(0, 4, 0), elite = elite })
		if not m then
			return
		end
		brains[m] = nil -- no brain: it never thinks, hunts or plans
		track(m, mode, speed)
		return m
	end
	local function spawnPersonDummy(mode, speed)
		local folder = Core.humans or workspace:FindFirstChild("Humans")
		local before = {}
		if folder then
			for _, h in folder:GetChildren() do
				before[h] = true
			end
		end
		if Core.spawnHumans then
			Core.spawnHumans(1)
		end
		task.wait(0.3)
		folder = Core.humans or workspace:FindFirstChild("Humans")
		for _, h in folder and folder:GetChildren() or {} do
			if not before[h] then
				h:PivotTo(CFrame.new(nextSpot() + Vector3.new(0, 3.2, 0)))
				h:SetAttribute("Dummy", true)
				task.wait(0.1)
				track(h, mode, speed)
				return h
			end
		end
	end
	-- dummies only ever do one thing: stand, or walk/run their lane back and forth
	task.spawn(function()
		while true do
			for m, d in dummies do
				local h = m.Parent and m:FindFirstChildOfClass("Humanoid")
				local root = m.Parent and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
				if not h or h.Health <= 0 or not root then
					dummies[m] = nil
					continue
				end
				if Core.isHuman and Core.isHuman(m) then
					m:SetAttribute("Panic", nil)
				end
				if d.mode == "Stand" then
					h.WalkSpeed = 0
					if (root.Position - d.home).Magnitude > 3 and not m:GetAttribute("Ragdolled") and h.MoveDirection.Magnitude < 0.1 then
						d.home = root.Position -- knocked somewhere new: stand there now
					end
					h:MoveTo(root.Position)
				else
					h.WalkSpeed = d.speed
					local goal = d.toB and d.b or d.a
					if (Vector3.new(root.Position.X - goal.X, 0, root.Position.Z - goal.Z)).Magnitude < 3 then
						d.toB = not d.toB
						goal = d.toB and d.b or d.a
					end
					h:MoveTo(goal)
				end
			end
			task.wait(0.15)
		end
	end)
	local function clearDummies()
		for m in dummies do
			if m.Parent then
				m:Destroy()
			end
		end
		table.clear(dummies)
		for _, m in Core.minions:GetChildren() do
			m:Destroy()
		end
	end

	------------------------------------------------------------------ player helpers
	local god = {} -- [player] = true
	local function char(p)
		return p.Character
	end
	local function toYard(p)
		local c = char(p)
		if c then
			c:PivotTo(CFrame.new(spawnPad.Position + Vector3.new(math.random(-3, 3), 3.5, math.random(-3, 3))) * CFrame.Angles(0, math.pi, 0))
		end
	end
	local function toStore(p)
		local c = char(p)
		local s = store and store:FindFirstChild("PlayerSpawn", true)
		if c and s then
			c:PivotTo(s.CFrame + Vector3.new(0, 3.5, 0))
		end
	end
	local function giveTool(p, tool)
		if tool then
			tool.Parent = p:FindFirstChildOfClass("Backpack")
		end
	end
	local FT = ServerStorage:FindFirstChild("FireTest")

	------------------------------------------------------------------ the button wall
	local B = O + Vector3.new(0, 0, -58) -- wall runs along x, faces +z (towards the yard)
	local wall = part("ButtonWall", Vector3.new(196, 12.4, 2), B + Vector3.new(0, 6.2, 0), Color3.fromRGB(46, 44, 70), Enum.Material.SmoothPlastic)
	wall:SetAttribute("Unbreakable", true)
	local SECTIONS = {}
	local pressByText = {} -- Studio test hook: ServerStorage.PlaygroundPress:Invoke(buttonText, player)
	local press = Instance.new("BindableFunction")
	press.Name = "PlaygroundPress"
	press.OnInvoke = function(text, player)
		local fn = pressByText[text]
		if not fn then
			return "no button " .. tostring(text)
		end
		local ok, err = pcall(fn, player)
		return ok and "ok" or tostring(err)
	end
	press.Parent = ServerStorage
	local function section(title, color, x0)
		local s = part("SectionSign", Vector3.new(44, 2.4, 0.3), B + Vector3.new(x0 + 21, 10.9, 1.2), color, Enum.Material.Neon)
		sign(s, Enum.NormalId.Back, title, Color3.fromRGB(30, 30, 40))
		SECTIONS[title] = { x = x0, n = 0, color = color }
		return title
	end
	local function button(sectionName, text, fn)
		local s = SECTIONS[sectionName]
		local i = s.n
		s.n += 1
		local col, row = i % 5, i // 5
		local pos = B + Vector3.new(s.x + 1 + col * 9 + 4, 8.2 - row * 3.05, 1.4) -- low enough to read from where E works
		local b = part("Button", Vector3.new(8.2, 2.8, 0.6), pos, s.color:Lerp(Color3.new(1, 1, 1), 0.35), Enum.Material.SmoothPlastic)
		b:SetAttribute("Unbreakable", true)
		sign(b, Enum.NormalId.Back, text, Color3.fromRGB(25, 25, 35))
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(0, 0, 0.6)
		a.Parent = b
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "PlaygroundButton"
		pr.ActionText = text
		pr.ObjectText = sectionName
		pr.KeyboardKeyCode = Enum.KeyCode.E
		pr.HoldDuration = 0
		pr.MaxActivationDistance = 9
		pr.RequiresLineOfSight = false
		pr.Style = Enum.ProximityPromptStyle.Default
		pr.Parent = a
		pressByText[text] = fn
		pr.Triggered:Connect(function(player)
			local ok, err = pcall(fn, player)
			if not ok then
				warn("[Playground] " .. text .. ": " .. tostring(err))
				Core.notify(player, "That button hiccuped: " .. tostring(err):sub(1, 80))
			end
		end)
		return b
	end

	local WEAP = section("WEAPONS", Color3.fromRGB(255, 200, 90), -96)
	local ABIL = section("ABILITIES", Color3.fromRGB(140, 220, 255), -48)
	local DUMM = section("DUMMIES (no AI)", Color3.fromRGB(255, 140, 170), 0)
	local WORLD = section("WORLD", Color3.fromRGB(150, 240, 150), 48)

	-- weapons
	for _, kind in { "Pistol", "SMG", "Shotgun", "AR", "Rifle", "Rocket" } do
		local w = Config.Weapons[kind]
		button(WEAP, w and w.Name or kind, function(p)
			Core.giveGun(p, kind)
			Core.addReserve(p, 300)
			Core.notify(p, (w and w.Name or kind) .. " + 300 spare rounds")
		end)
	end
	button(WEAP, "Baseball Bat", function(p)
		giveTool(p, Core.makeBat())
	end)
	button(WEAP, "Flint & Steel + 5 lint", function(p)
		if FT then
			FT:Invoke("striker", p)
			for _ = 1, 5 do
				FT:Invoke("lint", p)
			end
		end
	end)
	button(WEAP, "Magnifying Glass +1 lens", function(p)
		if FT then
			FT:Invoke("glass", p)
		end
	end)
	button(WEAP, "First-aid supplies x3", function(p)
		for _, k in { "Cloth", "Stick", "Tape", "Nails" } do
			p:SetAttribute(k, (p:GetAttribute(k) or 0) + 3)
		end
		Core.notify(p, "+3 cloth, sticks, tape and nails")
	end)
	button(WEAP, "Clear my weapons", function(p)
		for _, holder in { p:FindFirstChildOfClass("Backpack"), char(p) } do
			for _, t in holder and holder:GetChildren() or {} do
				if t:IsA("Tool") then
					t:Destroy()
				end
			end
		end
	end)

	-- abilities (perks stack like in a match)
	local perkKeys = {}
	for key in Config.Perks or {} do
		table.insert(perkKeys, key)
	end
	table.sort(perkKeys)
	for _, key in perkKeys do
		local perk = Config.Perks[key]
		button(ABIL, perk.Title, function(p)
			local v = (p:GetAttribute(perk.Attr) or 0) + perk.Add
			if perk.Max then
				v = math.min(v, perk.Max)
			end
			p:SetAttribute(perk.Attr, v)
			Core.notify(p, ("%s: %s (now %s)"):format(perk.Title, perk.Text, tostring(v)))
		end)
	end
	button(ABIL, "God mode ON/OFF", function(p)
		god[p] = not god[p]
		Core.notify(p, god[p] and "God mode ON: nothing can kill you" or "God mode OFF")
	end)
	button(ABIL, "Full heal", function(p)
		local h = char(p) and char(p):FindFirstChildOfClass("Humanoid")
		if h then
			h.Health = h.MaxHealth
		end
		char(p):SetAttribute("Shattered", nil)
	end)
	button(ABIL, "Set me on fire", function(p)
		if Core.setOnFire and char(p) then
			Core.setOnFire(char(p))
		end
	end)
	button(ABIL, "Reset all perks", function(p)
		for _, key in perkKeys do
			p:SetAttribute(Config.Perks[key].Attr, nil)
		end
	end)

	-- dummies
	button(DUMM, "Minion: standing", function()
		spawnMinionDummy("Stand", 0)
	end)
	button(DUMM, "Minion: walking", function()
		spawnMinionDummy("Walk", 9)
	end)
	button(DUMM, "Minion: running", function()
		spawnMinionDummy("Run", 22)
	end)
	button(DUMM, "Big minion: standing", function()
		spawnMinionDummy("Stand", 0, true)
	end)
	button(DUMM, "5 minions: standing", function()
		for _ = 1, 5 do
			spawnMinionDummy("Stand", 0)
		end
	end)
	button(DUMM, "Person: standing", function()
		spawnPersonDummy("Stand", 0)
	end)
	button(DUMM, "Person: walking", function()
		spawnPersonDummy("Walk", 8)
	end)
	button(DUMM, "Person: running", function()
		spawnPersonDummy("Run", 18)
	end)
	button(DUMM, "Clear all dummies", function()
		clearDummies()
	end)

	-- world
	button(WORLD, "Go to the STORE (loot it)", toStore)
	button(WORLD, "Back to the yard", toYard)
	button(WORLD, "Restock store loot", function(p)
		Core.restock()
		Core.notify(p, "Store hiding spots refilled")
	end)
	button(WORLD, "Rebuild the store", function(p)
		Core.notify(p, "Rebuilding the store...")
		Core.prepareMap()
		store = workspace:FindFirstChild("Store")
	end)
	button(WORLD, "Rebuild test walls", buildWalls)
	button(WORLD, "Rebuild fire pile", buildFirePile)
	button(WORLD, "Moon gravity ON/OFF", function(p)
		local moon = workspace.Gravity < 150
		workspace.Gravity = moon and 196.2 or 55
		Core.notify(p, moon and "Normal gravity" or "MOON gravity")
	end)
	button(WORLD, "Clear debris and fires", function()
		for _, n in { "Debris", "Fires", "Splats" } do
			local f = workspace:FindFirstChild(n)
			if f then
				f:ClearAllChildren()
			end
		end
	end)

	------------------------------------------------------------------ players land in the yard
	local function onCharacter(p, c)
		task.wait(0.4)
		if c.Parent then
			toYard(p)
		end
	end
	local function hook(p)
		god[p] = true
		p:SetAttribute("TestQte", "pass")
		p.CharacterAdded:Connect(function(c)
			onCharacter(p, c)
		end)
		if p.Character then
			task.spawn(onCharacter, p, p.Character)
		end
	end
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(p)
		god[p] = nil
	end)
	-- god mode: no minion hits land, and nothing takes the last point of health
	RunService.Heartbeat:Connect(function()
		for p, on in god do
			local c = on and p.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 then
				c:SetAttribute("SafeUntil", os.clock() + 1)
				if h.Health < 15 then
					h.Health = h.MaxHealth
				end
			end
		end
	end)

	Core.setStatus(okMap and "PLAYGROUND: walk to the button wall and press E. The store is next door." or "PLAYGROUND (the store failed to build)")
	while true do
		task.wait(30)
		Core.setStatus("PLAYGROUND: walk to the button wall and press E. The store is next door.")
	end
end)()
