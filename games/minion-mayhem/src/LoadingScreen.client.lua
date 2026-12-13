-- Minion Mayhem loading screen (ReplicatedFirst): title, progress bar, tips, skip button.
-- Replaces the default Roblox loader so players see the game's look from the first second.
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local rgb = Color3.fromRGB

local gui = Instance.new("ScreenGui")
gui.Name = "MinionLoading"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
gui.ResetOnSpawn = false

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local back = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, gui) -- white so the gradient shows its true colors
make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(70, 30, 100), rgb(24, 10, 36)) }, back)

local title = make("TextLabel", {
	Text = "MINION MAYHEM",
	Font = Enum.Font.FredokaOne,
	TextScaled = true,
	TextColor3 = rgb(255, 222, 70),
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.36),
	Size = UDim2.fromScale(0.8, 0.18),
}, back)
make("UIStroke", { Thickness = 5, Color = rgb(90, 30, 110) }, title)
make("UITextSizeConstraint", { MaxTextSize = 110 }, title)

local sub = make("TextLabel", {
	Text = "Survive the minions. Find the way out.",
	Font = Enum.Font.FredokaOne,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.7, 0.06),
}, back)
make("UITextSizeConstraint", { MaxTextSize = 34 }, sub)

local barBack = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.new(0.5, 0, 0, 18), BackgroundColor3 = rgb(20, 8, 30), BorderSizePixel = 0 }, back)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, barBack)
make("UIStroke", { Thickness = 3, Color = Color3.new(1, 1, 1) }, barBack)
local barFill = make("Frame", { Size = UDim2.fromScale(0.02, 1), BackgroundColor3 = rgb(255, 120, 170), BorderSizePixel = 0 }, barBack)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, barFill)

local tip = make("TextLabel", {
	Text = "",
	Font = Enum.Font.FredokaOne,
	TextScaled = true,
	TextColor3 = rgb(200, 180, 255),
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.74),
	Size = UDim2.fromScale(0.8, 0.045),
}, back)
make("UITextSizeConstraint", { MaxTextSize = 24 }, tip)

local skip = make("TextButton", {
	Text = "SKIP",
	Font = Enum.Font.FredokaOne,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	BackgroundColor3 = rgb(150, 120, 255),
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -24, 1, -24),
	Size = UDim2.fromOffset(120, 48),
	Visible = false,
}, back)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, skip)
make("UIStroke", { Thickness = 3, Color = Color3.new(1, 1, 1), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, skip)

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local TIPS = {
	"Minions hunt by sight. Break line of sight to hide.",
	"Grabbed? Hit the key on screen fast to break free.",
	"Spin the Lucky Block for skins, trails and boosts.",
	"Walls break apart. Make your own way out!",
	"Friends in the same server earn spins faster.",
}
local started = os.clock()
local done = false
skip.Activated:Connect(function()
	done = true
end)
task.spawn(function()
	local i = math.random(#TIPS)
	while not done do
		tip.Text = TIPS[i]
		i = i % #TIPS + 1
		task.wait(3.5)
	end
end)

-- progress: rises with time and with the asset queue draining; never claims 100% before the game says it is loaded
local peak = 1
while not done do
	local queue = ContentProvider.RequestQueueSize
	peak = math.max(peak, queue)
	local fromQueue = 1 - queue / peak
	local fromTime = math.min((os.clock() - started) / 12, 1)
	local p = math.clamp(math.max(fromQueue * 0.9, fromTime * 0.9), 0.02, game:IsLoaded() and 1 or 0.9)
	barFill.Size = UDim2.fromScale(p, 1)
	if os.clock() - started > 5 then
		skip.Visible = true
	end
	if game:IsLoaded() and player.Character and (queue == 0 or os.clock() - started > 20) then
		barFill.Size = UDim2.fromScale(1, 1)
		task.wait(0.3)
		break
	end
	task.wait(0.1)
end
done = true

local fade = TweenInfo.new(0.5)
for _, o in back:GetDescendants() do
	if o:IsA("TextLabel") or o:IsA("TextButton") then
		TweenService:Create(o, fade, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
	elseif o:IsA("Frame") then
		TweenService:Create(o, fade, { BackgroundTransparency = 1 }):Play()
	elseif o:IsA("UIStroke") then
		TweenService:Create(o, fade, { Transparency = 1 }):Play()
	end
end
TweenService:Create(back, fade, { BackgroundTransparency = 1 }):Play()
task.wait(0.55)
gui:Destroy()
