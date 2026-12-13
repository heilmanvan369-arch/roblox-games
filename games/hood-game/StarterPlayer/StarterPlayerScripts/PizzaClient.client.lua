--[[
	PIZZA SHOP - your screen (LocalScript, goes in StarterPlayer > StarterPlayerScripts)

	- The REGISTER screen: when you take an order, pick what the customer asked for
	  (1 / 2 / 3, or click), tick SPECIAL if they named one of the specials (B), then RING IT UP
	  (Enter). Wrong order? The customer tells you.
	- A line under the HUD with your job and what to do next.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("PizzaAction")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local hoodDials = ReplicatedStorage:WaitForChild("HoodDials")

local ROLE_COLORS = { Chef = Color3.fromRGB(230, 70, 60), Clerk = Color3.fromRGB(70, 140, 240), Delivery = Color3.fromRGB(60, 190, 100), Manager = Color3.fromRGB(230, 180, 50) }
local FONT = Enum.Font.GothamBold

local function make(class, props, parent)
	local obj = Instance.new(class)
	for k, v in props do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end
local function corner(obj, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj)
end

local gui = make("ScreenGui", { Name = "PizzaGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5 }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- Job + task line (top right, under the shift HUD)
------------------------------------------------------------------

local taskBar = make("Frame", { Size = UDim2.fromOffset(260, 46), Position = UDim2.new(1, -272, 0, 204), BackgroundColor3 = Color3.fromRGB(10, 10, 14), BackgroundTransparency = 0.35, Visible = false }, gui)
corner(taskBar, 10)
local roleLabel = make("TextLabel", { Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 4), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.new(1, 1, 1) }, taskBar)
local taskLabel = make("TextLabel", { Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 24), BackgroundTransparency = 1, Font = FONT, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 225, 130) }, taskBar)

local taskClock = 0
RunService.Heartbeat:Connect(function(dt)
	taskClock += dt
	if taskClock < 0.1 then
		return
	end
	taskClock = 0
	local on = hoodDials:GetAttribute("JobMode") == "Pizza" and gameState:GetAttribute("ShiftOn") == true and gameState:GetAttribute("Phase") == "Playing"
	taskBar.Visible = on
	if on then
		local role = player:GetAttribute("PizzaRole") or "No job"
		roleLabel.Text = role:upper() .. (#Players:GetPlayers() < 3 and "   (any station is OK)" or "")
		roleLabel.TextColor3 = ROLE_COLORS[role] or Color3.new(1, 1, 1)
		taskLabel.Text = player:GetAttribute("PizzaTask") or ""
	end
end)

------------------------------------------------------------------
-- Doorstep chat: what the customer says, and your 1-2 answers (click or press 1 / 2)
------------------------------------------------------------------

-- a modal button so the mouse is free in first person while you talk
local talk = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromOffset(440, 190), Position = UDim2.new(0.5, -220, 1, -250), BackgroundColor3 = Color3.fromRGB(18, 18, 24), BackgroundTransparency = 0.05, Visible = false }, gui)
corner(talk, 14)
make("UIStroke", { Color = Color3.fromRGB(255, 200, 80), Thickness = 2 }, talk)
local talkName = make("TextLabel", { Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 8), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 200, 80) }, talk)
local talkText = make("TextLabel", { Size = UDim2.new(1, -24, 0, 48), Position = UDim2.fromOffset(12, 34), BackgroundTransparency = 1, Font = FONT, TextScaled = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.new(1, 1, 1) }, talk)
local talkButtons = {}
local talkId = nil
for i = 1, 2 do
	local b = make("TextButton", { Size = UDim2.new(1, -24, 0, 40), Position = UDim2.fromOffset(12, 86 + (i - 1) * 48), BackgroundColor3 = Color3.fromRGB(40, 40, 52), Font = FONT, TextScaled = true, TextColor3 = Color3.new(1, 1, 1) }, talk)
	corner(b, 8)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, b)
	b.Activated:Connect(function()
		if talkId then
			remote:FireServer("DialogPick", talkId, i)
		end
	end)
	talkButtons[i] = b
end
local function closeTalk()
	talk.Visible = false
	talkId = nil
	ContextActionService:UnbindAction("PizzaTalk")
