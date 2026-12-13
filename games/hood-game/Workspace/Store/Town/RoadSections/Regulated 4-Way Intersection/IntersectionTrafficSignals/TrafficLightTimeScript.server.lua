local lightTime = script.Parent.LightTime
local totalLightTime = 15

while wait(1) do
	lightTime.Value = lightTime.Value - 1
	if lightTime.Value <= 0 then
		wait(1)
		lightTime.Value = totalLightTime
	end
end