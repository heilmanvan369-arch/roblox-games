-- ChaosClient (LocalScript): round HUD, lucky reveal, perk cards, kill pops, scare effects, grapple.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local Feel = require(ReplicatedStorage:WaitForChild("ChaosFeel"))
local state = ReplicatedStorage:WaitForChild("GameState")
local remote = ReplicatedStorage:WaitForChild("ChaosRemote")
local perkRemote = ReplicatedStorage:WaitForChild("PerkPick")
local grappleRemote = ReplicatedStorage:WaitForChild("GrappleFire")
local player = Players.LocalPlayer
local rgb = Color3.fromRGB

local gui = Instance.new("ScreenGui")
gui.Name = "ChaosUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent or gui
	return o
end
local function round(o, r) make("UICorner", { CornerRadius = UDim.new(0, r or 16) }, o) end
local function text(props, parent)
	local base = { BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextColor3 = Color3.new(1, 1, 1), TextScaled = true }
	for k, v in props do base[k] = v end
	local l = make("TextLabel", base, parent)
	make("UIStroke", { Thickness = 2, Color = rgb(70, 30, 90) }, l)
	return l
end

-- round badge, top right
local badge = make("Frame", { Size = UDim2.fromOffset(190, 74), Position = UDim2.new(1, -204, 0, 112), BackgroundColor3 = rgb(255, 150, 200), Visible = false })
round(badge, 20)
make("UIStroke", { Thickness = 4, Color = Color3.new(1, 1, 1) }, badge)
local badgeTop = text({ Size = UDim2.new(1, -20, 0.5, -4), Position = UDim2.fromOffset(10, 4) }, badge)
local badgeLow = text({ Size = UDim2.new(1, -20, 0.5, -8), Position = UDim2.new(0, 10, 0.5, 2) }, badge)
local function refresh()
	local level = Config.Levels[state:GetAttribute("ChaosLevel") or 1]
	badge.Visible = state:GetAttribute("Phase") == "Playing"
	badge.BackgroundColor3 = level.Color
	badgeTop.Text = level.Name
	local slots = state:GetAttribute("SlotsLeft")
	badgeLow.Text = slots and ("SEATS LEFT: " .. slots) or (state:GetAttribute("Rounds") == 0 and ("ROUND %d / ENDLESS"):format(state:GetAttribute("Round") or 0) or ("ROUND %d / %d"):format(state:GetAttribute("Round") or 0, state:GetAttribute("Rounds") or 0))
end
state.AttributeChanged:Connect(refresh)
refresh()

-- big reveal banner
local banner = make("Frame", { Size = UDim2.fromOffset(0, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), BackgroundColor3 = rgb(255, 214, 80), Visible = false, ClipsDescendants = true })
round(banner, 28)
make("UIStroke", { Thickness = 6, Color = Color3.new(1, 1, 1) }, banner)
local bTitle = text({ Size = UDim2.new(1, -40, 0.55, 0), Position = UDim2.new(0, 20, 0.06, 0) }, banner)
local bText = text({ Size = UDim2.new(1, -40, 0.28, 0), Position = UDim2.new(0, 20, 0.64, 0) }, banner)
local token = 0
local function showBanner(title, sub, color, hold)
	token += 1
	local mine = token
	banner.BackgroundColor3 = color
	bTitle.Text, bText.Text = title, sub
	banner.Visible = true
	banner.Size = UDim2.fromOffset(0, 0)
	local w = math.min(620, workspace.CurrentCamera.ViewportSize.X * 0.8)
	TweenService:Create(banner, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(w, 150) }):Play()
	task.delay(hold, function()
		if mine == token then
			TweenService:Create(banner, TweenInfo.new(0.2), { Size = UDim2.fromOffset(0, 0) }):Play()
			task.wait(0.2)
			if mine == token then banner.Visible = false end
		end
	end)
end