end
remote.OnClientEvent:Connect(function(kind, info)
	if kind == "DialogClose" then
		closeTalk()
	elseif kind == "Dialog" and typeof(info) == "table" then
		talkId = info.id
		talkName.Text = tostring(info.npc or "Customer"):upper()
		talkText.Text = "\"" .. tostring(info.text or "") .. "\""
		for i, b in talkButtons do
			local option = info.options and info.options[i]
			b.Visible = option ~= nil
			b.Text = option and (i .. ".  " .. option) or ""
		end
		talk.Size = UDim2.fromOffset(440, (info.options and #info.options or 1) > 1 and 190 or 142)
		talk.Visible = true
		ContextActionService:BindAction("PizzaTalk", function(_, state, input)
			if state == Enum.UserInputState.Begin and talkId then
				local i = input.KeyCode == Enum.KeyCode.One and 1 or 2
				if talkButtons[i].Visible then
					remote:FireServer("DialogPick", talkId, i)
				end
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.One, Enum.KeyCode.Two)
	end
end)

------------------------------------------------------------------
-- Pick your job in the lobby (NPCs fill whatever nobody picks)
------------------------------------------------------------------

local picker = make("Frame", { Size = UDim2.fromOffset(420, 112), Position = UDim2.new(0.5, -210, 1, -140), BackgroundColor3 = Color3.fromRGB(16, 16, 20), BackgroundTransparency = 0.1, Visible = false }, gui)
corner(picker, 12)
make("UIStroke", { Color = Color3.fromRGB(255, 120, 60), Thickness = 2 }, picker)
make("TextButton", { Text = "", BackgroundTransparency = 1, Modal = true, Size = UDim2.fromOffset(1, 1) }, picker) -- a free cursor while it's up
make("TextLabel", { Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 6), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "PICK YOUR SHIFT  -  NPCs take the rest", TextColor3 = Color3.fromRGB(255, 235, 215) }, picker)
local pickButtons = {}
for i, role in { "Chef", "Clerk", "Delivery", "Manager" } do
	local b = make("TextButton", { Size = UDim2.new(0.25, -10, 0, 64), Position = UDim2.new((i - 1) * 0.25, 5, 0, 38), BackgroundColor3 = Color3.fromRGB(34, 34, 40), Font = Enum.Font.GothamBlack, TextScaled = true, Text = role:upper(), TextColor3 = ROLE_COLORS[role] or Color3.fromRGB(230, 180, 50) }, picker)
	corner(b, 10)
	local stroke = make("UIStroke", { Color = ROLE_COLORS[role] or Color3.fromRGB(230, 180, 50), Thickness = 0 }, b)
	pickButtons[role] = stroke
	b.Activated:Connect(function()
		remote:FireServer("PickRole", role)
		player:SetAttribute("LobbyStep", "Shift") -- next screen: shift length / START SHIFT
	end)
end
-- pick once and the picker tucks away (CHANGE JOB brings it back). Back to the job screen each lobby.
local backButton = make("TextButton", { Size = UDim2.fromOffset(150, 40), Position = UDim2.new(0, 24, 0.5, -215), BackgroundColor3 = Color3.fromRGB(34, 34, 40), Font = Enum.Font.GothamBlack, TextScaled = true, Text = "< CHANGE JOB", TextColor3 = Color3.fromRGB(255, 235, 215), Visible = false }, gui)
corner(backButton, 10)
backButton.Activated:Connect(function()
	player:SetAttribute("LobbyStep", "Job")
end)
local lastPhase
local pickClock = 0
RunService.Heartbeat:Connect(function(dt)
	pickClock += dt
	if pickClock < 0.1 then
		return
	end
	pickClock = 0
	local phase = gameState:GetAttribute("Phase")
	if phase ~= lastPhase then
		lastPhase = phase
		if phase == "Lobby" then
			player:SetAttribute("LobbyStep", "Job")
		end
	end
	-- the job picker shows in the viewing room, for the pizzeria team only
	local lobby = hoodDials:GetAttribute("JobMode") == "Pizza" and phase == "Lobby" and player:GetAttribute("InMatch") == true and player:GetAttribute("WarTeam") ~= "Dominos"
	local show = lobby and player:GetAttribute("LobbyStep") ~= "Shift"
	picker.Visible = show
	backButton.Visible = lobby and not show
	if show then
		-- one manager per shift: if someone else has it, it says so
		local managerTaken = false
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute("PizzaRole") == "Manager" and other:GetAttribute("WarTeam") ~= "Dominos" then
				managerTaken = true
			end
		end
		for role, stroke in pickButtons do
			stroke.Thickness = player:GetAttribute("PizzaRole") == role and 4 or 0
			if role == "Manager" then
				stroke.Parent.Text = managerTaken and "MANAGER\n(TAKEN)" or "MANAGER"
				stroke.Parent.AutoButtonColor = not managerTaken
			end
		end
	end
end)

------------------------------------------------------------------
-- The register
------------------------------------------------------------------

local panel = make("Frame", { Size = UDim2.fromOffset(380, 250), Position = UDim2.new(0.5, -190, 1, -290), BackgroundColor3 = Color3.fromRGB(24, 26, 32), Visible = false }, gui)
corner(panel, 14)
make("UIStroke", { Color = Color3.fromRGB(190, 40, 35), Thickness = 3 }, panel)
make("TextLabel", { Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 8), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "REGISTER", TextColor3 = Color3.fromRGB(255, 90, 80), TextXAlignment = Enum.TextXAlignment.Left }, panel)
local said = make("TextLabel", { Size = UDim2.new(1, -20, 0, 44), Position = UDim2.fromOffset(10, 38), BackgroundColor3 = Color3.new(1, 1, 1), Font = FONT, TextScaled = true, TextWrapped = true, TextColor3 = Color3.fromRGB(20, 20, 20) }, panel)
corner(said, 8)
-- a modal button frees the mouse in first person while the register is open
local closeButton = make("TextButton", { Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -38, 0, 6), BackgroundColor3 = Color3.fromRGB(60, 60, 70), Font = FONT, TextScaled = true, Text = "X", TextColor3 = Color3.new(1, 1, 1), Modal = true }, panel)
corner(closeButton, 8)

