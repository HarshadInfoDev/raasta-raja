# Conventions and contracts (read fully before writing anything)

**Game:** RideWala, a multi-city Indian ride-hailing DRIVER simulator. Android first, iOS later. Ahmedabad is only the first city pack: never hard-code a city.
**First build goal:** a playable Android APK. Drive an auto-rickshaw or bike on one good-looking Indian street district, take one full ride: go online, request, pickup, OTP, drive, drop, payment, rating.
**Money rule:** everything is free forever. No paid service, no asset with unclear rights. Make assets ourselves in code/Blender. Fonts only under OFL, taken from npm @fontsource packages.
**Brand rule:** the player is a "Saarthi", never "Captain". Nothing resembling Rapido, Uber or Ola, real vehicle makers, real shops, UPI, or real number plates. Payment is "ChukaviQR". Brand: indigo #2B2F77, marigold #F2A71B, ivory #F6F0E4, ink #1C1D2B.
**Safety rule:** no gore; people and animals always step clear.

## Engine
- Godot 4.8 stable, **typed GDScript**, Mobile renderer, Jolt physics at 60 ticks. Project root is `game/`. No addons, no C#.
- Forward is **-Z**, up is Y, right is +X. Metres, seconds, kg, radians. India drives on the LEFT.
- Money is integer paise. Ground = collision layer 1, static = 2, player = 3, traffic = 4, people = 5 (layer numbers, not masks).
- Tuning numbers in Resource/data classes, not buried in logic. Randomness only from a passed-in RandomNumberGenerator or seed.
- Logic classes never touch the `Bus` autoload; scene-level nodes may. Every `class_name` is unique and prefixed only when unclear.
- Target phone: mid-range Android with Mali-G57 class GPU. Budget for the whole frame: 350k triangles, 150 draw calls. Reuse materials, use MultiMesh, no screen-space effects.
- Never leave TODOs, fake buttons or silent fallbacks. A missing asset must push_error.

## How to run (never run godot directly on game/, use this; it works on a private copy)
- `tools/run.sh <who> check` import + script errors
- `tools/run.sh <who> test <area>` runs game/tests/<area>/test_*.gd (extend `TestCase`, see game/tests/test_case.gd)
- `tools/run.sh <who> shot res://scene.tscn /home/claude/run/x.png [frames] [WxH]` real renderer screenshot, software GPU and slow. **Look at your pictures with Read** and fix what looks wrong.
- The machine has 2 CPU cores and 8 GB RAM shared by everyone. Keep renders small and few.
- Tests must be able to fail. Never loosen one to pass without saying so.

## Contracts between areas
`core/driver_input.gd` (DriverInput) and `core/bus.gd` (Bus) exist; do not edit them.

