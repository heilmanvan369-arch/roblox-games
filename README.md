# roblox-games

Roblox scripts for all of Van's games and the shared engine they use.
Synced with Roblox Studio through Rojo and indexed by Graphify, so the Roblox script agent can see how every script connects before changing anything.

## Layout
- `src/shared/Engine/`: the shared engine (physics, destruction, ragdoll, fighting, gunplay, first-person camera). Every game uses it.
- `src/server/`: server scripts (ServerScriptService).
- `src/client/`: client scripts (StarterPlayerScripts).
- `default.project.json`: tells Rojo where each folder goes in Studio.

## Syncing with Studio
1. Install Rojo (Aftman, or the Rojo plugin in Studio).
2. Run `rojo serve` in this folder.
3. In Studio, open the Rojo plugin and click Connect.

## Rules for the script agent
1. Before writing or changing a script, ask Graphify what already exists and what calls it.
2. Before changing anything in `src/shared/Engine`, check its impact. Other games depend on it.
3. Put reusable systems in the engine and game-specific code in that game's folder.
