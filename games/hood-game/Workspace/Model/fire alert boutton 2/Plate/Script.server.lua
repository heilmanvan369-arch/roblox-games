function Reset()
script.Parent.Parent.Handle.Transparency = 0
script.Parent.Parent.Handle.Script.Disabled = false
script.Parent.Parent.Handle.Decal.Transparency = 0
script.Parent.Parent.Handle.CanCollide = true
script.Parent.Parent.Handle2.Transparency = 0
script.Parent.Parent.Handle2.Decal.Transparency = 0
script.Parent.Parent.Handle2.CanCollide = true
script.Parent.Parent.HandleP.Transparency = 1
script.Parent.Parent.HandleP.Decal.Transparency = 1
script.Parent.Parent.HandleP.CanCollide = false
script.Parent.Parent.Handle2P.Transparency = 1
script.Parent.Parent.Handle2P.Decal.Transparency = 1
script.Parent.Parent.Handle2P.CanCollide = false
end

game.Workspace.VFAPanel.Reset.ClickDetector.MouseClick:connect(Reset)