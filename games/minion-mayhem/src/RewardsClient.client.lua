--[[ RewardsClient: Lucky Block spins HUD, the reveal, the locker, the shop and the lobby boosts.
     B opens the menu (handy in first person, where the mouse is locked). ]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local R = require(ReplicatedStorage:WaitForChild("RewardsConfig"))
local remote = ReplicatedStorage:WaitForChild("Rewards")
local state = ReplicatedStorage:WaitForChild("GameState")
local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local STUDIO = RunService:IsStudio()

local GRAPE, GRAPE_LIGHT, INK = rgb(46, 27, 70), rgb(68, 42, 100), rgb(70, 30, 90)
local LEMON, PINK, MINT, SKY = rgb(255, 208, 72), rgb(255, 150, 200), rgb(110, 225, 160), rgb(120, 190, 255)
local WHITE = Color3.new(1, 1, 1)

local my = { spins = 0, progress = 0, owned = {}, equip = {}, boosts = {}, lives = 0, passes = {}, streak = 0 }
local clockOffset = 0

---------------------------------------------------------------- little UI kit
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 12) }, o)
	return o
end
local function stroke(o, color, thick)
	return make("UIStroke", { Color = color or WHITE, Thickness = thick or 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function text(props, parent)
	local base = { BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextColor3 = WHITE, TextScaled = true }
	local noStroke = props.NoStroke
	for k, v in props do
		if k ~= "NoStroke" then
			base[k] = v
		end
	end
	local l = make("TextLabel", base, parent)
	if not noStroke then
		make("UIStroke", { Thickness = 1.5, Color = INK }, l)
	end
	return l
end
local function small(props, parent)
	props.Font = Enum.Font.GothamBold
	props.NoStroke = true
	props.TextScaled = false
	props.TextSize = props.TextSize or 13
	props.TextWrapped = true
	props.TextColor3 = props.TextColor3 or rgb(235, 225, 245)
	return text(props, parent)
end

local function button(props, parent)
	local b = make("TextButton", {
		AutoButtonColor = false, Text = "", BackgroundColor3 = props.Color or LEMON,
		Size = props.Size, Position = props.Position or UDim2.new(), AnchorPoint = props.AnchorPoint or Vector2.zero,
	}, parent)
	corner(b, props.Radius or 10)
	stroke(b, INK, 2.5)
	-- a darker lip under the button so it reads as pressable
	make("Frame", { Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(0, 0, 1, -4), BackgroundColor3 = INK, BackgroundTransparency = 0.6, BorderSizePixel = 0 }, b)
	local l = text({ Text = props.Text or "", Size = UDim2.new(1, -12, 1, -10), Position = UDim2.fromOffset(6, 3) }, b)
	local base
	b.MouseEnter:Connect(function()
		base = b.BackgroundColor3
		b.BackgroundColor3 = base:Lerp(WHITE, 0.18)
	end)
	b.MouseLeave:Connect(function()
		if base then
			b.BackgroundColor3, base = base, nil
		end
	end)
	return b, l
end
local function fmtTime(s)
	s = math.max(0, math.floor(s))
	if s >= 172800 then
		return ("%dd %dh"):format(s // 86400, s % 86400 // 3600)
	elseif s >= 3600 then
		return ("%dh %02dm"):format(s // 3600, s % 3600 // 60)
	end
	return ("%d:%02d"):format(s // 60, s % 60)
end
local function serverNow()
	return os.time() + clockOffset
end

local gui = make("ScreenGui", { Name = "Rewards", ResetOnSpawn = false, DisplayOrder = 6, IgnoreGuiInset = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
local hud = make("Frame", { Size = UDim2.fromOffset(196, 156), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), BackgroundTransparency = 1 }, gui) -- below the chat window
local hudScale = make("UIScale", {}, hud)

---------------------------------------------------------------- the lucky block drawing (used twice)
local function luckyBlock(parent, size, position)
	local block = make("Frame", { Size = size, Position = position, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = LEMON }, parent)
	corner(block, 10)
	stroke(block, rgb(150, 90, 20), 3)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(255, 236, 140), rgb(255, 180, 40)) }, block)
	local inner = make("Frame", { Size = UDim2.new(1, -14, 1, -14), Position = UDim2.fromOffset(7, 7), BackgroundTransparency = 1 }, block)
	corner(inner, 7)
	stroke(inner, rgb(255, 248, 210), 2).Transparency = 0.3
	local q = text({ Text = "?", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.08) }, block)
	q.UIStroke.Thickness, q.UIStroke.Color = 3, rgb(150, 90, 20)
	-- corner studs
	for _, c in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local stud = make("Frame", { Size = UDim2.fromScale(0.09, 0.09), AnchorPoint = c, Position = UDim2.new(c.X, c.X == 0 and 5 or -5, c.Y, c.Y == 0 and 5 or -5), BackgroundColor3 = rgb(200, 120, 20) }, block)
		corner(stud, 99)
	end
	return block
end

---------------------------------------------------------------- HUD card
local card = make("TextButton", { AutoButtonColor = false, Text = "", Size = UDim2.fromOffset(196, 104), BackgroundColor3 = GRAPE, BackgroundTransparency = 0.08 }, hud)
corner(card, 16)
stroke(card, WHITE, 3)
local hudBlock = luckyBlock(card, UDim2.fromOffset(46, 46), UDim2.fromOffset(38, 36))
local glow = make("Frame", { Size = UDim2.fromOffset(58, 58), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(38, 36), BackgroundColor3 = LEMON, BackgroundTransparency = 1 }, card)
corner(glow, 16)
hudBlock.Parent = nil
hudBlock.Parent = card -- block draws over its glow
local spinsBig = text({ Text = "0", Size = UDim2.fromOffset(100, 30), Position = UDim2.fromOffset(74, 10), TextXAlignment = Enum.TextXAlignment.Left }, card)
local spinsWord = small({ Text = "SPINS READY", Size = UDim2.fromOffset(110, 14), Position = UDim2.fromOffset(74, 40), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 11, TextColor3 = LEMON }, card)
local barBack = make("Frame", { Size = UDim2.new(1, -24, 0, 10), Position = UDim2.new(0, 12, 1, -20), BackgroundColor3 = rgb(25, 14, 40), BorderSizePixel = 0 }, card)
corner(barBack, 5)
local barFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = LEMON, BorderSizePixel = 0 }, barBack)
corner(barFill, 5)
local nextLabel = small({ Text = "next spin", Size = UDim2.new(1, -24, 0, 14), Position = UDim2.new(0, 12, 1, -38), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 11 }, card)
local friendChip = make("Frame", { Size = UDim2.fromOffset(74, 16), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 1, -39), BackgroundColor3 = PINK, Visible = false }, card)
corner(friendChip, 8)
small({ Text = "FRIENDS x1.5", Size = UDim2.fromScale(1, 1), TextSize = 10, TextColor3 = INK }, friendChip)

