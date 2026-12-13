----- Variables -----

local hotWater = 1
local coldWater = 1
local waterTemp = nil
local p = script.Parent

-- Water and sounds --
local water = p.Water.Mesh
local drainSound = p.Water.WaterDrainSound
local bathSound = p.Tap.BathSound
local showerSound = p.ShowerHead.Spout.ShowerSound

-- Important parts --
local faucet = p.Faucet
local faucetParticles = p.Tap.ParticleEmitter
local showerHead = p.ShowerHead.Spout.ParticleEmitter
local bathPlug = p.Plug
local showerPlug = p.ShowerPlug

----- Handle position handler -----

-- Cold water
faucet.ColdWaterSet.Interactive.ClickDetector.MouseClick:Connect(function()
	faucet.Handle:SetPrimaryPartCFrame(faucet.HandleBase.CFrame * CFrame.Angles(math.rad(-30),0,0))
	p.ColdOn.Value = true
	p.HotOn.Value = false
end)

-- Warm water
faucet.WarmWaterSet.Interactive.ClickDetector.MouseClick:Connect(function()
	faucet.Handle:SetPrimaryPartCFrame(faucet.HandleBase.CFrame * CFrame.Angles(math.rad(-90),0,0))
	p.HotOn.Value = true
	p.ColdOn.Value = true
end)

-- Hot water
faucet.HotWaterSet.Interactive.ClickDetector.MouseClick:Connect(function()
	faucet.Handle:SetPrimaryPartCFrame(faucet.HandleBase.CFrame * CFrame.Angles(math.rad(-150),0,0))
	p.HotOn.Value = true
	p.ColdOn.Value = false
end)

-- Water off
faucet.WaterOffSet.Interactive.ClickDetector.MouseClick:Connect(function()
	faucet.Handle:SetPrimaryPartCFrame(faucet.HandleBase.CFrame)
	p.HotOn.Value = false
	p.ColdOn.Value = false
end)

----- Bath plug handler -----

bathPlug.Interactive.ClickDetector.MouseClick:Connect(function()
	if p.Plugged.Value == false then
		p.Plugged.Value = true
		bathPlug.Plug.CFrame = bathPlug.Plug.CFrame * CFrame.new(0,-0.08,0)
	else
		p.Plugged.Value = false
		bathPlug.Plug.CFrame = bathPlug.Plug.CFrame * CFrame.new(0,0.08,0)
	end
end)

----- Shower plug handler -----

showerPlug.Interactive.ClickDetector.MouseClick:Connect(function()
	if p.ShowerMode.Value == false then
		p.ShowerMode.Value = true
		showerPlug.Interactive.CFrame = showerPlug.Interactive.CFrame * CFrame.new(0,0.08,0)
		showerPlug.Part.CFrame = showerPlug.Part.CFrame * CFrame.new(0,0.08,0)
	else
		p.ShowerMode.Value = false
		showerPlug.Interactive.CFrame = showerPlug.Interactive.CFrame * CFrame.new(0,-0.08,0)
		showerPlug.Part.CFrame = showerPlug.Part.CFrame * CFrame.new(0,-0.08,0)
	end
end)

----- Water particle handler -----

function waterOutput()
	if script.Parent.ColdOn.Value == false and script.Parent.HotOn.Value == false then
		faucetParticles.Enabled = false
		showerHead.Enabled = false
		bathSound:Stop()
		showerSound:Stop()
	elseif script.Parent.ShowerMode.Value == false then
		faucetParticles.Enabled = true
		showerHead.Enabled = false
		bathSound:Play()
		showerSound:Stop()
	else
		faucetParticles.Enabled = false
		showerHead.Enabled = true
		bathSound:Stop()
		showerSound:Play()
	end
end

script.Parent.ColdOn.Changed:connect(function()
	waterOutput()
end)

script.Parent.HotOn.Changed:connect(function()
	waterOutput()
end)

script.Parent.ShowerMode.Changed:connect(function()
	waterOutput()
end)

----- Bath water level and temp handler -----

while true do
	if script.Parent.HotOn.Value == true and script.Parent.ColdOn.Value == true and script.Parent.Plugged.Value == true and water.Scale.Y <= 2.5 then -- if BOTH ON and PLUGGED
		water.Scale = water.Scale + Vector3.new(0,0.01,0)
		water.Offset = Vector3.new(0,water.Scale.Y/2,0)
		hotWater = hotWater + 1
		coldWater = coldWater + 1
		drainSound:Stop()
	elseif (script.Parent.HotOn.Value == true or script.Parent.ColdOn.Value == true) and script.Parent.Plugged.Value == true and water.Scale.Y <= 2.5 then -- if ON and PLUGGED
		water.Scale = water.Scale + Vector3.new(0,0.01,0)
		water.Offset = Vector3.new(0,water.Scale.Y/2,0)
		if script.Parent.HotOn.Value == true then
			hotWater = hotWater + 1
		else
			coldWater = coldWater + 1
		end
		drainSound:Stop()
	elseif (script.Parent.HotOn.Value == true or script.Parent.ColdOn.Value == true) and script.Parent.Plugged.Value == false and water.Scale.Y <= 2.5 then -- if ON and NOT PLUGGED
		if script.Parent.HotOn.Value == true then
			coldWater = coldWater - 1
		else
			hotWater = hotWater - 1
		end
		drainSound:Stop()
	elseif (script.Parent.HotOn.Value == false and script.Parent.ColdOn.Value == false) and script.Parent.Plugged.Value == false and water.Scale.Y > 0 then -- if NOT ON and NOT PLUGGED
		water.Scale = water.Scale + Vector3.new(0,-0.01,0)
		water.Offset = Vector3.new(0,water.Scale.Y/2,0)
		coldWater = coldWater - 1
		hotWater = hotWater - 1
		drainSound:Play()
	end

	if coldWater < 1 then
		coldWater = 1
	end
	if hotWater < 1 then
		hotWater = 1
	end

	waterTemp = hotWater/coldWater

	if waterTemp > 1 then
		water.Parent.SteamEmitter.Enabled = true
	else
		water.Parent.SteamEmitter.Enabled = false
	end
	wait(0.1)

	if water.Scale.Y <= 0 then
		drainSound:Stop()
	end

	if (script.Parent.ColdOn.Value == true or script.Parent.HotOn.Value == true) and script.Parent.ShowerMode.Value == false then
		script.Parent.Splash.ParticleEmitter.Enabled = true
	else
		script.Parent.Splash.ParticleEmitter.Enabled = false
	end
end