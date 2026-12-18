# GemHunt: Ricochet — AGENTS.md

## Project direction

GemHunt: Ricochet rebuilds the original GemHunt as a polished top-down 2D arcade game for Ken and his family. The primary experience is two people playing together on one Windows PC with two controllers and one shared screen.

Keep the original loop recognizable: collect gold, dodge tanks and shots, use portals and shields, and clear a series of arenas with shared lives and a shared goal. Power gems, the teamwork bonus, and shots that ricochet back into tanks give the game its personality. Keep the controls simple, the action easy to read, and rematches quick.

The game is a twenty-arena run across four worlds with a playable finale: **Neon Foundry** (1-5, the original arena), **Frozen Circuit** (6-10, ice and crystal banks), **Molten Core** (11-15, lava, moving plates and vents) and **Quantum Fortress** (16-20, phase gates, shifting walls and elite tanks). Each world carries its own palette, hazard set and enemy behaviour. Clearing an arena unlocks the next; clearing the last arena of a world unlocks the next world. A title screen and arena-select screen let players replay any unlocked arena, and per-arena records are saved locally.

Treat exact arena layouts, difficulty curves, and effect timings as playtest decisions. Keep world data in `arena_layouts.gd` and per-arena behaviour easy to find.

Game over retries the current arena with the selected difficulty's fresh loadout. Brief illustrated cards introduce mechanics as players encounter them. Player-shot tank stuns drop a collectible two-point reward once per tank per arena. Shifting walls can intentionally trap runners: show the open passage and a closing warning clearly. Keep gameplay, difficulty and independent music/effects volume accessible to controllers, and preserve the shared unlock frontier and existing records.

## Working with Ken

- Follow Ken's current request and the latest decisions he has approved. Use the original game and mockups as references for feel, rules, and visual intent. Use the README for the current setup and run instructions.
- At the start of a task, check the working tree and read the relevant files. Preserve work already in progress. For a change that spans several parts of the game, start with a short plan and choose the smallest playable change that answers the question.
- Raise material choices about gameplay, controls, saved scores, or project scope before settling them. Make routine implementation decisions and carry the work through verification. If an idea adds complexity or weakens the game, explain the player-facing trade-off and suggest a simpler option.
- Ken reviews the game by playing it. Describe what he will see, what he can try, and what still needs his judgment. Use sub-agents or independent model reviews only when Ken explicitly requests them.

## Technical and visual direction

- Use Godot 4 Standard and GDScript. Document the tested engine version and native Windows launch instructions in the README. Keep the project easy to open from the existing Git checkout.
- Prefer Godot's built-in nodes and scenes. Keep input, gameplay rules, and presentation separate where it helps make the game easy to tune. Keep level and difficulty settings easy to find. Favor small, readable changes and add dependencies only for a concrete need.
- Use the full display for the arena, with a thin boundary and compact HUD. Keep both players visible. Give players, power gems, wall types, and hazards distinct shapes and clear feedback. Use lighting, effects, and sound to help players read the action.
- Bind each local player to the controller that joined for that slot. Keep player input independent even when two pads are the same model. Preserve working controls and local scores/settings as the game evolves.
- Keep source assets and their Godot UID sidecars in Git where applicable. Ignore generated caches such as `.godot/`. Track source and license information for third-party assets.

## Verification and handoff

- Run the Godot import check and focused checks for the behavior that changed. Review your diff before handing it off. Scale verification to the risk and use a focused regression check when existing checks would miss a meaningful failure.
- Verify display and physical controller behavior in a native Windows playtest. If Ken needs to do that check, give him the exact launch steps and the expected result. Report automated checks, hands-on results, and any open verification separately.
- Use focused commits when committing work. Record durable decisions and updated launch instructions in the relevant existing docs. Finish with what changed, what you verified, and the next useful playtest or decision.

## First milestone

Set up the project and make a small fullscreen-capable controller test. Press **A** on each connected pad to join. Each left stick should move only its own orange or blue marker, including when both sticks move at once. Pressing **A** again should flash only that player's shield. Once this works on Ken's PC, build the first playable arena.