local lockerBtn = button({ Text = "LOCKER", Color = SKY, Size = UDim2.fromOffset(94, 38), Position = UDim2.fromOffset(0, 114) }, hud)
local shopBtn = button({ Text = "SHOP", Color = PINK, Size = UDim2.fromOffset(94, 38), Position = UDim2.fromOffset(102, 114) }, hud)
local keyHint = small({ Text = "B", Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), TextSize = 11, BackgroundTransparency = 0.2, BackgroundColor3 = INK }, card)
corner(keyHint, 5)

local toastPhone = false -- desktop and tablet: slides out under SETTINGS; phones: pops up at the bottom middle
local toast = make("Frame", { Size = UDim2.fromOffset(260, 40), Position = UDim2.fromOffset(0, 200), BackgroundColor3 = GRAPE, Visible = false }, hud)
corner(toast, 12)
stroke(toast, LEMON, 2.5)
local toastText = small({ Text = "", Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 13, TextColor3 = WHITE }, toast)
local toastQueue, toasting = {}, false
local function toastPos(shown)
	if toastPhone then
		return shown and UDim2.new(0.5, 0, 1, -6) or UDim2.new(0.5, 0, 1, 60)
	end
	return UDim2.fromOffset(shown and 0 or -280, 200)
end
local function showToast(msg)
	table.insert(toastQueue, msg)
	if toasting then
		return
	end
	toasting = true
	task.spawn(function()
		while #toastQueue > 0 do
			toastText.Text = table.remove(toastQueue, 1)
			toast.Position = toastPos(false)
			toast.Visible = true
			TweenService:Create(toast, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Position = toastPos(true) }):Play()
			task.wait(3.2)
			TweenService:Create(toast, TweenInfo.new(0.25), { Position = toastPos(false) }):Play()
			task.wait(0.3)
		end
		toast.Visible = false
		toasting = false
	end)
end

---------------------------------------------------------------- the menu
local dim = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, -60), BackgroundColor3 = rgb(15, 6, 25), BackgroundTransparency = 0.45, Visible = false, ZIndex = 5 }, gui)
dim.Size = UDim2.new(1, 0, 1, 60)
local panel = make("Frame", { Size = UDim2.fromOffset(620, 410), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 30), BackgroundColor3 = GRAPE, Visible = false, ZIndex = 6 }, gui)
corner(panel, 22)
stroke(panel, WHITE, 4)
local panelScale = make("UIScale", {}, panel)
make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(255, 255, 255), rgb(205, 195, 220)) }, panel)

