--[[ GrabClient (LocalScript, StarterPlayerScripts)
     Plays minion grab fights on this screen: the poses for every fight you can see,
     and for your own fight the quick-time prompt and the close-up camera through your eyes. ]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Anim = require(ReplicatedStorage:WaitForChild("GrabAnim"))
local remote = ReplicatedStorage:WaitForChild("MinionGrab")

local fights = {} -- [id] = fight
local lunges = setmetatable({}, { __mode = "k" }) -- [minion] = { t0, windup }
local dodges = setmetatable({}, { __mode = "k" }) -- [character] = { kind, t0, side }
local stumbles = setmetatable({}, { __mode = "k" })
local qte -- the prompt on your screen right now

local function motorsOf(model)
	local m = {}
	if not model then
		return m
	end
	for _, d in model:GetDescendants() do
		-- older rigs use Motor6Ds; new R15 avatars use AnimationConstraint joints. Both have Transform.
		if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
			m[d.Name] = d
		end
	end
	return m
end

local function serverClockOffset(start)
	return os.clock() - (workspace:GetServerTimeNow() - start)
end

------------------------------------------------------------------ the prompt
local gui = Instance.new("ScreenGui")
gui.Name = "GrabQte"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 30
gui.Parent = player:WaitForChild("PlayerGui")

local holder = Instance.new("Frame")
holder.AnchorPoint = Vector2.new(0.5, 0.5)
holder.Position = UDim2.fromScale(0.5, 0.66)
holder.Size = UDim2.fromOffset(150, 150)
holder.BackgroundTransparency = 1
holder.Visible = false
holder.Parent = gui

local ring = Instance.new("Frame")
ring.AnchorPoint = Vector2.new(0.5, 0.5)
ring.Position = UDim2.fromScale(0.5, 0.42)
ring.Size = UDim2.fromOffset(96, 96)
ring.BackgroundColor3 = Color3.fromRGB(12, 10, 14)
ring.BackgroundTransparency = 0.25
ring.Parent = holder
Instance.new("UICorner", ring).CornerRadius = UDim.new(0.5, 0)
local ringStroke = Instance.new("UIStroke")
ringStroke.Thickness = 4
ringStroke.Color = Color3.fromRGB(255, 70, 70)
ringStroke.Parent = ring

local keyButton = Instance.new("TextButton")
keyButton.Name = "Key"
keyButton.AnchorPoint = Vector2.new(0.5, 0.5)
keyButton.Position = UDim2.fromScale(0.5, 0.5)
keyButton.Size = UDim2.fromOffset(60, 60)
keyButton.BackgroundColor3 = Color3.fromRGB(240, 236, 228)
keyButton.AutoButtonColor = false
keyButton.Font = Enum.Font.GothamBlack
keyButton.TextColor3 = Color3.fromRGB(20, 16, 22)
keyButton.TextSize = 34
keyButton.Text = "G"
keyButton.Parent = ring
Instance.new("UICorner", keyButton).CornerRadius = UDim.new(0, 10)
local keyScale = Instance.new("UIScale")
keyScale.Parent = keyButton

local verb = Instance.new("TextLabel")
verb.AnchorPoint = Vector2.new(0.5, 0)
verb.Position = UDim2.fromScale(0.5, 0.78)
verb.Size = UDim2.fromOffset(220, 22)
verb.BackgroundTransparency = 1
verb.Font = Enum.Font.GothamBlack
verb.TextColor3 = Color3.new(1, 1, 1)
verb.TextStrokeTransparency = 0.4
verb.TextSize = 18
verb.Text = "MASH"
verb.Parent = holder

local barBack = Instance.new("Frame")
barBack.AnchorPoint = Vector2.new(0.5, 0)
barBack.Position = UDim2.fromScale(0.5, 0.96)
barBack.Size = UDim2.fromOffset(150, 6)
barBack.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
barBack.BackgroundTransparency = 0.3
barBack.BorderSizePixel = 0
barBack.Parent = holder
Instance.new("UICorner", barBack).CornerRadius = UDim.new(1, 0)
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.fromScale(0.5, 1.06)
hint.Size = UDim2.fromOffset(260, 18)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.GothamBold
hint.TextColor3 = Color3.fromRGB(255, 230, 140)
hint.TextStrokeTransparency = 0.4
hint.TextSize = 14
hint.Text = ""
hint.Parent = holder

-- what you are holding decides what the struggle can do
-- Aiming runs alongside the mash, from the moment the struggle starts: the gun creeps round
-- onto the minion on its own (slowly), and now and then your arm gets a lucky jerk and snaps
-- most of the way there. Click any time; the closer it is, the likelier the shot connects.
local AIM_SPEED = 0.22 -- full aim in ~4.5 s if nothing else happens
local YANK_CHANCE = 0.3 -- per second
local ON_TARGET = 0.85
local function heldKind()
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool then
		return nil
	end
	if tool:GetAttribute("MinionGun") then
		return "Gun", tool
	elseif tool:GetAttribute("Melee") then
		return "Melee", tool
	end
	return nil
end

local function closePrompt(good)
	if not qte then
		return
	end
	qte = nil
	hint.Text = ""
	ringStroke.Color = good and Color3.fromRGB(120, 255, 150) or Color3.fromRGB(255, 40, 40)
	TweenService:Create(keyScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = good and 1.35 or 0.6 }):Play()
	task.delay(0.3, function()
		if not qte then
			holder.Visible = false
		end
	end)
