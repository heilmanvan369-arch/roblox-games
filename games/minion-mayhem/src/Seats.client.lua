-- ================================================================== Stage 6 client (Dec 12 upgrade round)
-- Two small buttons tucked in the bottom-left corner, out of the way of everything else:
--   SIT [J]   sits on the nearest free seat, or plops down on the floor. Shows STAND while seated.
--   FLOP [G]  ragdoll on purpose (same as the G key).
-- No eject button: an airbag seat goes off when somebody searches it while you're on it, or if you
-- mash JUMP insanely fast while sitting on it (only the fastest thumbs alive can do it). A normal
-- jump press still gets you up, just a beat later, so a mash that falls short only stands you up.
;(function()
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UserInputService = game:GetService("UserInputService")
	local me = Players.LocalPlayer
	local sitRemote = ReplicatedStorage:WaitForChild("MinionSit", 30)
	local ejectRemote = ReplicatedStorage:WaitForChild("MinionEject", 30)
	local flopRemote = ReplicatedStorage:WaitForChild("RagdollRequest", 30)

	local gui = Instance.new("ScreenGui")
	gui.Name = "SeatGui"
	gui.ResetOnSpawn = false
	gui.Parent = me:WaitForChild("PlayerGui")

	local function small(name, text, x, color)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(0, 1)
		b.Position = UDim2.new(0, x, 1, -138)
		b.Size = UDim2.new(0, 78, 0, 26)
		b.BackgroundColor3 = color
		b.BackgroundTransparency = 0.25
		b.Font = Enum.Font.FredokaOne
		b.TextSize = 14
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = text
		b.AutoButtonColor = true
		b.Parent = gui
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		return b
	end
	local sitBtn = small("Sit", "SIT [J]", 16, Color3.fromRGB(60, 120, 200))
	local flopBtn = small("Flop", "FLOP [G]", 100, Color3.fromRGB(200, 90, 150))

	-- a tiny "???" meter that only shows once you're clearly mashing
	local meter = Instance.new("Frame")
	meter.Name = "Mash"
	meter.AnchorPoint = Vector2.new(0, 1)
	meter.Position = UDim2.new(0, 16, 1, -170)
	meter.Size = UDim2.new(0, 162, 0, 12)
	meter.BackgroundColor3 = Color3.fromRGB(40, 30, 50)
	meter.BackgroundTransparency = 0.3
	meter.Visible = false
	meter.Parent = gui
	Instance.new("UICorner", meter).CornerRadius = UDim.new(0, 6)
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Color3.fromRGB(255, 80, 60)
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = meter
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 6)
	local MASH_NEED, MASH_WINDOW = 13, 1.5 -- same as the server: about 9 presses a second

	local function hum()
		local ch = me.Character
		return ch, ch and ch:FindFirstChildOfClass("Humanoid")
	end
	local function onEjector()
		local _, h = hum()
		local seat = h and h.SeatPart
		return seat and seat.Name == "SitSpot" and seat:GetAttribute("Ejector") == true
	end
	local function nearSeat(ch)
		local root = ch:FindFirstChild("HumanoidRootPart")
		local best, bestD = nil, 7
		for _, p in workspace:GetPartBoundsInRadius(root.Position, 7) do
			local s = p:FindFirstChild("SitSpot")
			local pr = s and s:FindFirstChild("SitPrompt")
			if pr and pr.Enabled then
				local d = (s.Position - root.Position).Magnitude
				if d < bestD then
					best, bestD = s, d
				end
			end
		end
		return best
	end
	local function sit()
		local ch, h = hum()
		if not h or h.Health <= 0 or ch:GetAttribute("Ragdolled") or ch:GetAttribute("Shattered") then
			return
		end
		if h.SeatPart or h.Sit then
			h.Sit = false
			sitRemote:FireServer("Stand")
		elseif nearSeat(ch) then
			sitRemote:FireServer("Sit")
		else
			h.Sit = true -- plop down right where you are
		end
	end
	sitBtn.Activated:Connect(sit)
	flopBtn.Activated:Connect(function()
		local ch = me.Character
		if ch and not ch:GetAttribute("Shattered") then
			flopRemote:FireServer()
		end
	end)
	-- mashing jump on an airbag seat
	local presses = {}
	local lastPress = 0
	local function mash()
		local ch, h = hum()
		if not onEjector() then
			return
		end
		local now = os.clock()
		table.insert(presses, now)
		lastPress = now
		ejectRemote:FireServer("Mash")
		-- stop mashing and you just get up, like a normal jump would
		task.delay(0.45, function()
			if lastPress == now and h.SeatPart and h.SeatPart.Name == "SitSpot" then
				h.Sit = false
				sitRemote:FireServer("Stand")
			end
		end)
	end
	local touchJump = 0
	UserInputService.JumpRequest:Connect(function()
		-- phones and tablets: the on-screen jump button (it repeats while held, so only count taps)
		if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
			local now = os.clock()
			if now - touchJump > 0.09 then
				mash()
			end
			touchJump = now
		end
	end)
	UserInputService.InputBegan:Connect(function(input, typing)
		if typing then
			return
		end
		if input.KeyCode == Enum.KeyCode.J then
			sit()
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			mash()
		end
	end)

	-- sitting down turns your view to face the way the seat faces (first person doesn't do it by itself)
	local function hookSeated(ch)
		local h = ch:WaitForChild("Humanoid", 10)
		if not h then
			return
		end
		h.Seated:Connect(function(active, seat)
			if active and seat and seat.Name == "SitSpot" then
				task.defer(function()
					local cam = workspace.CurrentCamera
					local look = seat.CFrame.LookVector
					cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + Vector3.new(look.X, -0.15, look.Z))
				end)
			end
		end)
	end
	me.CharacterAdded:Connect(hookSeated)
	if me.Character then
		task.spawn(hookSeated, me.Character)
	end

	game:GetService("RunService").Heartbeat:Connect(function()
		local ch, h = hum()
		local down = not h or h.Health <= 0 or ch:GetAttribute("Shattered")
		local flopped = ch and ch:GetAttribute("Ragdolled")
		sitBtn.Visible = not down and not flopped
		sitBtn.Text = (h and (h.SeatPart or h.Sit)) and "STAND [J]" or "SIT [J]"
		flopBtn.Visible = not down and not (h and h.SeatPart)
		flopBtn.Text = flopped and "GET UP [G]" or "FLOP [G]"
		flopBtn.Position = sitBtn.Visible and UDim2.new(0, 100, 1, -138) or UDim2.new(0, 16, 1, -138)
		-- on an airbag seat the jump key doesn't throw you out of the seat right away (we count it)
		local e = onEjector() and true or false
		if h and h:GetStateEnabled(Enum.HumanoidStateType.Jumping) == e then
			h:SetStateEnabled(Enum.HumanoidStateType.Jumping, not e)
		end
		local now = os.clock()
		while presses[1] and now - presses[1] > MASH_WINDOW do
			table.remove(presses, 1)
		end
		meter.Visible = e and #presses >= 4
		fill.Size = UDim2.fromScale(math.min(1, #presses / MASH_NEED), 1)
	end)
end)()
