local dial = script.Parent.Interactive
local fireOn = false
local fire = script.Parent.Parent.Fire
local sound = script.Parent.Interactive.Sound

dial.ClickDetector.MouseClick:Connect(function()
	sound:Play()
	if fireOn == false then
		fireOn = true
		fire.ParticleEmitter.Enabled = true
		fire.Material = Enum.Material.Neon
		fire.BrickColor = BrickColor.new("Bright orange")
		fire.SpotLight.Enabled = true
		script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.Angles(0,math.rad(-90),0)
		for i, v in pairs(script.Parent.Parent.Chimney:GetChildren()) do
			if v.Name == "Smoke" then
				v.ParticleEmitter.Rate = 20
			end
		end
	else
		fireOn = false
		fire.ParticleEmitter.Enabled = false
		fire.Material = Enum.Material.Slate
		fire.BrickColor = BrickColor.new("Black")
		fire.SpotLight.Enabled = false
		script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.Angles(0,math.rad(90),0)
		for i, v in pairs(script.Parent.Parent.Chimney:GetChildren()) do
			if v.Name == "Smoke" then
				v.ParticleEmitter.Rate = 0
			end
		end
	end
end)