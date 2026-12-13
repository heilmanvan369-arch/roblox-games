--[[ ChaosEscapes (ModuleScript): the 5 ways out. Each one runs until the seats are full,
     nobody is left, or time runs out. ]]
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local Map = require(script.Parent:WaitForChild("ChaosMap"))
local E = {}
local rgb = Color3.fromRGB
local part = Map.part
local GOLD = rgb(255, 215, 90)
local UP = CFrame.Angles(0, 0, math.pi / 2)

-- built-in spots, used when the map has no Escape Points markers
E.SPOTS = {
	DNA = { Vector3.new(-90, 0.3, -90), Vector3.new(90, 0.3, 90), Vector3.new(90, 0.3, -90), Vector3.new(-90, 0.3, 90) },
	SwitchBeam = Vector3.new(0, 45, 0),
	LastStand = { Vector3.new(84, 1, 58), Vector3.new(-84, 1, -58), Vector3.new(-84, 1, 58), Vector3.new(84, 1, -58) },
	Rocket = { Vector3.new(-84, 2, 30), Vector3.new(84, 2, 24), Vector3.new(-21, 2, -70), Vector3.new(21, 2, 72), Vector3.new(56, 2, 0), Vector3.new(0, 2, -58), Vector3.new(-56, 2, 58) },
	Grapple = { Vector3.new(40, 2, 0), Vector3.new(-40, 2, 0) },
}
E.LADDERS = { CFrame.new(-34, 22, -53.8), CFrame.new(34, 22, 53.8), CFrame.new(-67.4, 22, 18), CFrame.new(67.4, 22, -18) }

local function prompt(parent, action, object, hold, fn)
	local p = Instance.new("ProximityPrompt")
	p.ActionText, p.ObjectText, p.HoldDuration = action, object, hold or 0
	p.MaxActivationDistance = 11
	p.RequiresLineOfSight = false
	p.Parent = parent
	p.Triggered:Connect(function(player)
		fn(player, p)
	end)
	return p
end

local function tag(parent, text, color)
	local b = Instance.new("BillboardGui")
	b.Name = "Tag"
	b.Size = UDim2.fromOffset(200, 36)
	b.StudsOffset = Vector3.new(0, 4, 0)
	b.AlwaysOnTop = true
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color or GOLD
	l.TextStrokeTransparency = 0.2
	l.Text = text
	l.Parent = b
	b.Parent = parent
	return l
end

local function disc(parent, name, pos, width, color)
	return part(parent, name, Vector3.new(0.3, width, width), CFrame.new(pos) * UP, color, Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CanCollide = false, Transparency = 0.35 })
end

-- players who step into the beam take the seats, first come first served
local function beamExit(ctx, position)
	local beam = Map.beam(ctx.folder, position, rgb(255, 230, 120), 5)
	tag(beam, "ESCAPE!")
	while not ctx.over() and not ctx.full() do
		for _, info in ctx.alive() do
			local d = info.root.Position - position
			if Vector3.new(d.X, 0, d.Z).Magnitude < 5 and math.abs(d.Y) < 12 then
				ctx.escape(info.player)
			end
		end
		ctx.status("Reach the golden beam!")
		task.wait(0.2)
	end
end

