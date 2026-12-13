-- LobbyClient: punch and shove buttons, hit feel, falls and the broken-bones card
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer
local action, fx = ReplicatedStorage:WaitForChild("TowerAction"), ReplicatedStorage:WaitForChild("TowerFx")
local rgb = Color3.fromRGB
-- in the playtest place this UI only shows while you are in the tower lobby
local gameState = ReplicatedStorage:FindFirstChild("GameState") or ReplicatedStorage:WaitForChild("GameState", 3)
local function active()
	return not gameState or gameState:GetAttribute("Phase") == "Lobby"
end

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn = "LobbyUI", false
gui.Parent = player:WaitForChild("PlayerGui")
local function label(text, y, h, color)
	local l = Instance.new("TextLabel")
	l.Size, l.Position = UDim2.new(0.5, 0, 0, h), UDim2.new(0.25, 0, y, 0) -- centred, clear of the chat box
	l.BackgroundTransparency, l.Font, l.TextScaled, l.TextColor3 = 1, Enum.Font.FredokaOne, true, color or Color3.new(1, 1, 1)
	l.Text = text
	local s = Instance.new("UIStroke")
	s.Thickness, s.Color = 3, rgb(90, 40, 120)
	s.Parent = l
	l.Parent = gui
	return l
end
local hint = label("Climb the junk to a higher level and stand on a HOME rug, or pull a slot machine to pick a game.", 0, 26)
hint.Size, hint.Position = UDim2.new(0.56, 0, 0, 26), UDim2.new(0.22, 0, 1, -40) -- bottom middle, clear of the hearts
local message = label("", 0.16, 40)
local bonesTitle = label("", 0.3, 64, rgb(255, 90, 110))
local bonesText = label("", 0.41, 32, rgb(255, 235, 200))
local token = 0
ReplicatedStorage:WaitForChild("TowerMsg").OnClientEvent:Connect(function(text)
	token += 1
	local mine = token
	message.Text = text
	task.wait(3.5)
	if mine == token then
		message.Text = ""
	end
end)

-- only Roblox's built-in sounds
local SOUNDS = { Hit = "rbxasset://sounds/action_jump_land.mp3", Swing = "rbxasset://sounds/swordlunge.wav", Snap = "rbxasset://sounds/snap.mp3", Boom = "rbxasset://sounds/collide.wav", Splat = "rbxasset://sounds/splat.wav", Grunt = "rbxasset://sounds/uuhhh.mp3", Wind = "rbxasset://sounds/action_falling.mp3" }
local function sound(name, volume, pitch, position)
	local s = Instance.new("Sound")
	s.SoundId, s.Volume, s.PlaybackSpeed = SOUNDS[name], volume, pitch
	local holder = SoundService
	if position then
		holder = Instance.new("Attachment")
		holder.Parent = workspace.Terrain
		holder.WorldPosition = position
		s.RollOffMaxDistance = 130
		Debris:AddItem(holder, 4)
	end
	s.Parent = holder
	s:Play()
	Debris:AddItem(s, 4)
end

local shake = 0
local function burst(position, color, n, speed)
	local a = Instance.new("Attachment")
	a.Parent = workspace.Terrain
	a.WorldPosition = position
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color, e.Size, e.Lifetime = ColorSequence.new(color, Color3.new(1, 1, 1)), NumberSequence.new(1.6, 0), NumberRange.new(0.25, 0.5)
	e.Speed, e.SpreadAngle, e.Rate = NumberRange.new(speed * 0.5, speed), Vector2.new(180, 180), 0
	e.Parent = a
	e:Emit(n)
	Debris:AddItem(a, 1)
end
local function comic(position, text, color)
	local p = Instance.new("Attachment")
	p.Parent = workspace.Terrain
	p.WorldPosition = position + Vector3.new(0, 2, 0)
	local b = Instance.new("BillboardGui")
	b.Size, b.AlwaysOnTop = UDim2.fromScale(2, 0.8), true
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.Font, l.TextScaled, l.TextColor3 = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true, color
	l.Text, l.Rotation, l.TextStrokeTransparency = text, math.random(-18, 18), 0
	l.Parent = b
	b.Parent = p
	TweenService:Create(b, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Size = UDim2.fromScale(8, 3.2) }):Play()
	Debris:AddItem(p, 0.7)
end

-- arm swing: Roblox's own default tool animations
local tracks = setmetatable({}, { __mode = "k" })
local ANIMS = { Punch = "rbxassetid://522635514", Shove = "rbxassetid://522638767" }
local function swing(character, kind)
	local h = character and character:FindFirstChildOfClass("Humanoid")
	local animator = h and h:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local mine = tracks[animator] or {}
	tracks[animator] = mine
	if not mine[kind] then
		local a = Instance.new("Animation")
		a.AnimationId = ANIMS[kind]
		mine[kind] = animator:LoadAnimation(a)
		mine[kind].Priority = Enum.AnimationPriority.Action
	end
	mine[kind]:Play(0.05, 1, kind == "Punch" and 1.8 or 1.3)