**vehicles/** `class_name RideVehicle extends RigidBody3D`
- `@export var spec: VehicleSpec`, `var input: DriverInput`
- read-only: `speed_mps: float` (signed), `rpm_norm: float` 0..1, `engine_load: float` 0..1, `lean: float` (positive leans right), `steer_angle: float` (positive right), `grip_scale: float` (settable, 1 dry, 0.7 wet), `is_grounded: bool`
- `signal collided(strength: float)` (metres/second of impact), `signal bumped(strength: float)` (pothole/speed breaker)
- `func teleport(t: Transform3D) -> void`
- scenes `vehicles/auto_rickshaw.tscn`, `vehicles/bike.tscn`. Origin on the ground at the centre of the wheelbase.
- `class_name ChaseCamera extends Camera3D`: `target: RideVehicle`, `mode: int` 0 chase, 1 first person.

**Vehicle models** `assets/vehicles/auto_rickshaw.glb`, `assets/vehicles/bike.glb`. Blender: front faces **+Y**, Z up, origin on the ground at wheelbase centre, transforms applied (exports to Godot -Z forward). Top-level nodes, each with its pivot at the real joint:
`Body`, `SteerPivot` (empty on the steering axis, its local axis tilted by the rake; children: `Handlebar`, `WheelF` pivot at hub), rear wheel(s) `WheelR` (bike) or `WheelRL` + `WheelRR` (auto). Empties: `SeatDriver`, `SeatPassenger`, `HandL`, `HandR` (under SteerPivot), `FootL`, `FootR`, `HeadlightPoint`, `TailPoint`, `MeterPoint`. Max 25k triangles and 8 materials. Named materials: `Paint` (recolourable), `Rubber`, `Metal`, `Seat`, `Glass`, `LightFront`, `LightRear`, `Trim`.
Auto: wheelbase 2.0 m, rear track 1.15 m, wheel radius 0.23 m, overall about 2.65 L x 1.35 W x 1.75 H. Bike: wheelbase 1.28 m, wheel radius 0.30 m, overall 2.0 x 0.75 x 1.08.

**characters/** `class_name Person extends Node3D`: `func setup(seed: int, role: String) -> void` (role: driver, passenger, pedestrian), `func play(anim: String) -> void` with `idle, walk, wave, sit_bike, sit_auto, drive_bike, drive_auto, phone`; `var look_id: int`. Feet at origin, faces -Z, 1.55 to 1.80 m tall. Optional hand targets: `func set_hand_targets(l: Node3D, r: Node3D)`.

**world/** `class_name CityPack extends Resource` (id, display_name_key, start values for density, languages, road data) and `class_name CityWorld extends Node3D`:
- `func build(pack: CityPack, seed: int) -> void`, `var graph: RoadGraph`
- `func spawn_transform() -> Transform3D`
- `func random_stop(rng: RandomNumberGenerator, near: Vector3, min_d: float, max_d: float) -> Dictionary` -> `{position: Vector3 (at the left kerb, on the road), kerb: Vector3 (on the pavement), heading: float, name_key: String}`
- `func set_player(p: Node3D) -> void`, `func set_time(hours: float) -> void`, `func set_rain(amount: float) -> void`
- `class_name RoadGraph extends RefCounted`: `func find_route(from: Vector3, to: Vector3) -> PackedVector3Array` (lane-correct, left side), `func route_length(r: PackedVector3Array) -> float`, `func nearest_lane(p: Vector3) -> Dictionary` `{point, direction, limit_mps, distance}`
- `world/demo_district.tscn` builds the first district by itself.

**rides/** `class_name RideManager extends Node`, plain and testable, no UI:
- `enum State {OFFLINE, ONLINE, OFFERED, TO_PICKUP, WAITING, OTP, BOARDING, DRIVING, ARRIVED, PAYMENT, RATING}`
- `func setup(vehicle: Node3D, world: Node, rng_seed: int) -> void`, `func tick(dt: float) -> void` (called by the owner each physics tick)
- `func go_online()`, `go_offline()`, `accept()`, `decline()`, `submit_otp(code: String) -> bool`, `boarding_finished()`, `collect_payment()`, `finish_rating(stars_for_passenger: int)`, `cancel()`
- `signal state_changed(state: int, ride: Ride)`; `class_name Ride`: passenger name, mood, rating, pickup and drop stop dictionaries, distance_m, fare estimate, final `FareBreakdown`, otp, payment_mode, driver_rating.
- `class_name Wallet` (paise ledger), `class_name SaveStore`.

**ui/** `ui/hud.tscn` (`class_name Hud extends CanvasLayer`): `func bind(vehicle: RideVehicle, rides: RideManager, world: Node) -> void`, exposes `var driver_input: DriverInput` filled by touch controls and keyboard. Everything lives in `_root`, which is scaled by `UiKit.zoom` (tablets, setting `hud_size`): positions in HUD code are in its units, safe margins too. Nothing may enter the road window of `test_glass.gd`, and `test_signal_view.gd` must stay at 100 %. Text through `tr()` with `ui/strings.csv` (keys, en, gu, hi).

**audio/** `class_name VehicleAudio extends Node3D`: `func bind(v: RideVehicle, kind: String) -> void`; `class_name CityAmbience extends Node`. Sounds synthesised by `tools/make_audio.py`, saved as mono 22 or 44 kHz WAV in `assets/audio/`.

If another area is not finished, build a small private mock in your own tests folder that follows the contract. Do not create files in other people's folders.

## Git
Do NOT run git. The lead commits. Report honestly: what you ran, what passed, what is weak, exact file list.

---
# Update, 29 December 2026 evening (owner's feedback after playing 0.1.1 on an Android tablet)

**Name: RideWala** (રાઇડવાલા, राइडवाला), final since 30 December 2026. It replaces "Bhopu" and "Raasta Raja" everywhere the player can see it. Tagline "Apna Sheher. Apni Sawari. Apni Kamai.", in English also "Drive. Ride. Earn. Explore." Never changed with a name: package id `com.bhopu.game`, signing key, repository, folder and class names, save file `raasta_raja_save.json`. APKs are called `RideWala-<version>.apk`. Pictures: `tools/brand/make_brand.py` from `art/brand/ridewala_logo_owner.png`. The word ભોંપુ in texts means a horn and stays.

**Tone:** funny. After a crash the driver says a short, original joke in the style of Indian social-media humour. Never copy a real meme line, film dialogue, song, creator's catchphrase or a real person's voice. No insults to any community, religion, caste, gender, region or profession, no politics, no swearing, nothing about injury or death.

**Before you work, load the skills the owner added that fit your job** with the Skill tool: `anthropic-skills:game-scene-preservation`, `anthropic-skills:photorealistic-game-environment`, `anthropic-skills:pbr-material-optimization`, `anthropic-skills:realistic-road-and-building-textures`, `anthropic-skills:realistic-lighting-and-shadow-enhancement`, `anthropic-skills:mobile-game-performance-optimization`, `anthropic-skills:android-fps-and-memory-profiling`.

**Usage is limited: work economically, few pictures, short reports.**

## New contracts
**Third vehicle, "car"**: an original Indian hatchback.
- Model `assets/vehicles/car.glb`, same node and material contract as the bike and auto, plus wheels `WheelFL`, `WheelFR` (each under its own steer pivot `SteerFL`, `SteerFR`), `WheelRL`, `WheelRR`; `SteerPivot` holds the steering wheel `Handlebar` with `HandL`, `HandR`. RIGHT-hand drive: `SeatDriver` on the right front, `SeatPassenger` at the rear left. Wheelbase 2.40 m, track 1.45 m, wheel radius 0.29 m, overall 3.70 L x 1.65 W x 1.50 H. Max 32k triangles.
- Scene `vehicles/car.tscn`; ride kind string `"car"`; person animations `drive_car`, `sit_car`; sounds `engine_car_{idle,low,mid,high}`, `horn_car`.
- UiSettings key `vehicle` may be `"auto"`, `"bike"` or `"car"`.

**rides/** `class_name TrafficRules extends Node`: `func setup(vehicle: Node3D, world: Node, wallet: Wallet) -> void`, `func tick(dt: float) -> void`, `signal memo_issued(memo: Memo)`. `class_name Memo extends RefCounted`: `kind: String` ("signal", "wrong_side", "speeding"), `fine_paise: int`, `number: int`, `title_key`, `joke_key`. A red light crossed gives a memo at once. The fine leaves the wallet through the ledger and may not push the balance below zero: the rest becomes `dues_paise`, taken from the next earnings. Fair play: no memo for yellow, for being pushed, for stopping just over the line, or twice for one crossing.

**audio/** `class_name DriverQuips extends Node`: `func bind(vehicle: Node3D, rules: TrafficRules) -> void`, `signal said(text_key: String)`. Picks a line by event (`crash_small`, `crash_big`, `crash_animal_near`, `memo`, `near_miss`, `long_jam`, `pothole`), never the same twice in a row, minimum 6 s apart, and speaks it with the phone's own voice through DisplayServer.tts_* in the chosen language (fallback: Hindi voice for Gujarati text written in Devanagari, then text only). UiSettings key `voice_jokes` (default on).

**ui/** `Hud.show_memo(memo: Memo)`: a funny official-looking slip that slides in with a camera flash and leaves by itself after about 4 s without covering the road or taking controls; `Hud.driver_says(text_key: String)`: a small speech bubble by the driver.

---
# Voice and comedy audio, 29 December 2026 night (owner's request)

Goal: funny, natural, never tiring. Everything is recorded beforehand with free offline tools and shipped as small OGG files: no speech engine, network or paid service at run time. Original lines only: no film dialogue, no known meme line, song, celebrity or real person's voice. No insults to any community, religion, caste, gender, body, region or profession; no swearing, politics, injury or death. Gujarati is what an Ahmedabad street sounds like, Hindi is everyday Hindi, English is Indian English.

## Files (the contract between the two halves)
- `game/audio/voice/lines.csv`, UTF-8, one row per line: `id,event,role,sex,age,mood,weight,en,gu,hi`. `role`: driver, passenger, pedestrian, traffic, shopkeeper. `sex`: m, f, any. `age`: young, adult, elder, any. `mood`: happy, laugh, surprise, angry, frustrated, calm, scared, sarcastic. Gujarati in Gujarati script, Hindi in Devanagari. The text is also the subtitle.
- `game/audio/voice/voices.json`: `{voice_id: {role: [..], sex, age, bodies: [HumanBody ids that may use it]}}`. Each of the 12 bodies has at least one fitting voice in every language; the player's driver keeps one voice.
- `game/assets/voice/<lang>/<line id>__<voice id>.ogg`: mono, 24 kHz, about 32 kbit/s, no silence at either end, equal loudness.
- `game/assets/voice/clips.json`: `{line id: {lang: [{"v": voice id, "s": seconds, "m": mouth}]}}`; `mouth` is a string of digits 0 to 9, 20 per second: how far the mouth is open.
- `game/assets/audio/comic_*.wav|ogg`: comic effects (original, synthesised).
- Budget: all voice files together at most 14 MB, clips.json at most 300 KB.

## Events
`offer_accept greet_passenger otp_wrong otp_ok ride_start ride_chat ride_slow speeding harsh_brake harsh_turn wrong_turn pothole breaker crash_small crash_big near_miss memo_signal memo_speeding memo_wrong_side long_jam red_light_wait arrive pay_cash pay_upi tip low_rating high_rating cancel rain night horn_spam ped_dodge ped_horn ped_chat ped_greet traffic_honked traffic_cut_off traffic_jam shop_call`

## Code: `game/audio/voice/`
- `class_name VoiceBank extends RefCounted`: reads the files, `pick(event, role, voice_id_or_filter, lang) -> clip` with memory of what was played (a line does not come back before at least 60% of its pool, or 90 s, have passed), loads streams when needed and keeps a small cache.
- `class_name VoiceDirector extends Node`: `bind(main)`; listens to the existing signals, decides who speaks. One line at a time near the player, at most two far ones; priority (crash > memo > near miss > ride > chat); quiet gaps; nobody talks over the passenger's important lines; bubble text through `Hud.driver_says` or its successor. `signal said(line_id, role)`.
- `class_name VoiceSpeaker extends AudioStreamPlayer3D`, pooled (at most 4), follows the speaker's head, distance falloff about 3 to 28 m, small random pitch, muffled by low-pass far away.
- Lip sync: `HumanAvatar.speak(mouth: String)` drives the blend shape `mouth_open` (0 to 0.4) and stops by itself.
- Buses: Master, Vehicle, City, and new Voice and Comic. Settings keys `volume_voice`, `volume_comic`; ducking of City and Vehicle by about 4 dB while a voice speaks.
- The phone's own TTS is no longer used (it sounds robotic).
- Cost: under 0.15 ms of script per frame, no hitch above 2 ms when a clip starts.

---
# Accidents and emergency response, 29 December 2026 night (owner's request)

Goal: after a real collision the street reacts like a real street: people stop, gasp, gather, help and phone; traffic slows and jams; police and an ambulance come through the traffic when it is serious; then everything returns to normal. **Never graphic:** no blood, wounds, broken limbs or death. Whoever is hurt falls, stays awake, moves and is helped. No jokes about somebody who is hurt: comic lines and comic sounds are off from severity 2 until the scene is cleared. People still step clear whenever they can; being touched by a vehicle is the exception (no time, no room), never something the game rewards.

## Severity
0 scrape (below 2.5 m/s, no person): as today. 1 bump (2.5 to 5 m/s, or a person nudged below 2 m/s): gasps, honking, scratches, an argument. 2 crash (5 to 9 m/s, or a person knocked over): crowd, police, dents, cracked glass, warning or fine. 3 serious (above 9 m/s, or a person hit above 5 m/s): police and ambulance, smoke, the vehicle needs a push start or a short repair (at most 12 s, never a dead end). An active ride continues or is cancelled fairly; the player can always drive on, but leaving a severity 2 or 3 scene without stopping costs more.

## Parts and owners
**Art** `game/assets/vehicles/police_car.glb`, `ambulance.glb` (original generic designs, no real force's emblem; "POLICE" in English, Gujarati and Hindi; ambulance white and red with a six-armed star of our own; light bar with materials `BeaconA`, `BeaconB`; doors `DoorRearL`, `DoorRearR` on the ambulance; at most 9k triangles, plus `LOD1` below 1.5k; nose along -Z, origin on the ground between the axles, wheels as separate nodes), `game/assets/props/stretcher.glb`, `cone.glb`, `barrier.glb`, `glass_bits.glb`; new bodies `m7_police`, `w7_police`, `m8_medic`, `w8_medic` through `art/people` (roles in `people.json`: `"duty": "police"|"medic"`; `HumanBody.pick` never gives them to ordinary roles; khaki uniform without a real badge; medic with a light blue tunic). Player vehicles: damage look without new models: `game/vehicles/damage_look.gd` (`class_name DamageLook extends Node`: `bind(v: RideVehicle)`, `add(at: Vector3 (local), strength: float)`, `repair()`, `level: float`): dents as vertex pushes or a shader mask, scratches, glass cracks, smoke from a fixed small pool.
**Motion** new clips for all bodies: `stumble`, `fall_side_l`, `fall_side_r`, `fall_back`, `lie` (loop, awake, moving), `sit_hurt` (loop, holds the knee), `get_up`, `limp`, `kneel_help` (loop), `shock` (hands to the head), `point`, `film_phone` (loop), `wave_over` (loop, calls for help), `argue` (loop), `stop_hand`, `wave_on` (loop, traffic police), `notebook` (loop), `salute`, `carry` (walking loop, hands on a stretcher), `lie_stretcher` (loop). `HumanAvatar.play()` knows them. `HumanCrowd` gets `film_phone`, `shock`, `point`.
**Logic** `game/incident/`: `IncidentDirector` (`bind(main)`, `report(kind, at, strength, victim)`, `signal stage_changed(stage, incident)`, stages IMPACT, REACTION, CALLED, RESPONSE, ON_SCENE, CLEARING, OVER; one scene at a time, a second crash nearby joins it), `Incident`, `EmergencyVehicle` (drives the road graph with right of way: agents ahead pull aside, red lights are passed with care; never appears or vanishes in view), `CrowdScene` (who stops, gathers in a loose ring 3 to 6 m away, films, phones, helps, argues, leaves; no two alike), `TrafficScene` (slow zone, blocked lane, officer waves traffic past, horns, back to normal), `Victim`. Hospital: nearest pack landmark of type `hospital`, otherwise the point of the road graph farthest from the scene; no city name in code.
**Audio** events added to `lines.csv`: `acc_gasp acc_shout acc_help acc_call acc_crowd acc_blame acc_victim_ok acc_victim_hurt acc_driver_sorry police_arrive police_ask police_warn police_fine police_move medic_arrive medic_ask medic_calm medic_go acc_over`; sounds `siren_police`, `siren_ambulance` (loops, original two-tone patterns), `crash_small|big`, `glass`, `skid_long`, `crowd_murmur` (loop), `radio_chirp`.

## Cost
Nothing of this runs without an incident except the collision signals. At most 12 close-up people at a scene (fewer when the governor is at step 5 or more), 2 emergency vehicles, 1 light per emergency vehicle or none on Low. Budget during a scene: 1.0 ms of script per frame.

---
# Meme audio, second stage, 30 December 2026 (owner's request)

Reference studied for its mechanics only (event-triggered lines, a switch for cheekier language, the player's own clips): deliverykalesh.org. None of its audio, lines or names are used.

## New in data
- `lines.csv` gets a last column `tone`: empty = clean, `cheeky` = only heard in Unfiltered Mode. Cheeky means street-smart teasing and mild words an Ahmedabad auto driver says in front of his aunt (gadhedo, dobo, bewakoof, nalayak and the like). Never abuse, sexual words, slurs, or anything against a community, religion, caste, gender, body, region or profession. All other tone rules stay.
- New events: `drift overtake overtaken police_near police_chase police_escape mission_done mission_failed goal_step combo_calm stunt_jump cow_ahead uturn_wrong pickup_wait engine_dead refuse_offer day_record`.
- Meme music: `game/assets/audio/meme/*.ogg`, own short pieces (2 to 6 s stings, plus three quiet loops of 25 to 40 s for the background): dhol drop, flute surprise, wedding-band brass gag, suspense tabla, victory shehnai, defeat harmonium, chase groove, sleepy raga, kite-day groove. `meme.json`: `{file: {events: [..], kind: "sting"|"loop", s: seconds}}`.

## New in code
- `MemeAudio` = the present VoiceDirector plus: stings by event, background loops, and settings `meme_audio` (on/off: comic lines, comic sounds and stings; the plain useful lines stay), `meme_mode` (`clean` default, `unfiltered`), `voice_language` (`auto` = as the menu, en, gu, hi), `volume_music`. Loops duck by 8 dB under speech and stop while it is serious.
- Custom packs: folders in `user://meme_packs/<name>/` and, through the Android file picker, single files. A clip is bound to an event by its file name (`crash_big_1.mp3`) or in the pack screen. MP3, WAV and OGG, at most 8 s and 2 MB each, at most 60 clips. Checked while loading, never on the main thread for long, broken files are reported and skipped. The player's clips take the place of the comic line of that event; `replace` or `mix` per pack. Nothing is uploaded anywhere.
- Cost as before: 0.15 ms of script per frame, 2 ms to start a clip, at most 12 MB of audio in memory.

### Height of the road
Everything stood at y 0 until bridges came. Use `world.layout.lift(Vector2)` or `lift3(Vector3)` for the ground height, never a plain 0. A road added to a finished city pack gets `"late": true` and goes to the end of the list; nothing that exists may move.

## The APK is not the project
Godot 4.8 dropped every list in the city packs (wall and trim colours, languages, traffic by hour) when it turned `.tres` files into binary ones for the APK. All versions up to 0.8.0 were played like that: grey houses, English place names only, full traffic at night. `editor/export/convert_text_resources_to_binary=false` stops it, and `tools/check_export.sh <apk> <imported copy>` proves for every release that nothing was lost. Wall colours draw from their own random numbers (`BuildingKit.tint_rng`), so the houses stand where players have always seen them.
