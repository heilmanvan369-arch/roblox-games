;(function()
	-- ================================================================== Stage 10 server: hit and kill sounds
	--   minion takes a hit   -> squishy cartoon flesh hit
	--   player / person hit  -> meaty body thud (a different sound from the minions)
	--   player killed, or anyone shot in the head -> skull crack
	--   minion killed        -> balloon pop
	local Players = game:GetService("Players")
	local sfxRemote = Core.makeRemote("MinionSfx")
	local last = setmetatable({}, { __mode = "k" })
	local function play(kind, at, volume, pitch, key)
		local now = os.clock()
		key = key or at
		if typeof(key) == "Instance" then
			local k = kind .. "@"
			last[key] = last[key] or {}
			if (last[key][k] or 0) > now - 0.09 then
				return -- one hit sound per body per frame-ish, so shotgun pellets don't stack into noise
			end
			last[key][k] = now
		end
		local pos = typeof(at) == "Instance" and (at:IsA("BasePart") and at.Position or at:IsA("Model") and at:GetPivot().Position) or at
		if typeof(pos) ~= "Vector3" then
			return
		end
		sfxRemote:FireAllClients(kind, pos, volume or 1, pitch or 1)
	end
	Core.sfx = play

	local function rootOf(m)
		return m:FindFirstChild("Head") or m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
	end

	------------------------------------------------------------------ minions
	local function watchMinion(m)
		local h = m:WaitForChild("Humanoid", 5) or m:FindFirstChildOfClass("Humanoid")
		if not h then
			return
		end
		local hp = h.Health
		h.HealthChanged:Connect(function(now)
			local lost = hp - now
			hp = now
			if lost <= 0.5 or now <= 0 then
				return
			end
			play("MinionHit", rootOf(m) or m, math.clamp(0.5 + lost / 40, 0.5, 1.2), 0.95 + math.random() * 0.25, m)
			if m:GetAttribute("LastHitHeadshot") then
				play("Skull", rootOf(m) or m, 0.7, 1.1, m)
			end
		end)
		h.Died:Connect(function()
			local at = rootOf(m) or m
			if m:GetAttribute("LastHitHeadshot") then
				play("Skull", at, 0.9, 1.05)
			end
			play("Pop", at, 1, 0.9 + math.random() * 0.25)
		end)
	end
	for _, m in minionsFolder:GetChildren() do
		task.spawn(watchMinion, m)
	end
	minionsFolder.ChildAdded:Connect(watchMinion)

	------------------------------------------------------------------ players
	local function watchPlayer(player, character)
		local h = character:WaitForChild("Humanoid", 10)
		if not h then
			return
		end
		local hp = h.Health
		h.HealthChanged:Connect(function(now)
			local lost = hp - now
			hp = now
			if lost <= 0.5 or now <= 0 or character:GetAttribute("OnFire") and lost < 3 then
				return -- burning ticks stay quiet; the fire already roars
			end
			play("PlayerHit", rootOf(character) or character, math.clamp(0.55 + lost / 35, 0.55, 1.2), 0.9 + math.random() * 0.2, character)
		end)
		h.Died:Connect(function()
			play("Skull", rootOf(character) or character, 1, 0.95)
		end)
	end
	local function hookPlayer(player)
		if player.Character then
			task.spawn(watchPlayer, player, player.Character)
		end
		player.CharacterAdded:Connect(function(ch)
			watchPlayer(player, ch)
		end)
	end
	for _, p in Players:GetPlayers() do
		hookPlayer(p)
	end
	Players.PlayerAdded:Connect(hookPlayer)

	------------------------------------------------------------------ people (shoppers): body hit, skull crack on a headshot
	local hurt = Core.hurtHuman
	if hurt then
		function Core.hurtHuman(player, human, part, dir, power)
			if human and part then
				local head = part.Name == "Head" or (part.Parent and part.Parent.Name == "Head")
				play(head and "Skull" or "PlayerHit", part, head and 0.9 or 0.8, 1, human)
			end
			return hurt(player, human, part, dir, power)
		end
	end
end)()