local tabs, pages = {}, {}
local tabNames = { { "Lucky", "LUCKY BLOCK", LEMON }, { "Quests", "QUESTS", MINT }, { "Locker", "LOCKER", SKY }, { "Shop", "SHOP", PINK } }
local closeBtn = button({ Text = "X", Color = rgb(255, 100, 110), Size = UDim2.fromOffset(42, 42), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Radius = 21 }, panel)
local function setTab(key)
	for k, t in tabs do
		local on = k == key
		t.button.Size = UDim2.fromOffset(128, on and 46 or 40)
		t.button.Position = UDim2.fromOffset(t.x, on and 12 or 16)
		t.button.BackgroundColor3 = on and t.color or GRAPE_LIGHT
		t.label.TextColor3 = WHITE
		pages[k].Visible = on
	end
end
for i, t in tabNames do
	local x = 18 + (i - 1) * 134
	local b, l = button({ Text = t[2], Color = t[3], Size = UDim2.fromOffset(128, 40), Position = UDim2.fromOffset(x, 16) }, panel)
	tabs[t[1]] = { button = b, label = l, color = t[3], x = x }
	pages[t[1]] = make("Frame", { Size = UDim2.new(1, -36, 1, -88), Position = UDim2.fromOffset(18, 72), BackgroundColor3 = rgb(32, 18, 50), Visible = false }, panel)
	corner(pages[t[1]], 14)
	b.Activated:Connect(function()
		setTab(t[1])
	end)
end

local function fitPanel()
	local vp = workspace.CurrentCamera.ViewportSize
	panelScale.Scale = math.clamp(math.min((vp.X - 30) / 620, (vp.Y - 70) / 410), 0.5, 1)
	if vp.Y < 500 then
		-- small phones: tuck the rewards card into the top-left corner so it never covers hearts, stamina or the thumbstick
		hudScale.Scale = 0.55
		hud.AnchorPoint, hud.Position = Vector2.new(0, 0), UDim2.fromOffset(10, 4)
		toastPhone = true
		toast.AnchorPoint, toast.Parent = Vector2.new(0.5, 1), gui
	else
		hudScale.Scale = math.clamp(vp.Y / 760, 0.72, 1)
		hud.AnchorPoint, hud.Position = Vector2.new(0, 0.5), UDim2.new(0, 14, 0.5, 0)
		toastPhone = false
		toast.AnchorPoint, toast.Parent = Vector2.new(0, 0), hud
	end
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitPanel)
fitPanel()

local refresh -- forward
local function openMenu(tab)
	dim.Visible, panel.Visible = true, true
	setTab(tab or "Lucky")
	panelScale.Scale *= 0.9
	TweenService:Create(panelScale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = panelScale.Scale / 0.9 }):Play()
	refresh()
end
local function closeMenu()
	dim.Visible, panel.Visible = false, false
end
closeBtn.Activated:Connect(closeMenu)
dim.Activated:Connect(closeMenu)
card.Activated:Connect(function()
	openMenu("Lucky")
end)
lockerBtn.Activated:Connect(function()
	openMenu("Locker")
end)
shopBtn.Activated:Connect(function()
	openMenu("Shop")
end)

---------------------------------------------------------------- settings (sound, view, blood, shake)
hud.Size = UDim2.fromOffset(196, 194)
local settingsBtn = button({ Text = "SETTINGS", Color = MINT, Size = UDim2.fromOffset(196, 32), Position = UDim2.fromOffset(0, 158) }, hud)
local sDim = make("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(20, 10, 30), BackgroundTransparency = 0.45, Visible = false, ZIndex = 40, Modal = true }, gui)
local sPanel = make("Frame", { Size = UDim2.fromOffset(340, 318), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = GRAPE, ZIndex = 41 }, sDim)
corner(sPanel, 18)
stroke(sPanel, WHITE, 4)
make("UIScale", {}, sPanel).Scale = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 520, 0.7, 1.2)
text({ Text = "SETTINGS", Size = UDim2.new(1, -40, 0, 40), Position = UDim2.fromOffset(20, 10), ZIndex = 42 }, sPanel)
local OPTIONS = {
	{ key = "SfxVolume", label = "SOUND", values = { 1, 0.75, 0.5, 0.25, 0 }, show = function(v) return math.floor(v * 100 + 0.5) .. "%" end, default = 1 },
	{ key = "Fov", label = "VIEW WIDTH", values = { 70, 80, 90, 60 }, show = function(v) return tostring(v) end, default = 70 },
	{ key = "CandyGore", label = "SPLATS", values = { false, true }, show = function(v) return v and "CANDY" or "RED" end, default = false },
	{ key = "NoShake", label = "SCREEN SHAKE", values = { false, true }, show = function(v) return v and "OFF" or "ON" end, default = false },
}
local function current(o)
	local v = player:GetAttribute(o.key)
	if v == nil then
		return o.default
	end
	return v
end
local function sendSettings()
	local t = {}
	for _, o in OPTIONS do
		t[o.key] = current(o)
	end
	remote:FireServer("Settings", t)
