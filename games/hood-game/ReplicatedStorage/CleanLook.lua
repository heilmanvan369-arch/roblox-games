--[[
	CleanLook  (ModuleScript)
	WHERE: ReplicatedStorage  ->  name it exactly "CleanLook"

	Three tools for a clean, polished look without fiddling with 30 sliders:

	1) LIGHTING PRESETS - one line sets sun, sky haze, glow and colour grading.
	   CleanDay, GoldenHour, Pastel, NightNeon, Cozy, Spooky, NightTerror
	2) BACKDROP - builds a seamless "photo studio" curved backdrop
	   (perfect for lobbies, thumbnails, trailers, character showcases).
	3) PALETTE PAINTER - recolours a messy build so every part matches a
	   tidy colour palette and uses smooth, clean materials.
	   Pastel, Candy, Ocean, Sunset, Mono, Forest

	Try them right in Studio, no play-testing needed: open View > Command Bar
	and paste one of these, then press Enter:

	  require(game.ReplicatedStorage.CleanLook).Light("GoldenHour")
	  require(game.ReplicatedStorage.CleanLook).Backdrop(Vector3.new(0, 0, 0), Color3.fromRGB(245, 240, 255))
	  require(game.ReplicatedStorage.CleanLook).Paint(workspace.MyBuild, "Candy")

	TIP: For the best look also set Lighting > Technology to "Future" in the
	Properties panel (scripts aren't allowed to change that one).
]]

local Lighting = game:GetService("Lighting")

local CleanLook = {}

local rgb = Color3.fromRGB