end

local function openPrompt(kind, id, key, presses, seconds)
	qte = { kind = kind, id = id, key = Enum.KeyCode[key], presses = math.max(1, presses or 1), ends = os.clock() + seconds, seconds = seconds, progress = 0 }
	keyButton.Text = key
	verb.Text = kind == "Mash" and "MASH" or "NOW"
	ringStroke.Color = Color3.fromRGB(255, 70, 70)
	keyScale.Scale = 0.3
	TweenService:Create(keyScale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	holder.Visible = true
end

local function pressed()
	if not qte then
		return
	end
	keyScale.Scale = 0.86
	TweenService:Create(keyScale, TweenInfo.new(0.1), { Scale = 1 }):Play()
	if qte.kind == "Dodge" then
		remote:FireServer("Dodge", qte.id)
		closePrompt(true)
		return
	end
	qte.progress = math.min(1, qte.progress + 1 / qte.presses)
	if qte.progress >= 1 then
		remote:FireServer("QTE", qte.id, true)
		closePrompt(true)
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not qte or processed then
		return
	end
	if input.KeyCode == qte.key or input.KeyCode == Enum.KeyCode.ButtonR1 then
		pressed()
	end
end)
keyButton.Activated:Connect(pressed)

UserInputService.InputBegan:Connect(function(input)
	if not qte or qte.kind ~= "Mash" then
		return
	end
	local click = input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
		or input.UserInputType == Enum.UserInputType.Touch
	if not click then
		return
	end
	local kind = heldKind()
	if kind == "Gun" or kind == "Melee" then
		remote:FireServer("StruggleShot", qte.id, qte.aim or 0)
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if not qte then
		return
	end
	local left = qte.ends - os.clock()
	if qte.kind == "Mash" then
		qte.progress = math.max(0, qte.progress - dt * 0.12)
		barFill.Size = UDim2.fromScale(qte.progress, 1)
		local kind, tool = heldKind()
		if kind then
			qte.aim = qte.aim or 0
			if qte.yank then
				-- a sudden jerk: most of the way there in a blink
				qte.aim = math.min(1, qte.aim + dt * 4)
				if qte.aim >= qte.yank then
					qte.yank = nil
				end
			else
				qte.aim = math.min(1, qte.aim + dt * AIM_SPEED)
				if qte.aim < ON_TARGET and math.random() < dt * YANK_CHANCE then
					qte.yank = math.min(1, qte.aim + 0.45)
				end
			end
		end
		if kind == "Gun" then
			local empty = (tool:GetAttribute("Ammo") or 0) <= 0 or tool:GetAttribute("Cocked") == false
			hint.Text = (qte.aim or 0) >= ON_TARGET and (empty and "CLICK... it's empty!" or "ON TARGET - CLICK TO SHOOT")
				or ("swinging the gun round... %d%%  (click to shoot)"):format(math.floor((qte.aim or 0) * 100))
		elseif kind == "Melee" then
			hint.Text = "click to bonk (weakly)"
		else
			hint.Text = ""
		end
	else
		barFill.Size = UDim2.fromScale(math.clamp(left / qte.seconds, 0, 1), 1)
	end
	ring.Rotation = math.sin(os.clock() * 40) * (qte.kind == "Mash" and 3 or 6)
	if left <= 0 then
		if qte.kind == "Mash" then
			remote:FireServer("QTE", qte.id, false)
		end
		closePrompt(false)
	end
end)

