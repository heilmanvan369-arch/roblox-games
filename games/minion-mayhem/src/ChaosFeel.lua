-- ChaosFeel (ModuleScript, ReplicatedStorage): client-only punch. Lunge, hit zoom, gore, blasts, sounds.
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Feel = {}
local Players = game:GetService("Players")
-- player settings (set by the SETTINGS menu): sound volume, field of view, candy blood
local function setting(name, default)
	local p = Players.LocalPlayer
	local v = p and p:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end
Feel.setting = setting

-- only Roblox's built-in sounds
local SOUNDS = {
	Hit = "rbxasset://sounds/action_jump_land.mp3", Swing = "rbxasset://sounds/swordlunge.wav",
	Shot = "rbxasset://sounds/snap.mp3", Boom = "rbxasset://sounds/collide.wav", Beat = "rbxasset://sounds/bass.wav",
	Splat = "rbxasset://sounds/splat.wav", Blast = "rbxasset://sounds/impact_explosion_03.mp3", Ding = "rbxasset://sounds/electronicpingshort.wav", Growl = "rbxasset://sounds/uuhhh.mp3",
}
function Feel.sound(name, volume, pitch, position)
	local s = Instance.new("Sound")
	s.SoundId = SOUNDS[name]
	s.Volume = (volume or 0.6) * setting("SfxVolume", 1)
	s.PlaybackSpeed = pitch or 1
	local holder = SoundService
	if position then
		holder = Instance.new("Attachment")
		holder.Parent = workspace.Terrain
		holder.WorldPosition = position
		s.RollOffMaxDistance = 120
		Debris:AddItem(holder, 4)
	end
	s.Parent = holder
	s:Play()
	Debris:AddItem(s, 4)
end

function Feel.lunge(character, power)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	root.AssemblyLinearVelocity += root.CFrame.LookVector * power
	Feel.sound("Swing", 0.35, 0.9 + math.random() * 0.2)
end

function Feel.hit(power)
	power = tonumber(power) or 30
	Feel.sound("Hit", 0.9, math.clamp(1.4 - power / 150, 0.6, 1.3))
	local cam = workspace.CurrentCamera
	local fov = setting("Fov", 70)
	cam.FieldOfView = fov - math.clamp(power / 12, 2, 9)
	TweenService:Create(cam, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { FieldOfView = fov }):Play()
end

-- Gunshots built from Roblox's own sounds: a sharp crack, a distorted low body and a
-- short echo tail. Caliber sets the pitch, so a .308 booms and a 9mm snaps.
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("ChaosConfig"))
local function layer(id, volume, pitch, parent, effects)
	local s = Instance.new("Sound")
	s.SoundId, s.Volume, s.PlaybackSpeed = id, volume * setting("SfxVolume", 1), pitch
	s.RollOffMaxDistance, s.RollOffMinDistance = 260, 12
	for _, e in effects or {} do
		e.Parent = s
	end
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 3)
	return s
end
function Feel.gunshot(info, position)
	local cal = Config.Calibers[info.Caliber or "9mm"] or Config.Calibers["9mm"]
	local holder = SoundService
	if position then
		holder = Instance.new("Attachment")
		holder.Parent = workspace.Terrain
		holder.WorldPosition = position
		Debris:AddItem(holder, 3)
	end
	local jitter = 0.95 + math.random() * 0.1
	local dist = Instance.new("DistortionSoundEffect")
	dist.Level = 0.75
	local eq = Instance.new("EqualizerSoundEffect")
	eq.LowGain, eq.MidGain, eq.HighGain = 8, 0, -4
	local echo = Instance.new("EchoSoundEffect")
	echo.Delay, echo.Feedback, echo.WetLevel, echo.DryLevel = 0.11, 0.3, -6, 0
	layer("rbxasset://sounds/snap.mp3", 1.1, cal.Crack * jitter, holder)
	layer("rbxasset://sounds/collide.wav", 1.4, cal.Body * jitter, holder, { dist, eq, echo })
	layer("rbxasset://sounds/collide.wav", 0.5, cal.Body * 0.5 * jitter, holder)
	-- the action cycling
	if info.Caliber == "12 gauge" or info.Caliber == ".308" then
		task.delay(info.Caliber == ".308" and 0.45 or 0.3, function()
			if holder.Parent or holder == SoundService then
				layer("rbxasset://sounds/switch.wav", 0.6, 0.55, holder)
				task.wait(0.15)
				layer("rbxasset://sounds/clickfast.wav", 0.5, 0.7, holder)
			end
		end)
	else
		layer("rbxasset://sounds/clickfast.wav", 0.25, 1.5, holder)
	end
