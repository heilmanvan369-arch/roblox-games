--[[ FarmYard (ModuleScript, ServerScriptService): the 40 weapon farms you can walk around in the lobby.
     Everyone gets a plot while they're online; its 12 beds show what is growing, stage by stage
     (seed, sprout, a little gun, a bigger gun, a glowing ready gun). Press E on your own bed to
     plant or harvest. Other players can look but can't touch (raids come later, online-only).
     Started by PlayRewards, which owns the saved farm. Nothing here runs physics: every part is
     anchored and sits on the part under it.
     Drafted with FreeLLMAPI (gpt-oss-120b), reviewed and fixed by Claude. ]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Farm = require(game:GetService("ReplicatedStorage"):WaitForChild("FarmData"))

local function buildPlot(index: number, origin: CFrame, parent: Instance): Model
	
	local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = true
		p.Parent = parent
		return p
	end
	
	local model = Instance.new("Model")
	model.Name = "Plot" .. tostring(index)
	model.Parent = parent
	
	-- Ground
	local groundCFrame = origin * CFrame.new(0, -0.5, 0)
	local ground = part("Ground", Vector3.new(44, 1, 44), groundCFrame, Color3.fromRGB(92, 170, 70), Enum.Material.Grass, model)
	
	-- Fence posts (corners)
	local postSize = Vector3.new(0.8, 2.4, 0.8)
	local halfPlot = 22
	local postOffset = halfPlot - 0.4
	local postY = 1.2
	local postPositions = {
		Vector3.new(-postOffset, postY, -postOffset),
		Vector3.new(postOffset, postY, -postOffset),
		Vector3.new(-postOffset, postY, postOffset),
		Vector3.new(postOffset, postY, postOffset),
	}
	for i, pos in ipairs(postPositions) do
		part("Post" .. i, postSize, origin * CFrame.new(pos), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, model)
	end
	
	-- Fence rails
	local railHeight = 0.9 -- center Y (ground top + 1.2 - 0.3)
	local railY = railHeight
	local railThickness = 0.4
	local railHeightSize = 0.6
	-- Back rail (+Z)
	part("BackRail", Vector3.new(44 - 2 * postSize.X, railHeightSize, railThickness),
		origin * CFrame.new(0, railY, postOffset), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, model)
	-- Left rail (-X)
	part("LeftRail", Vector3.new(railThickness, railHeightSize, 44 - 2 * postSize.Z),
		origin * CFrame.new(-postOffset, railY, 0), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, model)
	-- Right rail (+X)
	part("RightRail", Vector3.new(railThickness, railHeightSize, 44 - 2 * postSize.Z),
		origin * CFrame.new(postOffset, railY, 0), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, model)
	-- Front rail split with gap
	local gapHalf = 4
	local segmentLength = postOffset - gapHalf
	-- Left segment
	part("FrontRailLeft", Vector3.new(segmentLength, railHeightSize, railThickness),
		origin * CFrame.new(-(postOffset + gapHalf) / 2, railY, -postOffset), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, model)
	-- Right segment
	part("FrontRailRight", Vector3.new(segmentLength, railHeightSize, railThickness),
		origin * CFrame.new((postOffset + gapHalf) / 2, railY, -postOffset), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, model)
	
	-- Sign post
	local signModel = Instance.new("Model")
	signModel.Name = "Sign"
	signModel.Parent = model
	-- the post stands on the grass just outside the front rail; the board sits right on top of it
	local signPost = part("SignPost", Vector3.new(0.5, 4, 0.5),
		origin * CFrame.new(-postOffset + 6, 2, -postOffset - 1.2), Color3.fromRGB(120, 84, 52), Enum.Material.Wood, signModel)
	local board = part("SignBoard", Vector3.new(6, 2.5, 0.4),
		origin * CFrame.new(-postOffset + 6, 4 + 1.25, -postOffset - 1.2),
		Color3.fromRGB(150, 108, 66), Enum.Material.Wood, signModel)
	
	-- SurfaceGui on sign
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.Adornee = board
	sg.AlwaysOnTop = false
	sg.Parent = board
	
	local label = Instance.new("TextLabel")
	label.Name = "OwnerLabel"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "Empty plot"
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Parent = sg
	
	-- Beds
	local bedSize = Vector3.new(6, 0.8, 6)
	local bedY = bedSize.Y / 2
	local cols = { -12, -4, 4, 12 }
	local rows = { -8, 0, 8 }
	local slot = 1
	for _, z in ipairs(rows) do
		for _, x in ipairs(cols) do
			local bed = part("Bed" .. slot, bedSize,
				origin * CFrame.new(x, bedY, z),
				Color3.fromRGB(96, 64, 40), Enum.Material.Ground, model)
			bed:SetAttribute("Slot", slot)
			local attach = Instance.new("Attachment")
			attach.Name = "Top"
			attach.Position = Vector3.new(0, bedSize.Y / 2, 0)
			attach.Parent = bed
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "Prompt"
			prompt.ActionText = "Plant"
			prompt.ObjectText = "Bed"
			prompt.HoldDuration = 0.4
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.Parent = attach
			slot += 1
		end
	end
	
	model.PrimaryPart = ground
	CollectionService:AddTag(model, "FarmPlot")
	model:SetAttribute("PlotIndex", index)
	
	return model
end

-- the text over a bed: seed name in its rarity color, then READY or the time left
local function infoText(seed, stage, secondsLeft)
	local c = seed.Color
	local name = string.format('<font color="#%02x%02x%02x">%s</font>', math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255), seed.Name)
	if stage >= 5 then
		return name .. "\nREADY - harvest!"
	end
	local s = math.max(0, math.floor(secondsLeft))
	local h, m = s // 3600, (s % 3600) // 60
	return name .. "\n" .. (h > 0 and string.format("%d:%02d:%02d", h, m, s % 60) or string.format("%d:%02d", m, s % 60))
