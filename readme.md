# Tech Annihilation ![CI Status](https://img.shields.io/github/actions/workflow/status/techannihilation/TA/validate-game.yml?branch=master)

The same checkout runs on [Recoil 2026.11.10](https://github.com/beyond-all-reason/RecoilEngine/releases/tag/2026.11.10) and [Recoil 2025.06.05](https://github.com/beyond-all-reason/RecoilEngine/releases/tag/2025.06.05). The game selects the matching rendering, keyboard, headless and resource-sharing behavior automatically. All players in a match need matching engine and game versions.
This Mode looks like to Balanced Annihilation with more units and a morph system.

## Getting Started

Nixtux and Finky started to work on the mode in 2010 on github.
The game uses a rapid tool with springlobby. All commits update the game in real time.

### Prerequisites & Installing

To install the game, 3 options:  
  
  1. Download [skylobby of tizbac](https://github.com/tizbac/skylobby/releases) . then you will find a battleroom with Tech-annihilation mention. You can enter in the battleroom and maps and last version will be automatically download.  
  2. On Linux x86-64, run one of the commands below from this checkout. The launcher downloads the selected engine and Techno Lands Final 17.0, then starts the local game. Use a dedicated directory outside the checkout because the launcher writes its own settings and start script there. Run `./start.sh --help` for map and repository options.
  3. For a manual installation, place this checkout in `games/TA.sdd` under your Spring data directory. Select either supported Recoil version and the local Tech Annihilation game in your lobby.

```bash
# Default engine, Recoil 2026.11.10
./start.sh run "$HOME/.local/share/techa-run"

# Recoil 2025.06.05
./start.sh run "$HOME/.local/share/techa-run-2025" --recoil-version=2025.06.05
```

### Testing a checkout

Run the Lua regression tests from the repository root.

```bash
lua5.1 tests/sharing/run.lua
lua5.1 tests/metalspots/run.lua
lua5.1 tests/loading/run.lua
lua5.1 tests/terraform/run.lua
for test in tests/hud/*.lua; do lua5.1 "$test" || exit 1; done
```

The command `./start.sh headless "$HOME/.local/share/techa-test"` also loads the checkout in Recoil, runs five game seconds and checks the log for Lua errors. Both `headless` and `full` accept the same engine selection as `run`. Use `full` to exercise the graphics driver and shaders. CI runs the headless test on both releases.

For startup comparisons, use the same map, engine, graphics settings and archive cache. In `infolog.txt`, the local player's `finished loading and is now ingame` timestamp excludes the match countdown. The `finalized PFS` entry shows how long Recoil spent building pathfinding layers. The game places large movement footprints first to distribute that work across the engine's workers. Refer to movement classes by name because their numeric indices depend on that order.

## Versioning

Actually, the Tech annihilation mode, have no version. All commits done are automatically uploaded on [Rapid](http://tard.repo.springrts.com/builds/).

## Authors

Nixtux, Finky, Zweistein, Skymyj.
See the credits.txt in main folder to see autorisations.

Many models come from other total Annihilation Community. We asked permission to use all models, script and effects. They provide from:

- [TAESC](http://taesc.tauniverse.com/)
- [Unit universe Website](http://units.tauniverse.com/)
- [Talon Race on moddb](https://www.moddb.com/mods/talon-race)
- [Maximum Annihilation](https://springrts.com/wiki/Maximum_Annihilation)
- [TA ZERO](http://zero.tauniverse.com/)

## License

Artwork items are licensed under the Attribution-NonCommercial-ShareAlike 4.0 International - see the [credits.txt](https://github.com/techannihilation/TA/blob/master/credits.txt)

Careful, do not use any content! Many of all contents are copyrighted and provide from other games/mode.
Post an Issue if you want to ask us to use a model. We could answer if you can use or not a file we created. In case, of not our work, we could directly send the good person to contact in order to use file.
