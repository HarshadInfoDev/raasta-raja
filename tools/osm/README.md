# City packs from OpenStreetMap

Map data (c) OpenStreetMap contributors, Open Database License 1.0, https://www.openstreetmap.org/copyright

```
pip install osmium matplotlib
curl -O https://download.openstreetmap.fr/extracts/asia/india/gujarat-latest.osm.pbf
python3 tools/osm/import_city.py tools/osm/zones/ahmedabad_zone1.json gujarat-latest.osm.pbf --plan plan.png
```

The same extract and zone file always give the same `game/world/packs/<id>.tres`. The extract itself stays out of the repository. A new city needs a new zone file, not new code: list the OSM way numbers of each street, then say which streets meet at each junction.

## From OSM
Street lines, junction positions, crossing angles, distance between the two carriageways of Ashram Road and the Riverfront road, the water line and river width, the one signal tagged at Nehru Bridge, how densely and how high each 60 m square is built, and the positions of the named places.

## Decided by rule, because OSM is silent
| Subject | Rule |
|---|---|
| Lanes, kerbs, pavements, parking, speed | `classes` in the zone file, by kind of street |
| Dual carriageways | Merged into one street with a median: measured gap minus two lanes each way, kept between 1.2 and 4.0 m |
| Signals | Where OSM has one within 30 m, and where four arms of rank 3 or more meet |
| Median opening | Closed where a lane (rank under 3) joins a street with a median: left in, left out |
| Speed breakers, potholes | Fixed spacing |
| Buildings | Our own building kit, chosen by the built-up share and average storeys of the square. Not the real buildings |
| Unnamed streets | Named after the nearest known place |
| Gujarati and Hindi names | Transliterated by us; OSM has none for these streets. To be checked by a local reader |

## Differences from the real place
- Nehru Bridge and Swami Vivekananda (Ellis) Bridge cross **over** the Riverfront road. Here they meet it at a crossroads with signals, rise over the water and can be driven.
- The bridges and the riverside road on the east bank come from `extra` in the zone file (see below). They follow the water line of the pack and are **not** measured from OSM. The houses beside that road are our own building kit in old-town style. The streets behind it come from OSM, see "Streets that join later".
- Ellis Flyover, the railway and the metro are left out. Streets that only connect through them are left out as well.
- The Riverfront road, Surendra Mangaldas Road and the northern link have one wide lane each way, because the lane graph cannot yet drop a lane at a corner.
- Ashram Road ends at the northern and southern junction of the zone. Roundabouts are plain junctions.
- `lead` in the zone file bends the first 25 to 30 m of three streets so that neighbours leave a junction at a usable angle.
- `water_dir` is 1.8 long instead of 1, only to make the ground reach the western edge.

## Additions that OSM does not give
`extra` in the zone file holds them; `python3 tools/osm/apply_extra.py tools/osm/zones/ahmedabad_zone1.json` puts them into the pack. Run it after every import. Roads marked `late` are built after everything else with their own random numbers, so no house, tree or stop that was there before moves. `deck` makes a straight road a bridge: `rise` metres high, `flat` metres level at both ends, `ramp` metres to climb.

## Streets that join later
`import_late.py` adds real streets to a finished pack without moving anything that is there. `zones/ahmedabad_old_city.json` names places each street goes through (local metres); the shape between them is the shortest way along the streets OSM has. The result, `ahmedabad_old_city.built.json`, is listed under `additions` in the zone file.

```
python3 tools/osm/import_late.py tools/osm/zones/ahmedabad_old_city.json gujarat.osm.pbf --plan plan.png
python3 tools/osm/apply_extra.py tools/osm/zones/ahmedabad_zone1.json
```

`late` is the order in which additions are built (1 = bridges and east riverside road, 2 = old city). Each level has its own random numbers and takes away only what stands on its own streets. The next addition gets level 3.

Measured from OSM: 15 streets, 5.6 km, 18 junctions; Rustom Cama Marg, Relief Road, Gandhi Road, Lal Darwaja, Swami Vivekananda Road and the lanes between them. Teen Darwaja, Sidi Saiyyed Mosque, Bhadra Fort, Manek Burj, the bus stand and Tilak Garden stand where OSM has them, in simplified shapes of our own.
Different from the real place: one lane each way everywhere, all streets two-way (Gandhi Road and parts of Lal Darwaja are one-way), signals by rule, Khanpur, Manek Chowk and everything east of Gheekanta missing, streets end where the zone ends. Rustom Cama Marg meets the riverside road 28 m west of the real place, because that road was there first. The shape of the bridge head is ours.