end

local function renderCrop(bed: BasePart, seed: {Name: string, Color: Color3, Rarity: string}?, stage: number, secondsLeft: number, locked: boolean)
	-- Cleanup existing crop
	local existing = bed:FindFirstChild("Crop")
	if existing then
		existing:Destroy()
	end
	local crop = Instance.new("Model")
	crop.Name = "Crop"
	crop.Parent = bed


	-- Base top CFrame of the bed
	local top = bed.CFrame * CFrame.new(0, bed.Size.Y/2, 0)

	-- Billboard creator
	local function createBillboard(text)
		local gui = Instance.new("BillboardGui")
		gui.Name = "Info"
		gui.Adornee = bed
		gui.Size = UDim2.fromOffset(160, 50)
		gui.StudsOffset = Vector3.new(0, 5, 0)
		gui.AlwaysOnTop = false
		gui.MaxDistance = 60
		gui.Parent = crop

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeColor3 = Color3.new(0, 0, 0)
		label.TextStrokeTransparency = 0
		label.RichText = true
		label.Text = text
		label.Parent = gui
	end

	-- Locked case
	if locked then
		local slab = Instance.new("Part")
		slab.Size = Vector3.new(5.6, 0.2, 5.6)
		slab.Material = Enum.Material.DiamondPlate
		slab.Color = Color3.fromRGB(50, 50, 55)
		slab.Anchored = true
		slab.CanCollide = false
		slab.CastShadow = false
		slab.CFrame = top * CFrame.new(0, 0.1, 0)
		slab.Parent = crop

		createBillboard("LOCKED")
		return
	end

	-- Empty case
	if not seed then
		createBillboard("Empty - plant a seed")
		return
	end

	-- Gun helper
	local function createGun(cf: CFrame, scale: number, isNeon: boolean)
		local gunModel = Instance.new("Model")
		gunModel.Name = "Gun"
		gunModel.Parent = crop

		-- Body
		local body = Instance.new("Part")
		body.Size = Vector3.new(3, 0.8, 0.6) * scale
		body.Color = seed.Color
		body.Material = isNeon and Enum.Material.Neon or Enum.Material.Plastic
		body.Anchored = true
		body.CanCollide = false
		body.CFrame = cf
		body.Parent = gunModel

		-- Barrel (points +X)
		local barrel = Instance.new("Part")
		barrel.Shape = Enum.PartType.Cylinder
		barrel.Size = Vector3.new(1.8, 0.35, 0.35) * scale
		barrel.Material = Enum.Material.Metal
		barrel.Color = Color3.fromRGB(40, 40, 44)
		barrel.Anchored = true
		barrel.CanCollide = false
		barrel.CFrame = cf * CFrame.new((3*scale)/2 + (1.8*scale)/2, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
		barrel.Parent = gunModel

		-- Grip (angled 15° around Z)
		local grip = Instance.new("Part")
		grip.Size = Vector3.new(0.4, 1, 0.5) * scale
		grip.Anchored = true
		grip.Color = seed.Color:Lerp(Color3.new(0, 0, 0), 0.4)
		grip.CanCollide = false
		grip.CFrame = cf * CFrame.new(-(3*scale)/2 - (0.4*scale)/2, -(0.8*scale)/2 - (1*scale)/2, 0) * CFrame.Angles(0, 0, math.rad(15))
		grip.Parent = gunModel

		-- Magazine
		local mag = Instance.new("Part")
		mag.Size = Vector3.new(0.4, 0.8, 0.4) * scale
		mag.Anchored = true
		mag.Color = Color3.fromRGB(40, 40, 44)
		mag.CanCollide = false
		mag.CFrame = cf * CFrame.new(0, -(0.8*scale)/2 - (0.8*scale)/2, 0)
		mag.Parent = gunModel

		-- Sparkles for stage 5
		if stage == 5 then
			local spark = Instance.new("Sparkles")
			spark.Parent = body
		end

		-- PointLight for rare guns
		if (seed.Rarity == "Epic" or seed.Rarity == "Legendary") and stage >= 3 then
			local light = Instance.new("PointLight")
			light.Color = seed.Color
			light.Range = 10
			light.Brightness = 2
			light.Parent = body
		end
	end

	-- Build stages
	if stage == 1 then
		-- Dirt mound
		local mound = Instance.new("Part")
		mound.Shape = Enum.PartType.Ball
		mound.Size = Vector3.new(2, 1, 2)
		mound.Color = Color3.fromRGB(80, 54, 34)
		mound.Anchored = true
		mound.CanCollide = false
		mound.CastShadow = false
		mound.CFrame = top * CFrame.new(0, 0.5, 0)
		mound.Parent = crop

		-- Seed ball
		local seedBall = Instance.new("Part")
		seedBall.Shape = Enum.PartType.Ball
		seedBall.Size = Vector3.new(0.5, 0.5, 0.5)
		seedBall.Color = seed.Color
		seedBall.Anchored = true
		seedBall.CanCollide = false
		seedBall.CastShadow = false
		seedBall.CFrame = top * CFrame.new(0, 1.25, 0)
		seedBall.Parent = crop
	elseif stage == 2 then
		-- Stem
		local stem = Instance.new("Part")
		stem.Shape = Enum.PartType.Cylinder
		stem.Size = Vector3.new(1.5, 0.3, 0.3)
		stem.Anchored = true
		stem.CanCollide = false
		stem.CastShadow = false
		stem.CFrame = top * CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, math.rad(90))
		stem.Parent = crop

		-- Leaves (two wedges)
		for i = -1, 1, 2 do
			local leaf = Instance.new("Part")
			leaf.Shape = Enum.PartType.Wedge
			leaf.Size = Vector3.new(0.15, 0.5, 0.7)
			leaf.Color = Color3.fromRGB(34, 139, 34)
			leaf.Anchored = true
			leaf.CanCollide = false
			leaf.CastShadow = false
			leaf.CFrame = top * CFrame.new(i * 0.4, 1.35, 0) * CFrame.Angles(0, math.rad(90 * i), 0)
			leaf.Parent = crop
		end
	elseif stage >= 3 then
		-- Determine stem height and gun scale
		local stemHeight = (stage == 3) and 2.5 or 3
		local gunScale = (stage == 3) and 0.5 or (stage == 4) and 0.8 or 1
		local isNeon = stage == 5

		-- Stem
		local stem = Instance.new("Part")
		stem.Shape = Enum.PartType.Cylinder
		stem.Size = Vector3.new(stemHeight, 0.3, 0.3)
		stem.Anchored = true
		stem.CanCollide = false
		stem.CastShadow = false
		stem.CFrame = top * CFrame.new(0, stemHeight/2, 0) * CFrame.Angles(0, 0, math.rad(90))
		stem.Parent = crop

		-- Gun positioning
		local stemTopPos = top.Position + Vector3.new(0, stemHeight, 0)
		local bodyHeight = 0.8 * gunScale
		local gunCFrame = CFrame.new(stemTopPos - Vector3.new(0, bodyHeight/2, 0))
		createGun(gunCFrame, gunScale, isNeon)
	end

	-- Billboard text
	createBillboard(infoText(seed, stage, secondsLeft))
