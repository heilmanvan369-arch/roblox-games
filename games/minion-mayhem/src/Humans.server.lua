-- ================================================================== Stage 4 (Dec 12 upgrade round)
-- Humans who wander the store, run and hide when trouble starts. Hurt one and THE GLOVE comes
-- down out of the sky and bats you through up to three buildings. You land with every bone
-- shattered and lie there until someone patches you up with 3 bandages and a splint, crafted
-- from cloth, sticks and tape found while searching. (Inlined into MinionGame by patch_stage4.py.)
;(function()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local PathfindingService = game:GetService("PathfindingService")

	local folder = workspace:FindFirstChild("Humans") or Instance.new("Folder")
	folder.Name = "Humans"
	folder.Parent = workspace
	Core.humans = folder
	function Core.isHuman(model)
		return model ~= nil and model.Parent == folder
	end

	------------------------------------------------------------------ building a person
	local SKIN = {
		Color3.fromRGB(255, 224, 196), Color3.fromRGB(241, 194, 150), Color3.fromRGB(224, 172, 120),
		Color3.fromRGB(198, 134, 86), Color3.fromRGB(150, 98, 62), Color3.fromRGB(104, 66, 42),
	}
	local SHIRT = {
		Color3.fromRGB(255, 95, 95), Color3.fromRGB(80, 170, 255), Color3.fromRGB(255, 200, 60),
		Color3.fromRGB(90, 210, 130), Color3.fromRGB(190, 110, 255), Color3.fromRGB(255, 140, 200),
		Color3.fromRGB(245, 245, 245), Color3.fromRGB(255, 150, 60),
	}
	local PANTS = {
		Color3.fromRGB(40, 60, 120), Color3.fromRGB(60, 60, 66), Color3.fromRGB(150, 120, 80),
		Color3.fromRGB(30, 30, 34), Color3.fromRGB(90, 130, 200), Color3.fromRGB(120, 40, 40),
	}
	local HAIR = {
		Color3.fromRGB(30, 22, 16), Color3.fromRGB(90, 56, 30), Color3.fromRGB(230, 190, 100),
		Color3.fromRGB(170, 60, 30), Color3.fromRGB(200, 200, 205), Color3.fromRGB(255, 120, 200),
	}
	local NAMES = { "Shopper", "Clerk", "Customer", "Jogger", "Tourist", "Neighbor", "Delivery Guy", "Grandma" }
	local SCREAMS = { "AAAAH!", "NOT AGAIN!", "HIDE!!", "I JUST CAME FOR MILK!", "RUN!", "EEEK!" }
	local OUCH = { "OW! HEY!", "I'M A CIVILIAN!", "MY SPLEEN!", "WHY?!", "I'M TELLING!", "THAT'S ILLEGAL!" }

	local function newPart(model, name, size, color, cf)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CFrame = cf
		p.CanCollide = false
		p.Parent = model
		return p
	end
	local function joint(name, p0, p1, at)
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0, m.Part1 = p0, p1
		m.C0 = p0.CFrame:ToObjectSpace(at)
		m.C1 = p1.CFrame:ToObjectSpace(at)
		m.Parent = p0
	end
	local function deco(base, name, size, color, cf, shape)
		local p = newPart(base.Parent, name, size, color, cf)
		p.Massless = true
		p.CanQuery = false
		p.CanTouch = false
		if shape then
			p.Shape = shape
		end
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = base, p
		w.Parent = p
		return p
	end

	local function buildHuman(at) -- at = CFrame on the floor, facing the way they look
		local m = Instance.new("Model")
		m.Name = NAMES[math.random(#NAMES)]
		local skin, shirt = SKIN[math.random(#SKIN)], SHIRT[math.random(#SHIRT)]
		local pants, hair = PANTS[math.random(#PANTS)], HAIR[math.random(#HAIR)]
		local function C(x, y, z)
			return at * CFrame.new(x, y, z)
		end
		local root = newPart(m, "HumanoidRootPart", Vector3.new(2, 2, 1), skin, C(0, 2.9, 0))
		root.Transparency = 1
		root.CanCollide = true
		local lower = newPart(m, "LowerTorso", Vector3.new(1.8, 0.6, 0.9), pants, C(0, 2.9, 0))
		local upper = newPart(m, "UpperTorso", Vector3.new(1.9, 1.5, 0.95), shirt, C(0, 3.95, 0))
		lower.CanCollide, upper.CanCollide = true, true
		local head = newPart(m, "Head", Vector3.new(1.15, 1.2, 1.15), skin, C(0, 5.3, 0))
		head.CanCollide = true
		local face = Instance.new("Decal")
		face.Name = "face"
		face.Texture = "rbxasset://textures/face.png"
		face.Face = Enum.NormalId.Front
		face.Parent = head
		deco(head, "Hair", Vector3.new(1.25, 0.35, 1.25), hair, C(0, 5.95, 0.02))
		deco(head, "Hair Back", Vector3.new(1.25, math.random() < 0.45 and 1.5 or 0.7, 0.3), hair, C(0, 5.55 - (math.random() < 0.45 and 0.4 or 0), 0.5))
		deco(upper, "Collar", Vector3.new(0.9, 0.12, 0.97), skin, C(0, 4.62, -0.01))
		joint("Root", root, lower, C(0, 2.9, 0))
		joint("Waist", lower, upper, C(0, 3.2, 0))
		joint("Neck", upper, head, C(0, 4.7, 0))
		for _, side in { -1, 1 } do
			local prefix = side < 0 and "Left" or "Right"
			local ua = newPart(m, prefix .. "UpperArm", Vector3.new(0.5, 1.2, 0.5), shirt, C(side * 1.2, 4.05, 0))
			local la = newPart(m, prefix .. "LowerArm", Vector3.new(0.45, 1.2, 0.45), skin, C(side * 1.2, 2.85, 0))
			deco(la, prefix .. "Hand", Vector3.new(0.5, 0.45, 0.5), skin, C(side * 1.2, 2.1, 0))
			joint(prefix .. "Shoulder", upper, ua, C(side * 1.2, 4.6, 0))
			joint(prefix .. "Elbow", ua, la, C(side * 1.2, 3.45, 0))
			local ul = newPart(m, prefix .. "UpperLeg", Vector3.new(0.62, 1.3, 0.62), pants, C(side * 0.45, 1.95, 0))
			local ll = newPart(m, prefix .. "LowerLeg", Vector3.new(0.55, 1.3, 0.55), pants, C(side * 0.45, 0.65, 0))
			deco(ll, prefix .. "Shoe", Vector3.new(0.62, 0.3, 0.95), Color3.fromRGB(35, 35, 40), C(side * 0.45, 0.15, -0.15))
			joint(prefix .. "Hip", lower, ul, C(side * 0.45, 2.6, 0))
			joint(prefix .. "Knee", ul, ll, C(side * 0.45, 1.3, 0))
		end
		local hum = Instance.new("Humanoid")
		hum.RigType = Enum.HumanoidRigType.R15
		hum.HipHeight = 1.9
		hum.WalkSpeed = 7
		hum.MaxHealth = 100
		hum.Health = 100
		hum.BreakJointsOnDeath = false
		hum.RequiresNeck = false
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.Parent = m
		m.PrimaryPart = root
		return m
	end

	------------------------------------------------------------------ fear: what makes them run
	local threats = {} -- loud noises: { pos, r, t }
	function Core.onNoise(position, radius)
		if #threats < 40 then
			table.insert(threats, { pos = position, r = math.max(radius or 0, 40), t = os.clock() + 4 })
		end
	end
	local function nearestThreat(root)
		local best, bd
		local now = os.clock()
		for i = #threats, 1, -1 do
			local th = threats[i]
			if now > th.t then
				table.remove(threats, i)
			else
				local d = (th.pos - root.Position).Magnitude
				if d < th.r and (not bd or d < bd) then
					best, bd = th.pos, d
				end
			end
		end
		for _, p in Players:GetPlayers() do
			local ch = p.Character
			local r = ch and ch:FindFirstChild("HumanoidRootPart")
			local tool = ch and ch:FindFirstChildOfClass("Tool")
			if r and tool and Core.isAlive(ch) then
				local d = (r.Position - root.Position).Magnitude
				if d < 20 and (not bd or d < bd) then
					best, bd = r.Position, d
				end
			end
		end
		for _, mn in Core.minions:GetChildren() do
			local r = mn:FindFirstChild("HumanoidRootPart")
			if r and Core.isAlive(mn) then
				local d = (r.Position - root.Position).Magnitude
				if d < 14 and (not bd or d < bd) then
					best, bd = r.Position, d
				end
			end
		end
		return best, bd
	end

	local spots = {}
	local function gatherSpots()
		table.clear(spots)
		local map = workspace:FindFirstChild("Store")
		if not map then
			return
		end
		for _, d in map:GetDescendants() do
			if d.Name == "SearchPrompt" and d.Parent:IsA("BasePart") then
				table.insert(spots, d.Parent)
			end
		end
	end

	local function pickHide(from, threat)
		local best, bestScore
		for _, s in spots do
			if s.Parent then
				local dMe = (s.Position - from).Magnitude
				if dMe < 70 and dMe > 3 then
					local score = (s.Position - threat).Magnitude - dMe * 0.6 + math.random() * 6
					if not bestScore or score > bestScore then
						best, bestScore = s, score
					end
				end
			end
		end
		if not best then
			local away = Vector3.new(from.X - threat.X, 0, from.Z - threat.Z)
			away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
			return from + away * 20
		end
		-- crouch on the far side of it
		local away = Vector3.new(best.Position.X - threat.X, 0, best.Position.Z - threat.Z)
		away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
		local p = best.Position + away * (math.max(best.Size.X, best.Size.Z) * 0.5 + 2)
		return Vector3.new(p.X, from.Y, p.Z)
	end

	local function followPath(human, hum, root, goal, maxTime)
		local path = PathfindingService:CreatePath({ AgentRadius = 1.4, AgentHeight = 5.6, AgentCanJump = true, WaypointSpacing = 4 })
		local ok = pcall(path.ComputeAsync, path, root.Position, goal)
		local points
		if ok and path.Status == Enum.PathStatus.Success then
			points = path:GetWaypoints()
			table.remove(points, 1)
		else
			points = { { Position = goal, Action = Enum.PathWaypointAction.Walk } }
		end
		local t0 = os.clock()
		for _, wp in points do
			if not human.Parent or human:GetAttribute("Ragdolled") or os.clock() - t0 > maxTime then
				return false
			end
			if wp.Action == Enum.PathWaypointAction.Jump then
				hum.Jump = true
			end
			hum:MoveTo(wp.Position)
			local w0 = os.clock()
			while human.Parent and os.clock() - w0 < 2 do
				local flat = Vector3.new(wp.Position.X - root.Position.X, 0, wp.Position.Z - root.Position.Z)
				if flat.Magnitude < 2.2 then
					break
				end
				task.wait(0.1)
			end
		end
		return true
	end

	local function setHiding(human, hum, on)
		human:SetAttribute("Hiding", on or nil)
		hum.HipHeight = on and 0.9 or 1.9
	end

	local function brain(human)
		local hum = human:FindFirstChildOfClass("Humanoid")
		local root = human:FindFirstChild("HumanoidRootPart")
		local state, hideUntil, nextWander, lastScream = "wander", 0, 0, 0
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		while human.Parent == folder and hum.Health > 0 do
			task.wait(0.3)
			if human:GetAttribute("Ragdolled") then
				state = "wander"
				setHiding(human, hum, false)
				continue
			end
			local threat, dist = nearestThreat(root)
			local now = os.clock()
			if threat and (state ~= "hide" or dist < 9) then
				-- RUN. Somewhere to hide, on the far side of something.
				state = "flee"
				setHiding(human, hum, false)
				human:SetAttribute("Panic", true)
				hum.WalkSpeed = 19
				if now - lastScream > 5 then
					lastScream = now
					Core.popup(human:FindFirstChild("Head") or root, SCREAMS[math.random(#SCREAMS)], Color3.fromRGB(255, 235, 120))
				end
				followPath(human, hum, root, pickHide(root.Position, threat), 8)
				if not human.Parent or human:GetAttribute("Ragdolled") then
					continue
				end
				human:SetAttribute("Panic", nil)
				hum:MoveTo(root.Position)
				hum.WalkSpeed = 0
				setHiding(human, hum, true)
				state, hideUntil = "hide", os.clock() + math.random(10, 16)
			elseif state == "hide" then
				if not threat and now > hideUntil then
					setHiding(human, hum, false)
					state, nextWander = "wander", 0
				end
			elseif now > nextWander then
				-- stroll a little way, as long as there's no wall in between
				hum.WalkSpeed = 7
				local a = math.random() * math.pi * 2
				local want = Vector3.new(math.cos(a), 0, math.sin(a)) * math.random(6, 14)
				params.FilterDescendantsInstances = { human, workspace:FindFirstChild("Debris") }
				local r = workspace:Raycast(root.Position, want, params)
				local goal = r and root.Position + want.Unit * math.max(0, (r.Position - root.Position).Magnitude - 2) or root.Position + want
				hum:MoveTo(goal)
				nextWander = now + math.random(3, 7)
			end
		end
	end

	local function spawnHumans(count)
		gatherSpots()
		if #spots == 0 then
			return
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { folder, Core.minions }
		for _ = 1, count do
			for _ = 1, 12 do
				local s = spots[math.random(#spots)]
				local a = math.random() * math.pi * 2
				local p = s.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * (math.max(s.Size.X, s.Size.Z) * 0.5 + 3)
				local down = workspace:Raycast(p + Vector3.new(0, 5, 0), Vector3.new(0, -14, 0), params)
				if down and down.Normal.Y > 0.8 then
					local clear = workspace:GetPartBoundsInBox(CFrame.new(down.Position + Vector3.new(0, 3, 0)), Vector3.new(2.4, 4.5, 2.4))
					if #clear == 0 then
						local h = buildHuman(CFrame.new(down.Position) * CFrame.Angles(0, math.random() * 6.28, 0))
						h.Parent = folder
						for _, part in h:GetDescendants() do
							if part:IsA("BasePart") then
								pcall(part.SetNetworkOwner, part, nil)
							end
						end
						task.spawn(brain, h)
						break
					end
				end
			end
		end
	end
	Core.spawnHumans = spawnHumans

	------------------------------------------------------------------ supplies and crafting
	local SUPPLY_TEXT = {
		Cloth = { "an old T-shirt", "a dish towel", "a pillowcase", "somebody's sock (clean-ish)" },
		Stick = { "a broom handle", "a paint stirrer", "a wooden ruler", "a curtain rod" },
		Tape = { "a roll of duct tape", "some packing tape" },
		Nails = { "a jar of rusty nails", "a box of nails", "some loose nails" },
	}
	function Core.giveSupply(player, kind)
		player:SetAttribute(kind, (player:GetAttribute(kind) or 0) + 1)
		local list = SUPPLY_TEXT[kind] or { kind }
		Core.notify(player, ("Found %s! (+1 %s)"):format(list[math.random(#list)], kind:lower()))
	end
	function Core.stockSupplies(free)
		for _, spot in free do
			if math.random() < 0.4 then
				local r = math.random()
				spot:SetAttribute("Supply", r < 0.42 and "Cloth" or r < 0.64 and "Stick" or r < 0.82 and "Tape" or "Nails")
			end
		end
	end
	local craftRemote = Core.makeRemote("MinionCraft")
	craftRemote.OnServerEvent:Connect(function(player, what)
		local function n(k)
			return player:GetAttribute(k) or 0
		end
		if what == "Bandage" and n("Cloth") >= 2 then
			player:SetAttribute("Cloth", n("Cloth") - 2)
			player:SetAttribute("Bandages", n("Bandages") + 1)
			Core.notify(player, "Made a bandage!")
		elseif what == "Splint" and n("Stick") >= 2 and n("Tape") >= 1 then
			player:SetAttribute("Stick", n("Stick") - 2)
			player:SetAttribute("Tape", n("Tape") - 1)
			player:SetAttribute("Splints", n("Splints") + 1)
			Core.notify(player, "Made a splint!")
		end
	end)

	------------------------------------------------------------------ shattered: lying there until patched up
	local function revive(character, by)
		character:SetAttribute("Shattered", nil)
		character:SetAttribute("BonesBroken", nil)
		character:SetAttribute("BrokenLegs", nil)
		character:SetAttribute("BrokenArms", nil)
		for _, limb in character:GetChildren() do
			if limb:IsA("BasePart") then
				limb:SetAttribute("BoneBroken", nil)
			end
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		local prompt = root and root:FindFirstChild("PatchUp")
		if prompt then
			prompt:Destroy()
		end
		Core.RagdollKit.Unragdoll(character)
		local h = character:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 then
			h.Health = math.max(h.Health, h.MaxHealth * 0.6)
		end
		local who = Players:GetPlayerFromCharacter(character)
		if who then
			Core.notify(who, who == by and "You splinted yourself back together. Walk it off." or ("%s patched you up! Walk it off."):format(by.DisplayName))
		end
	end

	local function shatter(character)
		local player = Players:GetPlayerFromCharacter(character)
		local root = character:FindFirstChild("HumanoidRootPart")
		if not player or not root or not Core.isAlive(character) then
			return
		end
		character:SetAttribute("Shattered", true)
		if not Core.RagdollKit.IsRagdolled(character) then
			Core.RagdollKit.Ragdoll(character, { FlingPower = 0, FlingUp = 0, SpinPower = 0, GetUpAfter = 0 })
		end
		for _, limb in character:GetChildren() do
			if limb:IsA("BasePart") and limb.Name ~= "HumanoidRootPart" then
				Core.RagdollKit.BreakBone(character, limb)
			end
		end
		Core.notify(player, "EVERY BONE IN YOUR BODY IS SHATTERED. You need 3 bandages + a splint to get up.")
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PatchUp"
		prompt.ActionText = "Patch up"
		prompt.ObjectText = "3 bandages + 1 splint"
		prompt.HoldDuration = 3
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Parent = root
		prompt.Triggered:Connect(function(by)
			if not character:GetAttribute("Shattered") then
				return
			end
			local b, s = by:GetAttribute("Bandages") or 0, by:GetAttribute("Splints") or 0
			if b >= 3 and s >= 1 then
				by:SetAttribute("Bandages", b - 3)
				by:SetAttribute("Splints", s - 1)
				revive(character, by)
			else
				Core.notify(by, ("You need 3 bandages and a splint (you have %d and %d). Craft them from cloth, sticks and tape."):format(b, s))
			end
		end)
		-- nobody coming? you don't get up from this one
		task.delay(90, function()
			if character.Parent and character:GetAttribute("Shattered") then
				local h = character:FindFirstChildOfClass("Humanoid")
				if h then
					h.Health = 0
				end
			end
		end)
	end
	Core.shatter = shatter

	------------------------------------------------------------------ THE GLOVE
	local BLACK = Color3.fromRGB(26, 26, 30)
	local function gpart(model, shape, size, cf)
		local p = Instance.new("Part")
		p.Shape = shape
		p.Size = size
		p.CFrame = cf
		p.Color = BLACK
		p.Material = Enum.Material.SmoothPlastic
		p.Reflectance = 0.06
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = model
		return p
	end
	local function buildGlove()
		local m = Instance.new("Model")
		m.Name = "TheGlove"
		local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder
		local palm = gpart(m, BALL, Vector3.one * 16, CFrame.new())
		m.PrimaryPart = palm
		-- fingers point forward (-Z), the palm faces down
		for _, x in { -4.8, 0, 4.8 } do
			gpart(m, CYL, Vector3.new(12, 5.2, 5.2), CFrame.new(x, -1.5, -10) * CFrame.Angles(0, math.rad(90), 0))
			gpart(m, BALL, Vector3.one * 5.2, CFrame.new(x, -1.5, -16))
		end
		gpart(m, CYL, Vector3.new(9, 5, 5), CFrame.new(-8.5, 0.5, -4) * CFrame.Angles(0, math.rad(130), 0))
		gpart(m, BALL, Vector3.one * 5, CFrame.new(-11.5, 0.5, -7.4))
		local cuff = gpart(m, CYL, Vector3.new(5, 15.5, 15.5), CFrame.new(0, 0, 8.5) * CFrame.Angles(0, math.rad(90), 0))
		cuff.Color = Color3.fromRGB(40, 40, 46)
		return m
	end

	local lastGlove = {}
	local function throwLine(character, root)
		-- pick the direction that smashes through the most walls (1 to 3 of them)
		local wanted = math.random(1, 3)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character, folder, Core.minions, workspace:FindFirstChild("Debris") }
		local bestDir, bestWalls, bestScore = nil, {}, -math.huge
		for i = 0, 15 do
			local a = i / 16 * math.pi * 2 + math.random() * 0.15
			local d = Vector3.new(math.cos(a), 0, math.sin(a))
			local walls, from, travelled = {}, root.Position + Vector3.new(0, 0.5, 0), 0
			local blocked = false
			while #walls < wanted and travelled < 240 do
				local r = workspace:Raycast(from, d * (240 - travelled), params)
				if not r then
					break
				end
				travelled += (r.Position - from).Magnitude + 1.2
				if Destruct.isWall(r.Instance) or Core.BreakKit.IsBreakable(r.Instance) then
					table.insert(walls, r.Position)
				else
					blocked = r.Instance.Anchored -- something that won't break: stop there
					if blocked then
						break
					end
				end
				from = r.Position + d * 1.2
			end
			local score = #walls * 100 - (blocked and #walls == 0 and 50 or 0) + math.random() * 10
			if score > bestScore then
				bestDir, bestWalls, bestScore = d, walls, score
			end
		end
		return bestDir, bestWalls
	end

	function Core.glove(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not Core.isAlive(character) or character:GetAttribute("Shattered") then
			return
		end
		if (lastGlove[player] or 0) > os.clock() - 6 then
			return
		end
		lastGlove[player] = os.clock()
		Core.notify(player, "You hurt a civilian. THE GLOVE IS COMING.")
		local dir, walls = throwLine(character, root)
		local glove = buildGlove()
		glove.Parent = workspace
		local shadow = Instance.new("Part")
		shadow.Name = "GloveShadow"
		shadow.Shape = Enum.PartType.Cylinder
		shadow.Color = Color3.new(0, 0, 0)
		shadow.Transparency = 0.45
		shadow.Material = Enum.Material.SmoothPlastic
		shadow.Anchored, shadow.CanCollide, shadow.CanQuery, shadow.CanTouch = true, false, false, false
		shadow.Parent = workspace
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character, glove, shadow, folder, Core.minions }
		local WARN, FALL = 1.2, 0.32
		local t0 = os.clock()
		while os.clock() - t0 < WARN + FALL do
			local t = os.clock() - t0
			root = character:FindFirstChild("HumanoidRootPart")
			if not root then
				break
			end
			local down = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), params)
			local floor = down and down.Position or root.Position - Vector3.new(0, 3, 0)
			local k = math.clamp(t / WARN, 0, 1)
			shadow.Size = Vector3.new(0.15, 4 + 20 * k, 4 + 20 * k)
			shadow.CFrame = CFrame.new(floor + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			local h = t < WARN and 90 - 20 * k or 70 * (1 - ((t - WARN) / FALL) ^ 2)
			local pos = root.Position - dir * (4 + h * 0.25) + Vector3.new(0, h + 7, 0)
			glove:PivotTo(CFrame.lookAt(pos, pos + dir) * CFrame.Angles(math.rad(-15) * (h / 70), 0, 0))
			task.wait()
		end
		shadow:Destroy()
		root = character:FindFirstChild("HumanoidRootPart")
		if not root or not Core.isAlive(character) then
			glove:Destroy()
			return
		end
		-- SMACK
		Core.fx:FireAllClients("Drama", root.Position, 140)
		Core.fx:FireAllClients("Boom", root.Position + Vector3.new(0, 2, 0), 9)
		Core.fx:FireAllClients("KickHit", character, root.Position, 160)
		Core.popup(root, "SMACK!!", Color3.fromRGB(255, 80, 80))
		local SPEED = 140
		local far = #walls > 0 and (walls[#walls] - root.Position).Magnitude + 22 or 60
		-- each wall bursts open just as the body reaches it
		for _, w in walls do
			task.delay(math.max(0, (w - root.Position).Magnitude / SPEED - 0.06), function()
				Destruct.damage(w, 4.2, 2500, dir, "impact")
				Core.fx:FireAllClients("Drama", w, 90)
			end)
		end
		Core.RagdollKit.Ragdoll(character, { FlingPower = 0, FlingUp = 0, SpinPower = 14, GetUpAfter = 0 }, dir)
		local att = Instance.new("Attachment")
		att.Name = "GloveThrow"
		att.Parent = root
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.VectorVelocity = dir * SPEED + Vector3.new(0, 3, 0)
		lv.MaxForce = math.huge
		lv.Parent = root
		-- the glove follows through and leaves
		task.spawn(function()
			local s = glove:GetPivot()
			for i = 1, 30 do
				glove:PivotTo(s * CFrame.new(0, i * 1.2, -i * 2.5) * CFrame.Angles(math.rad(i * 2), 0, 0))
				task.wait()
			end
			glove:Destroy()
		end)
		-- smash whatever else is in the way on the flight
		local flight = math.clamp(far / SPEED, 0.35, 1.8)
		local f0, lastPos, stuckFor = os.clock(), root.Position, 0
		while os.clock() - f0 < flight and root.Parent do
			local dt = task.wait()
			for _, part in workspace:GetPartBoundsInRadius(root.Position + dir * 2.5, 3.5) do
				if not part:IsDescendantOf(character) then
					if Destruct.isWall(part) then
						Destruct.damage(root.Position + dir * 2.5, 3.5, 1500, dir, "impact")
					elseif Core.BreakKit.IsBreakable(part) then
						Core.BreakKit.Break(part, part.Position, dir * SPEED, true)
					elseif not part.Anchored then
						pcall(part.ApplyImpulse, part, dir * part.AssemblyMass * 60)
					end
				end
			end
			stuckFor = (root.Position - lastPos).Magnitude < SPEED * dt * 0.15 and stuckFor + dt or 0
			lastPos = root.Position
			if stuckFor > 0.25 then
				break
			end
		end
		lv:Destroy()
		att:Destroy()
		task.wait(0.7)
		shatter(character)
	end

	function Core.hurtHuman(player, human, part, dir, power)
		local h = human:FindFirstChildOfClass("Humanoid")
		if not h or not part then
			return
		end
		dir = (typeof(dir) == "Vector3" and dir.Magnitude > 0.01) and dir.Unit or Vector3.zAxis
		h.Health = math.max(1, h.Health - math.clamp(power or 20, 5, 40)) -- they get hurt, never killed
		Core.RagdollKit.Ragdoll(human, { FlingPower = math.clamp((power or 20) * 0.7, 12, 55), FlingUp = 0.2, SpinPower = 4, GetUpAfter = 2.5 }, dir)
		Core.popup(human:FindFirstChild("Head") or part, OUCH[math.random(#OUCH)], Color3.fromRGB(255, 130, 130))
		if player then
			task.spawn(Core.glove, player)
		end
	end

	------------------------------------------------------------------ rounds: fresh people every map
	local prepare, restock = Core.prepareMap, Core.restock
	function Core.prepareMap(...)
		local ok = prepare(...)
		folder:ClearAllChildren()
		if ok then
			task.defer(spawnHumans, 4)
		end
		return ok
	end
	function Core.restock(...)
		restock(...)
		local missing = 4 - #folder:GetChildren()
		if missing > 0 then
			task.defer(spawnHumans, missing)
		end
	end
	Players.PlayerRemoving:Connect(function(p)
		lastGlove[p] = nil
	end)
end)()