-- end-of-match scoreboard under the result banner
local boardFrame
local function showBoard(list)
	if boardFrame then
		boardFrame:Destroy()
	end
	local vp = workspace.CurrentCamera.ViewportSize
	local small = vp.Y < 500
	local rowH = small and 24 or 32
	local top = vp.Y * 0.35 + 84
	local fit = math.max(1, math.floor((vp.Y - top - 12 - rowH) / rowH))
	local count = math.min(#list, fit, 8)
	local w = math.min(520, vp.X * 0.8)
	boardFrame = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(vp.X / 2, top), Size = UDim2.fromOffset(w, rowH * (count + 1) + 10), BackgroundColor3 = rgb(40, 20, 60), BackgroundTransparency = 0.15 })
	round(boardFrame, 14)
	make("UIStroke", { Thickness = 3, Color = Color3.new(1, 1, 1) }, boardFrame)
	local cols = { { "PLAYER", 0.04, 0.48, Enum.TextXAlignment.Left }, { "KOs", 0.54, 0.12 }, { "HEADSHOTS", 0.68, 0.16 }, { "", 0.86, 0.12 } }
	local function row(i, values, color)
		for c, col in cols do
			local cell = text({ Text = values[c], TextColor3 = color, Size = UDim2.new(col[3], 0, 0, rowH - 6), Position = UDim2.new(col[2], 0, 0, 5 + (i * rowH) + 3), TextXAlignment = col[4] or Enum.TextXAlignment.Center }, boardFrame)
			if i == 0 then
				make("UITextSizeConstraint", { MaxTextSize = math.floor(rowH * 0.5) }, cell) -- even header sizes
			end
		end
	end
	row(0, { "PLAYER", "KOs", "HEADSHOTS", "" }, rgb(200, 180, 255))
	local best = 0
	for _, e in list do
		best = math.max(best, e.k)
	end
	for i = 1, count do
		local e = list[i]
		local me = e.id == player.UserId
		if me then
			make("Frame", { Size = UDim2.new(1, -8, 0, rowH), Position = UDim2.fromOffset(4, 5 + i * rowH), BackgroundColor3 = rgb(255, 214, 80), BackgroundTransparency = 0.75 }, boardFrame)
		end
		local name = (best > 0 and e.k == best and "\u{2605} " or "") .. e.n
		row(i, { name, tostring(e.k), tostring(e.h), e.e and "ESCAPED" or "" }, e.e and rgb(140, 255, 170) or Color3.new(1, 1, 1))
	end
	local mine = boardFrame
	task.delay(7.5, function()
		if boardFrame == mine then
			boardFrame:Destroy()
			boardFrame = nil
		end
	end)
end

-- perk cards
local perkFrame = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(45, 20, 60), BackgroundTransparency = 0.45, Visible = false })
text({ Text = "PICK A PERK!", Size = UDim2.new(0.6, 0, 0, 56), Position = UDim2.new(0.2, 0, 0.22, 0) }, perkFrame)
local row = make("Frame", { Size = UDim2.new(0.9, 0, 0, 270), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), BackgroundTransparency = 1 }, perkFrame)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 18) }, row)
local offered = {}
local function pickPerk(key)
	perkRemote:FireServer(key)
	Feel.sound("Ding", 0.7, 1.3)
	perkFrame.Visible = false
