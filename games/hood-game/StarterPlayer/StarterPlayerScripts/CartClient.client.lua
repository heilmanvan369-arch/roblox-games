--[[
	GOLF CARTS - your side (LocalScript, goes in StarterPlayer > StarterPlayerScripts)

	Walk up to a cart and press E (Drive / Ride). Driving: W/S gas and brake,
	A/D steer, SPACE handbrake (slide it round corners), E to get out.
	It handles like a car in GTA: it builds speed, the controls ease in instead of
	snapping, steering is sharp when slow and lazier when you're flying, and the
	camera swings in behind you. Only runs while you're in a cart.
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local dials = ReplicatedStorage:WaitForChild("CartDials", 30)
local remote = ReplicatedStorage:WaitForChild("CartAction", 30)

local function D(name, default)
	local v = dials and dials:GetAttribute(name)
	return v == nil and default or v
end

local BRAKE_FORCE = 3000 -- what the cart is left with when nobody's driving (matches the map's setting)

local driving = nil -- { seat, chassis, drive, turn, speed, velocity, yaw, throttle, steer, lastBump }
local riding = nil -- { seat, cart, chassis, camPos, camLook, roll, baseFov }  (any seat: chase camera + E to get out)
local handbrake = false

local function stopDriving()
	if driving then
		-- hand the brakes back exactly as the server set them
		driving.drive.MaxForce = BRAKE_FORCE
		driving.drive.PlaneVelocity = Vector2.zero
		driving.turn.MaxTorque = BRAKE_FORCE
		driving.turn.AngularVelocity = Vector3.zero
		driving = nil
	end
	handbrake = false
	ContextActionService:UnbindAction("CartHandbrake")
end

local function stopRiding()
	if riding then
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = riding.baseFov
		riding = nil
	end
	ContextActionService:UnbindAction("CartExit")
end

local function onSeat(seat)
	stopDriving()
	local cart = seat and seat.Parent
	if not cart or not CollectionService:HasTag(cart, "GolfCart") or not cart:FindFirstChild("Chassis") then
		stopRiding()
		return
	end
	if not riding then
		-- the chase camera starts where your view already is and swings out from there
		local camCF = workspace.CurrentCamera.CFrame
		local camLook = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
		riding = {
			baseFov = workspace.CurrentCamera.FieldOfView,
			camPos = camCF.Position,
			camLook = camLook.Magnitude > 0.01 and camLook.Unit or nil,
		}
	end
	riding.seat, riding.cart, riding.chassis = seat, cart, cart.Chassis
	ContextActionService:BindActionAtPriority("CartExit", function(_, state)
		if state == Enum.UserInputState.Begin then
			remote:FireServer("Exit")
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
	if not seat:IsA("VehicleSeat") or seat.Name ~= "DriveSeat" then
		return
	end
	local chassis = cart.Chassis
	local drive = chassis:FindFirstChild("Drive")
	local turn = chassis:FindFirstChild("Turn")
	if not drive or not turn then
		return
	end
	local look = chassis.CFrame.LookVector
	local v = chassis.AssemblyLinearVelocity
	local flatV = Vector3.new(v.X, 0, v.Z)
	driving = {
		seat = seat,
		chassis = chassis,
		drive = drive,
		turn = turn,
		speed = flatV:Dot(Vector3.new(look.X, 0, look.Z)),
		velocity = flatV,
		yaw = 0,
		throttle = 0,
		steer = 0,
		lastBump = cart:GetAttribute("HitBump") or 0,
	}
	-- SPACE is the handbrake while you drive (sink it so it doesn't jump you out)
	ContextActionService:BindActionAtPriority("CartHandbrake", function(_, state)
		handbrake = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonB)
end

local function watchCharacter(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	local lastCart = nil
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local seat = humanoid.SeatPart
		if not seat and lastCart then
			remote:FireServer("Left", lastCart) -- slow = step out, fast = bail (the server decides)
		end
		lastCart = seat and seat.Parent and CollectionService:HasTag(seat.Parent, "GolfCart") and seat.Parent or nil
		onSeat(seat)
	end)
	humanoid.Died:Connect(function()
		stopDriving()
		stopRiding()
	end)
end
-- a slow exit: step out and stand still instead of sliding off with the cart's speed
remote.OnClientEvent:Connect(function(kind)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if kind == "StepOut" and root then
		for _ = 1, 3 do
			root.AssemblyLinearVelocity = Vector3.new(0, math.min(root.AssemblyLinearVelocity.Y, 0), 0)
			root.AssemblyAngularVelocity = Vector3.zero
			RunService.Heartbeat:Wait()
		end
	end
end)

player.CharacterAdded:Connect(function(character)
	stopDriving()
	stopRiding()
	watchCharacter(character)
end)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end

RunService.Heartbeat:Connect(function(dt)
	local d = driving
	if not d then
		return
	end
	if not d.seat.Parent or not d.chassis.Parent then
		stopDriving()
		return
	end
	-- ran someone over: the impact knocks speed off
	local bump = d.chassis.Parent:GetAttribute("HitBump")
	if bump and bump ~= d.lastBump then
		d.lastBump = bump
		d.speed *= 0.55
		d.velocity *= 0.55
	end
	local top = D("TopSpeed", 40)
	-- nitro (bought on the office computer, N while driving): flat out for a few seconds
	local nitro = (player:GetAttribute("NitroUntil") or 0) > os.clock()
	if nitro then
		top = player:GetAttribute("NitroSpeed") or 70
	end
	-- smooth the controls: nothing snaps
	local wantSteer = d.seat.SteerFloat
	d.throttle += (d.seat.ThrottleFloat - d.throttle) * math.min(1, dt * 5)
	d.steer += (wantSteer - d.steer) * math.min(1, dt * (wantSteer == 0 and 7 or 4.5))
	local throttle, steer = d.throttle, d.steer
	-- burnout: gas + brake (W+S), or handbrake + gas, while (nearly) stopped
	local UIS = game:GetService("UserInputService")
	local gas = UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.Up)
	local brakeKey = UIS:IsKeyDown(Enum.KeyCode.S) or UIS:IsKeyDown(Enum.KeyCode.Down)
	local burnout = gas and (brakeKey or handbrake) and math.abs(d.speed) < 8

	-- speed: pull hard off the line, ease toward top speed, brake before reversing
	local target, rate
	if burnout then
		target, rate = 0, 40
	elseif handbrake then
		target, rate = 0, D("HandbrakeDecel", 30)
	elseif math.abs(throttle) < 0.05 then
		target, rate = 0, D("Coast", 9)
	elseif (throttle > 0 and d.speed < -0.5) or (throttle < 0 and d.speed > 0.5) then
		target, rate = 0, D("Braking", 55)
	elseif throttle > 0 then
		target = throttle * top
		rate = D("Acceleration", 24) * (1 - 0.55 * math.clamp(d.speed / top, 0, 1)) * (nitro and 3 or 1)
	else
		target, rate = throttle * D("ReverseSpeed", 14), D("Acceleration", 24) * 0.6
	end
	d.speed += math.clamp(target - d.speed, -rate * dt, rate * dt)

	-- steering: none standing still, sharp when slow, lazier at full speed, flips in reverse
	local frac = math.clamp(math.abs(d.speed) / top, 0, 1)
	local grip = math.clamp(math.abs(d.speed) / 6, 0, 1)
	local turnRate = D("TurnRate", 2.3) * grip * (1 - 0.45 * frac) * (handbrake and 1.5 or 1) * (d.speed >= 0 and 1 or -1)
	if burnout then
		-- the back end swings round on the spot
		turnRate = 1.7
		d.yaw += ((steer ~= 0 and -steer * turnRate or math.sin(os.clock() * 5) * 0.6) - d.yaw) * math.min(1, dt * 6)
	else
		d.yaw += (-steer * turnRate - d.yaw) * math.min(1, dt * 8)
	end
	-- a little body roll: the cart leans out of the turn, more the faster you go
	local cf = d.chassis.CFrame
	local wantLean = math.clamp(steer * frac * 0.07, -0.06, 0.06)
	local rollRate = math.clamp((cf.RightVector.Y - wantLean) * 6, -1.5, 1.5)
	d.turn.MaxTorque = 1e5
	d.turn.AngularVelocity = Vector3.new(0, d.yaw, 0) + cf.LookVector * rollRate

	-- the cart's movement follows its nose; on the handbrake the tyres let go and it slides
	local look = d.chassis.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.zAxis
	d.velocity = d.velocity:Lerp(flat * d.speed, math.min(1, dt * (handbrake and 2.2 or 9)))
	d.drive.MaxForce = 1e5
	d.drive.PlaneVelocity = Vector2.new(d.velocity.X, d.velocity.Z)

	-- CRASH: the cart suddenly lost a lot of speed it wanted to keep
	local actual = d.chassis.AssemblyLinearVelocity
	local actualFlat = Vector3.new(actual.X, 0, actual.Z)
	if d.lastActual and d.lastActual.Magnitude > 14 and d.lastActual.Magnitude - actualFlat.Magnitude > 12 and os.clock() > (d.crashCooldown or 0) then
		d.crashCooldown = os.clock() + 0.6
		local hitSpeed = d.lastActual.Magnitude
		remote:FireServer("Crash", hitSpeed)
		-- it eats the hit: speed gone, a bounce and a spin (but never a launch)
		d.speed *= 0.2
		d.velocity *= 0.2
		d.stunUntil = os.clock() + 0.45
		local mass = d.chassis.AssemblyMass
		d.chassis:ApplyImpulse(Vector3.new(0, math.min(hitSpeed, 40) * mass * 0.2, 0) - d.lastActual.Unit * hitSpeed * mass * 0.12)
		d.chassis:ApplyAngularImpulse(Vector3.new(0, (math.random() < 0.5 and -1 or 1) * hitSpeed * mass * 0.5, 0))
	end
	d.lastActual = actualFlat
	if os.clock() < (d.stunUntil or 0) then
		-- let physics have the cart for a moment so the bounce/spin actually shows
		d.drive.MaxForce = 1500
		d.turn.MaxTorque = 1500
	end
	local spin = d.chassis.AssemblyAngularVelocity
	if spin.Magnitude > 7 then
		d.chassis.AssemblyAngularVelocity = spin.Unit * 7
	end

	-- SLIDING: burnouts, handbrake drifts, sideways skids, hard braking, hard turns at speed
	local lateral = math.abs(actualFlat:Dot(cf.RightVector))
	local slip = 0
	if burnout then
		slip = 1
	elseif handbrake and actualFlat.Magnitude > 10 then
		slip = 0.85
	elseif lateral > 6 then
		slip = math.clamp(lateral / 14, 0, 1)
	elseif throttle < -0.5 and d.speed > 18 then
		slip = 0.6
	elseif math.abs(steer) > 0.75 and frac > 0.75 then
		slip = 0.45
	end
	if slip > 0.3 and os.clock() - (d.lastSlip or 0) > 0.12 then
		d.lastSlip = os.clock()
		remote:FireServer("Slip", slip, burnout)
	end

	-- spin the wheels for show
	local cart = d.chassis.Parent
	for _, name in { "WheelFL", "WheelFR", "WheelBL", "WheelBR" } do
		local wheel = cart:FindFirstChild(name)
		local weld = wheel and wheel:FindFirstChild("Spin")
		if weld then
			weld.C0 = weld.C0 * CFrame.Angles(-d.speed * dt, 0, 0)
		end
	end
end)

-- chase camera: swings round behind the cart, pulls back and widens with speed,
-- leans into turns, and never ends up inside a wall
local camParams = RaycastParams.new()
local UserInputService = game:GetService("UserInputService")
local wasRiding = false
RunService:BindToRenderStep("CartChaseCam", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local r = riding
	if not r then
		if wasRiding then
			wasRiding = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		return
	end
	wasRiding = true
	if not r.chassis.Parent then
		stopRiding()
		return
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local cf = r.chassis.CFrame
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	look = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
	local blended = r.camLook and r.camLook:Lerp(look, 1 - math.exp(-dt * 4)) or look
	r.camLook = blended.Magnitude > 0.01 and blended.Unit or look
	local speed = r.chassis.AssemblyLinearVelocity.Magnitude
	local yawRate = r.chassis.AssemblyAngularVelocity.Y
	-- free look: right-drag (or just move the mouse in first person) to look around;
	-- it swings back behind the cart once you're driving straight and leave the mouse alone
	local first = player:GetAttribute("CamFirst") == true
	local dragging = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	UserInputService.MouseBehavior = first and Enum.MouseBehavior.LockCenter or (dragging and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default)
	local md = (first or dragging) and UserInputService:GetMouseDelta() * 0.0045 or Vector2.zero
	if md.Magnitude > 0 then
		r.lookAt = os.clock()
	end
	r.freeYaw = (r.freeYaw or 0) - md.X
	r.freePitch = math.clamp((r.freePitch or 0) - md.Y, -0.9, 0.7)
	if os.clock() - (r.lookAt or 0) > 1.2 and speed > 6 and math.abs(yawRate) < 0.5 then
		local k = 1 - math.exp(-dt * 2.5)
		r.freeYaw -= r.freeYaw * k
		r.freePitch -= r.freePitch * k
	end
	local turnView = CFrame.fromAxisAngle(Vector3.yAxis, r.freeYaw)
	local viewLook = turnView * r.camLook
	if first then
		local head = player.Character and player.Character:FindFirstChild("Head")
		local eye = head and head.Position + Vector3.new(0, 0.35, 0) or cf.Position + Vector3.new(0, 4, 0)
		for _, p in player.Character:GetDescendants() do
			if p:IsA("BasePart") and (p == head or p.Parent:IsA("Accessory")) then
				p.LocalTransparencyModifier = 1 -- don't look out through your own head
			end
		end
		local dir = (viewLook * math.cos(r.freePitch) + Vector3.yAxis * math.sin(r.freePitch)).Unit
		camera.CFrame = CFrame.lookAt(eye, eye + dir)
		camera.FieldOfView = r.baseFov + math.clamp(speed / 40, 0, 1) * 8
		r.camPos, r.wasFirst = nil, true
		return
	end
	if r.wasFirst and player.Character then
		r.wasFirst = false
		for _, p in player.Character:GetDescendants() do
			if p:IsA("BasePart") then
				p.LocalTransparencyModifier = 0
			end
		end
	end
	local focus = cf.Position + Vector3.new(0, 3, 0)
	local back = (viewLook * math.cos(r.freePitch * 0.8) + Vector3.yAxis * math.sin(-r.freePitch * 0.8)).Unit
	local want = focus - back * (12 + speed * 0.08) + Vector3.new(0, 3.2, 0)
	camParams.FilterDescendantsInstances = { r.cart, player.Character }
	local hit = workspace:Raycast(focus, want - focus, camParams)
	if hit then
		want = hit.Position + (focus - want).Unit * 0.6
	end
	r.camPos = r.camPos and r.camPos:Lerp(want, 1 - math.exp(-dt * (md.Magnitude > 0 and 20 or 8))) or want
	r.roll = (r.roll or 0) + (math.clamp(yawRate * speed * 0.004, -0.12, 0.12) - (r.roll or 0)) * math.min(1, dt * 5)
	camera.CFrame = CFrame.lookAt(r.camPos, focus + viewLook * 6) * CFrame.Angles(0, 0, r.roll)
	camera.FieldOfView = r.baseFov + math.clamp(speed / 40, 0, 1) * 12
end)
