local button = script.Parent.Interactive
local doorOpen = script.Parent.Parent.Parent.DoorOpen
local changingState = false
local doorOpen = script.Parent.Parent.Parent.DoorOpen
local running = script.Parent.Parent.Parent.Running
local justRun = script.Parent.Parent.Parent.JustRun
local sound = script.Parent.Parent.Interactive.DishwasherSound

button.ClickDetector.MouseClick:Connect(function()
	if doorOpen.Value == false and running.Value == false then
		running.Value = true
		justRun.Value = true
		sound:Play()
		script.Parent.Light.Material = Enum.Material.Neon
	else
		running.Value = false
		sound:Stop()
		script.Parent.Light.Material = Enum.Material.SmoothPlastic
	end
end)