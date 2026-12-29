# People: skeleton and naming contract

Files in `game/assets/people/`: `<id>.glb`, `<id>_albedo.webp`, `<id>_nr.webp`, `people.json`, `person_real.gdshader`, `person_hair.gdshader`.
Ids: `m1_driver m2_office m3_elder m4_student m5_shopkeeper m6_bearded w1_saree w2_salwar w3_kurti w4_office w5_elder w6_tee`.

## Skeleton (the same 53 bones for everybody)
- MPFB "game_engine" rig, names unchanged: `Root > pelvis > spine_01..03 > neck_01 > head`, `clavicle/upperarm/lowerarm/hand_l|r`, `thumb|index|middle|ring|pinky_01..03_l|r`, `thigh/calf/foot/ball_l|r`.
- **Rest rotations are identical for all twelve** (`art/people/rest.json`), only bone lengths differ. A clip with rotation tracks fits everybody. Position tracks: only `pelvis`; scale them by `hip` from `people.json` divided by the `hip` of the person the clip was made on.
- Rest pose: standing, arms hanging 30 degrees away from the body, fingers straight. Bone Y points along the bone. Metres, feet at the origin.
- **The model looks along +Z in Godot** (glTF standard) and its left is +X. The game looks along -Z, so the parent node must turn it by 180 degrees.

## Meshes in each GLB
- `LOD0` (up to 10k triangles, 2 surfaces, blend shapes), `LOD1` (about 2.5k), `LOD2` (about 700, for crowds). All skinned to the same skeleton, at most 4 weights. Show one at a time.
- Surface material names: `Solid` (skin, eyes, clothes, shoes) and `Hair` (hair, beard, lashes; alpha test). In a crowd both may be drawn with `person_real.gdshader`.
- Blend shapes on LOD0: `blink` 0..1, `mouth_open` 0..0.4 for talking, `smile` 0..1.
- Vertex colour: red marks cloth zone A (upper), green zone B (lower), black is skin.

## Textures and tints
- `albedo`: rgb colour; alpha is tint strength on `Solid` and coverage on `Hair`. `nr`: normal x, normal y, roughness; import as linear, not as a normal map.
- Instance uniforms `tint_a`, `tint_b` recolour the two zones. Good pairs are in `people.json` under `looks`; the first is the normal one.

## Build
`python3 generate.py <raw> <id>` then `python3 build.py <raw> <out> <work> <id>`. Needs the Blender module `bpy`, numpy, scipy, Pillow, and outside this repository MPFB2 (`MPFB_SRC`) and its CC0 asset packs (`MH_ASSETS`).
