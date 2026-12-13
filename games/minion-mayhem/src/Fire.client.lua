-- ================================================================== Stage 8 client: fire tools
-- Magnifying glass: hold click, a sunbeam runs from the lens to where you aim.
-- Flint & steel: click near something, sparks fly. Plus sparks/ash effects and an on-fire tint.
do
	local Players = game:GetService("Players")
	local UserInputService = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local Debris = game:GetService("Debris")
	local TweenService = game:GetService("TweenService")
	local fireRemote = game:GetService("ReplicatedStorage"):WaitForChild("MinionFire", 30)
	local player = Players.LocalPlayer

	local function aim(range)
		local cam = workspace.CurrentCamera
		local m = UserInputService:GetMouseLocation()
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			m = cam.ViewportSize / 2
		end
		local ray = cam:ViewportPointToRay(m.X, m.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("Fires") }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * (range + 14), params)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if hit and root and (hit.Position - root.Position).Magnitude <= range then
			return hit.Position, hit.Instance, hit.Normal
		end
	end

	------------------------------------------------------------------ hint bar
	local gui = Instance.new("ScreenGui")
	gui.Name = "FireGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -10)
	hint.Size = UDim2.fromOffset(600, 26)
	hint.BackgroundColor3 = Color3.fromRGB(60, 30, 20)
	hint.BackgroundTransparency = 0.25
	hint.TextColor3 = Color3.fromRGB(255, 220, 150)
	hint.Font = Enum.Font.FredokaOne
	hint.TextSize = 16
	hint.Visible = false
	hint.Parent = gui
	Instance.new("UICorner", hint).CornerRadius = UDim.new(0, 10)
	-- on-fire tint
	local burn = Instance.new("Frame")
	burn.Size = UDim2.fromScale(1, 1)
	burn.BackgroundColor3 = Color3.fromRGB(255, 110, 20)
	burn.BackgroundTransparency = 1
	burn.BorderSizePixel = 0
	burn.ZIndex = 0
	burn.Parent = gui

	------------------------------------------------------------------ sunbeam
	local beamAt = Instance.new("Attachment")
	beamAt.Parent = workspace.Terrain
	local beam, focusing, lastSend = nil, false, 0
	local function stopFocus()
		if focusing then
			focusing = false
			fireRemote:FireServer("FocusEnd")
		end
		if beam then
			beam:Destroy()
			beam = nil
		end
	end
	local function lensOf(tool)
		local lens = tool and tool:FindFirstChild("Lens")
		if not lens then
			return
		end
		local a = lens:FindFirstChild("BeamAt") or Instance.new("Attachment")
		a.Name = "BeamAt"
		a.Parent = lens
		return a
	end

	local function held()
		local ch = player.Character
		local t = ch and ch:FindFirstChildOfClass("Tool")
		return t and t:GetAttribute("FireTool") and t or nil
	end

	local hooked = {}
	local function hook(tool)
		if hooked[tool] then
			return
		end
		hooked[tool] = true
		tool.Activated:Connect(function()
			local kind = tool:GetAttribute("FireTool")
			if kind == "Glass" then
				focusing = true
			elseif kind == "Striker" then
				local pos, part = aim(7)
				if pos then
					fireRemote:FireServer("Strike", pos, part)
				end
			end
		end)
		tool.Deactivated:Connect(function()
			if tool:GetAttribute("FireTool") == "Glass" then
				stopFocus()
			end
		end)
		tool.Unequipped:Connect(stopFocus)
	end

	RunService.RenderStepped:Connect(function()
		local tool = held()
		if tool then
			hook(tool)
		end
		-- hint
		if tool and tool:GetAttribute("FireTool") == "Glass" then
			local n = tool:GetAttribute("Lenses") or 1
			hint.Text = ("MAGNIFYING GLASS x%d   HOLD CLICK on something%s"):format(n, n >= 4 and "   burns ANYTHING" or "   (4 lenses burn anything)")
			hint.Visible = true
		elseif tool and tool:GetAttribute("FireTool") == "Striker" then
			hint.Text = ("FLINT & STEEL   lint: %d   CLICK at something close"):format(player:GetAttribute("Lint") or 0)
			hint.Visible = true
		else
			hint.Visible = false
		end
		-- sunbeam while focusing
		if focusing and tool and tool:GetAttribute("FireTool") == "Glass" then
			local pos, part = aim(15)
			if pos then
				beamAt.WorldPosition = pos
				if not beam then
					local from = lensOf(tool)
					if from then
						beam = Instance.new("Beam")
						beam.Attachment0 = from
						beam.Attachment1 = beamAt
						beam.Width0 = 1.1
						beam.Width1 = 0.06
						beam.FaceCamera = true
						beam.LightEmission = 1
						beam.Transparency = NumberSequence.new(0.55, 0.15)
						beam.Color = ColorSequence.new(Color3.fromRGB(255, 255, 210), Color3.fromRGB(255, 220, 90))
						beam.Parent = workspace.Terrain
					end
				end
				if os.clock() - lastSend > 0.12 then
					lastSend = os.clock()
					fireRemote:FireServer("Focus", pos, part)
				end
			elseif beam then
				beam:Destroy()
				beam = nil
			end
		elseif focusing then
			stopFocus()
		end
		-- on fire: the screen glows and flickers
		local ch = player.Character
		local hot = ch and ch:GetAttribute("OnFire")
		burn.BackgroundTransparency = hot and (0.72 + math.random() * 0.12) or 1
	end)

	------------------------------------------------------------------ effects
	local function bits(pos, n, color, speed, life, size)
		for _ = 1, n do
			local b = Instance.new("Part")
			b.Shape = Enum.PartType.Ball
			b.Size = Vector3.one * size * (0.6 + math.random() * 0.8)
			b.Material = Enum.Material.Neon
			b.Color = color
			b.CanCollide, b.CanQuery, b.CanTouch = false, false, false
			b.Position = pos
			b.Parent = workspace.CurrentCamera
			b.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 2, math.random() * 1.2, (math.random() - 0.5) * 2) * speed
			TweenService:Create(b, TweenInfo.new(life), { Size = Vector3.one * 0.02, Transparency = 1 }):Play()
			Debris:AddItem(b, life)
		end
	end
	fireRemote.OnClientEvent:Connect(function(what, pos, size)
		if what == "Sparks" then
			bits(pos, 14, Color3.fromRGB(255, 220, 80), 18, 0.45, 0.12)
		elseif what == "Ash" then
			local n = math.clamp(math.floor((size and size.Magnitude or 2) * 3), 6, 24)
			for _ = 1, n do
				local b = Instance.new("Part")
				b.Size = Vector3.one * (0.15 + math.random() * 0.25)
				b.Material = Enum.Material.Slate
				b.Color = Color3.fromRGB(70 + math.random(30), 65, 62)
				b.CanCollide, b.CanQuery, b.CanTouch = false, false, false
				b.Position = pos + Vector3.new((math.random() - 0.5), (math.random() - 0.5), (math.random() - 0.5)) * (size or Vector3.one)
				b.Parent = workspace.CurrentCamera
				b.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 6, 4 + math.random() * 6, (math.random() - 0.5) * 6)
				TweenService:Create(b, TweenInfo.new(1.4), { Transparency = 1, Size = Vector3.one * 0.05 }):Play()
				Debris:AddItem(b, 1.4)
			end
		elseif what == "Whoosh" then
			bits(pos, 8, Color3.fromRGB(255, 140, 40), 10, 0.5, 0.25)
		end
	end)
end