end
function Feel.shot(info)
	Feel.gunshot(info)
end

-- Stylized blood: bright cartoon red, round drops and splats that fade fast. No gibs, no wounds.
local RED = { Color3.fromRGB(215, 24, 48), Color3.fromRGB(160, 8, 32), Color3.fromRGB(240, 60, 70) }
local CANDY = { Color3.fromRGB(255, 120, 200), Color3.fromRGB(120, 220, 255), Color3.fromRGB(255, 230, 110) }
Feel.BLOOD = RED
-- "Candy" in settings swaps blood for sprinkles: every lookup goes through this table
local BLOOD = setmetatable({}, { __index = function(_, i)
	return (setting("CandyGore", false) and CANDY or RED)[i]
end })
local splats = {}
local function splatAt(result, size)
	if not result then
		return
	end
	local p = Instance.new("Part")
	p.Name = "Splat"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.06, size, size * (0.75 + math.random() * 0.4))
	p.CFrame = CFrame.lookAt(result.Position + result.Normal * 0.04, result.Position + result.Normal * 2) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(math.random() * 6, 0, 0)
	p.Color = BLOOD[math.random(2)]
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = 0.15
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = workspace.CurrentCamera
	table.insert(splats, p)
	if #splats > 40 then
		table.remove(splats, 1):Destroy()
	end
	task.delay(6, function()
		if p.Parent then
			TweenService:Create(p, TweenInfo.new(2), { Transparency = 1 }):Play()
			Debris:AddItem(p, 2.1)
		end
	end)
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
function Feel.gore(position, direction)
	if typeof(position) ~= "Vector3" or typeof(direction) ~= "Vector3" or (workspace.CurrentCamera.CFrame.Position - position).Magnitude > 110 then
		return
	end
	local at = Instance.new("Attachment")
	at.Parent = workspace.Terrain
	at.WorldCFrame = CFrame.lookAt(position, position + direction + Vector3.new(0, 0.01, 0))
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(BLOOD[3], BLOOD[2])
	e.Size = NumberSequence.new(0.45, 0.05)
	e.Lifetime = NumberRange.new(0.25, 0.5)
	e.Speed = NumberRange.new(10, 22)
	e.SpreadAngle = Vector2.new(35, 35)
	e.Acceleration = Vector3.new(0, -60, 0)
	e.EmissionDirection = Enum.NormalId.Front
	e.Rate = 0
	e.Parent = at
	e:Emit(12)
	Debris:AddItem(at, 1)
	for _ = 1, 3 do
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * (0.2 + math.random() * 0.2)
		p.Color = BLOOD[math.random(2)]
		p.Material = Enum.Material.SmoothPlastic
		p.CanQuery, p.CanTouch, p.CanCollide = false, false, false
		p.Position = position
		p.Parent = workspace.CurrentCamera
		p.AssemblyLinearVelocity = direction * (8 + math.random() * 12) + Vector3.new(math.random(-8, 8), math.random(6, 14), math.random(-8, 8))
		Debris:AddItem(p, 1.2)
	end
	-- a splat on the floor below and on whatever is behind
	local minions = workspace:FindFirstChild("Minions")
	rayParams.FilterDescendantsInstances = { workspace.CurrentCamera, minions, game.Players.LocalPlayer.Character }
	splatAt(workspace:Raycast(position, Vector3.new(direction.X * 3, -9, direction.Z * 3), rayParams), 1.2 + math.random() * 1.4)
	if math.random() < 0.6 then
		splatAt(workspace:Raycast(position, direction.Unit * 7, rayParams), 0.8 + math.random())
	end
	Feel.sound("Splat", 0.4, 0.9 + math.random() * 0.3, position)
