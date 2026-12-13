--[[ LobbyServer: the lab tower pre-lobby (up to 100 players).
     Stand in a colour area to make it your home. 15 seats each: get shoved or knocked
     down and you lose your seat. When the timer ends, the seated group teleports out. ]]
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local Tower = require(script.Parent:WaitForChild("LobbyTower"))
local rgb = Color3.fromRGB
-- in the playtest place the tower is the lobby of the real match (MinionGame runs the match)
local IN_MATCH_PLACE = game:GetService("ServerScriptService"):FindFirstChild("MinionGame") ~= nil
local gameState = IN_MATCH_PLACE and ReplicatedStorage:WaitForChild("GameState")
local launchedAt = -100
local function active() -- tower rules only while everyone is in the lobby
	return not gameState or (gameState:GetAttribute("Phase") == "Lobby" and os.clock() - launchedAt > 12)
end

local GRAVITY, JUMP, SPEED = 196.2, 7.6, 22 -- real gravity, quick on your feet
local HURT_DROP = Tower.GAP * 2 - 8 -- a fall from the Chaos 3 floor
local DEATH_DROP = Tower.GAP * 3 - 8 -- a fall from the Chaos 4 floor
local COUNTDOWN, MODE_COUNTDOWN = 15, 8
local PUNCH = { Range = 7, Gap = 0.4, Power = 42, Up = 12, Damage = 6 }
local SHOVE = { Range = 9, Gap = 1.5, Power = 105, Up = 40, Damage = 3 }

local function remote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end
local msg, fx, action = remote("TowerMsg"), remote("TowerFx"), remote("TowerAction")

if IN_MATCH_PLACE then
	-- the lobby and the match both use real gravity now
	local dials = ReplicatedStorage:WaitForChild("MinionDials")
	local matchGravity = 196.2
	local function phaseChanged()
		if active() then
			dials:SetAttribute("Gravity", GRAVITY)
		elseif dials:GetAttribute("Gravity") == GRAVITY then
			dials:SetAttribute("Gravity", matchGravity)
		end
	end
	gameState:GetAttributeChangedSignal("Phase"):Connect(phaseChanged)
	phaseChanged()
else
workspace.Gravity = GRAVITY
Players.RespawnTime = 4
Lighting.ClockTime, Lighting.Brightness = 15, 1.4
Lighting.Ambient, Lighting.OutdoorAmbient = rgb(135, 118, 145), rgb(145, 128, 158)
Lighting.EnvironmentDiffuseScale, Lighting.ExposureCompensation = 0.5, 0
local at = Instance.new("Atmosphere")
at.Density, at.Color, at.Decay, at.Haze = 0.25, rgb(255, 210, 230), rgb(190, 160, 240), 0.8
at.Parent = Lighting
local bloom = Instance.new("BloomEffect")
bloom.Intensity, bloom.Size, bloom.Threshold = 0.25, 20, 1.7
bloom.Parent = Lighting
end

local root = workspace:FindFirstChild("Lobby")
if not (root and root:GetAttribute("Tower")) then
	root = Tower.Build() -- the tower is normally saved in the place, so you can edit it in Studio
end
local zones = {}
for _, pad in root:GetDescendants() do
	if pad:IsA("BasePart") and pad:GetAttribute("Home") then
		local bill = pad:FindFirstChildOfClass("BillboardGui")
		table.insert(zones, { name = pad:GetAttribute("Home"), level = pad:GetAttribute("Level") or 1, mode = pad:GetAttribute("Mode"), pass = pad:GetAttribute("Pass"), pad = pad, label = bill and bill:FindFirstChildOfClass("TextLabel"), seats = {} })
	end
end
local Props = require(script.Parent:WaitForChild("LobbyProps"))
if not IN_MATCH_PLACE then
	local dials = RagdollKit.SetupServer()
	dials:SetAttribute("Heaviness", 1.3)
	dials:SetAttribute("Floppiness", 0.75)
	dials:SetAttribute("Bounciness", 0.15)
	dials:SetAttribute("GetUpAfter", 2.6)
