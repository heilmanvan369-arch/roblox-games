--[[ ChaosMap (ModuleScript): the candy-city makeover. Keeps the alleys, paints them cute. ]]
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local Map = {}
local rgb = Color3.fromRGB

Map.CANDY = { rgb(255, 170, 205), rgb(190, 165, 255), rgb(150, 225, 205), rgb(255, 215, 150), rgb(150, 205, 255), rgb(255, 180, 160) }
Map.NEON = { rgb(255, 90, 180), rgb(90, 220, 255), rgb(255, 220, 90), rgb(150, 110, 255), rgb(110, 255, 170) }

function Map.part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p:SetAttribute("Unbreakable", true)
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	return p
end
local part = Map.part

function Map.sign(parent, cf, text, color, w, h, face)
	local s = part(parent, "Neon Sign", Vector3.new(w, h, 0.4), cf, rgb(70, 35, 95))
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	g.LightInfluence = 0
	g.Brightness = 1.6
	g.Parent = s
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.Parent = g
	for _, y in { -h / 2, h / 2 } do
		part(s, "Tube", Vector3.new(w + 0.3, 0.25, 0.5), cf * CFrame.new(0, y, 0), color, Enum.Material.Neon)
	end
	return s
end

local function lantern(parent, pos, color)
	local p = part(parent, "Candy Lantern", Vector3.one * 1.3, CFrame.new(pos), color, Enum.Material.Neon, { Shape = Enum.PartType.Ball, CanCollide = false, CanQuery = false })
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = color, 20, 1.1
	l.Parent = p
end

