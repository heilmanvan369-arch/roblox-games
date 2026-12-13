-- ================================================================== Stage 9 client: ledges and vaulting
-- GTA-style free running, no buttons to learn:
--   * jump at a ledge you can reach and you GRAB it and hang there
--       SPACE (or push toward the wall + SPACE) pulls you up and over
--       push away from the wall / C lets go, push left/right shimmies along the ledge
--   * run at something waist-to-chest high and press SPACE: you plant a hand and VAULT over it
--   * run at something chest-to-head high and press SPACE: you scramble UP onto it
-- The body is moved by AlignPosition/AlignOrientation on your own character (it's yours, so it
-- replicates), and the poses go through the same ANIMS/playAnim system as every other move.
do
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local climbRemote = ReplicatedStorage:WaitForChild("MinionClimb", 30)
	local player = Players.LocalPlayer

	------------------------------------------------------------------ poses
	local HANG = { LeftShoulder = 2.75, RightShoulder = 2.75, LeftElbow = 0.45, RightElbow = 0.45, LeftHip = 0.25, RightHip = 0.1, LeftKnee = -0.35, RightKnee = -0.2, Neck = -0.3 }
	ANIMS.LedgeHang = { length = 600, keys = { { 0, {} }, { 0.12, HANG }, { 600, HANG } } }
	ANIMS.LedgeShimmy = { length = 600, keys = {
		{ 0, HANG },
		{ 0.2, { LeftShoulder = 3.1, RightShoulder = 2.7, LeftElbow = 0.1, RightElbow = 0.6, LeftHip = 0.4, RightHip = -0.1, LeftKnee = -0.5, RightKnee = -0.1, Neck = -0.3 } },
		{ 0.4, { LeftShoulder = 2.7, RightShoulder = 3.1, LeftElbow = 0.6, RightElbow = 0.1, LeftHip = -0.1, RightHip = 0.4, LeftKnee = -0.1, RightKnee = -0.5, Neck = -0.3 } },
		{ 0.6, HANG }, { 600, HANG },
	} }
	ANIMS.LedgePull = { length = 0.75, keys = {
		{ 0, HANG },
		{ 0.25, { LeftShoulder = 2.0, RightShoulder = 2.0, LeftElbow = 1.9, RightElbow = 1.9, LeftHip = 0.7, RightHip = 0.3, LeftKnee = -0.9, RightKnee = -0.5, Neck = -0.2 } },
		{ 0.48, { LeftShoulder = 0.6, RightShoulder = 0.6, LeftElbow = 1.1, RightElbow = 1.1, Waist = -0.7, RightHip = 1.5, RightKnee = -1.7, LeftHip = 0.3, LeftKnee = -0.4, Neck = 0.2 } },
		{ 0.75, {} },
	} }
	ANIMS.Vault = { length = 0.55, keys = {
		{ 0, {} },
		{ 0.12, { LeftShoulder = 1.3, RightShoulder = 0.4, Waist = -0.45, LeftHip = 1.0, RightHip = 1.0, LeftKnee = -1.3, RightKnee = -1.3, Root = Vector3.new(0, 0, 0.45) } },
		{ 0.3, { LeftShoulder = 0.9, RightShoulder = 1.6, Waist = -0.2, LeftHip = 1.35, RightHip = 1.35, LeftKnee = -0.35, RightKnee = -0.35, Root = Vector3.new(0, 0, 0.75) } },
		{ 0.42, { LeftShoulder = 0.3, RightShoulder = 1.2, LeftHip = 0.4, RightHip = 0.2, LeftKnee = -0.5, RightKnee = -0.3, Root = Vector3.new(0, 0, 0.2) } },
		{ 0.55, {} },
	} }
	ANIMS.ClimbUp = { length = 0.8, keys = {
		{ 0, {} },
		{ 0.18, { LeftShoulder = 2.8, RightShoulder = 2.8, LeftElbow = 0.4, RightElbow = 0.4, LeftKnee = -0.5, RightKnee = -0.2, LeftHip = 0.4 } },
		{ 0.4, { LeftShoulder = 1.6, RightShoulder = 1.6, LeftElbow = 1.8, RightElbow = 1.8, LeftHip = 0.9, RightHip = 0.2, LeftKnee = -1.2, RightKnee = -0.4 } },
		{ 0.6, { LeftShoulder = 0.5, RightShoulder = 0.5, LeftElbow = 1.0, RightElbow = 1.0, Waist = -0.6, RightHip = 1.5, RightKnee = -1.7, Neck = 0.2 } },
		{ 0.8, {} },
	} }

	-- everyone sees everyone climb
	climbRemote.OnClientEvent:Connect(function(character, move)
		if character == player.Character or not character then
			return
		end
		if move == "Stop" then
			playing[character] = nil
		else
			playAnim(character, move)
		end
	end)
	local function anim(move)
		local ch = player.Character
		if move == "Stop" then
			playing[ch] = nil
		else
			playAnim(ch, move)
		end
		climbRemote:FireServer(move)
	end

	------------------------------------------------------------------ looking at the world
	local function params()
		local p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Exclude
		local list = { player.Character, workspace.CurrentCamera }
		for _, name in { "Minions", "Debris", "Fires", "Humans" } do
			local f = workspace:FindFirstChild(name)
			if f then
				table.insert(list, f)
			end
		end
		p.FilterDescendantsInstances = list
		p.RespectCanCollide = true
		return p
	end
	local function solid(part)
		return part and part.CanCollide and part.Transparency < 0.9 and not part:FindFirstAncestorOfClass("Tool")
			and not (part:FindFirstAncestorOfClass("Model") and part:FindFirstAncestorOfClass("Model"):FindFirstChildOfClass("Humanoid"))
	end
	local function roomFor(cf, size)
		local o = OverlapParams.new()
		o.FilterType = Enum.RaycastFilterType.Exclude
		o.FilterDescendantsInstances = { player.Character }
		o.RespectCanCollide = true
		for _, q in workspace:GetPartBoundsInBox(cf, size, o) do
			if solid(q) then
				return false
			end
		end
		return true
	end

	-- the wall in front (at chest/head height) and the top edge of it
	-- returns { top = Vector3 (edge point on top), normal = wall normal (flat, pointing at you), part }
	local function findEdge(root, dir, fromY, reach, maxUp)
		local p = params()
		local hit = workspace:Raycast(root.Position + Vector3.new(0, fromY, 0), dir * reach, p)
		if not hit or not solid(hit.Instance) or math.abs(hit.Normal.Y) > 0.35 then
			return nil
		end
		local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
		if n.Magnitude < 0.1 then
			return nil
		end
		n = n.Unit
		local probe = hit.Position - n * 0.45 + Vector3.new(0, maxUp - fromY + 0.5, 0)
		local down = workspace:Raycast(probe, Vector3.new(0, -(maxUp + 4), 0), p)
		if not down or down.Normal.Y < 0.7 or not solid(down.Instance) then
			return nil
		end
		return { top = Vector3.new(hit.Position.X, down.Position.Y, hit.Position.Z), normal = n, part = down.Instance, inner = down.Position }
	end

	------------------------------------------------------------------ moving the body
	local state = nil -- nil | "Hang" | "Move"
	local align, orient, att
	local ledge -- current hang ledge
	local cooldownUntil = 0
	local function standHeight(h, root)
		return h.HipHeight + root.Size.Y / 2
	end
	local function grip(root)
		att = root:FindFirstChild("ClimbAtt") or Instance.new("Attachment")
		att.Name = "ClimbAtt"
		att.Parent = root
		align = Instance.new("AlignPosition")
		align.Mode = Enum.PositionAlignmentMode.OneAttachment
		align.Attachment0 = att
		align.RigidityEnabled = true
		align.Position = root.Position
		align.Parent = root
		orient = Instance.new("AlignOrientation")
		orient.Mode = Enum.OrientationAlignmentMode.OneAttachment
		orient.Attachment0 = att
		orient.RigidityEnabled = true
		orient.CFrame = root.CFrame.Rotation
		orient.Parent = root
	end
	local function release(h, root, push)
		if align then
			align:Destroy()
			align = nil
		end
		if orient then
			orient:Destroy()
			orient = nil
		end
		state, ledge = nil, nil
		if h and h.Parent then
			h.PlatformStand = false
			h.AutoRotate = true
			h:ChangeState(push and Enum.HumanoidStateType.Freefall or Enum.HumanoidStateType.Running)
		end
		if root and push then
			root.AssemblyLinearVelocity = push
		end
	end
	local function canClimb(ch, h)
		return ch and h and h.Health > 0 and not ch:GetAttribute("Ragdolled") and not ch:GetAttribute("Shattered")
			and not h.SeatPart and (ch:GetAttribute("CarryMul") or 1) > 0.7 and not ch:GetAttribute("Grabbed")
	end

	-- move the root along a path: from -> (mid) -> to over `len` seconds, facing `face`
	local function travel(root, h, points, len, face, after)
		state = "Move"
		local t0 = os.clock()
		local conn
		conn = RunService.Heartbeat:Connect(function()
			local t = math.clamp((os.clock() - t0) / len, 0, 1)
			if not align or not root.Parent then
				conn:Disconnect()
				return
			end
			-- quadratic bezier through the middle point
			local a, b, c = points[1], points[2], points[3]
			local e = t * t * (3 - 2 * t)
			local p = a:Lerp(b, e):Lerp(b:Lerp(c, e), e)
			align.Position = p
			orient.CFrame = CFrame.lookAt(Vector3.zero, face)
			if t >= 1 then
				conn:Disconnect()
				after()
			end
		end)
	end

	local function hangAt(root, h, edge)
		-- hands on the edge, chest a bit under it, a body's width off the wall
		local pos = edge.top + edge.normal * 0.95 - Vector3.new(0, 2.9, 0)
		return pos, -edge.normal
	end

	local function grab(root, h, edge)
		grip(root)
		h.PlatformStand = true
		h.AutoRotate = false
		root.AssemblyLinearVelocity = Vector3.zero
		local pos, face = hangAt(root, h, edge)
		ledge = edge
		travel(root, h, { root.Position, root.Position:Lerp(pos, 0.5), pos }, 0.12, face, function()
			state = "Hang"
		end)
		anim("LedgeHang")
	end

	local function pullUp(root, h)
		local edge = ledge
		local stand = edge.top - edge.normal * 1.3 + Vector3.new(0, standHeight(h, root) + 0.05, 0)
		local mid = edge.top + edge.normal * 0.5 + Vector3.new(0, 1.2, 0)
		anim("LedgePull")
		travel(root, h, { root.Position, mid, stand }, 0.7, -edge.normal, function()
			release(h, root)
			cooldownUntil = os.clock() + 0.3
		end)
	end

	local function letGo(root, h)
		local away = ledge and ledge.normal or Vector3.zero
		anim("Stop")
		release(h, root, away * 6 + Vector3.new(0, -2, 0))
		cooldownUntil = os.clock() + 0.6
	end

	-- slide along the ledge; stops at the end of it
	local function shimmy(root, h, side, dt)
		local edge = ledge
		local along = edge.normal:Cross(Vector3.yAxis) * side
		local probeFrom = edge.top + along * 0.9 + edge.normal * 0.9 + Vector3.new(0, -0.6, 0)
		local p = params()
		local wall = workspace:Raycast(probeFrom, -edge.normal * 1.6, p)
		if not wall or not solid(wall.Instance) then
			return false
		end
		local top = workspace:Raycast(wall.Position - edge.normal * 0.45 + Vector3.new(0, 1.5, 0), Vector3.new(0, -2.5, 0), p)
		if not top or top.Normal.Y < 0.7 or math.abs(top.Position.Y - edge.top.Y) > 0.6 then
			return false
		end
		local step = along * 5 * dt
		ledge = { top = edge.top + step + Vector3.new(0, top.Position.Y - edge.top.Y, 0), normal = edge.normal, part = top.Instance }
		local pos = hangAt(root, h, ledge)
		align.Position = pos
		return true
	end

	------------------------------------------------------------------ the moves from the ground
	-- returns true if it took the jump
	local jumpAt, jumpFeet = 0, 0
	local function tryVaultOrClimb(ch, h, root, feetY)
		local dir = h.MoveDirection
		if dir.Magnitude < 0.3 then
			return false
		end
		dir = Vector3.new(dir.X, 0, dir.Z).Unit
		local feet = feetY or (root.Position.Y - standHeight(h, root))
		-- feel for it with rays from knee height up to over the head; the lowest hit wins
		local edge
		for _, up in { 1.1, 2.3, 3.5, 4.7, 5.6 } do
			local fromY = feet + up - root.Position.Y
			-- running at it: reach further, so a sprinter can hop it from a stride away
			local speed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
			edge = findEdge(root, dir, fromY, 2.6 + math.min(speed, 24) * 0.2, 6.6 - up + fromY)
			if edge then
				break
			end
		end
		if not edge then
			return false
		end
		local height = edge.top.Y - feet
		if height < 1.0 or height > 6.6 then
			return false
		end
		-- room to stand on top?
		local onTop = edge.top - edge.normal * 1.3 + Vector3.new(0, standHeight(h, root) + 0.05, 0)
		local p = params()
		if height <= 4.5 then
			-- thin enough to vault? look for the far side within 4 studs
			for d = 1.0, 4.0, 0.5 do
				local probe = edge.top - edge.normal * d + Vector3.new(0, 0.4, 0)
				local below = workspace:Raycast(probe, Vector3.new(0, -0.8, 0), p)
				if not below then
					-- past the far edge: find the floor on the other side
					local land = workspace:Raycast(probe - edge.normal * 1.4, Vector3.new(0, -(height + 6), 0), p)
					if land and land.Normal.Y > 0.7 and edge.top.Y - land.Position.Y < 8 then
						local landAt = land.Position + Vector3.new(0, standHeight(h, root) + 0.05, 0)
						if roomFor(CFrame.new(landAt), Vector3.new(1.6, 3.6, 1.6)) and roomFor(CFrame.new(edge.top - edge.normal * (d / 2) + Vector3.new(0, 2.4, 0)), Vector3.new(1.4, 2.2, 1.4)) then
							grip(root)
							h.PlatformStand = true
							h.AutoRotate = false
							anim("Vault")
							-- control point high enough that the tucked legs clear the top
							local over = edge.top - edge.normal * (d / 2) + Vector3.new(0, standHeight(h, root) * 0.95, 0)
							travel(root, h, { root.Position, over, landAt }, 0.5, -edge.normal, function()
								release(h, root, -edge.normal * 14)
							end)
							return true
						end
					end
					break
				end
			end
		end
		-- too deep to vault (or too tall): climb up onto it
		if roomFor(CFrame.new(onTop), Vector3.new(1.6, 3.6, 1.6)) then
			grip(root)
			h.PlatformStand = true
			h.AutoRotate = false
			anim("ClimbUp")
			local mid = edge.top + edge.normal * 0.6 + Vector3.new(0, 1.0, 0)
			travel(root, h, { root.Position, mid, onTop }, 0.4 + height * 0.08, -edge.normal, function()
				release(h, root)
				cooldownUntil = os.clock() + 0.3
			end)
			return true
		end
		return false
	end

	------------------------------------------------------------------ input and the air check
	UserInputService.JumpRequest:Connect(function()
		local ch = player.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if not root or not canClimb(ch, h) then
			return
		end
		if state == "Hang" then
			pullUp(root, h)
		elseif not state and os.clock() > cooldownUntil and h.FloorMaterial ~= Enum.Material.Air then
			-- hopped a stride early? the air check below keeps trying for a moment
			jumpAt, jumpFeet = os.clock(), root.Position.Y - standHeight(h, root)
			if tryVaultOrClimb(ch, h, root) then
				h.Jump = false
				jumpAt = 0
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or state ~= "Hang" then
			return
		end
		if input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.ButtonB then
			local ch = player.Character
			letGo(ch.HumanoidRootPart, ch:FindFirstChildOfClass("Humanoid"))
		end
	end)

	local awayFor = 0
	RunService.Heartbeat:Connect(function(dt)
		local ch = player.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if not root or not h then
			return
		end
		if state and not canClimb(ch, h) then
			release(h, root)
			return
		end
		if state == "Hang" then
			-- push away = let go, push sideways = shimmy
			local md = h.MoveDirection
			local into = md:Dot(-ledge.normal)
			local side = md:Dot(ledge.normal:Cross(Vector3.yAxis))
			if into < -0.6 then
				awayFor += dt
				if awayFor > 0.25 then
					awayFor = 0
					letGo(root, h)
				end
				return
			end
			awayFor = 0
			if math.abs(side) > 0.5 then
				if shimmy(root, h, side > 0 and 1 or -1, dt) and (not playing[ch] or playing[ch].anim ~= ANIMS.LedgeShimmy) then
					anim("LedgeShimmy")
				end
			elseif playing[ch] and playing[ch].anim == ANIMS.LedgeShimmy then
				anim("LedgeHang")
			end
			return
		end
		if state or os.clock() < cooldownUntil or not canClimb(ch, h) then
			return
		end
		-- in the air: grab any ledge the hands can reach
		local st = h:GetState()
		if st ~= Enum.HumanoidStateType.Freefall and st ~= Enum.HumanoidStateType.Jumping then
			return
		end
		if os.clock() - jumpAt < 0.45 and tryVaultOrClimb(ch, h, root, jumpFeet) then
			jumpAt = 0
			return
		end
		local dir = h.MoveDirection.Magnitude > 0.3 and h.MoveDirection or root.CFrame.LookVector
		dir = Vector3.new(dir.X, 0, dir.Z)
		if dir.Magnitude < 0.1 then
			return
		end
		dir = dir.Unit
		local edge = findEdge(root, dir, 1.6, 1.9, 3.8)
		if not edge then
			return
		end
		local above = edge.top.Y - root.Position.Y
		if above < 0.9 or above > 3.6 then
			return
		end
		-- room for the body to come up onto it later? (if not, still hang: it might be a window sill)
		grab(root, h, edge)
	end)

	player.CharacterAdded:Connect(function()
		state, ledge, align, orient = nil, nil, nil, nil
	end)
end
