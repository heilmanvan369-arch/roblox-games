--[[
	HOOD GAME - your screen (LocalScript, goes in StarterPlayer > StarterPlayerScripts)

	You don't need to edit this. It does:
	  - the PHONE (press P, or tap the phone): texts from the Boss and buyers, and a
	    GPS tab (or press M): a top-down map with you and a blip on your current job
	  - the HUD: hour and time left, quota, packages you're holding, cash, NERVE bar
	  - a marker on your current job, with distance and time left
	  - passing out (black screen + countdown), getting eaten, "it's coming" warnings
	  - smooth, punchy movement: speed FOV, slide (Ctrl while sprinting), vault
	    (Space at a low wall or car), hard landings that hit the camera
	  - fog, and tells the server where you're looking (so your double can hide from it)
]]

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local gameState = ReplicatedStorage:WaitForChild("GameState")
local phoneRemote = ReplicatedStorage:WaitForChild("HoodPhone")
local hoodRemote = ReplicatedStorage:WaitForChild("HoodAction")
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")
local sounds = ReplicatedStorage:WaitForChild("HoodSounds")
local hoodDials = ReplicatedStorage:WaitForChild("HoodDials", 10)

local FONT = Enum.Font.GothamBold
local function make(class, props, parent)
	local obj = Instance.new(class)
	for k, v in props do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end
local function corner(obj, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj)
end
local function label(props, parent)
	local base = { BackgroundTransparency = 1, Font = FONT, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.5 }
	for k, v in props do
		base[k] = v
	end
	return make("TextLabel", base, parent)
end

local lastPlayed = {}
local function playSound(name, position, scale)
	local id = sounds:GetAttribute(name)
	if not id or id == "" then
		return
	end
	-- no machine-gun spam of the same sound (a pile-up of hits plays once)
	if os.clock() - (lastPlayed[name] or 0) < (sounds:GetAttribute(name .. "Cooldown") or 0.08) then
		return
	end
	lastPlayed[name] = os.clock()
	local s = Instance.new("Sound")
	s.SoundId = id
	s.PlaybackSpeed = (sounds:GetAttribute(name .. "Pitch") or 1) * (0.94 + math.random() * 0.12)
	s.Volume = (sounds:GetAttribute(name .. "Volume") or 0.5) * math.clamp(tonumber(scale) or 1, 0.1, 2)
	if position then
		local holder = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one, Position = position }, workspace)
		s.RollOffMaxDistance = sounds:GetAttribute(name .. "Range") or 140
		s.Parent = holder
		s:Play()
		task.delay(8, holder.Destroy, holder)
	else
		SoundService:PlayLocalSound(s)
	end
end

local gui = make("ScreenGui", { Name = "HoodGui", ResetOnSpawn = false, IgnoreGuiInset = true }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Night fog
------------------------------------------------------------------

Lighting.FogColor = Color3.fromRGB(40, 44, 64)
Lighting.FogStart = 80
Lighting.FogEnd = 420

------------------------------------------------------------------
-- HUD (top right)
------------------------------------------------------------------

local hud = make("Frame", { Size = UDim2.fromOffset(260, 150), Position = UDim2.new(1, -272, 0, 48), BackgroundColor3 = Color3.fromRGB(10, 10, 14), BackgroundTransparency = 0.35, Visible = false }, gui)
corner(hud, 10)
local clockLabel = label({ Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left }, hud)
local quotaLabel = label({ Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 36), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 220, 110) }, hud)
local holdLabel = label({ Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 60), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(200, 200, 210) }, hud)
local nerveTitle = label({ Size = UDim2.new(0.5, 0, 0, 18), Position = UDim2.fromOffset(10, 88), Text = "NERVE", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(220, 160, 255) }, hud)
local strikeLabel = label({ Size = UDim2.new(0.5, -10, 0, 18), Position = UDim2.new(0.5, 0, 0, 88), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(255, 90, 90) }, hud)
local nerveBack = make("Frame", { Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 110), BackgroundColor3 = Color3.fromRGB(30, 25, 40) }, hud)
corner(nerveBack, 9)
local nerveFill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(170, 90, 255) }, nerveBack)
corner(nerveFill, 9)

local function clock(seconds)
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

------------------------------------------------------------------
-- Phone
------------------------------------------------------------------

local phoneOpen = false
local phone = make("Frame", { Size = UDim2.fromOffset(240, 400), Position = UDim2.new(1, -256, 1, 20), BackgroundColor3 = Color3.fromRGB(16, 16, 20) }, gui)
corner(phone, 26)
make("UIStroke", { Color = Color3.fromRGB(60, 60, 70), Thickness = 3 }, phone)
local screen = make("Frame", { Size = UDim2.new(1, -16, 1, -60), Position = UDim2.fromOffset(8, 28), BackgroundColor3 = Color3.fromRGB(28, 30, 38) }, phone)
corner(screen, 16)
-- (the TEXTS / GPS tabs across the top are made in the GPS section below)
local list = make("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, screen)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
local addText, setPhone -- defined below
-- the message box: what you text gets typed out here, letter by letter, then sent
local compose = make("Frame", { Size = UDim2.new(1, -12, 0, 30), Position = UDim2.new(0, 6, 1, -118), BackgroundColor3 = Color3.fromRGB(16, 17, 22), Visible = false }, screen) -- no reply box: the phone only shows incoming texts
corner(compose, 15)
make("UIStroke", { Color = Color3.fromRGB(70, 74, 90), Thickness = 1 }, compose)
local composeText = label({ Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), Text = "iMessage", TextScaled = false, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(110, 115, 130), TextStrokeTransparency = 1, Font = Enum.Font.Gotham }, compose)
local typing = false
local function typeAndSend(message, action)
	if typing then
		return
	end
	typing = true
	setPhone(true)
	composeText.TextColor3 = Color3.new(1, 1, 1)
	for i = 1, #message do
		composeText.Text = message:sub(1, i) .. "|"
		task.wait(0.035)
	end
	composeText.Text = message
	task.wait(0.15)
	addText("You", message)
	phoneRemote:FireServer(action)
	composeText.Text = "iMessage"
	composeText.TextColor3 = Color3.fromRGB(110, 115, 130)
	typing = false
