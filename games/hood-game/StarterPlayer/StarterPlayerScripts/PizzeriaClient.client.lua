--[[
	PIZZERIA CLIENT (LocalScript, StarterPlayerScripts) - from the Hood Pizzeria update, merged in

	- Store money / POWER / WATER readout (bottom left)
	- DROP button (or G) for whatever you're holding
	- Golf cart EXIT (X) and NITRO (N) buttons
	- The manager's office computer store window
	- Pop-up messages from the store
	(The shift and quota stay on the shift HUD; there's no nerve meter.)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Catalog = require(ReplicatedStorage:WaitForChild("ShopCatalog"))
local shared = ReplicatedStorage:WaitForChild("PizzeriaShared")
local Values = shared:WaitForChild("Values")
local Stock = shared:WaitForChild("Stock")
local Remotes = shared:WaitForChild("Remotes")
local cartRemote = ReplicatedStorage:WaitForChild("CartAction")
local gameState = ReplicatedStorage:WaitForChild("GameState")

local C = {
	Panel = Color3.fromRGB(24, 22, 28),
	Panel2 = Color3.fromRGB(38, 35, 44),
	Text = Color3.fromRGB(240, 236, 228),
	Muted = Color3.fromRGB(160, 152, 145),
	Red = Color3.fromRGB(214, 58, 44),
	Green = Color3.fromRGB(62, 178, 90),
	Yellow = Color3.fromRGB(242, 190, 60),
	Blue = Color3.fromRGB(70, 150, 230),
	Grey = Color3.fromRGB(80, 76, 86),
	Screen = Color3.fromRGB(10, 22, 14),
	ScreenText = Color3.fromRGB(120, 255, 150),
}

local function make(className, props)
	local inst = Instance.new(className)
	local parent = props.Parent
	props.Parent = nil
	for k, v in props do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end
local function round(inst, px)
	make("UICorner", { CornerRadius = UDim.new(0, px or 8), Parent = inst })
	return inst
end
local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.TextColor3 = props.TextColor3 or C.Text
	props.Font = props.Font or Enum.Font.GothamBold
	props.TextScaled = false
	props.TextSize = props.TextSize or 16
	return make("TextLabel", props)
end
local function button(props)
	props.TextColor3 = props.TextColor3 or C.Text
	props.Font = props.Font or Enum.Font.GothamBlack
	props.TextSize = props.TextSize or 16
	props.AutoButtonColor = true
	return round(make("TextButton", props), 8)
end

local gui = make("ScreenGui", { Name = "PizzeriaUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 4, Parent = player:WaitForChild("PlayerGui") })

------------------------------------------------------------------
-- Pop-up messages
------------------------------------------------------------------

local toast = round(label({ Size = UDim2.fromOffset(420, 36), Position = UDim2.new(0.5, 0, 0, 120), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.15, TextSize = 15, TextWrapped = true, Visible = false, ZIndex = 50, Parent = gui }), 8)
local toastToken = 0
local function showToast(message)
	toastToken += 1
	local my = toastToken
	toast.Text = message
	toast.Visible = true
	task.delay(3.5, function()
		if toastToken == my then
			toast.Visible = false
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(showToast)

------------------------------------------------------------------
-- Money / power / water (only on shift)
------------------------------------------------------------------

local statusPanel = round(make("Frame", { Size = UDim2.fromOffset(200, 92), Position = UDim2.new(0, 12, 1, -12), AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.1, Parent = gui }), 10)
local fundsLabel = label({ Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 6), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Green, TextSize = 20, Font = Enum.Font.GothamBlack, Parent = statusPanel })
local function meter(name, color, y)
	label({ Size = UDim2.fromOffset(52, 18), Position = UDim2.fromOffset(10, y), Text = name, TextXAlignment = Enum.TextXAlignment.Left, TextSize = 13, TextColor3 = C.Muted, Parent = statusPanel })
	local back = round(make("Frame", { Size = UDim2.new(1, -110, 0, 10), Position = UDim2.fromOffset(62, y + 4), BackgroundColor3 = C.Panel2, Parent = statusPanel }), 5)
	local fill = round(make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, Parent = back }), 5)
	local pct = label({ Size = UDim2.fromOffset(40, 18), Position = UDim2.new(1, -46, 0, y), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 13, Parent = statusPanel })
	return fill, pct
end
local powerFill, powerPct = meter("POWER", C.Yellow, 38)
local waterFill, waterPct = meter("WATER", C.Blue, 62)
local function updateStatus()
	statusPanel.Visible = gameState:GetAttribute("Phase") == "Playing"
	fundsLabel.Text = "STORE  $" .. Values.Funds.Value
	local p, w = Values.Power.Value, Values.Water.Value
	powerFill.Size = UDim2.fromScale(math.clamp(p / 100, 0, 1), 1)
	waterFill.Size = UDim2.fromScale(math.clamp(w / 100, 0, 1), 1)
	powerPct.Text = math.floor(p) .. "%"
	waterPct.Text = math.floor(w) .. "%"
	powerPct.TextColor3 = p <= 15 and C.Red or C.Text
	waterPct.TextColor3 = w <= 15 and C.Red or C.Text
end
Values.Funds.Changed:Connect(updateStatus)
Values.Power.Changed:Connect(updateStatus)
Values.Water.Changed:Connect(updateStatus)
gameState:GetAttributeChangedSignal("Phase"):Connect(updateStatus)
updateStatus()

------------------------------------------------------------------
-- Drop button (G)
------------------------------------------------------------------

local dropButton = button({ Size = UDim2.fromOffset(150, 48), Position = UDim2.new(1, -12, 1, -250), AnchorPoint = Vector2.new(1, 1), BackgroundColor3 = C.Red, Text = "DROP  (G)", Visible = false, Parent = gui })
local function heldName()
	local character = player.Character
	return player:GetAttribute("Carrying") or (character and character:GetAttribute("Carry")) or (character and character:FindFirstChildOfClass("Tool") and character:FindFirstChildOfClass("Tool").Name)
end
local function updateDrop()
	local held = heldName()
	dropButton.Visible = held ~= nil
	dropButton.Text = held and ("DROP " .. tostring(held):upper():sub(1, 12) .. " (G)") or "DROP  (G)"
end
local function dropNow()
	if heldName() then
		Remotes.DropItem:FireServer()
	end
end
dropButton.Activated:Connect(dropNow)
player:GetAttributeChangedSignal("Carrying"):Connect(updateDrop)

------------------------------------------------------------------
-- Golf cart buttons
------------------------------------------------------------------

local cartFrame = make("Frame", { Size = UDim2.fromOffset(150, 106), Position = UDim2.new(1, -12, 1, -310), AnchorPoint = Vector2.new(1, 1), BackgroundTransparency = 1, Visible = false, Parent = gui })
local exitButton = button({ Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = C.Grey, Text = "EXIT CART  (X)", Parent = cartFrame })
local nitroButton = button({ Size = UDim2.new(1, 0, 0, 48), Position = UDim2.fromOffset(0, 58), BackgroundColor3 = C.Blue, Text = "NITRO", Parent = cartFrame })
local function currentSeat()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid and humanoid.SeatPart
end
local function inCart(seat)
	return seat ~= nil and seat.Parent ~= nil and seat.Parent:FindFirstChild("Chassis") ~= nil
end
local function updateCart()
	local seat = currentSeat()
	cartFrame.Visible = inCart(seat)
	nitroButton.Visible = inCart(seat) and seat:IsA("VehicleSeat")
	local count = Stock:FindFirstChild("Nitro") and Stock.Nitro.Value or 0
	nitroButton.Text = ("NITRO x%d  (N)"):format(count)
	nitroButton.BackgroundColor3 = count > 0 and C.Blue or C.Grey
end
local function exitCart()
	if inCart(currentSeat()) then
		cartRemote:FireServer("Exit") -- the same exit as E (steps out, or bails at speed)
	end
end
local function useNitro()
	local seat = currentSeat()
	if seat and seat:IsA("VehicleSeat") then
		Remotes.UseNitro:FireServer()
	end
end
exitButton.Activated:Connect(exitCart)
nitroButton.Activated:Connect(useNitro)
Stock:WaitForChild("Nitro").Changed:Connect(updateCart)
-- the server said go: CartClient reads these and lets the cart run flat out for a few seconds
Remotes.UseNitro.OnClientEvent:Connect(function(duration, speed)
	player:SetAttribute("NitroUntil", os.clock() + duration)
	player:SetAttribute("NitroSpeed", speed)
	showToast("NITRO!")
end)

local function onCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(updateCart)
	character.ChildAdded:Connect(updateDrop)
	character.ChildRemoved:Connect(updateDrop)
	character:GetAttributeChangedSignal("Carry"):Connect(updateDrop)
	updateCart()
	updateDrop()
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

------------------------------------------------------------------
-- The manager's computer store
------------------------------------------------------------------

local shop = round(make("Frame", { Size = UDim2.new(0, 640, 0, 430), Position = UDim2.fromScale(0.5, 0.52), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.Screen, Visible = false, ZIndex = 20, Parent = gui }), 12)
make("UIStroke", { Color = C.Grey, Thickness = 4, Parent = shop })
make("UIScale", { Name = "Scale", Parent = shop })
label({ Size = UDim2.new(1, -120, 0, 40), Position = UDim2.fromOffset(16, 8), Text = "PIZZANET SUPPLY CO.  //  MANAGER TERMINAL", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.ScreenText, Font = Enum.Font.Code, TextSize = 18, ZIndex = 21, Parent = shop })
local shopFunds = label({ Size = UDim2.fromOffset(160, 20), Position = UDim2.new(1, -68, 0, 18), AnchorPoint = Vector2.new(1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.ScreenText, Font = Enum.Font.Code, TextSize = 18, ZIndex = 21, Parent = shop })
-- Modal frees the mouse in first person while the store is open
local closeButton = button({ Size = UDim2.fromOffset(40, 32), Position = UDim2.new(1, -12, 0, 12), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.Red, Text = "X", ZIndex = 21, Modal = true, Parent = shop })
local tabColumn = make("Frame", { Size = UDim2.new(0, 170, 1, -70), Position = UDim2.fromOffset(14, 58), BackgroundTransparency = 1, ZIndex = 21, Parent = shop })
make("UIListLayout", { Padding = UDim.new(0, 8), Parent = tabColumn })
local content = make("ScrollingFrame", { Size = UDim2.new(1, -212, 1, -70), Position = UDim2.fromOffset(198, 58), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = C.ScreenText, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 21, Parent = shop })
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })

local rowUpdaters, tabButtons = {}, {}
local currentSection
local function ownedText(item)
	if item.Kind == "Utility" then
		local v = Values:FindFirstChild(item.Key)
		return v and ("Level: %d%%"):format(math.floor(v.Value)) or ""
	end
	local v = Stock:FindFirstChild(item.Key)
	return v and ("In stock: %d"):format(v.Value) or ""
end
local function refreshRows()
	shopFunds.Text = "FUNDS: $" .. Values.Funds.Value
	for _, fn in rowUpdaters do
		fn()
	end
end
local function renderSection(section)
	currentSection = section
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(rowUpdaters)
	for id, btn in tabButtons do
		local active = id == section.Id
		btn.BackgroundColor3 = active and C.ScreenText or C.Panel2
		btn.TextColor3 = active and C.Screen or C.ScreenText
	end
	local head = make("Frame", { Size = UDim2.new(1, -10, 0, 46), BackgroundTransparency = 1, LayoutOrder = 0, ZIndex = 21, Parent = content })
	label({ Size = UDim2.new(1, 0, 0, 24), Text = section.Title:upper(), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.ScreenText, Font = Enum.Font.Code, TextSize = 20, ZIndex = 21, Parent = head })
	label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 24), Text = section.Subtitle, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Muted, Font = Enum.Font.Code, TextSize = 14, ZIndex = 21, Parent = head })
	for i, item in section.Items do
		local row = round(make("Frame", { Size = UDim2.new(1, -10, 0, 70), BackgroundColor3 = C.Panel2, LayoutOrder = i, ZIndex = 21, Parent = content }), 8)
		label({ Size = UDim2.new(1, -130, 0, 22), Position = UDim2.fromOffset(12, 6), Text = item.Name, TextXAlignment = Enum.TextXAlignment.Left, TextSize = 17, ZIndex = 22, Parent = row })
		label({ Size = UDim2.new(1, -130, 0, 18), Position = UDim2.fromOffset(12, 28), Text = item.Desc, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Muted, Font = Enum.Font.Gotham, TextSize = 13, ZIndex = 22, Parent = row })
		local owned = label({ Size = UDim2.new(1, -130, 0, 16), Position = UDim2.fromOffset(12, 48), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.ScreenText, Font = Enum.Font.Code, TextSize = 13, ZIndex = 22, Parent = row })
		local buy = button({ Size = UDim2.fromOffset(104, 46), Position = UDim2.new(1, -12, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = C.Green, Text = "BUY  $" .. item.Price, TextSize = 15, ZIndex = 22, Parent = row })
		local busy = false
		table.insert(rowUpdaters, function()
			owned.Text = ownedText(item)
			if not busy then
				buy.BackgroundColor3 = Values.Funds.Value >= item.Price and C.Green or C.Grey
			end
		end)
		buy.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			buy.Text = "..."
			local ok, success, message = pcall(function()
				return Remotes.BuyItem:InvokeServer(item.Id, 1)
			end)
			busy = false
			buy.Text = "BUY  $" .. item.Price
			showToast(ok and (message or (success and "Purchased." or "Couldn't buy that.")) or "Store is offline. Try again.")
			refreshRows()
		end)
	end
	refreshRows()
