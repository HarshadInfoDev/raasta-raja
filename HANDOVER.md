# HANDOVER

For the next Claude session (either account). Read this first, then `CONVENTIONS.md`, `GAME_DESIGN.md` and `TASKS.md`.
Updated 30 December 2026, 14:35 IST. The game is now called **RideWala**. Version 0.11.0 (code 13): home screen and loading page exactly after the owner's own picture. Version 0.10.0 (code 12) followed 0.9.0: battery rickshaw, meme music with recorded instruments, a new HUD that keeps signals visible, seven views, new name, logo and loading page.

## Branches

| Branch | Meaning |
|---|---|
| `main` | Tested work only |
| `wip/live` | `main` plus unfinished work. Same as `main` after 0.11.0 |
| `rel/0.10.0` | 0.10.0 with these notes, for `main` |
| `old-session-wip` | Old work of the first account, before the two sessions diverged. Kept for reference, never merge it |

**Start:** `git fetch origin`, compare the dates of `main` and `wip/live`, check out `wip/live`, run all tests, then go to "Next steps". Bring a part to `main` when it passes. Only one session may work at a time.

## Owner's standing rules

- 100% free: no paid service or API, only assets whose licence allows commercial use, recorded in `ASSET_LICENSES.md`.
- Never touch the `ahmedabad-ride-sim` repository. Commit and push only to `HarshadInfoDev/ridewala`. Tested work may be pushed without asking (owner, 29 Dec 2026). The repository is public, so no secrets.
- Never move existing roads, buildings, props, stops, controls or cameras. `test_layout_has_not_moved` must pass unchanged.
- Not limited to Ahmedabad: a city is a data pack, never code.
- When about 90% of the usage limit is reached, save everything, update this file and push. Claude cannot see the percentage, so save often (`tools/autosave.sh loop`; it stores its state in `/home/claude/run`, adjust the paths).
- Use parallel agents where the files do not overlap, but watch the token cost: the six finished agents used about 3.1 million tokens. Prefer one or two.
- The owner writes Gujarati in Latin letters, or English, and tests on an Android tablet.
- Skills in the second account: `game-scene-preservation` (apply first), `mobile-game-performance-optimization`, `android-fps-and-memory-profiling`, `photorealistic-game-environment`, `pbr-material-optimization`, `realistic-road-and-building-textures`, `realistic-lighting-and-shadow-enhancement`. The first account has its own versions with the same names.

## State of each part

This table is history up to 0.4.0; what came later stands under "Next steps". All areas run together on `main`, 29 December 2026, 22:50: **243 passed, 0 failed** (core 17, rides 84, ui 44, vehicles 43, world 29, characters 10, people 16). The files inside the 0.2.0 APK start with all three vehicles and show 0 memory errors under valgrind. Not yet measured on the tablet.

