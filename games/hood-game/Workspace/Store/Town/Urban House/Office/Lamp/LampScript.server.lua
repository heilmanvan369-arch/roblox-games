local button = script.Parent.Interactive
local lightOn = false
local sound = script.Parent.Interactive.Sound

button.ClickDetector.MouseClick:Connect(function()
	sound:Play()
	if lightOn == false then
		lightOn = true
		script.Parent.Element.PointLight.Enabled = true
		script.Parent.Element.Material = Enum.Material.Neon
		script.Parent.Bulb.Material = Enum.Material.Neon
		script.Parent.Shade.Material = Enum.Material.Neon
		script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.new(0,-0.04,0)
		wait(0.1)
		script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.new(0,0.015,0)
	else
		lightOn = false
		script.Parent.Element.PointLight.Enabled = false
		script.Parent.Element.Material = Enum.Material.SmoothPlastic
		script.Parent.Bulb.Material = Enum.Material.SmoothPlastic
		script.Parent.Shade.Material = Enum.Material.SmoothPlastic
		script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.new(0,-0.015,0)
		wait(0.1)
		script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.new(0,0.04,0)
	end
end)