end
for i, o in OPTIONS do
	local y = 58 + (i - 1) * 52
	small({ Text = o.label, Size = UDim2.fromOffset(140, 40), Position = UDim2.fromOffset(20, y), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, ZIndex = 42 }, sPanel)
	local b, l = button({ Text = o.show(current(o)), Color = LEMON, Size = UDim2.fromOffset(150, 40), Position = UDim2.fromOffset(170, y) }, sPanel)
	b.ZIndex, l.ZIndex = 42, 43
	for _, d in b:GetChildren() do
		if d:IsA("GuiObject") then
			d.ZIndex = 43
		end
	end
	b.Activated:Connect(function()
		local idx = table.find(o.values, current(o)) or 0
		local v = o.values[idx % #o.values + 1]
		player:SetAttribute(o.key, v) -- feels instant; the server saves it and sets it back
		l.Text = o.show(v)
		if o.key == "Fov" then
			workspace.CurrentCamera.FieldOfView = v
		end
		sendSettings()
	end)
	player:GetAttributeChangedSignal(o.key):Connect(function()
		l.Text = o.show(current(o))
		if o.key == "Fov" then
			workspace.CurrentCamera.FieldOfView = current(o)
		end
	end)
end
local sDone, sDoneLabel = button({ Text = "DONE", Color = PINK, Size = UDim2.fromOffset(140, 40), Position = UDim2.new(0.5, -70, 1, -54) }, sPanel)
sDone.ZIndex, sDoneLabel.ZIndex = 42, 43
for _, d in sDone:GetChildren() do
	if d:IsA("GuiObject") then
		d.ZIndex = 43
	end
end
settingsBtn.Activated:Connect(function()
	sDim.Visible = true
end)
sDone.Activated:Connect(function()
	sDim.Visible = false
end)
if player:GetAttribute("Fov") then
	workspace.CurrentCamera.FieldOfView = player:GetAttribute("Fov")
end
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		if panel.Visible then
			closeMenu()
		else
			openMenu("Lucky")
		end
	end
end)

---------------------------------------------------------------- Lucky Block page
local lucky = pages.Lucky
local stage = make("Frame", { Size = UDim2.new(0, 250, 1, -24), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = rgb(52, 30, 78) }, lucky)
corner(stage, 12)
local bigBlock = luckyBlock(stage, UDim2.fromOffset(130, 130), UDim2.new(0.5, 0, 0, 92))
local openBtn, openLabel = button({ Text = "OPEN", Color = MINT, Size = UDim2.new(1, -32, 0, 48), Position = UDim2.new(0, 16, 1, -100) }, stage)
local stageNote = small({ Text = "", Size = UDim2.new(1, -24, 0, 34), Position = UDim2.new(0, 12, 1, -46), TextSize = 12 }, stage)

-- the reveal card sits on top of the block
local reveal = make("Frame", { Size = UDim2.new(1, -24, 0, 178), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = WHITE, Visible = false, ZIndex = 3 }, stage)
corner(reveal, 12)
local revealStroke = stroke(reveal, LEMON, 4)
local rRarity = text({ Text = "", Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 10), ZIndex = 3 }, reveal)
local rSwatch = make("Frame", { Size = UDim2.fromOffset(54, 54), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 38), BackgroundColor3 = PINK, ZIndex = 3 }, reveal)
corner(rSwatch, 27)
stroke(rSwatch, INK, 3)
local rName = text({ Text = "", Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 96), TextColor3 = INK, ZIndex = 3, NoStroke = true }, reveal)
local rInfo = small({ Text = "", Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 128), TextColor3 = rgb(90, 70, 110), TextSize = 12, ZIndex = 3 }, reveal)