end
local function phoneButton(text, y, action)
	local b = make("TextButton", { Size = UDim2.new(1, -12, 0, 34), Position = UDim2.new(0, 6, 1, y), BackgroundColor3 = Color3.fromRGB(40, 120, 255), Font = FONT, TextScaled = true, Text = text, TextColor3 = Color3.new(1, 1, 1) }, screen)
	corner(b, 10)
	b.Activated:Connect(function()
		task.spawn(typeAndSend, (text:gsub("^Text Boss: ", "")), action)
	end)
	return b
end
-- no reply buttons: the phone only shows texts from the Boss and buyers
local phoneIcon = make("TextButton", { Size = UDim2.fromOffset(64, 64), Position = UDim2.new(1, -84, 1, -170), BackgroundColor3 = Color3.fromRGB(30, 30, 36), Font = FONT, TextScaled = true, Text = "P\nPHONE", TextColor3 = Color3.new(1, 1, 1) }, gui)
corner(phoneIcon, 14)
local badge = make("Frame", { Size = UDim2.fromOffset(18, 18), Position = UDim2.new(1, -10, 0, -6), BackgroundColor3 = Color3.fromRGB(255, 50, 60), Visible = false }, phoneIcon)
corner(badge, 9)

local banner = make("Frame", { Size = UDim2.fromOffset(340, 64), Position = UDim2.new(0.5, -170, 0, -80), BackgroundColor3 = Color3.fromRGB(28, 30, 38) }, gui)
corner(banner, 14)
local bannerFrom = label({ Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 6), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(120, 180, 255) }, banner)
local bannerText = label({ Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 28), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }, banner)

local phoneCursor -- an invisible Modal button: Roblox frees the mouse while it's showing
function setPhone(open)
	phoneOpen = open
	if not phoneCursor then
		phoneCursor = make("TextButton", { Text = "", BackgroundTransparency = 1, Modal = true, Size = UDim2.fromOffset(1, 1), Visible = false }, phone.Parent)
	end
	phoneCursor.Visible = open
	TweenService:Create(phone, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Position = open and UDim2.new(1, -256, 1, -420) or UDim2.new(1, -256, 1, 20) }):Play()
	if open then
		badge.Visible = false
	end
end
phoneIcon.Activated:Connect(function()
	setPhone(not phoneOpen)
end)
ContextActionService:BindAction("HoodPhone", function(_, inputState)
	if inputState == Enum.UserInputState.Begin then
		setPhone(not phoneOpen)
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.P, Enum.KeyCode.DPadDown)

local order = 0
local bannerToken = 0
function addText(from, message)
	order += 1
	local mine = from == "You"
	local bubble = make("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = mine and Color3.fromRGB(40, 120, 255) or Color3.fromRGB(52, 54, 64), LayoutOrder = order }, list)
	corner(bubble, 10)
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6) }, bubble)
	make("UIListLayout", {}, bubble)
	label({ Size = UDim2.new(1, 0, 0, 14), Text = from, TextScaled = false, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(150, 190, 255), TextStrokeTransparency = 1 }, bubble)
	label({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = message, TextScaled = false, TextSize = 15, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 1, Font = Enum.Font.Gotham }, bubble)
	task.defer(function()
		list.CanvasPosition = Vector2.new(0, 1e5)
	end)
	if not mine then
		if not phoneOpen then
			badge.Visible = true
		end
		bannerToken += 1
		local token = bannerToken
		bannerFrom.Text = from
		bannerText.Text = message
		TweenService:Create(banner, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, -170, 0, 56) }):Play()
		task.delay(4, function()
			if token == bannerToken then
				TweenService:Create(banner, TweenInfo.new(0.3), { Position = UDim2.new(0.5, -170, 0, -80) }):Play()
			end
		end)
	end
end

------------------------------------------------------------------
-- Job marker
------------------------------------------------------------------

local jobPart = make("Part", { Name = "HoodJobMarker", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one }, nil)
local jobGui = make("BillboardGui", { Size = UDim2.fromOffset(170, 52), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 4, 0), Adornee = jobPart }, gui)
local jobTitle = label({ Size = UDim2.new(1, 0, 0.55, 0), TextColor3 = Color3.fromRGB(255, 220, 110) }, jobGui)
local jobInfo = label({ Size = UDim2.new(1, 0, 0.45, 0), Position = UDim2.fromScale(0, 0.55) }, jobGui)
local job = nil
-- what each kind of job is called on screen (the pizza shop sends Delivery / Dock / Shop)
local JOB_TITLES = { Pickup = "PICKUP", Sale = "HANDOFF", Delivery = "DELIVER", Dock = "LOADING DOCK", Shop = "PIZZA SHOP" }

phoneRemote.OnClientEvent:Connect(function(kind, a, b, c, d)
	if kind == "Text" then
		addText(a, b)
	elseif kind == "Job" then
		job = { kind = a, place = b, position = c, expires = d }
		jobPart.Position = c
		jobPart.Parent = workspace
		jobTitle.Text = JOB_TITLES[a] or a:upper()
	elseif kind == "JobClear" then
		job = nil
		jobPart.Parent = nil
	end
end)

------------------------------------------------------------------
-- GPS: a top-down map on the phone (GPS tab, or press M). North is up,
-- the arrow is you, the blip is your job: yellow = pickup, green = handoff.
-- Off the edge of the map? The blip sticks to the edge and points the way.
------------------------------------------------------------------

local GPS_ZOOMS = { 0.22, 0.38, 0.6 } -- pixels per stud
local GPS_ORIGIN = -700 -- world corner the map is drawn from
local BLIP_COLORS = { Pickup = Color3.fromRGB(255, 205, 60), Sale = Color3.fromRGB(90, 235, 120), Delivery = Color3.fromRGB(90, 235, 120), Dock = Color3.fromRGB(255, 150, 50), Shop = Color3.fromRGB(110, 170, 255) }
local gpsZoom = 2
local tab = "Texts"

