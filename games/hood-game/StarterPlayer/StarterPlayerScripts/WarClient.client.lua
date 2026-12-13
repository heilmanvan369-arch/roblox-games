--[[
	WAR - your screen before and between shifts (LocalScript, StarterPlayerScripts)

	- Join: 3 s of black, then the main menu. No body, no game until you pick.
	  CREATE LOBBY (1-16 people)  /  JOIN RANDOM  /  INVITE FRIENDS  /  FRIENDS (who's online,
	  JOIN when they're in this game). In Studio, CREATE / JOIN just start you here.
	- In the viewing room: which team you're on and the countdown to the drop.
	Nothing here runs every frame: it all updates when something changes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local warDials = ReplicatedStorage:WaitForChild("WarDials")
local gameState = ReplicatedStorage:WaitForChild("GameState")
local remote = ReplicatedStorage:WaitForChild("WarAction")
local camera = workspace.CurrentCamera

local ORANGE = Color3.fromRGB(255, 150, 60)
local BLUE = Color3.fromRGB(60, 130, 255)
local RED = Color3.fromRGB(230, 60, 50)
local DARK = Color3.fromRGB(16, 14, 20)

local function make(class, props, parent)
	local obj = Instance.new(class)
	for k, v in props do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end
local function corner(obj, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, obj)
end

local gui = make("ScreenGui", { Name = "WarMenu", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

------------------------------------------------------------------
-- The menu
------------------------------------------------------------------

-- a full-screen button: blocks the game behind it and keeps the mouse free
local menu = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, BackgroundTransparency = 0.25, Visible = false }, gui)
make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }) }, menu)

local title = make("TextLabel", { Size = UDim2.new(1, 0, 0, 70), Position = UDim2.new(0, 0, 0.12, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "HOOD IS REAL", TextColor3 = Color3.new(1, 1, 1) }, menu)
make("UIStroke", { Thickness = 3, Color = Color3.new(0, 0, 0) }, title)
local subtitle = make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 0.12, 74), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, RichText = true, Text = '<font color="#3c82ff">DOMINO\'S</font>  vs  <font color="#e63c32">THE PIZZERIA</font>', TextColor3 = Color3.fromRGB(230, 230, 230) }, menu)

local column = make("Frame", { Size = UDim2.fromOffset(360, 330), Position = UDim2.new(0.5, -180, 0.12, 130), BackgroundTransparency = 1 }, menu)
make("UIListLayout", { Padding = UDim.new(0, 12), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, column)

local function button(text, color, order, parent)
	local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = color, Font = Enum.Font.GothamBlack, TextScaled = true, Text = text, TextColor3 = Color3.new(1, 1, 1), LayoutOrder = order, AutoButtonColor = true }, parent or column)
	corner(b, 12)
	make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) }, b)
	return b
end

-- CREATE LOBBY with a size picker (1-16)
local createRow = make("Frame", { Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, LayoutOrder = 1 }, column)
local createButton = button("CREATE LOBBY", ORANGE, 1, createRow)
createButton.Size = UDim2.new(1, -150, 1, 0)
local minus = button("-", Color3.fromRGB(50, 46, 60), 2, createRow)
minus.Size = UDim2.fromOffset(40, 56)
minus.Position = UDim2.new(1, -140, 0, 0)
local sizeLabel = make("TextLabel", { Size = UDim2.fromOffset(52, 56), Position = UDim2.new(1, -98, 0, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "8", TextColor3 = Color3.new(1, 1, 1) }, createRow)
local plus = button("+", Color3.fromRGB(50, 46, 60), 3, createRow)
plus.Size = UDim2.fromOffset(40, 56)
plus.Position = UDim2.new(1, -40, 0, 0)
local lobbySize = 8
local function setSize(n)
	lobbySize = math.clamp(n, 1, warDials:GetAttribute("LobbyMaxSize") or 16)
	sizeLabel.Text = tostring(lobbySize)
end
minus.Activated:Connect(function()
	setSize(lobbySize - 1)
end)
plus.Activated:Connect(function()
	setSize(lobbySize + 1)
end)

local joinButton = button("JOIN RANDOM", Color3.fromRGB(70, 160, 90), 2)
local inviteButton = button("INVITE FRIENDS", Color3.fromRGB(90, 90, 200), 3)
local friendsButton = button("FRIENDS", Color3.fromRGB(60, 56, 72), 4)
local status = make("TextLabel", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, Text = "", TextColor3 = Color3.fromRGB(255, 220, 140), LayoutOrder = 5 }, column)

