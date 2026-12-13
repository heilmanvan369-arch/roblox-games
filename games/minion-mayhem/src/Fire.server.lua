-- ================================================================== Stage 8 (Dec 12 upgrade round)
-- FIRE.
--   Lint & steel: search for dryer lint (+ a flint & steel striker). Click a striker at something
--   close: sparks. With lint in your pocket the sparks catch a wad of lint, which lights whatever
--   it's sitting on.
--   Magnifying glass: hold click on a spot and the sunbeam dot heats it up. One glass gets a small
--   fire going in ~5 seconds, on things that burn. Glasses stack: grab more (or point a friend's
--   glass at the same dot) and it gets faster. FOUR glasses on one dot light ANYTHING: metal,
--   counters, minions.
--   Fire spreads like fire: faster upward, fast through fabric, slower through wood, never through
--   walls/floors. Things char black, small things crumble to ash, breakables break. Minions and
--   people catch fire when they touch it. Stop, drop and roll (FLOP, G) puts you out.
-- (Inlined into MinionGame by patch_stage8.py; uses: popup, notify, gunFxRemote, RagdollKit,
-- BreakKit, Destruct, isAlive, minionsFolder, Debris.)
;(function()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local fireRemote = Core.makeRemote("MinionFire")

	------------------------------------------------------------------ what burns
	local MATERIAL_BURN = {
		[Enum.Material.Fabric] = 1.0,
		[Enum.Material.Cardboard] = 1.0,
		[Enum.Material.Grass] = 0.9,
		[Enum.Material.LeafyGrass] = 0.9,
		[Enum.Material.Wood] = 0.65,
		[Enum.Material.WoodPlanks] = 0.6,
		[Enum.Material.Plastic] = 0.35,
		[Enum.Material.SmoothPlastic] = 0.3,
		[Enum.Material.Rubber] = 0.4,
		[Enum.Material.Leather] = 0.7,
		[Enum.Material.Carpet] = 0.9,
	}
	local NAME_BURN = { -- names beat materials: a "SmoothPlastic" curtain is still a curtain
		{ "Curtain", 1.0 }, { "Cushion", 1.0 }, { "Mattress", 1.0 }, { "Pillow", 1.0 }, { "Blanket", 1.0 },
		{ "Rug", 0.9 }, { "Towel", 1.0 }, { "Book", 0.9 }, { "Magazine", 1.0 }, { "Paper", 1.0 },
		{ "Leaves", 0.9 }, { "Plant", 0.7 }, { "Trash", 0.9 }, { "Box", 0.8 }, { "Lint", 1.2 },
		{ "Lamp Shade", 0.9 }, { "Couch", 0.9 }, { "Sofa", 0.9 }, { "Bed", 0.7 }, { "Chair", 0.6 },
		{ "Table", 0.5 }, { "Desk", 0.5 }, { "Shelf", 0.5 }, { "Drawer", 0.5 }, { "Cabinet", 0.45 },
		{ "Nightstand", 0.5 }, { "Dresser", 0.5 }, { "Frame", 0.5 },
	}
	local NEVER = { "Wall", "Floor", "Ceiling", "Roof", "Baseplate", "Ground", "Window", "Glass", "Pad", "Spawn" }
	local FIREPROOF = {
		[Enum.Material.Metal] = true, [Enum.Material.DiamondPlate] = true, [Enum.Material.CorrodedMetal] = true,
		[Enum.Material.Concrete] = true, [Enum.Material.Brick] = true, [Enum.Material.Marble] = true,
		[Enum.Material.Granite] = true, [Enum.Material.Slate] = true, [Enum.Material.Glass] = true,
		[Enum.Material.Neon] = true, [Enum.Material.ForceField] = true, [Enum.Material.Ice] = true,
		[Enum.Material.Pebble] = true, [Enum.Material.Cobblestone] = true, [Enum.Material.Basalt] = true,
	}

	local function structural(p)
		for _, w in NEVER do
			if p.Name:find(w) then
				return true
			end
		end
		if Destruct and Destruct.isWall and Destruct.isWall(p) then
			return true
		end
		local s = p.Size
		return (s.X * s.Y * s.Z > 260) or math.max(s.X, s.Y, s.Z) > 18
	end
	local function bodyOf(p)
		local m = p:FindFirstAncestorOfClass("Model")
		while m and not m:FindFirstChildOfClass("Humanoid") do
			m = m:FindFirstAncestorOfClass("Model")
		end
		return m
	end
	-- 0 = won't burn (except to 4 glasses), 1.2 = lint
	local function burnability(p)
		if not p:IsA("BasePart") or p:GetAttribute("Charred") or p.Transparency > 0.9 or not p.Parent then
			return 0
		end
		if p:IsDescendantOf(Players) or p:FindFirstAncestorOfClass("Tool") or p.Name == "HumanoidRootPart" then
			return 0
		end
		if structural(p) then
			return 0
		end
		for _, pair in NAME_BURN do
			if p.Name:find(pair[1]) or (p.Parent and p.Parent.Name:find(pair[1])) then
				return pair[2]
			end
		end
		if FIREPROOF[p.Material] then
			return 0
		end
		return MATERIAL_BURN[p.Material] or 0.25
	end

	------------------------------------------------------------------ burning parts
	local MAX_BURNING = 45
	local burning = {} -- part -> state
	local count = 0
	local folder = Instance.new("Folder")
	folder.Name = "Fires"
	folder.Parent = workspace

	local function addFlame(p, small)
		local a = Instance.new("Attachment")
		a.Name = "FlameAt"
		a.Position = Vector3.new(0, p.Size.Y / 2, 0)
		a.Parent = p
		local f = Instance.new("Fire")
		f.Color = Color3.fromRGB(255, 120, 30)
		f.SecondaryColor = Color3.fromRGB(255, 230, 80)
		f.Size = small and 2 or 3
		f.Heat = small and 6 or 9
		f.Parent = a
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 60)
		light.Range = 10
		light.Brightness = 2
		light.Parent = a
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(60, 50, 50)
		smoke.Opacity = 0.08
		smoke.RiseVelocity = 6
		smoke.Size = 2
		smoke.Parent = a
		return a, f, light, smoke
	end

	local function charColor(c, t)
		return c:Lerp(Color3.fromRGB(28, 22, 20), t)
	end

	local function burnOut(p, s)
		burning[p] = nil
		count -= 1
		if s.at and s.at.Parent then
			s.at:Destroy()
		end
		if not p.Parent then
			return
		end
		p:SetAttribute("Burning", nil)
		p:SetAttribute("Charred", true)
		p.Color = Color3.fromRGB(30, 24, 22)
		local vol = p.Size.X * p.Size.Y * p.Size.Z
		if BreakKit and BreakKit.IsBreakable and BreakKit.IsBreakable(p) and vol > 6 then
			pcall(BreakKit.Break, p, p.Position, Vector3.new(0, 10, 0))
		elseif vol < 45 then
			-- crumbles into a puff of ash
			fireRemote:FireAllClients("Ash", p.Position, p.Size)
			p:Destroy()
		else
			p.Material = Enum.Material.Slate
		end
	end

	local function ignite(p, opts)
		opts = opts or {}
		if burning[p] or not p.Parent or not p:IsA("BasePart") then
			return false
		end
		local b = burnability(p)
		if b <= 0 and not opts.force then
			return false
		end
		if count >= MAX_BURNING then
			return false
		end
		local body = bodyOf(p)
		if body then
			Core.setOnFire(body, opts.by)
			return true
		end
		count += 1
		local vol = p.Size.X * p.Size.Y * p.Size.Z
		local at, f, light, smoke = addFlame(p, opts.small)
		burning[p] = {
			age = 0,
			burn = math.max(b, 0.3),
			fuel = math.clamp(vol ^ 0.6 * 2.6, 8, 60) * (b <= 0 and 0.4 or 1), -- seconds of burning
			fuel0 = 0,
			color = p.Color,
			at = at,
			fire = f,
			light = light,
			smoke = smoke,
			maxSize = math.clamp(math.max(p.Size.X, p.Size.Z) * 1.3, 3, 11),
		}
		burning[p].fuel0 = burning[p].fuel
		p:SetAttribute("Burning", true)
		fireRemote:FireAllClients("Whoosh", p.Position)
		return true
	end
	Core.ignite = ignite

	------------------------------------------------------------------ people and minions on fire
	local onFire = {} -- model -> { t, fire, by, rolled }
	local SCREAMS = { "HOT HOT HOT", "AAAAAAH", "I'M ON FIRE", "NOT THE HAIR", "SPICY!!", "WHO LIT ME" }
	local cooled = setmetatable({}, { __mode = "k" }) -- just put out: a few seconds to get clear
	function Core.setOnFire(model, by)
		if onFire[model] or not isAlive(model) or (cooled[model] or 0) > os.clock() then
			return
		end
		local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
		if not torso then
			return
		end
		local f = Instance.new("Fire")
		f.Name = "OnFire"
		f.Color = Color3.fromRGB(255, 120, 30)
		f.SecondaryColor = Color3.fromRGB(255, 230, 80)
		f.Size = 5
		f.Heat = 12
		f.Parent = torso
		local head = model:FindFirstChild("Head")
		local f2
		if head then
			f2 = f:Clone()
			f2.Size = 3
			f2.Parent = head
		end
		onFire[model] = { t = 0, fire = f, fire2 = f2, by = by, rolled = 0 }
		model:SetAttribute("OnFire", true)
		popup(head or torso, SCREAMS[math.random(#SCREAMS)], Color3.fromRGB(255, 160, 60))
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			notify(player, "YOU'RE ON FIRE! Stop, drop and roll! (FLOP: G)")
		end
	end
	local function putOut(model, why)
		local s = onFire[model]
		if not s then
			return
		end
		onFire[model] = nil
		cooled[model] = os.clock() + 3
		if s.fire then
			s.fire:Destroy()
		end
		if s.fire2 then
			s.fire2:Destroy()
		end
		if model.Parent then
			model:SetAttribute("OnFire", nil)
			local player = Players:GetPlayerFromCharacter(model)
			if player and why then
				notify(player, why)
			end
		end
	end

	------------------------------------------------------------------ the fire loop
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { folder }
	local TICK = 0.4
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < TICK then
			return
		end
		dt, acc = acc, 0
		for p, s in burning do
			if not p.Parent then
				burning[p] = nil
				count -= 1
				continue
			end
			s.age += dt
			s.fuel -= dt
			-- grows, then dies down as the fuel runs out
			local left = s.fuel / s.fuel0
			local grow = math.min(1, s.age / 6)
			local size = 2 + (s.maxSize - 2) * grow * math.clamp(left * 2.2, 0.15, 1)
			s.fire.Size = size
			s.fire.Heat = 6 + size * 1.2
			s.light.Range = 8 + size * 1.6
			s.light.Brightness = 1.6 + math.random() * 1.2
			s.smoke.Opacity = math.clamp(0.06 + (1 - left) * 0.25, 0.06, 0.3)
			s.smoke.Size = 1.5 + size * 0.5
			p.Color = charColor(s.color, math.clamp(1 - left, 0, 1) * 0.92)
			if s.fuel <= 0 then
				burnOut(p, s)
				continue
			end
			-- spread: a box around the flames, stretched UP (heat rises)
			local reach = 0.6 + size * 0.35
			local box = CFrame.new(p.Position + Vector3.new(0, size * 0.45, 0))
			local touched = workspace:GetPartBoundsInBox(box, p.Size + Vector3.new(reach * 2, reach * 2 + size * 0.9, reach * 2), overlap)
			for _, q in touched do
				if q == p then
					continue
				end
				local body = bodyOf(q)
				if body then
					-- people only catch if they're right in the flames (touching, or standing over it)
					if not onFire[body] and isAlive(body) and math.random() < 0.45 * grow then
						local rel = p.CFrame:PointToObjectSpace(q.Position)
						local half = p.Size / 2
						if math.abs(rel.X) < half.X + 1.1 and math.abs(rel.Z) < half.Z + 1.1 and rel.Y > -half.Y - 1 and rel.Y < half.Y + size * 0.7 then
							Core.setOnFire(body)
						end
					end
					continue
				end
				if burning[q] then
					continue
				end
				local b = burnability(q)
				if b <= 0 then
					continue
				end
				local above = q.Position.Y > p.Position.Y + 0.3
				local chance = b * s.burn * grow * (above and 0.22 or 0.07) * dt / TICK
				if math.random() < chance then
					ignite(q)
				end
			end
		end
		-- burning people and minions
		for model, s in onFire do
			local h = model.Parent and model:FindFirstChildOfClass("Humanoid")
			if not h or h.Health <= 0 then
				putOut(model)
				continue
			end
			s.t += dt
			-- stop, drop and roll
			if RagdollKit.IsRagdolled(model) and Players:GetPlayerFromCharacter(model) then
				s.rolled += dt
				if s.rolled >= 1.2 then
					putOut(model, "Stop, drop and rolled. Textbook.")
					continue
				end
			end
			local player = Players:GetPlayerFromCharacter(model)
			if player then
				local hurt = 5 * dt
				if h.Health - hurt <= 0 and (player:GetAttribute("SecondWind") or 0) > 0 then
					player:SetAttribute("SecondWind", player:GetAttribute("SecondWind") - 1)
					hurt = math.max(0, h.Health - 1)
					putOut(model, "SECOND HELPING! The fire's out. You're crispy, but in it.")
				end
				h:TakeDamage(hurt)
			elseif minionsFolder and model:IsDescendantOf(minionsFolder) then
				h:TakeDamage(9 * dt)
				if math.random() < 0.18 then
					popup(model:FindFirstChild("Head") or h, SCREAMS[math.random(#SCREAMS)], Color3.fromRGB(255, 160, 60))
				end
			else
				h.Health = math.max(1, h.Health - 6 * dt) -- people get singed, never killed
			end
			if s.t > (player and 7 or 9) then
				putOut(model, player and "The fire went out. You smell like a campfire." or nil)
			end
			-- burning bodies light what they bump into
			local root = model:FindFirstChild("HumanoidRootPart")
			if root and math.random() < 0.35 then
				for _, q in workspace:GetPartBoundsInBox(root.CFrame, Vector3.new(4, 6, 4), overlap) do
					if not q:IsDescendantOf(model) and not bodyOf(q) and math.random() < 0.25 then
						ignite(q)
					end
				end
			end
		end
	end)

	------------------------------------------------------------------ tools
	local function weld(a, b)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = a, b
		w.Parent = b
	end
	local function piece(tool, handle, name, size, cf, color, mat, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		p.CanCollide, p.CanQuery, p.Massless = false, false, true
		if shape then
			p.Shape = shape
		end
		p.CFrame = handle.CFrame * cf
		p.Parent = tool
		weld(handle, p)
		return p
	end

	local function makeGlass(lenses)
		local tool = Instance.new("Tool")
		tool.Name = "Magnifying Glass"
		tool.ToolTip = "Hold click on something to burn it"
		tool.CanBeDropped = false
		tool:SetAttribute("FireTool", "Glass")
		tool:SetAttribute("Lenses", lenses or 1)
		tool.Grip = CFrame.new(0, -0.3, 0)
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.25, 1.1, 0.25)
		h.Color = Color3.fromRGB(120, 70, 40)
		h.Material = Enum.Material.Wood
		h.Parent = tool
		piece(tool, h, "Rim", Vector3.new(0.18, 1.4, 1.4), CFrame.new(0, 1.15, 0), Color3.fromRGB(235, 190, 60), Enum.Material.Metal, Enum.PartType.Cylinder)
		local lens = piece(tool, h, "Lens", Vector3.new(0.1, 1.18, 1.18), CFrame.new(0, 1.15, 0), Color3.fromRGB(190, 235, 255), Enum.Material.Glass, Enum.PartType.Cylinder)
		lens.Transparency = 0.45
		return tool
	end
	local function makeStriker()
		local tool = Instance.new("Tool")
		tool.Name = "Flint & Steel"
		tool.ToolTip = "Click at something close to throw sparks (needs lint)"
		tool.CanBeDropped = false
		tool:SetAttribute("FireTool", "Striker")
		tool.Grip = CFrame.new(0, -0.1, 0)
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.5, 0.35, 0.18)
		h.Color = Color3.fromRGB(90, 90, 100)
		h.Material = Enum.Material.Metal
		h.Parent = tool
		piece(tool, h, "Flint", Vector3.new(0.35, 0.28, 0.3), CFrame.new(0, 0.32, 0), Color3.fromRGB(70, 60, 55), Enum.Material.Slate)
		return tool
	end
	local function owned(player, kind)
		for _, where in { player.Character, player:FindFirstChildOfClass("Backpack") } do
			for _, t in where and where:GetChildren() or {} do
				if t:IsA("Tool") and t:GetAttribute("FireTool") == kind then
					return t
				end
			end
		end
	end
	local function giveGlass(player)
		local t = owned(player, "Glass")
		if t then
			local n = math.min(4, (t:GetAttribute("Lenses") or 1) + 1)
			t:SetAttribute("Lenses", n)
			t.Name = n > 1 and ("Magnifying Glass x" .. n) or "Magnifying Glass"
			notify(player, n >= 4 and "FOUR LENSES STACKED. You can set ANYTHING on fire now. Please don't." or ("Stacked another lens: x%d. Hotter, faster."):format(n))
		else
			makeGlass(1).Parent = player:FindFirstChildOfClass("Backpack") or player
			notify(player, "A magnifying glass! Hold click on something flammable for ~5 seconds...")
		end
	end
	local function giveStriker(player)
		if owned(player, "Striker") then
			player:SetAttribute("Lint", (player:GetAttribute("Lint") or 0) + 1)
			notify(player, "Another flint & steel... you keep the lint stuffed in it. (+1 lint)")
			return
		end
		makeStriker().Parent = player:FindFirstChildOfClass("Backpack") or player
		notify(player, "Flint & steel! Click at something close. Sparks need LINT to catch.")
	end
	local LINT = { "a fluffy wad of dryer lint", "pocket lint (rich)", "a big grey dust bunny", "a lint ball the size of a hamster" }
	local function giveLint(player)
		player:SetAttribute("Lint", (player:GetAttribute("Lint") or 0) + 1)
		notify(player, ("Found %s! (+1 lint, great tinder)"):format(LINT[math.random(#LINT)]))
	end

	------------------------------------------------------------------ magnifying glasses lying around
	local function placeGlass(cf)
		local m = Instance.new("Model")
		m.Name = "Magnifying Glass"
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.25, 0.25, 1.1)
		h.Color = Color3.fromRGB(120, 70, 40)
		h.Material = Enum.Material.Wood
		h.Anchored = true
		h.CanCollide = false
		h.CFrame = cf * CFrame.new(0, 0.13, 0.8)
		h.Parent = m
		local rim = Instance.new("Part")
		rim.Name = "Rim"
		rim.Shape = Enum.PartType.Cylinder
		rim.Size = Vector3.new(0.18, 1.4, 1.4)
		rim.Color = Color3.fromRGB(235, 190, 60)
		rim.Material = Enum.Material.Metal
		rim.Anchored, rim.CanCollide = true, false
		rim.CFrame = cf * CFrame.new(0, 0.1, -0.5) * CFrame.Angles(0, 0, math.pi / 2)
		rim.Parent = m
		local lens = rim:Clone()
		lens.Name = "Lens"
		lens.Size = Vector3.new(0.12, 1.18, 1.18)
		lens.Material = Enum.Material.Glass
		lens.Color = Color3.fromRGB(190, 235, 255)
		lens.Transparency = 0.45
		lens.Parent = m
		local sparkle = Instance.new("Sparkles")
		sparkle.SparkleColor = Color3.fromRGB(255, 240, 160)
		sparkle.Parent = rim
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GrabPrompt"
		prompt.ActionText = "Grab"
		prompt.ObjectText = "Magnifying Glass"
		prompt.KeyboardKeyCode = Enum.KeyCode.Q
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 6
		prompt.RequiresLineOfSight = false
		prompt.ClickablePrompt = false
		prompt.UIOffset = Vector2.new(0, -70)
		prompt.Parent = rim
		prompt.Triggered:Connect(function(player)
			if not m.Parent then
				return
			end
			m:Destroy()
			giveGlass(player)
		end)
		local f = workspace.Store:FindFirstChild("FireProps")
		if not f then
			f = Instance.new("Folder")
			f.Name = "FireProps" -- (not "Props": the stage 7 restock wipes that folder)
			f.Parent = workspace.Store
		end
		m.Parent = f
		return m
	end

	local function stockFire(free)
		local store = workspace:FindFirstChild("Store")
		if not store then
			return
		end
		-- clear old fires
		for p, s in burning do
			if s.at and s.at.Parent then
				s.at:Destroy()
			end
		end
		table.clear(burning)
		count = 0
		-- 3..6 magnifying glasses on desks, nightstands and tables (so 4 can be gathered)
		local tops = {}
		for _, d in store:GetDescendants() do
			if d:IsA("BasePart") and d.Parent and (d.Name == "Top" or d.Name == "Counter" or d.Name == "Surface")
				and (d.Parent.Name:find("Desk") or d.Parent.Name:find("Nightstand") or d.Parent.Name:find("Table") or d.Parent.Name:find("Island")) then
				table.insert(tops, d)
			end
		end
		local want = math.min(#tops, math.random(4, 6))
		for _ = 1, want do
			local top = table.remove(tops, math.random(#tops))
			local x = (math.random() - 0.5) * math.max(top.Size.X - 1.6, 0)
			local z = (math.random() - 0.5) * math.max(top.Size.Z - 1.6, 0)
			placeGlass(top.CFrame * CFrame.new(x, top.Size.Y / 2, z) * CFrame.Angles(0, math.random() * 6, 0))
		end
		-- lint and strikers hidden in searchable spots
		local strikers = 0
		for i = #free, 1, -1 do
			local spot = free[i]
			local kitchen = spot.Parent and (spot.Parent.Name:find("Counter") or spot.Parent.Name:find("Kitchen") or spot.Parent.Name:find("Cabinet"))
			local soft = spot.Name:find("Cushion") or spot.Name:find("Pillow") or spot.Name:find("Mattress")
			local r = math.random()
			if strikers < 3 and (kitchen or spot.Name:find("Drawer")) and r < 0.3 then
				spot:SetAttribute("FireLoot", "Striker")
				strikers += 1
				table.remove(free, i)
			elseif (soft and r < 0.12) or r < 0.03 then
				spot:SetAttribute("FireLoot", "Lint")
				table.remove(free, i)
			end
		end
		if strikers == 0 and #free > 0 then -- always at least one striker in the store
			table.remove(free, math.random(#free)):SetAttribute("FireLoot", "Striker")
		end
	end

	local restock = Core.stockSupplies
	function Core.stockSupplies(free)
		stockFire(free)
		if restock then
			restock(free)
		end
	end
	local extra = Core.searchExtra
	function Core.searchExtra(player, spot)
		local loot = spot:GetAttribute("FireLoot")
		if loot then
			spot:SetAttribute("FireLoot", nil)
			-- (extra still runs first, so airbags and stashes still happen)
			local handled = extra and extra(player, spot)
			if loot == "Striker" then
				giveStriker(player)
			else
				giveLint(player)
			end
			return true
		end
		return extra and extra(player, spot)
	end

	------------------------------------------------------------------ using them
	-- glass dots: one per player, everyone sees them. Heat collects per spot from every glass on it.
	local dots = {} -- player -> { part, pos, hitPart, last, lenses }
	local heat = {} -- key -> { h, part, pos, warned }
	local function keyOf(pos)
		return ("%d,%d,%d"):format(math.floor(pos.X / 1.5), math.floor(pos.Y / 1.5), math.floor(pos.Z / 1.5))
	end
	local function dotFor(player)
		local d = dots[player]
		if d and d.part.Parent then
			return d
		end
		local p = Instance.new("Part")
		p.Name = "SunDot"
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(0.35, 0.35, 0.35)
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 250, 200)
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = folder
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(220, 220, 220)
		smoke.Opacity = 0
		smoke.RiseVelocity = 3
		smoke.Size = 0.6
		smoke.Parent = p
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 240, 180)
		light.Range = 3
		light.Brightness = 3
		light.Parent = p
		d = { part = p, smoke = smoke, last = 0 }
		dots[player] = d
		return d
	end
	local function dropDot(player)
		local d = dots[player]
		if d then
			d.part:Destroy()
			dots[player] = nil
		end
	end
	Players.PlayerRemoving:Connect(dropDot)

	fireRemote.OnServerEvent:Connect(function(player, what, pos, hitPart)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not isAlive(character) then
			return
		end
		if what == "FocusEnd" then
			dropDot(player)
			return
		end
		if typeof(pos) ~= "Vector3" or typeof(hitPart) ~= "Instance" or not hitPart:IsA("BasePart") then
			return
		end
		local tool = character:FindFirstChildOfClass("Tool")
		local kind = tool and tool:GetAttribute("FireTool")
		if what == "Focus" and kind == "Glass" then
			if (pos - root.Position).Magnitude > 16 then
				return
			end
			local d = dotFor(player)
			d.part.Position = pos
			d.pos = pos
			d.hit = hitPart
			d.last = os.clock()
			d.lenses = tool:GetAttribute("Lenses") or 1
			d.part.Size = Vector3.one * (0.5 - math.min(d.lenses, 4) * 0.06)
		elseif what == "Strike" and kind == "Striker" then
			if (pos - root.Position).Magnitude > 8 then
				return
			end
			if (tool:GetAttribute("Next") or 0) > os.clock() then
				return
			end
			tool:SetAttribute("Next", os.clock() + 0.45)
			fireRemote:FireAllClients("Sparks", pos)
			local lint = player:GetAttribute("Lint") or 0
			if lint <= 0 then
				if math.random() < 0.3 then
					notify(player, "Sparks! ...but nothing catches. You need LINT (search soft stuff and drawers).")
				end
				return
			end
			if math.random() < 0.55 then
				return -- it takes a couple of strikes
			end
			player:SetAttribute("Lint", lint - 1)
			-- the lint wad sits on the spot and catches; whatever it touches goes next
			local wad = Instance.new("Part")
			wad.Name = "Lint"
			wad.Shape = Enum.PartType.Ball
			wad.Size = Vector3.new(0.7, 0.7, 0.7)
			wad.Material = Enum.Material.Fabric
			wad.Color = Color3.fromRGB(175, 175, 185)
			wad.Anchored, wad.CanCollide = true, false
			wad.Position = pos + Vector3.new(0, 0.3, 0)
			wad.Parent = workspace:FindFirstChild("Store") or workspace
			ignite(wad, { small = true, by = player })
			local body = bodyOf(hitPart)
			if body then
				Core.setOnFire(body, player)
			else
				task.delay(1.2, function()
					if hitPart.Parent and not ignite(hitPart, { by = player }) and burnability(hitPart) <= 0 then
						notify(player, ("The lint burns, but the %s won't catch. Try something softer."):format(hitPart.Name:lower()))
					end
				end)
			end
			notify(player, "IT CAUGHT! 🔥")
		end
	end)

	-- heat: sum lenses on each spot; 1 lens ~5 s on flammable stuff; 4+ lenses lights anything
	local HEAT_NEEDED = 5
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local spots = {}
		for player, d in dots do
			if now - d.last > 0.5 or not d.pos then
				if now - d.last > 0.5 then
					dropDot(player)
				end
				continue
			end
			local k = keyOf(d.pos)
			local s = spots[k] or { lenses = 0, pos = d.pos, part = d.hit, players = {} }
			s.lenses += d.lenses
			table.insert(s.players, player)
			spots[k] = s
		end
		for k, s in spots do
			local hs = heat[k] or { h = 0 }
			heat[k] = hs
			hs.seen = now
			local part = s.part
			if not part or not part.Parent then
				continue
			end
			local body = bodyOf(part)
			local strong = s.lenses >= 4
			local b = body and 1 or burnability(part)
			if b <= 0 and not strong then
				hs.h = math.min(hs.h + dt * 0.3, HEAT_NEEDED * 0.5) -- just gets warm
				if not hs.warned and hs.h > 1.5 then
					hs.warned = true
					for _, p in s.players do
						notify(p, ("The %s just gets warm. It won't burn... unless 4 glasses gang up on it."):format(part.Name:lower()))
					end
				end
			elseif body and not strong and not Players:GetPlayerFromCharacter(body) and s.lenses < 2 then
				hs.h += dt * s.lenses * 0.7 -- a minion squirms out of focus a lot
			else
				hs.h += dt * s.lenses * (b > 0 and math.clamp(b, 0.6, 1) or 1) -- 1 lens on fabric = 5 s
			end
			local t = math.clamp(hs.h / HEAT_NEEDED, 0, 1)
			for _, p in s.players do
				local d = dots[p]
				if d then
					d.smoke.Opacity = t * 0.35
					d.part.Color = Color3.fromRGB(255, 250 - t * 130, 200 - t * 170)
				end
			end
			if hs.h >= HEAT_NEEDED then
				heat[k] = nil
				local lit
				if body then
					Core.setOnFire(body, s.players[1])
					lit = true
				else
					lit = ignite(part, { force = strong, small = s.lenses < 2, by = s.players[1] })
				end
				if lit then
					for _, p in s.players do
						notify(p, strong and "FOUR-LENS DEATH RAY. It's on fire. Everything is on fire." or ("The %s caught fire!"):format(part.Name:lower()))
					end
				end
			end
		end
		for k, hs in heat do
			if now - (hs.seen or 0) > 1.5 then
				heat[k] = nil -- spot cooled off
			end
		end
	end)

	-- testing hook (Studio only): a BindableFunction a test Script can call
	if RunService:IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "FireTest"
		bf.OnInvoke = function(what, a, b)
			if what == "ignite" then
				return ignite(a, { force = b })
			elseif what == "setOnFire" then
				return Core.setOnFire(a)
			elseif what == "glass" then
				return giveGlass(a)
			elseif what == "striker" then
				return giveStriker(a)
			elseif what == "lint" then
				return giveLint(a)
			elseif what == "count" then
				return count
			end
		end
		bf.Parent = game:GetService("ServerStorage")
	end
end)()
