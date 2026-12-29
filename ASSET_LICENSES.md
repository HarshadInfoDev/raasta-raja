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

## Credits text to include at release

- Map data (c) OpenStreetMap contributors, available under the Open Database License: https://www.openstreetmap.org/copyright
