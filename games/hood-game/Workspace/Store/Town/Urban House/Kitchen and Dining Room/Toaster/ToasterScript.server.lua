local handle = script.Parent.Interactive
local toasterOn = false
local downSound = script.Parent.Interactive.Down
local upSound = script.Parent.Interactive.Up

handle.ClickDetector.MouseClick:Connect(function()
	if toasterOn == false then
		downSound.TimePosition = 0.4
		downSound:Play()
		toasterOn = true
		for i = 1, 4 do
			script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.new(0,-0.1,0)
			wait()
		end
		local toast = {}
		for i, v in pairs(script.Parent:GetChildren()) do
			if v.Name == "Bread" then
				local newToast = v:Clone()
				newToast.Parent = script.Parent
				newToast.Name = "Toast"
				newToast.Anchored = false
				newToast.CanCollide = true
				newToast.Transparency = 0
				table.insert(toast, newToast)
			end
		end
		wait(10)
		upSound:Play()
		for i = 1, #toast do
			toast[i].CFrame = toast[i].CFrame * CFrame.new(0, 0, -0.05)
			toast[i].Velocity = Vector3.new(0, 50, 0)
			toast[i].RotVelocity = Vector3.new(math.random(8,20),math.random(8,20),math.random(8,20))
			game.Debris:AddItem(toast[i],30)
		end
		for i = 1, 2 do
			script.Parent.Interactive.CFrame = script.Parent.Interactive.CFrame * CFrame.new(0,0.2,0)
			wait()
		end
		toasterOn = false
	end
end)