end
for i, section in Catalog.Sections do
	local tab = button({ Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = C.Panel2, TextColor3 = C.ScreenText, Text = section.Title:upper(), Font = Enum.Font.Code, TextSize = 15, TextWrapped = true, LayoutOrder = i, ZIndex = 22, Parent = tabColumn })
	tabButtons[section.Id] = tab
	tab.Activated:Connect(function()
		renderSection(section)
	end)
end
-- STAFF page: everyone's job (the manager moves people between Chef / Clerk / Delivery),
-- and hiring an NPC for a job nobody's doing
local staffRemote = ReplicatedStorage:WaitForChild("StaffAction", 10)
local renderStaff
local function staffCall(...)
	local args = { ... }
	local ok, success, message, data = pcall(function()
		return staffRemote:InvokeServer(table.unpack(args))
	end)
	if not ok then
		return false, "Terminal offline."
	end
	return success, message, data
end
renderStaff = function()
	currentSection = "Staff"
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(rowUpdaters)
	for id, btn in tabButtons do
		btn.BackgroundColor3 = id == "Staff" and C.ScreenText or C.Panel2
		btn.TextColor3 = id == "Staff" and C.Screen or C.ScreenText
	end
	local head = make("Frame", { Size = UDim2.new(1, -10, 0, 46), BackgroundTransparency = 1, LayoutOrder = 0, ZIndex = 21, Parent = content })
	label({ Size = UDim2.new(1, 0, 0, 24), Text = "STAFF", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.ScreenText, Font = Enum.Font.Code, TextSize = 20, ZIndex = 21, Parent = head })
	label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 24), Text = "Move people between jobs. Hire an NPC for an empty one.", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Muted, Font = Enum.Font.Code, TextSize = 14, ZIndex = 21, Parent = head })
	local ok, info = staffCall("List")
	if not ok or typeof(info) ~= "table" then
		label({ Size = UDim2.new(1, -10, 0, 30), Text = tostring(info), TextColor3 = C.Muted, LayoutOrder = 1, ZIndex = 21, Parent = content })
		return
	end
	local order = 1
	for _, person in info.people do
		order += 1
		local row = round(make("Frame", { Size = UDim2.new(1, -10, 0, 50), BackgroundColor3 = C.Panel2, LayoutOrder = order, ZIndex = 21, Parent = content }), 8)
		label({ Size = UDim2.new(0.42, 0, 1, 0), Position = UDim2.fromOffset(12, 0), Text = ("%s  -  %s"):format(person.name, person.role:upper()), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, ZIndex = 22, Parent = row })
		local locked = person.id == player.UserId or person.role == "Manager"
		for i, job in { "Chef", "Clerk", "Delivery" } do
			local b = button({ Size = UDim2.fromOffset(74, 34), Position = UDim2.new(1, -12 - (3 - i) * 80, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = (person.role == job) and C.ScreenText or (locked and C.Grey or C.Green), TextColor3 = (person.role == job) and C.Screen or Color3.new(1, 1, 1), Text = job:upper(), TextSize = 13, ZIndex = 22, Parent = row })
			b.Activated:Connect(function()
				if locked or person.role == job then
					showToast(person.id == player.UserId and "You can't change your own job." or "That can't be changed.")
					return
				end
				local _, message = staffCall("Assign", person.id, job)
				showToast(message or "")
				renderStaff()
			end)
		end
	end
	for _, job in { "Chef", "Clerk" } do
		local state = info.jobs[job]
		if state then
			order += 1
			local row = round(make("Frame", { Size = UDim2.new(1, -10, 0, 50), BackgroundColor3 = C.Panel2, LayoutOrder = order, ZIndex = 21, Parent = content }), 8)
			local status = state.player and "a player has it" or (state.npc and "NPC working" or "EMPTY")
			label({ Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.fromOffset(12, 0), Text = ("%s:  %s"):format(job:upper(), status), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, ZIndex = 22, Parent = row })
			local canHire = not state.player and not state.npc
			local hire = button({ Size = UDim2.fromOffset(140, 34), Position = UDim2.new(1, -12, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = canHire and C.Green or C.Grey, Text = ("HIRE NPC  $%d"):format(info.price), TextSize = 13, ZIndex = 22, Parent = row })
			hire.Activated:Connect(function()
				local _, message = staffCall("Hire", job)
				showToast(message or "")
				renderStaff()
			end)
		end
	end
	shopFunds.Text = "FUNDS: $" .. Values.Funds.Value
end
do
	local tab = button({ Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = C.Panel2, TextColor3 = C.ScreenText, Text = "STAFF", Font = Enum.Font.Code, TextSize = 15, LayoutOrder = 99, ZIndex = 22, Parent = tabColumn })
	tabButtons.Staff = tab
	tab.Activated:Connect(function()
		renderStaff()
	end)
end

for _, v in { Values.Funds, Values.Power, Values.Water } do
	v.Changed:Connect(function()
		if shop.Visible and currentSection ~= "Staff" then
			refreshRows()
		end
	end)
end
for _, v in Stock:GetChildren() do
	v.Changed:Connect(function()
		if shop.Visible then
			refreshRows()
		end
	end)
end
local shopComputer
local function closeShop()
	shop.Visible = false
	shopComputer = nil
end
closeButton.Activated:Connect(closeShop)
Remotes.OpenShop.OnClientEvent:Connect(function(computerPart)
	shopComputer = computerPart
	local vp = workspace.CurrentCamera.ViewportSize
	shop.Scale.Scale = math.min(1, (vp.X - 24) / 640, (vp.Y - 24) / 430)
	shop.Visible = true
	if currentSection == "Staff" then
		renderStaff()
	else
		renderSection(currentSection or Catalog.Sections[1])
	end
end)
task.spawn(function()
	while true do
		task.wait(0.5)
		if shop.Visible and shopComputer then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not root or not shopComputer.Parent or (root.Position - shopComputer.Position).Magnitude > 16 then
				closeShop()
			end
		end
	end
end)

------------------------------------------------------------------
-- Keys
------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.G then
		dropNow()
	elseif input.KeyCode == Enum.KeyCode.X then
		exitCart()
	elseif input.KeyCode == Enum.KeyCode.N then
		useNitro()
	elseif input.KeyCode == Enum.KeyCode.Escape and shop.Visible then
		closeShop()
	end
end)
