--[[ MinionGrab (ModuleScript, ServerScriptService)
     What happens when a minion reaches you. Instead of always splatting you across the room:
       * Shove: it barrels into you. Half the time you stagger and stay on your feet.
       * Pounce: it jumps on you and you are on your back, legs braced in its belly, keeping
         its snapping jaws off your face. Mash the key: kick it off and get up, or get crushed.
       * Arm grab: it hangs off both your arms and heaves. Mash the key: rip free, or it
         pulls you into its mouth, slams you into the nearest thing, or throws you.
       * Lunge: it drops low and springs. Hit the key in time: duck under it or use its own
         speed to throw it past you.
     The key is random every time and is never a key the game uses. Every player gets the
     same chances. Dials (MinionDials, set per Chaos level in ChaosConfig): Reach, GrabChance,
     ShoveChance, LungeChance, QteMash, QteTime, DodgeWindow, GrabGap. ]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Anim = require(ReplicatedStorage:WaitForChild("GrabAnim"))

local G = {}

function G.Init(Core)
	local D = Core.D
	local RagdollKit, BreakKit = Core.RagdollKit, Core.BreakKit
	local function dial(name, default)
		local v = Core.dials:GetAttribute(name)
		if v == nil then
			return default
		end
		return v
	end
	local remote = Core.makeRemote("MinionGrab")
	local nextId = 0
	local fights = {} -- [id] = fight
	local results = {} -- [id] = true / false from the player's screen
	local dodges = {} -- [lungeId] = { player, kind }
	local lungeOwner = {}
	local grabGap = {} -- [player] = time they can be grabbed again
	local lungeCd, playerLungeCd = {}, {}

	local function rootOf(m)
		return m and m:FindFirstChild("HumanoidRootPart")
	end
	local function hum(m)
		return m and m:FindFirstChildOfClass("Humanoid")
	end
	local function flat(v)
		v = Vector3.new(v.X, 0, v.Z)
		return v.Magnitude > 0.05 and v.Unit or nil
	end

	local function hurtFor(minion, player, character, mult)
		local h = hum(character)
		local hurt = D("HitDamage") * mult * (1 - (player:GetAttribute("Armor") or 0)) * (minion:GetAttribute("Elite") and 1.4 or 1)
		if h.Health - hurt <= 0 and (player:GetAttribute("SecondWind") or 0) > 0 then
			player:SetAttribute("SecondWind", player:GetAttribute("SecondWind") - 1)
			hurt = math.max(0, h.Health - 1)
			Core.notify(player, "SECOND HELPING! You're still in it!")
		end
		return hurt, h.Health - hurt <= 0
	end

	-- the body bursts like splatThrough's finishing hit
	local function pulverize(character, at, dir)
		Core.fx:FireAllClients("Splat", character, at, dir, true)
		Core.fx:FireAllClients("Drama", at, 120)
		local h = hum(character)
		if h then
			h.Health = 0
		end
		task.delay(0.05, function()
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") or part:IsA("Decal") then
					part.Transparency = 1
				end
				if part:IsA("BasePart") then
					part.Anchored = true
				end
			end
		end)
	end

	local function lock(model, cf)
		local r = rootOf(model)
		r.AssemblyLinearVelocity, r.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
		r.Anchored = true
		model:PivotTo(cf)
	end

	local function freeMinion(fight, fling)
		if fight.minionFree then
			return
		end
		fight.minionFree = true
		local m = fight.minion
		local r = rootOf(m)
		m:SetAttribute("Grabbing", nil)
		remote:FireAllClients("MinionFree", fight.id)
		if r and r.Parent then
			r.Anchored = false
			if fling and Core.isAlive(m) then
				RagdollKit.Ragdoll(m, fling, fling.Dir)
			end
		end
	end

	local function freePlayer(fight, cf)
		if fight.playerFree then
			return
		end
		fight.playerFree = true
		local character, player = fight.character, fight.player
		local r = rootOf(character)
		if r and r.Parent and not character:GetAttribute("Eaten") then
			if cf then
				character:PivotTo(cf)
			end
			-- no leftover spin or speed from the fight: you stand up where you were, not across the map
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") then
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end
			end
			r.Anchored = false
		end
		character:SetAttribute("Grabbed", nil)
		character:SetAttribute("SafeUntil", os.clock() + 1.5)
		grabGap[player] = os.clock() + dial("GrabGap", 6)
		remote:FireAllClients("End", fight.id)
	end

	local function outcome(fight, what)
		fight.outcome = what
		fight.outcomeAt = workspace:GetServerTimeNow() - fight.start
		remote:FireAllClients("Outcome", fight.id, what, fight.outcomeAt)
	end

	-- sleeps, but bails out if the minion dies (a friend shot it off you) or you leave
	local function check(fight)
		if not fight.character.Parent or not Core.isAlive(fight.character) then
			return "gone"
		end
		if not fight.minionFree and not Core.isAlive(fight.minion) then
			return "saved"
		end
	end
	local function hold(fight, seconds)
		local ends = os.clock() + seconds
		while os.clock() < ends do
			local why = check(fight)
			if why then
				return why
			end
			task.wait()
		end
	end

	-- the nearest thing to smash you into: something breakable, else a wall
	local function slamTarget(root)
		local best, bestD
		for _, part in workspace:GetPartBoundsInRadius(root.Position, 20) do
			if BreakKit.IsBreakable(part) and not part:IsDescendantOf(Core.minions) then
				local d = (part.Position - root.Position).Magnitude
				if d > 3 and (not bestD or d < bestD) then
					best, bestD = part, d
				end
			end
		end
		if best then
			return flat(best.Position - root.Position)
		end
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { root.Parent, Core.minions }
		local bestDir, near = nil, math.huge
		for i = 0, 7 do
			local a = i * math.pi / 4
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local hit = workspace:Raycast(root.Position, dir * 25, params)
			if hit and hit.Distance < near then
				bestDir, near = dir, hit.Distance
			end
		end
		return bestDir
	end

	local function fight(kind, minion, character, player)
		nextId += 1
		local id = nextId
		local root, h = rootOf(character), hum(character)
		local mroot = rootOf(minion)
		local f = flat(mroot.Position - root.Position) or flat(root.CFrame.LookVector) or Vector3.zAxis
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character, Core.minions }
		params.RespectCanCollide = true
		local floor = workspace:Raycast(root.Position + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), params)
		local ground = floor and floor.Position.Y or (root.Position.Y - root.Size.Y / 2 - h.HipHeight)
		local pCF, mCF, info = Anim.place(kind, root.CFrame, f, ground, h.HipHeight)
		local fight = { id = id, kind = kind, minion = minion, character = character, player = player, start = workspace:GetServerTimeNow() }
		fights[id] = fight
		character:SetAttribute("Grabbed", id)
		minion:SetAttribute("Grabbing", id)
		local pStart, mStart = root.CFrame, mroot.CFrame
		lock(character, pCF)
		lock(minion, mCF)
		local key = Anim.KEYS[math.random(#Anim.KEYS)]
		local presses, seconds = math.floor(dial("QteMash", 8)), dial("QteTime", 2.6)
		remote:FireAllClients("Start", {
			id = id, kind = kind, character = character, minion = minion, pCF = pCF, mCF = mCF, info = info,
			pStart = pStart, mStart = mStart, seed = math.random() * 10, rage = dial("Craziness", 1.4) / 1.4, start = fight.start,
		})
		remote:FireClient(player, "QTE", id, key, presses, seconds)
		Core.fx:FireAllClients("Drama", root.Position, 70)

		-- the struggle
		local deadline = os.clock() + 0.35 + seconds + 0.5
		local why
		while (os.clock() < deadline or player:GetAttribute("TestQte") == "hold") and results[id] == nil do
			why = check(fight)
			if why then
				break
			end
			task.wait()
		end
		local passed = results[id] == true or why == "saved"
		if player:GetAttribute("TestQte") then
			passed = player:GetAttribute("TestQte") == "pass"
		end
		results[id] = nil

		local ok, err = pcall(function()
			if why == "gone" then
				return
			end
			if kind == "Pounce" then
				if passed then
					outcome(fight, "pass")
					hold(fight, 0.43)
					freeMinion(fight, { FlingPower = 58, FlingUp = 0.5, SpinPower = 9, GetUpAfter = 2.6, Dir = f })
					hold(fight, 0.17 + 1.2)
					freePlayer(fight, info.stand)
				else
					outcome(fight, "crush")
					hold(fight, 0.7)
					local hurt, fatal = hurtFor(minion, player, character, 1.5)
					if fatal then
						freeMinion(fight)
						pulverize(character, root.Position, -f)
						return
					end
					h:TakeDamage(hurt)
					Core.fx:FireAllClients("Drama", root.Position, 100)
					hold(fight, 0.4)
					freeMinion(fight, { FlingPower = 14, FlingUp = 0.8, SpinPower = 3, GetUpAfter = 1.2, Dir = f })
					hold(fight, 1.2)
					freePlayer(fight, info.stand)
				end
			elseif kind == "ArmGrab" then
				if passed then
					outcome(fight, "pass")
					hold(fight, 0.15)
					freeMinion(fight, { FlingPower = 42, FlingUp = 0.3, SpinPower = 6, GetUpAfter = 2.2, Dir = f })
					hold(fight, 0.8)
					freePlayer(fight)
				else
					outcome(fight, "yank")
					hold(fight, 0.33)
					local roll = math.random()
					local hurt, fatal = hurtFor(minion, player, character, 1.2)
					if roll < 0.3 and not ((player:GetAttribute("SecondWind") or 0) > 0) then
						-- straight into its mouth
						remote:FireAllClients("End", id)
						fight.playerFree = true
						Core.eat(minion, character)
						task.delay(0.6, freeMinion, fight)
						return
					end
					local dir, power, up, label
					if roll < 0.65 then
						dir = slamTarget(root) or -f
						power, up, label = 105, 0.12, "SLAMMED!"
					else
						local a = (math.random() - 0.5) * 2.2
						local away = -f
						dir = (CFrame.Angles(0, a, 0) * CFrame.new(away)).Position
						power, up, label = 140, 0.42, "THROWN!"
					end
					freeMinion(fight)
					freePlayer(fight)
					character:SetAttribute("SafeUntil", os.clock() + 2.5)
					RagdollKit.Ragdoll(character, { FlingPower = power, FlingUp = up, SpinPower = 12, GetUpAfter = 2.4 }, dir)
					Core.fx:FireAllClients("Drama", root.Position, 120)
					Core.popup(minion:FindFirstChild("Head"), label, Color3.fromRGB(255, 90, 90))
					if fatal then
						task.delay(0.35, function()
							if h.Parent then
								h.Health = 0
							end
						end)
					else
						h:TakeDamage(hurt)
					end
				end
			end
		end)
		if not ok then
			warn("[MinionGrab] " .. tostring(err))
		end
		freeMinion(fight)
		freePlayer(fight)
		fights[id] = nil
	end

	local function shove(minion, character, player)
		local root, mroot, h = rootOf(character), rootOf(minion), hum(character)
		local away = flat(root.Position - mroot.Position) or flat(mroot.CFrame.LookVector) or Vector3.zAxis
		local hurt, fatal = hurtFor(minion, player, character, 0.5)
		Core.fx:FireAllClients("Drama", root.Position, 60)
		if math.random() < 0.5 and not fatal then
			-- staggered, still on your feet
			remote:FireClient(player, "Knock", away * 46 + Vector3.new(0, 16, 0))
			remote:FireAllClients("Stumble", character, away)
			character:SetAttribute("SafeUntil", os.clock() + 1.1)
		else
			RagdollKit.Ragdoll(character, { FlingPower = 34, FlingUp = 0.3, SpinPower = 5, GetUpAfter = 1.3 }, away)
		end
		h:TakeDamage(hurt)
		mroot.AssemblyLinearVelocity += away * 10
	end

	function Core.onAttack(minion, character)
		if character:GetAttribute("Grabbed") or minion:GetAttribute("Grabbing") then
			return true
		end
		local player = Players:GetPlayerFromCharacter(character)
		local root, mroot, h = rootOf(character), rootOf(minion), hum(character)
		if not player or not root or not mroot or not h then
			return false
		end
		-- forgiving reach: brushing its flailing arm is not a hit. Same reach at every level.
		local off = root.Position - mroot.Position
		if Vector3.new(off.X, 0, off.Z).Magnitude > dial("Reach", 3.4) * minion:GetScale() or math.abs(off.Y) > 5 then
			return true
		end
		if (character:GetAttribute("SafeUntil") or 0) > os.clock() or RagdollKit.IsRagdolled(character) then
			return true
		end
		local lunging = minion:GetAttribute("Lunging")
		local canGrab = (grabGap[player] or 0) < os.clock() and not root.Anchored and h.Sit == false and character:GetAttribute("Stance") ~= "Prone"
		local grab = lunging and 0.85 or dial("GrabChance", 0.35)
		local r = math.random()
		if canGrab and r < grab then
			character:SetAttribute("SafeUntil", os.clock() + 30)
			local kind = (lunging or math.random() < 0.5) and "Pounce" or "ArmGrab"
			task.spawn(fight, kind, minion, character, player)
			return true
		elseif r < grab + dial("ShoveChance", 0.4) then
			character:SetAttribute("SafeUntil", os.clock() + D("HitCooldown"))
			shove(minion, character, player)
			return true
		end
		return false -- the classic splat (or chomp)
	end

	remote.OnServerEvent:Connect(function(player, action, id, value)
		if action == "QTE" then
			local fight = fights[id]
			if fight and fight.player == player and results[id] == nil and not (RunService:IsStudio() and player:GetAttribute("TestQte")) then
				results[id] = value == true
			end
		elseif action == "StruggleShot" then
			-- mid struggle, once your arm has dragged the gun round onto its face, each click is a shot.
			-- An empty or uncocked gun just clicks. A bat is a wet noodle from down here.
			local fight = fights[id]
			local character = player.Character
			if not fight or fight.player ~= player or fight.minionFree or not character then
				return
			end
			local now = os.clock()
			if (fight.lastShot or 0) + 0.16 > now or workspace:GetServerTimeNow() - fight.start < 0.5 then
				return
			end
			fight.lastShot = now
			local tool = character:FindFirstChildOfClass("Tool")
			local minion = fight.minion
			local mhead = minion and minion:FindFirstChild("Head")
			local head = character:FindFirstChild("Head")
			if not tool or not mhead or not head or not Core.isAlive(minion) then
				return
			end
			if tool:GetAttribute("MinionGun") then
				local ammo = tool:GetAttribute("Ammo") or 0
				if ammo <= 0 or tool:GetAttribute("Cocked") == false or tool:GetAttribute("Reloading") then
					Core.fx:FireAllClients("Dry", tool)
					return
				end
				tool:SetAttribute("Ammo", ammo - 1)
				local dir = (mhead.Position - head.Position)
				dir = dir.Magnitude > 0.05 and dir.Unit or head.CFrame.LookVector
				-- how far round the gun was decides whether it connects (aim is 0..1 from the screen)
				local aim = math.clamp(tonumber(value) or 0, 0, 1)
				if math.random() > aim * aim * 1.15 then
					local wild = (dir + Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * 1.6).Unit
					Core.fx:FireAllClients("Fire", tool, head.Position + wild * 40, wild)
					return -- went wide
				end
				Core.fx:FireAllClients("Fire", tool, mhead.Position, dir, mhead, -dir)
				local Chaos = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
				local info = Chaos.Weapons[tool:GetAttribute("Weapon") or "Pistol"] or Chaos.Weapons.Pistol
				Core.damageMinion(player, minion, mhead, dir, (info.Damage or 20) * (info.Pellets or 1))
			elseif tool:GetAttribute("Melee") then
				Core.fx:FireAllClients("SwingAnim", character, tool:GetAttribute("Melee"))
				local h = hum(minion)
				if h then
					h:TakeDamage(1)
				end
				local lines = { "boop.", "*pat*", "bonk...?", "wet noodle", "tap tap" }
				Core.popup(mhead, lines[math.random(#lines)], Color3.fromRGB(200, 200, 255))
			end
		elseif action == "Dodge" then
			if lungeOwner[id] == player and not dodges[id] then
				dodges[id] = math.random() < 0.5 and "Duck" or "Grapple"
			end
		end
	end)

	------------------------------------------------------------------ lunges
	local lungeId = 0
	local function lunge(minion, player)
		local character = player.Character
		local root, mroot, mh = rootOf(character), rootOf(minion), hum(minion)
		if not root or not mroot or not mh then
			return
		end
		lungeId += 1
		local id = lungeId
		lungeOwner[id] = player
		minion:SetAttribute("Busy", true)
		local windup = 0.4
		local window = dial("DodgeWindow", 0.6)
		local key = Anim.KEYS[math.random(#Anim.KEYS)]
		mh:Move(Vector3.zero)
		mroot.AssemblyLinearVelocity = Vector3.new(0, mroot.AssemblyLinearVelocity.Y, 0)
		remote:FireAllClients("Lunge", minion, windup)
		remote:FireClient(player, "DodgePrompt", id, key, windup + window)
		task.wait(windup)
		if Core.isAlive(minion) and not RagdollKit.IsRagdolled(minion) and root.Parent and not character:GetAttribute("Grabbed") then
			local dir = flat(root.Position - mroot.Position) or mroot.CFrame.LookVector
			mroot.CFrame = CFrame.lookAt(mroot.Position, mroot.Position + dir)
			minion:SetAttribute("Lunging", true)
			mroot.AssemblyLinearVelocity = dir * 62 + Vector3.new(0, 17, 0)
			local t0 = os.clock()
			while os.clock() - t0 < window + 0.2 do
				local kind = dodges[id] or (player:GetAttribute("TestQte") == "pass" and (math.random() < 0.5 and "Duck" or "Grapple"))
				if kind then
					character:SetAttribute("SafeUntil", os.clock() + 1.2)
					minion:SetAttribute("Lunging", nil)
					local side = math.random() < 0.5 and -1 or 1
					remote:FireAllClients("Dodge", character, kind, side)
					if kind == "Duck" then
						-- it sails right over your head
						local saved = {}
						for _, p in minion:GetDescendants() do
							if p:IsA("BasePart") then
								saved[p] = { p.CanTouch, p.CanCollide }
								p.CanTouch, p.CanCollide = false, false
							end
						end
						mroot.AssemblyLinearVelocity += Vector3.new(0, 14, 0)
						task.delay(0.5, function()
							for p, was in saved do
								if p.Parent then
									p.CanTouch, p.CanCollide = was[1], was[2]
								end
							end
						end)
					else
						-- catch it and swing it past using its own speed
						local until_ = os.clock() + 0.3
						while os.clock() < until_ and (mroot.Position - root.Position).Magnitude > 4.5 do
							task.wait()
						end
						local past = (CFrame.Angles(0, side * 0.6, 0) * CFrame.new(dir)).Position
						minion:SetAttribute("LastAttacker", player.UserId)
						RagdollKit.Ragdoll(minion, { FlingPower = 78, FlingUp = 0.28, SpinPower = 12, GetUpAfter = 2.6 }, past)
					end
					break
				end
				task.wait()
			end
		end
		task.delay(0.6, function()
			if minion.Parent then
				minion:SetAttribute("Lunging", nil)
				minion:SetAttribute("Busy", nil)
			end
			lungeOwner[id], dodges[id] = nil, nil
		end)
	end

	task.spawn(function()
		while true do
			task.wait(0.3)
			if Core.state:GetAttribute("Phase") ~= "Playing" then
				continue
			end
			local now = os.clock()
			local chance = dial("LungeChance", 0.1) * 0.3
			for minion, brain in Core.brains do
				local target = brain.chasing
				if not target or not target.player or (lungeCd[minion] or 0) > now then
					continue
				end
				if minion:GetAttribute("Busy") or minion:GetAttribute("Grabbing") or RagdollKit.IsRagdolled(minion) or not Core.isAlive(minion) then
					continue
				end
				local character = target.player.Character
				local root, mroot = rootOf(character), rootOf(minion)
				if not root or not mroot or character:GetAttribute("Grabbed") or (playerLungeCd[target.player] or 0) > now then
					continue
				end
				local d = (root.Position - mroot.Position).Magnitude
				if d > 8 and d < 15 and math.abs(root.Position.Y - mroot.Position.Y) < 4 and math.random() < chance then
					lungeCd[minion] = now + 5
					playerLungeCd[target.player] = now + 2.5
					task.spawn(lunge, minion, target.player)
				end
			end
		end
	end)

	------------------------------------------------------------------ Studio test hook
	-- player:SetAttribute("TestGrab", "Pounce" / "ArmGrab" / "Lunge" / "Shove")
	-- player:SetAttribute("TestQte", "pass" / "fail") answers the quick-time for you
	if RunService:IsStudio() then
		local function watch(player)
			player:GetAttributeChangedSignal("TestGrab"):Connect(function()
				local kind = player:GetAttribute("TestGrab")
				if not kind then
					return
				end
				player:SetAttribute("TestGrab", nil)
				local character = player.Character
				local root = rootOf(character)
				if not root then
					return
				end
				character:SetAttribute("SafeUntil", os.clock() + 2)
				local look = flat(root.CFrame.LookVector) or Vector3.zAxis
				local d = kind == "Lunge" and 11 or 2.6
				Core.spawnMinion({ position = root.Position + look * d + Vector3.new(0, 0.5, 0) })
				task.wait(0.6)
				if character:GetAttribute("Grabbed") or RagdollKit.IsRagdolled(character) then
					return -- it already jumped you on its own
				end
				local best, bd
				for _, m in Core.minions:GetChildren() do
					local r = rootOf(m)
					if r and Core.isAlive(m) then
						local dd = (r.Position - root.Position).Magnitude
						if not bd or dd < bd then
							best, bd = m, dd
						end
					end
				end
				if not best then
					return
				end
				grabGap[player] = 0
				if kind == "Lunge" then
					task.spawn(lunge, best, player)
				elseif kind == "Shove" then
					shove(best, character, player)
				else
					character:SetAttribute("SafeUntil", os.clock() + 30)
					task.spawn(fight, kind, best, character, player)
				end
			end)
		end
		Players.PlayerAdded:Connect(watch)
		for _, p in Players:GetPlayers() do
			watch(p)
		end
	end
end

return G
