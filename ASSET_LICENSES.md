# ASSET LICENCES

Rule: no asset enters the project without a row in the register below, added in the same commit.
Checked on 29 December 2026. Re-check each source on the day it is used, because terms change.

## Source rules

| Source | Can it ship in the game? | Conditions |
|---|---|---|
| Made by us in Blender or code | Yes | Keep the source file |
| Our own photos | Yes | Blur faces and number plates, remove brand names |
| Poly Haven, ambientCG | Expected yes (CC0, per the project brief) | Confirm the licence on the asset page when downloading |
| OpenStreetMap | Yes | Credit "(c) OpenStreetMap contributors" on the map screen and in credits; follow ODbL share-alike for derived data |
| ElevenLabs, Meshy, paid asset stores | **Not used** | Owner's rule: no paid service. Their free plans restrict use or downloads |
| Godot Engine | Yes | MIT licence. Its notice must be shown in the credits screen |
| Fonts from @fontsource | Yes | Open Font Licence, keep the licence file beside the font |
| Mixamo | Yes, inside the game | Adobe allows use in video games. Do not hand out the raw character or animation files, so keep them out of any public repository |
| Google Maps, Google 3D Tiles, Street View | **Never** | Not even as traced geometry |
| Real brand logos, vehicle designs, app looks | **Never** | Use fictional replacements |

## Register

Everything under `game/assets/` is made by scripts in this repository unless a row says otherwise.

| File or folder | Source and link | Author | Licence | Date | Changes made | Credit text |
|---|---|---|---|---|---|---|
| `game/assets/audio/*.wav` | `tools/make_audio.py` | This project | Our own | 2026-12-29 | Synthesised | none |
| `game/assets/world/tex/*` | `game/assets/world/src/` | This project | Our own | 2026-12-29 | Generated | none |
| `game/assets/vehicles/*`, `game/assets/characters/*` | `art/` | This project | Our own | 2026-12-29 | Built in Blender | none |
| `game/assets/fonts/*`, `game/assets/world/fonts/*` | npm @fontsource packages | See licence file beside each font | Open Font Licence 1.1 | 2026-12-29 | Some converted to TTF | Font names in credits |
| `game/world/packs/ahmedabad_zone1.tres` | OpenStreetMap, https://www.openstreetmap.org, extract `gujarat-latest.osm.pbf` from download.openstreetmap.fr, MD5 99faeb7a0e6e35851801ee24c0570b2e | OpenStreetMap contributors | **ODbL 1.0, share-alike: this file only, kept apart from our own data** | 2026-12-29 | Streets selected, carriageways merged, lanes and buildings added by `tools/osm/import_city.py` | Map data (c) OpenStreetMap contributors |
| `tools/osm/zones/ahmedabad_zone1.json` | Lists OSM way numbers and place positions | OpenStreetMap contributors, this project | ODbL 1.0 | 2026-12-29 | Our selection and rules | as above |
| `game/assets/people/*.glb`, `*_albedo.webp`, `*_nr.webp`, `crowd/*` | MakeHuman/MPFB2 base mesh, targets, rig and the asset packs makehuman_system_assets, skins01, skins02, hair01, eyebrows01, eyelashes01, bodyparts05 and clothing packs, https://static.makehumancommunity.org/assets/assetpacks.html | MakeHuman community and pack authors | CC0 1.0 (checked on the pack page) | 2026-12-29 | Reshaped, own Indian clothes, textures baked by `art/people` | none needed; "MakeHuman community" as thanks |
| `game/assets/vehicles/police_car*`, `ambulance*`, `game/assets/props/*` | `art/emergency/` | This project | Our own; lettering drawn with Mukta and Mukta Vaani (OFL 1.1) | 2026-12-30 | Built in code with Blender. Invented designs: no real force, service, maker or registered emblem; number plates are made up | none |
| `game/assets/people/m7_police*`, `w7_police*`, `m8_medic*`, `w8_medic*`, `crowd/` files of the same names | Bodies, skins, hair, shoes: the MakeHuman CC0 packs of the row above; uniforms, cap, belt and patches: `art/people/` | MakeHuman community, this project | CC0 1.0 and our own | 2026-12-30 | Patches are invented and stand for no real force or service | as above |
| `game/assets/people/clips.*` | CMU motion capture via https://github.com/una-dinosauria/cmu-mocap; Quaternius Universal Animation Library 1 and 2; own key poses. Full table: `art/people_motion/README.md` | CMU Graphics Lab, Quaternius, this project | CMU: free for commercial use, raw data may not be sold; Quaternius: CC0 1.0 | 2026-12-29 | Retargeted, looped, feet planted | see below |
| `game/assets/voice/**` | Our own lines (`game/audio/voice/lines.csv`) spoken by the speech model Kokoro-82M v1.0, https://github.com/hexgrad/kokoro, model files from https://github.com/thewh1teagle/kokoro-onnx (release model-files-v1.0) | Lines: this project. Model: hexgrad | Lines: our own. Model weights: Apache 2.0 (checked in the project's README and LICENSE); the model itself is not shipped | 2026-12-30 | Own voice blends, pitch, mood and loudness by `tools/voice`; no real person's voice was cloned | none needed; "Voices made with Kokoro-82M" as thanks |
| `game/assets/audio/comic_*.ogg`, `siren_*.ogg`, `crash_small.ogg`, `crash_big.ogg`, `glass.ogg`, `skid_long.ogg`, `crowd_murmur.ogg`, `radio_chirp.ogg` | `tools/voice/make_comic.py`, `make_street.py` | This project | Our own | 2026-12-30 | Synthesised, no samples | none |
| `game/assets/audio/meme/*.ogg`, `meme.json` | `tools/voice/make_meme_music.py` | This project | Our own | 2026-12-30 | Composed and synthesised, own melodies, no samples | none |
| Tools only, nothing of them is shipped: espeak-ng (GPL 3.0, phonemes), kokoro-onnx (MIT), sherpa-onnx, Whisper small, Omnilingual ASR 300M (checking) | see `tools/voice/README.md` | their authors | GPL 3.0 / MIT / Apache 2.0 | 2026-12-30 | Used while making the voices | none |

## Credits text to include at release

- Map data (c) OpenStreetMap contributors, available under the Open Database License: https://www.openstreetmap.org/copyright
- The motion data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.