local gpsView = make("Frame", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.fromRGB(34, 40, 34), ClipsDescendants = true, Visible = false }, screen)
corner(gpsView, 12)
local gpsCanvas = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1) }, gpsView)
local gpsScale = make("UIScale", { Scale = GPS_ZOOMS[gpsZoom] }, gpsCanvas)
local youArrow = label({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(22, 22), Position = UDim2.fromScale(0.5, 0.5), Text = "▲", TextColor3 = Color3.fromRGB(90, 170, 255), TextStrokeTransparency = 0, ZIndex = 8 }, gpsView)
local blip = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BorderSizePixel = 0, Visible = false, ZIndex = 7 }, gpsView)
corner(blip, 7)
make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, blip)
local blipRing = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, ZIndex = 7 }, blip)
corner(blipRing, 50)
local ringStroke = make("UIStroke", { Thickness = 2 }, blipRing)
local blipArrow = label({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 20), Text = "➤", TextStrokeTransparency = 0, Visible = false, ZIndex = 8 }, gpsView)
local gpsInfo = label({ Size = UDim2.new(1, -12, 0, 22), Position = UDim2.new(0, 6, 1, -28), Text = "", ZIndex = 9, TextStrokeTransparency = 0.2 }, gpsView)
local function zoomButton(text, x, step)
	local b = make("TextButton", { Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, x, 0, 6), BackgroundColor3 = Color3.fromRGB(20, 22, 28), BackgroundTransparency = 0.2, Font = FONT, TextScaled = true, Text = text, TextColor3 = Color3.new(1, 1, 1), ZIndex = 9 }, gpsView)
	corner(b, 8)
	b.Activated:Connect(function()
		gpsZoom = math.clamp(gpsZoom + step, 1, #GPS_ZOOMS)
		gpsScale.Scale = GPS_ZOOMS[gpsZoom]
	end)
end
zoomButton("+", -32, 1)
zoomButton("-", -62, -1)

-- the two tabs across the top of the phone
local tabButtons = {}
-- STORE tab: your cash and the store's money, and a button to move money between them
-- (MoneyUI's exact-amount window; only the manager can take money out of the store)
local function storeFunds()
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	local f = shared and shared:FindFirstChild("Values") and shared.Values:FindFirstChild("Funds")
	return f and f.Value or 0
end
local bankView = make("Frame", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.fromRGB(20, 40, 30), Visible = false }, screen)
corner(bankView, 12)
label({ Size = UDim2.new(1, -16, 0, 26), Position = UDim2.fromOffset(8, 10), Text = "STORE ACCOUNT", TextColor3 = Color3.fromRGB(120, 230, 150) }, bankView)
local bankWallet = label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 50), TextXAlignment = Enum.TextXAlignment.Left }, bankView)
local bankBalance = label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 78), TextXAlignment = Enum.TextXAlignment.Left }, bankView)
local bankOpen = make("TextButton", { Size = UDim2.new(1, -16, 0, 36), Position = UDim2.fromOffset(8, 118), BackgroundColor3 = Color3.fromRGB(40, 150, 80), Font = FONT, TextScaled = true, Text = "DEPOSIT / WITHDRAW", TextColor3 = Color3.new(1, 1, 1) }, bankView)
corner(bankOpen, 10)
bankOpen.Activated:Connect(function()
	ReplicatedStorage:WaitForChild("MoneyAction"):FireServer("Bank")
end)
local function refreshBank()
	bankWallet.Text = ("Cash:  $%d"):format(player:GetAttribute("Cash") or 0)
	bankBalance.Text = ("Store:  $%d"):format(storeFunds())
end
player:GetAttributeChangedSignal("Cash"):Connect(refreshBank)
task.spawn(function()
	while true do
		refreshBank()
		task.wait(1)
	end
end)

local function setTab(name)
	tab = name
	list.Visible = name == "Texts"
	gpsView.Visible = name == "GPS"
	bankView.Visible = name == "Bank"
	for n, b in tabButtons do
		b.TextColor3 = n == name and Color3.new(1, 1, 1) or Color3.fromRGB(120, 125, 140)
	end
end
for i, name in { "Texts", "GPS", "Bank" } do
	local b = make("TextButton", { Size = UDim2.new(1 / 3, -10, 0, 20), Position = UDim2.new((i - 1) / 3, 6, 0, 4), BackgroundTransparency = 1, Font = FONT, TextScaled = true, Text = name == "Bank" and "STORE" or name:upper() }, phone)
	tabButtons[name] = b
	b.Activated:Connect(function()
		setTab(name)
	end)
end
setTab("Texts")
ContextActionService:BindAction("HoodGPS", function(_, inputState)
	if inputState == Enum.UserInputState.Begin then
		if phoneOpen and tab == "GPS" then
			setPhone(false)
		else
			setTab("GPS")
			setPhone(true)
		end
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.M)

-- a part's flat outline seen from above: width, depth and turn (works however it's rotated)
local function footprint(cf, size)
	local axes = { { cf.RightVector, size.X }, { cf.UpVector, size.Y }, { cf.LookVector, size.Z } }
	table.sort(axes, function(a, b)
		return math.abs(a[1].Y) < math.abs(b[1].Y)
	end)
	local a, b = axes[1], axes[2]
	return a[2], b[2], math.deg(math.atan2(a[1].Z, a[1].X))
end
local function gpsRect(cf, size, color, z)
	local w, d, turn = footprint(cf, size)
	if w < 2 and d < 2 then
		return
	end
	make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cf.Position.X - GPS_ORIGIN, cf.Position.Z - GPS_ORIGIN), Size = UDim2.fromOffset(math.max(w, 2), math.max(d, 2)), Rotation = turn, BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z }, gpsCanvas)
end