| Part | State | Tests | Where |
|---|---|---|---|
| Speed: pixel cap per step, cheap shader path, rarer sky refresh, traffic thinks on alternate ticks, 30 FPS lock, remembered step | done | world 29/29, core 17/17 at that time | `game/world`, `game/core/quality_governor.gd`, `game/tools/perf.gd` |
| Red-light, wrong-side and speeding memo; fines and dues; 44 driver jokes per language with the phone's own voice; speech bubble | done | rides 84/84 | `game/rides/traffic_rules.gd`, `memo.gd`, `game/audio/driver_quips.gd`, `quips.csv`, `game/ui/widgets` |
| Car: model, four-wheel driving, sounds, fare, picker, opening rear left door | done | vehicles 43/43, characters 10/10, ui 44/44 | `art/car`, `game/vehicles/car.tscn`, `game/assets/vehicles/car*` |
| Real Ahmedabad zone 1 (0.74 x 1.02 km) | data done, **not selectable in the game yet** | 10/10 | `tools/osm`, `game/world/packs/ahmedabad_zone1.tres` |
| Human motion: 41 clips, `HumanAvatar`, foot and hand IK, baked crowd | done, **not connected yet** | 16/16 on three bodies | `art/people_motion`, `game/people`, `game/assets/people/clips.*` |
| Human bodies (MakeHuman, CC0) | done: all twelve, connected as driver, passengers and pedestrians. One body takes 30 s to build. Needs `static.` and `files.makehumancommunity.org` allowed | people 16/16 | `art/people`, `game/assets/people` |
| Pedestrian behaviour | done: keep apart, cross only while traffic has red, always clear the player | world 43/43 | `game/world/crowd_field.gd`, `crowd_paths.gd`, `crowd_look.gd` |
| City choice: Ahmedabad (default) and Gandhinagar (only a new name for the invented town, id and pack stay `sabarpur`, owner's decision of 30 December); `packs/cities.json` lists them | done; money and ratings go along, a running ride does not | core 19/19 | `game/world/cities.gd`, `ui/title.gd` |
| Voice and comedy: recorded lines in three languages (Kokoro, Apache 2.0), 3D playback, lip sync, five volume sliders | done; nobody has listened yet | audio 32 | `game/audio/voice`, `game/assets/voice`, `tools/voice` |
| Accidents: people stop, help, phone and film; police with cones and fine; ambulance with stretcher; traffic slows and gives way | done, about 60 to 130 s per scene, 0.1 to 0.2 ms of script | incident 7 | `game/incident`, `art/emergency`, `game/vehicles/damage_look.gd` |
| Pictures for checking | | | `game/tools/incident_shot.tscn`, `title_shot.tscn`, `play_shot.tscn` |

### Known faults
1. Fixed: `test_auto_third_day`. The traffic was right. The test driver looked ahead along one thin line and missed a scooter waiting at the side of the lane; it now looks over the vehicle's full width. The limit is unchanged.
2. Fixed: endless jams at junctions. A vehicle further back could claim the junction before the one in front of it, and then both waited for each other for ever (seen: over 200 s). `TrafficField._may_enter` now lets vehicles claim in lane order. The 60-run standstill count was not repeated.
3. Fixed: the name is RideWala on the title screen, the icon and the auto's windscreen. The save file is still called `raasta_raja_save.json` on purpose.
4. People: shoulders of shirts are a little puffy; long kurtas show the trousers through at the back slit.
5. Ahmedabad: Khanpur, Manek Chowk and everything east of Gheekanta are missing. Gujarati and Hindi names of some streets are transliterated and need the owner's check.
6. Harmless: test logs show "UiMesh: outline cannot be filled" from `loading_screen.gd`. The headless test window is 100 pixels wide, so one pixel counts as 10 units and the 10 unit high bar has no solid part. At real sizes (`UiMesh.px` up to 8) the bar is drawn.
7. All test runs share `user://`. Set a different `XDG_DATA_HOME` for each parallel run, or they corrupt each other.

## Next steps, in order

1. Done: faults 1 to 3, all tests together.
2. Done: 0.2.0 built, pushed to `main` and sent. Waiting for the owner's answer: the line at the bottom of the screen (FPS, step, lines, script, draw, gpu), whether the voice speaks, how the car feels.
**Now (30 December, 14:20):** 0.10.0. All areas on the same commit 0e678ea: world 47, incident 7, core 34, audio 51, rides 89, ui 56, garage 16, vehicles 58, people 22, characters 10 = 390 passed, 0 failed. Two of them (`test_upgrades_cost_more...` in garage, `test_every_button_does_something` in ui) had stopped at a script error in the test itself, which the runner counts as passed. Both tests are corrected and pass to the end; no game code changed. After a run always search the logs for `SCRIPT ERROR`.
**State, 30 December, 15:02:** 0.11.1 (code 14) is on `main`: core 38 passed, 0 failed; the other areas are those of 0.11.0. The owner renamed the repository from `raasta-raja` to `ridewala` (GitHub forwards the old name). He said: no further work on the app for now. Wait for his word.
**0.11.1, speed:** speed test of the owner's tablet with 0.11.0 (2505DRP06I, Mali-G57 MC2, 2560 x 1600, 90 Hz): 30 FPS, step 6, 713 lines, code 8, draw 2, gpu 20 ms; half the lines gpu 15, no people/traffic/screens change nothing. So the chip had room and the shadows were off for nothing, about 13 ms do not depend on the lines, and the test itself was held at 30. Now: `QualityGovernor.rates` 60, 45, 30 on a 90 Hz screen (never below step 5 at 45, so the shadows stay), single long frames are not counted, a trial must reach 94 %, estimates use the measured share. The speed test runs without a limit, starts from the full picture and sets the pace by what it measured (`_choose`). **Ask for a new speed test page.**
**0.11.0 tests, 30 December, 14:40:** world 47, incident 7, core 34, audio 51, rides 89, ui 58, garage 16, vehicles 58, people 22, characters 10 = 392 passed, 0 failed (two tests that looked for the old menu were changed and run again). APK `RideWala-0.11.0.apk`, 148 MB, sent to the owner; built from f16d26b, only two tests and one constant changed after it. Not tried on the tablet yet.
**0.11.0, home screen:** the owner gave a finished picture and wants it exactly like that (`art/brand/ridewala_home_owner.png`). `tools/brand/make_home.py` takes buttons and words out of it and cuts the cards; `ui/title.gd` puts live buttons back at the same places, all written in units of that picture (1672 x 941). `ui/widgets/home_street.gd` is the street (moving light in `street_life.gdshader`, still on low graphics), `menu_plate.gdshader` draws every plate, `menu_card.gd` is a choice. A new city needs `assets/brand/home/city_<id>.webp` (2:1) or gets a plain plate. Do not change the look without the owner.
Loading page: same street; the vehicle on the road stands for work that is done (`CityWorld.progress` names each finished part, `LoadingScreen.tick` draws straight to the renderer because building blocks the main thread). Settings of the home screen use `UiKit.night_theme()`; pause menu and phone keep the light one.
APK `RideWala-0.10.0.apk`, 147 MB, built from commit 0e678ea; start-up with all four vehicles checked on its files, 0 memory errors under valgrind. Not tried on the tablet.
Battery rickshaw: `vehicles/e_rickshaw.tscn`, kind `erick`, up to 25 km/h, own fare in `FareCalculator.RATES`, own motor sound and horn; `electric` in its spec turns fuel into battery and charging in the garage and leaves out the lines about petrol. Model from `art/erickshaw`.
Meme band: 15 stings and 5 songs, own melodies played by `tools/voice/make_meme_band.py` with recorded instruments (FluidR3, MIT; VSCO 2, CC0). `meme.json` says which event plays what. It replaces the synthetic music.
HUD: smoked glass, `ui/hud.gd`, `ui/theme/ui_mesh.gd`. The road window (20 to 80 % of the width, 16 to 56 % of the height) stays empty, `test_glass.gd`. `test_signal_view.gd` asks for four vehicles, six views, four screens and four distances up to 40 m whether a lamp of the own signal is in free view: 3456 of 3456. With `NEAR_ONLY=1`, that is without the second heads, the test finds it hidden in 671 of 3456. The seventh view, cinema, moves by itself and is not part of that test. The strip on top also shows the next signal with a countdown (`signal_chip.gd`).
Second signal heads across the junction: `CityBuilder.signal_heads`, fourth value `true`; no post, building or stop has moved for them.
Seven views (`vehicles/chase_camera.gd`): chase, wide, driver, dashboard, bonnet, cinema, free look. A tap changes, holding the button opens the choice.
Ground shadows: `world/shade_card.gd`, one card under every vehicle and person, on every quality step.
Quality control climbs back: the tablet photo of 0.9.0 showed step 6, 713 lines, steady 30, no shadows, although the graphics chip needed only 22.8 of 33 ms. Now a lost step is tried again after 16 calm seconds if the chip has room, twice at most (`QualityGovernor._may_try`).
Name: RideWala, decided by the owner. Logo, launcher icon, splash (`tools/brand/make_brand.py`), title and `ui/loading_screen.gd`. Package id, signing key, save file and repository keep their old names, so the APK installs over the old one. Never rename them.
Not proven: frame rate on the real tablet, how the music sounds to a person, the Gujarati and Hindi texts by a native speaker, the trademark (ipindia.gov.in, classes 9 and 41), and the licence terms of the AI tool that made the logo.
**Before:** 0.9.0 (30 December, 11:00). All areas on the same commit: world 47, incident 7, core 29, audio 51, rides 89, ui 48, garage 16, vehicles 47, people 22, characters 10 = 366 passed, 0 failed. Also fixed: traffic stopped dead in front of a player who caught up with it (`TrafficField`, obstacle `soon`); a figure on a stretcher could vanish with it.
Old city: `tools/osm/README.md` "Streets that join later"; `CityBuilder.new_streets(plan, full, level, spots)`, `RoadLayout.new(pack, upto)`; sights in `monument_kit.gd` (`jali_mosque`, `fort`, `three_gates`, `bastion`) and `CityBuilder._yard`. Against the 0.8.0 APK: 12 of 1170 lots (houses and trees) and 23 of 4988 boxes gone, all on the new streets; every old stop stands. The demo town is unchanged.
The export had dropped the lists in the city packs since the first version, see "The APK is not the project" in `CONVENTIONS.md`. Run `tools/check_export.sh` for every release.
A larger town: people live within 260 m of the player (`CrowdField._follow`), vehicles appear on near lanes, everything drawn in one go has a box that follows the player (`CityWorld.draw_box`), firm ground is as large as the plan, police and ambulance start from roads near the scene (`RoadGraph.places_between`). Walkways are worked out on a second core; building Ahmedabad takes 3.4 s here (0.8.0: 2.5 s).
Tablet, photo of 0.8.0 (10:16): 30 FPS, step 10, 540 lines, script 41.7, draw 2.8, gpu 19.1 ms. That "script" was the engine's worst frame of a second and includes waiting for the graphics chip, so it does not say who is slow. Now `core/script_clock.gd` measures the game's own code ("code" in the bottom line and in the speed test). Here the code takes 1 to 2 ms per picture. **Ask for the speed test page of 0.9.0.**
Quality control: a phone short of 60 loses three extras, then settles on a steady 30 with the full picture (`steady`, "s" behind the step) and only then goes down further; pixel steps are passed over when the graphics chip is idle.
**Before:** 0.8.0 is tested and on `main`. All areas on the same commit: world 45, incident 7, core 26, audio 51, rides 89, ui 48, garage 16, vehicles 47, people 22, characters 10 = 361 passed, 0 failed.
New: `game/garage/garage.gd` (fuel, wear, upgrades, paint per vehicle; the vehicle gets its own copy of its spec), `ui/phone/phone_garage.gd`, `rides/special_rides.gd` (five wishes, about one ride in three from the third ride on), `rides/career.gd` (ten levels, a prize each), `ui/first_steps.gd` (setting `first_steps`). An empty tank stops the engine for 3 s, which also makes the `engine_dead` lines heard. Prices are start values and nobody has played them yet. Voice clips: 1682, 19.0 MB, the budget is full.
Bridges: `RoadLayout.decks`/`lift()` give the height, `RoadLayout.new(pack, false)` is the plan without late roads, `CityBuilder.old_town()` builds that one first and `new_streets()` the rest. Compared piece by piece with 0.6.0: 987 of 987 houses, 409 of 409 stops and all lamps outside the bridges stand where they stood.
Sights: `world/monument_kit.gd` (own designs), placed from `monuments` in the zone file; `world/kite_field.gd`. Speed test: pause menu, `core/speed_test.gd` circles the vehicle eight times with one part switched off each time and `ui/speed_card.gd` shows one page to photograph or copy. Read it like this: if "half pixels" is much faster the graphics chip is the limit; if "no traffic" or "no people" is, the scripts are.
Not proven: frame rate and memory on the tablet since 0.1.1, the Android file picker for own sound packs, how the voices sound to a person, and the Gujarati and Hindi texts by a native speaker. Drift, jump, U-turn and overtake were only tested with simulated motion.
3. Owner listens to the voices (are the Gujarati lines natural, too often, too loud?) and tries an accident. Tune in `voice_events.gd` and `incident_director.gd`.
4. A van and a real map of Gandhinagar were asked for and called off the same day ("hal na"). Do not start them without a new word from the owner.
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
