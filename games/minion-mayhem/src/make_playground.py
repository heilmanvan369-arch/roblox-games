# Builds MinionMayhem-Playground.rbxlx from the freshly built MinionMayhem-Playtest.rbxlx:
# same place, same systems; the match loop is swapped for the playground (src/Playground.server.lua).
# Run after: python src/patch.py update MinionMayhem-Playtest.rbxlx
import sys
src = open('MinionMayhem-Playtest.rbxlx', encoding='utf8').read()
line = 'require(script.Parent:WaitForChild("ChaosMatch")).Run(Core)'
assert src.count(line) == 1, src.count(line)
pg = open('src/Playground.server.lua', encoding='utf8').read()
from xml.sax.saxutils import escape
pg = escape(pg)  # the place file stores script source as escaped XML text
src = src.replace(line, pg)
# people dummies: their wander/flee brain idles while they carry the Dummy attribute
old = '\t\t\ttask.wait(0.3)\n\t\t\tif human:GetAttribute("Ragdolled") then\n'
assert src.count(old) == 1, src.count(old)
src = src.replace(old, '\t\t\ttask.wait(0.3)\n\t\t\tif human:GetAttribute("Dummy") then\n\t\t\t\tcontinue\n\t\t\tend\n\t\t\tif human:GetAttribute("Ragdolled") then\n')
out = sys.argv[1] if len(sys.argv) > 1 else 'MinionMayhem-Playground.rbxlx'
open(out, 'w', encoding='utf8', newline='\n').write(src)
print('playground built', out)
