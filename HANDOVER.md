# HANDOVER

For the next Claude session (either account). Read this first, then `CONVENTIONS.md`, `GAME_DESIGN.md` and `TASKS.md`.
Updated 30 December 2026, 09:45 IST. Version 0.8.0 (code 10) follows 0.7.0: public buildings, kite bridge, kites, speed test page.

## Branches

| Branch | Meaning |
|---|---|
| `main` | Tested work only |
| `wip/live` | `main` plus unfinished work: the new pedestrian code and the new human bodies |
| `old-session-wip` | Old work of the first account, before the two sessions diverged. Kept for reference, never merge it |

**Start:** `git fetch origin`, compare the dates of `main` and `wip/live`, check out `wip/live`, run all tests, then go to "Next steps". Bring a part to `main` when it passes. Only one session may work at a time.

## Owner's standing rules

- 100% free: no paid service or API, only assets whose licence allows commercial use, recorded in `ASSET_LICENSES.md`.
- Never touch the `ahmedabad-ride-sim` repository. Commit and push only to `HarshadInfoDev/raasta-raja`. Tested work may be pushed without asking (owner, 29 Dec 2026). The repository is public, so no secrets.
- Never move existing roads, buildings, props, stops, controls or cameras. `test_layout_has_not_moved` must pass unchanged.
- Not limited to Ahmedabad: a city is a data pack, never code.
- When about 90% of the usage limit is reached, save everything, update this file and push. Claude cannot see the percentage, so save often (`tools/autosave.sh loop`; it stores its state in `/home/claude/run`, adjust the paths).
- Use parallel agents where the files do not overlap, but watch the token cost: the six finished agents used about 3.1 million tokens. Prefer one or two.
- The owner writes Gujarati in Latin letters, or English, and tests on an Android tablet.
- Skills in the second account: `game-scene-preservation` (apply first), `mobile-game-performance-optimization`, `android-fps-and-memory-profiling`, `photorealistic-game-environment`, `pbr-material-optimization`, `realistic-road-and-building-textures`, `realistic-lighting-and-shadow-enhancement`. The first account has its own versions with the same names.

## State of each part

All areas run together on `main`, 29 December 2026, 22:50: **243 passed, 0 failed** (core 17, rides 84, ui 44, vehicles 43, world 29, characters 10, people 16). The files inside the 0.2.0 APK start with all three vehicles and show 0 memory errors under valgrind. Not yet measured on the tablet.

| Part | State | Tests | Where |
|---|---|---|---|
| Speed: pixel cap per step, cheap shader path, rarer sky refresh, traffic thinks on alternate ticks, 30 FPS lock, remembered step | done | world 29/29, core 17/17 at that time | `game/world`, `game/core/quality_governor.gd`, `game/tools/perf.gd` |
| Red-light, wrong-side and speeding memo; fines and dues; 44 driver jokes per language with the phone's own voice; speech bubble | done | rides 84/84 | `game/rides/traffic_rules.gd`, `memo.gd`, `game/audio/driver_quips.gd`, `quips.csv`, `game/ui/widgets` |
| Car: model, four-wheel driving, sounds, fare, picker, opening rear left door | done | vehicles 43/43, characters 10/10, ui 44/44 | `art/car`, `game/vehicles/car.tscn`, `game/assets/vehicles/car*` |
| Real Ahmedabad zone 1 (0.74 x 1.02 km) | data done, **not selectable in the game yet** | 10/10 | `tools/osm`, `game/world/packs/ahmedabad_zone1.tres` |
| Human motion: 41 clips, `HumanAvatar`, foot and hand IK, baked crowd | done, **not connected yet** | 16/16 on three bodies | `art/people_motion`, `game/people`, `game/assets/people/clips.*` |
| Human bodies (MakeHuman, CC0) | done: all twelve, connected as driver, passengers and pedestrians. One body takes 30 s to build. Needs `static.` and `files.makehumancommunity.org` allowed | people 16/16 | `art/people`, `game/assets/people` |
| Pedestrian behaviour | done: keep apart, cross only while traffic has red, always clear the player | world 43/43 | `game/world/crowd_field.gd`, `crowd_paths.gd`, `crowd_look.gd` |
| City choice: Ahmedabad (default) and Sabarpur; `packs/cities.json` lists them | done; money and ratings go along, a running ride does not | core 19/19 | `game/world/cities.gd`, `ui/title.gd` |
| Voice and comedy: recorded lines in three languages (Kokoro, Apache 2.0), 3D playback, lip sync, five volume sliders | done; nobody has listened yet | audio 32 | `game/audio/voice`, `game/assets/voice`, `tools/voice` |
| Accidents: people stop, help, phone and film; police with cones and fine; ambulance with stretcher; traffic slows and gives way | done, about 60 to 130 s per scene, 0.1 to 0.2 ms of script | incident 7 | `game/incident`, `art/emergency`, `game/vehicles/damage_look.gd` |
| Pictures for checking | | | `game/tools/incident_shot.tscn`, `title_shot.tscn`, `play_shot.tscn` |

