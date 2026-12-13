-- ================================================================== Stage 11: real fights (server)
-- Bare-handed punches (jab / power punch), aimed hits (what the hit marker shows is what you hit),
-- blows that travel through the body from the exact contact point, and harder explosions.
-- Inlined into MinionGame by patch_stage11.py, so it can see hitMinion, meleeTargets, bodyPart...
;(function()
	local Players = game:GetService("Players")
	local fightRemote = Core.makeRemote("MinionFight")

	------------------------------------------------------------------ aim: the client says what its marker is on
	local aims = {} -- [player] = { part, point, at }
	local function headOf(character)
		return character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	end
	local function storeAim(player, part, point)
		if typeof(part) ~= "Instance" or not part:IsA("BasePart") or typeof(point) ~= "Vector3" then
			aims[player] = nil
			return
		end
		local head = headOf(player.Character)
		if not head or (point - head.Position).Magnitude > 12 then
			return -- further than any fist, foot or bat can reach
		end
		-- the point has to actually be on (or right next to) that part
		local localPoint = part.CFrame:PointToObjectSpace(point)
		local half = part.Size / 2 + Vector3.new(0.6, 0.6, 0.6)
		if math.abs(localPoint.X) > half.X or math.abs(localPoint.Y) > half.Y or math.abs(localPoint.Z) > half.Z then
			return
		end
		aims[player] = { part = part, point = point, at = os.clock() }
	end
	-- the aimed body part on THIS model, if the player aimed at it a moment ago
	function Core.takeAim(attacker, model)
		local p = attacker and Players:GetPlayerFromCharacter(attacker)
		local a = p and aims[p]
		if a and os.clock() - a.at < 0.9 and a.part.Parent and a.part:IsDescendantOf(model) then
			return a
		end
		return nil
	end
	Players.PlayerRemoving:Connect(function(p)
		aims[p] = nil
	end)

	------------------------------------------------------------------ punches
	local PUNCH = {
		Jab = { power = 20, damage = 6, windup = 0.085, cooldown = 0.24, reach = 5.4 },
		Power = { power = 46, damage = 15, windup = 0.2, cooldown = 0.62, reach = 5.8 },
	}
	local lastPunch = {}
	local combo = setmetatable({}, { __mode = "k" }) -- [minion] = { n, at }

	local function ownerModel(part)
		local m = part:FindFirstAncestorOfClass("Model")
		while m and m.Parent ~= minionsFolder and m.Parent ~= Core.humans do
			m = m:FindFirstAncestorOfClass("Model")
		end
		return m
	end

	local function punch(player, kind)
		local info = PUNCH[kind]
		local character = player.Character
		if not info or not isAlive(character) or RagdollKit.IsRagdolled(character) or character:GetAttribute("Grabbed") then
			return
		end
		if character:FindFirstChildOfClass("Tool") then
			return -- fists only
		end
		local now = os.clock()
		if (lastPunch[player] or 0) + info.cooldown > now then
			return
		end
		lastPunch[player] = now
		local root = character:FindFirstChild("HumanoidRootPart")
		local head = headOf(character)
		if not root or not head then
			return
		end
		local v = root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local power = info.power + speed * 1.1 -- running punches land harder
		gunFxRemote:FireAllClients("SwingAnim", character, kind == "Power" and "FightPower" or "FightJab")
		task.wait(info.windup)
		if (character:GetAttribute("FlinchAt") or 0) >= now or not isAlive(character) or RagdollKit.IsRagdolled(character) then
			return -- got hit mid-swing: the punch never lands
		end

		-- 1) what the marker was on
		local aim = aims[player]
		local target, part, point
		if aim and now - aim.at < 0.9 and aim.part.Parent and (aim.point - head.Position).Magnitude <= info.reach + 0.8 then
			part, point = aim.part, aim.point
			target = ownerModel(part)
		end
		-- 2) nothing aimed: whatever is right in front of the fist
		local look = root.CFrame.LookVector
		if not part then
			local box = root.CFrame * CFrame.new(0, 0.6, -2.4)
			local fist = (root.CFrame * CFrame.new(0, 0.8, -2.6)).Position
			for m, hit in meleeTargets(box, Vector3.new(3.4, 4.5, 3.6), fist) do
				target, part, point = m, hit.part, hit.part.Position
				break
			end
		end
		if point then
			local dir = point - head.Position
			if dir.Magnitude > 0.1 then
				look = (dir.Unit + look * 0.6).Unit -- the blow goes where you aimed, carried by your body
			end
		end

		if target and target.Parent == minionsFolder and isAlive(target) then
			local limb = bodyPart(target, part)
			local c = combo[target]
			if not c or now - c.at > 1.3 then
				c = { n = 0 }
				combo[target] = c
			end
			c.n += 1
			c.at = now
			local up = math.clamp(look.Y, 0, 1)
			if kind == "Power" or c.n >= 3 or RagdollKit.IsRagdolled(target) then
				-- a power punch (or the third jab in a row) knocks it off its feet
				c.n = 0
				hitMinion(target, limb, look, power * (kind == "Power" and 1 or 0.8), info.damage, 0.18 + up * 0.6, character, kind == "Power") -- power punches can knock out, like bats
				notify(player, kind == "Power" and (up > 0.25 and "UPPERCUT!" or "HAYMAKER!") or "ONE-TWO-THREE!")
			else
				-- a jab: it staggers, the hit body part snaps back, but it keeps its feet
				local h = target:FindFirstChildOfClass("Humanoid")
				if h and h.Health > 0 then
					h.Health = math.max(1, h.Health - info.damage * (limb.Name == "Head" and 1.6 or 1) * (gameState:GetAttribute("PlayerDamage") or 1))
				end
				target:SetAttribute("LastAttacker", player.UserId)
				local troot = target:FindFirstChild("HumanoidRootPart")
				if troot then
					troot.AssemblyLinearVelocity += Vector3.new(look.X, 0, look.Z) * power * 0.45
				end
				gunFxRemote:FireAllClients("Gore", limb, point or limb.Position, look)
				gunFxRemote:FireAllClients("KickHit", character, point or limb.Position, power)
			end
			if Core.sfx then
				Core.sfx(limb.Name == "Head" and "Skull" or "MinionHit", point or limb.Position, 0.8, 1.1)
			end
			return
		end
		if target and Core.isHuman and Core.isHuman(target) then
			Core.hurtHuman(player, target, part, look, power)
			return
		end
		-- the world: walls crack, loose stuff gets shoved
		if part and part.Parent then
			if not BreakKit.PlayerImpact(part, point, look * power, power) and not part.Anchored then
				pcall(part.ApplyImpulseAtPosition, part, look * power * part.AssemblyMass * 0.5, point)
			end
			gunFxRemote:FireAllClients("KickHit", character, point, power * 0.6)
		end
	end

	fightRemote.OnServerEvent:Connect(function(player, what, a, b)
		if what == "Aim" then
			storeAim(player, a, b)
		elseif what == "Punch" then
			punch(player, a)
		end
	end)

	------------------------------------------------------------------ explosions: every limb gets its own shove
	local explode = Core.explode
	function Core.explode(player, position, radius, damage)
		explode(player, position, radius, damage)
		task.defer(function()
			local done = {}
			for _, part in workspace:GetPartBoundsInRadius(position, radius) do
				local m = ownerModel(part)
				if m and not done[m] then
					done[m] = true
					for _, p in m:GetDescendants() do
						if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" and not p.Anchored then
							local away = p.Position - position
							local d = away.Magnitude
							local share = math.clamp(1 - d / radius, 0.15, 1)
							local dir = d > 0.1 and away.Unit or Vector3.yAxis
							p.AssemblyLinearVelocity += dir * 75 * share + Vector3.new(0, 38 * share, 0)
							p.AssemblyAngularVelocity += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22 * share
						end
					end
				end
			end
		end)
	end
end)()
