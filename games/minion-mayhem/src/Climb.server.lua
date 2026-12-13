;(function()
	-- ================================================================== Stage 9 server: ledge grab / vault
	-- Movement runs on the owning client (it owns its character); the server just tells everyone else
	-- which climbing pose to show so they see you hang, shimmy, pull up and vault.
	local climbRemote = Core.makeRemote("MinionClimb")
	local OK = { LedgeHang = true, LedgeShimmy = true, LedgePull = true, Vault = true, ClimbUp = true, Stop = true }
	local last = setmetatable({}, { __mode = "k" })
	climbRemote.OnServerEvent:Connect(function(player, move)
		if not OK[move] or not player.Character then
			return
		end
		local now = os.clock()
		if (last[player] or 0) > now - 0.08 then
			return
		end
		last[player] = now
		for _, other in game:GetService("Players"):GetPlayers() do
			if other ~= player then
				climbRemote:FireClient(other, player.Character, move)
			end
		end
	end)
end)()