end
local function showPerks(keys)
	for _, c in row:GetChildren() do if c:IsA("GuiButton") then c:Destroy() end end
	for n, key in keys do
		local perk = Config.Perks[key]
		local card = make("TextButton", { Name = key, Text = "", Size = UDim2.new(0.28, 0, 1, 0), BackgroundColor3 = perk.Color }, row)
		make("UISizeConstraint", { MaxSize = Vector2.new(210, 270) }, card)
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), rgb(205, 190, 225)) }, card)
		round(card, 24)
		make("UIStroke", { Thickness = 5, Color = Color3.new(1, 1, 1), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
		text({ Text = perk.Icon, Size = UDim2.new(1, 0, 0.38, 0), Position = UDim2.fromScale(0, 0.06) }, card)
		text({ Text = perk.Title, Size = UDim2.new(0.9, 0, 0.16, 0), Position = UDim2.fromScale(0.05, 0.48) }, card)
		text({ Text = perk.Text, Size = UDim2.new(0.84, 0, 0.26, 0), Position = UDim2.fromScale(0.08, 0.68) }, card)
		text({ Text = tostring(n), Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(12, 10) }, card)
		card.Activated:Connect(function()
			pickPerk(key)
		end)
	end
	offered = keys
	perkFrame.Visible = true
end
-- number keys 1, 2, 3 pick a card too
game:GetService("UserInputService").InputBegan:Connect(function(input)
	local n = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3 })[input.KeyCode]
	if n and perkFrame.Visible and offered[n] then
		pickPerk(offered[n])
	end
end)

-- kill pop
local pop = text({ Size = UDim2.fromOffset(160, 34), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), TextTransparency = 1 })
local popStroke = pop:FindFirstChildOfClass("UIStroke")
popStroke.Transparency = 1
local cross = make("Frame", { Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1) })
round(cross, 3)

