local fount = script.Parent.Fountain.ParticleEmitter
local splash = script.Parent.Splash.ParticleEmitter
local plate = script.Parent.Interactive

plate.Touched:connect(function(obj)
	if obj.Parent:FindFirstChild("Humanoid") then
		fount.Rate = 100
		splash.Rate = 100
	end
end)

plate.TouchEnded:connect(function(obj)
	if obj.Parent:FindFirstChild("Humanoid") then
		fount.Rate = 0
		splash.Rate = 0
	end
end)