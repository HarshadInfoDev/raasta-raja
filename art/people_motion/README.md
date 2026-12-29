# People: motion

Makes the clips for the people of `art/people` and the baked crowd. Nothing here is copied from GPL code.

## Sources, checked on 29 December 2026

| Source | Licence | Used for |
|---|---|---|
| CMU Graphics Lab Motion Capture Database, BVH conversion by B. Hahne, https://github.com/una-dinosauria/cmu-mocap (`READMEFIRST.txt`) | Free for research and commercial use; the raw data itself may not be sold. Requested credit: "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217." | walk 104_19, walk_f 07_01, walk_old 07_04, walk_fast 07_12, run 35_17, idle_2 137_28, idle_3 137_23, turns 69_16 and 69_18; accidents: fall_back, sit_up, get_up 140_08, fall_side_l/r 113_08, limp 139_22, argue 80_48, wave_over 14_25 |
| Quaternius Universal Animation Library 1 and 2 (Standard), https://opengameart.org/content/universal-animation-library and `-2` | CC0 1.0 | idle_4, talk, call, sit, sit_talk, sit_down, stand_up, pay |
| Our own key poses (`build.py`) | Ours | idle, phone, wave, look_around, startle, side steps, everything on vehicles, getting on and off; `accident.py`: stumble, lie, lie_stretcher, sit_hurt, kneel_help, shock, point, film_phone, stop_hand, wave_on, notebook, salute, arms of carry and carry_idle |

## Build

```
python3 build.py <source folder> game/assets/people/m1_driver.glb <work>        # clips.json, clips.bin
godot --headless --path <any project> --script make_library.gd -- <work> game/assets/people
godot --headless --path <project copy with imported people> --script bake_crowd.gd -- game/assets/people/crowd
```
The source folder holds the BVH files named above and the two unzipped libraries as `ual1`, `ual2`. Needs numpy and scipy. 
The clips for accidents are added to the library that is there, without the first sources; old clips stay key for key the same:
```
godot --headless --path <project copy> --script dump_library.gd -- game/assets/people <work>          # old.json, old.bin
python3 accident.py <folder with the BVH files> game/assets/people/m1_driver.glb <work> <work>       # clips.json, clips.bin, clips.pkl
godot --headless --path <project copy> --script make_library.gd -- <work> game/assets/people add
```
The BVH files come from a partial clone of the repository above (`data/140/140_08.bvh` and so on). `preview.py` draws contact sheets without a graphics card.
**Bake the crowd again whenever a body or a clip changes.**

## How it works
- `mocap.py` turns each source bone's rotation since its T-pose into the same rotation of our bone, finds the cleanest cycle, blends its end into its start, and then pins every sole point to the ground while it is down (`plant_feet`), lowering the hips where a leg would be too short.
- `poses.py` solves hand-made clips from a few keys for hips, feet and hands. All of them carry a little sway taken from a real person standing.
- All bodies share rest rotations, so one library fits everybody. Only the hips have a position track, scaled by `Skeleton3D.motion_scale`.
- `clips.json`: `speed` is the ground speed in m/s the feet are made for, `seat` the point of the seat under the hips, `start`, `start_yaw`, `path` where a climb begins, `shift` how far a step carries the person.
- `accident.py`: falls are real people lying down or getting up, played faster or backwards, so hands and hips reach the ground in a natural order. All falls end in the first pose of `lie`, `sit_up` leads from there to the first pose of `sit_hurt`, `get_up` from there to standing. `shift`, `shift_yaw` and `shift_time` move and turn the person's origin, which is under the hips while `floor` is `lie` or `sit`. `lie_stretcher` lies on its seat marker with the head where the marker looks (`seat_yaw`). `grip` is the middle of the left fist in `carry`.