local function say(text)
	status.Text = text or ""
end

-- FRIENDS: who's online, and a JOIN button when they're in this game
local friendsPanel = make("Frame", { Size = UDim2.fromOffset(340, 380), Position = UDim2.new(0.5, 200, 0.12, 130), BackgroundColor3 = Color3.fromRGB(24, 22, 30), BackgroundTransparency = 0.05, Visible = false }, menu)
corner(friendsPanel, 12)
make("TextLabel", { Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 8), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "FRIENDS ONLINE", TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left }, friendsPanel)
local friendsList = make("ScrollingFrame", { Size = UDim2.new(1, -16, 1, -46), Position = UDim2.fromOffset(8, 40), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, friendsPanel)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, friendsList)

local busy = false
local function ask(action, a, b)
	if busy then
		return
	end
	busy = true
	say("...")
	local ok, good, message = pcall(remote.InvokeServer, remote, action, a, b)
	busy = false
	if not ok then
		say("Couldn't reach the server.")
	else
		say(message)
	end
end

local function showFriends()
	for _, c in friendsList:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	if RunService:IsStudio() then
		make("TextLabel", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, TextWrapped = true, Text = "Friends show up here in the published game.", TextColor3 = Color3.fromRGB(200, 200, 200) }, friendsList)
		return
	end
	local ok, online = pcall(player.GetFriendsOnline, player, 50)
	if not ok or #online == 0 then
		make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, Text = ok and "Nobody's online right now." or "Couldn't load friends.", TextColor3 = Color3.fromRGB(200, 200, 200) }, friendsList)
		return
	end
	for i, f in online do
		local here = f.PlaceId == game.PlaceId and f.GameId ~= nil
		local row = make("Frame", { Size = UDim2.new(1, -8, 0, 44), BackgroundColor3 = Color3.fromRGB(36, 34, 44), LayoutOrder = here and i or 100 + i }, friendsList)
		corner(row, 8)
		make("TextLabel", { Size = UDim2.new(1, here and -90 or -12, 0, 22), Position = UDim2.fromOffset(8, 3), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = f.DisplayName or f.UserName or "?", TextColor3 = Color3.new(1, 1, 1) }, row)
		make("TextLabel", { Size = UDim2.new(1, here and -90 or -12, 0, 14), Position = UDim2.fromOffset(8, 26), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = here and "Playing this game" or (f.LastLocation or "Online"), TextColor3 = here and Color3.fromRGB(120, 230, 140) or Color3.fromRGB(170, 170, 170) }, row)
		if here then
			local j = make("TextButton", { Size = UDim2.fromOffset(74, 32), Position = UDim2.new(1, -80, 0.5, -16), BackgroundColor3 = Color3.fromRGB(70, 160, 90), Font = Enum.Font.GothamBlack, TextScaled = true, Text = "JOIN", TextColor3 = Color3.new(1, 1, 1) }, row)
			corner(j, 8)
			make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, j)
			j.Activated:Connect(function()
				ask("JoinFriend", f.PlaceId, f.GameId)
			end)
		end
	end
end