-- hitmarker: four little ticks around the crosshair when your shot connects
local marker = make("Frame", { Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Visible = false })
local markerScale = make("UIScale", {}, marker)
local ticks = {}
for i = 0, 3 do
	local a = math.rad(45 + i * 90)
	local t = make("Frame", { Size = UDim2.fromOffset(11, 3), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.cos(a) * 12, 0.5, math.sin(a) * 12), Rotation = math.deg(a), BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1) }, marker)
	make("UIStroke", { Thickness = 1, Color = rgb(30, 10, 30), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, t)
	table.insert(ticks, t)
end
local markerToken, lastTick = 0, 0
ReplicatedStorage:WaitForChild("GunFx").OnClientEvent:Connect(function(kind, _, headshot, killed)
	if kind ~= "Hit" then
		return
	end
	markerToken += 1
	local mine = markerToken
	local color = killed and rgb(255, 60, 70) or headshot and rgb(255, 215, 90) or Color3.new(1, 1, 1)
	for _, t in ticks do
		t.BackgroundColor3 = color
		t.BackgroundTransparency = 0
	end
	marker.Visible = true
	markerScale.Scale = killed and 1.5 or 1.15
	TweenService:Create(markerScale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	if os.clock() - lastTick > 0.05 then -- shotgun pellets: one tick, not nine
		lastTick = os.clock()
		Feel.sound("Ding", killed and 0.45 or 0.3, killed and 1.25 or headshot and 2.3 or 1.9)
	end
	task.delay(killed and 0.35 or 0.2, function()
		if mine == markerToken then
			for _, t in ticks do
				TweenService:Create(t, TweenInfo.new(0.12), { BackgroundTransparency = 1 }):Play()
			end
		end
	end)
end)

-- damage direction: a red arc around the screen centre pointing at whatever just hurt you
local hurtArc = make("ImageLabel", { Size = UDim2.fromOffset(260, 260), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ImageTransparency = 1, Image = "" })
local arcBar = make("Frame", { Size = UDim2.fromOffset(90, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), BackgroundColor3 = rgb(255, 40, 60), BackgroundTransparency = 1, BorderSizePixel = 0 }, hurtArc)
round(arcBar, 5)
local function watchHealth(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(h)
		local drop = last - h
		last = h
		if drop <= 0 or h <= 0 then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
		local best, bd
		for _, m in workspace.Minions:GetChildren() do
			local r = m:FindFirstChild("HumanoidRootPart")
			if r then
				local d = (r.Position - root.Position).Magnitude
				if d < 25 and (not bd or d < bd) then
					best, bd = r, d
				end
			end
		end
		if not best then
			return
		end
		local cam = workspace.CurrentCamera.CFrame
		local rel = cam:PointToObjectSpace(best.Position)
		local angle = math.deg(math.atan2(rel.X, -rel.Z)) -- 0 = in front, 90 = to the right
		hurtArc.Rotation = angle
		arcBar.BackgroundTransparency = 0.1
		TweenService:Create(arcBar, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
	end)
end
player.CharacterAdded:Connect(watchHealth)
if player.Character then
	task.spawn(watchHealth, player.Character)
end

ReplicatedStorage:WaitForChild("DestructFx").OnClientEvent:Connect(function(kind, position, normal, color, size)
	require(ReplicatedStorage:WaitForChild("ChaosFeel")).destruct(kind, position, normal, color, size)
end)

remote.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "Lucky" then
		Feel.sound("Ding", 0.8, c and 0.8 or 1.1)
		showBanner(a, b, c and rgb(255, 110, 150) or rgb(150, 120, 255), 3.2)
	elseif kind == "Wave" then
		Feel.sound("Growl", 0.8, 0.55)
		showBanner(("WAVE %d"):format(a), ("%d minions are hunting you"):format(b), rgb(190, 60, 120), 1.6)
	elseif kind == "Perks" then
		showPerks(a)
	elseif kind == "PerksDone" then
		perkFrame.Visible = false
	elseif kind == "Escaped" then
		showBanner("YOU ESCAPED!", "Watch your friends try to get out", rgb(110, 220, 150), 4)
	elseif kind == "Results" then
		local anyOut = false
		if typeof(b) == "table" then
			for _, e in b do
				anyOut = anyOut or e.e
			end
		end
		showBanner(a and (anyOut and "ESCAPE COMPLETE!" or "YOU SURVIVED!") or "GAME OVER", ("%d takedowns"):format(player:GetAttribute("Kills") or 0), a and rgb(110, 220, 150) or rgb(150, 60, 110), 7)
		if typeof(b) == "table" then
			showBoard(b)
		end
	elseif kind == "Kill" then
		Feel.sound("Ding", 0.5, a and 0.7 or 1.6)
		pop.Text = a and "ELITE DOWN!" or "SPLAT!"
		pop.TextColor3 = a and rgb(255, 215, 90) or rgb(255, 150, 210)
		pop.TextTransparency, popStroke.Transparency, pop.Position = 0, 0, UDim2.fromScale(0.5, 0.6)
		TweenService:Create(pop, TweenInfo.new(0.7), { TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.54) }):Play()
		TweenService:Create(popStroke, TweenInfo.new(0.7), { Transparency = 1 }):Play()
	elseif kind == "Zip" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and typeof(a) == "Vector3" then
			local t = 0.6
			local d = a + Vector3.new(0, 3, 0) - root.Position
			root.AssemblyLinearVelocity = d / t + Vector3.new(0, workspace.Gravity * t / 2, 0)
		end
	end
end)

-- scare: heartbeat and red-violet edge that get stronger as a hunting minion closes in
local edge = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(120, 0, 60), BackgroundTransparency = 1, ZIndex = 0 })
local scare = make("ColorCorrectionEffect", { Name = "ScareFx" }, Lighting)
local nextBeat, level = 0, 0
RunService.Heartbeat:Connect(function(dt)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local nearest = math.huge
	if root then
		for _, m in workspace.Minions:GetChildren() do
			local r = m:FindFirstChild("HumanoidRootPart")
			local h = m:FindFirstChildOfClass("Humanoid")
			if r and h and h.Health > 0 and (m:GetAttribute("Alert") or 0) >= 2 then
				nearest = math.min(nearest, (r.Position - root.Position).Magnitude)
			end
		end
	end
	local want = math.clamp(1 - nearest / 45, 0, 1)
	level += (want - level) * math.min(1, dt * 4)
	edge.BackgroundTransparency = 1 - level * 0.16
	scare.Contrast = level * 0.12
	cross.Visible = player.Character ~= nil and player.Character:FindFirstChildOfClass("Tool") ~= nil
	if level > 0.1 and os.clock() > nextBeat then
		nextBeat = os.clock() + 1.1 - level * 0.7
		Feel.sound("Beat", 0.25 + level * 0.5, 0.55)
	end
end)

