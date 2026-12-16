# GemHunt: Ricochet

The fullscreen game supports **one or two players** and starts at **Level 1**. Clear ten arenas, including **Portal Circuit** at Level 5. Each arena has a 10-point target. A run starts with six lives, shared in co-op.

## Launch on Windows

Tested with **Godot 4.7.2 Standard (Windows x86_64)**. The portable build is installed under `%LOCALAPPDATA%\Godot\4.7.2` on the test PC. For another PC, download and extract the [Windows x86_64 Standard build](https://godotengine.org/download/archive/4.7.2-stable/).

Connect one controller for solo or two for co-op, then paste this into **Windows PowerShell** to run the project directly from the current WSL checkout.

```powershell
$godot = "$env:LOCALAPPDATA\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
$project = '\\wsl.localhost\Ubuntu\home\kkrug\projects\gemhunt-ricochet'
& $godot --path $project --fullscreen
```

To practice Portal Circuit on its own, append `res://level_five.tscn` to the launch command. To open the editor, use `--editor` in place of `--fullscreen` and press **F5** to start the campaign. On another PC, set `$godot` to the extracted executable and `$project` to the folder containing `project.godot`.

## Play the campaign

1. Press **A** to join as orange. Press **Menu/Start** on that controller to play solo, or press **A** on the second controller to join as blue and start co-op. Move with the **left stick** and press **A** during play to spend a shield charge. Each player starts with one. The green gem gives its collector another.
2. Gold is worth one point. After a pickup, the segmented ring marks a suggested gem and counts down four seconds. Collect either gold gem in time for **two bonus points**. In solo, collect both gems yourself. In co-op, your partner finishes the pair.
3. In Portal Circuit and the later portal arenas, run into either cyan portal. Keep holding the stick to emerge inside the opposite edge. Use the shortcut to reach gold or leave a tank's firing lane.
4. Avoid red tanks and their shells. An amber line locks onto a runner before firing. Dodge after it locks to bait a bounce. From Level 5 a second tank joins in. A shell turns violet after bouncing off the striped wall and can briefly disable any tank it hits. The solid wall blocks runners and shells. The cyan energy wall lets runners pass and stops shells. A hit costs one shared life, then the player respawns briefly protected.
5. Press **A** on any joined pad at **Level complete** to advance. Your controllers, remaining lives, and shield charges carry forward. Each arena starts with a fresh score. At **Game over** or **Run complete**, press **A** to start a fresh run at Level 1 in the same mode. In standalone practice, **A** replays Portal Circuit. Relaunch the game to choose a different mode.

**F1** or **View/Back** on either pad pauses the arena and opens the rules. Use the same controls to resume. **F11** toggles fullscreen. **Esc** exits.

## Gold bonuses and powers

- Gold drifts from Level 2. Watch for the color callout when a teammate can finish a pair.
- From Level 6, the player who finishes a pair earns a shot. Store one each across levels. Point with the left stick and press **X** to stun a tank. The cyan shot can bounce and passes safely through your partner.
- In Levels 8 and 10 the portals marked **SHOTS** carry projectiles as well as players.
- Blue Slow slows enemies and hostile shots. Purple Clear removes hostile shots. White Phase lets both hunters pass through walls. Pink Vanish takes the main shooter offline. Wings combines these effects and adds a shield charge. Watch for a heart at two lives, once per run.
- The end panel counts gold and player-shot stuns for each runner, plus the number of bonuses earned.

## Verification

Both physical pads passed the standalone fullscreen controller test before Level 1. Open `controller_test.tscn` in the editor and press **F6** to run that diagnostic again.

Use the console executable alongside the game executable to repeat the import and gameplay checks in Windows PowerShell.

```powershell
$console = $godot -replace '\.exe$', '_console.exe'
& $console --headless --path $project --import
& $console --headless --path $project --script res://tests/level_one_check.gd --quit-after 300
```

Compare the [Portal Circuit mockup](docs/reference/portal-circuit.png) with the [native Windows screenshot](docs/playtests/portal-circuit-windows.png). The screenshot stages a shield, an active teamwork countdown, and a bank shot in the actual arena for a consistent comparison.
