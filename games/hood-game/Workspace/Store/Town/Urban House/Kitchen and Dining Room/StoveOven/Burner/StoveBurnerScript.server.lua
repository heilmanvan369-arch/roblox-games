local handle = script.Parent.Interactive
local burnerOn = false
local knob = script.Parent.Knob
local burner = script.Parent.Burner
local clickSound = script.Parent.Interactive.Click

handle.ClickDetector.MouseClick:Connect(function(player, part)
	if burnerOn == true then
		burnerOn = false
		knob.CFrame = knob.CFrame * CFrame.Angles(0,math.rad(90),0)
		burner.BrickColor = BrickColor.new("Black")
	else
		burnerOn = true
		knob.CFrame = knob.CFrame * CFrame.Angles(0,math.rad(90),0)
		burner.BrickColor = BrickColor.new("Cocoa")
	end
end)