local current = nil -- { spot, id, ... } of the customer being rung up
local pick, special = nil, false
local toppingButtons = {}
local specialButton, ringButton

local function refresh()
	for name, b in toppingButtons do
		b.BackgroundColor3 = name == pick and Color3.fromRGB(240, 170, 40) or Color3.fromRGB(55, 58, 70)
	end
	specialButton.BackgroundColor3 = special and Color3.fromRGB(150, 40, 200) or Color3.fromRGB(55, 58, 70)
	specialButton.Text = special and "★ SPECIAL (needs a package): YES" or "★ SPECIAL (needs a package): no"
	ringButton.BackgroundTransparency = pick and 0 or 0.6
end
for i, name in { "Cheese", "Pepperoni", "Sausage" } do
	local b = make("TextButton", { Size = UDim2.new(1 / 3, -10, 0, 50), Position = UDim2.new((i - 1) / 3, 7, 0, 92), Font = FONT, TextScaled = true, Text = ("%d  %s"):format(i, name:upper()), TextColor3 = Color3.new(1, 1, 1) }, panel)
	corner(b, 10)
	toppingButtons[name] = b
	b.Activated:Connect(function()
		pick = name
		refresh()
	end)
end
specialButton = make("TextButton", { Size = UDim2.new(1, -20, 0, 34), Position = UDim2.fromOffset(10, 152), Font = FONT, TextScaled = true, TextColor3 = Color3.new(1, 1, 1) }, panel)
corner(specialButton, 10)
ringButton = make("TextButton", { Size = UDim2.new(1, -20, 0, 44), Position = UDim2.fromOffset(10, 196), BackgroundColor3 = Color3.fromRGB(50, 170, 80), Font = Enum.Font.GothamBlack, TextScaled = true, Text = "RING IT UP", TextColor3 = Color3.new(1, 1, 1) }, panel)
corner(ringButton, 10)

local function close()
	panel.Visible = false
	current = nil
	ContextActionService:UnbindAction("PizzaRegisterKeys")
end
local function ring()
	if current and pick then
		remote:FireServer("Ring", current.spot, current.id, pick, special)
		close()
	end
end
specialButton.Activated:Connect(function()
	special = not special
	refresh()
end)
ringButton.Activated:Connect(ring)
closeButton.Activated:Connect(close)

remote.OnClientEvent:Connect(function(kind, info)
	if kind ~= "Register" or typeof(info) ~= "table" then
		return
	end
	current = info
	pick, special = nil, false
	said.Text = (info.name or "Customer") .. ': "' .. (info.said or "") .. '"'
	panel.Visible = true
	refresh()
	ContextActionService:BindActionAtPriority("PizzaRegisterKeys", function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.One then
			pick = "Cheese"
		elseif key == Enum.KeyCode.Two then
			pick = "Pepperoni"
		elseif key == Enum.KeyCode.Three then
			pick = "Sausage"
		elseif key == Enum.KeyCode.B then
			special = not special
		elseif key == Enum.KeyCode.Return then
			ring()
			return Enum.ContextActionResult.Sink
		elseif key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then
			close()
			return Enum.ContextActionResult.Sink
		end
		refresh()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.B, Enum.KeyCode.Return, Enum.KeyCode.Backspace)
end)

-- walking away from the register closes it
RunService.Heartbeat:Connect(function()
	if not current then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local map = workspace:FindFirstChild("Store")
	local reg = map and map:FindFirstChild("PizzaJob") and map.PizzaJob:FindFirstChild("Register" .. tostring(current.spot))
	if not root or not reg or (root.Position - reg.Position).Magnitude > 16 then
		close()
	end
end)