local odds = make("Frame", { Size = UDim2.new(1, -286, 1, -24), Position = UDim2.fromOffset(274, 12), BackgroundTransparency = 1 }, lucky)
text({ Text = "WHAT'S INSIDE", Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Left }, odds)
local slotColors = { Boost = MINT, Gun = PINK, Bat = LEMON, Trail = SKY }
for i, slot in R.SlotOrder do
	local row = make("Frame", { Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 34 + (i - 1) * 40), BackgroundColor3 = rgb(52, 30, 78) }, odds)
	corner(row, 8)
	local dot = make("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(10, 10), BackgroundColor3 = slotColors[slot] }, row)
	corner(dot, 7)
	small({ Text = R.SlotNames[slot], Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(32, 0), TextXAlignment = Enum.TextXAlignment.Left }, row)
	text({ Text = ("%d%%"):format(math.floor(R.Odds(slot) + 0.5)), Size = UDim2.new(0, 60, 0, 22), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = slotColors[slot] }, row)
end
small({
	Text = "Earn a spin every 10 minutes you play, lobby or match. Friends in the server fill it 50% faster. First visit each day is a free spin.\n\nBoosts last 24 hours and work in the lobby only. Skins and trails are looks only: they never change damage. Already own it? It turns into a boost.",
	Size = UDim2.new(1, 0, 0, 150), Position = UDim2.fromOffset(0, 200), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 12, TextColor3 = rgb(200, 185, 220),
}, odds)

local rolling = false
openBtn.Activated:Connect(function()
	if rolling or my.spins < 1 then
		return
	end
	rolling = true
	reveal.Visible = false
	bigBlock.Visible = true
	remote:FireServer("Open")
	-- shake while we wait for the result
	task.spawn(function()
		local t0 = os.clock()
		while rolling and os.clock() - t0 < 4 do
			local k = math.min((os.clock() - t0) / 1.2, 1)
			bigBlock.Rotation = math.sin(os.clock() * (18 + k * 30)) * (4 + k * 10)
			bigBlock.Size = UDim2.fromOffset(130 + k * 16, 130 + k * 16)
			RunService.RenderStepped:Wait()
		end
	end)
end)

local function showReveal(result)
	task.wait(1.2) -- let the shake build up
	rolling = false
	bigBlock.Rotation = 0
	bigBlock.Size = UDim2.fromOffset(130, 130)
	local item = R.Items[result.key]
	local rarity = R.Rarity[item.Rarity]
	bigBlock.Visible = false
	reveal.Visible = true
	reveal.Size = UDim2.new(1, -24, 0, 20)
	TweenService:Create(reveal, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Size = UDim2.new(1, -24, 0, 178) }):Play()
	revealStroke.Color = rarity.Color
	rRarity.Text = item.Rarity:upper() .. "  " .. R.SlotNames[item.Slot]
	rRarity.TextColor3 = rarity.Color
	rSwatch.BackgroundColor3 = item.Color
	rName.Text = item.Name
	if item.Slot == "Boost" then
		rInfo.Text = item.Text .. ". Lasts 24 hours, lobby only."
	elseif result.duplicate then
		rInfo.Text = ("Already yours! Swapped for %s (24h)."):format(R.Items[result.swap].Name)
	else
		rInfo.Text = item.Slot == "Trail" and "New trail! Equip it in your locker." or "New skin! Equip it in your locker."
	end
end


---------------------------------------------------------------- Quests page: today's 3 goals, each worth a spin
local questPage = pages.Quests
text({ Text = "TODAY'S QUESTS", Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 12), TextXAlignment = Enum.TextXAlignment.Left }, questPage)
small({ Text = "Each one pays a free Lucky Block spin. New quests every day.", Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 44), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 12, TextColor3 = rgb(200, 185, 220) }, questPage)
local questRows = {}
for i = 1, 3 do
	local row = make("Frame", { Size = UDim2.new(1, -24, 0, 66), Position = UDim2.fromOffset(12, 72 + (i - 1) * 76), BackgroundColor3 = rgb(52, 30, 78) }, questPage)
	corner(row, 12)
	local name = text({ Text = "", Size = UDim2.new(1, -150, 0, 26), Position = UDim2.fromOffset(14, 8), TextXAlignment = Enum.TextXAlignment.Left }, row)
	local barBg = make("Frame", { Size = UDim2.new(1, -150, 0, 14), Position = UDim2.fromOffset(14, 42), BackgroundColor3 = rgb(25, 12, 38) }, row)
	corner(barBg, 7)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = MINT }, barBg)
	corner(fill, 7)
	local count = text({ Text = "", Size = UDim2.fromOffset(110, 30), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), TextXAlignment = Enum.TextXAlignment.Right }, row)
	questRows[i] = { row = row, name = name, fill = fill, count = count }
end
local function renderQuests()
	local list = my.quests or {}
	for i, r in questRows do
		local q = list[i]
		r.row.Visible = q ~= nil
		if q then
			r.name.Text = q.text
			r.fill.Size = UDim2.fromScale(math.clamp(q.p / q.goal, 0, 1), 1)
			r.fill.BackgroundColor3 = q.done and LEMON or MINT
			r.count.Text = q.done and "DONE +1" or ("%d / %d"):format(q.p, q.goal)
			r.count.TextColor3 = q.done and LEMON or WHITE
		end
	end
end

---------------------------------------------------------------- Locker page
local locker = pages.Locker
local boostTitle = text({ Text = "ACTIVE BOOSTS", Size = UDim2.new(0.5, 0, 0, 24), Position = UDim2.fromOffset(14, 10), TextXAlignment = Enum.TextXAlignment.Left }, locker)
local boostRow = make("Frame", { Size = UDim2.new(1, -28, 0, 60), Position = UDim2.fromOffset(14, 40), BackgroundTransparency = 1 }, locker)
make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 26), CellPadding = UDim2.fromOffset(8, 6) }, boostRow)
local collected = text({ Text = "", Size = UDim2.new(0.5, -14, 0, 24), Position = UDim2.new(0.5, 0, 0, 104), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = LEMON }, locker)
text({ Text = "SKINS & TRAILS", Size = UDim2.new(0.5, 0, 0, 24), Position = UDim2.fromOffset(14, 104), TextXAlignment = Enum.TextXAlignment.Left }, locker)
local grid = make("ScrollingFrame", { Size = UDim2.new(1, -20, 1, -144), Position = UDim2.fromOffset(10, 136), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = PINK, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, locker)
make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 66), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, grid)