-- draw the town once per round: roads, sidewalks, alleys, then every building on top
local ROAD, WALK, ALLEY = Color3.fromRGB(62, 64, 70), Color3.fromRGB(110, 110, 115), Color3.fromRGB(80, 74, 66)
local BUILDING, SHACK = Color3.fromRGB(150, 110, 90), Color3.fromRGB(125, 100, 85)
local function buildGps(map)
	for _, c in gpsCanvas:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for _, p in map:GetDescendants() do
		if p:IsA("BasePart") and math.min(p.Size.X, p.Size.Y, p.Size.Z) < 3 then
			local name = (p.Name .. " " .. (p.Parent and p.Parent.Name or "")):lower()
			local w, d = footprint(p.CFrame, p.Size)
			if w >= 5 and d >= 5 then
				if p.Material == Enum.Material.Asphalt then
					gpsRect(p.CFrame, p.Size, ROAD, 2)
				elseif name:find("sidewalk") or name:find("curb") then
					gpsRect(p.CFrame, p.Size, WALK, 1)
				elseif name:find("alley") then
					gpsRect(p.CFrame, p.Size, ALLEY, 1)
				end
			end
		end
	end
	local function buildings(folder, color)
		for _, m in (folder and folder:GetChildren() or {}) do
			if m:IsA("Model") and m.Name ~= "Billboard" and m.Name ~= "Angry Minion" then
				local ok, cf, size = pcall(m.GetBoundingBox, m)
				if ok and size.Y > 5 then
					gpsRect(cf, size, color, 3)
				end
			end
		end
	end
	local town = map:FindFirstChild("Town")
	buildings(town, BUILDING)
	-- the pizza shop out east: draw its roofs and lots too
	local shop = map:FindFirstChild("Work at a  Pizza Place Building") or workspace:FindFirstChild("Work at a  Pizza Place Building")
	for _, p in (shop and shop:GetDescendants() or {}) do
		if p:IsA("BasePart") then
			local w, d = footprint(p.CFrame, p.Size)
			if w >= 8 and d >= 8 and math.min(p.Size.X, p.Size.Y, p.Size.Z) < 3 then
				if p.Position.Y > 17 then
					gpsRect(p.CFrame, p.Size, Color3.fromRGB(200, 70, 55), 3)
				elseif p.Material == Enum.Material.Pebble then
					gpsRect(p.CFrame, p.Size, ROAD, 2)
				end
			end
		end
	end
	buildings(map:FindFirstChild("NewBlock") and map.NewBlock:FindFirstChild("Houses"), SHACK)
	local infill = map:FindFirstChild("Infill")
	for _, zone in (infill and infill:GetChildren() or {}) do
		buildings(zone:FindFirstChild("Lots"), SHACK)
		buildings(zone:FindFirstChild("Houses"), SHACK)
	end
end
-- the map arrives in pieces: (re)draw once it's stopped arriving for a moment
local gpsMap, gpsDirtyAt = nil, nil
local function watchMap(child)
	if child.Name == "Store" then
		gpsMap, gpsDirtyAt = child, os.clock()
		child.DescendantAdded:Connect(function()
			if gpsMap == child then
				gpsDirtyAt = os.clock()
			end
		end)
	end
end
workspace.ChildAdded:Connect(watchMap)
if workspace:FindFirstChild("Store") then
	watchMap(workspace.Store)
end
RunService.Heartbeat:Connect(function()
	if gpsDirtyAt and os.clock() - gpsDirtyAt > 1.5 then
		gpsDirtyAt = nil
		if gpsMap and gpsMap.Parent == workspace then
			buildGps(gpsMap)
		end
	end
end)

-- move the map under you, turn your arrow, place the blip
RunService.Heartbeat:Connect(function()
	if not phoneOpen or tab ~= "GPS" then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local zoom = GPS_ZOOMS[gpsZoom]
	local p = root.Position
	gpsCanvas.Position = UDim2.new(0.5, -(p.X - GPS_ORIGIN) * zoom, 0.5, -(p.Z - GPS_ORIGIN) * zoom)
	local look = workspace.CurrentCamera.CFrame.LookVector
	youArrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
	if not job then
		blip.Visible, blipArrow.Visible = false, false
		gpsInfo.Text = "No job yet - wait for the Boss"
		gpsInfo.TextColor3 = Color3.fromRGB(180, 185, 200)
		return
	end
	local color = BLIP_COLORS[job.kind] or BLIP_COLORS.Pickup
	local offset = Vector2.new(job.position.X - p.X, job.position.Z - p.Z) * zoom
	local half = gpsView.AbsoluteSize / 2 - Vector2.new(14, 14)
	local inside = math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y - 20
	local t = os.clock() % 1.2 / 1.2 -- the pulse
	blip.BackgroundColor3 = color
	ringStroke.Color = color
	blipRing.Size = UDim2.fromOffset(14 + t * 26, 14 + t * 26)
	ringStroke.Transparency = t
	if inside then
		blip.Visible, blipArrow.Visible = true, false
		blip.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
	else
		-- stick it to the edge, pointing the way
		local k = math.min(half.X / math.max(math.abs(offset.X), 1e-3), (half.Y - 20) / math.max(math.abs(offset.Y), 1e-3))
		local edge = offset * k
		blip.Visible, blipArrow.Visible = false, true
		blipArrow.Position = UDim2.new(0.5, edge.X, 0.5, edge.Y)
		blipArrow.Rotation = math.deg(math.atan2(offset.Y, offset.X))
		blipArrow.TextColor3 = color
	end
	local meters = math.floor((job.position - p).Magnitude)
	local title = JOB_TITLES[job.kind] or job.kind:upper()
	if (job.expires or 0) > 0 then
		gpsInfo.Text = ("%s  %dm  %s"):format(title, meters, clock(job.expires - workspace:GetServerTimeNow()))
	else
		gpsInfo.Text = ("%s  %dm"):format(title, meters)
	end
	gpsInfo.TextColor3 = color
end)

------------------------------------------------------------------
-- Screen effects: passing out, getting eaten, "it's coming"
------------------------------------------------------------------

local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, ZIndex = 10 }, gui)
local blackText = label({ Size = UDim2.new(0.6, 0, 0, 40), Position = UDim2.new(0.2, 0, 0.45, 0), Text = "", TextTransparency = 1, ZIndex = 11, TextColor3 = Color3.fromRGB(220, 200, 255) }, black)
local blackCount = label({ Size = UDim2.new(0.4, 0, 0, 28), Position = UDim2.new(0.3, 0, 0.53, 0), Text = "", TextTransparency = 1, ZIndex = 11, TextColor3 = Color3.fromRGB(255, 120, 120) }, black)
local vignette = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, ZIndex = 1 }, gui)
local redEdge = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(120, 0, 0), BackgroundTransparency = 1, ZIndex = 2 }, gui)
local warning = label({ Size = UDim2.new(0.5, 0, 0, 34), Position = UDim2.new(0.25, 0, 0.18, 0), Text = "", TextColor3 = Color3.fromRGB(255, 70, 70), ZIndex = 3 }, gui)
local blur = make("BlurEffect", { Size = 0, Name = "HoodBlur" }, Lighting)

