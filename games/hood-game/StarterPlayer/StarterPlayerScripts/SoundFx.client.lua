--[[
	SOUND FX (LocalScript, StarterPlayerScripts)
	Gunshots that ring out: a loud crack at the gun, and a muffled echo rolling back off the
	town a beat later (later and quieter the further away you are). Bullet impacts where
	shots land. Ragdolls thud when they hit the ground or a wall, harder the faster they land.
	Sound ids live in ReplicatedStorage > HoodSounds (SoundFxServer).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local sounds = ReplicatedStorage:WaitForChild("HoodSounds")
local gunFx = ReplicatedStorage:WaitForChild("GunFx")

local last = {}
local function play(name, position, scale, delay, effects)
	local id = sounds:GetAttribute(name)
	if not id or os.clock() - (last[name] or 0) < (sounds:GetAttribute(name .. "Cooldown") or 0.08) then
		return
	end
	last[name] = os.clock()
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (sounds:GetAttribute(name .. "Volume") or 1) * (scale or 1)
	s.PlaybackSpeed = (sounds:GetAttribute(name .. "Pitch") or 1) * (0.94 + math.random() * 0.12)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = sounds:GetAttribute(name .. "Range") or 150
	if effects then
		effects(s)
	end
	s.Parent = holder
	task.delay(delay or 0, function()
		s:Play()
	end)
	task.delay((delay or 0) + 7, holder.Destroy, holder)
end

local function listener()
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

-- shots: crack, echo tail, impact
gunFx.OnClientEvent:Connect(function(kind, tool, hitPosition, direction, hit)
	if kind ~= "Fire" or not tool then
		return
	end
	local handle = tool:FindFirstChild("Handle")
	local from = handle and handle.Position or (typeof(hitPosition) == "Vector3" and hitPosition) or listener()
	play("GunShot", from, 1)
	local dist = (from - listener()).Magnitude
	-- the echo off the buildings: it comes back later and duller the further you are
	play("GunEcho", from, math.clamp(1.1 - dist / 900, 0.35, 1), 0.12 + dist / 900, function(s)
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -14 - math.min(dist / 40, 12)
		eq.MidGain = -4
		eq.LowGain = 2
		eq.Parent = s
		local reverb = Instance.new("ReverbSoundEffect")
		reverb.DecayTime = 2.2
		reverb.WetLevel = -2
		reverb.DryLevel = -6
		reverb.Parent = s
	end)
	if typeof(hitPosition) == "Vector3" and typeof(hit) == "Instance" and hit:IsA("BasePart") then
		local body = hit:FindFirstAncestorOfClass("Model")
		if not (body and body:FindFirstChildOfClass("Humanoid")) then
			play("BulletImpact", hitPosition, 1)
			if math.random() < 0.2 then
				play("Ricochet", hitPosition, 0.8, 0.03)
			end
		end
	end
end)

-- ragdolls thudding into the ground and walls: watch how suddenly the torso stops
local prevSpeed = setmetatable({}, { __mode = "k" })
local lastThud = setmetatable({}, { __mode = "k" })
local function bodies()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, npc in CollectionService:GetTagged("ShopNPC") do
		table.insert(list, npc)
	end
	local stalkers = workspace:FindFirstChild("Stalkers")
	for _, s in (stalkers and stalkers:GetChildren() or {}) do
		table.insert(list, s)
	end
	return list
end
local clock = 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	if clock < 0.1 then
		return
	end
	clock = 0
	local ear = listener()
	for _, body in bodies() do
		local torso = body:FindFirstChild("UpperTorso") or body:FindFirstChild("Torso")
		if torso and body:GetAttribute("Ragdolled") and (torso.Position - ear).Magnitude < 150 then
			local speed = torso.AssemblyLinearVelocity.Magnitude
			local before = prevSpeed[body] or 0
			prevSpeed[body] = speed
			local drop = before - speed
			if drop > 12 and os.clock() - (lastThud[body] or 0) > 0.3 then
				lastThud[body] = os.clock()
				play(drop > 30 and "BodyThudHeavy" or "BodyThud", torso.Position, math.clamp(drop / 35, 0.35, 1.4))
			end
		else
			prevSpeed[body] = nil
		end
	end
end)
