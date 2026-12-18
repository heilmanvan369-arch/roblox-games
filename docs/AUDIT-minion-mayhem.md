# Minion Mayhem audit against GAME_STANDARDS.md
Dec 17, 2026. Read from the code in this repo; nothing here was playtested in Studio yet.

## Already strong (keep, build on it)
| Standard | What exists | Where |
|---|---|---|
| Lobby + separate match servers | Lab-tower lobby (up to 100), seated group teleports to a reserved match server, back to lobby after | `src/LobbyServer.server.lua`, `src/ChaosMatch.lua` (TeleportAsync) |
| Matches counter (needed for 10-match protection) | `matches` is saved per player and +1 when a match ends | `src/PlayRewards.server.lua` (phase "Ended") |
| Server-authoritative guns | Server checks tool, fire-rate gap, ammo, reload, then raycasts from the head | `base/MinionGame.lua` `shoot()` |
| Honest melee hits | Client says what its marker is on; server checks reach (12 studs) and that the point is really on that part | `src/Fight.server.lua` |
| Destruction that changes the map | Walls cut into cells with material health; bullets lose penetration per wall | `src/Destruct.lua` |
| Ragdolls that recover | RagdollKit with dials, get-up timer, death ragdoll | `base/RagdollKit.lua`, `base/RagdollServer.lua` |
| Furniture looting | Cushion stashes, bats in pillows and mattresses, nail-bat crafting | `src/Stash.server.lua` |
| Muzzle flash | Neon flash ball at the muzzle | `base/MinionClient.lua` |
| Daily return hooks | Lucky Block spins, daily streaks, quests, skins | `src/PlayRewards.server.lua` |

## Gaps, ranked by risk
1. **Saves can overwrite each other between lobby and match servers (must fix before farms).** `save()` uses `SetAsync` on leave with no session lock. On teleport, the next server can load before the last one finished saving, then later save stale data on top. With farms, that means lost or duplicated weapons. Fix: `UpdateAsync` + a session lock (or ProfileStore), periodic throttled autosave, and an end-of-match result handed over safely.
2. **"I hit him but it didn't count."** The server re-rolls spread randomly and raycasts against current server positions, so the client's tracer and the server's hit can disagree, with no latency allowance. Fix: client sends its shot seed/direction, server validates it (angle cap, fire rate, line of sight) and rewinds target positions by a capped ping window.
3. **No farm, seeds, growth, raids or defenses yet.** Everything in sections 5-6 of the standards is new.
4. **Match counting rule.** `matches` +1 goes to everyone in the server at "Ended", including people who joined late. Standard says entered AND finished. Track who was in from the start.
5. **Two gun systems.** Minion Mayhem has 5 kinds (SMG, Shotgun, AR, Rifle, Rocket); Hood Game has the richer 24-gun `Weapons` table with recoil, ADS spread and attachments. Grown weapons should use ONE table, not a third.
6. **Muzzle flash** is a small neon ball: no light on surroundings, not weapon-specific. Easy win toward the Sons of the Forest look.
7. **Place IDs are still 0** in `ChaosConfig` (`MATCH_PLACE_ID`, `LOBBY_PLACE_ID`), so the lobby → match → lobby trip only works once both places are published and filled in.

## Recommended build order (smallest reliable steps)
1. ✅ **Safe saving** (gap 1), done Dec 18. Nothing else is safe to build on until this is done.
2. ✅ (data, rules, plant/harvest, and 40 walkable lobby plots with growing guns done Dec 18) **Farm data + timestamp growth.** One `FarmData` module: plots, seeds, `plantedAt`, stage from time. Lobby shows plots; no stealing yet.
3. **Seeds from matches.** Each mode drops different seed types on match end, granted by the server.
4. **Protection rules.** Count only completed matches; protection until 10; offline = locked; raid caps and a vault slot.
5. **Raids + defenses.** Online-only raids with owner alerts, then defenses one at a time.
6. **Gunplay polish** (gaps 2, 5, 6) can run alongside steps 2-4 because it touches different files.

Each step gets tested in Studio (two-player local server, leave/rejoin, teleport round trip) before the next.