-- string of coloured bulbs between two points, sagging in the middle
local function bulbs(parent, a, b)
	local n = math.floor((a - b).Magnitude / 4)
	for i = 0, n do
		local t = i / n
		local pos = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 3, 0)
		part(parent, "Bulb", Vector3.one * 0.6, CFrame.new(pos), Map.NEON[i % #Map.NEON + 1], Enum.Material.Neon, { Shape = Enum.PartType.Ball, CanCollide = false, CanQuery = false, CastShadow = false })
	end
end

local function awning(parent, cf, w)
	local n = math.floor(w / 2)
	for i = 0, n - 1 do
		part(parent, "Awning", Vector3.new(2, 0.35, 4), cf * CFrame.new(-w / 2 + 1 + i * 2, 0, 0) * CFrame.Angles(math.rad(-18), 0, 0), i % 2 == 0 and rgb(255, 255, 255) or Map.CANDY[1], Enum.Material.Fabric, { CanCollide = false, CanQuery = false })
	end
end

-- Bake: paints the store and adds all the candy decorations as real saved parts.
-- Run once in Studio (edit mode) on the map in Workspace > Maps > Store, then edit it by hand.
function Map.bake(store)
	local folder = Instance.new("Folder")
	folder.Name = "Candy"
	folder.Parent = store
	local colors, count = {}, 0
	for _, p in store:GetDescendants() do
		if not p:IsA("BasePart") or p:IsDescendantOf(folder) then
			continue
		end
		if p.Name == "Boundary Wall" then
			p.Color = rgb(255, 185, 215)
			p.Material = Enum.Material.Brick
		elseif p.Name == "Floor" and p.Material == Enum.Material.Asphalt then
			p.Color = rgb(200, 182, 235)
			p.Material = Enum.Material.Cobblestone
		elseif p.Name == "Floor" and p.Parent.Name == "Building" then
			p.Color = rgb(255, 205, 226)
			p.Material = Enum.Material.CeramicTiles
		elseif p.Name == "Road Line" or p.Name == "Aisle Stripe" then
			p.Color = rgb(255, 235, 150)
			p.Material = Enum.Material.Neon
		elseif p.Name == "Roof" then
			p.Color = rgb(255, 205, 225)
		elseif p:GetAttribute("Kind") == "Wall" and p.Material ~= Enum.Material.Glass then
			-- each room or building gets one candy colour
			local owner = p.Parent
			while owner.Parent and owner.Parent ~= store and owner.Parent.Name ~= "Buildings" and owner.Parent.Name ~= "Rooms" do
				owner = owner.Parent
			end
			if not colors[owner] then
				count += 1
				colors[owner] = Map.CANDY[(count - 1) % #Map.CANDY + 1]
			end
			p.Color = colors[owner]
			if p.Material == Enum.Material.Concrete then
				p.Material = Enum.Material.Plaster
			end
		end
	end
	for i, x in { -84, -60, -36, -12, 12, 36, 60, 84 } do
		for _, z in { -56, 56 } do
			lantern(folder, Vector3.new(x, 11, z), Map.NEON[i % #Map.NEON + 1])
		end
	end
	for _, x in { -80, 80 } do
		for i, z in { -36, -12, 12, 36 } do
			lantern(folder, Vector3.new(x, 11, z), Map.NEON[(i + 1) % #Map.NEON + 1])
		end
	end
	for _, z in { -58, 58 } do
		for x = -90, 60, 30 do
			bulbs(folder, Vector3.new(x, 18, z - 5), Vector3.new(x + 30, 18, z + 5))
		end
	end
	Map.sign(folder, CFrame.new(0, 27, -52.4), "MINION MAYHEM", Map.NEON[1], 44, 8, Enum.NormalId.Front)
	local levelSign = Map.sign(folder, CFrame.new(0, 27, 52.4), Config.Levels[1].Name, Config.Levels[1].Color, 36, 8, Enum.NormalId.Back)
	levelSign.Name = "Level Sign" -- its text changes to the Chaos level each match
	Map.sign(folder, CFrame.new(-66.4, 24, 0) * CFrame.Angles(0, math.pi / 2, 0), "GUMMY MART", Map.NEON[5], 26, 6, Enum.NormalId.Front)
	Map.sign(folder, CFrame.new(66.4, 24, 0) * CFrame.Angles(0, -math.pi / 2, 0), "SWEET ALLEY", Map.NEON[3], 26, 6, Enum.NormalId.Front)
	for _, x in { -20, 20 } do
		awning(folder, CFrame.new(x, 13.5, -54.2) * CFrame.Angles(0, math.pi, 0), 14)
		awning(folder, CFrame.new(x, 13.5, 54.2), 14)
	end
	for i = 1, 8 do
		local pos = Vector3.new(i % 2 == 0 and 94 or -94, 1.2, -45 + i * 10)
		part(folder, "Gumball", Vector3.one * 2.4, CFrame.new(pos), Map.CANDY[i % #Map.CANDY + 1], Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball, Reflectance = 0.08 })
	end
	-- Chaos 3+: bounce pads and crates in a few lanes (removed on lower levels)
	do
		local extras = Instance.new("Folder")
		extras.Name = "Chaos 3+ Extras"
		extras.Parent = folder
		folder = extras
		for i, pos in { Vector3.new(-75, 0.3, 58), Vector3.new(75, 0.3, -58), Vector3.new(-50, 0.3, 0), Vector3.new(50, 0.3, 0) } do
			part(folder, "Bounce Pad", Vector3.new(0.6, 7, 7), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), Map.NEON[i], Enum.Material.Neon, { Shape = Enum.PartType.Cylinder })
		end
		for i, pos in { Vector3.new(-21, 2, 66), Vector3.new(21, 2, -66), Vector3.new(84, 2, 40), Vector3.new(-84, 2, -40) } do
			local crate = part(folder, "Candy Crate", Vector3.new(5, 4, 5), CFrame.new(pos) * CFrame.Angles(0, i, 0), Map.CANDY[i], Enum.Material.WoodPlanks)
			crate:SetAttribute("Unbreakable", nil)
			crate:SetAttribute("Kind", "Prop")
			CollectionService:AddTag(crate, "Breakable")
		end
	end
	store:SetAttribute("Baked", true)
end

-- Every match: set the level sign, drop the Chaos 3+ extras on low levels, hide escape markers.
function Map.dress(levelIndex)
	local level = Config.Levels[levelIndex]
	local store = workspace.Store
	if not store:GetAttribute("Baked") then
		Map.bake(store) -- old places without a baked map still work
	end
	local sign = store:FindFirstChild("Level Sign", true)
	if sign then
		local label = sign:FindFirstChildWhichIsA("TextLabel", true)
		if label then
			label.Text, label.TextColor3 = level.Name, level.Color
		end
		for _, tube in sign:GetChildren() do
			if tube.Name == "Tube" then
				tube.Color = level.Color
			end
		end
	end
	local extras = store:FindFirstChild("Chaos 3+ Extras", true)
	if extras and not level.Tweaks then
		extras:Destroy()
	elseif extras then
		for _, pad in extras:GetChildren() do
			if pad.Name == "Bounce Pad" then
				local last = setmetatable({}, { __mode = "k" })
				pad.Touched:Connect(function(hit)
					local m = hit:FindFirstAncestorOfClass("Model")
					local root = m and m:FindFirstChild("HumanoidRootPart")
					if root and m:FindFirstChildOfClass("Humanoid") and os.clock() - (last[m] or 0) > 0.6 then
						last[m] = os.clock()
						if game:GetService("Players"):GetPlayerFromCharacter(m) then
							root:ApplyImpulse(Vector3.new(0, root.AssemblyMass * 85, 0))
						else
							root.AssemblyLinearVelocity += Vector3.new(0, 85, 0)
						end
					end
				end)
			elseif pad.Name == "Candy Crate" then
				CollectionService:AddTag(pad, "Breakable")
			end
		end
	end
	local points = store:FindFirstChild("Escape Points")
	if points then -- markers are for editing only: invisible and untouchable in a match
		for _, d in points:GetDescendants() do
			if d:IsA("BasePart") then
				if d:GetAttribute("ShowT") == nil then
					d:SetAttribute("ShowT", d.Transparency)
					d:SetAttribute("ShowCollide", d.CanCollide)
				end
				d.Transparency, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = 1, false, false, false, false
			elseif d:IsA("BillboardGui") and d.Name == "Marker Label" then
				d.Enabled = false
			end
		end
	end
	Map.light(levelIndex)
end

---------------------------------------------------------------- escape markers
-- Each escape reads its spots from Store > Escape Points, so moving a marker in Studio
-- moves where that thing appears. No markers = the built-in spots.
function Map.group(name)
	local store = workspace:FindFirstChild("Store")
	local points = store and store:FindFirstChild("Escape Points")
	return points and points:FindFirstChild(name)
end
function Map.marks(name)
	local g = Map.group(name)
	if not g then
		return nil
	end
	local list = {}
	for _, p in g:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return #list > 0 and list or nil
end
function Map.points(name, defaults)
	local marks = Map.marks(name)
	if not marks then
		return defaults
	end
	local out = {}
	for _, p in marks do
		table.insert(out, p.Position)
	end
	return out
end
-- a real, visible copy of a marker (part or model) for this round
function Map.reveal(marker, parent)
	local c = marker:Clone()
	local all = c:GetDescendants()
	table.insert(all, c)
	for _, d in all do
		if d:IsA("BasePart") then
			d.Transparency = d:GetAttribute("ShowT") or d.Transparency
			d.CanCollide = d:GetAttribute("ShowCollide") == true
			d.CanQuery, d.CanTouch, d.CastShadow = true, true, true
		elseif d:IsA("BillboardGui") and d.Name == "Marker Label" then
			d:Destroy()
		end
	end
	c.Parent = parent
	return c
end
-- used while baking: remember how a marker should look when it is revealed, and label it
function Map.mark(p, label)
	local all = p:GetDescendants()
	table.insert(all, p)
	for _, d in all do
		if d:IsA("BasePart") then
			d:SetAttribute("ShowT", d.Transparency)
			d:SetAttribute("ShowCollide", d.CanCollide)
		end
	end
	if label then
		local b = Instance.new("BillboardGui")
		b.Name = "Marker Label"
		b.Size, b.StudsOffset, b.AlwaysOnTop, b.MaxDistance = UDim2.fromOffset(170, 26), Vector3.new(0, 3, 0), true, 160
		local l = Instance.new("TextLabel")
		l.Size, l.BackgroundTransparency, l.Font, l.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
		l.Text, l.TextColor3, l.TextStrokeTransparency = label, Color3.new(1, 1, 1), 0
		l.Parent = b
		b.Parent = p:IsA("Model") and p.PrimaryPart or p
	end
	return p
end

function Map.light(levelIndex)
	require(ReplicatedStorage.CleanLook).Light("NightNeon")
	-- softer torch, so bright walls do not turn white
	local dials = ReplicatedStorage:FindFirstChild("MinionDials")
	if dials then
		dials:SetAttribute("FlashlightBrightness", levelIndex < 4 and 0.9 or 2)
	end
	Lighting.ClockTime = ({ 17.6, 17.8, 18.1, 18.2, 0 })[levelIndex]
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		local k = (levelIndex - 1) / 4
		atmosphere.Density = 0.24 + levelIndex * 0.02
		atmosphere.Haze = 1.2
		atmosphere.Color = rgb(255, 170, 215):Lerp(rgb(120, 50, 110), k)
		atmosphere.Decay = rgb(150, 110, 230):Lerp(rgb(60, 10, 40), k)
	end
	local cc = Lighting:FindFirstChild("ColorCorrection")
	if cc then
		cc.Saturation, cc.Contrast, cc.TintColor = 0.05, 0.04, Color3.new(1, 1, 1)
	end
	local bloom = Lighting:FindFirstChild("Bloom")
	if bloom then
		bloom.Intensity, bloom.Size, bloom.Threshold = 0.25, 22, 1.5
	end
end

-- a glowing pillar players step into
function Map.beam(parent, position, color, radius)
	return part(parent, "Exit Beam", Vector3.new(60, radius * 2, radius * 2), CFrame.new(position + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CanCollide = false, CanQuery = false, Transparency = 0.6 })
end

return Map
