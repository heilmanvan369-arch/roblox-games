-- ================================================================== Stage 5 client (Dec 12 upgrade round)
-- "Stash under cushion" button: only shows while you're sitting on a cushion holding something.
;(function()
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UserInputService = game:GetService("UserInputService")
	local me = Players.LocalPlayer
	local stashRemote = ReplicatedStorage:WaitForChild("MinionStash", 30)

	local gui = Instance.new("ScreenGui")
	gui.Name = "StashGui"
	gui.ResetOnSpawn = false
	gui.Parent = me:WaitForChild("PlayerGui")
	local b = Instance.new("TextButton")
	b.Name = "Stash"
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -16, 1, -150) -- bottom right, above the ammo, clear of the notice line
	b.Size = UDim2.new(0, 250, 0, 46)
	b.BackgroundColor3 = Color3.fromRGB(120, 70, 200)
	b.Font = Enum.Font.FredokaOne
	b.TextSize = 18
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = "[H] STASH UNDER CUSHION"
	b.Visible = false
	b.Parent = gui
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)

	local function canStash()
		local ch = me.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		return seat and seat.Name == "SitSpot" and seat.Parent and seat.Parent:FindFirstChild("SearchPrompt")
			and ch:FindFirstChildOfClass("Tool") ~= nil and not seat.Parent:GetAttribute("Stash")
	end
	local function stash()
		if canStash() and stashRemote then
			stashRemote:FireServer()
		end
	end
	b.Activated:Connect(stash)
	UserInputService.InputBegan:Connect(function(input, typing)
		if not typing and input.KeyCode == Enum.KeyCode.H then
			stash()
		end
	end)
	game:GetService("RunService").Heartbeat:Connect(function()
		b.Visible = canStash() and true or false
	end)
end)()