createButton.Activated:Connect(function()
	ask("Create", lobbySize)
end)
joinButton.Activated:Connect(function()
	ask("JoinRandom")
end)
inviteButton.Activated:Connect(function()
	local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if ok and can then
		pcall(SocialService.PromptGameInvite, SocialService, player)
		say("")
	else
		say(RunService:IsStudio() and "Invites only work in the published game." or "Invites aren't available right now.")
	end
end)
friendsButton.Activated:Connect(function()
	friendsPanel.Visible = not friendsPanel.Visible
	if friendsPanel.Visible then
		showFriends()
	end
end)

------------------------------------------------------------------
-- The viewing room: your team and the countdown
------------------------------------------------------------------

local hud = make("Frame", { Size = UDim2.fromOffset(420, 92), Position = UDim2.new(0.5, -210, 0, 70), BackgroundColor3 = DARK, BackgroundTransparency = 0.25, Visible = false }, gui)
corner(hud, 12)
local teamLabel = make("TextLabel", { Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 6), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "", TextColor3 = Color3.new(1, 1, 1) }, hud)
local countLabel = make("TextLabel", { Size = UDim2.new(1, -20, 0, 36), Position = UDim2.fromOffset(10, 40), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "", TextColor3 = Color3.fromRGB(255, 220, 120) }, hud)
local hudStroke = make("UIStroke", { Thickness = 2, Color = ORANGE }, hud)

local function teamText()
	if player:GetAttribute("WarTeam") == "Dominos" then
		return "DOMINO'S  -  hit the pizzeria", BLUE
	end
	return "PIZZERIA  -  run the shop, hold the line", RED
end

local function refreshHud()
	local inRoom = player:GetAttribute("InMatch") == true and gameState:GetAttribute("Phase") == "Lobby"
	hud.Visible = inRoom
	if inRoom then
		local t, color = teamText()
		teamLabel.Text = t
		teamLabel.TextColor3 = color
		hudStroke.Color = color
		local left = gameState:GetAttribute("WarCountdown")
		countLabel.Text = left and ("THE SHIFT STARTS IN %d:%02d"):format(left // 60, left % 60) or "WAITING..."
	end
end
-- pick a side (viewing room only). A side can't get more than 1 ahead: it shows FULL.
-- Switch as often as you like until the drop; the server checks it all again.
local teamPanel = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromOffset(420, 58), Position = UDim2.new(0.5, -210, 0, 168), BackgroundColor3 = DARK, BackgroundTransparency = 0.3, Visible = false }, gui)
corner(teamPanel, 12)
local teamButtons = {}
for i, side in { "Dominos", "Pizzeria" } do
	local b = make("TextButton", { Size = UDim2.new(0.5, -9, 1, -12), Position = UDim2.new((i - 1) * 0.5, 6, 0, 6), BackgroundColor3 = side == "Dominos" and BLUE or RED, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "", TextColor3 = Color3.new(1, 1, 1) }, teamPanel)
	corner(b, 10)
	make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, b)
	local stroke = make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 0 }, b)
	teamButtons[side] = { button = b, stroke = stroke }
	b.Activated:Connect(function()
		local ok, good, msg = pcall(remote.InvokeServer, remote, "Team", side)
		if ok and not good and msg then
			countLabel.Text = msg
		end
	end)
end
local function refreshTeams()
	local inRoom = player:GetAttribute("InMatch") == true and gameState:GetAttribute("Phase") == "Lobby"
	teamPanel.Visible = inRoom
	if not inRoom then
		return
	end
	local counts = { Dominos = 0, Pizzeria = 0 }
	for _, p in Players:GetPlayers() do
		local t = p:GetAttribute("WarTeam")
		if p:GetAttribute("InMatch") and counts[t] then
			counts[t] += 1
		end
	end
	local mine = player:GetAttribute("WarTeam")
	for side, t in teamButtons do
		local other = side == "Dominos" and "Pizzeria" or "Dominos"
		local ifJoined = counts[side] + (mine == side and 0 or 1)
		local othersLeft = counts[other] - (mine == other and 1 or 0)
		local full = mine ~= side and ifJoined > othersLeft + 1
		local name = side == "Dominos" and "DOMINO'S" or "PIZZERIA"
		t.button.Text = full and (name .. " - FULL") or ("%s (%d)"):format(name, counts[side])
		t.button.AutoButtonColor = not full
		t.button.BackgroundTransparency = full and 0.6 or 0
		t.stroke.Thickness = mine == side and 3 or 0
	end