end

local FarmYard = {}
local api -- set by FarmYard.Start
-- 40 plots, 8 x 5, on the grass outside the warehouse's spawn side (+Z). Lobby origin is (0, 0, 900), floor half size 140.
local YARD_ORIGIN = CFrame.new(-175, 0, 1110)

local PLOTS = 40
local COLS = 8
local ROWS = 5
local SPACING = 50

local owner = {}
local plotOf = {}
local plotModels = {}
local bedCache = {}


local function refresh(player)
	local plotIndex = plotOf[player]
	if not plotIndex then return end
	local plot = plotModels[plotIndex]
	if not plot then return end
	local farm = api.getFarm(player)
	if not farm then return end

	for i = 1, 12 do
		local bed = plot:FindFirstChild("Bed" .. i)
		if bed then
			local slot = bed:GetAttribute("Slot")
			local locked = slot > farm.slots
			local plotData = farm.plots[tostring(slot)]
			local seedId = plotData and plotData.seed or nil
			local stage = 0
			local secondsLeft = 0
			if plotData then
				stage = Farm.stageOf(plotData, api.now())
				secondsLeft = Farm.secondsLeft(plotData, api.now())
			end

			local key = tostring(seedId or "nil") .. ":" .. stage .. ":" .. tostring(locked)
			if bedCache[bed] ~= key then
				renderCrop(bed, seedId and Farm.Seeds[seedId], stage, secondsLeft, locked)
				bedCache[bed] = key
			end

			local prompt = bed:FindFirstChild("Top"):FindFirstChild("Prompt")
			if prompt then
				if locked then
					prompt.Enabled = false
				else
					prompt.Enabled = true
					if stage == 5 then
						prompt.ActionText = "Harvest"
					elseif not seedId then
						prompt.ActionText = "Plant"
					else
						prompt.ActionText = "Growing"
					end
				end
			end

			-- only the countdown changes between stages: update the text, don't rebuild the crop
			local crop = bed:FindFirstChild("Crop")
			local info = seedId and crop and crop:FindFirstChild("Info")
			local label = info and info:FindFirstChildOfClass("TextLabel")
			if label then
				label.Text = infoText(Farm.Seeds[seedId], stage, secondsLeft)
			end
		end
	end
