-- ================================================================== Stage 6 (Dec 12 upgrade round)
-- Ejector seats. About a third of the seats in the store have a car airbag hidden in them. There's
-- no button: the airbag goes off when somebody SEARCHES the seat while you're on it, right as the
-- cushion comes up, with a random power from 1 (a polite boop) to 10 (through the ceiling). The only
-- way to set it off yourself is mashing JUMP insanely fast (about 9 presses a second).
-- Searching ANY furniture somebody is sitting or lying on throws them the way it moves: a lifted
-- cushion pops you up and forward, a mattress tipped up on its side rolls you off sideways, away
-- from whoever tipped it. Plain furniture tosses you (2-5); airbag seats go 1-10.
-- (Inlined into MinionGame by patch_stage6.py.)
;(function()
	local Players = game:GetService("Players")
	local TweenService = game:GetService("TweenService")
	local ejectRemote = Core.makeRemote("MinionEject")
	local fx = Core.fx

	local LINES = {
		[1] = "boop.", [2] = "pfft!", [3] = "POP!", [4] = "WHOOMP!", [5] = "KA-WHUMP!",
		[6] = "BWAMM!", [7] = "KABOOM!", [8] = "SEND IT!!", [9] = "ORBITAL!!", [10] = "SEE YOU IN SPACE!!!",
	}

	local function airbag(at, power)
		local bag = Instance.new("Part")
		bag.Name = "Airbag"
		bag.Shape = Enum.PartType.Ball
		bag.Color = Color3.fromRGB(248, 248, 252)
		bag.Material = Enum.Material.Fabric
		bag.Anchored, bag.CanCollide, bag.CanQuery, bag.CanTouch = true, false, false, false
		bag.Size = Vector3.one * 0.4
		bag.CFrame = CFrame.new(at)
		bag.Parent = workspace
		local big = 2.2 + power * 0.45
		TweenService:Create(bag, TweenInfo.new(0.09, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.one * big, CFrame = CFrame.new(at + Vector3.new(0, big * 0.3, 0)) }):Play()
		task.delay(0.6, function()
			local t = TweenService:Create(bag, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(big * 0.9, 0.2, big * 0.9), Transparency = 0.3, CFrame = CFrame.new(at) })
			t.Completed:Connect(function()
				bag:Destroy()
			end)
			t:Play()
		end)
	end

	-- throw a body: vel is the launch velocity. o.seat (cut its weld), o.airbag (where it pops),
	-- o.ignore (the furniture it came off, so it doesn't smash its own couch), o.line (popup text)
	local function launch(ch, vel, power, o)
		local h = ch:FindFirstChildOfClass("Humanoid")
		local root = ch:FindFirstChild("HumanoidRootPart")
		if not h or not root or h.Health <= 0 then
			return
		end
		local seat = o.seat or h.SeatPart
		local w = seat and seat:FindFirstChild("SeatWeld")
		if w then
			w:Destroy()
		end
		h.Sit = false
		if root.Anchored and not Players:GetPlayerFromCharacter(ch) then
			root.Anchored = false -- a stunned minion still goes flying
		end
		if o.airbag then
			airbag(o.airbag, power)
			fx:FireAllClients("Boom", o.airbag, 2 + power * 0.6)
		end
		local hot = Color3.fromHSV(math.clamp(0.33 - power * 0.033, 0, 0.33), 0.85, 1)
		Core.popup(root, o.line or ("%s  POWER %d/10"):format(LINES[power], power), hot)
		local flat = Vector3.new(vel.X, 0, vel.Z)
		local dir = flat.Magnitude > 0.1 and flat.Unit or root.CFrame.LookVector
		-- go floppy a beat later, once you're clear of the seat: a ragdoll smashes whatever it flies
		-- through, and the couch you were sitting on shouldn't be the first thing it hits
		task.delay(0.25, function()
			if ch.Parent and not Core.RagdollKit.IsRagdolled(ch) then
				Core.RagdollKit.Ragdoll(ch, { FlingPower = 0, FlingUp = 0, SpinPower = 3 + power, GetUpAfter = 1.6 + power * 0.25 }, dir)
			end
		end)
		h:ChangeState(Enum.HumanoidStateType.Freefall)
		local att = Instance.new("Attachment")
		att.Name = "Eject"
		att.Parent = root
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.VectorVelocity = vel
		lv.MaxForce = math.huge
		lv.Parent = root
		local furniture = o.ignore
		local t0 = os.clock()
		task.delay(0.22, function()
			lv:Destroy()
			att:Destroy()
		end)
		if power >= 7 then
			-- strong ejections punch through whatever is in the way (ceiling tiles, shelves, lights,
			-- walls when it's sideways). Runs until you stop moving fast: the body is simulated on
			-- your own machine, so it gets there a little after the server pushes it.
			task.spawn(function()
				local hit = {}
				local rising = false
				local repushed = false
				local along = vel.Unit
				while os.clock() - t0 < 1.2 and root.Parent do
					local speed = root.AssemblyLinearVelocity:Dot(along)
					if speed > 20 then
						rising = true
					elseif rising and speed < 5 then
						break -- topped out
					end
					local at = root.Position + along * 3
					for _, part in workspace:GetPartBoundsInRadius(at, 3.4) do
						if not hit[part] and not part:IsDescendantOf(ch) and not (furniture and part:IsDescendantOf(furniture)) then
							hit[part] = true
							if Destruct.isWall(part) then
								Destruct.damage(at, 3, 400 * power, along, "impact")
							elseif Core.BreakKit.IsBreakable(part) then
								Core.BreakKit.Break(part, at, vel, true)
							end
							if not repushed then
								-- your body already bonked it on your screen: shove it on through the hole
								repushed = true
								local a2 = Instance.new("Attachment")
								a2.Parent = root
								local l2 = Instance.new("LinearVelocity")
								l2.Attachment0 = a2
								l2.RelativeTo = Enum.ActuatorRelativeTo.World
								l2.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
								l2.VectorVelocity = vel * 0.8
								l2.MaxForce = math.huge
								l2.Parent = root
								task.delay(0.2, function()
									l2:Destroy()
									a2:Destroy()
								end)
							end
						end
					end
					task.wait()
				end
			end)
		end
	end

	-- the airbag in a seat goes off under whoever is sitting on it
	local function eject(seat, by, why)
		local h = seat.Occupant
		local ch = h and h.Parent
		if not ch or (seat:GetAttribute("EjectReady") or 0) > os.clock() then
			return
		end
		seat:SetAttribute("EjectReady", os.clock() + 4)
		local power = seat:GetAttribute("TestPower") or math.random(1, 10)
		local who = Players:GetPlayerFromCharacter(ch)
		if who and by and by ~= who then
			Core.notify(who, ("%s searched your seat. It had an AIRBAG in it."):format(by.DisplayName))
		elseif who and why == "Mash" then
			Core.notify(who, "You mashed the airbag awake. Legend.")
		end
		-- up, plus a shove off the front of the seat (the way the lifted cushion throws you)
		local vel = Vector3.new(0, 22 + power * 11, 0) + seat.CFrame.LookVector * (8 + power * 3)
		launch(ch, vel, power, { seat = seat, airbag = seat.Position, ignore = seat.Parent and seat.Parent.Parent })
	end

	local function fitEjector(seat)
		if seat:GetAttribute("Ejector") ~= nil then
			return
		end
		local yes = math.random() < 0.35
		seat:SetAttribute("Ejector", yes)
		if not yes then
			return
		end
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local victim = seat.Occupant and Players:GetPlayerFromCharacter(seat.Occupant.Parent)
			if victim then
				Core.notify(victim, "This cushion feels... lumpy. Like an airbag. (Don't let anyone search it.)")
			end
		end)
	end

	-- mashing JUMP on an airbag seat: 13 presses inside 1.5 seconds sets it off
	local mashes = {}
	ejectRemote.OnServerEvent:Connect(function(player, what)
		if what ~= "Mash" then
			return
		end
		local ch = player.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		if not (seat and seat.Name == "SitSpot" and seat:GetAttribute("Ejector")) then
			mashes[player] = nil
			return
		end
		local list = mashes[player] or {}
		mashes[player] = list
		local now = os.clock()
		table.insert(list, now)
		while list[1] and now - list[1] > 1.5 do
			table.remove(list, 1)
		end
		if #list >= 13 then
			mashes[player] = nil
			eject(seat, player, "Mash")
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		mashes[p] = nil
	end)

	-- searching furniture with somebody on it: they get thrown the way it moves, right as it moves
	local function liftSide(spot, by)
		local root = by and by.Character and by.Character:FindFirstChild("HumanoidRootPart")
		local rel = root and spot.CFrame:PointToObjectSpace(root.Position) or Vector3.new(1, 0, 1)
		local v = spot.Size.Z >= spot.Size.X and rel.X or rel.Z
		return v >= 0 and 1 or -1
	end
	function Core.searchLaunch(spot, by)
		local name = spot.Name
		local side = liftSide(spot, by)
		spot:SetAttribute("LiftSide", side) -- the mattress tips up on the searcher's side, for everyone
		local victims = {}
		local seat = spot:FindFirstChild("SitSpot")
		if seat and seat.Occupant then
			victims[seat.Occupant.Parent] = true
		end
		local box = spot.CFrame * CFrame.new(0, spot.Size.Y / 2 + 2.4, 0)
		for _, p in workspace:GetPartBoundsInBox(box, Vector3.new(spot.Size.X + 0.8, 5, spot.Size.Z + 0.8)) do
			local m = p:FindFirstAncestorOfClass("Model")
			local h = m and m:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 and m ~= (by and by.Character) and not m:GetAttribute("Shattered") then
				victims[m] = true
			end
		end
		if by and by.Character then
			victims[by.Character] = nil -- reaching under your own cushion
		end
		if not next(victims) then
			return
		end
		local cf = spot.CFrame
		local furniture = spot.Parent
		-- wait for the lift to actually start on everyone's screen (the search fires right after this)
		task.delay(0.14, function()
			for ch in victims do
				local s2 = seat and seat.Occupant and seat.Occupant.Parent == ch and seat
				if s2 and s2:GetAttribute("Ejector") then
					eject(s2, by)
					continue
				end
				local power = spot:GetAttribute("TestPower") or math.random(2, 5)
				local vel
				if name:find("Mattress") then
					-- tipped up on the near long side: you roll off the far side
					local axis = spot.Size.Z >= spot.Size.X and cf.XVector or cf.ZVector
					local away = -side * axis
					vel = Vector3.new(0, 14 + power * 6, 0) + Vector3.new(away.X, 0, away.Z).Unit * (16 + power * 6)
				elseif name:find("Rug") then
					local away = -cf.ZVector -- the rug's corner comes up at the back and flips you forward
					vel = Vector3.new(0, 16 + power * 5, 0) + Vector3.new(away.X, 0, away.Z).Unit * (10 + power * 4)
				elseif name:find("Cushion") then
					vel = Vector3.new(0, 22 + power * 9, 0) + cf.ZVector * (6 + power * 2)
				else
					vel = Vector3.new(0, 18 + power * 7, 0) + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 8
				end
				local who = Players:GetPlayerFromCharacter(ch)
				if who and by then
					Core.notify(who, ("%s searched the %s you were on."):format(by.DisplayName, name:lower()))
				end
				launch(ch, vel, power, { seat = s2 or nil, ignore = furniture, line = ({ "HEY!! I WAS ON THAT", "WHOA-OA-OA!", "RUDE!!", "WHEEEE" })[math.random(4)] })
			end
		end)
	end
	Core.eject = eject

	-- the SIT button: nearest free seat within reach, or stand back up
	local sitRemote = Core.makeRemote("MinionSit")
	sitRemote.OnServerEvent:Connect(function(player, what)
		local ch = player.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if not root or h.Health <= 0 then
			return
		end
		if what == "Stand" then
			local seat = h.SeatPart
			local w = seat and seat:FindFirstChild("SeatWeld")
			if w then
				w:Destroy()
			end
			h.Sit = false
			return
		end
		if h.SeatPart or ch:GetAttribute("Ragdolled") or ch:GetAttribute("Shattered") then
			return
		end
		local best, bestD = nil, 7.5
		for _, p in workspace:GetPartBoundsInRadius(root.Position, 7.5) do
			local s = p:FindFirstChild("SitSpot")
			local pr = s and s:FindFirstChild("SitPrompt")
			if pr and pr.Enabled and not s.Occupant then
				local d = (s.Position - root.Position).Magnitude
				if d < bestD then
					best, bestD = s, d
				end
			end
		end
		if best then
			best.Disabled = false
			best:Sit(h)
		end
	end)

	local stock = Core.stockSupplies
	function Core.stockSupplies(free)
		if stock then
			stock(free)
		end
		local store = workspace:FindFirstChild("Store")
		for _, d in store and store:GetDescendants() or {} do
			if d.Name == "SitSpot" and d:IsA("Seat") then
				fitEjector(d)
			end
		end
	end
end)()
