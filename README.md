# GemHunt: Ricochet

The fullscreen game supports **one or two players** across **four worlds and twenty arenas**. Each arena has a 10-point target. Starting lives depend on difficulty and are shared in co-op.

| World | Arenas | Identity |
|-------|--------|----------|
| **Neon Foundry** | 1-5 | The original futuristic arena: banks, energy grid and the Portal Circuit. |
| **Frozen Circuit** | 6-10 | Slippery ice keeps momentum and crystal banks shatter shots back. |
| **Molten Core** | 11-15 | Open lava bites, solid plates slide across the floor, and telegraphed vents erupt. |
| **Quantum Fortress** | 16-20 | Linked phase gates, walls that shift in and out, and elite three-round tanks. |

## Launch on Windows

Tested with **Godot 4.7.2 Standard (Windows x86_64)**. The portable build is installed under `%LOCALAPPDATA%\Godot\4.7.2` on the test PC. For another PC, download and extract the [Windows x86_64 Standard build](https://godotengine.org/download/archive/4.7.2-stable/).

Connect one controller for solo or two for co-op, then paste this into **Windows PowerShell** to run the project directly from the current WSL checkout.

```powershell
$godot = "$env:LOCALAPPDATA\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
$project = '\\wsl.localhost\Ubuntu\home\kkrug\projects\gemhunt-ricochet'
& $godot --path $project --fullscreen
```

To practice Portal Circuit on its own (skipping the title and select screens), append `res://level_five.tscn` to the launch command. To open the editor, use `--editor` in place of `--fullscreen` and press **F5** to start the campaign. On another PC, set `$godot` to the extracted executable and `$project` to the folder containing `project.godot`.

## Play the campaign

1. On the title screen, press **A** on a pad to join as orange (and again on a second pad to join as blue). Press **A** on a joined pad to open the **Select Arena** screen. Choose an unlocked arena using the left stick or D-pad (up/down skips a world). Press **X** to cycle difficulty, **LB** to change effects volume and **RB** to change music volume. Press **A** to start. One joined pad starts solo; two start co-op. Illustrated cards introduce mechanics on their first encounter each session. Press **A** to dismiss a card. Move with the **left stick** and press **A** during play to spend a shield charge. Each player starts with one. The green gem gives its collector another.
2. Gold is worth one point. After a pickup, the segmented ring marks a suggested gem and counts down the bonus window (four seconds on Normal). Collect either gold gem in time for **two bonus points**. In solo, collect both gems yourself. In co-op, your partner finishes the pair.
3. In Portal Circuit and the Quantum arenas with rim portals, run into a portal marked **SHOTS** to cross the arena. Projectiles travel through these portals too. Quantum arenas add linked **phase gates** for runners: step into either ring to appear at its partner.
4. Avoid red and violet tanks and their shells. An amber line locks onto a runner before firing. Dodge after it locks to bait a bounce. A shell turns violet after bouncing off a striped bank and can briefly disable any tank it hits. The solid wall blocks runners and shells. The cyan energy wall lets runners pass and stops shells. A hit costs one shared life, then the player respawns briefly protected.
5. Press **A** on any joined pad at **Arena cleared** to advance. Your controllers, remaining lives, and shield charges carry forward. Each arena starts with a fresh score, and clearing one unlocks the next. At **Game over**, press **A** to retry the same arena with fresh lives and shields. Press **B** at a result to return to the arena list. After the finale, **A** starts a fresh run from Arena 1.

Unlocked arenas stay replayable. Open **Select Arena** and pick any cleared or newly unlocked arena; the panel shows each arena's local best score. Records and world unlocks are saved to `user://gemhunt_records.json`, so progress survives quitting. A locked arena shows **LOCKED** and ignores **A**.

### World mechanics

- **Frozen Circuit** ice keeps a runner's momentum, so you glide to a stop after the stick is released. The crystal banks are frozen ricochet walls that read with a pale facet.
- **Molten Core** lava pools cost a life. Solid plates slide across the floor and block runners and shots like any wall, so time your crossing as a plate slides clear. Marked vents flash a warning ring before they erupt; be clear of the ring.
- **Quantum Fortress** shifting walls phase out to open a lane, flash amber before closing, and can temporarily trap a runner caught inside until they open again. Elite tanks telegraph a three-round spread.

### Difficulty

Settings are saved locally with existing records and unlocks. Changing difficulty applies to the next run or retry.

| Setting | Casual | Normal | Expert |
|---|---:|---:|---:|
| Starting lives | 10 | 6 | 4 |
| Enemy patrol and shell speed | 80% | 100% | 118% |
| Enemy firing cooldown speed | 78% | 100% | 125% |
| Gold bonus window | 6 sec | 4 sec | 3 sec |
| Hazard warning duration | 125% | 100% | 78% |

Each world has its own original synthesized music loop, floor treatment and ambient effects. The two audio volumes cycle in 25% steps, including mute. Compatible controllers vibrate on impacts, shields and successful tank shots.

**F1** or **View/Back** on either pad pauses the arena and opens the rules. Use the same controls to resume. **F11** toggles fullscreen. **Esc** exits.

## Gold bonuses and powers

- Gold drifts from Arena 2. Watch for the color callout when a teammate can finish a pair.
- From Arena 6, the player who finishes a pair earns a shot. Store one each across arenas. Point with the left stick and press **X** to stun a tank. The cyan shot can bounce and passes safely through your partner. The first successful player shot against each tank drops a large **+2 gold gem** that either runner can collect. Tanks with a reward available carry a small gold icon.
- Blue Slow slows enemies and hostile shots. Purple Clear removes hostile shots. White Phase lets both hunters pass through walls. Pink Vanish takes the main shooter offline. Wings combines these effects and adds a shield charge. Watch for a heart at two lives, once per run.
- The end panel counts gold and player-shot stuns for each runner, plus the number of bonuses earned.

## Local records and unlocks

Clearing an arena marks its best gold score, best team bonuses and best remaining lives, and unlocks the next arena (and, at arenas 5, 10 and 15, the next world). Once an arena has been reached it stays selectable for replays. Progress lives in the local save file `user://gemhunt_records.json` and never leaves the machine.

## Verification

Both physical pads passed the standalone fullscreen controller test before Arena 1. Open `controller_test.tscn` in the editor and press **F6** to run that diagnostic again. The current update was verified on the tested engine, **Godot 4.7.2 Standard (Windows x86_64)**: a clean import, the headless regression suite passing, and a fullscreen render sweep across every arena and screen. Playtest the new cards, difficulty, sound balance, controller vibration and retry flow on native Windows.

Use the console executable alongside the game executable to repeat the import and gameplay checks in Windows PowerShell.

```powershell
$console = $godot -replace '\.exe$', '_console.exe'
& $console --headless --path $project --import
& $console --headless --path $project --script res://tests/level_one_check.gd --quit-after 300
```

Compare the [Portal Circuit mockup](docs/reference/portal-circuit.png) with the [native Windows screenshot](docs/playtests/portal-circuit-windows.png). The screenshot stages a shield, an active teamwork countdown, and a bank shot in the actual arena for a consistent comparison.

### Character artwork

The hunters are sprite sheets under `assets/characters/player/`, built from the reference atlas in `assets/reference/`. `player_art.gd` renders them and covers eight-way movement, idle and running cycles, shields, respawn protection, shot markers and the Frozen Circuit slide. See [assets/README.md](assets/README.md) for the frame grid and the steps to regenerate or extend the art.

The [artwork requirements](docs/art-requirements.md) record what the supplied artwork does well, its two measured defects, and the exact frames needed to move shooting, shields, impacts and respawns from procedural primitives to artwork.

The [fullscreen Windows capture](docs/playtests/portal-circuit-windows-2.5d.png) (2560x1440) shows the new characters in Portal Circuit on the tested PC.

`tests/render_check.gd` and `tests/render_screens.gd` render the game to PNG files in `.shots/` so the art can be reviewed without a display. Run them windowed, not headless:

```bash
godot --path . --script res://tests/render_check.gd --resolution 1920x1080 --windowed
```

