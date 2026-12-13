--[[
	SOUND FX (Script, ServerScriptService)
	The heavier sounds (all free Roblox SFX library audio), registered in ReplicatedStorage >
	HoodSounds like the rest (Name = id, NameVolume / NamePitch / NameRange / NameCooldown).
	Doors and windows that shatter (BreakKit) crack and splinter or smash here; gunshots,
	bullet impacts and ragdoll thuds are played on each client (SoundFx).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))
local sounds = ReplicatedStorage:WaitForChild("HoodSounds")
local fxRemote = ReplicatedStorage:WaitForChild("HoodFx")

local SOUNDS = {
	WoodBreak = { "rbxassetid://9120805470", 1.6, 1, 220, 0.15 },
	WoodSplinter = { "rbxassetid://9125993215", 1.1, 1.1, 160, 0.15 },
	GlassBreak = { "rbxassetid://9114591552", 1.5, 1, 240, 0.12 },
	BodyThud = { "rbxassetid://9113479275", 1.2, 1, 110, 0.12 },
	BodyThudHeavy = { "rbxassetid://9113469532", 1.6, 0.95, 140, 0.15 },
	GunShot = { "rbxassetid://9114727268", 2.6, 1, 700, 0.04 },
	GunEcho = { "rbxassetid://78833720557912", 1.4, 1, 2000, 0.15 },
	BulletImpact = { "rbxassetid://142082166", 1.1, 1, 120, 0.05 },
	Ricochet = { "rbxassetid://7842386350", 0.9, 1, 140, 0.3 },
	CartCrunch = { "rbxassetid://9116625801", 1.8, 1, 300, 0.4 },
	Shutter = { "rbxassetid://9113561317", 1.2, 1.15, 120, 1 },
}
for name, s in SOUNDS do
	sounds:SetAttribute(name, s[1])
	sounds:SetAttribute(name .. "Volume", s[2])
	sounds:SetAttribute(name .. "Pitch", s[3])
	sounds:SetAttribute(name .. "Range", s[4])
	sounds:SetAttribute(name .. "Cooldown", s[5])
end

-- doors crack and splinter, windows smash
BreakKit.Broken.Event:Connect(function(part, point)
	local at = typeof(point) == "Vector3" and point or part.Position
	if BreakKit.KindOf(part) == "Glass" then
		fxRemote:FireAllClients("Sound", "GlassBreak", at)
	else
		fxRemote:FireAllClients("Sound", "WoodBreak", at)
		fxRemote:FireAllClients("Sound", "WoodSplinter", at, 0.8)
	end
end)