------------------------------------------------------------------ fights
remote.OnClientEvent:Connect(function(kind, a, b, c, d)
	if kind == "Start" then
		local f = a
		f.t0 = serverClockOffset(f.start)
		f.pm = motorsOf(f.character)
		f.mm = motorsOf(f.minion)
		local mouth = f.minion and f.minion:FindFirstChild("Mouth", true)
		if mouth then
			f.mouth, f.mouthSize = mouth, mouth.Size
		end
		f.pStartRel = f.pCF:ToObjectSpace(f.pStart)
		f.mStartRel = f.mCF:ToObjectSpace(f.mStart)
		fights[f.id] = f
	elseif kind == "QTE" then
		openPrompt("Mash", a, b, c, d)
	elseif kind == "DodgePrompt" then
		openPrompt("Dodge", a, b, 1, c)
	elseif kind == "Outcome" then
		local f = fights[a]
		if f then
			f.outcome, f.outcomeAt = b, c
		end
		if qte and qte.id == a then
			closePrompt(b == "pass")
		end
	elseif kind == "MinionFree" then
		local f = fights[a]
		if f then
			f.minionFree = true
			if f.mouth then
				f.mouth.Size = f.mouthSize
			end
		end
	elseif kind == "End" then
		local f = fights[a]
		if f then
			f.ended = os.clock()
		end
	elseif kind == "Lunge" then
		lunges[a] = { t0 = os.clock(), windup = b }
	elseif kind == "Dodge" then
		dodges[a] = { kind = b, t0 = os.clock(), side = c }
		if qte and qte.kind == "Dodge" and a == player.Character then
			closePrompt(true)
		end
	elseif kind == "Knock" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and typeof(a) == "Vector3" then
			root.AssemblyLinearVelocity = a
		end
	elseif kind == "Stumble" then
		stumbles[a] = { t0 = os.clock(), dir = b }
	end
end)

local function apply(motors, pose, keepOthers)
	for name, motor in motors do
		local cf = pose[name]
		if cf then
			motor.Transform = cf
		elseif not keepOthers then
			motor.Transform = CFrame.identity
		end
	end
end

local myFight
-- poses go on after the Animator each frame (PreSimulation), which both joint types respect
RunService.PreSimulation:Connect(function()
	local now = os.clock()
	myFight = nil
	for id, f in fights do
		local root = f.character and f.character:FindFirstChild("HumanoidRootPart")
		-- once the server lets go, hold the last pose until the body has really moved
		if not root or not f.character.Parent or (f.ended and (not root.Anchored or now - f.ended > 1.2)) then
			for _, motor in f.pm do
				motor.Transform = CFrame.identity
			end
			if f.restoreAutoRotate then
				f.restoreAutoRotate.AutoRotate = true
			end
			if f.mouth and f.mouthSize then
				f.mouth.Size = f.mouthSize
			end
			fights[id] = nil
			continue
		end
		local t = now - f.t0
		local stage, st = Anim.stage(f, t)
		local forced = RunService:IsStudio() and player:GetAttribute("GrabPose") -- e.g. "struggle:1.2", for checking poses
		if forced then
			local fs, ft = string.match(forced, "^(%a+):([%d%.]+)$")
			stage, st, t = fs or stage, tonumber(ft) or st, 1
		end
		local mine = f.character == player.Character
		if mine then
			myFight = f
			-- your own screen would turn your pinned body with the mouse: hold it where the fight put it
			local h = f.character:FindFirstChildOfClass("Humanoid")
			if h and h.AutoRotate then
				h.AutoRotate = false
				f.restoreAutoRotate = h
			end
			if not f.ended and root.Anchored then
				root.CFrame = f.pCF
			end
		end
		local ctx = { seed = f.seed, rage = f.rage, info = f.info, pCF = f.pCF, progress = (mine and qte and qte.kind == "Mash") and qte.progress or 0.45 }
		local pp = Anim.player(f.kind, stage, st, ctx)
		local blend = Anim.smooth(t / 0.3)
		pp.Root = f.pStartRel:Lerp(pp.Root or CFrame.identity, blend)
		if mine and qte and qte.kind == "Mash" and not f.minionFree then
			local kind = heldKind()
			local mhead = f.minion and f.minion:FindFirstChild("Head")
			if kind and mhead then
				local w = Anim.smooth(math.clamp((qte.aim or 0) / ON_TARGET, 0, 1))
				local shoulder = f.pm.RightShoulder
				if shoulder then
					local frame
					if shoulder:IsA("Motor6D") and shoulder.Part0 then
						frame = shoulder.Part0.CFrame * shoulder.C0
					elseif shoulder:IsA("AnimationConstraint") and shoulder.Attachment0 then
						frame = shoulder.Attachment0.WorldCFrame
					end
					if frame then
						local chin = mhead.Position - Vector3.new(0, mhead.Size.Y * 0.45, 0)
						local want = frame:VectorToObjectSpace((chin - frame.Position).Unit)
						local aim = CFrame.fromRotationBetweenVectors(Vector3.new(0, -1, 0), want)
						if kind == "Melee" then
							aim = aim * CFrame.Angles(math.sin(os.clock() * 9) * 0.35, 0, 0) -- feeble little taps
						end
						pp.RightShoulder = (pp.RightShoulder or CFrame.identity):Lerp(aim, w)
						pp.RightElbow = (pp.RightElbow or CFrame.identity):Lerp(CFrame.identity, w)
						pp.RightWrist = (pp.RightWrist or CFrame.identity):Lerp(CFrame.identity, w)
					end
				end
			end
		end
		apply(f.pm, pp)
		if not f.minionFree and f.minion and f.minion.Parent then
			local mctx = { seed = f.seed, rage = f.rage, progress = ctx.progress }
			local mp = Anim.minion(f.kind, stage, st, mctx)
			mp.Root = f.mStartRel:Lerp(mp.Root or CFrame.identity, blend)
			apply(f.mm, mp)
			if f.mouth and mctx.mouth then
				f.mouth.Size = Vector3.new(f.mouthSize.X, f.mouthSize.Y * (0.5 + 1.8 * mctx.mouth), f.mouthSize.Z)
			end
		end
	end
	-- lunge wind-ups
	for minion, l in lunges do
		local t = now - l.t0
		if t > l.windup + 0.05 or not minion.Parent or minion:GetAttribute("Ragdolled") then
			lunges[minion] = nil
			continue
		end
		local mctx = {}
		apply(motorsOf(minion), Anim.minion("Lunge", nil, t, mctx), true)
	end
	-- ducks and grapples
	for character, dd in dodges do
		local t = now - dd.t0
		if t > 0.8 or not character.Parent then
			if character == player.Character then
				local h = character:FindFirstChildOfClass("Humanoid")
				if h then
					h.CameraOffset = Vector3.zero
				end
			end
			dodges[character] = nil
			continue
		end
		local pose = Anim.player(dd.kind, nil, t, { side = dd.side })
		apply(motorsOf(character), pose, true)
		if character == player.Character and dd.kind == "Duck" then
			local h = character:FindFirstChildOfClass("Humanoid")
			if h then
				h.CameraOffset = Vector3.new(0, -1.3 * math.sin(math.clamp(t / 0.7, 0, 1) * math.pi), 0)
			end
		end
	end
	-- staggers: a quick off-balance lurch
	for character, s in stumbles do
		local t = now - s.t0
		if t > 0.6 or not character.Parent then
			stumbles[character] = nil
			continue
		end
		local k = math.sin(math.clamp(t / 0.6, 0, 1) * math.pi)
		local motors = motorsOf(character)
		if motors.Root then
			motors.Root.Transform = CFrame.Angles(0.35 * k, 0, 0.2 * k)
		end
		if motors.LeftShoulder then
			motors.LeftShoulder.Transform = CFrame.Angles(1.2 * k, 0, -0.8 * k)
			motors.RightShoulder.Transform = CFrame.Angles(1.0 * k, 0, 0.9 * k)
		end
	end
end)