CleanLook.LIGHTING = {
	CleanDay = {
		Lighting = { ClockTime = 13, Brightness = 3, Ambient = rgb(70, 70, 80), OutdoorAmbient = rgb(140, 140, 150), ExposureCompensation = 0, ShadowSoftness = 0.3, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1 },
		Atmosphere = { Density = 0.25, Offset = 0.2, Color = rgb(200, 220, 240), Decay = rgb(110, 140, 180), Glare = 0, Haze = 0.5 },
		Bloom = { Intensity = 0.4, Size = 24, Threshold = 1.4 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.1, TintColor = rgb(255, 255, 255) },
		SunRays = { Intensity = 0.03, Spread = 0.6 },
	},
	GoldenHour = {
		Lighting = { ClockTime = 17.6, Brightness = 2.5, Ambient = rgb(90, 70, 60), OutdoorAmbient = rgb(150, 120, 100), ExposureCompensation = 0.2, ShadowSoftness = 0.5, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1 },
		Atmosphere = { Density = 0.35, Offset = 0.25, Color = rgb(255, 200, 150), Decay = rgb(200, 120, 90), Glare = 0.6, Haze = 1.2 },
		Bloom = { Intensity = 0.7, Size = 30, Threshold = 1.2 },
		ColorCorrection = { Brightness = 0.03, Contrast = 0.12, Saturation = 0.15, TintColor = rgb(255, 240, 225) },
		SunRays = { Intensity = 0.12, Spread = 0.8 },
	},
	Pastel = {
		Lighting = { ClockTime = 14, Brightness = 2.8, Ambient = rgb(120, 110, 130), OutdoorAmbient = rgb(180, 170, 190), ExposureCompensation = 0.3, ShadowSoftness = 0.8, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 0.5 },
		Atmosphere = { Density = 0.3, Offset = 0.3, Color = rgb(255, 220, 240), Decay = rgb(200, 190, 255), Glare = 0.2, Haze = 1 },
		Bloom = { Intensity = 0.6, Size = 40, Threshold = 1.3 },
		ColorCorrection = { Brightness = 0.05, Contrast = -0.05, Saturation = -0.1, TintColor = rgb(255, 245, 255) },
		SunRays = { Intensity = 0.05, Spread = 1 },
	},
	NightNeon = {
		Lighting = { ClockTime = 0, Brightness = 1, Ambient = rgb(30, 25, 50), OutdoorAmbient = rgb(50, 40, 80), ExposureCompensation = 0.4, ShadowSoftness = 0.2, EnvironmentDiffuseScale = 0.5, EnvironmentSpecularScale = 1 },
		Atmosphere = { Density = 0.4, Offset = 0, Color = rgb(80, 40, 140), Decay = rgb(20, 10, 60), Glare = 0, Haze = 2 },
		Bloom = { Intensity = 1.2, Size = 36, Threshold = 0.9 },
		ColorCorrection = { Brightness = 0, Contrast = 0.2, Saturation = 0.3, TintColor = rgb(235, 225, 255) },
		SunRays = { Intensity = 0, Spread = 0 },
	},
	Cozy = {
		Lighting = { ClockTime = 19, Brightness = 1.5, Ambient = rgb(80, 60, 50), OutdoorAmbient = rgb(110, 85, 70), ExposureCompensation = 0.3, ShadowSoftness = 0.7, EnvironmentDiffuseScale = 0.8, EnvironmentSpecularScale = 0.6 },
		Atmosphere = { Density = 0.4, Offset = 0.1, Color = rgb(230, 170, 130), Decay = rgb(120, 70, 60), Glare = 0.3, Haze = 1.5 },
		Bloom = { Intensity = 0.8, Size = 30, Threshold = 1.1 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.1, Saturation = 0.05, TintColor = rgb(255, 230, 210) },
		SunRays = { Intensity = 0.06, Spread = 0.7 },
	},
	NightTerror = {
		Lighting = { ClockTime = 0.3, Brightness = 0.35, Ambient = rgb(14, 12, 24), OutdoorAmbient = rgb(22, 20, 38), ExposureCompensation = 0.1, ShadowSoftness = 0.12, EnvironmentDiffuseScale = 0.15, EnvironmentSpecularScale = 0.7, GlobalShadows = false },
		Atmosphere = { Density = 0.42, Offset = 0, Color = rgb(40, 44, 70), Decay = rgb(10, 8, 18), Glare = 0, Haze = 2.2 },
		Bloom = { Intensity = 0.9, Size = 30, Threshold = 0.95 },
		ColorCorrection = { Brightness = -0.02, Contrast = 0.28, Saturation = -0.25, TintColor = rgb(205, 212, 255) },
		SunRays = { Intensity = 0, Spread = 0 },
	},
	NightTown = { -- a moonlit night: dark and moody, but you can see down the street
		Lighting = { ClockTime = 0.3, Brightness = 1.6, Ambient = rgb(62, 62, 84), OutdoorAmbient = rgb(105, 108, 140), ExposureCompensation = 0.55, ShadowSoftness = 0.3, EnvironmentDiffuseScale = 0.45, EnvironmentSpecularScale = 0.6, GlobalShadows = false },
		Atmosphere = { Density = 0.26, Offset = 0.05, Color = rgb(70, 78, 112), Decay = rgb(30, 30, 48), Glare = 0, Haze = 1.1 },
		Bloom = { Intensity = 0.6, Size = 24, Threshold = 1.05 },
		ColorCorrection = { Brightness = 0.04, Contrast = 0.15, Saturation = -0.12, TintColor = rgb(215, 222, 255) },
		SunRays = { Intensity = 0, Spread = 0 },
	},
	Spooky = {
		Lighting = { ClockTime = 0.3, Brightness = 0.8, Ambient = rgb(30, 40, 35), OutdoorAmbient = rgb(50, 60, 55), ExposureCompensation = 0, ShadowSoftness = 0.4, EnvironmentDiffuseScale = 0.6, EnvironmentSpecularScale = 0.8 },
		Atmosphere = { Density = 0.55, Offset = 0, Color = rgb(120, 140, 130), Decay = rgb(40, 50, 45), Glare = 0, Haze = 2.5 },
		Bloom = { Intensity = 0.5, Size = 24, Threshold = 1.2 },
		ColorCorrection = { Brightness = -0.03, Contrast = 0.15, Saturation = -0.35, TintColor = rgb(220, 255, 235) },
		SunRays = { Intensity = 0, Spread = 0 },
	},
}

CleanLook.PALETTES = {
	Pastel = { rgb(255, 209, 220), rgb(255, 236, 179), rgb(200, 240, 210), rgb(190, 220, 255), rgb(220, 200, 255), rgb(250, 248, 245) },
	Candy = { rgb(255, 95, 135), rgb(255, 190, 60), rgb(80, 220, 160), rgb(70, 170, 255), rgb(170, 110, 255), rgb(255, 255, 255) },
	Ocean = { rgb(10, 40, 70), rgb(20, 90, 140), rgb(40, 160, 200), rgb(140, 220, 230), rgb(240, 225, 190), rgb(250, 250, 250) },
	Sunset = { rgb(60, 30, 70), rgb(160, 50, 90), rgb(240, 100, 80), rgb(255, 170, 90), rgb(255, 225, 150), rgb(255, 245, 230) },
	Mono = { rgb(25, 25, 28), rgb(70, 70, 76), rgb(130, 130, 136), rgb(190, 190, 195), rgb(235, 235, 238), rgb(255, 120, 60) },
	Forest = { rgb(35, 55, 40), rgb(70, 110, 60), rgb(130, 170, 90), rgb(200, 210, 150), rgb(140, 100, 70), rgb(240, 235, 220) },
}