local passedUntil = 0
local cartShakeUntil, cartShakeAmp, cartShakeLen = 0, 0, 0.45
local punchUntil, punchAmp = 0, 0
-- getting hit hard: the world blurs and drains of colour for a moment (no blood)
local hitBlur = make("BlurEffect", { Size = 0, Name = "HoodHitBlur" }, Lighting)
local hitCC = make("ColorCorrectionEffect", { Name = "HoodHitCC" }, Lighting)
local function impact(blurSize, seconds, drain)
	hitBlur.Size = blurSize
	TweenService:Create(hitBlur, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = 0 }):Play()
	hitCC.Saturation = -drain
	hitCC.Contrast = drain * 0.35
	TweenService:Create(hitCC, TweenInfo.new(seconds * 1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Saturation = 0, Contrast = 0 }):Play()
end
local function setNow(object, goal)
	-- a 0-second tween cancels any tween still running on the same property
	TweenService:Create(object, TweenInfo.new(0), goal):Play()
end
-- the kill screen: a hard black flash, then straight back (nothing lingers)
local function flashBlack()
	setNow(redEdge, { BackgroundTransparency = 1 })
	setNow(blackText, { TextTransparency = 1 })
	setNow(blackCount, { TextTransparency = 1 })
	setNow(blur, { Size = 0 })
	warning.Text = ""
	setNow(black, { BackgroundTransparency = 0 })
	task.delay(0.35, function()
		TweenService:Create(black, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	end)
end
-- wipe every screen effect (back in the lobby, or a fresh character)
local function clearScreen()
	passedUntil = 0
	cartShakeUntil = 0
	setNow(black, { BackgroundTransparency = 1 })
	setNow(blackText, { TextTransparency = 1 })
	setNow(blackCount, { TextTransparency = 1 })
	setNow(redEdge, { BackgroundTransparency = 1 })
	setNow(vignette, { BackgroundTransparency = 1 })
	setNow(blur, { Size = 0 })
	setNow(hitBlur, { Size = 0 })
	setNow(hitCC, { Saturation = 0, Contrast = 0 })
	blackText.Text = ""
	blackCount.Text = ""
	warning.Text = ""
end
fxRemote.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "Sound" then
		playSound(a, b, c)
	elseif kind == "PassOut" then
		local seconds = a or 0
		passedUntil = os.clock() + seconds
		blackText.Text = seconds > 0 and ("You passed out...  (%d/3)"):format(b or 1) or "You passed out for the last time."
		TweenService:Create(black, TweenInfo.new(1.2), { BackgroundTransparency = 0.08 }):Play()
		TweenService:Create(blackText, TweenInfo.new(1.2), { TextTransparency = 0 }):Play()
		TweenService:Create(blackCount, TweenInfo.new(1.2), { TextTransparency = 0 }):Play()
		TweenService:Create(blur, TweenInfo.new(1.2), { Size = 18 }):Play()
	elseif kind == "Eaten" then
		flashBlack()
	elseif kind == "CartHit" then
		-- run over by a golf cart: the camera gets thrown about, everything blurs
		local crack = b == true
		cartShakeLen = crack and 0.9 or 0.55
		cartShakeUntil = os.clock() + cartShakeLen
		cartShakeAmp = (crack and 2.4 or 1.1) + (a or 0.5) * 1.5
		impact(crack and 24 or 12, crack and 1.4 or 0.7, crack and 0.8 or 0.35)
	elseif kind == "CartJolt" then
		-- you hit someone: the cart lurches
		cartShakeLen = 0.35
		cartShakeUntil = os.clock() + cartShakeLen
		cartShakeAmp = 0.4 + (a or 0.4) * 0.8
	elseif kind == "KickWord" and typeof(b) == "Vector3" then
		-- a kick landed: the word pops up over it, then floats off
		local holder = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one, Position = b + Vector3.new(0, 2.5, 0) }, workspace)
		local board = make("BillboardGui", { Size = UDim2.fromOffset(300, 64), AlwaysOnTop = true, MaxDistance = 120, Adornee = holder }, holder)
		local word = label({ Size = UDim2.fromScale(1, 1), Text = a, Font = Enum.Font.LuckiestGuy, TextColor3 = Color3.fromRGB(255, 220, 70), TextStrokeTransparency = 0, Rotation = math.random(-8, 8) }, board)
		local scale = make("UIScale", { Scale = 0.3 }, word)
		TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		TweenService:Create(board, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 2.5, 0) }):Play()
		task.delay(0.7, function()
			TweenService:Create(word, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
		task.delay(1.3, holder.Destroy, holder)
	elseif kind == "KickImpact" then
		-- the moment a kick lands: a short sharp punch to the camera
		punchUntil = os.clock() + 0.18
		punchAmp = a or 1
		impact(4 + 4 * (a or 1), 0.25, 0.15 * (a or 1))
	elseif kind == "Downed" then
		impact(16, 1.2, 0.6)
	elseif kind == "CPRKneel" and typeof(a) == "CFrame" then
		-- we started CPR: step in beside their chest, facing them
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local spot = a.Position
			root.CFrame = CFrame.lookAt(Vector3.new(spot.X, root.Position.Y, spot.Z), Vector3.new(spot.X, root.Position.Y, spot.Z) + a.LookVector)
			root.AssemblyLinearVelocity = Vector3.zero
		end
	elseif kind == "Charge" then
		warning.Text = "IT'S RIGHT BEHIND YOU. RUN."
		redEdge.BackgroundTransparency = 0.35
		TweenService:Create(redEdge, TweenInfo.new(1.5), { BackgroundTransparency = 1 }):Play()
		task.delay(3, function()
			if warning.Text == "IT'S RIGHT BEHIND YOU. RUN." then
				warning.Text = ""
			end
		end)
	elseif kind == "Bold" then
		warning.Text = "It's done hiding. MOVE."
		task.delay(3, function()
			if warning.Text == "It's done hiding. MOVE." then
				warning.Text = ""
			end
		end)
	end
end)

-- nothing from the last round stays on screen in the lobby or after respawning
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	if gameState:GetAttribute("Phase") == "Lobby" then
		clearScreen()
	end
end)
player.CharacterAdded:Connect(clearScreen)
RunService:BindToRenderStep("HoodCartShake", Enum.RenderPriority.Camera.Value + 4, function()
	local left = cartShakeUntil - os.clock()
	if left > 0 then
		local k = cartShakeAmp * (left / cartShakeLen)
		workspace.CurrentCamera.CFrame *= CFrame.Angles(math.rad((math.random() - 0.5) * 6 * k), math.rad((math.random() - 0.5) * 6 * k), math.rad((math.random() - 0.5) * 8 * k))
	end
	local p = punchUntil - os.clock()
	if p > 0 then
		local e = (p / 0.18) ^ 2 * punchAmp
		workspace.CurrentCamera.CFrame *= CFrame.Angles(math.rad(-2.5 * e), 0, math.rad((math.random() - 0.5) * 3 * e))
	end
end)