end

-- Walls coming apart (from Destruct on the server)
local function burst(position, normal, color, count, speed, size, life, texture)
	local at = Instance.new("Attachment")
	at.Parent = workspace.Terrain
	at.WorldCFrame = CFrame.lookAt(position, position + (normal or Vector3.yAxis))
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.4), NumberSequenceKeypoint.new(1, size) })
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Drag = 3
	e.Acceleration = Vector3.new(0, -4, 0)
	e.EmissionDirection = Enum.NormalId.Front
	e.Rate = 0
	if texture then
		e.Texture = texture
	end
	e.Parent = at
	e:Emit(count)
	Debris:AddItem(at, life + 0.5)
	return e
end
function Feel.destruct(kind, position, normal, color, size)
	if typeof(position) ~= "Vector3" or (workspace.CurrentCamera.CFrame.Position - position).Magnitude > 160 then
		return
	end
	size = tonumber(size) or 1
	if kind == "Dust" then
		burst(position, normal, color or Color3.new(0.9, 0.9, 0.9), math.floor(5 * size), 9, 1.3 * size, 1.1)
		Feel.sound("Hit", 0.6, 0.55 + math.random() * 0.2, position)
	elseif kind == "Impact" then
		burst(position, normal, color or Color3.new(0.8, 0.8, 0.8), 5, 12, 0.8, 0.5)
		if size == 2 then
			local e = burst(position, normal, Color3.fromRGB(255, 210, 120), 8, 30, 0.15, 0.25)
			e.LightEmission = 1
			Feel.sound("Ding", 0.25, 1.6 + math.random() * 0.4, position)
		end
	elseif kind == "Sparks" or kind == "Chew" then
		local e = burst(position, normal, Color3.fromRGB(255, 200, 110), kind == "Chew" and 10 or 18, 26, 0.18, 0.35)
		e.LightEmission = 1
		e.Acceleration = Vector3.new(0, -60, 0)
		-- no explosion sound here: chewing and peeling metal scrape and crunch (the boom is saved for smash-throughs)
		Feel.sound("Hit", kind == "Chew" and 0.45 or 0.55, kind == "Chew" and 0.45 + math.random() * 0.15 or 1.5 + math.random() * 0.3, position)
		if kind == "Chew" then
			Feel.sound("Growl", 0.3, 1.3 + math.random() * 0.3, position)
		end
	elseif kind == "Smash" then
		-- something flew THROUGH the wall: the one place walls go boom
		burst(position, normal, color or Color3.new(0.85, 0.8, 0.75), math.floor(10 * size), 22, 1.6, 1.2)
		Feel.sound("Blast", math.clamp(0.55 * size, 0.5, 1.1), 0.9 + math.random() * 0.2, position)
		Feel.sound("Hit", 1, 0.45, position)
	elseif kind == "Thud" then
		Feel.sound("Hit", math.clamp(0.4 * size, 0.3, 1), 0.6, position)
	end
end

function Feel.boom(position, radius)
	local b = Instance.new("Part")
	b.Shape = Enum.PartType.Ball
	b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, false, false, false
	b.Material = Enum.Material.Neon
	b.Color = Color3.fromRGB(255, 200, 120)
	b.Size = Vector3.one * 2
	b.Position = position
	b.Parent = workspace.CurrentCamera
	TweenService:Create(b, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 1.8, Transparency = 1, Color = Color3.fromRGB(255, 90, 170) }):Play()
	Debris:AddItem(b, 0.4)
	for _ = 1, 14 do -- confetti
		local p = Instance.new("Part")
		p.Size = Vector3.new(0.6, 0.1, 0.4)
		p.Color = Color3.fromHSV(math.random(), 0.55, 1)
		p.Material = Enum.Material.Neon
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.Position = position
		p.Parent = workspace.CurrentCamera
		p.AssemblyLinearVelocity = Vector3.new(math.random(-40, 40), math.random(20, 60), math.random(-40, 40))
		Debris:AddItem(p, 1.6)
	end
	Feel.sound("Boom", 1, 0.5, position)
end

return Feel
