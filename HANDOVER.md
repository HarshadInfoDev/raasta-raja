# HANDOVER

For the next Claude session (either account). Read this first, then `CONVENTIONS.md`, `GAME_DESIGN.md` and `TASKS.md`.
Written 29 December 2026, 20:55 IST. The commit date of this file shows whether it was updated later.

## Branches

| Branch | Meaning |
|---|---|
| `main` | Tested work only |
| `wip/live` | Everything, including unfinished work. Saved every 10 minutes while the last session ran |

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

Test counts are what each part's own run reported. They have **not** yet been run together.

| Part | State | Tests | Where |
|---|---|---|---|
| Speed: pixel cap per step, cheap shader path, rarer sky refresh, traffic thinks on alternate ticks, 30 FPS lock, remembered step | done | world 29/29, core 17/17 at that time | `game/world`, `game/core/quality_governor.gd`, `game/tools/perf.gd` |
| Red-light, wrong-side and speeding memo; fines and dues; 44 driver jokes per language with the phone's own voice; speech bubble | done | rides 84/84 | `game/rides/traffic_rules.gd`, `memo.gd`, `game/audio/driver_quips.gd`, `quips.csv`, `game/ui/widgets` |
| Car: model, four-wheel driving, sounds, fare, picker, opening rear left door | done | vehicles 43/43, characters 10/10, ui 44/44 | `art/car`, `game/vehicles/car.tscn`, `game/assets/vehicles/car*` |
| Real Ahmedabad zone 1 (0.74 x 1.02 km) | data done, **not selectable in the game yet** | 10/10 | `tools/osm`, `game/world/packs/ahmedabad_zone1.tres` |
| Human motion: 41 clips, `HumanAvatar`, foot and hand IK, baked crowd | done, **not connected yet** | 16/16 on three bodies | `art/people_motion`, `game/people`, `game/assets/people/clips.*` |
| Human bodies (MakeHuman, CC0) | **in progress**: `m1_driver`, `w1_saree`, `w2_salwar` exist, goal is 12 (8 good ones are enough) | | `art/people`, `game/assets/people` |
| Pedestrian behaviour | **in progress** | | `game/world/crowd_field.gd`, `crowd_paths.gd`, `crowd_look.gd` |

### Known faults
1. `tests/core` `test_auto_third_day` fails: the autopilot hits something at 8.4 m/s. It passes on `7bd1e14` and fails without the car files too, so the change in `game/world/traffic_field.gd` (alternate ticks, or bodies only within 70 m) is the main suspect. Fix the cause; do not loosen the test.
2. Standstills over 25 s rose from 2 to 5 in 60 traffic runs.
3. The title screen (`game/ui/title.gd`) and the auto's windscreen texture still say "Raasta Raja". The name is **Bhopu**.
4. Faces, from the art review: grey moustache looks like teeth, hard hair shadow on the forehead, ragged hairline, clumped lashes, stiff collars, stretched saree border, kameez and shirt hems clip into the legs while walking.
5. Ahmedabad zone: Riverfront is bare ground, bridges end at a junction because the engine has one road level, no landmarks. Gujarati and Hindi names of some streets are transliterated and need the owner's check.
6. All test runs share `user://`. Set a different `XDG_DATA_HOME` for each parallel run, or they corrupt each other.

## Next steps, in order

1. Fix fault 1, change the name (fault 3), run **all** tests together without the new people and crowd.
2. Set version 0.2.0 (`project.godot`, `export_presets.cfg` version code 4), build the APK, check it, push to `main`, send it to the owner. Ask for: the line at the bottom of the screen (FPS, step, lines, script, draw, gpu), whether the voice speaks, and how the car feels.
3. Finish the bodies (fault 4), then run `art/people_motion/bake_crowd.gd` so each body has a crowd version.
4. Connect `HumanAvatar` in place of `Person` in `core/main.gd`, `core/passenger_director.gd` and `world/crowd_field.gd`; use `board_from`, `board`, `boarded`, `alight`, `alighted`. Connect `HumanCrowd` for far people. Keep `assets/characters/helmet.*` and `person.gdshader`; remove the other old people only after everything passes. Add the source table from `art/people_motion/README.md` to `ASSET_LICENSES.md` and the CMU credit to the game's credits.
5. Version 0.3.0 with the new people.
6. City choice on the title screen (Sabarpur, Ahmedabad), then Riverfront garden and promenade, landmarks, a second road level for bridges.
7. Later: missions, garage, more vehicles, Play Store bundle.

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
