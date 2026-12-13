-- ================================================================== Stage 7 client (Dec 12 upgrade round)
-- Anything-can-be-a-weapon controls, the little hint bar, the moves' body animations, the block
-- pose, minion stun poses and cartoon bleeding. (Appended to MinionClient: uses ANIMS / playAnim.)
;(function()
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UserInputService = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local Debris = game:GetService("Debris")
	local me = Players.LocalPlayer
	local propRemote = ReplicatedStorage:WaitForChild("MinionProp", 30)
	local gunFx = ReplicatedStorage:WaitForChild("GunFx", 30)

	------------------------------------------------------------------ the moves (R15 joint angles)
	ANIMS.PropBend = { length = 0.55, keys = {
		{ 0, {} },
		{ 0.2, { Waist = -1.05, Root = -0.12, LeftHip = 0.55, RightHip = 0.55, LeftKnee = -0.9, RightKnee = -0.9, RightShoulder = 0.55, LeftShoulder = 0.2, Neck = 0.45 } },
		{ 0.3, { Waist = -1.0, Root = -0.1, LeftHip = 0.5, RightHip = 0.5, LeftKnee = -0.85, RightKnee = -0.85, RightShoulder = 0.7, RightElbow = 0.5, Neck = 0.4 } },
		{ 0.55, {} },
	} }
	ANIMS.PropReach = { length = 0.5, keys = {
		{ 0, {} },
		{ 0.2, { RightShoulder = 2.7, Waist = 0.15, Neck = 0.45, LeftShoulder = 0.3 } },
		{ 0.3, { RightShoulder = 2.4, RightElbow = 0.6, Waist = 0.1, Neck = 0.35 } },
		{ 0.5, {} },
	} }
	ANIMS.PropGrab = { length = 0.45, keys = {
		{ 0, {} },
		{ 0.18, { RightShoulder = 1.5, Waist = -0.25, Neck = 0.1 } },
		{ 0.28, { RightShoulder = 1.1, RightElbow = 0.9, Waist = -0.1 } },
		{ 0.45, {} },
	} }
	ANIMS.PropStab = { length = 0.38, keys = {
		{ 0, {} },
		{ 0.07, { RightShoulder = 0.4, RightElbow = 1.6, Waist = Vector3.new(0, -0.45, 0) } },
		{ 0.13, { RightShoulder = 1.6, RightElbow = 0, Waist = Vector3.new(-0.15, 0.4, 0), Root = Vector3.new(0, 0.1, 0) } },
		{ 0.2, { RightShoulder = 1.5, RightElbow = 0.1, Waist = Vector3.new(-0.12, 0.35, 0) } },
		{ 0.38, {} },
	} }
	ANIMS.PropSlash = { length = 0.36, keys = {
		{ 0, {} },
		{ 0.07, { Waist = Vector3.new(0, -0.8, 0), RightShoulder = Vector3.new(2.2, 0, 0.7), RightElbow = 0.6, Neck = Vector3.new(0, 0.5, 0) } },
		{ 0.16, { Waist = Vector3.new(0, 0.85, 0), RightShoulder = Vector3.new(0.9, 0, -0.6), RightElbow = 0.1, Neck = Vector3.new(0, -0.5, 0) } },
		{ 0.36, {} },
	} }
	ANIMS.PropBash = { length = 0.42, keys = {
		{ 0, {} },
		{ 0.1, { Waist = 0.2, RightShoulder = 0.9, LeftShoulder = 0.9, RightElbow = 1.2, LeftElbow = 1.2 } },
		{ 0.2, { Waist = -0.4, Root = -0.12, RightShoulder = 1.45, LeftShoulder = 1.45, RightElbow = 0.2, LeftElbow = 0.2, RightKnee = -0.4, LeftHip = 0.4 } },
		{ 0.42, {} },
	} }
	ANIMS.PropHeavySwing = { length = 0.95, keys = {
		{ 0, {} },
		{ 0.3, { Waist = Vector3.new(0.2, -1.2, 0), Root = Vector3.new(0, -0.25, 0), RightShoulder = Vector3.new(0.9, 0, 0), LeftShoulder = Vector3.new(1.7, 0, 0.3), LeftKnee = -0.4, RightKnee = -0.4 } },
		{ 0.48, { Waist = Vector3.new(-0.2, 1.0, 0), Root = Vector3.new(0, 0.3, 0), LeftShoulder = Vector3.new(1.3, 0, 0), Neck = Vector3.new(0, -0.6, 0), LeftHip = Vector3.new(0, 0.3, 0) } },
		{ 0.62, { Waist = Vector3.new(-0.3, 1.25, 0), Root = Vector3.new(0, 0.35, 0), LeftShoulder = Vector3.new(1.1, 0, -0.2) } },
		{ 0.95, {} },
	} }
	ANIMS.PropThrow = { length = 0.5, keys = {
		{ 0, {} },
		{ 0.1, { RightShoulder = 2.9, RightElbow = 1.2, Waist = Vector3.new(0.25, -0.5, 0), LeftShoulder = 1.2 } },
		{ 0.18, { RightShoulder = 1.1, RightElbow = 0, Waist = Vector3.new(-0.4, 0.5, 0), Root = Vector3.new(-0.1, 0.15, 0), LeftShoulder = 0.3 } },
		{ 0.5, {} },
	} }
	ANIMS.PropHeave = { length = 0.75, keys = {
		{ 0, {} },
		{ 0.25, { RightShoulder = 2.9, LeftShoulder = 2.9, RightElbow = 0.6, LeftElbow = 0.6, Waist = 0.35, LeftKnee = -0.3, RightKnee = -0.3 } },
		{ 0.38, { RightShoulder = 1.3, LeftShoulder = 1.3, RightElbow = 0.1, LeftElbow = 0.1, Waist = -0.5, Root = -0.15 } },
		{ 0.75, {} },
	} }
	-- minions clutching wherever they got got
	local function hold(pose, len)
		return { length = len, keys = { { 0, {} }, { 0.12, pose }, { len - 0.25, pose }, { len, {} } } }
	end
	ANIMS.StunEye = hold({ LeftShoulder = 2.5, RightShoulder = 2.5, LeftElbow = 1.7, RightElbow = 1.7, Neck = -0.35 }, 2.3)
	ANIMS.StunThroat = hold({ LeftShoulder = 2.0, RightShoulder = 2.0, LeftElbow = 2.1, RightElbow = 2.1, Neck = 0.45 }, 2.3)
	ANIMS.StunGroin = hold({ LeftShoulder = 0.5, RightShoulder = 0.5, LeftElbow = 0.4, RightElbow = 0.4, LeftHip = 0.6, RightHip = 0.6, Neck = -0.55 }, 2.5)

	-- our own pickup: the server starts it, so it isn't echoed to us by the old handler
	gunFx.OnClientEvent:Connect(function(kind, who, a, b)
		if kind == "SwingAnim" and who == me.Character and (a == "PropBend" or a == "PropReach" or a == "PropGrab") then
			playAnim(who, a)
		elseif kind == "Bleed" then
			local part, seconds, big = who, a, b
			if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
				return
			end
			-- cartoon bleeding: a silly little sprinkler of bright red blobs, plus splats on the floor
			task.spawn(function()
				local t0 = os.clock()
				local turn = math.random() * 6
				local lastSplat = 0
				while os.clock() - t0 < (seconds or 2) and part.Parent do
					turn += 0.9
					for _ = 1, big == 1 and 3 or 2 do
						local blob = Instance.new("Part")
						blob.Shape = Enum.PartType.Ball
						local s = 0.18 + math.random() * 0.18
						blob.Size = Vector3.new(s, s, s)
						blob.Color = Color3.fromRGB(235, 25, 55)
						blob.Material = Enum.Material.Glass
						blob.Transparency = 0.1
						blob.CanCollide = false
						blob.CanQuery = false
						blob.CanTouch = false
						blob.CFrame = CFrame.new(part.Position + Vector3.new(0, part.Size.Y * 0.3, 0))
						blob.Parent = workspace.CurrentCamera
						blob.AssemblyLinearVelocity = Vector3.new(math.cos(turn) * 9, 14 + math.random() * 8, math.sin(turn) * 9)
						Debris:AddItem(blob, 0.9)
					end
					if os.clock() - lastSplat > 0.45 then
						lastSplat = os.clock()
						local r = workspace:Raycast(part.Position, Vector3.new(math.cos(turn) * 2, -8, math.sin(turn) * 2))
						if r then
							local splat = Instance.new("Part")
							splat.Shape = Enum.PartType.Cylinder
							local d = 0.6 + math.random() * 0.7
							splat.Size = Vector3.new(0.04, d, d)
							splat.Color = Color3.fromRGB(215, 20, 50)
							splat.Material = Enum.Material.Glass
							splat.Anchored, splat.CanCollide, splat.CanQuery, splat.CanTouch = true, false, false, false
							splat.CFrame = CFrame.new(r.Position + r.Normal * 0.03) * CFrame.Angles(0, 0, math.pi / 2)
							splat.Parent = workspace.CurrentCamera
							game:GetService("TweenService"):Create(splat, TweenInfo.new(5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
							Debris:AddItem(splat, 5)
						end
					end
					task.wait(0.09)
				end
			end)
		end
	end)

	------------------------------------------------------------------ controls + hint bar
	local gui = Instance.new("ScreenGui")
	gui.Name = "PropGui"
	gui.ResetOnSpawn = false
	gui.Parent = me:WaitForChild("PlayerGui")
	local bar = Instance.new("TextLabel")
	bar.Name = "Hint"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -10)
	bar.Size = UDim2.new(0, 560, 0, 26)
	bar.BackgroundColor3 = Color3.fromRGB(30, 22, 50)
	bar.BackgroundTransparency = 0.3
	bar.Font = Enum.Font.FredokaOne
	bar.TextSize = 15
	bar.TextColor3 = Color3.fromRGB(255, 240, 200)
	bar.Visible = false
	bar.Parent = gui
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 13)

	local function held()
		local ch = me.Character
		local tool = ch and ch:FindFirstChildOfClass("Tool")
		if tool and (tool:GetAttribute("Prop") or tool:GetAttribute("Melee") == "Chair") then
			return tool
		end
	end
	local function aim()
		local cam = workspace.CurrentCamera
		return cam.CFrame.Position, cam.CFrame.LookVector
	end
	local function weightOf(tool)
		return tool:GetAttribute("Weight") or (tool:GetAttribute("Melee") == "Chair" and 6) or 1
	end
	local lastPress = 0
	local function move(what)
		local tool = held()
		local ch = me.Character
		if not tool or not ch or ch:GetAttribute("Ragdolled") or os.clock() - lastPress < 0.2 then
			return
		end
		if what == "Throw" and not tool:GetAttribute("Prop") then
			return
		end
		lastPress = os.clock()
		local w = weightOf(tool)
		local sharp, shield = tool:GetAttribute("Sharp"), tool:GetAttribute("Shield")
		local anim
		if what == "Swing" then
			anim = sharp and "PropSlash" or shield and "PropBash" or (w >= 5 and "PropHeavySwing" or "Bat")
		elseif what == "Heavy" then
			anim = sharp and "PropStab" or "Chair"
		else
			anim = w >= 8 and "PropHeave" or "PropThrow"
		end
		playAnim(ch, anim)
		local o, d = aim()
		propRemote:FireServer(what, o, d)
	end
	local hooked = setmetatable({}, { __mode = "k" })
	local function hookTool(t)
		if t:IsA("Tool") and t:GetAttribute("Prop") and not hooked[t] then
			hooked[t] = true
			t.Activated:Connect(function()
				move("Swing")
			end)
		end
	end
	local function hookCharacter(ch)
		ch.ChildAdded:Connect(hookTool)
		for _, t in ch:GetChildren() do
			hookTool(t)
		end
	end
	me.CharacterAdded:Connect(hookCharacter)
	if me.Character then
		hookCharacter(me.Character)
	end

	local blocking = false
	local function setBlock(on)
		if on == blocking then
			return
		end
		blocking = on
		propRemote:FireServer("Block", on)
	end
	UserInputService.InputBegan:Connect(function(input, typing)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			local ch = me.Character
			local tool = ch and ch:FindFirstChildOfClass("Tool")
			if not (tool and tool:GetAttribute("MinionGun")) then
				setBlock(true) -- bare hands, an item or a shield
			end
			return
		end
		if typing then
			return
		end
		if input.KeyCode == Enum.KeyCode.V then
			move("Heavy")
		elseif input.KeyCode == Enum.KeyCode.Y then
			move("Throw")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			setBlock(false)
		end
	end)

	local function weightBar(w)
		local n = math.clamp(math.ceil(w / 1.5), 1, 10)
		return string.rep("|", n) .. string.rep(".", 10 - n)
	end
	RunService.Heartbeat:Connect(function()
		local tool = held()
		local ch = me.Character
		if blocking and ch and (ch:GetAttribute("Ragdolled") or ch:GetAttribute("Grabbed")) then
			setBlock(false)
		end
		if not tool then
			bar.Visible = false
			return
		end
		local w = weightOf(tool)
		local name = (tool:GetAttribute("Prop") or "Chair"):upper()
		local moves
		if tool:GetAttribute("Sharp") then
			moves = "CLICK slash   V stab   Y throw   RMB block"
		elseif tool:GetAttribute("Shield") then
			moves = tool:GetAttribute("Prop") and "CLICK bash   V overhead   Y throw   RMB shield up" or "CLICK smash   V overhead   RMB shield up"
		else
			moves = "CLICK swing   V overhead   Y throw   RMB block"
		end
		bar.Text = ("%s  [%s]     %s"):format(name, weightBar(w), moves)
		bar.Visible = true
	end)

	------------------------------------------------------------------ the block pose (everyone)
	local memo = setmetatable({}, { __mode = "k" })
	local BLOCK = { LeftShoulder = Vector3.new(1.9, 0, -0.5), RightShoulder = Vector3.new(1.9, 0, 0.5), LeftElbow = 1.7, RightElbow = 1.7, Neck = -0.2 }
	local SHIELD = { RightShoulder = Vector3.new(1.45, 0, 0.35), RightElbow = 0.5, LeftShoulder = Vector3.new(1.2, 0, -0.4), LeftElbow = 1.2, Waist = -0.1 }
	RunService.Stepped:Connect(function()
		for _, p in Players:GetPlayers() do
			local ch = p.Character
			if not ch then
				continue
			end
			local on = ch:GetAttribute("Blocking") and not ch:GetAttribute("Ragdolled")
			local tool = ch:FindFirstChildOfClass("Tool")
			local pose = (tool and tool:GetAttribute("Shield")) and SHIELD or BLOCK
			for _, name in { "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow", "Neck", "Waist" } do
				local j = cachedJoint(ch, name)
				if not j then
					continue
				end
				local m = memo[j]
				if m and j.Transform == m.result then
					j.Transform = m.base
				end
				memo[j] = nil
				local v = on and pose[name]
				if v then
					v = typeof(v) == "Vector3" and v or Vector3.new(v, 0, 0)
					local base = j.Transform
					j.Transform = base * CFrame.Angles(v.X, v.Y, v.Z)
					memo[j] = { base = base, result = j.Transform }
				end
			end
		end
	end)
end)()
