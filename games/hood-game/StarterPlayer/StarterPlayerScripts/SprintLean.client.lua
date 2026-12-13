--[[
	SPRINT LEAN (LocalScript, StarterPlayerScripts)
	Everyone on your screen leans a touch into their turns (up to about 6 degrees) and tips
	forward a little at sprint speed. Smoothed, body only (the camera doesn't move).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MAX_ROLL = math.rad(6)
local MAX_PITCH = math.rad(4)
local state = setmetatable({}, { __mode = "k" }) -- [character] = { yaw, roll, pitch, joint, applied }

-- the hip-to-root joint: a Motor6D on older avatars, an AnimationConstraint on newer ones
local function rootJoint(character)
	for _, j in character:GetDescendants() do
		if (j.Name == "Root" or j.Name == "RootJoint") and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) and not j:FindFirstAncestor("RagdollJoints") then
			return j
		end
	end
end

RunService.Stepped:Connect(function(_, dt)
	dt = math.min(dt, 0.1)
	for _, p in Players:GetPlayers() do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid then
			continue
		end
		local s = state[character]
		if not s then
			s = { roll = 0, pitch = 0, joint = rootJoint(character) }
			state[character] = s
		end
		local joint = s.joint
		if not joint or not joint.Parent then
			s.joint = rootJoint(character)
			continue
		end
		-- never stack on our own last frame
		if s.applied and joint.Transform == s.applied.result then
			joint.Transform = s.applied.base
		end
		local look = root.CFrame.LookVector
		local yaw = math.atan2(-look.X, -look.Z)
		local turn = s.yaw and ((yaw - s.yaw + math.pi) % (2 * math.pi) - math.pi) / math.max(dt, 1e-3) or 0
		s.yaw = yaw
		local v = root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local upright = humanoid:GetState() == Enum.HumanoidStateType.Running and not humanoid.SeatPart and not character:GetAttribute("Ragdolled")
		local fast = upright and math.clamp((speed - 12) / 10, 0, 1) or 0
		local wantRoll = math.clamp(-turn * 0.05 * fast, -MAX_ROLL, MAX_ROLL)
		local wantPitch = MAX_PITCH * fast
		local k = 1 - math.exp(-dt * 6)
		s.roll += (wantRoll - s.roll) * k
		s.pitch += (wantPitch - s.pitch) * k
		if math.abs(s.roll) + math.abs(s.pitch) < 1e-3 then
			s.applied = nil
			continue
		end
		local base = joint.Transform
		joint.Transform = base * CFrame.Angles(-s.pitch, 0, s.roll)
		s.applied = { base = base, result = joint.Transform }
	end
end)
