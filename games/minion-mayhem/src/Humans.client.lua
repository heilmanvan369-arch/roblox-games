-- ================================================================== Stage 4 client (Dec 12 upgrade round)
-- Humans walk, run with their arms flailing, and cower with their hands over their heads.
-- Crafting panel for bandages and splints, and the "shattered" banner.
;(function()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local me = Players.LocalPlayer

	------------------------------------------------------------------ people animation
	local folder = workspace:WaitForChild("Humans", 30)
	local rigs = setmetatable({}, { __mode = "k" })
	local NAMES = { "Root", "Waist", "Neck", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow", "LeftHip", "RightHip", "LeftKnee", "RightKnee" }
	local function rigOf(h)
		local r = rigs[h]
		if r then
			return r
		end
		r = { phase = math.random() * 6, seed = math.random() * 100, m = {} }
		for _, d in h:GetDescendants() do
			if d:IsA("Motor6D") then
				r.m[d.Name] = d
			end
		end
		rigs[h] = r
		return r
	end
	local A = CFrame.Angles
	if folder then
		RunService.PreSimulation:Connect(function(dt)
			local t = os.clock()
			for _, h in folder:GetChildren() do
				local root = h:FindFirstChild("HumanoidRootPart")
				if not root or h:GetAttribute("Ragdolled") then
					continue
				end
				local r = rigOf(h)
				local m = r.m
				if not (m.LeftHip and m.RightHip and m.LeftShoulder and m.RightShoulder) then
					continue
				end
				local v = root.AssemblyLinearVelocity
				local speed = Vector3.new(v.X, 0, v.Z).Magnitude
				r.phase += dt * (2 + speed * 0.55)
				local s = math.sin(r.phase)
				local swing = math.clamp(speed / 14, 0, 1) * 0.95
				local pose = {}
				if h:GetAttribute("Hiding") then
					-- cowering: squat down, hands over the head, shaking
					local shake = math.sin(t * 38 + r.seed) * 0.04
					pose.LeftHip, pose.RightHip = A(1.6, 0, -0.15), A(1.6, 0, 0.15)
					pose.LeftKnee, pose.RightKnee = A(-2.1, 0, 0), A(-2.1, 0, 0)
					pose.Waist = A(0.55 + shake, 0, 0)
					pose.Neck = A(0.5, 0, shake * 2)
					pose.LeftShoulder, pose.RightShoulder = A(2.5, 0, 0.5), A(2.5, 0, -0.5)
					pose.LeftElbow, pose.RightElbow = A(1.7, 0, 0), A(1.7, 0, 0)
				else
					pose.LeftHip, pose.RightHip = A(s * swing, 0, 0), A(-s * swing, 0, 0)
					pose.LeftKnee = A(-math.max(0, -math.sin(r.phase + 0.6)) * swing * 1.3, 0, 0)
					pose.RightKnee = A(-math.max(0, math.sin(r.phase + 0.6)) * swing * 1.3, 0, 0)
					if h:GetAttribute("Panic") then
						-- running for their life, arms waving over their head
						local flail = math.sin(t * 16 + r.seed)
						pose.LeftShoulder, pose.RightShoulder = A(2.6 + flail * 0.35, 0, 0.3), A(2.6 - flail * 0.35, 0, -0.3)
						pose.LeftElbow, pose.RightElbow = A(0.4 + flail * 0.3, 0, 0), A(0.4 - flail * 0.3, 0, 0)
						pose.Waist = A(-0.12, 0, 0)
						pose.Neck = A(-0.25, math.sin(t * 9 + r.seed) * 0.5, 0) -- looking back over the shoulder
					else
						pose.LeftShoulder, pose.RightShoulder = A(-s * swing * 0.8, 0, 0.06), A(s * swing * 0.8, 0, -0.06)
						pose.LeftElbow, pose.RightElbow = A(0.25 + swing * 0.3, 0, 0), A(0.25 + swing * 0.3, 0, 0)
						pose.Waist = A(0, math.sin(r.phase) * 0.08 * swing, 0)
						pose.Neck = A(math.sin(t * 0.7 + r.seed) * 0.05, math.sin(t * 0.4 + r.seed) * 0.3, 0)
					end
				end
				for _, n in NAMES do
					local j = m[n]
					if j then
						j.Transform = pose[n] or CFrame.identity
					end
				end
			end
		end)
	end

	------------------------------------------------------------------ crafting panel + shattered banner
	local gui = Instance.new("ScreenGui")
	gui.Name = "CraftGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = me:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Craft"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, -14, 0.56, 0)
	panel.Size = UDim2.new(0, 230, 0, 150)
	panel.BackgroundColor3 = Color3.fromRGB(34, 24, 52)
	panel.BackgroundTransparency = 0.15
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
	local stroke = Instance.new("UIStroke", panel)
	stroke.Color = Color3.fromRGB(255, 210, 90)
	stroke.Thickness = 2

	local function text(parent, y, h, size, color)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.new(0, 10, 0, y)
		l.Size = UDim2.new(1, -20, 0, h)
		l.Font = Enum.Font.FredokaOne
		l.TextSize = size
		l.TextColor3 = color or Color3.new(1, 1, 1)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Parent = parent
		return l
	end
	text(panel, 6, 22, 18, Color3.fromRGB(255, 220, 110)).Text = "FIRST AID KIT"
	local stock = text(panel, 30, 36, 14)
	stock.TextWrapped = true
	local craftRemote = ReplicatedStorage:WaitForChild("MinionCraft", 30)
	local function button(x, label, what)
		local b = Instance.new("TextButton")
		b.Position = UDim2.new(0, x, 1, -72)
		b.Size = UDim2.new(0, 101, 0, 62)
		b.BackgroundColor3 = Color3.fromRGB(90, 200, 130)
		b.Font = Enum.Font.FredokaOne
		b.TextSize = 14
		b.TextWrapped = true
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = label
		b.Parent = panel
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Activated:Connect(function()
			if craftRemote then
				craftRemote:FireServer(what)
			end
		end)
		return b
	end
	local bBandage = button(10, "MAKE BANDAGE\n2 cloth", "Bandage")
	local bSplint = button(119, "MAKE SPLINT\n2 sticks + tape", "Splint")
	local bNail = button(10, "MAKE NAIL BAT  (bat + nails + tape)", "NailBat")
	bNail.Position = UDim2.new(0, 10, 1, -54)
	bNail.Size = UDim2.new(1, -20, 0, 44)

	local banner = Instance.new("TextLabel")
	banner.Name = "Shattered"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 200)
	banner.Size = UDim2.new(0, 560, 0, 64)
	banner.BackgroundColor3 = Color3.fromRGB(150, 30, 50)
	banner.BackgroundTransparency = 0.1
	banner.Font = Enum.Font.FredokaOne
	banner.TextSize = 20
	banner.TextWrapped = true
	banner.TextColor3 = Color3.new(1, 1, 1)
	banner.Visible = false
	banner.Parent = gui
	Instance.new("UICorner", banner).CornerRadius = UDim.new(0, 12)

	local function n(k)
		return me:GetAttribute(k) or 0
	end
	local function refresh()
		local c, s, t, b, sp, nl = n("Cloth"), n("Stick"), n("Tape"), n("Bandages"), n("Splints"), n("Nails")
		local shattered = me.Character and me.Character:GetAttribute("Shattered")
		-- only shown when there's something in it (or you need it)
		panel.Visible = (c + s + t + b + sp + nl) > 0 or shattered == true
		stock.Text = ("Cloth %d   Sticks %d   Tape %d   Nails %d\nBandages %d   Splints %d"):format(c, s, t, nl, b, sp)
		-- the nail bat button only shows up once you've found nails
		bNail.Visible = nl > 0
		panel.Size = UDim2.new(0, 230, 0, nl > 0 and 200 or 150)
		bBandage.Position = UDim2.new(0, 10, 0, 72)
		bSplint.Position = UDim2.new(0, 119, 0, 72)
		bNail.BackgroundColor3 = t >= 1 and Color3.fromRGB(230, 120, 60) or Color3.fromRGB(90, 90, 100)
		bBandage.AutoButtonColor = c >= 2
		bBandage.BackgroundColor3 = c >= 2 and Color3.fromRGB(90, 200, 130) or Color3.fromRGB(90, 90, 100)
		bSplint.BackgroundColor3 = (s >= 2 and t >= 1) and Color3.fromRGB(90, 200, 130) or Color3.fromRGB(90, 90, 100)
		banner.Visible = shattered == true
		if shattered then
			banner.Text = (b >= 3 and sp >= 1) and "EVERY BONE IS SHATTERED - hold E to splint yourself up!"
				or ("EVERY BONE IS SHATTERED - you need 3 bandages + 1 splint (have %d / %d). A friend can patch you up."):format(b, sp)
		end
	end
	for _, k in { "Cloth", "Stick", "Tape", "Bandages", "Splints", "Nails" } do
		me:GetAttributeChangedSignal(k):Connect(refresh)
	end
	local function hookChar(ch)
		ch:GetAttributeChangedSignal("Shattered"):Connect(refresh)
		refresh()
	end
	if me.Character then
		hookChar(me.Character)
	end
	me.CharacterAdded:Connect(hookChar)
	refresh()
end)()
