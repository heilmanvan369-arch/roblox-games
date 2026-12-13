# Rebuilds MinionMayhem.rbxlx from the .lua files. Run: python3 place/build_place.py (from roblox-kit/)
import itertools
ref = itertools.count(1)
def src(path): return open(path).read().replace(']]>', ']]]]><![CDATA[>')
def script(cls, name, path=None, code=None):
    code = code if code is not None else src(path)
    return f'<Item class="{cls}" referent="RBX{next(ref):08X}"><Properties><string name="Name">{name}</string><ProtectedString name="Source"><![CDATA[{code}]]></ProtectedString></Properties></Item>'
def container(cls, children, name=None, props=""):
    n = f'<string name="Name">{name}</string>' if name else ''
    return f'<Item class="{cls}" referent="RBX{next(ref):08X}"><Properties>{n}{props}</Properties>{"".join(children)}</Item>'
look = '-- Night-time horror lighting. Swap "NightTerror" for CleanDay, GoldenHour, Pastel, NightNeon, Cozy or Spooky.\nrequire(game.ReplicatedStorage:WaitForChild("CleanLook")).Light("NightTerror")\n'
xml = '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" version="4">' + ''.join([
  container("Workspace", [], "Workspace"),
  container("Lighting", [], "Lighting", '<token name="Technology">4</token>'),
  container("ReplicatedStorage", [
    script("ModuleScript","RagdollKit","RagdollKit.lua"),
    script("ModuleScript","BreakKit","minion-store/BreakKit.lua"),
    script("ModuleScript","StoreBuilder","minion-store/StoreBuilder.lua"),
    script("ModuleScript","CleanLook","CleanLook.lua"),
  ], "ReplicatedStorage"),
  container("ServerScriptService", [
    script("Script","RagdollServer","RagdollServer.server.lua"),
    script("Script","MinionGame","minion-store/MinionGame.server.lua"),
    script("Script","StoreLighting",code=look),
  ], "ServerScriptService"),
  container("StarterPlayer", [
    container("StarterPlayerScripts", [script("LocalScript","MinionClient","minion-store/MinionClient.client.lua")], "StarterPlayerScripts"),
    container("StarterCharacterScripts", [script("LocalScript","RagdollClient","RagdollClient.client.lua")], "StarterCharacterScripts"),
  ], "StarterPlayer"),
]) + '</roblox>'
open('place/MinionMayhem.rbxlx','w').write(xml)
print("built place/MinionMayhem.rbxlx")
