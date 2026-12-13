function onTouched(hit)
game.Workspace.FAPanel.Alarm.Value = 1
game.Workspace.FAPanel.Zone.Value = 2
end

script.Parent.Touched:connect(onTouched)

function onTouched(hit)
script.Parent.Parent.BreakTool.Part.Transparency = 1
script.Parent.Parent.BreakTool.Part.CanCollide = false
script.Parent.Parent.BreakTool.Part2.Transparency = 1
script.Parent.Parent.BreakTool.Part2.CanCollide = false
script.Parent.Parent.BreakTool.PartP.Transparency = 0
script.Parent.Parent.BreakTool.PartP.CanCollide = true
script.Parent.Parent.BreakTool.Part2P.Transparency = 0
script.Parent.Parent.BreakTool.Part2P.CanCollide = true
if script.Parent.Parent.Glass.GlassBroken.Value == false then
wait(0.5)
script.Parent.Parent.BreakTool.Part.Transparency = 0
script.Parent.Parent.BreakTool.Part.CanCollide = true
script.Parent.Parent.BreakTool.Part2.Transparency = 0
script.Parent.Parent.BreakTool.Part2.CanCollide = true
script.Parent.Parent.BreakTool.PartP.Transparency = 1
script.Parent.Parent.BreakTool.PartP.CanCollide = false
script.Parent.Parent.BreakTool.Part2P.Transparency = 1
script.Parent.Parent.BreakTool.Part2P.CanCollide = false
wait(0.1)
script.Parent.Parent.BreakTool.Part.Transparency = 1
script.Parent.Parent.BreakTool.Part.CanCollide = false
script.Parent.Parent.BreakTool.Part2.Transparency = 1
script.Parent.Parent.BreakTool.Part2.CanCollide = false
script.Parent.Parent.BreakTool.PartP.Transparency = 0
script.Parent.Parent.BreakTool.PartP.CanCollide = true
script.Parent.Parent.BreakTool.Part2P.Transparency = 0
script.Parent.Parent.BreakTool.Part2P.CanCollide = true
script.Parent.Parent.Plate.GlassBreak:Play()
script.Parent.Parent.Glass.Glass0.Transparency = 1
script.Parent.Parent.Glass.Glass0.CanCollide = false
script.Parent.Parent.Glass.Glass1.Transparency = 0.8
script.Parent.Parent.Glass.Glass2.Transparency = 0.8
script.Parent.Parent.Glass.Glass3.Transparency = 0.8
script.Parent.Parent.Glass.Glass4.Transparency = 0.8
script.Parent.Parent.Glass.Glass5.Transparency = 0.8
script.Parent.Parent.Glass.Glass6.Transparency = 0.8
script.Parent.Parent.Glass.Glass7.Transparency = 0.8
script.Parent.Parent.Glass.Glass8.Transparency = 0.8
script.Parent.Parent.Glass.Glass9.Transparency = 0.8
script.Parent.Parent.Glass.Glass10.Transparency = 0.8
script.Parent.Parent.Glass.Glass11.Transparency = 0.8
script.Parent.Parent.Glass.Glass12.Transparency = 0.8
script.Parent.Parent.Glass.Glass13.Transparency = 0.8
script.Parent.Parent.Glass.Glass14.Transparency = 0.8
script.Parent.Parent.Glass.Glass15.Transparency = 0.8
script.Parent.Parent.Glass.Glass1.Anchored = false
script.Parent.Parent.Glass.Glass2.Anchored = false
script.Parent.Parent.Glass.Glass3.Anchored = false
script.Parent.Parent.Glass.Glass4.Anchored = false
script.Parent.Parent.Glass.Glass5.Anchored = false
script.Parent.Parent.Glass.Glass6.Anchored = false
script.Parent.Parent.Glass.Glass7.Anchored = false
script.Parent.Parent.Glass.Glass8.Anchored = false
script.Parent.Parent.Glass.Glass9.Anchored = false
script.Parent.Parent.Glass.Glass10.Anchored = false
script.Parent.Parent.Glass.Glass11.Anchored = false
script.Parent.Parent.Glass.Glass12.Anchored = false
script.Parent.Parent.Glass.Glass13.Anchored = false
script.Parent.Parent.Glass.Glass14.Anchored = false
script.Parent.Parent.Glass.Glass15.Anchored = false
script.Parent.Parent.Glass.GlassBroken.Value = true
elseif script.Parent.Parent.Glass.GlassBroken.Value == true then
wait(0.5)
end
wait(0.5)
script.Parent.Parent.Handle.Transparency = 1
script.Parent.Parent.Handle.Decal.Transparency = 1
script.Parent.Parent.Handle.CanCollide = false
script.Parent.Parent.Handle2.Transparency = 1
script.Parent.Parent.Handle2.Decal.Transparency = 1
script.Parent.Parent.Handle2.CanCollide = false
script.Parent.Parent.HandleP.Transparency = 0
script.Parent.Parent.HandleP.Decal.Transparency = 0
script.Parent.Parent.HandleP.CanCollide = true
script.Parent.Parent.Handle2P.Transparency = 0
script.Parent.Parent.Handle2P.Decal.Transparency = 0
script.Parent.Parent.Handle2P.CanCollide = true
wait(1)
script.Parent.Parent.BreakTool.Part.Transparency = 0
script.Parent.Parent.BreakTool.Part.CanCollide = true
script.Parent.Parent.BreakTool.Part2.Transparency = 0
script.Parent.Parent.BreakTool.Part2.CanCollide = true
script.Parent.Parent.BreakTool.PartP.Transparency = 1
script.Parent.Parent.BreakTool.PartP.CanCollide = false
script.Parent.Parent.BreakTool.Part2P.Transparency = 1
script.Parent.Parent.BreakTool.Part2P.CanCollide = false
script.Parent.Parent.Handle.Script.Disabled = true
end

script.Parent.Touched:connect(onTouched)