end
gameState:GetAttributeChangedSignal("Phase"):Connect(refreshTeams)
player:GetAttributeChangedSignal("InMatch"):Connect(refreshTeams)
local function watchTeam(p)
	p:GetAttributeChangedSignal("WarTeam"):Connect(refreshTeams)
	p:GetAttributeChangedSignal("InMatch"):Connect(refreshTeams)
	refreshTeams()
end
Players.PlayerAdded:Connect(watchTeam)
for _, p in Players:GetPlayers() do
	watchTeam(p)
end
Players.PlayerRemoving:Connect(function()
	task.defer(refreshTeams)
end)

gameState:GetAttributeChangedSignal("WarCountdown"):Connect(refreshHud)
gameState:GetAttributeChangedSignal("Phase"):Connect(refreshHud)
player:GetAttributeChangedSignal("WarTeam"):Connect(refreshHud)

-- the drop: a quick flash with your team's name
local flash = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 64, Text = "", TextTransparency = 1, TextColor3 = Color3.new(1, 1, 1), ZIndex = 5 }, gui)
local lastPhase = gameState:GetAttribute("Phase")
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = gameState:GetAttribute("Phase")
	if phase == "Playing" and lastPhase == "Lobby" and player:GetAttribute("InMatch") then
		local t, color = teamText()
		flash.Text = t:match("^[^%-]+")
		flash.TextColor3 = color
		flash.BackgroundTransparency = 0
		flash.TextTransparency = 0
		TweenService:Create(flash, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
	end
	lastPhase = phase
end)

------------------------------------------------------------------
-- BUSINESS: the pizzeria's health, on everyone's screen during a shift (WarContracts)
------------------------------------------------------------------

local bizFrame = make("Frame", { Size = UDim2.fromOffset(300, 34), Position = UDim2.new(0.5, -150, 0, 8), BackgroundColor3 = DARK, BackgroundTransparency = 0.3, Visible = false }, gui)
corner(bizFrame, 8)
local bizFill = make("Frame", { Size = UDim2.new(1, -8, 0, 10), Position = UDim2.fromOffset(4, 20), BackgroundColor3 = Color3.fromRGB(80, 200, 100), BorderSizePixel = 0 }, bizFrame)
corner(bizFill, 4)
local bizLabel = make("TextLabel", { Size = UDim2.new(1, -8, 0, 16), Position = UDim2.fromOffset(4, 2), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "PIZZERIA BUSINESS", TextColor3 = Color3.new(1, 1, 1) }, bizFrame)
local function refreshBusiness()
	local on = gameState:GetAttribute("Phase") == "Playing" and player:GetAttribute("InMatch") == true
	bizFrame.Visible = on
	if on then
		local b = math.clamp(gameState:GetAttribute("Business") or 100, 0, 100)
		bizFill.Size = UDim2.new((1 - 8 / 300) * b / 100, 0, 0, 10)
		bizFill.BackgroundColor3 = b > 50 and Color3.fromRGB(80, 200, 100) or b > 25 and Color3.fromRGB(240, 190, 60) or Color3.fromRGB(230, 60, 50)
		bizLabel.Text = ("PIZZERIA BUSINESS  %d"):format(math.floor(b + 0.5))
	end
end
gameState:GetAttributeChangedSignal("Business"):Connect(refreshBusiness)
gameState:GetAttributeChangedSignal("Phase"):Connect(refreshBusiness)
player:GetAttributeChangedSignal("InMatch"):Connect(refreshBusiness)

