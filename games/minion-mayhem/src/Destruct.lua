--[[ Destruct (ModuleScript, ServerScriptService): walls that come apart a piece at a time.
	The first time a wall is hurt it is cut into a grid of cells. Each cell has health that
	depends on what the wall is made of:
	  Drywall  - plaster and painted walls. Punches, bullets and minions go straight through.
	  Wood     - splinters, takes a few hits.
	  Brick    - tough. Only big rounds, explosions and hungry minions get through.
	  Metal    - sheet metal. Dents, then peels back like a tin lid. Minions chew through it.
	Bullets lose penetration in each wall they pass (ChaosConfig.WallStop), so drywall stops
	nothing and brick stops nearly everything.
	The whole map is rebuilt for each match, so nothing needs putting back.
]]
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local D = {}
local BreakKit, Core
local fxRemote

D.MATS = {
	Drywall = { HP = 34, Cell = 2, Resist = 1 },
	Wood = { HP = 70, Cell = 2, Resist = 1.3 },
	Brick = { HP = 150, Cell = 2, Resist = 2.2 },
	Metal = { HP = 110, Cell = 2, Resist = 1.6 },
}
local MAX_CELLS = 150
local IMPACT_GAP = 0.3 -- a wall takes a body/minion/fist hit at most this often

local METAL = {
	[Enum.Material.CorrodedMetal] = true, [Enum.Material.Metal] = true, [Enum.Material.DiamondPlate] = true,
	[Enum.Material.Foil] = true,
}
local WOOD = { [Enum.Material.Wood] = true, [Enum.Material.WoodPlanks] = true }
local BRICK = { [Enum.Material.Brick] = true, [Enum.Material.Cobblestone] = true, [Enum.Material.Slate] = true, [Enum.Material.Granite] = true }

function D.matOf(part)
	local m = part:GetAttribute("Mat")
	if m and D.MATS[m] then
		return m
	end
	if METAL[part.Material] then
		return "Metal"
	elseif WOOD[part.Material] then
		return "Wood"
	elseif BRICK[part.Material] then
		return "Brick"
	end
	return "Drywall"
end

function D.isWall(part)
	return part ~= nil and part:IsA("BasePart") and BreakKit.IsBreakable(part) and BreakKit.KindOf(part) == "Wall"
end

local fxBudget = 0
RunService.Heartbeat:Connect(function()
	fxBudget = 10 -- a blast that kills 40 cells still only sends a handful of effects
end)
local function fx(kind, position, normal, color, size)
	if fxBudget <= 0 then
		return
	end
	fxBudget -= 1
	fxRemote:FireAllClients(kind, position, normal, color, size)
end

---------------------------------------------------------------- cutting a wall into cells
local lastImpact = setmetatable({}, { __mode = "k" }) -- [wall id] = time

local function axisVec(i)
	return i == 1 and Vector3.xAxis or i == 2 and Vector3.yAxis or Vector3.zAxis
end
local function comp(v, i)
	return i == 1 and v.X or i == 2 and v.Y or v.Z
end

local nextId = 0
local function convert(part)
	if part:GetAttribute("Cell") then
		return
	end
	local mat = D.matOf(part)
	local info = D.MATS[mat]
	local s = part.Size
	local dims = { s.X, s.Y, s.Z }
	local thin = 1
	for i = 2, 3 do
		if dims[i] < dims[thin] then
			thin = i
		end
	end
	local u, v = thin == 1 and 2 or 1, thin == 3 and 2 or 3
	local cell = info.Cell
	local nu, nv
	repeat
		nu = math.clamp(math.round(dims[u] / cell), 1, 40)
		nv = math.clamp(math.round(dims[v] / cell), 1, 40)
		cell *= 1.25
	until nu * nv <= MAX_CELLS
	if nu * nv == 1 then
		part:SetAttribute("Cell", true)
		part:SetAttribute("Mat", mat)
		part:SetAttribute("HP", info.HP * math.max(1, dims[u] * dims[v] / 4))
		return
	end
	nextId += 1
	local cu, cv = dims[u] / nu, dims[v] / nv
	local size = Vector3.zero
	size += axisVec(thin) * dims[thin] + axisVec(u) * cu + axisVec(v) * cv
	local textures = {}
	for _, ch in part:GetChildren() do
		if ch:IsA("Texture") then
			table.insert(textures, ch)
		end
	end
	for iu = 0, nu - 1 do
		for iv = 0, nv - 1 do
			local offset = axisVec(u) * ((iu + 0.5) * cu - dims[u] / 2) + axisVec(v) * ((iv + 0.5) * cv - dims[v] / 2)
			local c = Instance.new("Part")
			c.Name = "Wall Cell"
			c.Size = mat == "Metal" and (size - axisVec(thin) * dims[thin] + axisVec(thin) * math.min(dims[thin], 0.25)) or size
			c.CFrame = part.CFrame * CFrame.new(offset)
			c.Color, c.Material, c.MaterialVariant = part.Color, part.Material, part.MaterialVariant
			c.Transparency, c.Reflectance, c.CastShadow = part.Transparency, part.Reflectance, part.CastShadow
			c.CanCollide, c.CanQuery, c.CanTouch = part.CanCollide, part.CanQuery, part.CanTouch
			c.CollisionGroup = part.CollisionGroup
			c.TopSurface, c.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			c.Anchored = true
			c:SetAttribute("Kind", "Wall")
			c:SetAttribute("Cell", true)
			c:SetAttribute("Wall", nextId)
			c:SetAttribute("Mat", mat)
			c:SetAttribute("HP", info.HP)
			for _, t in textures do
				t:Clone().Parent = c
			end
			CollectionService:AddTag(c, BreakKit.TAG)
			c.Parent = part.Parent
		end
	end
	part:Destroy()