end

local function assignPlot(player)
	-- find lowest free plot
	for i = 1, PLOTS do
		if not owner[i] then
			owner[i] = player
			plotOf[player] = i
			local plot = plotModels[i]
			if plot then
				plot:SetAttribute("OwnerUserId", player.UserId)
				local label = plot:FindFirstChild("OwnerLabel", true)
				if label then
					label.Text = player.DisplayName .. "'s Farm"
				end
			end
			-- defer refresh until farm data is available
			task.defer(function()
				local attempts = 0
				while attempts < 15 do
					if api.getFarm(player) then
						refresh(player)
						break
					end
					attempts = attempts + 1
					task.wait(1)
				end
			end)
			break
		end
	end
end

local function freePlot(player)
	local plotIndex = plotOf[player]
	if not plotIndex then return end
	owner[plotIndex] = nil
	plotOf[player] = nil
	local plot = plotModels[plotIndex]
	if plot then
		plot:SetAttribute("OwnerUserId", nil)
		local label = plot:FindFirstChild("OwnerLabel", true)
		if label then
			label.Text = "Empty plot"
		end
		for i = 1, 12 do
			local bed = plot:FindFirstChild("Bed" .. i)
			if bed then
				bedCache[bed] = nil
				local crop = bed:FindFirstChild("Crop")
				if crop then
					crop:Destroy()
				end
			end
		end
	end
end


-- getting there: a glowing FARMS pad beside the lobby spawn, and a LOBBY pad at the yard gate.
-- Both stand on the floor; touching one moves you (never someone else) and has a short cooldown.
local function pad(name, label, color, at, sendTo, parent)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Anchored = name, Vector3.new(8, 0.4, 8), true
	p.CFrame = at * CFrame.new(0, 0.2, 0)
	p.Color, p.Material = color, Enum.Material.Neon
	p.Parent = parent
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.StudsOffset, gui.MaxDistance = UDim2.fromOffset(160, 40), Vector3.new(0, 4, 0), 80
	gui.Parent = p
	local t = Instance.new("TextLabel")
	t.Size, t.BackgroundTransparency, t.TextScaled = UDim2.fromScale(1, 1), 1, true
	t.Font, t.Text, t.TextColor3, t.TextStrokeTransparency = Enum.Font.FredokaOne, label, Color3.new(1, 1, 1), 0
	t.Parent = gui
	local last = {}
	p.Touched:Connect(function(hit)
		local character = hit.Parent
		local player = Players:GetPlayerFromCharacter(character)
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if player and root and os.clock() - (last[player] or 0) > 2 then
			last[player] = os.clock()
			character:PivotTo(sendTo * CFrame.new(0, 3, 0))
		end
	end)
	return p
end