-- who won: a big screen at the end of the shift
local winScreen = make("TextLabel", { Size = UDim2.fromScale(1, 0.28), Position = UDim2.fromScale(0, 0.3), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.25, Font = Enum.Font.GothamBlack, TextScaled = true, Text = "", TextColor3 = Color3.new(1, 1, 1), Visible = false, ZIndex = 4 }, gui)
make("UIPadding", { PaddingTop = UDim.new(0, 18), PaddingBottom = UDim.new(0, 18) }, winScreen)
gameState:GetAttributeChangedSignal("WarWinner"):Connect(function()
	local w = gameState:GetAttribute("WarWinner")
	if not w or not player:GetAttribute("InMatch") then
		winScreen.Visible = false
		return
	end
	if w == "Dominos" then
		winScreen.Text = (gameState:GetAttribute("Business") or 1) <= 0 and "PIZZERIA SHUT DOWN\nDOMINO'S WINS" or "DOMINO'S WINS"
		winScreen.TextColor3 = BLUE
	else
		winScreen.Text = "THE PIZZERIA SURVIVED THE SHIFT\nPIZZERIA WINS"
		winScreen.TextColor3 = RED
	end
	winScreen.Visible = true
	task.delay(6, function()
		winScreen.Visible = false
	end)
end)

------------------------------------------------------------------
-- The Domino's boss's contract board (hold E on him)
------------------------------------------------------------------

local contractRemote = ReplicatedStorage:WaitForChild("WarContract", 10)
local contractOpen = ReplicatedStorage:WaitForChild("WarContractOpen", 10)
local board = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromOffset(460, 410), Position = UDim2.new(0.5, -230, 0.5, -180), BackgroundColor3 = DARK, BackgroundTransparency = 0.05, Visible = false }, gui)
corner(board, 12)
make("UIStroke", { Color = BLUE, Thickness = 2 }, board)
make("TextLabel", { Size = UDim2.new(1, -60, 0, 30), Position = UDim2.fromOffset(14, 8), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "THE BOSS'S CONTRACTS", TextColor3 = BLUE }, board)
local closeBoard = make("TextButton", { Size = UDim2.fromOffset(36, 30), Position = UDim2.new(1, -46, 0, 8), BackgroundColor3 = Color3.fromRGB(60, 56, 72), Font = Enum.Font.GothamBlack, TextScaled = true, Text = "X", TextColor3 = Color3.new(1, 1, 1) }, board)
corner(closeBoard, 8)
local boardList = make("Frame", { Size = UDim2.new(1, -28, 1, -84), Position = UDim2.fromOffset(14, 46), BackgroundTransparency = 1 }, board)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, boardList)
local boardStatus = make("TextLabel", { Size = UDim2.new(1, -28, 0, 22), Position = UDim2.new(0, 14, 1, -32), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, Text = "", TextColor3 = Color3.fromRGB(255, 220, 140) }, board)
local function row(text, sub, order, button, onClick)
	local r = make("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Color3.fromRGB(34, 32, 42), LayoutOrder = order }, boardList)
	corner(r, 8)
	make("TextLabel", { Size = UDim2.new(1, button and -96 or -12, 0, 22), Position = UDim2.fromOffset(8, 3), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = text, TextColor3 = Color3.new(1, 1, 1) }, r)
	make("TextLabel", { Size = UDim2.new(1, button and -96 or -12, 0, 14), Position = UDim2.fromOffset(8, 26), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = sub, TextColor3 = Color3.fromRGB(150, 220, 160) }, r)
	if button then
		local b = make("TextButton", { Size = UDim2.fromOffset(80, 32), Position = UDim2.new(1, -86, 0.5, -16), BackgroundColor3 = BLUE, Font = Enum.Font.GothamBlack, TextScaled = true, Text = button, TextColor3 = Color3.new(1, 1, 1) }, r)
		corner(b, 8)
		make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, b)
		b.Activated:Connect(onClick)
	end