-- grapple tool
local function hook(tool)
	if tool:IsA("Tool") and tool:GetAttribute("Grapple") and not tool:GetAttribute("Hooked") then
		tool:SetAttribute("Hooked", true)
		tool.Activated:Connect(function()
			local cam = workspace.CurrentCamera
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { player.Character }
			local hit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 65, params)
			if hit then grappleRemote:FireServer(hit.Position) end
		end)
	end
end
local function onCharacter(c)
	c.ChildAdded:Connect(hook)
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then onCharacter(player.Character) end

-- lobby tips + control hints that match how you play (keyboard, controller or touch)
local UserInputService = game:GetService("UserInputService")
local TIPS = {
	KeyboardAndMouse = {
		"SHIFT to sprint, CTRL to sneak, F to kick, C crouch, Z go prone",
		"Caught by a minion? Mash the key on screen to break free",
		"Bigger rounds go through walls: a .308 punches through brick",
		"Bump the WATER PILL in a match: it grows you a free gun",
		"B opens your Lucky Block spins, locker and shop",
	},
	Gamepad = {
		"L2 to sprint, R3 to sneak, X to kick",
		"Caught by a minion? Mash the button on screen to break free",
		"Bigger rounds go through walls: a .308 punches through brick",
		"Bump the WATER PILL in a match: it grows you a free gun",
	},
	Touch = {
		"Tap SPRINT to run, WALK to sneak, KICK to kick",
		"Caught by a minion? Tap the big key on screen fast to break free",
		"Bigger rounds go through walls: a .308 punches through brick",
		"Bump the WATER PILL in a match: it grows you a free gun",
	},
}
local function inputKind()
	local p = UserInputService.PreferredInput
	if p == Enum.PreferredInput.Touch then
		return "Touch"
	elseif p == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	end
	return "KeyboardAndMouse"
end
local tip = text({ Size = UDim2.fromOffset(560, 26), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 118), TextTransparency = 1, TextScaled = true })
local tipStroke = tip:FindFirstChildOfClass("UIStroke")
local function fixHint()
	local hints = {
		KeyboardAndMouse = "STAMINA   SHIFT sprint  /  CTRL walk  /  F kick",
		Gamepad = "STAMINA   L2 sprint  /  R3 walk  /  X kick",
		Touch = "STAMINA",
	}
	for _, d in player.PlayerGui:GetDescendants() do
		if d:IsA("TextLabel") and d.Text:sub(1, 7) == "STAMINA" then
			d.Text = hints[inputKind()]
		end
	end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fixHint)