end

local nextAt = { Punch = 0, Shove = 0 }
local GAP = { Punch = 0.4, Shove = 1.5 }
local function attack(kind)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if not active() or not r or not h or h.Health <= 0 or c:GetAttribute("Ragdolled") or os.clock() < nextAt[kind] then
		return
	end
	nextAt[kind] = os.clock() + GAP[kind]
	r.AssemblyLinearVelocity += r.CFrame.LookVector * (kind == "Shove" and 26 or 14) -- lunge
	sound("Swing", 0.4, kind == "Shove" and 0.8 or 1.2)
	action:FireServer(kind)
end
local function button(name, text, color, offset)
	local b = Instance.new("TextButton")
	b.Name, b.Text = name, ""
	b.Size, b.AnchorPoint, b.Position = UDim2.fromOffset(92, 92), Vector2.new(1, 0.5), UDim2.new(1, offset, 0.45, 0) -- mid right, away from phone buttons
	b.BackgroundColor3 = color
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = b
	local s = Instance.new("UIStroke")
	s.Thickness, s.Color, s.ApplyStrokeMode = 4, Color3.new(1, 1, 1), Enum.ApplyStrokeMode.Border
	s.Parent = b
	local l = Instance.new("TextLabel")
	l.Size, l.Position, l.BackgroundTransparency = UDim2.fromScale(0.8, 0.5), UDim2.fromScale(0.1, 0.25), 1
	l.Font, l.TextScaled, l.TextColor3, l.Text = Enum.Font.FredokaOne, true, Color3.new(1, 1, 1), text
	l.Parent = b
	b.Parent = gui
	b.Activated:Connect(function()
		attack(name)
	end)
end
button("Punch", "PUNCH\n(F)", rgb(255, 120, 150), -24)
button("Shove", "SHOVE\n(E)", rgb(140, 120, 255), -128)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then
		return
	end
	if input.KeyCode == Enum.KeyCode.F or input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonX then
		attack("Punch")
	elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonB then
		attack("Shove")
	end
end)

local card = 0
fx.OnClientEvent:Connect(function(kind, a, b, c, d, e, f)
	if kind == "Swing" then
		swing(a, b)
	elseif kind == "Hit" then
		sound("Hit", 1, math.clamp(1.3 - b / 160, 0.55, 1.2), a)
		sound("Boom", 0.7, 0.9, a)
		burst(a, rgb(255, 220, 120), 18, 26)
		comic(a, b > 80 and "WHAM!" or "POW!", b > 80 and rgb(255, 110, 150) or rgb(255, 225, 110))
		if c == player.Character or d == player.Character then
			shake = math.max(shake, b / 60)
			workspace.CurrentCamera.FieldOfView = 62
		end
	elseif kind == "Crack" then
		sound("Snap", 0.9, 0.7 + math.random() * 0.3, a)
	elseif kind == "Splat" then
		sound("Splat", 1, 0.8, a)
		sound("Boom", 1, 0.45, a)
		burst(a, rgb(190, 100, 255), 40, 38)
		comic(a, f and "SPLAT!" or "CRUNCH!", rgb(255, 90, 130))
		if (workspace.CurrentCamera.CFrame.Position - a).Magnitude < 60 then
			shake = math.max(shake, 1.6)
		end
		if c == player.Character then
			sound("Grunt", 0.8, 1)
			shake = 3
			card += 1
			local mine = card
			bonesTitle.Text = f and "SPLAT!" or "BROKEN BONES!"
			bonesText.Text = ("Fell %d studs   -   %d bones broken   -   PAIN %d"):format(b, d, e)
			task.delay(4.5, function()
				if mine == card then
					bonesTitle.Text, bonesText.Text = "", ""
				end
			end)
		end
	end
end)

-- falling: wind and a wider view, plus camera shake
local wind = Instance.new("Sound")
wind.SoundId, wind.Looped, wind.Volume = SOUNDS.Wind, true, 0
wind.Parent = SoundService
wind:Play()
RunService:BindToRenderStep("LobbyFeel", Enum.RenderPriority.Camera.Value + 2, function(dt)
	gui.Enabled = active()
	if not active() then
		wind.Volume = 0
		return
	end
	local cam = workspace.CurrentCamera
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local speed = r and math.clamp(-r.AssemblyLinearVelocity.Y - 35, 0, 80) or 0
	cam.FieldOfView += ((game:GetService("Players").LocalPlayer:GetAttribute("Fov") or 70) + speed * 0.3 - cam.FieldOfView) * math.min(1, dt * 8)
	wind.Volume = speed / 80
	if shake > 0.01 then
		cam.CFrame *= CFrame.Angles((math.random() - 0.5) * shake * 0.05, (math.random() - 0.5) * shake * 0.05, (math.random() - 0.5) * shake * 0.05)
		shake *= math.exp(-dt * 6)
	end
end)
