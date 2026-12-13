local fanOn = false
local light = script.Parent.FanLight
local switch = script.Parent.FanSwitch
local sound = script.Parent.Fan.FanSound

switch.ClickDetector.MouseClick:Connect(function()
	if fanOn then
		fanOn = false
		sound:Stop()
		light.BrickColor = BrickColor.new("Black")
		light.Material = Enum.Material.SmoothPlastic
		switch.CFrame = switch.CFrame * CFrame.Angles(math.rad(-30), 0 ,0)
	else
		fanOn = true
		sound:Play()
		light.BrickColor = BrickColor.new("Cocoa")
		light.Material = Enum.Material.Neon
		switch.CFrame = switch.CFrame * CFrame.Angles(math.rad(30), 0, 0)
	end
end)