task.delay(3, fixHint)
task.spawn(function()
	local i = 0
	while true do
		if state:GetAttribute("Phase") == "Lobby" then
			local list = TIPS[inputKind()]
			i = i % #list + 1
			tip.Text = "TIP: " .. list[i]
			tip.Size = UDim2.fromOffset(math.min(560, workspace.CurrentCamera.ViewportSize.X * 0.4), 26)
			TweenService:Create(tip, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
			TweenService:Create(tipStroke, TweenInfo.new(0.4), { Transparency = 0 }):Play()
			task.wait(6)
			TweenService:Create(tip, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			TweenService:Create(tipStroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			task.wait(0.6)
		else
			tip.TextTransparency, tipStroke.Transparency = 1, 1
			task.wait(1)
		end
	end
end)

local soonLayout -- set by the touch layout below
-- touch FIRE button: shows while a gun is out on a touch screen; hold to keep firing
local fireBtn = make("TextButton", { Name = "Fire", Text = "", AutoButtonColor = true, BackgroundColor3 = rgb(255, 90, 110), Size = UDim2.fromOffset(62, 62), Visible = false })
round(fireBtn, 999)
make("UIStroke", { Thickness = 3, Color = Color3.new(1, 1, 1), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, fireBtn)
text({ Text = "FIRE", Size = UDim2.fromScale(0.8, 0.5), Position = UDim2.fromScale(0.1, 0.25) }, fireBtn)
local firing = false
local function heldGun()
	local c = player.Character
	local t = c and c:FindFirstChildOfClass("Tool")
	return t and t:GetAttribute("MinionGun") and t or nil
end
fireBtn.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	firing = true
	task.spawn(function()
		while firing do
			local gun = heldGun()
			if not gun then
				break
			end
			gun:Activate()
			task.wait(0.15)
		end
	end)
end)
fireBtn.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		firing = false
	end
end)
task.spawn(function()
	while true do
		local show = UserInputService.PreferredInput == Enum.PreferredInput.Touch and heldGun() ~= nil
		if fireBtn.Visible ~= show then
			fireBtn.Visible = show
			if not show then
				firing = false
			end
			if soonLayout then
				soonLayout()
			end
		end
		task.wait(0.25)
	end
end)

-- touch layout: every action button sits in two neat rings around the jump button,
-- most-used closest to your thumb. Rebuilt whenever buttons appear or the screen changes.
local ORDER = { "FIRE", "KICK", "PUNCH", "RELOAD", "SHOVE", "SPRINT", "CROUCH", "WALK", "JOG", "PRONE", "LIGHT" }
-- grid offsets from the jump button, in button pitches (x left, y up), kept clear of the top tip line
local SLOTS = { { -1.3, 0.15 }, { -2.4, 0.15 }, { 0, -1.3 }, { -1.15, -1.05 }, { -2.3, -0.95 }, { -3.45, -0.2 }, { 0, -2.35 }, { -1.15, -2.15 }, { -3.45, -1.25 }, { -4.55, -0.6 } }
local function titleOf(b)
	local t = b:FindFirstChild("ActionTitle")
	if t and t:IsA("TextLabel") then
		return t.Text
	end
	if b.Name == "Punch" or b.Name == "Shove" or b.Name == "Fire" then
		return b.Name:upper()
	end
	return nil
end
local laying = false
local function layout()
	if laying or UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		return
	end
	laying = true
	local pg = player:FindFirstChild("PlayerGui")
	local touch = pg and pg:FindFirstChild("TouchGui")
	local jump = touch and touch:FindFirstChild("JumpButton", true)
	if not jump or not jump.Visible then
		laying = false
		return
	end
	local center = jump.AbsolutePosition + jump.AbsoluteSize / 2
	local small = workspace.CurrentCamera.ViewportSize.Y < 500
	local size = small and 50 or 62
	local pitch = small and 56 or 70
	local buttons = {}
	local cas = pg:FindFirstChild("ContextActionGui")
	if cas then
		for _, b in cas:GetDescendants() do
			if b:IsA("GuiButton") and titleOf(b) then
				table.insert(buttons, b)
			end
		end
	end
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") and g.Name ~= "ContextActionGui" then
			for _, b in g:GetChildren() do
				if b:IsA("TextButton") and (b.Name == "Punch" or b.Name == "Shove" or b.Name == "Fire") then
					table.insert(buttons, b)
					local l = b:FindFirstChildOfClass("TextLabel")
					if l then
						l.Text = b.Name:upper()
					end
				end
			end
		end
	end
	table.sort(buttons, function(x, y)
		return (table.find(ORDER, titleOf(x)) or 99) < (table.find(ORDER, titleOf(y)) or 99)
	end)
	local slot = 0
	for _, b in buttons do
		if b.Visible then
			slot += 1
			local s = SLOTS[slot]
			if s then
				local want = center + Vector2.new(s[1], s[2]) * pitch
				local t = b:FindFirstChild("ActionTitle")
				if t and t:IsA("TextLabel") then
					t.TextScaled = true
					t.Size = UDim2.fromScale(0.86, 0.86)
					t.AnchorPoint, t.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
				end
				local parentAbs = b.Parent:IsA("GuiObject") and b.Parent.AbsolutePosition or Vector2.zero
				b.AnchorPoint = Vector2.new(0.5, 0.5)
				b.Size = UDim2.fromOffset(size, size)
				if b.Name == "Fire" then
					b.Size = UDim2.fromOffset(size * 1.25, size * 1.25) -- the main thumb button is a bit bigger
				end
				-- both guis may sit under the top bar differently: correct by the gui's own inset
				local inset = Vector2.zero
				local sg = b:FindFirstAncestorOfClass("ScreenGui")
				if sg and touch and sg.IgnoreGuiInset ~= touch.IgnoreGuiInset then
					local gi = game:GetService("GuiService"):GetGuiInset()
					inset = touch.IgnoreGuiInset and gi or -gi
				end
				local pos = want - parentAbs - inset
				b.Position = UDim2.fromOffset(pos.X, pos.Y)
			end
		end
	end
	laying = false
end
local pending = false
local function soon()
	if pending then
		return
	end
	pending = true
	task.delay(0.15, function()
		pending = false
		layout()
	end)
end
soonLayout = soon
player:WaitForChild("PlayerGui").DescendantAdded:Connect(function(d)
	if d:IsA("GuiButton") or d.Name == "ActionTitle" then
		soon()
	end
end)
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(soon)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(soon)
player.CharacterAdded:Connect(function()
	task.delay(1, soon)
end)
task.delay(2, soon)

-- small touch screens: lift hearts, stamina and ammo off the thumbstick and jump button
local HUD_MOVES = {
	-- match by original position offsets; on touch they stack under the rewards card (number = pixels below it)
	{ test = function(o) return o:IsA("TextLabel") and o.Position == UDim2.new(0, 12, 1, -100) end, phone = 0 },
	{ test = function(o) return o:IsA("Frame") and o.Position == UDim2.new(0, 12, 1, -56) end, phone = 36 },
	{ test = function(o) return o:IsA("TextLabel") and o.Position == UDim2.new(0, 12, 1, -38) end, phone = 52 },
	{ test = function(o) return o:IsA("TextLabel") and o.Position == UDim2.new(1, -272, 1, -100) end, phone = UDim2.new(1, -272, 0, 2) },
}
local moved = {}
local function placeHud()
	local vp = workspace.CurrentCamera.ViewportSize
	local phone = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local pg = player:FindFirstChild("PlayerGui")
	if not pg then
		return
	end
	local below, left
	for _, d in pg:GetDescendants() do
		-- the rewards card's SETTINGS button (its text lives on a child label)
		if d:IsA("TextLabel") and d.Text == "SETTINGS" and d.Parent:IsA("GuiButton") and d.Parent.Visible then
			local btn = d.Parent
			-- bigger screens show reward toasts under this button, so leave room for one
			local toastRoom = vp.Y >= 500 and math.ceil(btn.AbsoluteSize.Y * 1.15) + 6 or 0
			below = btn.AbsolutePosition.Y + btn.AbsoluteSize.Y + 6 + toastRoom
			left = btn.AbsolutePosition.X
		end
	end
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") then
			for _, o in g:GetChildren() do
				if o:IsA("GuiObject") and not moved[o] then
					for _, m in HUD_MOVES do
						if m.test(o) then
							moved[o] = { home = o.Position, phone = m.phone }
						end
					end
				end
			end
		end
	end
	for o, spot in moved do
		if o.Parent then
			if not phone then
				o.Position = spot.home
			elseif typeof(spot.phone) == "UDim2" then
				o.Position = spot.phone
			elseif below then
				local gp = o.Parent:IsA("GuiBase2d") and o.Parent.AbsolutePosition or Vector2.zero
				o.Position = UDim2.fromOffset(left - gp.X + 2, below - gp.Y + spot.phone)
			end
		else
			moved[o] = nil
		end
	end
end
local function placeSoon()
	task.delay(0.3, placeHud) -- after the rewards card has re-fitted
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeSoon)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(placeSoon)
player.CharacterAdded:Connect(function()
	task.delay(1.5, placeHud)
end)
task.delay(3, placeHud)
state:GetAttributeChangedSignal("Phase"):Connect(placeSoon)

-- spectate: once you are down, watch the players still in the match (like the big survival games do)
local specBar = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(360, 58), BackgroundColor3 = rgb(40, 20, 60), BackgroundTransparency = 0.15, Visible = false })
round(specBar, 16)
make("UIStroke", { Thickness = 3, Color = Color3.new(1, 1, 1) }, specBar)
local specScale = make("UIScale", {}, specBar)
local specName = text({ Text = "", Size = UDim2.new(0.62, 0, 0.5, 0), Position = UDim2.new(0.19, 0, 0.08, 0) }, specBar)
local specSub = text({ Text = "SPECTATING", Size = UDim2.new(0.62, 0, 0.3, 0), Position = UDim2.new(0.19, 0, 0.6, 0), TextColor3 = rgb(200, 180, 255) }, specBar)
local function specArrow(label, x)
	local b = make("TextButton", { Text = label, Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(50, 44), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(x, 0, 0.5, 0), BackgroundColor3 = rgb(150, 120, 255) }, specBar)
	round(b, 12)
	return b