### Known faults
1. Fixed: `test_auto_third_day`. The traffic was right. The test driver looked ahead along one thin line and missed a scooter waiting at the side of the lane; it now looks over the vehicle's full width. The limit is unchanged.
2. Fixed: endless jams at junctions. A vehicle further back could claim the junction before the one in front of it, and then both waited for each other for ever (seen: over 200 s). `TrafficField._may_enter` now lets vehicles claim in lane order. The 60-run standstill count was not repeated.
3. Fixed: the name is Bhopu on the title screen, the icon and the auto's windscreen. The save file is still called `raasta_raja_save.json` on purpose.
4. People: shoulders of shirts are a little puffy; long kurtas show the trousers through at the back slit.
5. Ahmedabad zone: no landmarks. The east bank has one road; its streets need the OSM extract (download.openstreetmap.fr is blocked in this session). Gujarati and Hindi names of some streets are transliterated and need the owner's check.
6. All test runs share `user://`. Set a different `XDG_DATA_HOME` for each parallel run, or they corrupt each other.

## Next steps, in order

1. Done: faults 1 to 3, all tests together.
2. Done: 0.2.0 built, pushed to `main` and sent. Waiting for the owner's answer: the line at the bottom of the screen (FPS, step, lines, script, draw, gpu), whether the voice speaks, how the car feels.
**Now (30 December, 09:45):** 0.8.0 is tested and on `main`. All areas on the same commit: world 45, incident 7, core 26, audio 51, rides 89, ui 48, garage 16, vehicles 47, people 22, characters 10 = 361 passed, 0 failed.
New: `game/garage/garage.gd` (fuel, wear, upgrades, paint per vehicle; the vehicle gets its own copy of its spec), `ui/phone/phone_garage.gd`, `rides/special_rides.gd` (five wishes, about one ride in three from the third ride on), `rides/career.gd` (ten levels, a prize each), `ui/first_steps.gd` (setting `first_steps`). An empty tank stops the engine for 3 s, which also makes the `engine_dead` lines heard. Prices are start values and nobody has played them yet. Voice clips: 1682, 19.0 MB, the budget is full.
Bridges: `RoadLayout.decks`/`lift()` give the height, `RoadLayout.new(pack, false)` is the plan without late roads, `CityBuilder.old_town()` builds that one first and `new_streets()` the rest. Compared piece by piece with 0.6.0: 987 of 987 houses, 409 of 409 stops and all lamps outside the bridges stand where they stood.
Sights: `world/monument_kit.gd` (own designs), placed from `monuments` in the zone file; `world/kite_field.gd`. Speed test: pause menu, `core/speed_test.gd` circles the vehicle eight times with one part switched off each time and `ui/speed_card.gd` shows one page to photograph or copy. Read it like this: if "half pixels" is much faster the graphics chip is the limit; if "no traffic" or "no people" is, the scripts are.
Not proven: frame rate and memory on the tablet since 0.1.1, the Android file picker for own sound packs, how the voices sound to a person, and the Gujarati and Hindi texts by a native speaker. Drift, jump, U-turn and overtake were only tested with simulated motion.
3. Owner listens to the voices (are the Gujarati lines natural, too often, too loud?) and tries an accident. Tune in `voice_events.gd` and `incident_director.gd`.
4. Streets of the old city behind the east riverside road (from OSM), landmarks, more zones of Ahmedabad. Denser traffic and crowds if the tablet has room.
5. Later: more vehicles, hired drivers, events, Play Store bundle. Old people in `assets/characters` (all but `helmet*` and `person.gdshader`) can go; they are already left out of the APK.

## Setting up a new cloud workspace

- Godot 4.8 and its export templates: GitHub release `godotengine/godot` tag `4.8-stable`; check SHA512. Templates go to `~/.local/share/godot/export_templates/4.8.stable`.
- Software graphics for pictures: `apt-get install mesa-vulkan-drivers rsync`. `tools/run.sh` expects `/opt/lavapipe/lvp_icd.json`.
- Blender as a Python module: `pip install bpy` (5.3.1).
- Android: command-line tools from `dl.google.com`, then `sdkmanager "platform-tools" "build-tools;36.1.0" "platforms;android-36"`. Set the Java, SDK and debug keystore paths in Godot's `editor_settings-4.8.tres`. A new debug key means the owner must uninstall the old app before installing.
- Map data: `https://download.openstreetmap.fr/extracts/asia/india/gujarat.osm.pbf` (Geofabrik and Overpass cut the connection), `pip install osmium`, see `tools/osm/README.md`.
- People: clone `makehumancommunity/mpfb2` **outside** this repository (its code is GPL; assets and output are CC0) and use only packs marked CC0 from `static.makehumancommunity.org/assets/assetpacks.html`. Paths are set by `MPFB_SRC` and `MH_ASSETS` in `art/people/mpfb.py`. Motion sources are listed in `art/people_motion/README.md`.

## Facts worth keeping

- Tablet result of 0.1.1: 23 FPS at step 6. The scene is light (about 109 draw calls, 290k triangles), so per-pixel GPU cost is the likely cause. Not yet confirmed on the device.
- Cloud software renderer, lowest step, ms per frame before and after the speed work: noon 572 and 252, night 471 and 278, rain 597 and 302. This compares versions; it is not a phone frame rate.
- Changing the sky or the sun rebuilds Godot's reflection map.
- `Performance.TIME_PROCESS` is the worst frame of the last second, not the current one.