end

local function humanoidOf(model)
	local h = model and model:FindFirstChildOfClass("Humanoid")
	local r = model and model:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then
		return h, r
	end
	return nil
end

------------------------------------------------------------------ hits
local function launch(model, velocity)
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		fx:FireClient(player, "Knock", velocity)
	else
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.AssemblyLinearVelocity = velocity
			end
		end
	end
end
local function knockDown(model, velocity, seconds)
	RagdollKit.Ragdoll(model, { FlingPower = 0, FlingUp = 0, SpinPower = 0, GetUpAfter = seconds }, velocity)
	launch(model, velocity)
end

local dummies = Instance.new("Folder")
dummies.Name = "Dummies"
dummies.Parent = workspace
local last, combo = {}, {}
action.OnServerEvent:Connect(function(player, kind)
	local move = kind == "Punch" and PUNCH or kind == "Shove" and SHOVE
	local character = player.Character
	local h, r = humanoidOf(character)
	if not move or not h or not active() or RagdollKit.IsRagdolled(character) then
		return
	end
	local mine = last[player] or {}
	last[player] = mine
	local now = os.clock()
	if now - (mine[kind] or 0) < move.Gap * 0.9 then
		return
	end
	mine[kind] = now
	fx:FireAllClients("Swing", character, kind)
	local look = r.CFrame.LookVector
	local targets = dummies:GetChildren()
	for _, p in Players:GetPlayers() do
		if p ~= player and p.Character then
			table.insert(targets, p.Character)
		end
	end
	local best, bestD
	for _, model in targets do
		local th, tr = humanoidOf(model)
		if th and not model:FindFirstChildOfClass("ForceField") and not Props.isSafe(model) then
			local d = tr.Position - r.Position
			local flat = Vector3.new(d.X, 0, d.Z)
			if d.Magnitude < (bestD or move.Range) and math.abs(d.Y) < 7 and (flat.Magnitude < 1.5 or flat.Unit:Dot(look) > 0.35) then
				best, bestD = model, d.Magnitude
			end
		end
	end
	if not best then
		Props.hit(player, r, look) -- maybe you punched the fold-out ladder
		return
	end
	local th, tr = humanoidOf(best)
	local power, up, down = move.Power, move.Up, kind == "Shove"
	if kind == "Shove" and player:GetAttribute("BoostMegaShove") then
		power, up = power * 1.5, up * 1.25 -- Lucky Block lobby boost (lobby only)
	end
	if kind == "Punch" then
		local c = combo[player]
		c = (c and now - c.t < 1.4) and { n = c.n + 1, t = now } or { n = 1, t = now }
		combo[player] = c
		if c.n >= 3 then -- third punch is an uppercut
			power, up, down = 70, 62, true
			combo[player] = nil
		end
	end
	if th.FloorMaterial == Enum.Material.Air then -- knocked out of the air
		power, down = power * 1.35, true
	end
	th.Health = math.max(1, th.Health - move.Damage) -- fists never kill, the fall does
	local dir = Vector3.new(look.X, 0, look.Z).Unit
	local velocity = dir * power + Vector3.yAxis * up
	knockDown(best, velocity, down and 2.6 or 0.9) -- light punches stagger you, heavy ones floor you
	fx:FireAllClients("Hit", tr.Position, power, character, best)
end)

Props.Init({ root = root, zones = zones, msg = msg, active = active, knockDown = knockDown })