end

local function cellsNear(position, radius)
	local out = {}
	for _, p in workspace:GetPartBoundsInRadius(position, radius) do
		if p:GetAttribute("Cell") and p.Parent and not p:GetAttribute("Dead") then
			table.insert(out, p)
		end
	end
	return out
end

---------------------------------------------------------------- what happens when a cell gives out
local function upAxisOf(c)
	local best, bestDot = Vector3.yAxis, -1
	for _, v in { c.CFrame.RightVector, c.CFrame.UpVector, c.CFrame.LookVector } do
		local d = math.abs(v.Y)
		if d > bestDot then
			best, bestDot = v.Y >= 0 and v or -v, d
		end
	end
	return best
end

local function chunks(c, count, sizeMul, dir, material)
	local folder = workspace:FindFirstChild("Debris")
	if not folder or #folder:GetChildren() > 110 then
		return
	end
	for _ = 1, count do
		local k = Instance.new("Part")
		k.Name = "Chunk"
		local s = math.min(c.Size.X, c.Size.Y, c.Size.Z, 1.2)
		k.Size = Vector3.new(0.5 + math.random(), 0.4 + math.random() * 0.5, 0.3 + math.random() * 0.4) * sizeMul * math.max(s, 0.6)
		k.CFrame = c.CFrame * CFrame.new((math.random() - 0.5) * c.Size.X * 0.6, (math.random() - 0.5) * c.Size.Y * 0.6, 0)
			* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		k.Color, k.Material = c.Color, material or c.Material
		k.CanTouch, k.CanQuery, k.CastShadow = false, false, false
		k.CollisionGroup = "Debris"
		k.Parent = folder
		k.AssemblyLinearVelocity = dir * (6 + math.random() * 14) + Vector3.new((math.random() - 0.5) * 10, math.random() * 8, (math.random() - 0.5) * 10)
		k.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 14
		Debris:AddItem(k, 4 + math.random() * 2)
	end
end

-- Fold a metal cell around its top edge, `angle` radians, the way it was pushed.
-- The sheet's base pose is remembered so dents add up instead of drifting.
local function bend(c, dir, angle, time)
	local base = c:GetAttribute("BaseCF")
	if not base then
		base = c.CFrame
		c:SetAttribute("BaseCF", base)
	end
	local up = upAxisOf(c)
	local h = math.abs(base:VectorToObjectSpace(up):Dot(c.Size))
	local hinge = base.Position + up * h / 2
	local side = up:Cross(dir)
	if side.Magnitude < 0.01 then
		side = base.RightVector
	end
	side = side.Unit
	local pivot = CFrame.fromMatrix(hinge, side, up, side:Cross(up))
	local rel = pivot:ToObjectSpace(base)
	local goal = pivot * CFrame.fromAxisAngle(Vector3.xAxis, angle) * rel
	-- make sure it swings the way it was pushed
	if (goal.Position - base.Position):Dot(dir) < 0 then
		goal = pivot * CFrame.fromAxisAngle(Vector3.xAxis, -angle) * rel
	end
	if time and time > 0 then
		TweenService:Create(c, TweenInfo.new(time, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = goal }):Play()
	else
		c.CFrame = goal
	end
end