local permKeys = {}
for key, item in R.Items do
	if item.Slot ~= "Boost" then
		table.insert(permKeys, key)
	end
end
local slotRank = { Gun = 1, Bat = 2, Trail = 3 }
table.sort(permKeys, function(a, b)
	local A, B = R.Items[a], R.Items[b]
	if A.Slot ~= B.Slot then
		return slotRank[A.Slot] < slotRank[B.Slot]
	end
	if A.Rarity ~= B.Rarity then
		return R.Rarity[A.Rarity].Order < R.Rarity[B.Rarity].Order
	end
	return A.Name < B.Name
end)
local cells = {}
for i, key in permKeys do
	local item = R.Items[key]
	local cell = make("TextButton", { Text = "", AutoButtonColor = false, LayoutOrder = i, BackgroundColor3 = rgb(52, 30, 78) }, grid)
	corner(cell, 10)
	local st = stroke(cell, R.Rarity[item.Rarity].Color, 2)
	local sw = make("Frame", { Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = item.Color }, cell)
	corner(sw, 15)
	stroke(sw, INK, 2)
	local name = small({ Text = item.Name, Size = UDim2.new(1, -46, 0, 32), Position = UDim2.fromOffset(42, 6), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 12 }, cell)
	local sub = small({ Text = R.SlotNames[item.Slot], Size = UDim2.new(1, -16, 0, 14), Position = UDim2.new(0, 8, 1, -22), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 10, TextColor3 = R.Rarity[item.Rarity].Color }, cell)
	cell.Activated:Connect(function()
		if table.find(my.owned, key) then
			remote:FireServer("Equip", key)
		end
	end)
	cells[key] = { cell = cell, stroke = st, swatch = sw, name = name, sub = sub }
end

---------------------------------------------------------------- Shop page
local shop = pages.Shop
local shopCards = {}
for i, key in R.ShopOrder do
	local info = R.Shop[key]
	local col, rowN = (i - 1) % 2, (i - 1) // 2
	local c = make("Frame", { Size = UDim2.new(0.5, -18, 0, 132), Position = UDim2.new(col * 0.5, col == 0 and 12 or 6, 0, 12 + rowN * 142), BackgroundColor3 = rgb(52, 30, 78) }, shop)
	corner(c, 12)
	stroke(c, key:sub(1, 4) == "Life" and rgb(255, 110, 130) or (key == "Remix" and rgb(190, 110, 255) or LEMON), 2)
	text({ Text = info.Title, Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Left }, c)
	local body = small({ Text = info.Text, Size = UDim2.new(1, -20, 0, 48), Position = UDim2.fromOffset(10, 36), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 12, TextColor3 = rgb(205, 190, 225) }, c)
	local buy, buyLabel = button({ Text = "R$ " .. info.Price, Color = MINT, Size = UDim2.fromOffset(118, 36), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -8) }, c)
	local note = small({ Text = "", Size = UDim2.new(1, -150, 0, 30), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 11, TextColor3 = LEMON }, c)
	buy.Activated:Connect(function()
		if key == "Remix" and my.passes.Remix then
			return
		end
		if info.Kind == "Pass" and my.passes[key] then
			return
		end
		remote:FireServer("Buy", key)
	end)
	shopCards[key] = { card = c, buy = buy, label = buyLabel, note = note, body = body }
end
-- remix picker lives on the remix card once you own it
local remixRow = make("Frame", { Size = UDim2.new(1, -20, 0, 30), Position = UDim2.new(0, 10, 1, -44), BackgroundTransparency = 1, Visible = false }, shopCards.Remix.card)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, remixRow)
local remixButtons = {}
for _, rm in R.Remixes do
	local b, l = button({ Text = rm.Name, Color = rm.Color, Size = UDim2.fromOffset(84, 30), Radius = 8 }, remixRow)
	l.TextScaled, l.TextSize = false, 12
	b.Activated:Connect(function()
		remote:FireServer("Remix", my.remix ~= rm.Key and rm.Key or nil)
	end)
	remixButtons[rm.Key] = { button = b, label = l, color = rm.Color, name = rm.Name }
end
small({ Text = "Skins, boosts and remixes never change damage. Extra lives only bring you back in.", Size = UDim2.new(1, -24, 0, 18), Position = UDim2.new(0, 12, 1, -24), TextSize = 11, TextColor3 = rgb(180, 165, 205) }, shop)

