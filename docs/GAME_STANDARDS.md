# Game Design Standards & Common-Sense Filter

Permanent rulebook for every Roblox game in this repo (first target: **Minion Mayhem**).
Read it before you build, change or judge any gameplay system. It is a filter, not a feature list.

## 1. Identity
A realism-first, chaos-friendly PvP survival game with a persistent weapon-growing economy.
Target feel: something people would pay for on a console store.
**High-quality gameplay + believable physics + exaggerated fun + controlled chaos + satisfying progression.**
Not a military sim, not over-polished AAA. Keep funny ragdolls, goofy physics and emergent chaos when they make it more fun.

**Top rule: realism must make the game feel better, never make it harder.**
Bullets connect but aiming stays fun. Objects have weight but throwing never feels sluggish.
Parkour is physical but responsive. Looting is rewarding, never tedious. Crafting has real requirements but is never a second job.

## 2. Reference standards (learn WHY they work; never copy the game)
| Area | Benchmark | What "good" means here |
|---|---|---|
| Gunplay, gun HUD | Call of Duty | Distinct recoil, fire rate, reload and switch animations, punchy audio, hit markers, server-validated hits, readable ammo/weapon/reload HUD that never covers the screen |
| World interaction, ragdolls, NPCs | GTA V | Nothing floats. Every object sits on something, has mass and reacts when hit |
| Colors, rarity, collection | Steal an Egg / Grow an Egg | Bright, readable rarity colors. Valuable items recognizable at a glance. Colorful, not noisy |
| Throwing, parkour | Hello Neighbor | Thrown objects carry momentum, bounce, knock things over. Movement rewards skill without fighting the controls |
| Destruction | The Finals | Destruction changes the map and the fight (new sightlines, holes, cover lost). Modular pieces, capped physics |
| Crafting | Project Zomboid, leaning The Forest | Few, meaningful, understandable recipes. No hundreds-of-blocks building |
| Enemies, atmosphere | The Forest / Sons of the Forest | Enemies react to sound, damage and threats. Never stand still waiting to be shot |
| Muzzle flash | Sons of the Forest | Big, bright, lights the surroundings briefly, matches the weapon, never blinds the shooter |
| Vehicles | Battlefield 1 | Weight, acceleration, braking, suspension, damage. No floaty arcade turning unless on purpose |
| Looting | Fortnite | Instant rarity read, clear pickup feedback. Loot hides in real furniture (cabinets, drawers, couches, rugs, closets, cars), each type a bit different, with occasional goofy finds |

The finished game must feel like ONE game, not a pile of copies.

## 3. Physics & common-sense checklist (every system, before "done")
1. Gravity works. 2. Objects are grounded. 3. Collisions are correct. 4. Momentum is consistent.
5. Mass feels right. 6. Characters react to impacts. 7. Animation agrees with movement.
8. Can it be exploited? 9. Does it create fun surprises? 10. Is performance OK with a full server?

**Ragdolls:** react to the hit direction and force, fall naturally, no joint stretching, floating or snapping, recover or despawn on a timer. Never leave permanent physics bodies.
**Hit registration:** what the player sees hit is what the server counts. Server-authoritative damage, sane latency allowance, clear impact feedback. A bullet never just vanishes: every shot resolves to a hit, a surface impact, or max range.

## 4. Core loop
**FIGHT → LOOT → EARN → RETURN → PLANT → GROW → HARVEST → UPGRADE → DEFEND → RAID → REPEAT**
Two progressions that need each other:
- **Active (PvP):** matches give seeds and materials. Different modes give different seeds, so no single mode is "the" grind.
- **Passive (farm):** farms grow weapons and parts that improve or diversify PvP loadouts.

## 5. Weapon-growing farm
- Every player owns a plot: plant seeds, grow guns, parts, attachments, ammo, explosives; harvest; upgrade stations (speed, capacity, rarer seeds); decorate; defend.
- Growth stages are visible: **Seed → Sprout → Developing → Mature → Harvestable**. Rare weapons look and harvest differently.
- Growth is **timestamp math** (plantedAt + duration), never a running simulation. 20 minutes away = 20 minutes grown.
- Rarity tiers, resource sinks and upgrade paths. A steady-play path to good items; luck is a bonus, not the only route.

## 6. Farm protection (mandatory)
- **First 10 completed matches = full protection.** Nothing on the farm can be stolen. Counter is saved server-side and never resets on leave/rejoin. A completed match = entered and finished, win or lose.
- After 10: raidable, but defenses exist (laser doors, turrets, cameras, traps, reinforced doors, barriers, alarms). Every defense has a cost and a weakness. No farm is unraidable.
- **Never steal from an offline player.** Owner disconnects → farm locks instantly. Raids only while the owner is in the server, and the owner gets loud, clear alerts.
- **Loss limits:** cap what one raid can take, a protected vault slot, recovery chances. One bad raid must never wipe weeks of progress.

## 7. Lobby & architecture
- Lobby holds ~30-40 players, each with a plot. Flow: spawn → see farm → visit others → harvest → manage inventory → upgrade defenses → walk into a mode portal → match → back to lobby → get rewards.
- Prefer **persistent lobby + separate reserved match servers** (Minion Mayhem already does this). Farms live in saved data, not in the match server.
- Performance is a design requirement: server-authoritative inventory, batched/throttled saves with UpdateAsync and session locks, StreamingEnabled, object pooling, distance-based effects, capped active physics, simplified far-away farms, throttled turret/NPC logic.
- Raising MaxPlayers never fixes performance on its own.

## 8. Retention
Daily rewards, growth milestones, rare seeds, rotating challenges, farm upgrades, collections, seasonal sets, achievements, raid leaderboards, farm visits.
AFK growth is capped and never makes PvP pointless; rare rewards need active play. Never punish breaks.

## 9. Quality gate (ask before building)
Does it improve play? Fit the identity? Create a real decision? Work with existing systems? Physically believable? Fun? Understandable? Performant? Exploit-resistant? Unnecessary complexity?

**Never:** add features just because another game has them, overcomplicate basics, grind for its own sake, bury things in menus, ship floating objects or broken physics, allow progression exploits, allow offline stealing, break working PvP, create duplicate/conflicting systems, call placeholders complete, or claim something works without testing it.

**Workflow:** inspect existing code (Graphify first) → map dependencies and risks → smallest reliable change → test alone, with other systems, multiplayer, edge cases, disconnect/reconnect, performance, exploits → fix → document what actually exists.
Make the existing game feel excellent before adding more features. A few great connected systems beat many unfinished ones.
