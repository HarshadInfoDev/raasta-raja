# Conventions and contracts (read fully before writing anything)

**Game:** Raasta Raja, a multi-city Indian ride-hailing DRIVER simulator. Android first, iOS later. Ahmedabad is only the first city pack: never hard-code a city.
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

**ui/** `ui/hud.tscn` (`class_name Hud extends CanvasLayer`): `func bind(vehicle: RideVehicle, rides: RideManager, world: Node) -> void`, exposes `var driver_input: DriverInput` filled by touch controls and keyboard. Text through `tr()` with `ui/strings.csv` (keys, en, gu, hi).

**audio/** `class_name VehicleAudio extends Node3D`: `func bind(v: RideVehicle, kind: String) -> void`; `class_name CityAmbience extends Node`. Sounds synthesised by `tools/make_audio.py`, saved as mono 22 or 44 kHz WAV in `assets/audio/`.

If another area is not finished, build a small private mock in your own tests folder that follows the contract. Do not create files in other people's folders.

## Git
Do NOT run git. The lead commits. Report honestly: what you ran, what passed, what is weak, exact file list.

---
# Update, 29 December 2026 evening (owner's feedback after playing 0.1.1 on an Android tablet)

**New name: Bhopu** (ભોંપુ, भोंपू, "horn"). It replaces "Raasta Raja" everywhere the player can see it. Tagline idea: "Horn vagado, side lo!". Package id `com.bhopu.game`. Folder and class names stay.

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
