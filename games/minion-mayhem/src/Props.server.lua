-- ================================================================== Stage 7 (Dec 12 upgrade round)
-- ANYTHING CAN BE A WEAPON. Books, plates, laptops, vases, pans, knives, forks, scissors, pillows,
-- trash can lids, wet floor signs, the TV. Every item has its own weight: light things are quick
-- and weak, heavy things are slow and brutal (the TV slows you right down).
--   click  swing          (sharp things SLASH, shields BASH)
--   V      overhead smash (sharp things STAB: 4 stabs to the face finishes a minion)
--   Y      throw it       (plates frisbee and shatter, knives spin)
--   RMB    block          (bare-handed two-arm block, or raise your shield)
-- Pick a precise spot with light things: eyes, throat or groin stuns a minion for a moment.
-- Grabbing something bends you down (or reaches up) where you stand and the item flies into your
-- hand; nothing teleports. Drawers and kitchen cabinets can have a knife, fork or scissors in them,
-- which come up out of the drawer into your hand.
-- (Inlined into MinionGame by patch_stage7.py; uses the locals around it: hitMinion, meleeTargets,
-- hitInFront, popup, notify, gunFxRemote, D, isAlive, RagdollKit, BreakKit.)
;(function()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local propRemote = Core.makeRemote("MinionProp")
	local fx = gunFxRemote

	-- weight: 0.3 (fork) .. 14 (TV). sharp: slashes and stabs. shield: blocks and bashes.
	-- shatter: breaks on its first good hit. soft: harmless and funny.
	local KINDS = {
		["Book"] = { weight = 1.2 },
		["Hollow Book"] = { weight = 0.9 },
		["Laptop"] = { weight = 2.6, with = { "Laptop Screen" } },
		["Magazine"] = { weight = 0.4, soft = true },
		["Vase"] = { weight = 2.2, shatter = true },
		["Toy Ball"] = { weight = 0.5, soft = true },
		["Toy Block"] = { weight = 0.8 },
		["Orange"] = { weight = 0.4, soft = true },
		["Fruit Bowl"] = { weight = 1.6, shatter = true },
		["Plant Pot"] = { weight = 3.6, shatter = true, with = { "Leaves" } },
		["Throw Pillow"] = { weight = 0.5, soft = true },
		["Pillow"] = { weight = 0.6, soft = true },
		["Lamp Base"] = { weight = 2.4, with = { "Lamp Shade" } },
		["Plate"] = { weight = 0.9, shatter = true, plate = true },
		["Kitchen Knife"] = { weight = 0.6, sharp = true },
		["Fork"] = { weight = 0.3, sharp = true },
		["Scissors"] = { weight = 0.45, sharp = true },
		["Frying Pan"] = { weight = 3.2 },
		["Trash Can Lid"] = { weight = 2.6, shield = true },
		["Wet Floor Sign"] = { weight = 4.2, shield = true },
		["TV"] = { weight = 14, shield = true, with = { "Screen" } },
		["Chair"] = { weight = 6, shield = true }, -- the old chair pickup, now also a shield
	}
	Core.propKinds = KINDS

	local function holding(character)
		local tool = character and character:FindFirstChildOfClass("Tool")
		if tool and (tool:GetAttribute("Prop") or tool:GetAttribute("Melee") == "Chair") then
			return tool, KINDS[tool:GetAttribute("Prop") or "Chair"]
		end
	end
	local function ownedProp(player)
		for _, where in { player.Character, player:FindFirstChildOfClass("Backpack") } do
			for _, t in where and where:GetChildren() or {} do
				if t:IsA("Tool") and t:GetAttribute("Prop") then
					return t
				end
			end
		end
	end

	------------------------------------------------------------------ world items <-> tools
	local addGrab -- forward

	-- cut an item loose from whatever it's welded to (a shelf, a table), keeping its own pieces together
	local function cutLoose(parts)
		local set = {}
		for _, p in parts do
			set[p] = true
		end
		local scope = parts[1].Parent
		local seen = {}
		for _, root in { scope, table.unpack(parts) } do
			for _, w in root:GetDescendants() do
				if not seen[w] and (w:IsA("WeldConstraint") or w:IsA("Weld") or w:IsA("Motor6D")) then
					seen[w] = true
					local a, b = w.Part0, w.Part1
					if (a and set[a]) ~= (b and set[b]) then
						w:Destroy()
					end
				end
			end
		end
	end

	local function boxOf(parts)
		if #parts == 1 then
			return parts[1].CFrame, parts[1].Size
		end
		local m = Instance.new("Model")
		local olds = {}
		for _, p in parts do
			olds[p] = p.Parent
		end
		-- GetBoundingBox needs them in a model; measure by hand instead
		local cf = parts[1].CFrame
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, p in parts do
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local c = cf:PointToObjectSpace((p.CFrame * CFrame.new(p.Size.X / 2 * sx, p.Size.Y / 2 * sy, p.Size.Z / 2 * sz)).Position)
						lo, hi = lo:Min(c), hi:Max(c)
					end
				end
			end
		end
		m:Destroy()
		return cf * CFrame.new((lo + hi) / 2), hi - lo
	end

	-- how the item sits in the hand: long things by one end, shields face-out in front of you
	local function holdFrame(kind, info, box, size)
		local axes = { size.X, size.Y, size.Z }
		local pick
		if info.shield then
			pick = (axes[1] <= axes[2] and axes[1] <= axes[3]) and 1 or (axes[2] <= axes[3] and 2 or 3)
		else
			pick = (axes[1] >= axes[2] and axes[1] >= axes[3]) and 1 or (axes[2] >= axes[3] and 2 or 3)
		end
		local rot = pick == 1 and CFrame.Angles(0, 0, math.pi / 2) or pick == 3 and CFrame.Angles(-math.pi / 2, 0, 0) or CFrame.new()
		local along = axes[pick]
		local offset = info.shield and math.max(1.0, along / 2 + 0.6) or math.max(0.2, along / 2 - 0.35)
		if info.shield and kind ~= "Chair" then
			-- a shield is held by its middle, face out: the long side goes across your body
			offset = 1.1
		end
		return CFrame.new(0, offset, 0) * rot
	end

	local function makeTool(kind, parts)
		local info = KINDS[kind]
		local tool = Instance.new("Tool")
		tool.Name = kind
		tool.CanBeDropped = false
		tool.RequiresHandle = true
		tool:SetAttribute("Prop", kind)
		tool:SetAttribute("Weight", info.weight)
		tool:SetAttribute("Sharp", info.sharp or nil)
		tool:SetAttribute("Shield", info.shield or nil)
		tool.ToolTip = info.sharp and "Click slash / V stab / Y throw" or info.shield and "Click bash / RMB block / Y throw" or "Click swing / V overhead / Y throw"
		tool.Grip = (CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(0, 0.3, 0)):Inverse()
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Size = Vector3.new(0.3, 0.3, 0.3)
		handle.Transparency = 1
		handle.CanCollide = false
		handle.Massless = true
		handle.CFrame = CFrame.new()
		handle.Parent = tool
		local box, size = boxOf(parts)
		local hold = holdFrame(kind, info, box, size)
		for _, part in parts do
			local copy = part:Clone()
			for _, child in copy:GetChildren() do
				if not (child:IsA("Decal") or child:IsA("Texture") or child:IsA("SpecialMesh") or child:IsA("SurfaceAppearance")) then
					child:Destroy()
				end
			end
			for _, tag in CollectionService:GetTags(copy) do
				CollectionService:RemoveTag(copy, tag)
			end
			copy.Anchored = false
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.Massless = true
			copy.CFrame = hold * box:ToObjectSpace(part.CFrame)
			copy:SetAttribute("PropPiece", true)
			copy.Parent = tool
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = handle, copy
			w.Parent = copy
		end
		tool:SetAttribute("Length", math.max(size.X, size.Y, size.Z))
		return tool
	end

	-- the tool's pieces back out into the world as a loose physical item (dropped, thrown, swapped)
	local function toWorld(tool, cf, velocity, spin)
		local kind = tool:GetAttribute("Prop")
		local model = Instance.new("Model")
		model.Name = kind
		model:SetAttribute("PropItem", kind)
		local handle = tool:FindFirstChild("Handle")
		local pieces = {}
		for _, p in tool:GetChildren() do
			if p:IsA("BasePart") and p ~= handle then
				table.insert(pieces, p)
			end
		end
		if #pieces == 0 then
			tool:Destroy()
			return nil
		end
		local base = handle.CFrame
		local main
		for _, p in pieces do
			local rel = base:ToObjectSpace(p.CFrame)
			for _, c in p:GetChildren() do
				if c:IsA("WeldConstraint") then
					c:Destroy()
				end
			end
			p.Parent = model
			p.CFrame = cf * rel
			p.CanCollide = true
			p.CanQuery = true
			p.CanTouch = true
			p.Massless = false
			p.Anchored = false
			p.CollisionGroup = "Debris" -- never trips anyone up
			if not main or p.Size.Magnitude > main.Size.Magnitude then
				main = p
			end
		end
		for _, p in pieces do
			if p ~= main then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = main, p
				w.Parent = p
			end
		end
		model.PrimaryPart = main
		tool:Destroy()
		model.Parent = workspace.Debris
		if velocity then
			main.AssemblyLinearVelocity = velocity
			main.AssemblyAngularVelocity = spin or Vector3.zero
		end
		return model, main
	end

	local function dropProp(player, tool)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			tool:Destroy()
			return
		end
		local model = toWorld(tool, root.CFrame * CFrame.new(1, -1.5, -1.5), Vector3.new(0, 2, 0))
		if model then
			task.delay(0.8, function()
				if model.Parent then
					addGrab(model)
				end
			end)
		end
	end

	local function shatter(at, color, big)
		for i = 1, big and 10 or 6 do
			local s = Instance.new("Part")
			s.Size = Vector3.new(0.1 + math.random() * 0.4, 0.06, 0.1 + math.random() * 0.4)
			s.Color = color
			s.Material = Enum.Material.SmoothPlastic
			s.CollisionGroup = "Debris"
			s.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
			s.Parent = workspace.Debris
			s.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 30, 8 + math.random() * 16, (math.random() - 0.5) * 30)
			Debris:AddItem(s, 2.5)
		end
	end

	-- bend down / reach up where you stand, and the item flies into your hand
	local function pickUp(player, model, parts, kind)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
		if not isAlive(character) or not root or RagdollKit.IsRagdolled(character) or character:GetAttribute("Grabbed") then
			return
		end
		if character:GetAttribute("PickingUp") then
			return
		end
		character:SetAttribute("PickingUp", true)
		local old = ownedProp(player)
		if old then
			dropProp(player, old) -- one thing at a time: the old one goes on the floor
		end
		local box = boxOf(parts)
		local dy = box.Position.Y - root.Position.Y
		local anim = dy < -1.2 and "PropBend" or dy > 1.6 and "PropReach" or "PropGrab"
		fx:FireAllClients("SwingAnim", character, anim)
		cutLoose(parts)
		local rel = {}
		for _, p in parts do
			rel[p] = box:ToObjectSpace(p.CFrame)
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
		end
		for _, d in model:GetDescendants() do
			if d:IsA("ProximityPrompt") then
				d:Destroy()
			end
		end
		-- the hand gets to it at about 40% of the move, then the item rides the hand back up
		local t0 = os.clock()
		local reach, back = 0.22, 0.2
		while os.clock() - t0 < reach + back do
			local t = os.clock() - t0
			local target = hand and hand.Position or root.Position
			local f = t < reach and 0 or math.clamp((t - reach) / back, 0, 1)
			local at = box.Position:Lerp(target, f * f * (3 - 2 * f))
			for _, p in parts do
				if p.Parent then
					p.CFrame = (CFrame.new(at) * (box - box.Position)) * rel[p]
				end
			end
			RunService.Heartbeat:Wait()
		end
		character:SetAttribute("PickingUp", nil)
		if not isAlive(character) then
			for _, p in parts do
				p.Anchored = false
				p.CanCollide = true
			end
			return
		end
		local tool = makeTool(kind, parts)
		for _, p in parts do
			p:Destroy()
		end
		if model:IsA("Model") and model.Parent and #model:GetChildren() == 0 then
			model:Destroy()
		end
		local h = character:FindFirstChildOfClass("Humanoid")
		if h then
			h:UnequipTools() -- the gun (or whatever) goes back on your belt
		end
		tool.Parent = character
		local info = KINDS[kind]
		if info.weight >= 8 then
			notify(player, ("You heave up the %s. It weighs a TON."):format(kind))
		end
	end

	-- give a world item its Grab prompt. `item` is a Model (spawned/dropped) or a single named part
	function addGrab(item)
		local kind = item:GetAttribute("PropItem") or item.Name
		local info = KINDS[kind]
		if not info then
			return
		end
		local main = item:IsA("Model") and (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart")) or item
		if not main or main:FindFirstChild("GrabPrompt") then
			return
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GrabPrompt"
		prompt.ActionText = "Grab"
		prompt.ObjectText = kind
		prompt.KeyboardKeyCode = Enum.KeyCode.Q
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 6
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, -70) -- above the Search prompt, never on it
		prompt.ClickablePrompt = false -- clicking to swing never grabs the thing you're swinging past
		prompt.Style = Enum.ProximityPromptStyle.Default
		prompt.Parent = main
		prompt.Triggered:Connect(function(player)
			if not main.Parent then
				return
			end
			local parts
			if item:IsA("Model") then
				parts = {}
				for _, p in item:GetDescendants() do
					if p:IsA("BasePart") then
						table.insert(parts, p)
					end
				end
			else
				parts = { item }
				-- pieces that belong with it (the laptop's screen, the plant in its pot)
				for _, name in info.with or {} do
					local best, bestD = nil, 3.5
					for _, s in item.Parent:GetChildren() do
						if s.Name == name and s:IsA("BasePart") then
							local d = (s.Position - item.Position).Magnitude
							if d < bestD then
								best, bestD = s, d
							end
						end
					end
					if best then
						table.insert(parts, best)
					end
				end
			end
			pickUp(player, item, parts, kind)
		end)
	end

	------------------------------------------------------------------ new stuff in the store
	local function part(model, name, size, cf, color, material, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local function finish(model, main)
		model.PrimaryPart = main
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") and p ~= main then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = main, p
				w.Parent = p
			end
		end
		model:SetAttribute("PropItem", model.Name)
		return model
	end
	local BUILD = {}
	function BUILD.Plate(cf)
		local m = Instance.new("Model")
		m.Name = "Plate"
		local main = part(m, "Plate", Vector3.new(0.12, 1.3, 1.3), cf * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(250, 250, 255), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		part(m, "Rim", Vector3.new(0.13, 1.36, 1.36), main.CFrame * CFrame.new(-0.01, 0, 0), Color3.fromRGB(60, 140, 230), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder).Transparency = 0
		main.Size = Vector3.new(0.14, 1.2, 1.2)
		return finish(m, main)
	end
	function BUILD.Fork(cf)
		local m = Instance.new("Model")
		m.Name = "Fork"
		local main = part(m, "Fork", Vector3.new(0.1, 0.06, 0.8), cf, Color3.fromRGB(205, 210, 220), Enum.Material.Metal)
		for i = -1, 1 do
			part(m, "Tine", Vector3.new(0.03, 0.04, 0.3), cf * CFrame.new(i * 0.035, 0, -0.52), Color3.fromRGB(205, 210, 220), Enum.Material.Metal)
		end
		return finish(m, main)
	end
	BUILD["Kitchen Knife"] = function(cf)
		local m = Instance.new("Model")
		m.Name = "Kitchen Knife"
		local main = part(m, "Grip", Vector3.new(0.16, 0.5, 0.12), cf, Color3.fromRGB(40, 30, 30))
		part(m, "Blade", Vector3.new(0.05, 0.85, 0.22), cf * CFrame.new(0, 0.66, 0.03), Color3.fromRGB(220, 225, 235), Enum.Material.Metal)
		part(m, "Tip", Vector3.new(0.05, 0.18, 0.12), cf * CFrame.new(0, 1.15, -0.02) * CFrame.Angles(0.4, 0, 0), Color3.fromRGB(220, 225, 235), Enum.Material.Metal)
		return finish(m, main)
	end
	function BUILD.Scissors(cf)
		local m = Instance.new("Model")
		m.Name = "Scissors"
		local main = part(m, "Pivot", Vector3.new(0.12, 0.12, 0.12), cf, Color3.fromRGB(200, 200, 210), Enum.Material.Metal)
		part(m, "BladeA", Vector3.new(0.05, 0.75, 0.07), cf * CFrame.new(0.03, 0.38, 0) * CFrame.Angles(0, 0, 0.08), Color3.fromRGB(220, 225, 235), Enum.Material.Metal)
		part(m, "BladeB", Vector3.new(0.05, 0.75, 0.07), cf * CFrame.new(-0.03, 0.38, 0) * CFrame.Angles(0, 0, -0.08), Color3.fromRGB(220, 225, 235), Enum.Material.Metal)
		part(m, "LoopA", Vector3.new(0.3, 0.3, 0.08), cf * CFrame.new(0.13, -0.25, 0), Color3.fromRGB(255, 80, 120))
		part(m, "LoopB", Vector3.new(0.3, 0.3, 0.08), cf * CFrame.new(-0.13, -0.25, 0), Color3.fromRGB(255, 80, 120))
		return finish(m, main)
	end
	BUILD["Frying Pan"] = function(cf)
		local m = Instance.new("Model")
		m.Name = "Frying Pan"
		local main = part(m, "Pan", Vector3.new(0.25, 1.7, 1.7), cf * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(45, 45, 50), Enum.Material.Metal, Enum.PartType.Cylinder)
		part(m, "PanHandle", Vector3.new(0.18, 0.1, 1.4), cf * CFrame.new(0, 0.05, 1.5), Color3.fromRGB(30, 30, 32))
		return finish(m, main)
	end
	BUILD["Trash Can Lid"] = function(cf)
		local m = Instance.new("Model")
		m.Name = "Trash Can Lid"
		local main = part(m, "Lid", Vector3.new(0.15, 2.4, 2.4), cf * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(150, 155, 160), Enum.Material.DiamondPlate, Enum.PartType.Cylinder)
		part(m, "LidHandle", Vector3.new(0.6, 0.18, 0.18), cf * CFrame.new(0, 0.15, 0), Color3.fromRGB(110, 110, 115), Enum.Material.Metal)
		return finish(m, main)
	end
	BUILD["Wet Floor Sign"] = function(cf)
		local m = Instance.new("Model")
		m.Name = "Wet Floor Sign"
		local main = part(m, "Board", Vector3.new(1.6, 2.6, 0.12), cf * CFrame.new(0, 1.3, -0.35) * CFrame.Angles(-0.27, 0, 0), Color3.fromRGB(255, 210, 30))
		local back = part(m, "BoardBack", Vector3.new(1.6, 2.6, 0.12), cf * CFrame.new(0, 1.3, 0.35) * CFrame.Angles(0.27, 0, 0), Color3.fromRGB(255, 210, 30))
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local g = Instance.new("SurfaceGui")
			g.Face = face
			g.CanvasSize = Vector2.new(160, 260)
			g.Parent = main
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Font = Enum.Font.FredokaOne
			t.TextScaled = true
			t.TextColor3 = Color3.fromRGB(30, 30, 30)
			t.Text = "CAUTION\nWET\nFLOOR\n(probably)"
			t.Parent = g
		end
		local _ = back
		return finish(m, main)
	end

	local function placeOn(model, top)
		model.Parent = workspace.Store:FindFirstChild("Props") or (function()
			local f = Instance.new("Folder")
			f.Name = "Props"
			f.Parent = workspace.Store
			return f
		end)()
		addGrab(model)
	end
	local function topOf(p)
		return p.CFrame * CFrame.new(0, p.Size.Y / 2, 0)
	end

	local function stockProps()
		local store = workspace:FindFirstChild("Store")
		if not store then
			return
		end
		local old = store:FindFirstChild("Props")
		if old then
			old:Destroy()
		end
		local n = 0
		for _, d in store:GetDescendants() do
			if not d:IsA("BasePart") then
				continue
			end
			local parent = d.Parent and d.Parent.Name
			if KINDS[d.Name] and d.Name ~= "Chair" and d.Name ~= "Plate" then
				-- things already in the store: every 3rd book, all the small stuff
				if d.Name ~= "Book" or math.random() < 0.3 then
					addGrab(d)
					n += 1
				end
			elseif d.Name == "Placemat" then
				local top = topOf(d)
				placeOn(BUILD.Plate(top * CFrame.new(0, 0.07, 0)))
				placeOn(BUILD.Fork(top * CFrame.new(0.95, 0.05, 0) * CFrame.Angles(0, math.pi / 2, 0)))
				n += 2
			elseif d.Name == "Top" and parent == "DiningTable" then
				local top = topOf(d)
				for i = 0, 2 do
					placeOn(BUILD.Plate(top * CFrame.new(-2.6, 0.08 + i * 0.15, 0)))
				end
				n += 3
			elseif d.Name == "Counter" and parent == "KitchenIsland" then
				local top = topOf(d)
				for i = 0, 3 do
					placeOn(BUILD.Plate(top * CFrame.new(3.6, 0.08 + i * 0.15, 0)))
				end
				placeOn(BUILD["Kitchen Knife"](top * CFrame.new(-3.8, 0.1, 0.8) * CFrame.Angles(math.pi / 2, 0, 0.3)))
				n += 5
			elseif d.Name == "Stove" then
				placeOn(BUILD["Frying Pan"](topOf(d) * CFrame.new(0, 0.15, 0)))
				n += 1
			elseif d.Name == "Counter" and parent == "CounterRow" then
				local top = topOf(d)
				for i = 0, 2 do
					placeOn(BUILD["Kitchen Knife"](top * CFrame.new(7.5 + i * 0.4, 0.1, 0.6) * CFrame.Angles(math.pi / 2, 0, 0.2)))
				end
				n += 3
			elseif d.Name == "Trash Bag" and math.random() < 0.5 then
				placeOn(BUILD["Trash Can Lid"](CFrame.new(d.Position + Vector3.new(1.8, -d.Size.Y / 2 + 1.25, 0)) * CFrame.Angles(0, math.random() * 6, 0) * CFrame.Angles(0.25, 0, 0)))
				n += 1
			elseif d.Name == "TV" and parent == "TVStand" then
				addGrab(d)
				n += 1
			end
		end
		-- a wet floor sign or two in every room, standing on the floor near the rug
		for _, room in (store:FindFirstChild("Rooms") or store):GetChildren() do
			local rug = room:FindFirstChild("Rug", true)
			if rug and rug:IsA("Model") then
				local cf = rug:GetPivot()
				placeOn(BUILD["Wet Floor Sign"](CFrame.new(cf.Position + Vector3.new(2, 0.1, 2)) * CFrame.Angles(0, math.random() * 6, 0)))
				n += 1
			end
		end
		return n
	end
	Core.stockProps = stockProps

	------------------------------------------------------------------ hurting things
	-- where on the body a hit landed, by height on the minion (its parts are big round slices, so the
	-- part name alone can't tell an eye poke from a forehead bonk). Only the front counts for stuns.
	local function zoneOf(minion, hitPart, point)
		local bone = Core.bodyPart and Core.bodyPart(minion, hitPart) or hitPart
		local root = minion:FindFirstChild("HumanoidRootPart")
		if not bone or not root or minion:FindFirstChild("Head") == nil then
			return nil, bone
		end
		local rel = root.CFrame:PointToObjectSpace(point)
		local scale = minion.Head.Size.Y / 1.9
		local y = rel.Y / math.max(scale, 0.2)
		local front = rel.Z < 0.15
		if not front then
			return nil, bone
		end
		if y > 1.25 then
			return "Eye", bone
		elseif y > 0.75 and y < 1.2 then
			return "Throat", bone
		elseif y < -0.25 and y > -1.4 then
			return "Groin", bone
		end
		return nil, bone
	end

	local STUN_TEXT = {
		Eye = { "MY EYE!", "POKED IN THE PEEPER!", "CAN'T SEE!!" },
		Throat = { "GACK!", "*wheeze*", "THROAT CHOP!" },
		Groin = { "LOW BLOW!", "OOOOF... RIGHT THERE", "*tiny squeak*" },
	}
	local function stun(minion, zone, seconds)
		local root = minion:FindFirstChild("HumanoidRootPart")
		local h = minion:FindFirstChildOfClass("Humanoid")
		if not root or not h or h.Health <= 0 then
			return
		end
		local untilT = os.clock() + seconds
		minion:SetAttribute("StunnedUntil", untilT)
		minion:SetAttribute("StunZone", zone)
		local list = STUN_TEXT[zone]
		popup(minion:FindFirstChild("Head") or root, list[math.random(#list)], Color3.fromRGB(255, 240, 120))
		fx:FireAllClients("SwingAnim", minion, "Stun" .. zone)
		if not root.Anchored and not RagdollKit.IsRagdolled(minion) then
			root.Anchored = true
			minion:SetAttribute("StunAnchored", true)
		end
		task.delay(seconds, function()
			if minion.Parent and (minion:GetAttribute("StunnedUntil") or 0) <= os.clock() + 0.05 then
				minion:SetAttribute("StunnedUntil", nil)
				if minion:GetAttribute("StunAnchored") then
					minion:SetAttribute("StunAnchored", nil)
					root.Anchored = false
				end
			end
		end)
	end
	Core.stunMinion = stun

	local function bleed(minion, part, seconds, big)
		fx:FireAllClients("Bleed", part, seconds, big and 1 or 0)
	end

	-- the precise point you're looking at (for eyes/throat/groin), within arm's reach
	local function aimHit(character, origin, dir, reach)
		local root = character:FindFirstChild("HumanoidRootPart")
		if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 0.5 then
			return nil
		end
		if (origin - root.Position).Magnitude > 6 then
			origin = root.Position + Vector3.new(0, 1.5, 0)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { minionsFolder, Core.humans }
		local r = workspace:Raycast(origin, dir.Unit * (reach + 2), params)
		if not r then
			return nil
		end
		local minion = r.Instance:FindFirstAncestorOfClass("Model")
		while minion and minion.Parent ~= minionsFolder and minion.Parent ~= Core.humans do
			minion = minion:FindFirstAncestorOfClass("Model")
		end
		if minion then
			return minion, r.Instance, r.Position
		end
	end

	local function stats(info, move)
		local w = info.weight
		local s = {
			windup = 0.07 + w * 0.028,
			cooldown = 0.32 + w * 0.085,
			power = 16 + w * 7.5,
			damage = 4 + w * 2.4,
			reach = 4.2 + math.min(w, 6) * 0.15,
		}
		if move == "Overhead" then
			s.windup += 0.14
			s.cooldown += 0.25
			s.power *= 1.45
			s.damage *= 1.5
		elseif move == "Stab" then
			s.windup = 0.1
			s.cooldown = 0.38
			s.power = 8
			s.damage = 14
		elseif move == "Slash" then
			s.windup = 0.08
			s.cooldown = 0.34
			s.power = 12
			s.damage = 10
		elseif move == "Bash" then
			s.power *= 1.2
			s.damage *= 0.6
		end
		if info.soft then
			s.power = 9
			s.damage = 0
		end
		return s
	end

	local lastMove = {}
	local function propAttack(player, move, origin, dir)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not isAlive(character) or not root or RagdollKit.IsRagdolled(character) or character:GetAttribute("Grabbed") then
			return
		end
		local tool, info = holding(character)
		if not tool or not info then
			return
		end
		local kind = tool:GetAttribute("Prop") or "Chair"
		-- what this button does with this item
		if move == "Swing" then
			move = info.sharp and "Slash" or info.shield and "Bash" or "Swing"
		elseif move == "Heavy" then
			move = info.sharp and "Stab" or "Overhead"
		end
		local s = stats(info, move)
		local now = os.clock()
		if (lastMove[player] or 0) > now then
			return
		end
		lastMove[player] = now + s.cooldown
		local anim = move == "Swing" and (info.weight >= 5 and "PropHeavySwing" or "Bat") or move == "Overhead" and "Chair" or ("Prop" .. move)
		fx:FireAllClients("SwingAnim", character, anim)
		task.wait(s.windup)
		if (character:GetAttribute("FlinchAt") or 0) >= now or not isAlive(character) or RagdollKit.IsRagdolled(character) or tool.Parent ~= character then
			return
		end
		local look = root.CFrame.LookVector
		-- precise aim first (eyes, throat, groin, face), otherwise anything in the swing's path
		local minion, hitPart, point = aimHit(character, origin, dir, s.reach)
		if minion and (minion:FindFirstChild("HumanoidRootPart") and (minion.HumanoidRootPart.Position - root.Position).Magnitude > s.reach + 2) then
			minion = nil
		end
		local targets = {}
		if minion then
			targets[minion] = { part = hitPart, point = point }
		end
		if move ~= "Stab" or not minion then
			-- a stab with no exact aim goes straight ahead, in a narrow line
			local box = root.CFrame * CFrame.new(0, move == "Overhead" and 0.4 or 0.6, -s.reach * 0.7)
			local width = move == "Stab" and 2 or move == "Slash" and 6 or 5
			for m, hit in meleeTargets(box, Vector3.new(width, 5, s.reach), box.Position) do
				if not targets[m] then
					targets[m] = { part = hit.part, point = hit.part.Position }
				end
			end
		end
		local hitAny = false
		for m, hit in targets do
			hitAny = true
			if Core.isHuman and Core.isHuman(m) then
				Core.hurtHuman(player, m, hit.part, look, s.power)
				continue
			end
			local h = m:FindFirstChildOfClass("Humanoid")
			local zone, bone = zoneOf(m, hit.part, hit.point)
			if info.soft then
				popup(hit.part, ({ "FWUMP!", "*pomf*", "boop", "SQUISH" })[math.random(4)], Color3.fromRGB(255, 200, 240))
				fx:FireAllClients("KickHit", character, hit.point, 8)
				local mr = m:FindFirstChild("HumanoidRootPart")
				if mr and not mr.Anchored then
					mr.AssemblyLinearVelocity += look * 18
				end
			elseif move == "Stab" then
				fx:FireAllClients("KickHit", character, hit.point, 10)
				bleed(m, bone or hit.part, 2.5, false)
				if bone and bone.Name == "Head" then
					local stabs = (m:GetAttribute("FaceStabs") or 0) + 1
					m:SetAttribute("FaceStabs", stabs)
					if stabs >= 4 then
						h.Health = 0
						popup(bone, "STAB STAB STAB STAB!!", Color3.fromRGB(255, 70, 90))
						fx:FireAllClients("Drama", hit.point, D("DramaPower"))
						bleed(m, bone, 4, true)
						RagdollKit.Ragdoll(m, { FlingPower = 14, FlingUp = 0.2, SpinPower = 3, GetUpAfter = 0 }, look)
					else
						popup(bone, ("STAB %d/4"):format(stabs), Color3.fromRGB(255, 120, 120))
						h.Health = math.max(1, h.Health - s.damage)
						stun(m, zone == "Throat" and "Throat" or "Eye", 0.9)
					end
				else
					h.Health = math.max(1, h.Health - s.damage)
					if zone then
						stun(m, zone, 2.2)
					else
						popup(hit.part, "STAB!", Color3.fromRGB(255, 120, 120))
					end
				end
			elseif move == "Slash" then
				fx:FireAllClients("KickHit", character, hit.point, 14)
				bleed(m, bone or hit.part, 2, false)
				h.Health = math.max(1, h.Health - s.damage)
				if zone then
					stun(m, zone, 2)
				else
					popup(hit.part, ({ "SLASH!", "SHHK!", "SNIP!" })[math.random(3)], Color3.fromRGB(255, 130, 130))
					local mr = m:FindFirstChild("HumanoidRootPart")
					if mr and not mr.Anchored then
						mr.AssemblyLinearVelocity += look * 12
					end
				end
			elseif zone and info.weight < 4 and move == "Swing" then
				-- a light, well-placed hit: stunned instead of sent flying
				fx:FireAllClients("KickHit", character, hit.point, 12)
				h.Health = math.max(1, h.Health - s.damage * 0.6)
				stun(m, zone, 2.4)
			else
				hitMinion(m, hit.part, look, s.power, s.damage, move == "Overhead" and -0.35 or (move == "Bash" and 0.15 or 0.3), character, true)
				if move == "Bash" and info.weight >= 10 then
					popup(hit.part, "TELEVISION'D!", Color3.fromRGB(140, 200, 255))
				end
			end
			if move ~= "Stab" then
				break -- one body per swing (a TV bash can take a second one)
			end
		end
		if not hitAny and move ~= "Stab" then
			if hitInFront(character, root, look, s.power, s.reach) then
				hitAny = true
			end
		end
		-- breakables break on their first good hit
		if hitAny and info.shatter and not info.soft then
			local color = Color3.fromRGB(250, 250, 255)
			for _, p in tool:GetChildren() do
				if p:IsA("BasePart") and p.Name ~= "Handle" then
					color = p.Color
					break
				end
			end
			local handle = tool:FindFirstChild("Handle")
			shatter(handle and handle.Position or root.Position, color, info.weight > 2)
			popup(character:FindFirstChild("Head") or root, info.plate and "PLATE SMASH!" or "CRASH!", Color3.fromRGB(255, 220, 150))
			tool:Destroy()
		end
	end

	-- Y: throw it
	local function propThrow(player, origin, dir)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not isAlive(character) or not root or RagdollKit.IsRagdolled(character) or character:GetAttribute("Grabbed") then
			return
		end
		local tool, info = holding(character)
		if not tool or not tool:GetAttribute("Prop") then
			return -- the chair stays a melee chair
		end
		if (lastMove[player] or 0) > os.clock() then
			return
		end
		lastMove[player] = os.clock() + 0.6
		if typeof(dir) ~= "Vector3" or dir.Magnitude < 0.5 then
			dir = root.CFrame.LookVector
		end
		dir = dir.Unit
		local w = info.weight
		local speed = w >= 10 and 32 or math.clamp(100 - w * 9, 40, 95)
		fx:FireAllClients("SwingAnim", character, w >= 8 and "PropHeave" or "PropThrow")
		task.wait(w >= 8 and 0.3 or 0.14)
		if tool.Parent ~= character then
			return
		end
		local start = root.CFrame * CFrame.new(0.6, 1.4, -1.6)
		local spin = info.plate and Vector3.new(0, 40, 0) or info.sharp and root.CFrame.RightVector * 30 or Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 10
		local kind = tool:GetAttribute("Prop")
		local model, main = toWorld(tool, CFrame.lookAt(start.Position, start.Position + dir) * (info.plate and CFrame.new() or CFrame.Angles(-math.pi / 2, 0, 0)), dir * speed + Vector3.new(0, w >= 10 and 14 or 6, 0), spin)
		if not model then
			return
		end
		local done = false
		local hitSet = {}
		local t0 = os.clock()
		local conn
		conn = RunService.Heartbeat:Connect(function()
			if done or not main.Parent or os.clock() - t0 > 2.5 then
				conn:Disconnect()
				if main.Parent and not done then
					addGrab(model)
				end
				return
			end
			local v = main.AssemblyLinearVelocity
			if v.Magnitude < 8 and os.clock() - t0 > 0.25 then
				conn:Disconnect()
				addGrab(model)
				return
			end
			for m, hit in meleeTargets(main.CFrame, main.Size + Vector3.new(1, 1, 1), main.Position) do
				if hitSet[m] then
					continue
				end
				hitSet[m] = true
				local look = v.Unit
				if Core.isHuman and Core.isHuman(m) then
					Core.hurtHuman(player, m, hit.part, look, 10 + w * 6)
				else
					local h = m:FindFirstChildOfClass("Humanoid")
					local zone, bone = zoneOf(m, hit.part, main.Position)
					if info.sharp then
						bleed(m, bone or hit.part, 3, true)
						h.Health = math.max(1, h.Health - 16)
						popup(hit.part, kind == "Fork" and "FORKED!" or "THUNK!", Color3.fromRGB(255, 120, 120))
						stun(m, zone or "Eye", 1.6)
					elseif info.soft then
						popup(hit.part, "boop.", Color3.fromRGB(255, 200, 240))
					elseif bone and bone.Name == "Head" and w < 4 then
						popup(hit.part, info.plate and "PLATE TO THE FACE!" or "BONK!", Color3.fromRGB(255, 230, 120))
						h.Health = math.max(1, h.Health - (6 + w * 3))
						stun(m, "Eye", 2.2)
					else
						hitMinion(m, hit.part, look, 12 + w * v.Magnitude * 0.12, 4 + w * 2.2, 0.25, character, w >= 3)
					end
				end
				if info.shatter then
					done = true
					shatter(main.Position, main.Color, w > 2)
					model:Destroy()
					conn:Disconnect()
					return
				end
				main.AssemblyLinearVelocity = v * 0.35
			end
		end)
	end

	propRemote.OnServerEvent:Connect(function(player, action, a, b)
		if action == "Swing" or action == "Heavy" then
			propAttack(player, action, a, b)
		elseif action == "Throw" then
			propThrow(player, a, b)
		elseif action == "Block" then
			local character = player.Character
			if character then
				local on = a == true and isAlive(character) and not RagdollKit.IsRagdolled(character)
				character:SetAttribute("Blocking", on or nil)
			end
		end
	end)

	-- blocking, and stunned minions can't grab
	local attack = Core.onAttack
	function Core.onAttack(minion, character)
		if (minion:GetAttribute("StunnedUntil") or 0) > os.clock() then
			return true
		end
		if character:GetAttribute("Blocking") and not character:GetAttribute("Grabbed") then
			local root = character:FindFirstChild("HumanoidRootPart")
			local mroot = minion:FindFirstChild("HumanoidRootPart")
			if root and mroot then
				local to = (mroot.Position - root.Position) * Vector3.new(1, 0, 1)
				if to.Magnitude > 0.1 and root.CFrame.LookVector:Dot(to.Unit) > 0.15 then
					if (character:GetAttribute("BlockedAt") or 0) + 0.5 > os.clock() then
						return true
					end
					character:SetAttribute("BlockedAt", os.clock())
					local tool, info = holding(character)
					local dir = to.Unit
					if tool and info and info.shield then
						popup(minion:FindFirstChild("Head") or mroot, info.weight >= 10 and "BLOCKED BY A TV!" or "BLOCKED!", Color3.fromRGB(140, 220, 255))
						RagdollKit.Ragdoll(minion, { FlingPower = 26 + info.weight * 3, FlingUp = 0.3, SpinPower = 3, GetUpAfter = 1.3 }, dir)
					else
						popup(minion:FindFirstChild("Head") or mroot, "BLOCKED!", Color3.fromRGB(200, 220, 255))
						if not mroot.Anchored then
							mroot.AssemblyLinearVelocity += dir * 28 + Vector3.new(0, 8, 0)
						end
						root.AssemblyLinearVelocity += -dir * 16
					end
					character:SetAttribute("SafeUntil", os.clock() + 0.7)
					fx:FireAllClients("KickHit", character, mroot.Position, 16)
					return true
				end
			end
		end
		return attack and attack(minion, character)
	end

	-- the old chair pickup: now it's a shield too
	local function hookCharacter(character)
		character.ChildAdded:Connect(function(t)
			if t:IsA("Tool") and t:GetAttribute("Melee") == "Chair" then
				t:SetAttribute("Shield", true)
				t:SetAttribute("Weight", 6)
			end
		end)
	end
	local function hookPlayer(p)
		p.CharacterAdded:Connect(hookCharacter)
		if p.Character then
			hookCharacter(p.Character)
		end
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, p in Players:GetPlayers() do
		hookPlayer(p)
	end

	-- heavy things slow you down while you carry them (your own screen applies CarryMul to your speed)
	RunService.Heartbeat:Connect(function()
		for _, p in Players:GetPlayers() do
			local ch = p.Character
			local tool, info = holding(ch)
			local w = info and info.weight or 0
			local mul = w >= 5 and math.clamp(1 - (w - 4) * 0.045, 0.55, 1) or 1
			if (ch and ch:GetAttribute("CarryMul") or 1) ~= mul and ch then
				ch:SetAttribute("CarryMul", mul ~= 1 and mul or nil)
			end
			local _ = tool
		end
	end)

	-- drawers and kitchen cabinets: sometimes a knife, fork or scissors comes up out of them
	local extra = Core.searchExtra
	function Core.searchExtra(player, spot)
		if extra and extra(player, spot) then
			return true
		end
		local parent = spot.Parent and spot.Parent.Name or ""
		local kitchen = parent == "CounterRow" or parent == "KitchenIsland"
		local desk = parent == "Desk" or parent == "Nightstand"
		if not (spot.Name == "Drawer" or spot.Name == "Cabinet" or spot.Name == "Cabinet Door") or not (kitchen or desk) then
			return false
		end
		if spot:GetAttribute("PropFound") or math.random() > (kitchen and 0.45 or 0.3) then
			return false
		end
		spot:SetAttribute("PropFound", true)
		local kind = kitchen and (math.random() < 0.6 and "Kitchen Knife" or "Fork") or "Scissors"
		local model = BUILD[kind](spot.CFrame * CFrame.new(0, 0.3, 0.8) * CFrame.Angles(math.pi / 2, 0, 0))
		model.Parent = workspace.Debris
		local parts = {}
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				table.insert(parts, p)
			end
		end
		notify(player, kind == "Kitchen Knife" and "A KNIFE. Careful now." or kind == "Fork" and "A fork! Fancy." or "Scissors! Run with them.")
		task.spawn(pickUp, player, model, parts, kind)
		return true
	end

	local restock = Core.stockSupplies
	function Core.stockSupplies(free)
		if restock then
			restock(free)
		end
		stockProps()
	end
end)()