------------------------------------------------------------------ falls and bones
local BONES = { "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "UpperTorso", "Head", "LeftFoot", "RightFoot" }
RagdollKit.BoneBroken.Event:Connect(function(_, limb)
	fx:FireAllClients("Crack", limb.Position)
end)
local function heal(character)
	for _, p in character:GetChildren() do
		if p:IsA("BasePart") then
			p:SetAttribute("BoneBroken", nil)
		end
	end
	character:SetAttribute("BonesBroken", 0)
end
local function splat(player, character, drop)
	local h, r = humanoidOf(character)
	if not h then
		return
	end
	RagdollKit.Ragdoll(character, { FlingPower = 0, FlingUp = 0, SpinPower = 0, GetUpAfter = 4 })
	local pool = table.clone(BONES)
	for _ = 1, math.min(#pool, 3 + math.floor((drop - HURT_DROP) / 8)) do
		local limb = character:FindFirstChild(table.remove(pool, math.random(#pool)))
		if limb then
			RagdollKit.BreakBone(character, limb)
		end
	end
	-- 55 damage from the Chaos 3 floor, deadly from the Chaos 4 floor
	local damage = drop >= DEATH_DROP and h.MaxHealth or 55 + 40 * (drop - HURT_DROP) / (DEATH_DROP - HURT_DROP)
	local dead = damage >= h.Health
	local bones = character:GetAttribute("BonesBroken") or 0
	local pain = math.floor(drop * 10 + bones * 250)
	local stat = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Best Pain")
	if stat then
		stat.Value = math.max(stat.Value, pain)
	end
	player:SetAttribute("LastFall", math.floor(drop))
	fx:FireAllClients("Splat", r.Position, drop, character, bones, pain, dead)
	h.Health = dead and 0 or h.Health - damage
	if not dead then
		task.delay(12, function()
			if character.Parent and not RagdollKit.IsRagdolled(character) then
				heal(character)
			end
		end)
	end
end

local air = {} -- [character] = { peak, lastY }
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { root }
params.RespectCanCollide = true
local function trackFall(player, dt)
	local character = player.Character
	local h, r = humanoidOf(character)
	if not h then
		return
	end
	local y = r.Position.Y
	local a = air[character]
	if not a then
		a = { peak = y, lastY = y }
		air[character] = a
	end
	local vy = (y - a.lastY) / dt
	a.lastY = y
	if workspace:Raycast(r.Position, Vector3.new(0, -5.5, 0), params) and vy > -25 then
		local drop = a.peak - y
		a.peak = y
		if drop >= HURT_DROP then
			splat(player, character, drop)
		end
	else
		a.peak = math.max(a.peak, y)
		if a.peak - y > 50 and vy < -40 and not RagdollKit.IsRagdolled(character) then
			-- flail through the air, keeping your speed
			RagdollKit.Ragdoll(character, { FlingPower = 0, FlingUp = 0, SpinPower = 0, GetUpAfter = 6 })
		end
	end
	if y < -30 then
		h.Health = 0
	end
end

local function setupCharacter(character)
	local h = character:WaitForChild("Humanoid")
	if not active() then
		return
	end
	h.UseJumpPower = false
	h.JumpHeight, h.WalkSpeed = JUMP, SPEED
	character.AncestryChanged:Connect(function()
		if not character.Parent then
			air[character] = nil
		end
	end)
end
local function setupPlayer(player)
	local ls = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	ls.Name = "leaderstats"
	local pain = Instance.new("IntValue")
	pain.Name = "Best Pain"
	pain.Parent = ls
	ls.Parent = player
	player.CharacterAdded:Connect(setupCharacter)
	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end
end
Players.PlayerAdded:Connect(setupPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(setupPlayer, p)
end
Players.PlayerRemoving:Connect(function(p)
	last[p], combo[p] = nil, nil
end)

-- crash-test dummies to practise on
local function dummy(pos)
	local ok, model = pcall(function()
		local grey = rgb(163, 162, 165)
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor, desc.TorsoColor, desc.LeftArmColor, desc.RightArmColor, desc.LeftLegColor, desc.RightLegColor = grey, grey, grey, grey, grey, grey
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		return
	end
	model.Name = "Crash Dummy"
	local h = model:FindFirstChildOfClass("Humanoid")
	h.BreakJointsOnDeath = false
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Color = rgb(163, 162, 165)
		end
	end
	local bc = model:FindFirstChildOfClass("BodyColors")
	if bc then
		bc:Destroy()
	end
	model:PivotTo(CFrame.new(pos))
	model.Parent = dummies
	task.spawn(function()
		while model.Parent do
			task.wait(3)
			local r = model:FindFirstChild("HumanoidRootPart")
			if not r or h.Health <= 0 or r.Position.Y < -20 then
				model:Destroy()
				task.delay(3, dummy, pos)
				return
			end
			h.Health = h.MaxHealth
			heal(model)
		end
	end)
end
task.spawn(function()
	dummy(Tower.ORIGIN + Vector3.new(-12, 4, 36))
	dummy(Tower.ORIGIN + Vector3.new(12, 4, 36))
end)

------------------------------------------------------------------ homes and launches
local function inside(zone, character)
	local h, r = humanoidOf(character)
	if not h or RagdollKit.IsRagdolled(character) then
		return false
	end
	local d = zone.pad.CFrame:PointToObjectSpace(r.Position)
	return math.abs(d.X) < zone.pad.Size.X / 2 and math.abs(d.Z) < zone.pad.Size.Z / 2 and d.Y > -1 and d.Y < 20
end

local function launchGroup(zone, list)
	if IN_MATCH_PLACE then
		-- start the real match right here; everyone in the server comes along
		gameState:SetAttribute("ChaosLevel", zone.level)
		gameState:SetAttribute("PlaytestMode", zone.mode)
		gameState:SetAttribute("ChaosModifier", (not zone.mode) and zone.modifier or nil)
		gameState:SetAttribute("TowerLaunch", true)
		launchedAt = os.clock()
		for _, p in Players:GetPlayers() do
			msg:FireClient(p, zone.mode and ("Starting %s!"):format(zone.name) or ("HOME %s is going to Chaos %d%s!"):format(zone.name, zone.level, zone.modifier and Config.Modifiers[zone.modifier] and (" + " .. Config.Modifiers[zone.modifier].Title) or ""))
		end
		return
	end
	if RunService:IsStudio() or Config.MATCH_PLACE_ID == 0 then
		for _, p in list do
			msg:FireClient(p, ("Chaos %d is ready! Teleports only work after publishing."):format(zone.level))
		end
		return
	end
	for try = 1, 3 do
		local ok, err = pcall(function()
			local options = Instance.new("TeleportOptions")
			options.ShouldReserveServer = true
			options:SetTeleportData({ Chaos = zone.level, Party = #list, Mod = zone.modifier })
			TeleportService:TeleportAsync(Config.MATCH_PLACE_ID, list, options)
		end)
		if ok then
			return
		end
		warn("[Lobby] teleport failed: " .. tostring(err))
		task.wait(2 * try)
	end
	for _, p in list do
		msg:FireClient(p, "Teleport failed. Step back into a home to retry.")
	end
end

local fullMsg = {}
local function updateZone(zone)
	if zone.busy then
		return
	end
	if not active() then
		zone.seats, zone.timer = {}, nil
		if zone.label then
			zone.label.Text = "MATCH IN PROGRESS"
		end
		return
	end
	-- seats go in arrival order; leaving or being knocked down loses your seat
	local keep, waiting = {}, 0
	for _, p in zone.seats do
		if p.Parent and inside(zone, p.Character) then
			table.insert(keep, p)
		elseif p.Parent then
			p:SetAttribute("Home", nil)
			msg:FireClient(p, "You lost your seat in HOME " .. zone.name .. "!")
		end
	end
	local owner = false -- pass pads: owners bring their friends along for free
	for _, p in keep do
		owner = owner or p:GetAttribute("Pass" .. (zone.pass or "")) == true
	end
	for _, p in Players:GetPlayers() do
		if zone.pass and not owner and not p:GetAttribute("Home") and inside(zone, p.Character) and p:GetAttribute("Pass" .. zone.pass) then
			owner = true
			table.insert(keep, 1, p) -- owner takes the first seat
			p:SetAttribute("Home", zone.name)
			msg:FireClient(p, zone.name .. "! Hold your ground!")
		end
	end
	if zone.pass and not owner and #keep > 0 then -- the owner left, so the ride is over
		for _, p in keep do
			p:SetAttribute("Home", nil)
			msg:FireClient(p, "The Endless pass owner left the pad.")
		end
		keep = {}
	end
	for _, p in Players:GetPlayers() do
		if zone.pass and not owner and inside(zone, p.Character) and not p:GetAttribute("Home") then
			if os.clock() - (fullMsg[p] or 0) > 4 then
				fullMsg[p] = os.clock()
				msg:FireClient(p, zone.name .. " needs the Endless pass. Ride along with a friend who has it!")
			end
		elseif not table.find(keep, p) and not p:GetAttribute("Home") and inside(zone, p.Character) then
			if #keep < (zone.pad:GetAttribute("Cap") or Config.MAX_PLAYERS) then
				table.insert(keep, p)
				p:SetAttribute("Home", zone.name)
				msg:FireClient(p, (zone.mode and "" or "HOME ") .. zone.name .. "! Hold your ground!")
			else
				waiting += 1
				if os.clock() - (fullMsg[p] or 0) > 4 then
					fullMsg[p] = os.clock()
					msg:FireClient(p, "FULL! Shove someone out or wait.")
				end
			end
		end
	end
	zone.seats = keep
	local cap = zone.pad:GetAttribute("Cap") or Config.MAX_PLAYERS
	local modInfo = zone.modifier and Config.Modifiers[zone.modifier]
	local modText = modInfo and ("\n+ " .. modInfo.Title) or (not zone.mode and "\nno modifier" or "")
	if #keep == 0 then
		zone.timer = nil
		if zone.modifier then -- an empty path forgets its modifier: back to the default
			zone.modifier = nil
			zone.pad:SetAttribute("Modifier", nil)
		end
		zone.label.Text = zone.mode and zone.name or ("HOME %s   0/%d\nsit at the slots to add a mode"):format(zone.name, cap)
		return
	end
	zone.timer = zone.timer or os.clock() + (zone.mode and MODE_COUNTDOWN or COUNTDOWN)
	if zone.choosing and zone.choosing.Parent and zone.timer - os.clock() < 6 then
		zone.timer = os.clock() + 6 -- hold the launch while someone is at the slot chair (2 min max)
		zone.held = zone.held or os.clock()
		if os.clock() - zone.held > 120 then
			zone.choosing = nil
		end
	elseif not zone.choosing then
		zone.held = nil
	end
	local left = math.ceil(zone.timer - os.clock())
	zone.label.Text = (zone.mode and (zone.name .. "   ") or "") .. ("%d/%d   GO IN %d%s"):format(#keep, cap, math.max(0, left), waiting > 0 and ("   +%d waiting"):format(waiting) or "") .. modText
	if left <= 0 then
		zone.busy = true
		zone.label.Text = "LAUNCHING!"
		root:SetAttribute("LastLaunch", ("%s:%d"):format(zone.name, #keep))
		task.spawn(function()
			launchGroup(zone, keep)
			task.wait(5)
			for _, p in keep do
				if p.Parent then
					p:SetAttribute("Home", nil)
				end
			end
			zone.seats, zone.timer, zone.busy = {}, nil, false
			zone.modifier = nil
			zone.pad:SetAttribute("Modifier", nil)
		end)
	end
end
Players.PlayerRemoving:Connect(function(p)
	fullMsg[p] = nil
end)

local tick = 0
while true do
	local dt = task.wait(0.1)
	for _, p in Players:GetPlayers() do
		if active() then
			trackFall(p, dt)
		else
			air[p.Character or false] = nil
		end
	end
	tick += 1
	if tick % 3 == 0 then
		for _, zone in zones do
			updateZone(zone)
		end
	end
end
