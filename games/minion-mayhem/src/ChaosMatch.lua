--[[ ChaosMatch (ModuleScript): levels, rounds, water pill, modes, perks, sky drops, gun game. ]]
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local Map = require(script.Parent:WaitForChild("ChaosMap"))
local Escapes = require(script.Parent:WaitForChild("ChaosEscapes"))
local Match = {}
local rgb = Color3.fromRGB

function Match.Run(Core)
	local state = Core.state
	local remote = Core.makeRemote("ChaosRemote")
	local perkRemote = Core.makeRemote("PerkPick")
	local grappleRemote = Core.makeRemote("GrappleFire")
	-- Studio only: GameState attribute TimeScale below 1 speeds up testing
	local function seconds(t)
		return t * (RunService:IsStudio() and state:GetAttribute("TimeScale") or 1)
	end
	local function set(k, v)
		state:SetAttribute(k, v)
	end
	if state:GetAttribute("ChaosLevel") == nil then
		set("ChaosLevel", 1)
	end

	local escaped = {} -- [player] = true
	local alive = Core.alivePlayers -- already skips escaped players
	local function wiped() -- nobody standing, and nobody about to come back with an Extra Life
		if #alive() > 0 then
			return false
		end
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("ComingBack") then
				return false
			end
		end
		return true
	end

	function Core.makeElite(minion)
		minion:SetAttribute("Elite", true)
		minion:ScaleTo(minion:GetScale() * 1.35) -- relative, so elites stay in step with MinionSize
		local h = minion:FindFirstChildOfClass("Humanoid")
		h.MaxHealth *= 2.2
		h.Health = h.MaxHealth
		for _, p in minion:GetDescendants() do
			if p:IsA("BasePart") and p.Color == rgb(130, 60, 210) then
				p.Color = rgb(220, 45, 95)
			end
		end
	end
	-- glowing pupils, so you see them coming in the dark
	function Core.scaryFace(minion)
		for _, p in minion:GetDescendants() do
			if p.Name == "Pupil" then
				p.Color = rgb(255, 40, 70)
				p.Material = Enum.Material.Neon
			elseif p.Name == "Eye" and minion:GetAttribute("Elite") then
				p.Color = rgb(255, 225, 120)
			end
		end
	end

	---------------------------------------------------------------- guns
	local gunGame = nil -- [player] = { kills, step }
	local function clearGuns(player)
		for _, holder in { player.Character or false, player:FindFirstChildOfClass("Backpack") or false } do
			if holder then
				for _, t in holder:GetChildren() do
					if t:IsA("Tool") and t:GetAttribute("MinionGun") then
						t:Destroy()
					end
				end
			end
		end
	end
	local function give(player, kind)
		Core.giveGun(player, kind)
		Core.addReserve(player, Config.Weapons[kind].Mag * 2)
	end
	local function equipGun(player, kind)
		clearGuns(player)
		give(player, kind)
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		for _, t in player.Backpack:GetChildren() do
			if h and t:GetAttribute("Weapon") == kind then
				h:EquipTool(t)
				break
			end
		end
	end
	function Core.onMinionDown(minion, attackerId)
		local player = attackerId and Players:GetPlayerByUserId(attackerId)
		if not player then
			return
		end
		player:SetAttribute("Kills", (player:GetAttribute("Kills") or 0) + 1)
		remote:FireClient(player, "Kill", minion:GetAttribute("Elite") == true)
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 then
			h.Health = math.min(h.MaxHealth, h.Health + (player:GetAttribute("KillHeal") or 0))
		end
		local g = gunGame and gunGame[player]
		if g and Core.isAlive(player.Character) then
			g.kills += 1
			local step = math.min(#Config.GunGameOrder, 1 + g.kills // Config.GunGameKills)
			if step ~= g.step then
				g.step = step
				local kind = Config.GunGameOrder[step]
				equipGun(player, kind)
				Core.notify(player, "UPGRADE: " .. Config.Weapons[kind].Name .. "!")
			end
		end
	end

	-- Studio only: set a player attribute TestGun = "AR" (or any weapon key) to be handed that gun
	if RunService:IsStudio() then
		task.spawn(function()
			while true do
				for _, p in Players:GetPlayers() do
					local kind = p:GetAttribute("TestGun")
					if kind and Config.Weapons[kind] then
						p:SetAttribute("TestGun", nil)
						equipGun(p, kind)
						Core.addReserve(p, 300)
					end
				end
				task.wait(0.3)
			end
		end)
	end

	---------------------------------------------------------------- sky drops
	local function skyDrop()
		local pos = Vector3.new(math.random(-55, 55), 0, math.random(0, 1) == 0 and -58 or 58)
		if math.random() < 0.3 then
			pos = Vector3.new(math.random(0, 1) == 0 and -80 or 80, 0, math.random(-40, 40))
		end
		local crate = Map.part(workspace.Store, "Sky Drop", Vector3.one * 4, CFrame.new(pos + Vector3.new(0, 70, 0)), Map.CANDY[math.random(#Map.CANDY)], Enum.Material.WoodPlanks, { CanCollide = false })
		local balloon = Map.part(crate, "Balloon", Vector3.one * 6, crate.CFrame * CFrame.new(0, 7, 0), Map.NEON[math.random(#Map.NEON)], Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball, CanCollide = false, Reflectance = 0.1 })
		local info = TweenInfo.new(5, Enum.EasingStyle.Linear)
		TweenService:Create(crate, info, { CFrame = CFrame.new(pos + Vector3.new(0, 2, 0)) }):Play()
		TweenService:Create(balloon, info, { CFrame = CFrame.new(pos + Vector3.new(0, 9, 0)) }):Play()
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = crate.Color, 24, 2
		light.Parent = crate
		local p = Instance.new("ProximityPrompt")
		p.ActionText, p.ObjectText, p.HoldDuration = "Open", "Sky Drop", 0.5
		p.RequiresLineOfSight, p.MaxActivationDistance = false, 10
		p.Parent = crate
		p.Triggered:Connect(function(player)
			if not crate.Parent or not Core.isAlive(player.Character) then
				return
			end
			crate:Destroy()
			local kinds = { "SMG", "SMG", "Shotgun", "Shotgun", "AR", "AR", "Rifle", "Rocket" }
			local kind = kinds[math.random(#kinds)]
			give(player, kind)
			Core.notify(player, "SKY DROP: " .. Config.Weapons[kind].Name .. "!")
		end)
		Debris:AddItem(crate, 60)
	end

	---------------------------------------------------------------- perks
	local function perkPhase(round)
		local offers, waiting, keys = {}, {}, {}
		for key in Config.Perks do
			table.insert(keys, key)
		end
		for _, info in alive() do
			local pool, three = table.clone(keys), {}
			for i = 1, 3 do
				three[i] = table.remove(pool, math.random(#pool))
			end
			offers[info.player], waiting[info.player] = three, true
			remote:FireClient(info.player, "Perks", three)
		end
		local function take(player, key)
			waiting[player] = nil
			local perk = Config.Perks[key]
			local value = (player:GetAttribute(perk.Attr) or 0) + perk.Add
			player:SetAttribute(perk.Attr, perk.Max and math.min(value, perk.Max) or value)
			if perk.Attr == "BonusAmmo" then
				Core.addReserve(player, perk.Add)
			end
			Core.notify(player, perk.Title .. "!")
		end
		local con = perkRemote.OnServerEvent:Connect(function(player, key)
			if waiting[player] and typeof(key) == "string" and table.find(offers[player], key) then
				take(player, key)
			end
		end)
		local ends = os.clock() + seconds(Config.PerkTime)
		while os.clock() < ends and next(waiting) do
			Core.setStatus(("ROUND %d CLEAR  -  pick a perk  (%d)"):format(round, math.ceil(ends - os.clock())))
			task.wait(0.2)
		end
		con:Disconnect()
		for player in table.clone(waiting) do
			if player.Parent then
				take(player, offers[player][math.random(3)])
			end
		end
		remote:FireAllClients("PerksDone")
	end

	---------------------------------------------------------------- grapple
	grappleRemote.OnServerEvent:Connect(function(player, target)
		local character = player.Character
		local tool = character and character:FindFirstChildOfClass("Tool")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if typeof(target) ~= "Vector3" or not root or not tool or not tool:GetAttribute("Grapple") or not Core.isAlive(character) then
			return
		end
		local now = os.clock()
		local uses = tool:GetAttribute("Uses") or 0
		if uses <= 0 or now - (tool:GetAttribute("Last") or 0) < 1 or not ((target - root.Position).Magnitude < 70) then
			return
		end
		tool:SetAttribute("Last", now)
		tool:SetAttribute("Uses", uses - 1)
		remote:FireClient(player, "Zip", target)
		if uses - 1 <= 0 then
			task.delay(0.3, tool.Destroy, tool)
		end
	end)

	---------------------------------------------------------------- water pill (replaces the lucky block)
	-- A capsule hangs over a tub of water. Bump it and it drops in, fizzes, and swells up
	-- like a grow-capsule toy into a big foam gun. The foam sets hard, and the real gun is yours.
	-- It still decides the next round's mode, which is written on the bubbles.
	local PILL_GUNS = { "SMG", "SMG", "Shotgun", "Shotgun", "AR", "AR", "Rifle", "Rocket" }
	local SPOT = Vector3.new(0, 0, -6)
	local function waterPill(result, round)
		local info = Config.Modes[result] or Config.Escapes[result]
		local store = workspace.Store
		local model = Instance.new("Model")
		model.Name = "Water Pill"
		model.Parent = store
		local rim = Map.part(model, "Tub", Vector3.new(2.2, 7, 7), CFrame.new(SPOT + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(200, 210, 220), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CanCollide = true })
		local water = Map.part(model, "Water", Vector3.new(0.3, 6.4, 6.4), CFrame.new(SPOT + Vector3.new(0, 2.15, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(90, 170, 230), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.35, CanCollide = false })
		local pill = Instance.new("Model")
		pill.Name = "Pill"
		pill.Parent = model
		local mid = Map.part(pill, "Capsule", Vector3.new(1.6, 1.2, 1.2), CFrame.new(), rgb(255, 255, 255), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false, Reflectance = 0.2 })
		local capA = Map.part(pill, "Cap", Vector3.one * 1.2, CFrame.new(-0.8, 0, 0), rgb(255, 60, 90), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball, CanCollide = false, Reflectance = 0.2 })
		local capB = Map.part(pill, "Cap", Vector3.one * 1.2, CFrame.new(0.8, 0, 0), rgb(90, 200, 255), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball, CanCollide = false, Reflectance = 0.2 })
		local half = Map.part(pill, "Half", Vector3.new(0.8, 1.21, 1.21), CFrame.new(-0.4, 0, 0), capA.Color, Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false, Reflectance = 0.2 })
		pill.PrimaryPart = mid
		local rel = {}
		for _, p in { capA, capB, half } do
			rel[p] = p.CFrame
		end
		local function placePill(cf)
			mid.CFrame = cf
			for p, r in rel do
				p.CFrame = cf * r
			end
		end
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness = rgb(150, 220, 255), 14, 1
		glow.Parent = mid
		local ends = os.clock() + seconds(Config.Intermission)
		local armed = os.clock() + seconds(3) -- nobody sets it off by spawning on it
		local bumper
		while os.clock() < ends and not bumper do
			placePill(CFrame.new(SPOT + Vector3.new(0, 6 + math.sin(os.clock() * 3) * 0.5, 0)) * CFrame.Angles(0.4, os.clock() * 2, 0.3))
			if os.clock() > armed then
				for _, p in alive() do
					if (p.root.Position - mid.Position).Magnitude < 5 then
						bumper = p.player
						break
					end
				end
			end
			Core.setStatus(("ROUND %d  -  bump the WATER PILL!  (%d)"):format(round, math.ceil(ends - os.clock())))
			task.wait(0.05)
		end
		Core.setStatus(bumper and (bumper.DisplayName .. " dropped the pill in!") or "The pill drops in...")
		-- plop
		local top = mid.CFrame
		for t = 0, 1, 0.1 do
			placePill(top:Lerp(CFrame.new(SPOT + Vector3.new(0, 2.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), t * t))
			task.wait(0.03)
		end
		local fizz = Instance.new("ParticleEmitter")
		fizz.Color = ColorSequence.new(rgb(220, 245, 255))
		fizz.Size = NumberSequence.new(0.35, 0.1)
		fizz.Transparency = NumberSequence.new(0.1, 1)
		fizz.Lifetime = NumberRange.new(0.6, 1.2)
		fizz.Speed = NumberRange.new(3, 7)
		fizz.SpreadAngle = Vector2.new(35, 35)
		fizz.Rate = 90
		fizz.EmissionDirection = Enum.NormalId.Top
		fizz.Parent = water
		-- the capsule dissolves and the foam weapon grows out of the water
		local kind = PILL_GUNS[math.random(#PILL_GUNS)]
		local tool = Core.makeGun(kind)
		local foam = Instance.new("Model")
		foam.Name = "Foam " .. kind
		local colors = {}
		for _, d in tool:GetChildren() do
			d.Parent = foam
		end
		tool:Destroy()
		local handle = foam:FindFirstChild("Handle")
		foam.PrimaryPart = handle
		for _, d in foam:GetDescendants() do
			if d:IsA("BasePart") then
				colors[d] = { d.Color, d.Material }
				d.Anchored = d == handle
				d.CanCollide = false
				d.Color = Color3.fromHSV(math.random(), 0.35, 1)
				d.Material = Enum.Material.Sand
			elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
				d:Destroy()
			end
		end
		foam.Parent = model
		local scale = 0.25
		foam:ScaleTo(scale)
		local label = Instance.new("BillboardGui")
		label.Size, label.StudsOffsetWorldSpace, label.AlwaysOnTop = UDim2.fromOffset(320, 60), Vector3.new(0, 9, 0), true
		label.Parent = water
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.Font, text.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
		text.TextColor3, text.Text = rgb(255, 255, 255), info.Title
		text.TextStrokeTransparency = 0.3
		text.TextTransparency = 1
		text.Parent = label
		local grow = 2.4
		local t0 = os.clock()
		while os.clock() - t0 < grow do
			local k = (os.clock() - t0) / grow
			for _, p in { mid, capA, capB, half } do
				p.Transparency = k
			end
			text.TextTransparency = 1 - k
			local wobble = 1 + math.sin(k * 20) * 0.06 * (1 - k)
			foam:ScaleTo(math.max(0.05, (scale + (3.2 - scale) * (1 - (1 - k) ^ 3)) * wobble))
			foam:PivotTo(CFrame.new(SPOT + Vector3.new(0, 2.3 + k * 4.5, 0)) * CFrame.Angles(0, os.clock() * 1.5, 0))
			task.wait()
		end
		pill:Destroy()
		fizz.Rate = 0
		-- the foam sets: back to real colours, a pop, and it shrinks to hand size
		Core.fx:FireAllClients("Boom", handle.Position, 6)
		for p, c in colors do
			if p.Parent then
				p.Color, p.Material = c[1], c[2]
			end
		end
		remote:FireAllClients("Lucky", info.Title, info.Text, Config.Escapes[result] ~= nil)
		for i = 1, 8 do
			foam:ScaleTo(3.2 - (2.2 * i / 8))
			task.wait(0.03)
		end
		local who = bumper and Core.isAlive(bumper.Character) and bumper
		if who then
			Core.giveGun(who, kind)
			Core.addReserve(who, Config.Weapons[kind].Mag * 2)
			Core.notify(who, "The pill grew you a " .. Config.Weapons[kind].Name .. "!")
		else
			-- nobody bumped it: the gun drops on the floor for whoever gets there first
			local gun = Core.makeGun(kind)
			gun.Handle.CFrame = CFrame.new(SPOT + Vector3.new(4.5, 1.2, 0))
			gun.Parent = workspace
		end
		task.wait(1.4)
		model:Destroy()
		task.wait(1.4)
	end

	---------------------------------------------------------------- rounds
	local function playMode(mode, level, round)
		local ends = os.clock() + seconds(level.RoundTime)
		local gravity = Core.dials:GetAttribute("Gravity")
		local dark = Core.dials:GetAttribute("Darkness")
		local over = false
		local mod = state:GetAttribute("ChaosModifier")
		if mode == "Moon" or mod == "Moon" then
			Core.dials:SetAttribute("Gravity", 55)
		end
		if mode == "Blackout" or mod == "Blackout" then
			Core.dials:SetAttribute("Darkness", 0.92)
		end
		if mode == "Bonk" then
			for _, info in alive() do
				clearGuns(info.player)
				Core.makeBat().Parent = info.player.Backpack
			end
		elseif mode == "GunGame" then
			gunGame = {}
			for _, info in alive() do
				gunGame[info.player] = { kills = 0, step = 1 }
				equipGun(info.player, "Pistol")
			end
		end
		local wave, nextWave, nextDrop, spawning = 0, 0, 0, false
		local gap = seconds(level.RoundTime) / (level.Waves + 0.5)
		while os.clock() < ends and not wiped() do
			local now = os.clock()
			if not spawning and wave < level.Waves and (now > nextWave or Core.aliveMinions() == 0) then
				wave += 1
				nextWave = now + gap
				set("Wave", wave)
				local count = level.WaveSize + (round - 1) * level.Grow + (#alive() - 1)
				if mod == "Frenzy" then
					count = math.ceil(count * 1.5)
				end
				remote:FireAllClients("Wave", wave, count)
				spawning = true
				task.spawn(function()
					for _ = 1, count do
						if over then
							break
						end
						if Core.aliveMinions() < Core.D("MaxMinions") then
							Core.spawnMinion({ horde = true, elite = math.random() < level.Elite })
						end
						task.wait(0.35)
					end
					spawning = false
				end)
			elseif not spawning and wave >= level.Waves and Core.aliveMinions() == 0 then
				break
			end
			if (level.SkyDrops or mode == "SkyDrop" or mod == "SkyDrop") and now > nextDrop then
				nextDrop = now + ((mode == "SkyDrop" or mod == "SkyDrop") and 7 or 25)
				skyDrop()
			end
			if gunGame then
				for player in gunGame do
					if (player:GetAttribute("Reserve") or 0) < 10 then
						player:SetAttribute("Reserve", 30)
					end
				end
			end
			local modInfo = mod and Config.Modifiers[mod]
			Core.setStatus(("%s%s  -  wave %d/%d  -  %d minions  -  %s"):format(Config.Modes[mode].Title, modInfo and (mod == mode and "  (modifier)" or ("  +  " .. modInfo.Title)) or "", wave, level.Waves, Core.aliveMinions(), Core.clock(ends - now)))
			task.wait(0.4)
		end
		over = true
		gunGame = nil
		Core.dials:SetAttribute("Gravity", gravity)
		Core.dials:SetAttribute("Darkness", dark)
	end

	local function playEscape(kind, level, round, startPlayers)
		local slots = Config.Slots(startPlayers)
		local used, cleanups, done = 0, {}, false
		local folder = Instance.new("Folder")
		folder.Name = "Escape"
		folder.Parent = workspace.Store
		local ends = os.clock() + (kind == "LastStand" and seconds(Config.LastStandTime) + 60 or math.max(45, seconds(Config.EscapeTime)))
		local ctx = { Core = Core, slots = slots, folder = folder, level = level, players = startPlayers, alive = alive, scale = seconds(1) }
		function ctx.used()
			return used
		end
		function ctx.full()
			return used >= slots
		end
		function ctx.over()
			return done or os.clock() > ends or wiped()
		end
		function ctx.extend(t)
			ends = math.max(ends, os.clock() + t)
		end
		function ctx.cleanup(fn)
			table.insert(cleanups, fn)
		end
		function ctx.status(text, noTimer)
			Core.setStatus(noTimer and text or ("%s  -  %s"):format(text, Core.clock(ends - os.clock())))
		end
		function ctx.escape(player)
			if done or used >= slots or escaped[player] or not Core.isAlive(player.Character) then
				return false
			end
			used += 1
			escaped[player] = true
			player:SetAttribute("Escaped", true)
			set("SlotsLeft", slots - used)
			Core.notifyAll(player.DisplayName .. " ESCAPED!")
			remote:FireClient(player, "Escaped")
			local lobby = workspace:FindFirstChild("Lobby")
			local spot = lobby and lobby:FindFirstChild("LobbySpawn")
			if spot then
				player.Character:PivotTo(spot.CFrame + Vector3.new(0, 4, 0))
			end
			return true
		end
		set("SlotsLeft", slots)
		if kind ~= "LastStand" then
			task.spawn(function()
				while not done do
					if Core.aliveMinions() < math.min(Core.D("MaxMinions"), level.WaveSize + round) then
						Core.spawnMinion({ horde = true, elite = math.random() < level.Elite })
					end
					task.wait(1.5)
				end
			end)
		end
		local ok, err = pcall(Escapes[kind], ctx)
		if not ok then
			warn("[Chaos] escape " .. kind .. ": " .. tostring(err))
		end
		done = true
		Core.onHeavyHit, Core.onExplosion = nil, nil
		for _, fn in cleanups do
			pcall(fn)
		end
		folder:Destroy()
		set("SlotsLeft", nil)
		return used
	end

	local function rollRound(level, round, bag)
		local forced = state:GetAttribute("PlaytestMode") or (RunService:IsStudio() and state:GetAttribute("ForceRoll"))
		if forced == "Endless" then
			return "Horde" -- endless free roam: horde waves forever, growing every round
		end
		if forced and (Config.Modes[forced] or Config.Escapes[forced]) then
			return forced
		end
		if round >= level.Rounds or (round >= 3 and math.random() < Config.EarlyEscapeChance) then
			if #bag == 0 then
				for key in Config.Escapes do
					table.insert(bag, key)
				end
			end
			return table.remove(bag, math.random(#bag))
		end
		local mod = state:GetAttribute("ChaosModifier")
		if mod == "Bonk" or mod == "GunGame" then
			return mod -- the modifier takes over every fight round
		end
		local modes = { "Horde", "Horde", "Bonk", "Moon", "Blackout" }
		if level.SkyDrops then
			table.insert(modes, "SkyDrop")
		end
		if level.GunGame then
			table.insert(modes, "GunGame")
			table.insert(modes, "GunGame")
		end
		return modes[math.random(#modes)]
	end

	local function levelFromTeleport()
		for _, player in Players:GetPlayers() do
			local data = player:GetJoinData()
			if Config.LOBBY_PLACE_ID ~= 0 and data and data.SourcePlaceId == Config.LOBBY_PLACE_ID and typeof(data.TeleportData) == "table" and Config.Levels[data.TeleportData.Chaos] then
				local mod = data.TeleportData.Mod
				return data.TeleportData.Chaos, tonumber(data.TeleportData.Party) or 1, (typeof(mod) == "string" and Config.Modifiers[mod] and mod ~= "None") and mod or nil
			end
		end
		return nil
	end

	Players.PlayerRemoving:Connect(function(p)
		escaped[p] = nil
	end)

	---------------------------------------------------------------- the match
	while true do
		Core.clearMinions()
		table.clear(escaped)
		set("Phase", "Lobby")
		set("Round", 0)
		set("Wave", 0)
		for _, p in Players:GetPlayers() do
			p:SetAttribute("Escaped", nil)
			p:SetAttribute("Kills", 0)
			p:SetAttribute("Headshots", 0)
			p:SetAttribute("MatchWon", nil)
			for attr in Config.PerkAttrs do
				p:SetAttribute(attr, nil)
			end
		end
		Core.startWasPressed()
		Core.loadEveryone()
		local fromLobby, party, fromMod = levelFromTeleport()
		if fromLobby then
			set("ChaosLevel", fromLobby)
			set("ChaosModifier", fromMod)
			local deadline = os.clock() + 20
			while #Players:GetPlayers() < party and os.clock() < deadline do
				Core.setStatus("Waiting for everyone to arrive...")
				task.wait(0.5)
			end
		else
			while not Core.startWasPressed() do
				Core.setStatus(workspace:FindFirstChild("Lobby") and workspace.Lobby:GetAttribute("Tower") and "Climb the Rat Race to a HOME rug, or pull a slot machine to pick a game!" or "Pick a Chaos level, then press START")
				task.wait(0.2)
			end
		end

		local levelIndex = state:GetAttribute("ChaosLevel")
		local level = Config.Levels[levelIndex]
		local endless = state:GetAttribute("PlaytestMode") == "Endless"
		local rounds = endless and math.huge or state:GetAttribute("PlaytestMode") and 2 or level.Rounds -- mode pads play a short 2-round test
		for name, value in level.Dials do
			Core.dials:SetAttribute(name, value)
		end
		set("Hardcore", level.Hardcore == true)
		set("PlayerDamage", level.PlayerDamage)
		set("Rounds", endless and 0 or rounds) -- 0 = endless, the badge shows an infinity sign
		Core.setStatus(("Loading Chaos %d..."):format(levelIndex))
		if not Core.prepareMap() then
			task.wait(5)
			continue
		end
		Map.dress(levelIndex)
		-- the slot machine's game-mode modifier, layered on top of the level (nil = none)
		local modKey = state:GetAttribute("ChaosModifier")
		if not Config.Modifiers[modKey or ""] or modKey == "None" then
			modKey = nil
			set("ChaosModifier", nil)
		end
		if modKey == "Moon" then
			Core.dials:SetAttribute("Gravity", 55)
		elseif modKey == "Blackout" then
			Core.dials:SetAttribute("Darkness", 0.92)
		end
		if modKey then
			print(("[ChaosMatch] Chaos %d with modifier %s"):format(levelIndex, modKey))
		end
		set("Phase", "Playing")
		Core.loadEveryone()
		task.wait(1)

		local bag, escapees, reached, wipedOut = {}, 0, 0, false
		local testMode = state:GetAttribute("PlaytestMode")
		for round = 1, rounds do
			reached = round
			set("Round", round)
			if round > 1 then
				for _, p in Players:GetPlayers() do
					if not escaped[p] and not Core.isAlive(p.Character) then
						Core.load(p) -- fallen friends come back for the next round
					elseif not escaped[p] then
						Core.addReserve(p, p:GetAttribute("BonusAmmo") or 0)
					end
				end
				Core.restock()
				task.wait(1)
			end
			local roll = rollRound(level, round, bag)
			set("Roll", roll)
			waterPill(roll, round)
			if Config.Escapes[roll] then
				escapees += playEscape(roll, level, round, math.max(1, #alive()))
			else
				playMode(roll, level, round)
			end
			Core.clearMinions()
			if wiped() then
				wipedOut = true
				break
			end
			if round < rounds then
				perkPhase(round)
			end
		end

		set("Phase", "Ended")
		set("PlaytestMode", nil)
		set("ChaosModifier", nil)
		Core.dials:SetAttribute("Gravity", 196.2)
		-- a mode-pad test of a fight mode has no escape round: surviving it is the win
		local won = escapees > 0 or (testMode and not Config.Escapes[testMode] and not endless and not wipedOut)
		if endless then
			Core.setStatus(("ENDLESS: you lasted %d rounds!"):format(reached))
		else
			Core.setStatus(won and (escapees > 0 and ("%d escaped Chaos %d!"):format(escapees, levelIndex) or "You survived the minions!") or "The minions won... *burp*")
		end
		-- a win counts for each player who got out, or who is still standing when surviving was the goal
		if won and not endless then
			for _, p in Players:GetPlayers() do
				if p:GetAttribute("Escaped") or (escapees == 0 and Core.isAlive(p.Character)) then
					p:SetAttribute("MatchWon", true)
				end
			end
		end
		-- end-of-match scoreboard: escaped first, then most takedowns
		local board = {}
		for _, p in Players:GetPlayers() do
			table.insert(board, { n = p.DisplayName, k = p:GetAttribute("Kills") or 0, h = p:GetAttribute("Headshots") or 0, e = p:GetAttribute("Escaped") == true, id = p.UserId })
		end
		table.sort(board, function(a, b)
			if a.e ~= b.e then
				return a.e
			end
			return a.k > b.k
		end)
		remote:FireAllClients("Results", won, board)
		task.wait(8)
		if Config.LOBBY_PLACE_ID ~= 0 and not RunService:IsStudio() and fromLobby then
			pcall(function()
				TeleportService:TeleportAsync(Config.LOBBY_PLACE_ID, Players:GetPlayers())
			end)
			task.wait(30)
		end
	end
end

return Match