end
local specPrev, specNext = specArrow("<", 0.09), specArrow(">", 0.91)
local spectating, specIndex = false, 1
local function specList()
	local list = {}
	for _, p in Players:GetPlayers() do
		local h = p ~= player and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 then
			table.insert(list, p)
		end
	end
	return list
end
local function specView(step)
	if not spectating then
		return
	end
	local list = specList()
	specPrev.Visible, specNext.Visible = #list > 1, #list > 1
	if #list == 0 then
		specName.Text, specSub.Text = "Nobody left to watch", "NEXT ROUND SOON"
		return
	end
	specIndex = (specIndex - 1 + step) % #list + 1
	local target = list[specIndex]
	workspace.CurrentCamera.CameraSubject = target.Character:FindFirstChildOfClass("Humanoid")
	specName.Text = target.DisplayName
	specSub.Text = ("SPECTATING  %d / %d"):format(specIndex, #list)
end
local function specStop()
	if not spectating then
		return
	end
	spectating = false
	specBar.Visible = false
	local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if h then
		workspace.CurrentCamera.CameraSubject = h
	end
end
local function specStart()
	if spectating or state:GetAttribute("Phase") ~= "Playing" then
		return
	end
	spectating = true
	specScale.Scale = workspace.CurrentCamera.ViewportSize.Y < 500 and 0.75 or 1
	specBar.Visible = true
	specView(0)
end
specPrev.Activated:Connect(function()
	specView(-1)
end)
specNext.Activated:Connect(function()
	specView(1)
end)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing or not spectating then
		return
	end
	local k = input.KeyCode
	if k == Enum.KeyCode.Q or k == Enum.KeyCode.Left or k == Enum.KeyCode.ButtonL1 then
		specView(-1)
	elseif k == Enum.KeyCode.E or k == Enum.KeyCode.Right or k == Enum.KeyCode.ButtonR1 then
		specView(1)
	end
end)
local function watchMe(character)
	specStop()
	local h = character:WaitForChild("Humanoid", 10)
	if h then
		h.Died:Connect(function()
			task.delay(3, function()
				if player.Character == character then
					specStart()
				end
			end)
		end)
	end
end
if player.Character then
	task.spawn(watchMe, player.Character)
end
player.CharacterAdded:Connect(watchMe)
state:GetAttributeChangedSignal("Phase"):Connect(function()
	if state:GetAttribute("Phase") ~= "Playing" then
		specStop()
	end
end)
task.spawn(function()
	while true do
		task.wait(1)
		if spectating then
			local s = workspace.CurrentCamera.CameraSubject
			if not (s and s:IsA("Humanoid") and s.Parent and s.Health > 0) then
				specView(1) -- the one you were watching went down
			end
		end
	end
end)
