# Tech Annihilation ![CI Status](https://img.shields.io/github/actions/workflow/status/techannihilation/TA/validate-game.yml?branch=master)

Tech Annihilation requires [Recoil 2026.11.10](https://github.com/beyond-all-reason/RecoilEngine/releases/tag/2026.11.10) or newer. All players in a match need matching engine and game versions.
This Mode looks like to Balanced Annihilation with more units and a morph system.

## Getting Started

Nixtux and Finky started to work on the mode in 2010 on github.
The game uses a rapid tool with springlobby. All commits update the game in real time.

### Prerequisites & Installing

To install the game, 3 options:  
  
  1. Download [skylobby of tizbac](https://github.com/tizbac/skylobby/releases) . then you will find a battleroom with Tech-annihilation mention. You can enter in the battleroom and maps and last version will be automatically download.  
  2. On Linux x86-64, run the command below from this checkout. The launcher downloads the selected engine and the default map listed in `start-map.txt`, then starts the local game. Use a dedicated directory outside the checkout because the launcher writes its own settings and start script there. Run `./start.sh --help` for map and repository options.
  3. For a manual installation, place this checkout in `games/TA.sdd` under your Spring data directory. Select a supported Recoil release and the local Tech Annihilation game in your lobby.

```bash
# Default engine, Recoil 2026.11.10
./start.sh run "$HOME/.local/share/techa-run"
```

To select a newer release, append `--recoil-version=YYYY.MM.DD` with its exact [release tag](https://github.com/beyond-all-reason/RecoilEngine/releases). The launcher checks the built-in SHA-256 digest for the default engine download only.

### Testing a checkout

The command `./start.sh headless "$HOME/.local/share/techa-test"` loads the checkout in Recoil, runs five game seconds and checks the log for Lua errors. Both `headless` and `full` accept the same engine selection as `run`. Use `full` to exercise the graphics driver and shaders. CI runs the headless test with the minimum supported release.

For startup comparisons, use the same map, engine, graphics settings and archive cache. In `infolog.txt`, the local player's `finished loading and is now ingame` timestamp excludes the match countdown. The `finalized PFS` entry shows how long Recoil spent building pathfinding layers. The game places large movement footprints first to distribute that work across the engine's workers. Refer to movement classes by name because their numeric indices depend on that order.

## Fog of War and starting resources

Hosts can enable either option independently. Both default to off.

A map can override the lobby setting for additional start spots by placing `techaoptions.lua` next to `mapinfo.lua` at the archive root. Techno Lands 1.04 uses this file to enable them even when the lobby shows them as disabled.

```lua
return {
    mo_startspots = true,
}
```

TA accepts only a boolean `mo_startspots`. Use `false` to disable additional spots or omit the key to keep the lobby setting. The host still controls spot counts and metal output. Greenfields suppresses additional metal deposits while keeping the configured geothermal spots.

| Lobby section | Option | Start script key | Default | Range |
| --- | --- | --- | --- | --- |
| Game Modes | Fog of War | `mo_fogofwar` | Off | 0 or 1 |
| Starting Resources | Additional Start Resource Spots | `mo_startspots` | Off | 0 or 1 |
| Starting Resources | Metal Spots | `mo_startmex` | 4 | 2–4 |
| Starting Resources | Geothermal Spots | `mo_startgeo` | 2 | 0–2 |
| Starting Resources | Metal per Spot | `mo_startmexincome` | 4.7 | 0.1–20 in steps of 0.1 |

With fog enabled, players see terrain at normal brightness and use **F4** and Mex Snap for metal throughout their alliance’s start rectangle during deployment. A missing or map-wide rectangle leaves the map black. Moving a start moves the planned extractors and geothermal plants attached to its deposits. Other planned buildings stay in place.

After deployment the lobby alliance shares the explored area, including its start rectangle and assigned deposits. Ground line of sight reveals new terrain and resources. Radar and sonar contacts alone leave the map hidden. Explored terrain stays at normal brightness and known deposits remain visible. Only the boundary with unexplored ground fades to black. A thin white line with brighter corners marks the map boundary even in unexplored areas. Once the entire map is explored, only the border remains. The world fog and border shaders require OpenGL 4.2. Ghosted Buildings controls the silhouettes of previously seen structures. Press **L** for the sensor overlay, **F4** for known resources or **I** for the map overview. Spectators and replay viewers see the combined exploration and start rectangles of all alliances. Switching to a team view limits the map to that alliance’s discoveries.

Human players may build on explored ground. Extractors and geothermal plants require known deposits. An assigned deposit also permits its matching building on black ground. Moving a build line into unknown territory interrupts the drag. AI teams keep their normal placement rules. The simulation enforces build restrictions. The display filters apply to the bundled interface and do not prevent modified clients from reading the underlying map.

Extra spots are deposits where players can build. Their number and income depend on empty space, native metal, map capacity and extractor radius. Metal per Spot targets an isolated basic extractor. No Metal Extraction suppresses bonus metal while allowing vents. With fog off, enemy start deposits still require scouting.

TA places all additional starting deposits using the host settings. Maps can supply fixed metal and geothermal locations in `mapconfig/ta_resources.lua`. These locations remain independent of Additional Start Resource Spots.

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
