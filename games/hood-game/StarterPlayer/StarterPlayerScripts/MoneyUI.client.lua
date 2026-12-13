--[[
	MONEY WINDOW (LocalScript, StarterPlayerScripts)
	The one "exact amount" window for every place money is kept: ATMs, the phone's STORE tab,
	the registers, the office safe, and dropping cash (G). Type an amount (or +10 / +100 /
	ALL), then the left button puts money in from your cash, the right one takes it out.
	The server (MoneyServer) checks every amount.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("MoneyAction")

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o)
end

local gui = make("ScreenGui", { Name = "MoneyUI", ResetOnSpawn = false, DisplayOrder = 30, IgnoreGuiInset = true }, player:WaitForChild("PlayerGui"))
-- a Modal button: the cursor is free while the window is up
local win = make("TextButton", { Text = "", AutoButtonColor = false, Modal = true, Size = UDim2.fromOffset(360, 250), Position = UDim2.new(0.5, -180, 0.5, -125), BackgroundColor3 = Color3.fromRGB(16, 22, 18), Visible = false }, gui)
corner(win, 14)
make("UIStroke", { Color = Color3.fromRGB(90, 200, 120), Thickness = 2 }, win)
local FONT = Enum.Font.GothamBold
local title = make("TextLabel", { Size = UDim2.new(1, -60, 0, 28), Position = UDim2.fromOffset(14, 10), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(120, 235, 150) }, win)
local closeB = make("TextButton", { Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -40, 0, 10), BackgroundColor3 = Color3.fromRGB(60, 30, 30), Font = FONT, TextScaled = true, Text = "X", TextColor3 = Color3.new(1, 1, 1) }, win)
corner(closeB, 8)
local walletL = make("TextLabel", { Size = UDim2.new(0.5, -18, 0, 22), Position = UDim2.fromOffset(14, 46), BackgroundTransparency = 1, Font = FONT, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.new(1, 1, 1) }, win)
local otherL = make("TextLabel", { Size = UDim2.new(0.5, -18, 0, 22), Position = UDim2.new(0.5, 4, 0, 46), BackgroundTransparency = 1, Font = FONT, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.new(1, 1, 1) }, win)
local box = make("TextBox", { Size = UDim2.new(1, -28, 0, 40), Position = UDim2.fromOffset(14, 78), BackgroundColor3 = Color3.fromRGB(30, 38, 32), Font = FONT, TextScaled = true, PlaceholderText = "$ amount", Text = "", ClearTextOnFocus = false, TextColor3 = Color3.new(1, 1, 1) }, win)
corner(box, 8)
local msg = make("TextLabel", { Size = UDim2.new(1, -28, 0, 18), Position = UDim2.new(0, 14, 1, -26), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextScaled = true, Text = "", TextColor3 = Color3.fromRGB(255, 220, 120) }, win)

local info = nil
local function amount()
	return tonumber((box.Text:gsub("[^%d]", ""))) or 0
end
local function quick(text, x, f)
	local b = make("TextButton", { Size = UDim2.new(1 / 3, -12, 0, 30), Position = UDim2.new(x / 3, x == 0 and 14 or 6, 0, 126), BackgroundColor3 = Color3.fromRGB(40, 50, 44), Font = FONT, TextScaled = true, Text = text, TextColor3 = Color3.new(1, 1, 1) }, win)
	corner(b, 8)
	b.Activated:Connect(f)
end
quick("+10", 0, function()
	box.Text = tostring(amount() + 10)
end)
quick("+100", 1, function()
	box.Text = tostring(amount() + 100)
end)
quick("ALL", 2, function()
	-- all of whichever side you'd move money from: your wallet, or (with nothing there) the other side
	if info then
		local w = info.wallet or 0
		box.Text = tostring(w > 0 and w or (info.other or 0))
	end
end)
local inB = make("TextButton", { Size = UDim2.new(0.5, -18, 0, 40), Position = UDim2.fromOffset(14, 166), BackgroundColor3 = Color3.fromRGB(40, 150, 80), Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = Color3.new(1, 1, 1) }, win)
corner(inB, 10)
local outB = make("TextButton", { Size = UDim2.new(0.5, -18, 0, 40), Position = UDim2.new(0.5, 4, 0, 166), BackgroundColor3 = Color3.fromRGB(40, 100, 170), Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = Color3.new(1, 1, 1) }, win)
corner(outB, 10)
inB.Activated:Connect(function()
	remote:FireServer("In", amount())
end)
outB.Activated:Connect(function()
	remote:FireServer("Out", amount())
end)
closeB.Activated:Connect(function()
	remote:FireServer("Close")
	win.Visible = false
end)

remote.OnClientEvent:Connect(function(kind, data)
	if kind == "Close" then
		win.Visible = false
		info = nil
		return
	end
	if kind ~= "Open" or typeof(data) ~= "table" then
		return
	end
	local fresh = not win.Visible
	info = data
	title.Text = data.title or "MONEY"
	walletL.Text = ("CASH  $%d"):format(data.wallet or 0)
	otherL.Text = data.otherName and ("%s  $%d"):format(data.otherName, data.other or 0) or ""
	inB.Text = data.inVerb or "IN"
	outB.Visible = data.outVerb ~= nil
	outB.Text = data.outVerb or ""
	inB.Size = data.outVerb and UDim2.new(0.5, -18, 0, 40) or UDim2.new(1, -28, 0, 40)
	msg.Text = data.message or ""
	if fresh then
		box.Text = ""
	end
	win.Visible = true
end)
