-- ================================================================== Stage 11: real fights (client)
-- * a hit marker that sits exactly where your fist / foot / bat will land, coloured by body zone
-- * bare-handed punches: tap = jab (left, right, left...), hold and let go = power punch
--   (look up while you throw it for an uppercut). The arms aim where you look.
-- * both forearms show in first person while your fists are up
-- Appended to MinionClient by patch_stage11.py (uses ANIMS, playAnim, playing, inTower).
do
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local me = Players.LocalPlayer
	local fightRemote = game:GetService("ReplicatedStorage"):WaitForChild("MinionFight")

	------------------------------------------------------------------ punch animations
	-- Shoulder X raises the arm forward, Elbow bends it, Waist Y twists the body.
	-- Lots of keys: wind-up, snap out, a beat at full reach, then a slow drift back to guard.
	local function jab(side, pitch)
		local S, E = side .. "Shoulder", side .. "Elbow"
		local O = side == "Right" and "LeftShoulder" or "RightShoulder"
		local OE = side == "Right" and "LeftElbow" or "RightElbow"
		local tw = side == "Right" and 1 or -1
		local p = math.clamp(pitch, -0.9, 0.9)
		return { length = 0.46, keys = {
			{ 0, {} },
			{ 0.04, { [S] = 0.9 + p * 0.3, [E] = 1.9, [O] = 1.0, [OE] = 2.0, Waist = Vector3.new(0, -0.12 * tw, 0), Neck = Vector3.new(0, 0.05 * tw, 0) } },
			{ 0.085, { [S] = 1.55 + p, [E] = 0.15, [O] = 0.95, [OE] = 2.05, Waist = Vector3.new(0.05, 0.38 * tw, 0), Root = Vector3.new(0, 0.08 * tw, 0), Neck = Vector3.new(0, -0.2 * tw, 0) } },
			{ 0.13, { [S] = 1.6 + p, [E] = 0.05, [O] = 0.95, [OE] = 2.05, Waist = Vector3.new(0.05, 0.42 * tw, 0), Root = Vector3.new(0, 0.1 * tw, 0), Neck = Vector3.new(0, -0.22 * tw, 0) } },
			{ 0.24, { [S] = 1.1 + p * 0.5, [E] = 1.4, [O] = 1.0, [OE] = 2.0, Waist = Vector3.new(0, 0.1 * tw, 0), Neck = Vector3.new(0, -0.05 * tw, 0) } },
			{ 0.46, {} },
		} }
	end
	local function power(pitch)
		local p = math.clamp(pitch, -0.9, 0.9)
		local upper = p > 0.25
		return { length = 0.9, keys = {
			{ 0, {} },
			-- load up: right fist pulled back, hips turned away, weight on the back foot
			{ 0.1, { RightShoulder = upper and -0.2 or 0.5, RightElbow = 2.2, LeftShoulder = 1.2, LeftElbow = 1.9, Waist = Vector3.new(upper and -0.25 or 0, -0.75, 0), Root = Vector3.new(0, -0.2, 0), RightKnee = -0.45, LeftKnee = -0.2, Neck = Vector3.new(0, 0.5, 0) } },
			{ 0.17, { RightShoulder = upper and -0.1 or 0.6, RightElbow = 2.0, LeftShoulder = 1.25, LeftElbow = 1.9, Waist = Vector3.new(upper and -0.3 or 0, -0.82, 0), Root = Vector3.new(0, -0.22, 0), RightKnee = -0.5, LeftKnee = -0.25, Neck = Vector3.new(0, 0.55, 0) } },
			-- THROW: everything turns through at once
			{ 0.2, { RightShoulder = upper and 2.6 or 1.7 + p, RightElbow = upper and 1.1 or 0.1, LeftShoulder = 0.5, LeftElbow = 1.6, Waist = Vector3.new(upper and 0.35 or 0.12, 0.85, 0), Root = Vector3.new(upper and 0.1 or 0, 0.28, 0), RightKnee = -0.1, LeftKnee = -0.35, Neck = Vector3.new(0, -0.6, 0) } },
			{ 0.3, { RightShoulder = upper and 2.75 or 1.75 + p, RightElbow = upper and 1.0 or 0.05, LeftShoulder = 0.45, LeftElbow = 1.6, Waist = Vector3.new(upper and 0.4 or 0.15, 0.95, 0), Root = Vector3.new(upper and 0.12 or 0, 0.3, 0), LeftKnee = -0.4, Neck = Vector3.new(0, -0.7, 0) } },
			-- follow-through and a heavy, slow recovery
			{ 0.5, { RightShoulder = upper and 1.9 or 1.2 + p * 0.5, RightElbow = 1.1, LeftShoulder = 0.8, LeftElbow = 1.8, Waist = Vector3.new(0.08, 0.5, 0), Root = Vector3.new(0, 0.12, 0), LeftKnee = -0.2, Neck = Vector3.new(0, -0.3, 0) } },
			{ 0.9, {} },
		} }
	end
	local CHARGE = { RightShoulder = 0.55, RightElbow = 2.2, LeftShoulder = 1.2, LeftElbow = 1.95, Waist = Vector3.new(0, -0.7, 0), Root = Vector3.new(0, -0.18, 0), RightKnee = -0.45, LeftKnee = -0.2, Neck = Vector3.new(0, 0.45, 0) }
	ANIMS.FightJab = jab("Right", 0) -- what everyone else sees
	ANIMS.FightPower = power(0)
	ANIMS.FightCharge = { length = 3, keys = { { 0, {} }, { 0.22, CHARGE }, { 3, CHARGE } } }

	------------------------------------------------------------------ forearms on show while fighting
	local ARMS = { LeftLowerArm = true, LeftHand = true, RightLowerArm = true, RightHand = true, ["Left Arm"] = true, ["Right Arm"] = true }
	local fistsUntil = 0
	MinionFightArms = nil -- read by the first-person body code each frame
	RunService.Heartbeat:Connect(function()
		MinionFightArms = os.clock() < fistsUntil and ARMS or nil
	end)

	------------------------------------------------------------------ the hit marker
	-- drawn on screen at the projected hit point (a ScreenGui follows the camera perfectly)
	local screen = Instance.new("ScreenGui")
	screen.Name = "HitMarker"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 5
	local gui = Instance.new("Frame")
	gui.Name = "Marker"
	gui.AnchorPoint = Vector2.new(0.5, 0.35)
	gui.Size = UDim2.fromOffset(34, 48)
	gui.BackgroundTransparency = 1
	gui.Visible = false
	gui.Parent = screen
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromOffset(17, 17)
	ring.Size = UDim2.fromOffset(22, 22)
	ring.BackgroundTransparency = 1
	ring.Parent = gui
	Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = ring
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BorderSizePixel = 0
	dot.Parent = ring
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
	local tag = Instance.new("TextLabel")
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.fromOffset(17, 31)
	tag.Size = UDim2.fromOffset(90, 16)
	tag.BackgroundTransparency = 1
	tag.Font = Enum.Font.FredokaOne
	tag.TextSize = 14
	tag.TextStrokeTransparency = 0.3
	tag.Parent = gui
	screen.Parent = me:WaitForChild("PlayerGui")

	local ZONES = {
		Head = { "HEAD", Color3.fromRGB(255, 70, 80) },
		Body = { "BODY", Color3.fromRGB(255, 160, 60) },
		Limb = { "LIMB", Color3.fromRGB(255, 225, 80) },
		World = { "SMASH", Color3.fromRGB(235, 235, 245) },
		Far = { "", Color3.fromRGB(170, 170, 180) },
	}
	local function zoneOf(part, body)
		while part.Parent and part.Parent ~= body and part.Parent:IsA("BasePart") do
			part = part.Parent -- an eye, goggle or tuft of hair belongs to the body part it sits on
		end
		local acc = part:FindFirstAncestorOfClass("Accessory")
		if acc and acc.Parent == body then
			return "Head" -- hats and hair
		end
		local n = part.Name
		if n:find("Head") or n == "Eye" or n:find("Hat") or n:find("Hair") then
			return "Head"
		elseif n:find("Torso") or n == "Chest" or n == "Pelvis" or n:find("Belly") then
			return "Body"
		end
		return "Limb"
	end
	local function bodyModel(part)
		local m = part:FindFirstAncestorOfClass("Model")
		while m do
			if m:FindFirstChildOfClass("Humanoid") then
				return m
			end
			m = m:FindFirstAncestorOfClass("Model")
		end
		return nil
	end
	local function reachNow(ch)
		local tool = ch:FindFirstChildOfClass("Tool")
		if not tool then
			return 5.4, "fists"
		elseif tool:GetAttribute("MinionGun") then
			return nil
		elseif tool:GetAttribute("Melee") or tool:GetAttribute("Prop") then
			return 7.5, "melee"
		end
		return 5.4, "item"
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local current = { part = nil, point = nil }
	local function aimRay()
		local ch = me.Character
		local cam = workspace.CurrentCamera
		local head = ch and ch:FindFirstChild("Head")
		local reach = ch and reachNow(ch)
		if not head or not reach or ch:GetAttribute("Ragdolled") or inTower() then
			return nil
		end
		params.FilterDescendantsInstances = { ch, workspace:FindFirstChild("Debris"), cam }
		local origin = cam.CFrame.Position
		local dir = cam.CFrame.LookVector
		local r = workspace:Raycast(origin, dir * (reach + 1.5), params)
		if r and (r.Position - head.Position).Magnitude <= reach then
			return r.Instance, r.Position, r.Normal
		end
		return false, origin + dir * reach
	end
	RunService:BindToRenderStep("MinionHitMarker", Enum.RenderPriority.Last.Value, function()
		local part, point = aimRay()
		local sp, onScreen
		if part ~= nil then
			sp, onScreen = workspace.CurrentCamera:WorldToViewportPoint(point)
		end
		if part == nil or not onScreen then
			gui.Visible = false
			current.part, current.point = nil, nil
			return
		end
		gui.Visible = true
		gui.Position = UDim2.fromOffset(sp.X, sp.Y)
		local zone = "Far"
		if part then
			local body = bodyModel(part)
			zone = body and zoneOf(part, body) or "World"
		end
		local z = ZONES[zone]
		stroke.Color, dot.BackgroundColor3 = z[2], z[2]
		tag.Text, tag.TextColor3 = z[1], z[2]
		local far = zone == "Far"
		stroke.Transparency, dot.BackgroundTransparency = far and 0.65 or 0, far and 0.7 or 0
		ring.Size = far and UDim2.fromOffset(12, 12) or UDim2.fromOffset(22, 22)
		current.part, current.point = part or nil, part and point or nil
	end)
	local function sendAim()
		if current.part then
			fightRemote:FireServer("Aim", current.part, current.point)
		else
			fightRemote:FireServer("Aim", nil, nil)
		end
	end

	------------------------------------------------------------------ input
	local nextHand = "Right"
	local lastThrow = 0
	ANIMS.FightRelax = { length = 0.18, keys = { { 0, CHARGE }, { 0.18, {} } } }
	local holdStart, charging = nil, false
	local function canPunch()
		local ch = me.Character
		return ch and not ch:FindFirstChildOfClass("Tool") and not ch:GetAttribute("Ragdolled") and not ch:GetAttribute("Grabbed")
			and not inTower() and ch:FindFirstChildOfClass("Humanoid") and ch:FindFirstChildOfClass("Humanoid").Health > 0
	end
	local function pitch()
		return workspace.CurrentCamera.CFrame.LookVector.Y
	end
	UserInputService.InputBegan:Connect(function(input, typing)
		if typing then
			return
		end
		local click = input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
		if click or input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.V then
			sendAim() -- every melee move lands where the marker is
		end
		if click and canPunch() then
			holdStart, charging = os.clock(), false
			fistsUntil = math.huge
		end
	end)
	RunService.Heartbeat:Connect(function()
		if holdStart and not charging and os.clock() - holdStart > 0.2 and canPunch() then
			charging = true
			playAnim(me.Character, "FightCharge")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local click = input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
		if not click or not holdStart then
			return
		end
		local held = os.clock() - holdStart
		holdStart = nil
		fistsUntil = os.clock() + 2.5
		if not canPunch() then
			if charging and me.Character then
				playAnim(me.Character, "FightRelax")
			end
			return
		end
		local ch = me.Character
		local isPower = held >= 0.28
		if os.clock() - lastThrow < (isPower and 0.62 or 0.25) then
			if charging then
				playAnim(ch, "FightRelax")
			end
			charging = false
			return -- still recovering from the last one
		end
		lastThrow = os.clock()
		sendAim()
		if isPower then
			ANIMS.FightPowerMine = power(pitch())
			playAnim(ch, "FightPowerMine")
			Feel.lunge(ch, 14)
			fightRemote:FireServer("Punch", "Power")
		else
			ANIMS.FightJabMine = jab(nextHand, pitch())
			playAnim(ch, "FightJabMine")
			nextHand = nextHand == "Right" and "Left" or "Right"
			fightRemote:FireServer("Punch", "Jab")
		end
		charging = false
	end)
end
