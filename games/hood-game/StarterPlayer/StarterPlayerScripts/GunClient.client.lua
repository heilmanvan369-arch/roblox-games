--[[
	GUNS - the attachment menu (LocalScript, StarterPlayerScripts)

	Hold T with a gun out: a panel with the gun's slots (Sight, Muzzle, Grip, Laser, Mag).
	Each slot shows what's on it and the attachments you own for it (Player > GunAttachments).
	Click one to put it on (the old one goes back in your bag), click the one that's on to take
	it off. Let go of T to close. The mouse is free while it's open. MinionGame does the swap.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local Weapons = require(ReplicatedStorage:WaitForChild("Weapons"))
local actionRemote = ReplicatedStorage:WaitForChild("MinionAction")

local DARK = Color3.fromRGB(18, 18, 24)
local ON = Color3.fromRGB(70, 160, 90)
local OFF = Color3.fromRGB(44, 44, 56)

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local gui = make("ScreenGui", { Name = "GunMenu", ResetOnSpawn = false, DisplayOrder = 20 }, player:WaitForChild("PlayerGui"))
-- a modal button: frees the mouse while the menu is up
local panel = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromOffset(520, 330), Position = UDim2.new(0.5, -260, 0.5, -165), BackgroundColor3 = DARK, BackgroundTransparency = 0.08, Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
make("UIStroke", { Color = Color3.fromRGB(255, 200, 80), Thickness = 2 }, panel)
local title = make("TextLabel", { Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 6), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.new(1, 1, 1), Text = "" }, panel)
local rows = make("Frame", { Size = UDim2.new(1, -20, 1, -48), Position = UDim2.fromOffset(10, 42), BackgroundTransparency = 1 }, panel)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, rows)

local function currentGun()
	local c = player.Character
	local t = c and c:FindFirstChildOfClass("Tool")
	return t and t:GetAttribute("WeaponId") and t or nil
end

local draw
local function button(parent, text, color, onClick)
	local b = make("TextButton", { Size = UDim2.fromOffset(110, 40), BackgroundColor3 = color, Font = Enum.Font.GothamBold, TextScaled = true, TextWrapped = true, Text = text, TextColor3 = Color3.new(1, 1, 1) }, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, b)
	b.Activated:Connect(onClick)
	return b
end

draw = function()
	for _, c in rows:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local tool = currentGun()
	if not tool then
		panel.Visible = false
		return
	end
	local w = Weapons.Get(tool:GetAttribute("WeaponId"))
	title.Text = ("%s  -  %s %s"):format(w.Name:upper(), w.Class, w.Sub)
	local bag = player:FindFirstChild("GunAttachments")
	local order = 0
	for _, slot in Weapons.SlotOrder do
		if w.Slots[slot] then
			order += 1
			local row = make("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, LayoutOrder = order }, rows)
			make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center }, row)
			make("TextLabel", { Size = UDim2.fromOffset(80, 40), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 220, 140), Text = slot:upper() }, row)
			local on = tool:GetAttribute("Att_" .. slot)
			local shown = 0
			for id, a in Weapons.Attachments do
				if a.Slot == slot then
					local owned = bag and bag:FindFirstChild(id) and bag[id].Value or 0
					if on == id then
						shown += 1
						button(row, a.Name .. "\n(on - take off)", ON, function()
							actionRemote:FireServer("Attach", slot, nil)
						end)
					elseif owned > 0 then
						shown += 1
						button(row, ("%s  x%d"):format(a.Name, owned), OFF, function()
							actionRemote:FireServer("Attach", slot, id)
						end)
					end
				end
			end
			if shown == 0 then
				make("TextLabel", { Size = UDim2.fromOffset(300, 30), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(150, 150, 160), Text = "none - find or buy one" }, row)
			end
		end
	end
	if order == 0 then
		make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true, TextColor3 = Color3.fromRGB(180, 180, 190), Text = "This one doesn't take attachments." }, rows)
	end
end

-- redraw while it's open whenever something changes (the gun's slots, your bag)
local watching = {}
local function unwatch()
	for _, c in watching do
		c:Disconnect()
	end
	table.clear(watching)
end
local function open()
	local tool = currentGun()
	if not tool then
		return
	end
	panel.Visible = true
	draw()
	unwatch()
	table.insert(watching, tool.AttributeChanged:Connect(function(name)
		if name:sub(1, 4) == "Att_" then
			draw()
		end
	end))
	local bag = player:FindFirstChild("GunAttachments")
	if bag then
		table.insert(watching, bag.DescendantAdded:Connect(draw))
		for _, v in bag:GetChildren() do
			table.insert(watching, v.Changed:Connect(draw))
		end
	end
end
local function close()
	panel.Visible = false
	unwatch()
end

ContextActionService:BindAction("GunAttachments", function(_, state)
	if state == Enum.UserInputState.Begin then
		if not currentGun() then
			return Enum.ContextActionResult.Pass
		end
		open()
		return Enum.ContextActionResult.Sink
	elseif state == Enum.UserInputState.End then
		close()
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.T)

player.CharacterAdded:Connect(close)

-- laser beams: only yours and the ones within 120 studs are drawn (checked twice a second)
local CollectionService = game:GetService("CollectionService")
task.spawn(function()
	while true do
		task.wait(0.5)
		local camPos = workspace.CurrentCamera.CFrame.Position
		for _, beam in CollectionService:GetTagged("GunLaser") do
			local box = beam.Parent
			if box and box:IsA("BasePart") then
				beam.Enabled = box:IsDescendantOf(player.Character or game) and player.Character ~= nil or (box.Position - camPos).Magnitude < 120
			end
		end
	end
end)