------------------------------------------------------------------
-- Downed / CPR: your screen while you're down, the progress bar, and the
-- chest-compression pose (built here in code, so no animation upload needed)
------------------------------------------------------------------

local function hoodDial(name, default)
	local folder = ReplicatedStorage:FindFirstChild("HoodDials")
	local v = folder and folder:GetAttribute(name)
	return v == nil and default or v
end
local downFrame = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, Visible = false, ZIndex = 5 }, gui)
label({ Size = UDim2.new(0.6, 0, 0, 54), Position = UDim2.new(0.2, 0, 0.3, 0), Text = "YOU'RE DOWN", TextColor3 = Color3.fromRGB(255, 80, 80), ZIndex = 6 }, downFrame)
local downTimer = label({ Size = UDim2.new(0.5, 0, 0, 34), Position = UDim2.new(0.25, 0, 0.39, 0), Text = "", ZIndex = 6 }, downFrame)
label({ Size = UDim2.new(0.6, 0, 0, 22), Position = UDim2.new(0.2, 0, 0.46, 0), Text = "Someone has to hold E on you to give CPR", TextColor3 = Color3.fromRGB(200, 200, 210), ZIndex = 6 }, downFrame)
local cprBack = make("Frame", { Size = UDim2.fromOffset(320, 16), Position = UDim2.new(0.5, -160, 0.62, 0), BackgroundColor3 = Color3.fromRGB(20, 22, 28), Visible = false, ZIndex = 7 }, gui)
corner(cprBack, 8)
local cprFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(110, 225, 140), ZIndex = 8 }, cprBack)
corner(cprFill, 8)
local cprLabel = label({ Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, -26), Text = "", ZIndex = 8 }, cprBack)
local downCC = make("ColorCorrectionEffect", { Name = "HoodDownCC" }, Lighting)

RunService.Heartbeat:Connect(function()
	local character = player.Character
	local t = workspace:GetServerTimeNow()
	local isDown = character ~= nil and character:GetAttribute("Downed") == true
	downFrame.Visible = isDown
	downCC.Saturation = isDown and -0.8 or 0
	local reviveTime = hoodDial("ReviveTime", 6)
	local frac, text
	if isDown then
		local start = character:GetAttribute("ReviveStart")
		if start then
			downTimer.Text = (character:GetAttribute("RevivedBy") or "Someone") .. " is giving you CPR..."
			frac, text = (t - start) / reviveTime, "CPR"
		else
			downTimer.Text = ("Bleeding out: %d"):format(math.max(0, math.ceil((character:GetAttribute("DownedUntil") or t) - t)))
		end
	else
		local giving = character and character:GetAttribute("GivingCPR")
		if giving then
			frac, text = (t - giving) / reviveTime, "Giving CPR - don't move"
		end
	end
	cprBack.Visible = frac ~= nil
	if frac then
		cprFill.Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1)
		cprLabel.Text = text
	end
end)

-- you can't give yourself CPR: hide the prompt on your own body
game:GetService("ProximityPromptService").PromptShown:Connect(function(prompt)
	if prompt.Name == "CPRPrompt" and player.Character and prompt:IsDescendantOf(player.Character) then
		prompt.Enabled = false
	end
end)

-- kneel and do chest compressions: about 110 a minute, arms locked straight
local function joint(character, name)
	local j = character:FindFirstChild(name, true)
	return j and j:IsA("Motor6D") and j or nil
end
local function cprPose(character, t)
	local pump = math.max(0, math.sin(t * math.pi * 2 * 1.85))
	if character:FindFirstChild("UpperTorso") then
		local shin = character:FindFirstChild("RightLowerLeg")
		local foot = character:FindFirstChild("RightFoot")
		local drop = (shin and shin.Size.Y or 1.2) + (foot and foot.Size.Y or 0.3) - 0.35
		local set = {
			Root = CFrame.new(0, -drop - pump * 0.1, 0) * CFrame.Angles(-0.35, 0, 0),
			Waist = CFrame.Angles(-0.6 - pump * 0.12, 0, 0),
			RightHip = CFrame.Angles(0.35, 0, 0),
			LeftHip = CFrame.Angles(0.35, 0, 0),
			RightKnee = CFrame.Angles(-1.57, 0, 0),
			LeftKnee = CFrame.Angles(-1.57, 0, 0),
			RightShoulder = CFrame.Angles(1.2 + pump * 0.1, 0, -0.28),
			LeftShoulder = CFrame.Angles(1.2 + pump * 0.1, 0, 0.28),
			RightElbow = CFrame.new(),
			LeftElbow = CFrame.new(),
			Neck = CFrame.Angles(0.25, 0, 0),
		}
		for name, cf in set do
			local j = joint(character, name)
			if j then
				j.Transform = cf
			end
		end
	else
		local set = {
			RootJoint = CFrame.new(0, 0, -1.1 - pump * 0.1) * CFrame.Angles(0.55 + pump * 0.08, 0, 0),
			["Right Hip"] = CFrame.Angles(0, 0, -1.3),
			["Left Hip"] = CFrame.Angles(0, 0, 1.3),
			["Right Shoulder"] = CFrame.Angles(0, 0, 1.25),
			["Left Shoulder"] = CFrame.Angles(0, 0, -1.25),
		}
		for name, cf in set do
			local j = joint(character, name)
			if j then
				j.Transform = cf
			end
		end
	end