-- Leftover jagged bits so holes have ragged edges instead of clean squares
local function remnants(c, count)
	for _ = 1, count do
		local k = Instance.new("Part")
		k.Name = "Wall Shard"
		local size = c.Size
		local dims = { size.X, size.Y, size.Z }
		local thin = 1
		for i = 2, 3 do
			if dims[i] < dims[thin] then
				thin = i
			end
		end
		local sz, off = {}, {}
		for i = 1, 3 do
			if i == thin then
				sz[i], off[i] = dims[i] * 0.98, 0
			else
				local frac = 0.25 + math.random() * 0.35
				sz[i] = dims[i] * frac
				off[i] = (math.random() < 0.5 and -1 or 1) * (dims[i] - sz[i]) / 2
			end
		end
		k.Size = Vector3.new(sz[1], sz[2], sz[3])
		k.CFrame = c.CFrame * CFrame.new(off[1], off[2], off[3])
		k.Color, k.Material, k.MaterialVariant = c.Color, c.Material, c.MaterialVariant
		k.Anchored, k.CanCollide, k.CastShadow = true, true, c.CastShadow
		k.TopSurface, k.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		k.Parent = c.Parent
	end
end

local function kill(c, point, dir)
	if c:GetAttribute("Dead") then
		return
	end
	c:SetAttribute("Dead", true)
	local mat = c:GetAttribute("Mat")
	dir = dir.Magnitude > 0.01 and dir.Unit or c.CFrame.LookVector
	BreakKit.Broken:Fire(c, point, dir * 30)
	if mat == "Metal" then
		-- peel: the sheet folds back around its top edge like a tin lid
		c.CanCollide, c.CanQuery = false, false
		bend(c, dir, math.rad(100 + math.random() * 50), 0.4 + math.random() * 0.2)
		fx("Sparks", point, -dir, c.Color, 1)
		-- every so often a sheet tears loose completely and clatters down
		if math.random() < 0.25 then
			task.delay(0.7 + math.random(), function()
				if c.Parent then
					c.Anchored = false
					c.CollisionGroup = "Debris"
					c.CanCollide = true
					Debris:AddItem(c, 6)
				end
			end)
		end
		return
	end
	if math.random() < 0.55 then
		remnants(c, 1)
	end
	if mat == "Brick" then
		chunks(c, 3, 1, dir, Enum.Material.Brick)
		fx("Dust", point, -dir, Color3.fromRGB(150, 110, 90), 1.4)
	elseif mat == "Wood" then
		chunks(c, 3, 0.7, dir, Enum.Material.Wood)
		fx("Dust", point, -dir, Color3.fromRGB(140, 110, 80), 0.8)
	else
		chunks(c, 2, 0.6, dir)
		fx("Dust", point, -dir, Color3.fromRGB(235, 230, 222), 1.6)
	end
	c:Destroy()
end

local function dent(c, dir, amount)
	-- metal bends back a little before it gives
	dir = dir.Magnitude > 0.01 and dir.Unit or c.CFrame.LookVector
	bend(c, dir, math.rad(28) * math.clamp(amount, 0, 1))
end

-- Hurt every cell in a radius. Damage falls off to half at the edge.
local lastSmash = 0
function D.damage(position, radius, amount, dir, sourceKind)
	dir = dir or Vector3.zero
	-- unconverted walls in range get cut up first
	for _, p in workspace:GetPartBoundsInRadius(position, radius) do
		if D.isWall(p) and not p:GetAttribute("Cell") then
			convert(p)
		end
	end
	local hit, broke = 0, false
	for _, c in cellsNear(position, radius) do
		local mat = c:GetAttribute("Mat")
		local info = D.MATS[mat] or D.MATS.Drywall
		local d = (c.Position - position).Magnitude
		local fall = 1 - 0.5 * math.clamp(d / math.max(radius, 0.1), 0, 1)
		local dmg = amount * fall / info.Resist
		local hp = (c:GetAttribute("HP") or info.HP) - dmg
		c:SetAttribute("HP", hp)
		hit += 1
		if hp <= 0 then
			kill(c, position, dir)
			broke = true
		elseif mat == "Metal" then
			dent(c, dir, 1 - hp / info.HP)
		end
	end
	-- a body or a big object smashed clean THROUGH: that gets the boom (at most a few a second)
	if broke and sourceKind == "impact" and amount >= 45 and os.clock() - lastSmash > 0.25 then
		lastSmash = os.clock()
		fx("Smash", position, -dir, nil, math.clamp(amount / 400, 0.8, 2))
	end
	if hit > 0 and sourceKind ~= "bullet" then
		fx("Thud", position, -dir, nil, math.clamp(amount / 60, 0.4, 2))
	end
	return hit
