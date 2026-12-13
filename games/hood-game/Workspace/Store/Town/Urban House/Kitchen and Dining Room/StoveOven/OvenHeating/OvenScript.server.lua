local interactive = script.Parent.Interactive
local ovenOn = false
local button = script.Parent.Button

interactive.ClickDetector.MouseClick:Connect(function()
	if ovenOn == true then
		ovenOn = false
		button.BrickColor = BrickColor.new("Cocoa")
		button.Material = Enum.Material.SmoothPlastic
		for i, v in pairs(script.Parent.HeatingElements:GetChildren()) do
			v.BrickColor = BrickColor.new("Black")
			v.Material = Enum.Material.Plastic
		end
	else
		ovenOn = true
		button.BrickColor = BrickColor.new("Maroon")
		button.Material = Enum.Material.Neon
		for i, v in pairs(script.Parent.HeatingElements:GetChildren()) do
			v.BrickColor = BrickColor.new("Cocoa")
			v.Material = Enum.Material.Neon
		end
	end
end)