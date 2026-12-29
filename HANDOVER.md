# HANDOVER

For the next Claude session (either account). Read this first, then `CONVENTIONS.md`, `GAME_DESIGN.md` and `TASKS.md`.

## Branches

| Branch | Meaning |
|---|---|
| `main` | Tested work only |
| `wip/live` | Automatic snapshot of unfinished work, saved about every 10 minutes. May not run. Start from here if `main` is older |

To continue: `git fetch origin && git checkout wip/live`, run `tools/run.sh me test all`, compare with the list below, then carry on. When a part passes, bring it to `main`.

## Owner's standing rules

- 100% free: no paid service or API, only assets whose licence allows commercial use, recorded in `ASSET_LICENSES.md`.
- Never touch the `ahmedabad-ride-sim` repository.
- Never move existing roads, buildings, props, stops, controls or cameras. `test_layout_has_not_moved` must pass unchanged.
- Not limited to Ahmedabad: a city is a data pack, never code.
- Commit and push only to `HarshadInfoDev/raasta-raja`. Pushing tested work needs no further approval (owner, 29 Dec 2026).
- The owner writes in Gujarati (Latin letters) or English, and tests on an Android tablet.
- Seven skills are installed in the second account: `game-scene-preservation` (apply first), `mobile-game-performance-optimization`, `android-fps-and-memory-profiling`, `photorealistic-game-environment`, `pbr-material-optimization`, `realistic-road-and-building-textures`, `realistic-lighting-and-shadow-enhancement`.

## State on 29 December 2026, 20:00 IST

Starting point: commit `7bd1e14` (0.1.2). All 149 tests passed there. The owner confirmed that 0.1.1 no longer crashes; the tablet showed 23 FPS at quality step 6.

| Part | State | Where |
|---|---|---|
| Speed: pixel budget, cheap shader path, sky refresh, traffic thinking, 30 FPS lock | in progress | `game/world`, `game/core/quality_governor.gd`, `game/tools/perf.gd` |
| Signal memo, fines, funny driver voice, speech bubble | in progress | `game/rides/traffic_rules.gd`, `memo.gd`, `game/audio/driver_quips.gd`, `game/ui/widgets` |
| Car (hatchback) | in progress | `art/car`, `game/vehicles/car.tscn`, `game/characters` |
| Real Ahmedabad zone 1 | in progress | `tools/osm`, `game/world/packs/ahmedabad_zone1.tres` |
| New realistic people (MakeHuman/MPFB, CC0) | in progress | `art/people`, `game/assets/people` |
| Natural animation, `HumanAvatar`, crowd bake | in progress | `art/people_motion`, `game/people` |
| Crowd avoidance and instanced crowd | not started, after the speed part | `game/world/crowd_field.gd` |
| Joining everything, full tests, version 0.2.0, APK | not started | `game/core/main.gd` |

An unfinished version of the speed, memo, voice and car work may also exist in the first account's workspace. It was never pushed. The versions here replace it.

## Known facts worth keeping

- The scene is light (about 109 draw calls, 290k triangles at the start view), so the tablet's low frame rate is most likely per-pixel GPU cost. Not yet confirmed on the device.
- Changing the sky material or the sun rebuilds Godot's reflection map. The game did that once a second in QUALITY mode.
- `Performance.TIME_PROCESS` is the worst frame of the last second, not the current frame.
- Android export needs build-tools 36.1.0 and platform android-36. Allowed sources: `dl.google.com`, GitHub releases.
- OpenStreetMap data works from `download.openstreetmap.fr/extracts/asia/india/gujarat.osm.pbf`. Geofabrik and Overpass cut the connection.
- MPFB code is GPL and must stay outside this repository. Its assets and output are CC0. Use only asset packs marked CC0.

## Next steps

1. Finish the parts above, each with its own tests.
2. Connect `HumanAvatar` in place of `Person`, and the baked crowd in `crowd_field.gd`.
3. Offer the Ahmedabad zone as a second city beside Sabarpur.
4. Run all tests, look at pictures of day, night and rain, build the APK, ask the owner for the FPS line from the tablet.