---------------------------------------------------------------- comeback / down card
local down = make("Frame", { Size = UDim2.fromOffset(340, 112), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.56, 0), BackgroundColor3 = GRAPE, Visible = false, ZIndex = 4 }, gui)
corner(down, 16)
stroke(down, rgb(255, 110, 130), 3)
local downTitle = text({ Text = "", Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 10), ZIndex = 4 }, down)
local downText = small({ Text = "", Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 42), ZIndex = 4 }, down)
local downBtn, downBtnLabel = button({ Text = "", Color = MINT, Size = UDim2.fromOffset(200, 36), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10) }, down)
downBtn.ZIndex = 4
downBtn.Modal = true
local downAction
downBtn.Activated:Connect(function()
	if downAction then
		downAction()
	end
end)
local function hideDown()
	down.Visible = false
	downAction = nil
end
player.CharacterAdded:Connect(hideDown)
state:GetAttributeChangedSignal("Phase"):Connect(function()
	if state:GetAttribute("Phase") ~= "Playing" then
		hideDown()
	end
end)

---------------------------------------------------------------- refresh
refresh = function()
	spinsBig.Text = tostring(my.spins)
	spinsWord.Text = my.spins == 1 and "SPIN READY" or "SPINS READY"
	friendChip.Visible = my.friend == true
	glow.BackgroundTransparency = my.spins > 0 and 0.55 or 1
	openLabel.Text = my.spins > 0 and ("OPEN  (%d)"):format(my.spins) or "NO SPINS YET"
	openBtn.BackgroundColor3 = my.spins > 0 and MINT or rgb(120, 110, 135)
	-- boosts
	for _, c in boostRow:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local any = false
	for key, ends in my.boosts do
		any = true
		local item = R.Items[key]
		local chip = make("Frame", { BackgroundColor3 = item.Color }, boostRow)
		corner(chip, 13)
		stroke(chip, INK, 2)
		small({ Name = "T", Text = ("%s  %s"):format(item.Name, fmtTime(ends - serverNow())), Size = UDim2.fromScale(1, 1), TextSize = 10, TextColor3 = INK }, chip)
		chip:SetAttribute("Ends", ends)
		chip:SetAttribute("Item", item.Name)
	end
	if not any then
		local none = make("Frame", { BackgroundTransparency = 1 }, boostRow)
		small({ Text = "None yet. Open a Lucky Block!", Size = UDim2.fromOffset(260, 26), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(180, 165, 205) }, none)
	end
	-- locker
	local have = 0
	for key, c in cells do
		local item = R.Items[key]
		local owned = table.find(my.owned, key) ~= nil
		local on = my.equip[item.Slot] == key
		have += owned and 1 or 0
		c.swatch.BackgroundColor3 = owned and item.Color or rgb(80, 70, 95)
		c.name.Text = owned and item.Name or "???"
		c.sub.Text = on and "EQUIPPED" or (owned and "click to equip" or item.Rarity:upper())
		c.sub.TextColor3 = on and MINT or R.Rarity[item.Rarity].Color
		c.cell.BackgroundColor3 = on and rgb(70, 50, 105) or rgb(52, 30, 78)
		c.stroke.Thickness = on and 3 or 2
		c.stroke.Transparency = owned and 0 or 0.6
	end
	collected.Text = ("%d / %d collected"):format(have, #permKeys)
	-- shop
	for key, s in shopCards do
		local info = R.Shop[key]
		if info.Kind == "Pass" and my.passes[key] then
			s.label.Text = "OWNED"
			s.buy.BackgroundColor3 = rgb(120, 110, 135)
		elseif STUDIO then
			s.label.Text = "TEST BUY"
			s.buy.BackgroundColor3 = MINT
		elseif info.Id == 0 then
			s.label.Text = "SOON"
			s.buy.BackgroundColor3 = rgb(120, 110, 135)
		else
			s.label.Text = "R$ " .. info.Price
			s.buy.BackgroundColor3 = MINT
		end
		if info.Kind == "Product" then
			s.note.Text = ("You have %d %s"):format(my.lives, my.lives == 1 and "life" or "lives")
		elseif STUDIO and not my.passes[key] then
			s.note.Text = ("R$ %d when live"):format(info.Price)
		else
			s.note.Text = ""
		end
	end
	local remixOwned = my.passes.Remix == true
	remixRow.Visible = remixOwned
	shopCards.Remix.buy.Visible = not remixOwned
	shopCards.Remix.body.Size = UDim2.new(1, -20, 0, remixOwned and 40 or 48)
	for key, b in remixButtons do
		local on = my.remix == key
		b.button.BackgroundColor3 = on and b.color or rgb(80, 60, 110)
		b.button.UIStroke.Color = on and WHITE or INK
	end
	-- stage note
	stageNote.Text = my.streak > 1 and ("Day %d streak. Come back tomorrow for another free spin!"):format(my.streak) or "Come back tomorrow for a free daily spin!"
end

---------------------------------------------------------------- lobby boosts (only while in the tower)
local function inLobby()
	return state:GetAttribute("Phase") == "Lobby"
end
local airJumps = 0
UserInputService.JumpRequest:Connect(function()
	if not (inLobby() and player:GetAttribute("BoostDoubleJump")) then
		return
	end
	local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (h and root) or h.FloorMaterial ~= Enum.Material.Air or airJumps >= 1 then
		return
	end
	airJumps += 1
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * workspace.Gravity * math.max(h.JumpHeight, 7.2)), v.Z)
	h:ChangeState(Enum.HumanoidStateType.Jumping)
