-- ================================================================== Stage 10 client: plays the hit / kill sounds
do
	local ContentProvider = game:GetService("ContentProvider")
	local SoundService = game:GetService("SoundService")
	local sfxRemote = game:GetService("ReplicatedStorage"):WaitForChild("MinionSfx", 30)
	local SFX = {
		MinionHit = { "rbxassetid://9120628915", 0.55 }, -- juicy cartoon squish
		PlayerHit = { "rbxassetid://9113569832", 0.8 }, -- meaty body thud
		Skull = { "rbxassetid://9113542363", 0.9 }, -- dry bone crack
		Pop = { "rbxassetid://9113263649", 0.9 }, -- balloon pop
	}
	local preload = {}
	for _, s in SFX do
		local snd = Instance.new("Sound")
		snd.SoundId = s[1]
		table.insert(preload, snd)
	end
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, preload)
	end)
	local function vol()
		return Players.LocalPlayer:GetAttribute("SfxVolume") or 1
	end
	if sfxRemote then
		sfxRemote.OnClientEvent:Connect(function(kind, pos, volume, pitch)
			local s = SFX[kind]
			if not s or typeof(pos) ~= "Vector3" or (workspace.CurrentCamera.CFrame.Position - pos).Magnitude > 180 then
				return
			end
			local holder = Instance.new("Attachment")
			holder.WorldPosition = pos
			holder.Parent = workspace.Terrain
			local snd = Instance.new("Sound")
			snd.SoundId = s[1]
			snd.Volume = s[2] * (volume or 1) * vol()
			snd.PlaybackSpeed = pitch or 1
			snd.RollOffMinDistance, snd.RollOffMaxDistance = 10, 160
			snd.Parent = holder
			snd:Play()
			Debris:AddItem(holder, 3)
		end)
	end
	_G.MinionSfxTest = function(kind)
		local s = SFX[kind]
		local snd = Instance.new("Sound")
		snd.SoundId = s[1]
		snd.Parent = SoundService
		snd:Play()
		task.wait(0.6)
		local ok = snd.IsLoaded and snd.TimeLength > 0
		snd:Destroy()
		return ok
	end
end