------------------------------------------------------------------ 1. DNA
function E.DNA(ctx)
	local Core = ctx.Core
	local spots = Map.points("DNA Pedestals", E.SPOTS.DNA)
	local base = spots[math.random(#spots)]
	local spot = base + Vector3.new(0, 3.7, 0)
	disc(ctx.folder, "Pedestal", base, 12, GOLD)
	local perfect = Core.buildMinion(spot)
	perfect.Name = "Perfect Minion"
	for _, p in perfect:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			if p.Color == rgb(130, 60, 210) then
				p.Color = GOLD
				p.Reflectance = 0.2
			end
		end
	end
	perfect:ScaleTo(1.3)
	perfect.Parent = ctx.folder
	local root = perfect.HumanoidRootPart
	tag(root, "PERFECT MINION")
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = GOLD, 30, 2
	light.Parent = root
	local dropped, hits, started = 0, 0, os.clock()
	local function drop(position)
		dropped += 1
		local s = part(ctx.folder, "DNA Syringe", Vector3.new(2.2, 0.7, 0.7), CFrame.new(position + Vector3.new(0, 1, 0)), rgb(120, 255, 190), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CanCollide = false })
		part(s, "Needle", Vector3.new(1.4, 0.15, 0.15), s.CFrame * CFrame.new(1.7, 0, 0), Color3.new(1, 1, 1), Enum.Material.Metal, { CanCollide = false })
		tag(s, "SYRINGE", rgb(120, 255, 190))
		prompt(s, "Grab", "DNA Syringe", 0.2, function(player)
			if s.Parent and not player:GetAttribute("Syringe") and Core.isAlive(player.Character) then
				player:SetAttribute("Syringe", true)
				Core.notify(player, "Got it! Reach the GOLDEN minion!")
				s:Destroy()
			end
		end)
	end
	Core.onHeavyHit = function(_, _, position)
		hits += 1
		if dropped < ctx.slots and (math.random() < 0.35 or hits % 5 == 0) then
			drop(position)
		end
	end
	prompt(root, "Inject", "Perfect Minion", 0.6, function(player)
		if player:GetAttribute("Syringe") and Core.isAlive(player.Character) then
			player:SetAttribute("Syringe", nil)
			ctx.escape(player)
		else
			Core.notify(player, "You need a syringe. Land a heavy hit!")
		end
	end)
	while not ctx.over() and not ctx.full() do
		local held, loose = 0, 0
		for _, info in ctx.alive() do
			if info.player:GetAttribute("Syringe") then
				held += 1
			end
		end
		for _, c in ctx.folder:GetChildren() do
			if c.Name == "DNA Syringe" then
				loose += 1
			end
		end
		-- a carrier died: their syringe can drop again
		dropped = ctx.used() + held + loose
		if os.clock() - started > 60 and held + loose == 0 then
			drop(Vector3.new(0, 2, 4)) -- mercy drop in the middle
		end
		ctx.status(held > 0 and "Take the syringe to the GOLDEN minion" or "Heavy hit a minion to drop a syringe")
		task.wait(0.5)
	end
	Core.onHeavyHit = nil
	for _, p in Players:GetPlayers() do
		p:SetAttribute("Syringe", nil)
	end
end

------------------------------------------------------------------ 2. Chopper
local function buildChopper(folder, cf, color)
	local m = Instance.new("Model")
	m.Name = "Gyro-Chopper"
	local function bit(name, size, offset, c, mat, props)
		props = props or {}
		props.CanCollide = false
		return part(m, name, size, cf * offset, c, mat, props)
	end
	local function round(p)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	local body = round(bit("Body", Vector3.new(7, 6.4, 11), CFrame.new(0, 4, 0), color))
	for _, x in { -1.1, 1.1 } do -- a happy face on the nose
		round(bit("Eye", Vector3.new(1.4, 1.8, 0.6), CFrame.new(x, 4.6, -6.9), Color3.new(1, 1, 1)))
		round(bit("Pupil", Vector3.new(0.7, 1, 0.3), CFrame.new(x, 4.6, -7.2), rgb(60, 40, 80)))
		round(bit("Cheek", Vector3.new(0.9, 0.6, 0.4), CFrame.new(x * 1.5, 3.4, -6.5), rgb(255, 150, 180)))
	end
	bit("Nose", Vector3.new(4.8, 4.8, 4.8), CFrame.new(0, 4, -4.6), rgb(190, 235, 255), Enum.Material.Glass, { Shape = Enum.PartType.Ball, Transparency = 0.35 })
	round(bit("Tail", Vector3.new(2.2, 2.2, 11), CFrame.new(0, 5, 8.5), color))
	bit("Tail Fin", Vector3.new(0.5, 4, 2), CFrame.new(0, 6.5, 12), Color3.new(1, 1, 1))
	round(bit("Stripe", Vector3.new(7.2, 1, 11.2), CFrame.new(0, 4.2, 0), Color3.new(1, 1, 1)))
	bit("Mast", Vector3.new(0.6, 2, 0.6), CFrame.new(0, 7.4, 0), rgb(80, 70, 90))
	bit("Rotor", Vector3.new(13, 0.2, 1), CFrame.new(0, 8.4, 0), Color3.new(1, 1, 1))
	bit("Rotor", Vector3.new(1, 0.2, 13), CFrame.new(0, 8.4, 0), rgb(255, 180, 210))
	for _, x in { -2.6, 2.6 } do
		bit("Skid", Vector3.new(0.5, 0.5, 10), CFrame.new(x, 0.6, 0), rgb(80, 70, 90))
		bit("Leg", Vector3.new(0.4, 2, 0.4), CFrame.new(x, 1.5, 0), rgb(80, 70, 90))
	end
	m.PrimaryPart = body
	m.Parent = folder
	return m, body
end

function E.Chopper(ctx)
	local Core = ctx.Core
	local count = ctx.players > 9 and 2 or 1
	local running = 0
	for n = 1, count do
		running += 1
		task.spawn(function()
			local z = n == 1 and 58.5 or -58.5
			local from, to = Vector3.new(-70, 0, z), Vector3.new(66, 0, z)
			local facing = CFrame.Angles(0, -math.pi / 2, 0)
			local lane = Map.group("Chopper " .. n)
			local template = lane and lane:FindFirstChild("Gyro-Chopper")
			local pad = lane and lane:FindFirstChild("Landing Pad")
			local model, body
			if template and template.PrimaryPart and pad then
				-- the chopper and pad placed in Studio set the route
				from = template.PrimaryPart.Position - Vector3.new(0, 4, 0)
				to = Vector3.new(pad.Position.X, from.Y, pad.Position.Z)
				facing = CFrame.lookAt(Vector3.zero, Vector3.new(to.X - from.X, 0, to.Z - from.Z))
				model = Map.reveal(template, ctx.folder)
				body = model.PrimaryPart
				model:PivotTo(CFrame.new(from + Vector3.new(0, 4, 0)) * facing)
				Map.reveal(pad, ctx.folder)
			else
				model, body = buildChopper(ctx.folder, CFrame.new(from) * facing, n == 1 and rgb(255, 120, 180) or rgb(110, 190, 255))
				disc(ctx.folder, "Landing Pad", to + Vector3.new(0, 0.2, 0), 16, GOLD)
			end
			local label = tag(body, "PUSH ME")
			local length = (to - from).Magnitude
			local at, health, broken, seats = 0, 100, false, 0
			local fix
			fix = prompt(body, "Repair", "Gyro-Chopper", 2.5, function()
				if broken then
					broken, health = false, 70
					fix.Enabled = false
				end
			end)
			fix.Enabled = false
			local last = os.clock()
			while not ctx.over() and not ctx.full() and at < length do
				local now = os.clock()
				local dt = now - last
				last = now
				local here = body.Position
				for _, minion in Core.minions:GetChildren() do
					local r = minion:FindFirstChild("HumanoidRootPart")
					if r and Core.isAlive(minion) and (r.Position - here).Magnitude < 11 then
						health -= 5 * dt
					end
				end
				if health <= 0 and not broken then
					broken = true
					fix.Enabled = true
					Core.notifyAll("The chopper broke! REPAIR it!")
				end
				local pushers = 0
				for _, info in ctx.alive() do
					if (info.root.Position - here).Magnitude <= 12 then
						pushers += 1
					end
				end
				if pushers > 0 and not broken then
					at = math.min(length, at + dt * (3 + math.min(pushers, 5) * 1.5))
					model:PivotTo(CFrame.new(from:Lerp(to, at / length) + Vector3.new(0, 4, 0)) * facing)
				end
				label.Text = broken and "BROKEN! REPAIR" or ("%d%%   HP %d"):format(at / length * 100, math.max(0, health))
				ctx.status(broken and "Repair the chopper!" or "Stay close to push the chopper to the pad")
				task.wait(0.1)
			end
			if at >= length and not ctx.over() then
				fix.Enabled = false
				label.Text = "GET IN!"
				Core.notifyAll("CHOPPER READY! 3 seats!")
				local boarding = os.clock() + 25
				ctx.extend(26)
				prompt(body, "Grab a seat", "Gyro-Chopper", 0.4, function(player)
					if seats < 3 and ctx.escape(player) then
						seats += 1
					end
				end)
				while os.clock() < boarding and seats < 3 and not ctx.full() and not ctx.over() do
					label.Text = ("SEATS LEFT: %d"):format(math.min(3 - seats, ctx.slots - ctx.used()))
					ctx.status("Grab a seat before it leaves!")
					task.wait(0.2)
				end
				for i = 1, 40 do
					if not model.Parent then
						break
					end
					model:PivotTo(model:GetPivot() * CFrame.new(0, i * 0.06, 0))
					task.wait(0.03)
				end
			end
			running -= 1
		end)
	end
	while running > 0 do
		task.wait(0.3)
	end
end

------------------------------------------------------------------ 3. Switches
function E.Switches(ctx)
	local Core = ctx.Core
	-- fire-escape ladders up all four sides of the store
	local placed = Map.marks("Roof Ladders")
	if placed then
		for _, m in placed do
			local ladder = Map.reveal(m, ctx.folder)
			tag(ladder, "LADDER", ladder.Color)
		end
	else
		for i, cf in E.LADDERS do
			local ladder = Instance.new("TrussPart")
			ladder.Name = "Roof Ladder"
			ladder.Size = Vector3.new(2, 46, 2)
			ladder.CFrame = cf
			ladder.Anchored = true
			ladder.Color = Map.NEON[i]
			ladder.Parent = ctx.folder
			tag(ladder, "LADDER", Map.NEON[i])
		end
	end
	local total, done = ctx.slots + 1, 0
	for i = 1, total do
		local a = i / total * math.pi * 2
		local pos = Vector3.new(math.cos(a) * 52, 43, math.sin(a) * 38)
		part(ctx.folder, "Switch Base", Vector3.new(3, 4, 3), CFrame.new(pos + Vector3.new(0, 2, 0)), rgb(60, 45, 80))
		local knob = part(ctx.folder, "Switch", Vector3.one * 2, CFrame.new(pos + Vector3.new(0, 4.6, 0)), rgb(255, 80, 100), Enum.Material.Neon, { Shape = Enum.PartType.Ball })
		local label = tag(knob, "SWITCH", rgb(255, 120, 140))
		prompt(knob, "Flip", "Roof Switch", 2, function(_, p)
			p.Enabled = false
			done += 1
			knob.Color = rgb(110, 255, 150)
			label.Text = "ON"
			Core.notifyAll(("Switch %d of %d!"):format(done, total))
		end)
	end
	while done < total and not ctx.over() do
		ctx.status(("Roof switches: %d of %d"):format(done, total))
		task.wait(0.3)
	end
	if not ctx.over() then
		Core.notifyAll("THE BEAM IS OPEN! Middle of the roof!")
		beamExit(ctx, Map.points("Switch Beam", { E.SPOTS.SwitchBeam })[1])
	end
end

------------------------------------------------------------------ 4. Last stand
function E.LastStand(ctx)
	local Core = ctx.Core
	local ends = os.clock() + Config.LastStandTime * ctx.scale
	local elite = math.max(ctx.level.Elite, 0.1)
	while os.clock() < ends and not ctx.over() do
		if Core.aliveMinions() < Core.D("MaxMinions") then
			Core.spawnMinion({ horde = true, elite = math.random() < elite })
		end
		ctx.status(("LAST STAND  -  %s"):format(Core.clock(ends - os.clock())), true)
		task.wait(0.8)
	end
	if not ctx.over() then
		ctx.extend(60)
		Core.notifyAll("YOU HELD! Get to the beam!")
		local spots = Map.points("Last Stand Beams", E.SPOTS.LastStand)
		beamExit(ctx, spots[math.random(#spots)])
	end
end

------------------------------------------------------------------ 5. Skylight
local function makeGrapple()
	local tool = Instance.new("Tool")
	tool.Name = "Grapple"
	tool.ToolTip = "Aim and click to zip (3 uses)"
	tool.CanBeDropped = false
	tool:SetAttribute("Grapple", true)
	tool:SetAttribute("Uses", 3)
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Size = Vector3.new(0.6, 0.8, 1.6)
	h.Color = rgb(255, 220, 90)
	h.Material = Enum.Material.SmoothPlastic
	h.Parent = tool
	return tool
end

function E.Skylight(ctx)
	local Core = ctx.Core
	local glass
	for _, p in workspace.Store:GetDescendants() do
		if p.Name == "Skylight" and math.abs(p.Position.X + 8) < 1 then
			glass = p
		end
	end
	local HOLE = Vector3.new(-8, 42.5, 0)
	tag(glass, "BREAK THIS GLASS", rgb(150, 230, 255))
	local open, parts = false, 0
	local function smash()
		if open then
			return
		end
		open = true
		Core.fx:FireAllClients("Boom", HOLE, 20)
		Core.notifyAll("THE SKYLIGHT IS BROKEN! CLIMB!")
		glass.Transparency, glass.CanCollide, glass.CanQuery = 1, false, false
		glass.Tag:Destroy()
		for _ = 1, 24 do
			local shard = part(workspace.Debris, "Shard", Vector3.new(1 + math.random() * 2, 0.2, 1 + math.random() * 2), CFrame.new(HOLE + Vector3.new(math.random(-6, 6), 0, math.random(-14, 14))), rgb(190, 235, 255), Enum.Material.Glass, { Anchored = false, Transparency = 0.4, CanCollide = false })
			Debris:AddItem(shard, 3)
		end
	end
	ctx.cleanup(function()
		if glass.Parent then
			glass.Transparency, glass.CanCollide, glass.CanQuery = 0.6, true, true
			local t = glass:FindFirstChild("Tag")
			if t then
				t:Destroy()
			end
		end
	end)
	Core.onExplosion = function(position, radius)
		if (position - Vector3.new(-8, 42.5, math.clamp(position.Z, -50, 50))).Magnitude < radius then
			smash()
		end
	end
	local spots = table.clone(Map.points("Rocket Parts", E.SPOTS.Rocket))
	for i, name in { "Rocket Tube", "Rocket Trigger", "Rocket Warhead", "Bomb" } do
		local pos = table.remove(spots, math.random(#spots))
		local isBomb = name == "Bomb"
		local item = part(ctx.folder, name, isBomb and Vector3.one * 2 or Vector3.new(2.5, 1.2, 1.2), CFrame.new(pos), isBomb and rgb(60, 45, 80) or Map.NEON[i], isBomb and Enum.Material.SmoothPlastic or Enum.Material.Neon, { CanCollide = false, Shape = isBomb and Enum.PartType.Ball or Enum.PartType.Cylinder })
		tag(item, name:upper(), Map.NEON[i])
		prompt(item, "Take", name, 0.4, function(player)
			if not item.Parent or not Core.isAlive(player.Character) then
				return
			end
			item:Destroy()
			if isBomb then
				Core.notifyAll(player.DisplayName .. " has the BOMB!")
				local plant = disc(ctx.folder, "Bomb Spot", Map.points("Bomb Spot", { Vector3.new(-8, 0.3, 0) })[1], 6, rgb(255, 90, 120))
				tag(plant, "LAUNCH BOMB HERE", rgb(255, 120, 140))
				prompt(plant, "Launch", "Bomb", 1.5, function(p)
					plant:Destroy()
					Core.explode(p, HOLE, 16, 50)
					smash()
				end)
			else
				parts += 1
				Core.notifyAll(("Rocket part %d of 3!"):format(parts))
				if parts == 3 then
					Core.giveGun(player, "Rocket")
					Core.addReserve(player, 4)
					Core.notify(player, "ROCKET READY! Shoot the skylight!")
				end
			end
		end)
	end
	while not open and not ctx.over() do
		ctx.status(("Rocket parts %d/3, or use the bomb"):format(parts))
		task.wait(0.3)
	end
	if ctx.over() then
		return
	end
	ctx.extend(120)
	-- the climb: small candy platforms up the middle. One short ladder at the top.
	local climb = Map.group("Skylight Climb")
	if climb then
		for _, step in climb:GetChildren() do
			Map.reveal(step, ctx.folder)
		end
	else
		E.buildClimb(ctx.folder)
	end
	for _, pos in Map.points("Grapple Pickups", E.SPOTS.Grapple) do
		local g = part(ctx.folder, "Grapple Pickup", Vector3.new(1, 1.4, 2.4), CFrame.new(pos), rgb(255, 220, 90), Enum.Material.Neon, { CanCollide = false })
		tag(g, "GRAPPLE", rgb(255, 220, 90))
		prompt(g, "Take", "Grapple", 0.3, function(player)
			if g.Parent then
				g:Destroy()
				makeGrapple().Parent = player.Backpack
			end
		end)
	end
	beamExit(ctx, Map.points("Skylight Beam", { Vector3.new(8, 45, 0) })[1])
end

function E.buildClimb(parent)
	local y, i, x, z = 4, 0, -8, 0
	while y < 39 do
		i += 1
		local a = i * 1.15
		x, z = -8 + math.cos(a) * 6.5, math.sin(a) * 6.5
		local size = math.max(2.4, 4.2 - i * 0.15)
		local plat = part(parent, "Climb Step", Vector3.new(size, 0.8, size), CFrame.new(x, y, z), Map.CANDY[i % #Map.CANDY + 1])
		part(plat, "Glow", Vector3.new(size + 0.2, 0.15, size + 0.2), CFrame.new(x, y - 0.4, z), Map.NEON[i % #Map.NEON + 1], Enum.Material.Neon, { CanCollide = false })
		y += 3.6
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Top Ladder"
	ladder.Size = Vector3.new(2, 8, 2)
	ladder.CFrame = CFrame.new(x, 41, z + 2.4)
	ladder.Anchored = true
	ladder.Color = Map.NEON[3]
	ladder.Parent = parent
end

-- Bake: every escape's spots and props as real parts in Store > Escape Points (run once in Studio).
-- Move, recolour or add markers by hand; the game reads them each match.
function E.Bake(store)
	local old = store:FindFirstChild("Escape Points")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Escape Points"
	local function group(name)
		local g = Instance.new("Folder")
		g.Name = name
		g.Parent = root
		return g
	end
	local function spot(g, n, pos, width, color, label)
		local d = disc(g, ("%02d"):format(n), pos, width, color)
		Map.mark(d, label)
	end
	local g = group("DNA Pedestals")
	for i, pos in E.SPOTS.DNA do
		spot(g, i, pos, 12, GOLD, "DNA PEDESTAL")
	end
	for n, z in { 58.5, -58.5 } do
		g = group("Chopper " .. n)
		local model = buildChopper(g, CFrame.new(-70, 0, z) * CFrame.Angles(0, -math.pi / 2, 0), n == 1 and rgb(255, 120, 180) or rgb(110, 190, 255))
		Map.mark(model, "CHOPPER " .. n .. " START")
		local pad = disc(g, "Landing Pad", Vector3.new(66, 0.2, z), 16, GOLD)
		Map.mark(pad, "CHOPPER " .. n .. " PAD")
	end
	g = group("Roof Ladders")
	for i, cf in E.LADDERS do
		local ladder = Instance.new("TrussPart")
		ladder.Name = ("%02d"):format(i)
		ladder.Size, ladder.CFrame, ladder.Anchored, ladder.Color = Vector3.new(2, 46, 2), cf, true, Map.NEON[i]
		ladder.Parent = g
		Map.mark(ladder, "ROOF LADDER")
	end
	spot(group("Switch Beam"), 1, E.SPOTS.SwitchBeam, 10, rgb(255, 230, 120), "SWITCHES EXIT BEAM")
	g = group("Last Stand Beams")
	for i, pos in E.SPOTS.LastStand do
		spot(g, i, pos, 10, rgb(255, 230, 120), "LAST STAND EXIT")
	end
	g = group("Rocket Parts")
	for i, pos in E.SPOTS.Rocket do
		spot(g, i, pos, 2.5, Map.NEON[i % #Map.NEON + 1], "ROCKET PART / BOMB")
	end
	spot(group("Bomb Spot"), 1, Vector3.new(-8, 0.3, 0), 6, rgb(255, 90, 120), "BOMB LAUNCH SPOT")
	g = group("Skylight Climb")
	E.buildClimb(g)
	for _, step in g:GetChildren() do
		Map.mark(step)
	end
	g = group("Grapple Pickups")
	for i, pos in E.SPOTS.Grapple do
		spot(g, i, pos, 2.5, rgb(255, 220, 90), "GRAPPLE")
	end
	spot(group("Skylight Beam"), 1, Vector3.new(8, 45, 0), 10, rgb(255, 230, 120), "SKYLIGHT EXIT BEAM")
	root.Parent = store
	return root
end

return E