end

---------------------------------------------------------------- hooks
-- A bullet hit a wall. Returns how much penetration it has left and how thick the wall was.
function D.bullet(part, position, dir, caliber, pen)
	if not part:GetAttribute("Cell") then
		convert(part)
		local found = workspace:GetPartBoundsInRadius(position, 0.6)
		for _, p in found do
			if p:GetAttribute("Cell") then
				part = p
				break
			end
		end
	end
	local mat = part:GetAttribute("Mat") or D.matOf(part)
	local thick = math.min(part.Size.X, part.Size.Y, part.Size.Z)
	D.damage(position, caliber.Wall > 30 and 1.6 or 0.9, caliber.Wall, dir, "bullet")
	fx("Impact", position, -dir, part.Color, mat == "Metal" and 2 or mat == "Brick" and 3 or 1)
	local stop = (D.WallStop and D.WallStop[mat]) or 2
	return pen - stop, thick, mat
end

---------------------------------------------------------------- doors: see-through bullet holes (like Siege)
-- A door keeps a list of holes in its own space. Each hit near a hole makes that hole bigger;
-- elsewhere it starts a new one. The visible door is rebuilt with real holes cut in it (CSG), so
-- you can see and shoot straight through. The door part itself stays (invisible) for physics,
-- prompts and the swing, and a round that goes through an existing hole flies on untouched.
local doorHoles = setmetatable({}, { __mode = "k" }) -- [door] = { holes = {{p=Vector3 local, r=n}}, busy, dirty, shell }
local MAX_HOLE, MAX_HOLES = 1.7, 14

local function thinAxis(size)
	if size.X <= size.Y and size.X <= size.Z then
		return 1
	elseif size.Y <= size.Z then
		return 2
	end
	return 3
end

local function rebuildDoor(door, rec)
	if rec.busy then
		rec.dirty = true
		return
	end
	rec.busy = true
	task.spawn(function()
		repeat
			rec.dirty = false
			local base = Instance.new("Part")
			base.Size, base.Color, base.Material, base.MaterialVariant = door.Size, door.Color, door.Material, door.MaterialVariant
			base.CFrame = CFrame.new()
			base.Anchored = true
			base.Parent = game:GetService("ServerStorage") -- CSG only works on parts inside the game
			local axis = thinAxis(door.Size)
			local thick = comp(door.Size, axis) + 0.6
			local cutters = {}
			for _, h in rec.holes do
				local c = Instance.new("Part")
				c.Shape = Enum.PartType.Cylinder
				c.Size = Vector3.new(thick, h.r * 2, h.r * 2)
				-- a cylinder runs along its own X: turn it to run through the door's thin side
				local rot = axis == 1 and CFrame.new() or axis == 2 and CFrame.Angles(0, 0, math.rad(90)) or CFrame.Angles(0, math.rad(90), 0)
				c.CFrame = CFrame.new(h.p) * rot
				c.Anchored = true
				table.insert(cutters, c)
			end
			local ok, shell = pcall(base.SubtractAsync, base, cutters, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Precise)
			base:Destroy()
			for _, c in cutters do
				c:Destroy()
			end
			if ok and shell and door.Parent then
				shell.Name = "DoorShell"
				shell.Anchored, shell.Massless = false, true
				shell.CanCollide, shell.CanQuery, shell.CanTouch = false, false, false
				shell.UsePartColor = true
				shell.Color, shell.Material = door.Color, door.Material
				shell.CFrame = door.CFrame * shell.CFrame
				for _, t in door:GetChildren() do
					if t:IsA("Texture") or t:IsA("Decal") then
						if t:GetAttribute("OrigT") == nil then
							t:SetAttribute("OrigT", t.Transparency)
						end
						local copy = t:Clone()
						copy.Transparency = t:GetAttribute("OrigT")
						copy.Parent = shell
						t.Transparency = 1
					end
				end
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = door, shell
				weld.Parent = shell
				shell.Parent = door
				if rec.shell then
					rec.shell:Destroy()
				end
				rec.shell = shell
				if door:GetAttribute("ShellHide") == nil then
					door:SetAttribute("ShellHide", door.Transparency)
				end
				door.Transparency = 1
			end
			task.wait(0.12) -- at most ~8 rebuilds a second per door, extra hits pile into the next one
		until not rec.dirty or not door.Parent
		rec.busy = false
	end)
end

