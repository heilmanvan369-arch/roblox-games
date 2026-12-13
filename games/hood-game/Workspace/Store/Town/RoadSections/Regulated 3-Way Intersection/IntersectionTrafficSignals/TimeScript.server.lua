local lightTime = script.Parent.LightTime
local totalLightTime = 15

while true do
	lightTime.Value = lightTime.Value - 1
	if lightTime.Value <= 0 then
		wait(1)
		lightTime.Value = totalLightTime
	end
	wait(1)
end