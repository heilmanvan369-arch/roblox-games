# roblox-games

Roblox scripts for all of Van's games and the shared engine they use.
Synced with Roblox Studio through Rojo and indexed by Graphify, so the Roblox script agent can see how every script connects before changing anything.

## Layout
- `games/hood-game/`: Hood Game / Pizzaria Madness, pulled from `hood is real %100 ya yayayaya.rbxl` (Oct 29 build). Folders mirror Studio (ServerScriptService, StarterPlayer, ReplicatedStorage...). `Workspace/` holds scripts inside map models (doors, sinks, traffic lights), kept for reference. Unused props in ServerStorage and exact duplicate free-model scripts were left out.
- `games/minion-mayhem/src/`: Minion Mayhem chaos-upgrade source (Stage 11). `patch.py` builds these into the place file.
- `games/minion-mayhem/base/`: the base kits Minion Mayhem started from.
- `src/shared/Engine/`: the shared engine (physics, destruction, ragdoll, fighting, gunplay, first-person camera). Every game uses it.
- `src/server/`: server scripts (ServerScriptService).
- `src/client/`: client scripts (StarterPlayerScripts).
- `default.project.json`: tells Rojo where each folder goes in Studio.

## Syncing with Studio
Minion Mayhem farm work: open the Minion Mayhem place in Studio, run `rojo serve games/minion-mayhem/farm.project.json`, then Connect. It only syncs FarmData, RewardsConfig, FarmYard and PlayRewards and leaves the rest of the place alone.

Whole repo (shared engine):
1. Install Rojo (Aftman, or the Rojo plugin in Studio).
2. Run `rojo serve` in this folder.
3. In Studio, open the Rojo plugin and click Connect.

## Rules for the script agent
1. Before writing or changing a script, ask Graphify what already exists and what calls it.
2. Before changing anything in `src/shared/Engine`, check its impact. Other games depend on it.
3. Put reusable systems in the engine and game-specific code in that game's folder.

## Engine candidates
These kits already exist in both games and are the first things to move into `src/shared/Engine`:
BreakKit (destruction), RagdollKit / RagdollServer / RagdollClient (ragdoll), CleanLook (lighting/visuals), StoreBuilder (store maps).
Minion Mayhem also has Destruct, Fight, Fire, Climb and MinionGrab, which fit the engine's fighting, gunplay and physics goals.
