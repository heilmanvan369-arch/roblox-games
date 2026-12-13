local timesRun = 0
local text = script.Parent.Display.SurfaceGui.TextLabel
local blade = script.Parent.Parent.Blade
local blendSound = blade.Sound
local onButton = script.Parent.OnButton
local offButton = script.Parent.OffButton
local running = false

function spinning()
	repeat
		blade.CFrame = blade.CFrame * CFrame.Angles(0,math.rad(50),0)
		blendSound:Play()
		wait()
	until not running
	blendSound:Stop()
end

function updateDisplay()
	text.Text = ""
	local tr = #tostring(timesRun)
	if tr < 6 then
		for i = 1, 6 - tr do
			text.Text = text.Text .. "0"
		end
	end
	text.Text = text.Text .. timesRun
end

onButton.ClickDetector.MouseClick:Connect(function()
	if not running then
		running = true
		spawn(spinning)
		onButton.CFrame = onButton.CFrame * CFrame.new(0, 0.04, 0)
		offButton.CFrame = offButton.CFrame * CFrame.new(0, -0.04, 0)
	end
end)

offButton.ClickDetector.MouseClick:Connect(function()
	if running then
		running = false
		timesRun = timesRun + 1
		updateDisplay()
		onButton.CFrame = onButton.CFrame * CFrame.new(0, -0.04, 0)
		offButton.CFrame = offButton.CFrame * CFrame.new(0, 0.04, 0)
	end
end)