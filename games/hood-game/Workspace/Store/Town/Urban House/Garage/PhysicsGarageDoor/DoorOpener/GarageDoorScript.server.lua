local button = script.Parent.Interactive
local door = script.Parent.Parent.Door
local doorOpen = false
local laser = script.Parent.Parent.Laser
local originalPos = door.Base.CFrame
local sound = door.Base.Sound
local closing = false

door.Base.BodyGyro.cframe = door.Base.CFrame * CFrame.Angles(math.rad(-5), 0, 0)

laser.Touched:connect(function()
	if doorOpen == false then
		door.Base.BodyGyro.cframe = door.Base.CFrame
		if sound.IsPlaying and closing then
			closing = false
			sound:Stop()
			sound.TimePosition = 4
			sound:Play()
		end
	end
end)

button.ClickDetector.MouseClick:Connect(function()
	button.CFrame = button.CFrame * CFrame.new(0, 0, 0.02)
	wait()
	button.CFrame = button.CFrame * CFrame.new(0, 0, -0.02)
	if doorOpen == false then
		doorOpen = true
		door.Base.BodyGyro.cframe = originalPos * CFrame.Angles(math.rad(85), 0, 0)
		closing = false
		sound:Play()
	else
		doorOpen = false
		door.Base.BodyGyro.cframe = originalPos * CFrame.Angles(math.rad(-5), 0, 0)
		closing = true
		sound:Play()
	end
end)