local function getOrMake(className, parent, name)
	local existing = parent:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	local obj = Instance.new(className)
	obj.Name = name or className
	obj.Parent = parent
	return obj
end

local function setProps(obj, props)
	for prop, value in props do
		obj[prop] = value
	end
end

function CleanLook.Light(presetName)
	local preset = CleanLook.LIGHTING[presetName]
	if not preset then
		warn("[CleanLook] No lighting preset called '" .. tostring(presetName) .. "'")
		return
	end
	setProps(Lighting, preset.Lighting)
	setProps(getOrMake("Atmosphere", Lighting), preset.Atmosphere)
	setProps(getOrMake("BloomEffect", Lighting, "Bloom"), preset.Bloom)
	setProps(getOrMake("ColorCorrectionEffect", Lighting, "ColorCorrection"), preset.ColorCorrection)
	setProps(getOrMake("SunRaysEffect", Lighting, "SunRays"), preset.SunRays)
	print("[CleanLook] Lighting set to " .. presetName)
end

-- Seamless curved "photo studio" backdrop. Stand things on the floor in front.
--   position : where the front-centre of the floor goes
--   color    : one colour for the whole thing (soft colours look best)
--   size     : optional, how wide it is (default 120 studs)
function CleanLook.Backdrop(position, color, size)
	position = position or Vector3.zero
	color = color or rgb(245, 245, 248)
	local width = size or 120
	local depth = width * 0.5
	local radius = width * 0.25
	local wallHeight = width * 0.4
	local thickness = 1
	local segments = 16

	local model = Instance.new("Model")
	model.Name = "CleanBackdrop"

	local function makePart(name, partSize, cframe)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Color = color
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CastShadow = false
		part.Size = partSize
		part.CFrame = cframe
		part.Parent = model
		return part
	end

	local origin = CFrame.new(position)
	-- floor: from the front edge back towards the curve
	makePart("Floor", Vector3.new(width, thickness, depth), origin * CFrame.new(0, -thickness / 2, -depth / 2))

	-- the curve: a quarter circle bending up from the floor into the wall
	local center = Vector3.new(0, radius, -depth)
	local function pointAt(angle)
		return center + Vector3.new(0, -radius * math.cos(angle), -radius * math.sin(angle))
	end
	for i = 0, segments - 1 do
		local a = (math.pi / 2) * (i / segments)
		local b = (math.pi / 2) * ((i + 1) / segments)
		local p1, p2 = pointAt(a), pointAt(b)
		local mid = (p1 + p2) / 2
		local length = (p2 - p1).Magnitude + 0.2 -- tiny overlap hides seams
		local angle = (a + b) / 2
		-- tilt each slice so its face points at the centre of the curve
		local cf = CFrame.new(mid) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -thickness / 2, 0)
		makePart("Curve" .. i, Vector3.new(width, thickness, length), origin * cf)
	end

	-- tall back wall above the curve
	makePart(
		"Wall",
		Vector3.new(width, wallHeight, thickness),
		origin * CFrame.new(0, radius + wallHeight / 2, -depth - radius - thickness / 2)
	)

	model.Parent = workspace
	print("[CleanLook] Backdrop built at " .. tostring(position))
	return model
end

-- Recolour every part inside a model/folder to the nearest colour in a palette
local function nearest(palette, color)
	local best, bestDist = palette[1], math.huge
	for _, candidate in palette do
		local dr, dg, db = color.R - candidate.R, color.G - candidate.G, color.B - candidate.B
		local dist = dr * dr + dg * dg + db * db
		if dist < bestDist then
			best, bestDist = candidate, dist
		end
	end
	return best
end

function CleanLook.Paint(container, paletteName, keepMaterials)
	local palette = CleanLook.PALETTES[paletteName]
	if not palette then
		warn("[CleanLook] No palette called '" .. tostring(paletteName) .. "'")
		return
	end
	if not container then
		warn("[CleanLook] Paint needs a model or folder, e.g. workspace.MyBuild")
		return
	end
	local count = 0
	local targets = container:GetDescendants()
	if container:IsA("BasePart") then
		table.insert(targets, container)
	end
	for _, part in targets do
		if part:IsA("BasePart") and not part:FindFirstAncestorOfClass("Accessory") and part.Name ~= "HumanoidRootPart" then
			part.Color = nearest(palette, part.Color)
			if not keepMaterials and part.Material ~= Enum.Material.Neon and part.Material ~= Enum.Material.Glass then
				part.Material = Enum.Material.SmoothPlastic
			end
			count += 1
		end
	end
	print(("[CleanLook] Painted %d parts with %s"):format(count, paletteName))
end

return CleanLook