------------------------------------------------------------------ your camera in a fight
local camWasScriptable = false
local camFrom, camBlendStart
RunService:BindToRenderStep("MinionGrabCamera", Enum.RenderPriority.Camera.Value + 10, function()
	local camera = workspace.CurrentCamera
	local character = player.Character
	local f = myFight
	if RunService:IsStudio() and player:GetAttribute("GrabCamOff") then
		f = nil
	end
	if not f or not character then
		if camWasScriptable then
			camWasScriptable = false
			camera.CameraType = Enum.CameraType.Custom
		end
		return
	end
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	if not camWasScriptable then
		camWasScriptable = true
		camFrom, camBlendStart = camera.CFrame, os.clock()
		camera.CameraType = Enum.CameraType.Scriptable
	end
	-- your whole body stays visible; only your head (and hats) hide so nothing blocks your eyes
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			local onHead = part.Name == "Head" or part:FindFirstAncestorOfClass("Accessory") ~= nil
			part.LocalTransparencyModifier = onHead and 1 or 0
		end
	end
	local eye = head.CFrame * CFrame.new(0, 0.2, -0.35)
	local look
	local stage = Anim.stage(f, os.clock() - f.t0)
	local mhead = f.minion and f.minion:FindFirstChild("Head")
	if stage ~= "getup" and not f.minionFree and mhead then
		look = CFrame.lookAt(eye.Position, mhead.Position, head.CFrame.UpVector)
	else
		look = CFrame.lookAt(eye.Position, eye.Position + head.CFrame.LookVector, Vector3.yAxis)
	end
	local k = Anim.smooth((os.clock() - camBlendStart) / 0.3)
	camera.CFrame = camFrom:Lerp(look, k)
	camera.FieldOfView = player:GetAttribute("Fov") or 70
end)
