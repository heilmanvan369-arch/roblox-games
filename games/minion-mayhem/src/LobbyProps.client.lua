--[[ LobbyPropsClient: makes the Rat Race lobby feel alive.
     Chasing Vegas bulbs, shimmering neon text, flickering broken signs, spinning slot
     screens, the full-body ladder lift (seen by everyone) and the slot machine picker. ]]
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local remote = ReplicatedStorage:WaitForChild("LobbyProps", 30)
local gameState = ReplicatedStorage:FindFirstChild("GameState")
local function inLobby()
	return not gameState or gameState:GetAttribute("Phase") == "Lobby"
end

------------------------------------------------------------------ lights
local PAL = { rgb(255, 40, 140), rgb(40, 230, 255), rgb(255, 220, 40), rgb(120, 255, 90), rgb(190, 80, 255), rgb(255, 120, 30) }
local OFF = rgb(46, 34, 26)
local WARM = rgb(255, 236, 170)
local bulbs, signs, screens = {}, {}, {}
local function track(list, tag)
	for _, p in CollectionService:GetTagged(tag) do
		table.insert(list, p)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(p)
		table.insert(list, p)
	end)
end
track(bulbs, "Flash")
track(signs, "Blink")
track(screens, "SlotScreen")
local SYMBOLS = { "7", "RAT", "$", "BAR", "?", "CHERRY", "777" }
local lastFlash = 0
local flicker = {}
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	if t - lastFlash < 1 / 12 or not inLobby() then
		return
	end
	lastFlash = t
	local step = math.floor(t * 9)
	for i = #bulbs, 1, -1 do
		local b = bulbs[i]
		if not b.Parent then
			table.remove(bulbs, i)
			continue
		end
		local n, set = b:GetAttribute("I") or i, b:GetAttribute("Set") or 1
		if set == 1 then -- rainbow chase
			b.Color = (n + step) % 5 == 0 and OFF or PAL[(n + math.floor(step / 3)) % #PAL + 1]
		elseif set == 2 then -- marquee chase, warm white
			b.Color = (n + step) % 3 == 0 and WARM or OFF
		else -- alternating blink
			b.Color = (n + math.floor(step / 4)) % 2 == 0 and PAL[n % #PAL + 1] or OFF
		end
	end
	for i, s in signs do
		if not s.Parent then
			continue
		end
		local broken = s:GetAttribute("Flicker")
		local off = false
		if broken then
			local f = flicker[s]
			if not f or t > f.until_ then
				f = { until_ = t + (math.random() < 0.3 and math.random() * 0.25 or math.random() * 3), dark = math.random() < 0.3 }
				flicker[s] = f
			end
			off = f.dark
		end
		for _, g in s:GetChildren() do
			if g:IsA("SurfaceGui") then
				local l = g:FindFirstChildOfClass("TextLabel")
				if l then
					l.TextTransparency = off and 0.82 or 0
					local grad = l:FindFirstChildOfClass("UIGradient")
					if grad then
						grad.Offset = Vector2.new(math.sin(t * 0.9 + i) * 0.5, 0)
					end
				end
			end
		end
	end
	if step % 2 == 0 then
		for _, s in screens do
			local g = s.Parent and s:FindFirstChildOfClass("SurfaceGui")
			local l = g and g:FindFirstChildOfClass("TextLabel")
			if l then
				l.Text = SYMBOLS[math.random(#SYMBOLS)] .. "  " .. SYMBOLS[math.random(#SYMBOLS)] .. "  " .. SYMBOLS[math.random(#SYMBOLS)]
			end
		end
	end
end)

------------------------------------------------------------------ the lobby's look: grimy, warm, saturated neon
local Lighting = game:GetService("Lighting")
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "RatRaceGrade"
grade.Brightness, grade.Contrast, grade.Saturation, grade.TintColor = 0.06, 0.18, 0.25, rgb(255, 236, 214)
grade.Enabled = false
grade.Parent = workspace.CurrentCamera
local savedExposure
RunService.Heartbeat:Connect(function()
	local want = inLobby()
	if want and not grade.Enabled then
		savedExposure = Lighting.ExposureCompensation
		Lighting.ExposureCompensation = savedExposure + 0.7
	elseif not want and grade.Enabled and savedExposure then
		Lighting.ExposureCompensation = savedExposure
	end
	grade.Enabled = want
end)

------------------------------------------------------------------ sounds (Roblox's built-in ones only)
local function sound(id, volume, pitch, at)
	local s = Instance.new("Sound")
	s.SoundId, s.Volume, s.PlaybackSpeed = id, volume, pitch
	local holder = SoundService
	if at then
		holder = Instance.new("Attachment")
		holder.Parent = workspace.Terrain
		holder.WorldPosition = at
		s.RollOffMaxDistance = 120
		game:GetService("Debris"):AddItem(holder, 4)
	end
	s.Parent = holder
	s:Play()
	game:GetService("Debris"):AddItem(s, 4)
end

------------------------------------------------------------------ the ladder lift (full body, everyone sees it)
local function motorsOf(model)
	local m = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
			m[d.Name] = d
		end
	end
	return m
end
local ANG = CFrame.Angles
local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function lerp(a, b, x)
	return a + (b - a) * x
end
-- t in seconds since the lift began (6.5 s total)
local function liftPose(t)
	local p = {}
	local squat = smooth(t / 0.9) * (1 - smooth((t - 1.6) / 1.4)) -- crouch to grab, then rise
	local overhead = smooth((t - 1.4) / 1.6) * (1 - smooth((t - 4.6) / 1.2)) -- heave it up over the head
	local push = smooth((t - 3.0) / 1.4) * (1 - smooth((t - 5.0) / 1.0)) -- walk it upright
	local settle = smooth((t - 5.2) / 1.0) * (1 - smooth((t - 6.1) / 0.4)) -- pull the feet apart
	local strain = math.sin(t * 13) * 0.04 * (overhead + push)
	local walk = push > 0.2 and math.sin(t * 6) * 0.35 * push or 0
	p.Root = CFrame.new(0, -1.25 * squat, 0) * ANG(-0.15 * squat + 0.1 * overhead, 0, 0)
	p.Waist = ANG(-0.55 * squat - 0.2 * settle + 0.18 * overhead + strain, 0, 0)
	p.Neck = ANG(0.35 * squat + 0.4 * overhead, 0, 0)
	p.LeftHip = ANG(1.35 * squat + walk, 0, 0)
	p.RightHip = ANG(1.35 * squat - walk, 0, 0)
	p.LeftKnee = ANG(-1.9 * squat - math.max(0, walk) * 0.8, 0, 0)
	p.RightKnee = ANG(-1.9 * squat - math.max(0, -walk) * 0.8, 0, 0)
	p.LeftAnkle = ANG(0.55 * squat, 0, 0)
	p.RightAnkle = ANG(0.55 * squat, 0, 0)
	local arm = lerp(lerp(1.15 * squat, 2.9, overhead), 2.2, push * (1 - overhead * 0.4))
	arm = lerp(arm, 1.3, settle)
	p.LeftShoulder = ANG(arm + strain, 0, 0.15)
	p.RightShoulder = ANG(arm - strain, 0, -0.15)
	local elbow = lerp(-0.2, -0.55, overhead + push * 0.5)
	p.LeftElbow = ANG(lerp(elbow, -1.1, settle), 0, 0)
	p.RightElbow = ANG(lerp(elbow, -1.1, settle), 0, 0)
	return p
end
local lifters = {} -- [character] = { start, motors }
local function watchLift(character, start)
	if typeof(start) ~= "number" then
		return
	end
	lifters[character] = { start = start, motors = motorsOf(character) }
end
if remote then
	remote.OnClientEvent:Connect(function(kind, a, b, c)
		if kind == "LadderLift" then
			watchLift(a, b)
			sound("rbxasset://sounds/action_get_up.mp3", 0.6, 0.8, a and a:FindFirstChild("HumanoidRootPart") and a.HumanoidRootPart.Position)
		elseif kind == "LadderFall" then
			task.delay(b or 0.5, function()
				sound("rbxasset://sounds/clickfast.wav", 1, 0.5, a)
				sound("rbxasset://sounds/collide.wav", 1, 0.6, a)
			end)
		end
	end)
end
RunService.PreSimulation:Connect(function()
	local nowT = workspace:GetServerTimeNow()
	for character, job in lifters do
		local start = character.Parent and character:GetAttribute("LadderLift")
		if start ~= job.start then
			for _, m in job.motors do
				m.Transform = CFrame.identity
			end
			lifters[character] = nil
			if start then
				watchLift(character, start)
			end
			continue
		end
		local pose = liftPose(nowT - job.start)
		for name, cf in pose do
			local m = job.motors[name]
			if m then
				m.Transform = cf
			end
		end
	end
end)
-- pick up lifts that started before we joined
for _, p in Players:GetPlayers() do
	if p.Character and p.Character:GetAttribute("LadderLift") then
		watchLift(p.Character, p.Character:GetAttribute("LadderLift"))
	end
end

------------------------------------------------------------------ the slot machine picker
local LEVEL_NAMES = {}
local ok, Config = pcall(function()
	return require(ReplicatedStorage:WaitForChild("ChaosConfig", 10))
end)
for k = 1, 5 do
	LEVEL_NAMES[k] = ok and Config.Levels[k] and Config.Levels[k].Name or ("LEVEL " .. k)
end
local FEEL = { "easy", "not so easy", "not easy", "difficult", "HARD" }

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.Enabled = "RatSlots", false, true, false
gui.DisplayOrder = 20
gui.Parent = player:WaitForChild("PlayerGui")
local dim = Instance.new("Frame")
dim.Size, dim.BackgroundColor3, dim.BackgroundTransparency = UDim2.fromScale(1, 1), Color3.new(0, 0, 0), 0.35
dim.Parent = gui
local cab = Instance.new("Frame")
cab.AnchorPoint, cab.Position, cab.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.62, 0.78)
cab.BackgroundColor3 = rgb(130, 14, 34)
cab.Parent = gui
local ar = Instance.new("UIAspectRatioConstraint")
ar.AspectRatio = 1.25
ar.Parent = cab
Instance.new("UICorner", cab).CornerRadius = UDim.new(0.06, 0)
local trim = Instance.new("UIStroke")
trim.Thickness, trim.Color = 8, rgb(235, 185, 60)
trim.Parent = cab
local cg = Instance.new("UIGradient")
cg.Color = ColorSequence.new(rgb(190, 30, 60), rgb(80, 6, 20))
cg.Rotation = 90
cg.Parent = cab
local function text(parent, t, pos, size, color, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.Font, l.TextScaled = 1, font or Enum.Font.Bangers, true
	l.Position, l.Size, l.Text, l.TextColor3 = pos, size, t, color or Color3.new(1, 1, 1)
	l.TextStrokeTransparency, l.TextStrokeColor3 = 0, rgb(40, 0, 20)
	l.Parent = parent
	return l
end
local title = text(cab, "RAT RACE SLOTS", UDim2.fromScale(0.1, 0.03), UDim2.fromScale(0.8, 0.13), rgb(255, 220, 70))
local safe = text(cab, "", UDim2.fromScale(0.2, 0.15), UDim2.fromScale(0.6, 0.06), rgb(120, 255, 140), Enum.Font.GothamBold)
local function reel(x, label)
	local box = Instance.new("Frame")
	box.Position, box.Size = UDim2.fromScale(x, 0.24), UDim2.fromScale(0.4, 0.46)
	box.BackgroundColor3 = rgb(250, 244, 226)
	box.ClipsDescendants = true
	box.Parent = cab
	Instance.new("UICorner", box).CornerRadius = UDim.new(0.08, 0)
	local s = Instance.new("UIStroke")
	s.Thickness, s.Color = 5, rgb(40, 20, 20)
	s.Parent = box
	text(cab, label, UDim2.fromScale(x, 0.205), UDim2.fromScale(0.4, 0.045), rgb(255, 230, 160), Enum.Font.GothamBold)
	local main = text(box, "", UDim2.fromScale(0.05, 0.3), UDim2.fromScale(0.9, 0.3), rgb(150, 10, 40))
	main.TextStrokeTransparency = 1
	local sub = text(box, "", UDim2.fromScale(0.05, 0.62), UDim2.fromScale(0.9, 0.14), rgb(70, 50, 50), Enum.Font.GothamBold)
	sub.TextStrokeTransparency = 1
	local function arrow(t, y)
		local b = Instance.new("TextButton")
		b.Text, b.Font, b.TextScaled = t, Enum.Font.GothamBlack, true
		b.Position, b.Size = UDim2.fromScale(0.3, y), UDim2.fromScale(0.4, 0.22)
		b.BackgroundTransparency, b.TextColor3 = 1, rgb(150, 10, 40)
		b.Parent = box
		return b
	end
	return { box = box, main = main, sub = sub, up = arrow("▲", 0.03), down = arrow("▼", 0.77) }
end
local gameReel = reel(0.07, "GAME")
local levelReel = reel(0.53, "CHAOS LEVEL")
local function bigButton(t, x, w, color)
	local b = Instance.new("TextButton")
	b.Text, b.Font, b.TextScaled, b.TextColor3 = t, Enum.Font.Bangers, true, Color3.new(1, 1, 1)
	b.Position, b.Size, b.BackgroundColor3 = UDim2.fromScale(x, 0.76), UDim2.fromScale(w, 0.16), color
	b.Parent = cab
	Instance.new("UICorner", b).CornerRadius = UDim.new(0.3, 0)
	local s = Instance.new("UIStroke")
	s.Thickness, s.Color, s.ApplyStrokeMode = 4, rgb(255, 235, 170), Enum.ApplyStrokeMode.Border
	s.Parent = b
	return b
end
local spinB = bigButton("PULL", 0.07, 0.25, rgb(200, 120, 20))
local playB = bigButton("PLAY", 0.36, 0.38, rgb(40, 170, 70))
local closeB = bigButton("X", 0.78, 0.15, rgb(90, 40, 50))

local state = { open = false }
local function refresh()
	local o = state.options[state.g]
	gameReel.main.Text = o and o.title or "?"
	gameReel.sub.Text = o and o.pass and "needs the Endless pass" or (o and o.text) or ""
	levelReel.main.Text = ("%d  %s"):format(state.l, LEVEL_NAMES[state.l])
	levelReel.sub.Text = FEEL[state.l]
end
local function nudge(which, d)
	if not state.open or state.spinning then
		return
	end
	if which == "g" then
		state.g = (state.g - 1 + d) % #state.options + 1
	elseif state.fixed then
		return -- a HOME path's level is set by where you stand
	else
		state.l = math.clamp(state.l + d, 1, 5)
	end
	sound("rbxasset://sounds/clickfast.wav", 0.5, 1.3)
	refresh()
end
local camConn
local CAM_STEP = "RatSlotsCamera"
local function driveCamera(fn)
	if camConn then
		RunService:UnbindFromRenderStep(CAM_STEP)
	end
	camConn = true
	RunService:BindToRenderStep(CAM_STEP, Enum.RenderPriority.Camera.Value + 60, function()
		if fn() then
			RunService:UnbindFromRenderStep(CAM_STEP)
			camConn = nil
		end
	end)
end
local function hideSelf(hidden) -- seated at a slot chair: your own head would block the screen
	local c = player.Character
	if not c then
		return
	end
	for _, d in c:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end
local function close(send)
	if not state.open then
		return
	end
	state.open = false
	if state.seated then
		hideSelf(false)
	end
	ContextActionService:UnbindAction("RatSlotsKeys")
	if send ~= false and remote then
		remote:FireServer("SlotClose")
	end
	gui.Enabled = false
	local cam = workspace.CurrentCamera
	local from, to = cam.CFrame, state.back
	local t0 = os.clock()
	driveCamera(function()
		local a = smooth((os.clock() - t0) / 0.35)
		cam.CFrame = from:Lerp(to, a)
		cam.FieldOfView = lerp(45, game:GetService("Players").LocalPlayer:GetAttribute("Fov") or 70, a)
		if a >= 1 then
			cam.CameraType = Enum.CameraType.Custom
			return true
		end
	end)
end
local function spin()
	if not state.open or state.spinning then
		return
	end
	state.spinning = true
	sound("rbxasset://sounds/switch.wav", 0.8, 0.8)
	local g, l = math.random(#state.options), state.fixed or math.random(1, 5)
	for i = 1, 16 do
		state.g = state.g % #state.options + 1
		if not state.fixed then
			state.l = state.l % 5 + 1
		end
		refresh()
		sound("rbxasset://sounds/clickfast.wav", 0.3, 1.5)
		task.wait(0.03 + i * 0.008)
		if not state.open then
			break
		end
	end
	state.g, state.l = g, l
	refresh()
	sound("rbxasset://sounds/electronicpingshort.wav", 0.8, 1)
	state.spinning = false
end
gameReel.up.Activated:Connect(function() nudge("g", -1) end)
gameReel.down.Activated:Connect(function() nudge("g", 1) end)
levelReel.up.Activated:Connect(function() nudge("l", -1) end)
levelReel.down.Activated:Connect(function() nudge("l", 1) end)
spinB.Activated:Connect(function() task.spawn(spin) end)
closeB.Activated:Connect(function() close() end)
local function play()
	if not state.open or state.spinning then
		return
	end
	local o = state.options[state.g]
	if remote and o then
		if state.fixed then
			remote:FireServer("ModPick", o.key) -- add this mode on top of the HOME's level
		else
			remote:FireServer("SlotPick", o.key, state.l)
		end
	end
	sound("rbxasset://sounds/electronicpingshort.wav", 1, 0.7)
	close(false)
end
playB.Activated:Connect(play)

local function open(screen, options, safeUntil, extra)
	if state.open or typeof(options) ~= "table" or #options == 0 then
		return
	end
	local fixed = typeof(extra) == "table" and tonumber(extra.fixedLevel) or nil
	state = { open = true, options = options, g = state.g or 1, l = fixed or state.l or 1, safeUntil = safeUntil, fixed = fixed, seated = fixed ~= nil }
	if fixed then
		state.g = 1
		for i, o in options do
			if o.key == extra.current then
				state.g = i
			end
		end
	end
	if state.g > #options then
		state.g = 1
	end
	title.Text = fixed and ("HOME %s  MODE SLOTS"):format(tostring(extra.home)) or "RAT RACE SLOTS"
	levelReel.up.Visible, levelReel.down.Visible = not fixed, not fixed
	playB.Text = fixed and "ADD MODE" or "PLAY"
	refresh()
	local cam = workspace.CurrentCamera
	state.back = cam.CFrame
	if state.seated then
		hideSelf(true)
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local target = cam.CFrame
	if screen and screen:IsA("BasePart") then
		target = CFrame.lookAt((screen.CFrame * CFrame.new(0, 0, -3.4)).Position, screen.Position)
	end
	local from, t0 = cam.CFrame, os.clock()
	sound("rbxasset://sounds/switch.wav", 0.8, 1.2)
	driveCamera(function()
		local a = smooth((os.clock() - t0) / 0.55)
		cam.CFrame = from:Lerp(target, a)
		cam.FieldOfView = lerp(game:GetService("Players").LocalPlayer:GetAttribute("Fov") or 70, 45, a)
		if a >= 0.85 and not gui.Enabled and state.open then
			gui.Enabled = true
			cab.Size = UDim2.fromScale(0.3, 0.4)
			TweenService:Create(cab, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Size = UDim2.fromScale(0.62, 0.78) }):Play()
		end
		if not state.open then
			return true
		end
	end)
	ContextActionService:BindActionAtPriority("RatSlotsKeys", function(_, inputState, input)
		if inputState ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.Up or k == Enum.KeyCode.W or k == Enum.KeyCode.DPadUp then
			nudge("g", -1)
		elseif k == Enum.KeyCode.Down or k == Enum.KeyCode.S or k == Enum.KeyCode.DPadDown then
			nudge("g", 1)
		elseif k == Enum.KeyCode.Left or k == Enum.KeyCode.A or k == Enum.KeyCode.DPadLeft then
			nudge("l", -1)
		elseif k == Enum.KeyCode.Right or k == Enum.KeyCode.D or k == Enum.KeyCode.DPadRight then
			nudge("l", 1)
		elseif k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonY then
			task.spawn(spin)
		elseif k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
			play()
		elseif k == Enum.KeyCode.Escape or k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB then
			close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.Escape, Enum.KeyCode.Backspace, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonY)
end
if remote then
	remote.OnClientEvent:Connect(function(kind, a, b, c, d)
		if kind == "SlotOpen" then
			open(a, b, c, d)
		elseif kind == "SlotForceClose" then
			close(false)
		end
	end)
end
-- the safe countdown, and getting knocked out of the machine
RunService.RenderStepped:Connect(function()
	if not state.open then
		return
	end
	local left = (state.safeUntil or 0) - workspace:GetServerTimeNow()
	if left > 0 then
		safe.Text = ("SAFE  %.1f"):format(left)
		safe.TextColor3 = rgb(120, 255, 140)
	else
		safe.Text = "WATCH YOUR BACK!"
		safe.TextColor3 = math.floor(os.clock() * 4) % 2 == 0 and rgb(255, 80, 80) or rgb(255, 220, 220)
	end
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 or c:GetAttribute("Ragdolled") or not inLobby() or (state.seated and not h.Sit) then
		close()
	end
end)