end
local function money(v)
	return typeof(v) == "number" and ("$%d"):format(v) or tostring(v)
end
local drawBoard
drawBoard = function(data, message)
	for _, c in boardList:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	if typeof(data) ~= "table" then
		return
	end
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = ("YOUR JOBS (%d/%d)"):format(#data.active, data.max), TextColor3 = Color3.fromRGB(200, 200, 210), LayoutOrder = 0 }, boardList)
	for i, c in data.active do
		row(c.text, ("%d/%d done  -  pays %s"):format(c.done, c.target, money(c.reward)), i, nil)
	end
	make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "ON OFFER", TextColor3 = Color3.fromRGB(200, 200, 210), LayoutOrder = 10 }, boardList)
	row(("Ammo: %d rounds"):format(data.ammoRounds or 30), ("$%d from your cash"):format(data.ammoPrice or 30), 50, "BUY", function()
		local ok, good, msg, fresh = pcall(contractRemote.InvokeServer, contractRemote, "Ammo")
		if ok then
			drawBoard(fresh, msg)
		end
	end)
	for i, c in data.offers do
		row(c.text, "pays " .. money(c.reward), 10 + i, "TAKE", function()
			local ok, good, msg, fresh = pcall(contractRemote.InvokeServer, contractRemote, "Take", i)
			if ok then
				drawBoard(fresh, msg)
			end
		end)
	end
	boardStatus.Text = message or ""
end
closeBoard.Activated:Connect(function()
	board.Visible = false
end)
if contractOpen then
	contractOpen.OnClientEvent:Connect(function(data)
		drawBoard(data)
		board.Visible = true
	end)
end
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	board.Visible = false
end)

------------------------------------------------------------------
-- Rocks and bottles: click to throw where you're aiming (WarArsenal does the flight)
------------------------------------------------------------------

local throwRemote = ReplicatedStorage:WaitForChild("WarThrow", 10)
local mouse = player:GetMouse()
local function watchTool(tool)
	if tool:IsA("Tool") and tool:GetAttribute("Throwable") and not tool:GetAttribute("_Wired") then
		tool:SetAttribute("_Wired", true)
		tool.Activated:Connect(function()
			if throwRemote then
				throwRemote:FireServer(mouse.Hit.Position)
			end
		end)
	end
end
player.CharacterAdded:Connect(function(character)
	character.ChildAdded:Connect(watchTool)
end)
if player.Character then
	player.Character.ChildAdded:Connect(watchTool)
end

------------------------------------------------------------------
-- Join: black, then the menu (unless you came in through a lobby teleport)
------------------------------------------------------------------

local black = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 10 }, gui)

-- a slow view over the town behind the menu (only while the menu is up)
local function menuCamera(on)
	if on then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(Vector3.new(-80, 160, -360), Vector3.new(140, 0, 20))
	elseif camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function inMatch()
	return player:GetAttribute("InMatch") == true
end
local function refreshMenu()
	menu.Visible = not inMatch() and not black.Visible
	if inMatch() then
		menuCamera(false)
		friendsPanel.Visible = false
	end
	refreshHud()
end
player:GetAttributeChangedSignal("InMatch"):Connect(refreshMenu)
player.CharacterAdded:Connect(function()
	menuCamera(false)
end)

setSize(8)
if player:GetAttribute("SkipMenu") or inMatch() then
	black.Visible = false
else
	menuCamera(true)
	task.wait(warDials:GetAttribute("MenuBlackTime") or 3)
	if not inMatch() then
		menuCamera(true)
	end
	TweenService:Create(black, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	task.delay(0.6, function()
		black.Visible = false
		refreshMenu()
	end)
	menu.Visible = not inMatch()
end
refreshMenu()