end)

RunService.Heartbeat:Connect(function()
	local character = player.Character
	local h = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (h and root) then
		return
	end
	if h.FloorMaterial ~= Enum.Material.Air then
		airJumps = 0
	end
	if not inLobby() then
		return
	end
	-- glide: hold jump while falling
	if player:GetAttribute("BoostGlider") and h.FloorMaterial == Enum.Material.Air and (UserInputService:IsKeyDown(Enum.KeyCode.Space) or h.Jump) then
		local v = root.AssemblyLinearVelocity
		if v.Y < -9 then
			root.AssemblyLinearVelocity = Vector3.new(v.X, -9, v.Z)
		end
	end
	-- sugar shoes
	local want = player:GetAttribute("BoostSpeedy") and 27 or 20
	if math.abs(h.WalkSpeed - want) > 0.1 and (h.WalkSpeed == 20 or h.WalkSpeed == 27) then
		h.WalkSpeed = want
	end
end)

---------------------------------------------------------------- server messages
remote.OnClientEvent:Connect(function(kind, a, b)
	if kind == "State" then
		my = a
		clockOffset = a.serverTime - os.time()
		refresh()
		renderQuests()
	elseif kind == "Rolled" then
		task.spawn(showReveal, a)
	elseif kind == "Toast" then
		showToast(a)
	elseif kind == "Bought" then
		local info = R.Shop[a]
		showToast(info.Title .. (STUDIO and " added (Studio test, no Robux)" or " unlocked. Thank you!"))
		if info.Kind == "Product" and down.Visible and state:GetAttribute("Phase") == "Playing" then
			remote:FireServer("UseLife")
			hideDown()
		end
	elseif kind == "Comeback" then
		down.Visible = true
		downBtn.Visible = false
		down.Size = UDim2.fromOffset(340, 72)
		downTitle.Text = "EXTRA LIFE!"
		local left = a
		task.spawn(function()
			while left > 0 and down.Visible and downTitle.Text == "EXTRA LIFE!" do
				downText.Text = ("Back in %d...   (%d %s left)"):format(left, b, b == 1 and "life" or "lives")
				task.wait(1)
				left -= 1
			end
		end)
	elseif kind == "Down" then
		down.Size = UDim2.fromOffset(340, 112)
		down.Visible = true
		downBtn.Visible = true
		downTitle.Text = "YOU'RE DOWN!"
		if b then
			downText.Text = "No more comebacks this match. Friends bring you back next round."
			downBtn.Visible = false
			down.Size = UDim2.fromOffset(340, 72)
		elseif a > 0 then
			downText.Text = ("Use an Extra Life? (%d left)"):format(a)
			downBtnLabel.Text = "GET BACK IN"
			downAction = function()
				remote:FireServer("UseLife")
				hideDown()
			end
		else
			downText.Text = "Jump back in now, or wait for the next round."
			local info = R.Shop.Life1
			downBtnLabel.Text = STUDIO and "EXTRA LIFE (TEST)" or (info.Id == 0 and "SPECTATE" or ("EXTRA LIFE  R$ " .. info.Price))
			downAction = function()
				if not STUDIO and info.Id == 0 then
					hideDown()
				else
					remote:FireServer("Buy", "Life1")
				end
			end
		end
	end
end)

-- ticking text: next spin and boost timers
task.spawn(function()
	while true do
		local p = my.progress or 0
		local mul = my.friend and R.FRIEND_BONUS or 1
		barFill.Size = UDim2.fromScale(math.clamp(p, 0, 1), 1)
		nextLabel.Text = "next spin  " .. fmtTime((1 - p) * R.SPIN_EVERY / mul)
		my.progress = p + 1 / R.SPIN_EVERY * mul
		for _, chip in boostRow:GetChildren() do
			if chip:IsA("Frame") and chip:GetAttribute("Ends") then
				chip.T.Text = ("%s  %s"):format(chip:GetAttribute("Item"), fmtTime(chip:GetAttribute("Ends") - serverNow()))
			end
		end
		task.wait(1)
	end
end)

-- the Lucky Station in the tower opens the menu, and its block turns slowly
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
	if prompt.Name == "LuckyPrompt" then
		openMenu("Lucky")
	end
end)
task.spawn(function()
	local lobby = workspace:WaitForChild("Lobby", 30)
	local block = lobby and lobby:WaitForChild("Lucky Block", 10)
	if not block then
		return
	end
	local home = block.CFrame
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		block.CFrame = home * CFrame.new(0, math.sin(t * 2) * 0.5, 0) * CFrame.Angles(0, t * 0.8, 0)
	end)
end)

refresh()
remote:FireServer("Hello")
