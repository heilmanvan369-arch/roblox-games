local handle = script.Parent.Interactive
local doorOpen = script.Parent.Parent.DoorOpen
local changingState = false
local topRack = script.Parent.Parent.TopRackOpen
local bottomRack = script.Parent.Parent.BottomRackOpen
local running = script.Parent.Parent.Running
local justRun = script.Parent.Parent.JustRun
local steam = script.Parent.Parent.Steam.ParticleEmitter
local sound = script.Parent.Interactive.DishwasherSound

function reduceSteam()
	steam.Rate = 50
	repeat
		steam.Rate = steam.Rate - 1
		wait(0.1)
	until steam.Rate <= 0
	justRun.Value = false
end

handle.ClickDetector.MouseClick:Connect(function()
	if doorOpen.Value == true and changingState == false and topRack.Value == false and bottomRack.Value == false then
		doorOpen.Value = false
		changingState = true
		for i = 1, 18 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(math.rad(5), 0,0))
			wait()
		end
		changingState = false
	elseif doorOpen.Value == false and changingState == false and running.Value == false then
		changingState = true
		if justRun.Value == true then
			spawn(reduceSteam)
		end
		for i = 1, 18 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(math.rad(-5), 0,0))
			wait()
		end
		steam.Rate = 0
		changingState = false
		doorOpen.Value = true
	end
end)