end
-- walking off while giving CPR stops it
local cprCancelSent = nil
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local started = character and character:GetAttribute("GivingCPR")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not started or not humanoid then
		cprCancelSent = nil
		return
	end
	if cprCancelSent ~= started and workspace:GetServerTimeNow() - started > 0.5 and humanoid.MoveDirection.Magnitude > 0.2 then
		cprCancelSent = started
		hoodRemote:FireServer("CancelCPR")
	end
end)

RunService.Stepped:Connect(function()
	local t = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local character = p.Character
		local started = character and character:GetAttribute("GivingCPR")
		if started and not character:GetAttribute("Ragdolled") then
			cprPose(character, t - started)
		end
	end
end)

local function wakeUp()
	TweenService:Create(black, TweenInfo.new(1.5), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(blackText, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
	TweenService:Create(blackCount, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
	TweenService:Create(blur, TweenInfo.new(1.5), { Size = 0 }):Play()
end

------------------------------------------------------------------
-- Lobby: it's a night shift, not a minion round
------------------------------------------------------------------

local RENAME = { ["LOBBY"] = "NIGHT SHIFT", ["Round time"] = "Shift length", ["START ROUND"] = "START SHIFT" }
local HIDE_Y = { [54] = true, [80] = true, [132] = true, [158] = true, [162] = true }
task.spawn(function()
	local minionUI = player.PlayerGui:WaitForChild("MinionUI", 20)
	if not minionUI then
		return
	end
	task.wait(1)
	for _, d in minionUI:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			if RENAME[d.Text] then
				d.Text = RENAME[d.Text]
			end
			local parent = d.Parent
			if parent and parent:IsA("TextButton") and parent.Text == "" and HIDE_Y[d.Position.Y.Offset] then
				d.Visible = false -- the map and minion-count rows
			end
		end
	end
end)

------------------------------------------------------------------
-- Every frame: HUD, marker, fear
------------------------------------------------------------------

local lastLook = 0
RunService.Heartbeat:Connect(function()
	local onShift = gameState:GetAttribute("ShiftOn") == true and gameState:GetAttribute("Phase") == "Playing"
	hud.Visible = onShift
	phoneIcon.Visible = gameState:GetAttribute("Phase") ~= "Lobby"
	if not onShift then
		if phoneOpen and gameState:GetAttribute("Phase") == "Lobby" then
			setPhone(false)
		end
		jobPart.Parent = nil
		vignette.BackgroundTransparency = 1
		return
	end
	local t = workspace:GetServerTimeNow()
	clockLabel.Text = ("HOUR %d/%d   %s left"):format(gameState:GetAttribute("Hour") or 1, gameState:GetAttribute("Hours") or 1, clock((gameState:GetAttribute("HourEndsAt") or t) - t))
	local pizzaShop = hoodDials and hoodDials:GetAttribute("JobMode") == "Pizza"
	if pizzaShop then
		quotaLabel.Text = ("BOSS PIZZAS  %d / %d"):format(gameState:GetAttribute("Sold") or 0, gameState:GetAttribute("QuotaNeeded") or 0)
		local carrying = player.Character and player.Character:GetAttribute("Carry")
		holdLabel.Text = ("Carrying: %s  |  Cash $%d  Store $%d"):format(carrying or "nothing", player:GetAttribute("Cash") or 0, storeFunds())
	else
		quotaLabel.Text = ("QUOTA  %d / %d handoffs"):format(gameState:GetAttribute("Sold") or 0, gameState:GetAttribute("QuotaNeeded") or 0)
		holdLabel.Text = ("Holding %d  |  Cash $%d  Store $%d"):format(player:GetAttribute("Packages") or 0, player:GetAttribute("Cash") or 0, storeFunds())
	end
	local nerve = player:GetAttribute("Nerve") or 100
	nerveFill.Size = UDim2.fromScale(math.clamp(nerve / 100, 0, 1), 1)
	nerveFill.BackgroundColor3 = nerve < 20 and Color3.fromRGB(255, 70, 90) or Color3.fromRGB(170, 90, 255)
	local strikes = player:GetAttribute("Strikes") or 0
	strikeLabel.Text = ("PASSED OUT %d/3"):format(strikes)
	-- the nerve meter only shows while HoodDials > NerveOn is on
	local nerveOn = hoodDials and hoodDials:GetAttribute("NerveOn") == true
	nerveTitle.Visible, strikeLabel.Visible, nerveBack.Visible = nerveOn, nerveOn, nerveOn
	hud.Size = UDim2.fromOffset(260, nerveOn and 150 or 88)

	if job then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local dist = root and (root.Position - job.position).Magnitude or 0
		if (job.expires or 0) > 0 then
			jobInfo.Text = ("%dm  -  %s"):format(math.floor(dist), clock(job.expires - t))
		else
			jobInfo.Text = ("%dm"):format(math.floor(dist))
		end
		jobPart.Parent = workspace
	end

	-- the closer it is, the darker the edges of your screen
	local dist = player:GetAttribute("StalkerDist") or 999
	local fear = math.clamp(1 - dist / 45, 0, 1)
	vignette.BackgroundTransparency = 1 - fear * 0.55
	if nerve < 20 then
		vignette.BackgroundTransparency = math.min(vignette.BackgroundTransparency, 0.55 + math.sin(os.clock() * 6) * 0.15)
	end

	-- passed out countdown
	if passedUntil > 0 then
		local left = passedUntil - os.clock()
		if left > 0 then
			blackCount.Text = ("Waking up in %d... it's coming"):format(math.ceil(left))
		else
			passedUntil = 0
			wakeUp()
		end
	end

	-- tell the server where we're looking (so the double knows where to hide)
	if os.clock() - lastLook > 0.15 then
		lastLook = os.clock()
		hoodRemote:FireServer("Look", workspace.CurrentCamera.CFrame.LookVector)
	end
end)

------------------------------------------------------------------
-- Movement: speed FOV, slide, vault, heavy landings
------------------------------------------------------------------

local fovAdd = 0
local dip, dipVel = 0, 0 -- camera dip from landings and slides
local sliding = false
local slideEnd = 0
local slideDir = Vector3.zero
local slideBoost = 0

local function myParts()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, root
end

local function busy(character)
	return character:GetAttribute("Ragdolled") or character:GetAttribute("PassedOut") or character:GetAttribute("Eaten")
end

ContextActionService:BindAction("HoodSlide", function(_, inputState)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local character, humanoid, root = myParts()
	if not root or busy(character) or sliding then
		return Enum.ContextActionResult.Pass
	end
	local v = root.AssemblyLinearVelocity
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < 19 or humanoid.FloorMaterial == Enum.Material.Air then
		return Enum.ContextActionResult.Pass
	end
	sliding = true
	slideDir = flat.Unit
	slideBoost = flat.Magnitude + 14
	slideEnd = os.clock() + 0.7
	dipVel -= 9
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonL2)
ContextActionService:SetTitle("HoodSlide", "SLIDE")
ContextActionService:SetPosition("HoodSlide", UDim2.new(1, -330, 1, -150))

-- vault: jump at something waist-to-chest high right in front of you and you hop over it
local vaultParams = RaycastParams.new()
vaultParams.FilterType = Enum.RaycastFilterType.Exclude
-- a ray that only stops on solid things (see-through trims, invisible window sheets and other
-- CanCollide-off parts don't count: you can walk through those anyway)
local function solidRay(character, from, dir)
	local ignore = { character }
	for _ = 1, 6 do
		vaultParams.FilterDescendantsInstances = ignore
		local r = workspace:Raycast(from, dir, vaultParams)
		if not r or r.Instance.CanCollide then
			return r
		end
		table.insert(ignore, r.Instance)
	end
	return nil
end
local function tryVault()
	local character, humanoid, root = myParts()
	if not root or busy(character) or humanoid.FloorMaterial == Enum.Material.Air then
		return false
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		return false
	end
	look = look.Unit
	local feetY = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
	local low = solidRay(character, Vector3.new(root.Position.X, feetY + 1.5, root.Position.Z), look * 4)
	if not low then
		return false
	end
	-- what's in front, through the wall only: the first open gap above it is the top of the
	-- thing (a low wall) or a window's sill. Glass and boards are solid, so a window only
	-- opens up once they're broken.
	local reach = low.Distance + 2
	local function gap(y)
		return solidRay(character, Vector3.new(root.Position.X, feetY + y, root.Position.Z), look * reach) == nil
	end
	local sill
	for h = 1.5, 6, 0.5 do
		if gap(h) and gap(h + 0.9) then
			sill = h
			break
		end
	end
	if not sill then
		return false -- a wall: nothing to get over or through
	end
	local open = true
	for y = sill + 1.5, sill + 5, 0.7 do
		if not gap(y) then
			open = false
			break
		end
	end
	if open then
		-- nothing above it (a low wall, a fence, a big open window): hop up and over
		local up = math.sqrt(2 * workspace.Gravity * (sill + 0.6))
		root.AssemblyLinearVelocity = look * 22 + Vector3.new(0, math.max(up, 30), 0)
		dipVel += 6
		return true
	end
	-- a window too small to jump through standing up: climb through it to the other side
	-- (only if there's room to land)
	local landing = root.Position + look * (low.Distance + 2.6)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character }
	for _, p in workspace:GetPartBoundsInBox(CFrame.new(landing), Vector3.new(1.8, 3.6, 1.8), overlap) do
		if p.CanCollide then
			return false
		end
	end
	root.CFrame = CFrame.lookAt(landing, landing + look)
	root.AssemblyLinearVelocity = look * 6
	dipVel += 8
	return true
end
ContextActionService:BindActionAtPriority("HoodVault", function(_, inputState)
	if inputState == Enum.UserInputState.Begin and tryVault() then
		return Enum.ContextActionResult.Pass -- still let the normal jump happen
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

local function hookLanding(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not root then
		return
	end
	local fallSpeed = 0
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed then
			local hit = math.clamp((fallSpeed - 30) / 60, 0, 1)
			if hit > 0 then
				dipVel -= 10 + hit * 18 -- the heavier the fall, the harder the camera drops
				fovAdd -= hit * 6
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		if root.Parent then
			fallSpeed = math.max(0, -root.AssemblyLinearVelocity.Y)
		end
	end)
end
player.CharacterAdded:Connect(hookLanding)
if player.Character then
	task.spawn(hookLanding, player.Character)
end

RunService.Heartbeat:Connect(function()
	if not sliding then
		return
	end
	local character, _, root = myParts()
	local left = slideEnd - os.clock()
	if not root or busy(character) or left <= 0 then
		sliding = false
		return
	end
	-- the slide carries you, then bleeds off speed
	local k = left / 0.7
	local speed = 16 + (slideBoost - 16) * k
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(slideDir.X * speed, v.Y, slideDir.Z * speed)
end)

local lastAdd = 0
RunService:BindToRenderStep("HoodMoveFx", Enum.RenderPriority.Camera.Value + 3, function(dt)
	local camera = workspace.CurrentCamera
	local character, _, root = myParts()
	if not root then
		return
	end
	-- speed pushes the field of view out a bit
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local target = math.clamp((speed - 16) / 16, 0, 1) * 9 + (sliding and 5 or 0)
	fovAdd += (target - fovAdd) * math.min(1, dt * 6)
	camera.FieldOfView = camera.FieldOfView - lastAdd + fovAdd
	lastAdd = fovAdd
	-- springy camera dip (landings, slides, vaults)
	local goal = sliding and -1.3 or 0
	dipVel += ((goal - dip) * 120 - dipVel * 14) * dt
	dip += dipVel * dt
	if not busy(character) then
		camera.CFrame *= CFrame.new(0, dip * 0.6, 0) * CFrame.Angles(math.rad(dip * 1.2), 0, sliding and math.rad(4) or 0)
	end
end)
