--[[
	HOOD CAMERA (LocalScript, goes in StarterPlayer > StarterPlayerScripts)

	First person by default. Press V (or scroll out) for third person; V again
	(or scroll all the way in) goes back. In third person SHIFT is shift lock:
	off = free mouse (hold right-click to turn the camera), you face where you walk;
	on = mouse locked to the middle, you face where you aim, camera over your shoulder. The switch glides
	instead of snapping, and in third person the camera never goes through walls.
	Knocked down, DOWNED or giving CPR: the camera pulls out behind your body
	(instead of sitting inside a flopping head) and slides back in when you're up.
	Getting in and out of a golf cart blends smoothly too.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gameSettings = UserSettings():GetService("UserGameSettings")

local THIRD_DISTANCE = 9 -- how far back third person sits
local MIN_DISTANCE, MAX_DISTANCE = 4, 14 -- scroll range in third person
local SHOULDER = Vector3.new(1.7, 0.5, 0) -- over the right shoulder
local DOWN_DISTANCE = 10 -- how far back the camera sits while you're on the ground
local BLEND_TIME = 0.35 -- seconds to glide between camera styles

local wantThird = false
local shiftLock = false
local shoulderAmount = 0 -- 0 = centred behind you, 1 = over the shoulder (shift lock)
local distance, targetDistance = 0, 0 -- boom length (0 = in your head)
local boom = 0 -- boom length after walls push it in
local yaw, pitch = 0, 0
local focusPos = nil
local lastMode = nil
local blendFrom, blendStart = nil, 0
local lastFrameCF = nil -- where the camera ended up last frame (the blend starts from here)
local gamepadLook = Vector2.zero
local touchDelta = Vector2.zero

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude

local function parts()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, root
end

local function mode()
	local character, humanoid, root = parts()
	if not root or not humanoid or humanoid.Health <= 0 then
		return "Dead"
	elseif humanoid.SeatPart and humanoid.SeatPart.Parent and game:GetService("CollectionService"):HasTag(humanoid.SeatPart.Parent, "GolfCart") then
		return "Cart" -- (CartClient runs the cart camera; chairs keep the normal camera, free to look around)
	elseif character:GetAttribute("Ragdolled") or character:GetAttribute("Downed") or character:GetAttribute("GivingCPR") then
		return "Down"
	elseif wantThird or distance > 0.05 then
		return "Third"
	end
	return "First"
end

-- pick up wherever the camera is looking right now
local function syncAngles()
	local look = workspace.CurrentCamera.CFrame.LookVector
	yaw = math.atan2(-look.X, -look.Z)
	pitch = math.asin(math.clamp(look.Y, -1, 1))
	focusPos = nil -- always start from your character, never from wherever the camera was
end

-- slide the camera from `from` toward `to`, stopping short of anything solid
local function sweep(character, from, to)
	local dir = to - from
	if dir.Magnitude < 1e-3 then
		return dir.Magnitude
	end
	local ignore = { character }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _ = 1, 5 do
		castParams.FilterDescendantsInstances = ignore
		local hit = workspace:Spherecast(from, 0.45, dir, castParams)
		if not hit then
			return dir.Magnitude
		end
		if hit.Instance.Transparency > 0.9 or not hit.Instance.CanCollide then
			table.insert(ignore, hit.Instance) -- see-through stuff doesn't block the view
		else
			return math.max(0, hit.Distance - 0.1)
		end
	end
	return dir.Magnitude
end

local function setThird(on)
	wantThird = on
	targetDistance = on and THIRD_DISTANCE or 0
	player:SetAttribute("CamFirst", not on) -- the cart camera follows your view choice too
end
setThird(false)
player.CameraMode = Enum.CameraMode.LockFirstPerson -- (third person is this script's own camera)

-- Roblox's own shift lock can't drive this camera, so ours replaces it
-- (it's switched off in StarterPlayer > EnableMouseLockOption)
ContextActionService:BindActionAtPriority("HoodShiftLock", function(_, state)
	if state == Enum.UserInputState.Begin then
		shiftLock = not shiftLock
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)

ContextActionService:BindAction("HoodView", function(_, state)
	if state == Enum.UserInputState.Begin then
		setThird(not wantThird)
	end
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.V, Enum.KeyCode.ButtonR3)
ContextActionService:SetTitle("HoodView", "VIEW")
ContextActionService:SetPosition("HoodView", UDim2.new(1, -330, 1, -230))

-- Roblox's own shift lock can't drive this camera, so ours replaces it
-- (it's switched off in StarterPlayer > EnableMouseLockOption)

UserInputService.InputChanged:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		local z = input.Position.Z
		if not wantThird and z < 0 then
			setThird(true) -- scroll out of your head
		elseif wantThird then
			if z > 0 and targetDistance <= MIN_DISTANCE + 0.01 then
				setThird(false) -- scrolled all the way in
			else
				targetDistance = math.clamp(targetDistance - z * 1.5, MIN_DISTANCE, MAX_DISTANCE)
			end
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local v = Vector2.new(input.Position.X, input.Position.Y)
		gamepadLook = v.Magnitude > 0.15 and v or Vector2.zero
	elseif input.UserInputType == Enum.UserInputType.Touch and not processed then
		touchDelta += Vector2.new(input.Delta.X, input.Delta.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		gamepadLook = Vector2.zero
	end
end)

-- right after the normal camera: run third person / the knocked-down camera
RunService:BindToRenderStep("HoodCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local camera = workspace.CurrentCamera
	local character, humanoid, root = parts()
	local m = mode()
	-- the normal camera must follow THIS character (after a respawn or the move from
	-- the lobby it could still be on the old one, which sent first person back to the lobby)
	if humanoid and m ~= "Cart" and m ~= "Dead" and camera.CameraSubject ~= humanoid then
		camera.CameraSubject = humanoid
	end
	if m ~= lastMode then
		-- first <-> third already glides (the boom grows out of your head), everything else blends
		local smoothSwap = (lastMode == "First" and m == "Third") or (lastMode == "Third" and m == "First")
		if lastMode ~= nil and not smoothSwap and m ~= "Dead" then
			blendFrom, blendStart = lastFrameCF or camera.CFrame, os.clock()
		end
		if (m == "Third" or m == "Down") and lastMode ~= "Third" and lastMode ~= "Down" then
			syncAngles()
			if m == "Down" or lastMode ~= "First" then
				distance = m == "Down" and 0 or distance
			end
			boom = distance
		end
		if m == "First" or m == "Dead" or m == "Cart" then
			if m ~= "Cart" then
				camera.CameraType = Enum.CameraType.Custom
			end
			if humanoid and lastMode == "Third" and not character:GetAttribute("Ragdolled") then
				humanoid.AutoRotate = true
			end
		end
		lastMode = m
	end
	if m ~= "Third" and m ~= "Down" then
		if m ~= "Cart" then
			distance = 0
		end
		touchDelta = Vector2.zero
		return
	end

	camera.CameraType = Enum.CameraType.Scriptable
	-- shift lock (or knocked down from first person): mouse stays in the middle and steers.
	-- Otherwise the mouse is free and right-click drags the camera, like normal Roblox.
	local locked = shiftLock or (m == "Down" and not wantThird)
	local dragging = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	if locked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	else
		UserInputService.MouseBehavior = dragging and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
	end
	-- look around: mouse, gamepad right stick, touch drag
	local md = (locked or dragging) and UserInputService:GetMouseDelta() * 0.0045 * gameSettings.MouseSensitivity or Vector2.zero
	local d = md + touchDelta * 0.008 + Vector2.new(gamepadLook.X, -gamepadLook.Y) * dt * 4
	touchDelta = Vector2.zero
	yaw -= d.X
	pitch = math.clamp(pitch - d.Y, -1.35, 1.35)

	-- how far back we want to be: glides out of / back into your head
	local want = m == "Down" and DOWN_DISTANCE or targetDistance
	local step = math.max(math.abs(want - distance) * math.min(1, dt * 10), dt * 6)
	distance = want > distance and math.min(want, distance + step) or math.max(want, distance - step)
	if m == "Third" and not wantThird and distance <= 0.05 then
		distance = 0
	end

	-- what we orbit: your head on foot, your chest when you're on the ground
	local goal
	if m == "Down" then
		local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or root
		goal = torso.Position + Vector3.new(0, 1.2, 0)
	else
		goal = (root.CFrame * CFrame.new(humanoid.CameraOffset)).Position + Vector3.new(0, 1.5, 0)
	end
	if not focusPos or (focusPos - goal).Magnitude > 25 then
		focusPos = goal -- teleported (round start, respawn): jump straight there
	else
		focusPos = focusPos:Lerp(goal, math.min(1, dt * 14))
	end

	local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	shoulderAmount += (((m == "Third" and shiftLock) and 1 or 0) - shoulderAmount) * math.min(1, dt * 10)
	local shoulder = rot:VectorToWorldSpace(SHOULDER * math.clamp(distance / THIRD_DISTANCE, 0, 1) * shoulderAmount)
	-- shoulder first, then straight back, each stopped by walls
	local side = sweep(character, focusPos, focusPos + shoulder)
	local pivot = focusPos + (shoulder.Magnitude > 1e-3 and shoulder.Unit * side or Vector3.zero)
	local free = sweep(character, pivot, pivot - rot.LookVector * distance)
	local reach = math.min(distance, free)
	if reach < boom then
		boom = reach -- a wall: pull in right away
	else
		boom += (reach - boom) * math.min(1, dt * 6) -- clear again: ease back out
	end
	camera.CFrame = CFrame.new(pivot - rot.LookVector * boom) * rot
	camera.Focus = CFrame.new(pivot)

	-- on foot with shift lock your body turns with the camera; without it you face where you walk
	if m == "Third" and not shiftLock and not character:GetAttribute("Ragdolled") then
		humanoid.AutoRotate = true
	elseif m == "Third" and not character:GetAttribute("Ragdolled") then
		humanoid.AutoRotate = false
		local look = root.CFrame.LookVector
		local current = math.atan2(-look.X, -look.Z)
		local diff = (yaw - current + math.pi) % (2 * math.pi) - math.pi
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, current + diff * math.min(1, dt * 18), 0)
	end
end)

-- after the body-visibility code: show your body in third person (hide it when the camera is close)
RunService:BindToRenderStep("HoodCameraBody", Enum.RenderPriority.Camera.Value + 5, function()
	if lastMode ~= "Third" and lastMode ~= "Down" then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local hide = boom < 1.6
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = hide and 1 or 0
		end
	end
end)

-- last of all: first person never pokes through walls, and style changes blend
RunService:BindToRenderStep("HoodCameraFinish", Enum.RenderPriority.Camera.Value + 6, function()
	local camera = workspace.CurrentCamera
	local character, _, root = parts()
	if lastMode == "First" and root and camera.CameraType == Enum.CameraType.Custom then
		-- no looking straight up/down into your own neck; looking down eases the eye a touch
		-- forward so you see your legs, not the inside of your chest
		local look = camera.CFrame.LookVector
		local pitch = math.asin(math.clamp(look.Y, -1, 1))
		local yaw = math.atan2(-look.X, -look.Z)
		local clamped = math.clamp(pitch, -1.25, 1.3)
		local pos = camera.CFrame.Position
		local flatLook = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
		pos += flatLook * (0.45 * math.clamp(-clamped / 1.25, 0, 1))
		camera.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(clamped, 0, 0)
		local from = root.Position
		local to = camera.CFrame.Position
		local dir = to - from
		if dir.Magnitude > 0.05 then
			local ignore = { character }
			for _, p in Players:GetPlayers() do
				if p.Character then
					table.insert(ignore, p.Character)
				end
			end
			castParams.FilterDescendantsInstances = ignore
			local hit = workspace:Raycast(from, dir, castParams)
			if hit and hit.Instance.CanCollide and hit.Instance.Transparency < 0.9 then
				local safe = from + dir.Unit * math.max(0, hit.Distance - 0.3)
				camera.CFrame = CFrame.new(safe) * camera.CFrame.Rotation
			end
		end
	end
	if blendFrom then
		local t = (os.clock() - blendStart) / BLEND_TIME
		if t >= 1 or (blendFrom.Position - camera.CFrame.Position).Magnitude > 60 then
			blendFrom = nil
		else
			local e = 1 - (1 - t) ^ 3
			camera.CFrame = blendFrom:Lerp(camera.CFrame, e)
		end
	end
	lastFrameCF = camera.CFrame
end)

player.CharacterAdded:Connect(function()
	lastMode, blendFrom, focusPos, lastFrameCF = nil, nil, nil, nil
	distance, boom = wantThird and THIRD_DISTANCE or 0, 0
end)
