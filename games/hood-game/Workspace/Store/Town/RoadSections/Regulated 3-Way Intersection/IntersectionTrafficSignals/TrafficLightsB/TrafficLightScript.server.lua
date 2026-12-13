local traffic = script.Parent.TrafficRunning
local lightTime = script.Parent.Parent.LightTime

function CheckChildren(obj)
	for i, v in pairs(obj:GetChildren()) do
		if v.Name == "GreenLight" and lightTime.Value > 6 and traffic.Value == true then
			v.Transparency = 0
			v.SpotLight.Enabled = true
		elseif v.Name == "OrangeLight" and lightTime.Value <= 6  and lightTime.Value > 0 and traffic.Value == true then
			v.Transparency = 0
			v.SpotLight.Enabled = true
		elseif v.Name == "RedLight" and (traffic.Value == false or lightTime.Value <= 0) then
			v.Transparency = 0
			v.SpotLight.Enabled = true
		elseif v:FindFirstChild("SpotLight") then
			v.Transparency = 0.8
			v.SpotLight.Enabled = false
		end
		CheckChildren(v)
	end
end


lightTime.Changed:connect(function()
	if lightTime.Value == 0 then
		if traffic.Value == true then
			traffic.Value = false
		else
			traffic.Value = true
		end
	end
	CheckChildren(script.Parent)
end)