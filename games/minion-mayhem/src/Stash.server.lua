-- ================================================================== Stage 5 (Dec 12 upgrade round)
-- Sit on couches, chairs and stools. Stash what you're holding under your cushion. Anyone can
-- walk up and LIFT the cushion, which dumps you on the floor and turns up whatever's under there.
-- Bats are hidden inside cushions, pillows and mattresses. Nails + tape turn a bat into a nail bat.
-- (Inlined into MinionGame by patch_stage5.py.)
;(function()
	local Players = game:GetService("Players")
	local ServerStorage = game:GetService("ServerStorage")
	local HttpService = game:GetService("HttpService")

	local searchRemote = Core.makeRemote("MinionSearch")
	local stashRemote = Core.makeRemote("MinionStash")
	local vault = ServerStorage:FindFirstChild("CushionStash") or Instance.new("Folder")
	vault.Name = "CushionStash"
	vault.Parent = ServerStorage

	------------------------------------------------------------------ sitting
	local seatOf = setmetatable({}, { __mode = "k" }) -- cushion -> Seat
	local function isSeatPart(p)
		if p.Name == "Seat" and p.Parent and p.Parent:FindFirstChild("Seat Cushion") then
			return false -- the cushion on top gets the seat instead
		end
		return p.Name:find("Seat Cushion") ~= nil or p.Name == "Seat" or p.Name == "SeatMain"
	end

	local function addSeat(part)
		if seatOf[part] or part:FindFirstChild("SitSpot") then
			return
		end
		local s = Instance.new("Seat")
		s.Name = "SitSpot"
		s.Size = Vector3.new(math.max(1, part.Size.X * 0.7), 0.2, math.max(1, part.Size.Z * 0.7))
		s.Transparency = 1
		s.CanCollide = false
		s.CanQuery = false
		s.CanTouch = true
		s.Massless = true
		s.Disabled = true -- no sitting by bumping into it, only on purpose
		s.Anchored = part.Anchored
		-- furniture faces +Z (drawers slide out that way), a Seat faces -Z, so turn it round
		s.CFrame = part.CFrame * CFrame.new(0, part.Size.Y / 2 + 0.1, 0) * CFrame.Angles(0, math.pi, 0)
		if not part.Anchored then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = part, s
			w.Parent = s
		end
		s.Parent = part
		seatOf[part] = s

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "SitPrompt"
		prompt.ActionText = "Sit"
		prompt.ObjectText = part.Parent and part.Parent.Name or "Seat"
		prompt.KeyboardKeyCode = Enum.KeyCode.T
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, 70) -- sits under the Search prompt, never on top of it
		prompt.Parent = s
		prompt.Triggered:Connect(function(player)
			local ch = player.Character
			local h = ch and ch:FindFirstChildOfClass("Humanoid")
			if not h or h.Health <= 0 or s.Occupant or h.SeatPart or ch:GetAttribute("Ragdolled") or ch:GetAttribute("Shattered") then
				return
			end
			s.Disabled = false
			s:Sit(h)
		end)
		s:GetPropertyChangedSignal("Occupant"):Connect(function()
			local occupied = s.Occupant ~= nil
			prompt.Enabled = not occupied
			if not occupied then
				s.Disabled = true
			end
			local sp = part:FindFirstChild("SearchPrompt")
			if sp then
				sp.ActionText = occupied and "Lift cushion" or "Search"
				if occupied then
					sp.Enabled = true -- you can always lift someone's cushion
				end
			end
		end)
	end

	-- grabbed, ragdolled or shattered while sitting: you come off the seat first, so you don't
	-- drag the whole couch along with you and snap it to bits
	local function unseat(ch)
		local h = ch:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		if seat then
			local w = seat:FindFirstChild("SeatWeld")
			if w then
				w:Destroy()
			end
			h.Sit = false
		end
	end
	local function hookCharacter(ch)
		for _, k in { "Grabbed", "Ragdolled", "Shattered" } do
			ch:GetAttributeChangedSignal(k):Connect(function()
				if ch:GetAttribute(k) then
					unseat(ch)
				end
			end)
		end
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

	------------------------------------------------------------------ stashing under your own cushion
	stashRemote.OnServerEvent:Connect(function(player)
		local ch = player.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		if not seat or seat.Name ~= "SitSpot" then
			return
		end
		local cushion = seat.Parent
		local tool = ch:FindFirstChildOfClass("Tool")
		if not tool or not cushion:FindFirstChild("SearchPrompt") then
			return
		end
		if cushion:GetAttribute("Stash") then
			Core.notify(player, "There's already something stuffed under this cushion.")
			return
		end
		local id = HttpService:GenerateGUID(false)
		tool:SetAttribute("StashId", id)
		tool.Parent = vault
		cushion:SetAttribute("Stash", id)
		cushion:SetAttribute("StashKind", tool:GetAttribute("MinionGun") and "Gun" or (tool:GetAttribute("Melee") and "Bat") or "Mag")
		cushion.SearchPrompt.Enabled = true
		Core.notify(player, ("Stuffed your %s under the cushion. Act natural."):format(tool.Name))
	end)

	------------------------------------------------------------------ searching: lifting cushions, stashes, hidden bats
	local function dumpSitter(seat, by)
		local h = seat.Occupant
		local victim = h and h.Parent
		if not victim then
			return
		end
		local who = Players:GetPlayerFromCharacter(victim)
		if who == by then
			return -- reaching under your own cushion
		end
		-- cut the seat weld first, or the fling drags the whole couch over with them
		local w = seat:FindFirstChild("SeatWeld")
		if w then
			w:Destroy()
		end
		h.Sit = false
		task.wait(0.05)
		task.defer(function()
			local away = victim:GetPivot().Position - (by.Character and by.Character:GetPivot().Position or seat.Position)
			away = Vector3.new(away.X, 0, away.Z)
			away = away.Magnitude > 0.1 and away.Unit or seat.CFrame.LookVector
			Core.RagdollKit.Ragdoll(victim, { FlingPower = 22, FlingUp = 0.6, SpinPower = 6, GetUpAfter = 1.6 }, away)
		end)
		Core.popup(victim:FindFirstChild("Head") or seat, "HEY! I WAS SITTING THERE", Color3.fromRGB(255, 220, 120))
		if who then
			Core.notify(who, ("%s yanked the cushion out from under you!"):format(by.DisplayName))
		end
	end

	function Core.searchExtra(player, spot)
		if Core.searchLaunch then
			Core.searchLaunch(spot, player) -- stage 6: thrown the way the furniture moves
		else
			local seat = seatOf[spot]
			if seat and seat.Occupant then
				dumpSitter(seat, player)
			end
		end
		local id = spot:GetAttribute("Stash")
		if id then
			for _, t in vault:GetChildren() do
				if t:GetAttribute("StashId") == id then
					t:SetAttribute("StashId", nil)
					t.Parent = player:FindFirstChildOfClass("Backpack") or player
					local owner = spot:GetAttribute("StashOwner")
					Core.notify(player, (owner and owner ~= player.UserId) and ("Somebody stashed a %s under here. Yoink!"):format(t.Name) or ("Got your %s back."):format(t.Name))
					break
				end
			end
			searchRemote:FireAllClients(spot, spot:GetAttribute("StashKind") or "Gun")
			spot:SetAttribute("Stash", nil)
			spot:SetAttribute("StashKind", nil)
			spot:SetAttribute("StashOwner", nil)
			return true
		end
		if spot:GetAttribute("HasBat") then
			spot:SetAttribute("HasBat", nil)
			Core.makeBat().Parent = player:FindFirstChildOfClass("Backpack") or player
			Core.notify(player, ("A BAT. IN THE %s. Who does that?"):format(spot.Name:upper()))
			searchRemote:FireAllClients(spot, "Bat")
			return true
		end
		return false
	end

	------------------------------------------------------------------ each round: seats, and bats stuffed in soft things
	local stockSupplies = Core.stockSupplies
	function Core.stockSupplies(free)
		local soft = {}
		for _, spot in free do
			if spot.Name:find("Cushion") or spot.Name:find("Mattress") or spot.Name:find("Pillow") then
				table.insert(soft, spot)
			end
		end
		for _ = 1, math.min(3, #soft) do
			local spot = table.remove(soft, math.random(#soft))
			spot:SetAttribute("HasBat", true)
			table.remove(free, table.find(free, spot))
		end
		if stockSupplies then
			stockSupplies(free)
		end
		local store = workspace:FindFirstChild("Store")
		if store then
			for _, d in store:GetDescendants() do
				if d:IsA("BasePart") and isSeatPart(d) then
					addSeat(d)
				end
			end
		end
	end

	------------------------------------------------------------------ crafting: nail bat
	local craftRemote = Core.makeRemote("MinionCraft")
	craftRemote.OnServerEvent:Connect(function(player, what)
		if what ~= "NailBat" then
			return
		end
		local nails, tape = player:GetAttribute("Nails") or 0, player:GetAttribute("Tape") or 0
		local bat
		for _, holder in { player.Character, player:FindFirstChildOfClass("Backpack") } do
			for _, t in holder and holder:GetChildren() or {} do
				if t:IsA("Tool") and t:GetAttribute("Melee") == "Bat" and not t:GetAttribute("Nailed") then
					bat = bat or t
				end
			end
		end
		if not bat then
			Core.notify(player, "You need a bat to hammer nails into.")
			return
		elseif nails < 1 or tape < 1 then
			Core.notify(player, "A nail bat needs nails and tape.")
			return
		end
		player:SetAttribute("Nails", nails - 1)
		player:SetAttribute("Tape", tape - 1)
		bat:SetAttribute("Nailed", true)
		bat.Name = "Nail Bat"
		local barrel = bat:FindFirstChild("Barrel")
		if barrel then
			for i = 1, 10 do
				local n = Instance.new("Part")
				n.Name = "Nail"
				n.Size = Vector3.new(0.06, 0.06, 0.5)
				n.Color = Color3.fromRGB(170, 170, 178)
				n.Material = Enum.Material.Metal
				n.CanCollide, n.CanQuery, n.CanTouch, n.Massless = false, false, false, true
				local a = i * 2.4
				local y = barrel.Size.Y * (0.05 + 0.4 * ((i * 0.37) % 1))
				n.CFrame = barrel.CFrame * CFrame.new(0, y, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -barrel.Size.X / 2)
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = barrel, n
				w.Parent = n
				n.Parent = bat
			end
			local band = Instance.new("Part")
			band.Name = "TapeBand"
			band.Shape = Enum.PartType.Cylinder
			band.Size = Vector3.new(0.3, barrel.Size.X + 0.04, barrel.Size.Z + 0.04)
			band.Color = Color3.fromRGB(150, 150, 160)
			band.Material = Enum.Material.Fabric
			band.CanCollide, band.CanQuery, band.CanTouch, band.Massless = false, false, false, true
			band.CFrame = barrel.CFrame * CFrame.new(0, -barrel.Size.Y * 0.3, 0) * CFrame.Angles(0, 0, math.pi / 2)
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = barrel, band
			w.Parent = band
			band.Parent = bat
		end
		Core.notify(player, "NAIL BAT! Hits harder and it's very pointy.")
	end)
end)()
