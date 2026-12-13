local lightTime = script.Parent.Parent.Parent.LightTime
local traffic  =script.Parent.Parent.TrafficRunning
local waiting = false
local running = false

lightTime.Changed:connect(function()
	if lightTime.Value >= 10 and waiting and not running and not traffic.Value then
		running = true
		repeat
			if lightTime.Value > 10 then
				script.Parent.WalkA.SurfaceGui.Enabled = true
				script.Parent.WalkB.SurfaceGui.Enabled = true
				script.Parent.StayA.SurfaceGui.Enabled = false
				script.Parent.StayB.SurfaceGui.Enabled = false
				wait(1)
			else
				script.Parent.WalkA.SurfaceGui.Enabled = false
				script.Parent.WalkB.SurfaceGui.Enabled = false
				script.Parent.StayA.SurfaceGui.Enabled = true
				script.Parent.StayB.SurfaceGui.Enabled = true
				wait(0.5)
				script.Parent.StayA.SurfaceGui.Enabled = false
				script.Parent.StayB.SurfaceGui.Enabled = false
				wait(0.5)
			end
		until lightTime.Value <= 2
		script.Parent.StayA.SurfaceGui.Enabled = true
		script.Parent.StayB.SurfaceGui.Enabled = true
		running = false
		waiting = false
	end
end)

for i, v in pairs(script.Parent:GetChildren()) do
	if v:FindFirstChild("ClickDetector") then
		v.ClickDetector.MouseClick:Connect(function()
			v.CFrame = v.CFrame * CFrame.new(0.025,0,0)
			wait(0.1)
			v.CFrame = v.CFrame * CFrame.new(-0.025,0,0)
			if running == false then
				waiting = true
			end
		end)
	end
end