-- Returns true when the round went through an existing hole (no damage, keep flying).
function D.doorBullet(door, position, dir, caliber)
	local rec = doorHoles[door]
	if not rec then
		rec = { holes = {} }
		doorHoles[door] = rec
	end
	local lp = door.CFrame:PointToObjectSpace(position)
	local axis = thinAxis(door.Size)
	local flat = lp - axisVec(axis) * comp(lp, axis)
	for _, h in rec.holes do
		if (flat - h.p).Magnitude < h.r * 0.85 then
			return true
		end
	end
	-- not through a hole: chew the nearest one bigger, or start a new one
	local grow = 0.05 + (caliber.Wall or 15) / 260
	local best, bd
	for _, h in rec.holes do
		local d = (flat - h.p).Magnitude - h.r
		if d < 0.55 and (not bd or d < bd) then
			best, bd = h, d
		end
	end
	if best then
		best.r = math.min(MAX_HOLE, best.r + grow)
		best.p = best.p:Lerp(flat, 0.25)
	elseif #rec.holes < MAX_HOLES then
		table.insert(rec.holes, { p = flat, r = 0.1 + grow })
	else
		local h = rec.holes[math.random(#rec.holes)]
		h.r = math.min(MAX_HOLE, h.r + grow)
	end
	fx("Impact", position, -dir, door.Color, 1)
	if math.random() < 0.6 then
		chunks({ Size = Vector3.new(0.5, 0.5, 0.5), CFrame = CFrame.new(position), Color = door.Color, Material = door.Material, MaterialVariant = door.MaterialVariant, Parent = workspace }, 1, 0.3, dir, door.Material)
	end
	rebuildDoor(door, rec)
	return false
end

function D.blast(position, radius, damage)
	D.damage(position, radius, damage * 3.2, Vector3.zero, "blast") -- stage 11: one rocket opens brick
end

-- BreakKit routes wall impacts (bodies flying, minions shoving, fists) through here
local function onImpact(part, point, velocity, speed, isBreak)
	local id = part:GetAttribute("Wall") or part
	local now = os.clock()
	if (lastImpact[id] or 0) + IMPACT_GAP > now and not isBreak then
		return false
	end
	lastImpact[id] = now
	local amount = (speed or velocity.Magnitude) * 0.55
	if isBreak then
		amount = math.max(amount, 60)
	end
	local n = D.damage(point, math.clamp(speed / 30, 1.6, 3.2), amount, velocity, "impact")
	return n > 0, BreakKit.ToughnessOf(part)
end

---------------------------------------------------------------- minions chew through
local function chewLoop()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	while true do
		task.wait(0.45)
		local minions = Core.minions and Core.minions:GetChildren() or {}
		params.FilterDescendantsInstances = { Core.minions, workspace:FindFirstChild("Debris") }
		for _, m in minions do
			local root = m:FindFirstChild("HumanoidRootPart")
			local h = m:FindFirstChildOfClass("Humanoid")
			if not root or not h or h.Health <= 0 or m:GetAttribute("Ragdolled") or (m:GetAttribute("Alert") or 0) < 2 then
				continue
			end
			local want = h.MoveDirection.Magnitude > 0.1 and h.MoveDirection or root.CFrame.LookVector
			want = Vector3.new(want.X, 0, want.Z)
			if want.Magnitude < 0.1 then
				continue
			end
			local r = workspace:Raycast(root.Position + Vector3.new(0, 0.5, 0), want.Unit * 3.5, params)
			if r and (D.isWall(r.Instance)) then
				local mat = r.Instance:GetAttribute("Mat") or D.matOf(r.Instance)
				if mat == "Metal" or mat == "Brick" then
					-- gnaw: a bite at chest height and one lower down, so a hole opens to fit through
					m:SetAttribute("Chewing", os.clock())
					D.damage(r.Position, 1.8, 30, want, "chew")
					D.damage(r.Position - Vector3.new(0, 2, 0), 1.8, 30, want, "chew")
					fx("Chew", r.Position, r.Normal, r.Instance.Color, mat == "Metal" and 1 or 0)
				end
			end
		end
	end
end

function D.Init(breakKit, core, config)
	BreakKit, Core = breakKit, core
	D.WallStop = config and config.WallStop
	fxRemote = ReplicatedStorage:FindFirstChild("DestructFx") or Instance.new("RemoteEvent")
	fxRemote.Name = "DestructFx"
	fxRemote.Parent = ReplicatedStorage
	BreakKit.WallHook = onImpact
	task.spawn(chewLoop)
end

return D