function FarmYard.Start(serverApi)
	api = serverApi
	-- create yard model
	local yard = workspace:FindFirstChild("FarmYard")
	if not yard then
		yard = Instance.new("Model")
		yard.Name = "FarmYard"
		yard.Parent = workspace
	end

	-- ground part
	local ground = yard:FindFirstChild("Ground")
	if not ground then
		ground = Instance.new("Part")
		ground.Name = "Ground"
		ground.Size = Vector3.new(COLS * SPACING + 20, 1, ROWS * SPACING + 20)
		ground.Material = Enum.Material.Grass
		ground.Color = Color3.fromRGB(78, 150, 60)
		ground.Anchored = true
		ground.CFrame = YARD_ORIGIN * CFrame.new((COLS - 1) * SPACING / 2, -0.55, (ROWS - 1) * SPACING / 2) -- top sits just under the plots' grass
		ground.Parent = yard
	end

	-- build plots
	for index = 1, PLOTS do
		if not plotModels[index] then
			local old = yard:FindFirstChild("Plot" .. index) -- a yard saved in the place: rebuild so prompts are wired
			if old then
				old:Destroy()
			end
			local row = math.floor((index - 1) / COLS)
			local col = (index - 1) % COLS
			local origin = YARD_ORIGIN * CFrame.new(col * SPACING, 0, row * SPACING)
			local plot = buildPlot(index, origin, yard)
			plotModels[index] = plot

			-- connect prompts
			for i = 1, 12 do
				local bed = plot:FindFirstChild("Bed" .. i)
				if bed then
					local prompt = bed:FindFirstChild("Top"):FindFirstChild("Prompt")
					if prompt then
						prompt.Triggered:Connect(function(plr)
							if owner[index] ~= plr then
								api.toast(plr, "That's not your farm")
								return
							end
							local farm = api.getFarm(plr)
							if not farm then return end
							local slot = bed:GetAttribute("Slot")
							if slot > farm.slots then
								api.toast(plr, "Upgrade your farm to unlock this bed")
								return
							end
							local plotData = farm.plots[tostring(slot)]
							if plotData then
								local ok, reward = Farm.harvest(farm, slot, api.now())
								if ok then
									api.toast(plr, ("Harvested %dx %s!"):format(reward.count, reward.weapon))
									api.changed(plr)
									refresh(plr)
								else
									api.toast(plr, "Still growing")
								end
							else
								-- find best seed
								local bestId = nil
								local bestCount = -1
								local bestName = ""
								for id, cnt in pairs(farm.seeds) do
									if cnt > bestCount then
										bestCount = cnt
										bestId = id
										bestName = Farm.Seeds[id].Name
									elseif cnt == bestCount then
										local name = Farm.Seeds[id].Name
										if name < bestName then
											bestId = id
											bestName = name
										end
									end
								end
								if not bestId then
									api.toast(plr, "No seeds - win them in matches")
									return
								end
								local ok, why = Farm.plant(farm, slot, bestId, api.now())
								if ok then
									api.toast(plr, "Planted " .. Farm.Seeds[bestId].Name)
									api.changed(plr)
									refresh(plr)
								else
									api.toast(plr, why or "Failed to plant")
								end
							end
						end)
					end
				end
			end
		end
	end

	-- pads: lobby spawn <-> yard gate (in front of the first row, facing the plots)
	local gate = YARD_ORIGIN * CFrame.new((COLS - 1) * SPACING / 2, 0, -40)
	local spawnAt = CFrame.new(14, 0, 1012) -- beside the lobby spawn (LobbyTower ORIGIN + SPAWN)
	if not yard:FindFirstChild("ToLobby") then
		local gateGround = Instance.new("Part")
		gateGround.Name, gateGround.Anchored, gateGround.Size = "GateGround", true, Vector3.new(30, 1, 24)
		gateGround.CFrame, gateGround.Material, gateGround.Color = gate * CFrame.new(0, -0.55, 0), Enum.Material.Grass, Color3.fromRGB(78, 150, 60)
		gateGround.Parent = yard
		pad("ToLobby", "BACK TO LOBBY", Color3.fromRGB(40, 230, 255), gate, spawnAt * CFrame.new(-6, 0, 0), yard)
	end
	if not yard:FindFirstChild("ToFarms") then
		pad("ToFarms", "FARMS", Color3.fromRGB(120, 255, 90), spawnAt, gate * CFrame.new(0, 0, 10), yard)
	end

	-- handle existing players
	for _, plr in ipairs(Players:GetPlayers()) do
		assignPlot(plr)
	end

	Players.PlayerAdded:Connect(assignPlot)
	Players.PlayerRemoving:Connect(freePlot)

	-- periodic refresh
	task.spawn(function()
		while true do
			task.wait(2)
			for plr in pairs(plotOf) do
				refresh(plr)
			end
		end
	end)

	FarmYard.Refresh = refresh
end

return FarmYard
