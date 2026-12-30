# GAME DESIGN AND ARCHITECTURE

Status: Phase 0 draft, 29 December 2026. Nothing in this document has been built yet.
Every number marked "start value" is a first guess to be tuned by playing, not a measured result.

## 1. The game in one paragraph

A ride-hailing driver simulator set in compact, recognisable Indian cities. Ahmedabad is the first city; every city is a separate data pack, so more can be added without changing game code. The player goes online in an in-game phone, accepts a request, drives through Indian traffic to the pickup, checks an OTP, delivers the passenger, and gets paid and rated. One old bike grows into a fleet. All rides, passengers and money are fictional.

### Pillars, in priority order

1. **Driving feels right.** If the bike and auto are not enjoyable on an empty test road, nothing else gets built.
2. **Each city is clearly itself.** Road layout, landmarks, signs, sounds and driving habits, never one generic city with a new name.
3. **Every passenger is a small story.** A ride has a mood, a line of dialogue and a consequence.
4. **Honest progress.** Good driving earns more. No pay-to-win and no gambling mechanics.

## 2. Name and brand

**RideWala**, chosen by the owner on 30 December 2026, without a subtitle. Tagline: "Apna Sheher. Apni Sawari. Apni Kamai."; English line: "Drive. Ride. Earn. Explore." The logo is the owner's (rickshaw, bike and taxi over the word); its rickshaw is the launcher icon. Colours: night #000620, marigold, ivory, green. The brand names no city, so every new city pack fits under it.

Searches on that day found no game or app called RideWala, but many near ones: Auto Wala, AutoWala (whose slogan is "Drive. Ride. Earn."), Rickshaw Wala, Taxi Wala, Cab Wala. A trademark search (ipindia.gov.in, classes 9 and 41) is still needed before Google Play. The store title may have 30 characters. Earlier names: Bhopu, Raasta Raja.

**Do not call the player "Captain".** Rapido uses that word for its real drivers and in the name of its driver app. The game will use **Saarthi** instead. This is the one change I recommend to the original brief on brand grounds.

Brand direction: deep indigo and marigold, with kite-paper shapes as the graphic motif. Avoid yellow and black together, black and white minimalism, and lime green, which are associated with existing ride apps. Fictional payment name: **ChukaviQR** (never "UPI", which is a real scheme's name). Fictional bus system, fuel company, police markings and number-plate format.

## 3. Key decisions

| Topic | Decision | Reason |
|---|---|---|
| Engine | **Godot 4.8 stable** (MIT licence), changed from Unity on 29 December 2026 | Everything must be free and run in the cloud with approvals from a phone. Unity's servers are blocked in the cloud workspace and it needs an account and licence sign-in. Godot was downloaded, checked against its checksums, and produced a signed API 36 APK here |
| Language | Typed GDScript | No extra toolchain for Android |
| Rendering | Godot Mobile renderer (Vulkan) | Mobile first |
| Android | Target API 36, minimum API 24, ARM64 only | API 36 is the current Play rule; 24 is Godot's floor |
| iOS | Later, needs a Mac with Xcode | Not tested |
| UI | Godot Control nodes | Built-in text shaping handles Gujarati and Hindi; must be checked in screenshots |
| Vehicle physics | Our own raycast-wheel model on RigidBody3D with Jolt | A bike and a three-wheeler need lean and tip control |
| Traffic | Lane-following agents on the road graph, no navmesh | Predictable and cheap |
| Map | Offline OpenStreetMap importer producing chunks | No runtime map service, works offline |
| Order of platforms | Android first, iOS from Phase 6 | No Mac is available today |

## 4. Ride loop

```
Offline -> Online -> Offered -> Accepted -> ToPickup -> Waiting -> OtpCheck
        -> Boarding -> Driving -> Arrived -> Payment -> Rating -> Online
Exits: Declined, TimedOut, PassengerCancelled, DriverCancelled, WrongPin, VehicleFailed
```

One state machine owns this. Every state has an entry, an exit, a time-out and a save rule, so the game can be killed at any moment and resume correctly.

- **Offer card:** pickup distance, estimated fare, passenger rating, ride type, 15 second timer.
- **OTP:** passenger says or shows four digits, the player taps them in. A wrong code allows a retry, never a fail.
- **Wrong pin:** the passenger is up to 120 m away and sends a chat hint.

### Fare

`gross = (base + km rate x distance + minute rate x time) x surge`
`player gets = gross - commission + tip`

| Start values | Base | Per km | Per minute | Commission | Running cost per km |
|---|---|---|---|---|---|
| Bike | 20 | 8 | 1.0 | 15% | 2.2 |
| Auto | 30 | 14 | 1.5 | 15% | 3.8 |
| Hatchback | 55 | 18 | 2.0 | 18% | 7.0 |

Worked example, bike, 2.0 km, 5 minutes, no surge, tip 5: gross 41.00, commission 6.15, player gets 39.85.

### Pace check for a 2 x 2 km zone

Assumes a 1.8 km ride, 0.5 km pickup, 45 seconds of stops and dialogue, 1.1 average surge and a tip of 4.

| Vehicle | Average speed | One full cycle | Rides per real hour | Net per real hour |
|---|---|---|---|---|
| Bike | 26 km/h | 6.1 min | 9.9 | about 347 |
| Auto | 22 km/h | 7.0 min | 8.5 | about 459 |
| Hatchback | 22 km/h | 7.0 min | 8.5 | about 646 |

A six to seven minute cycle suits a phone session. Down payments (start values) of 1,000 for a scooter, 3,000 for an auto and 8,000 for a hatchback give roughly 3, 9 and 17 hours of play before mission bonuses. The rest is a fixed in-game instalment, which can never be bought with real money.

### Rating

| Factor | Weight | Measured from |
|---|---|---|
| Safety | 35% | Collisions, wrong side, signals, helmet or seatbelt |
| Smoothness | 25% | Peaks in braking, cornering and vertical jolt |
| Time | 20% | Actual time against the traffic-adjusted estimate |
| Route | 10% | Distance against the suggested route |
| Cleanliness | 10% | Vehicle dirt level |

Moods change the weights: a passenger in a hurry cares more about time, a family with luggage about smoothness.

## 5. Driving model

### Shared core

Each wheel casts a ray, solves spring and damper force, then produces grip from slip through a simple curve. Vehicle forces run at a fixed 60 Hz with two internal substeps. Rendering interpolates. All values live in one `VehicleSpec` asset per vehicle.

| Vehicle | Mass with driver (start) | Top speed (start) | Character |
|---|---|---|---|
| Bike | 190 kg | 90 km/h | Quick, leans, nervous on wet paint |
| Scooter | 180 kg | 75 km/h | Smooth automatic pull, small wheels feel potholes |
| Auto-rickshaw | 420 kg | 55 km/h | Handlebar steering, light front, tips in fast turns |
| E-rickshaw | 400 kg | 25 km/h | Silent, instant torque, slow |
| Hatchback | 950 kg | 130 km/h | Light, some roll, easy to park |
| Sedan | 1,200 kg | 150 km/h | Stable, longer |
| SUV | 1,750 kg | 150 km/h | Heavy, tall, clear roll and nose dive |

**Bike.** Balance is assisted: the target lean is `atan(v^2 / (g x r))`. Test targets: 25 degrees at 30 km/h on a 15 m radius, 23 degrees at 40 km/h on 30 m. Below about 8 km/h the rider puts a foot down. Counter-steer is visual only.

**Auto.** With a 1.15 m track and a centre of mass at 0.62 m, the inner wheel should lift at about 0.56 to 0.60 g, which is close to 24 km/h on an 8 m radius. An assist slows the roll so the player gets a warning lean before a real tip.

**Input latency target:** first visible vehicle response within 100 ms of touch on a real phone, measured with high-speed video.

### Controls, camera and haptics

- Buttons, on-screen wheel, or tilt; sensitivity, dead zone and assists adjustable for each.
- Seven views for every vehicle (`ChaseCamera`): chase, wide, driver, dashboard, bonnet, cinema, free look. A tap changes, holding the button opens the choice; views glide. One finger on the road looks round, two change the distance. Distance, lens and shake are settings.
- Haptics through a small native layer: Android vibration effects and iOS Core Haptics. Separate patterns for engine start, braking, pothole, speed breaker, collision, ride accepted and payment. The iOS half needs a Mac and an iPhone to test.

## 6. Ahmedabad map

### Pipeline

```
OSM extract -> clean and validate -> road graph (lanes, one-ways, signals, U-turns, limits)
            -> road and junction meshes (Blender/C#) -> building lots + modular kit
            -> hand-built landmarks -> 128 m chunks with 3 LODs -> Addressables
```

- Zone 1 is about 2 x 2 km around the Riverfront, Ellis Bridge and Ashram Road. The exact boundary is fixed in the first map task, after checking how complete the OSM data is there. **I have not checked that data yet.**
- The brief calls this the "Phase 1 zone", but it is built in Phase 2. These documents call it **Zone 1**.
- The historic steel Ellis Bridge stands beside newer road bridges. Vehicles should use the newer spans; the old one is a landmark. Confirm this against current photos before modelling.
- Traffic drives on the left. Lane direction, turn rules and default speed limits must be hand-checked where OSM tags are missing.
- Blosm can also import Google 3D tiles. **That feature must never be used here.**

### OpenStreetMap licence

- Show "(c) OpenStreetMap contributors" on the map screen and in the credits, with the licence link.
- A cleaned road graph made from OSM may count as a derivative database, which carries share-alike duties once the game is public. Plan: keep the OSM-derived road and building data in its own folder with no gameplay data mixed in, and publish that dataset under ODbL at release. This is a cautious reading, not legal advice.

### Building kit

60 to 80 modular pieces: apartment fronts, balconies, shop shutters, pol house fronts, compound walls, tea stalls, flyover parts, bus lanes, dividers, poles and wires, hoardings, trees, speed breakers and potholes. Shared trim sheets, 512 px per metre near the road and 256 px per metre above the first floor. Signs use fictional shop names in Gujarati, Hindi and English.

## 7. Living city

- Agents follow lanes, keep gaps and obey signals, plus a personality: patient, pushy, filtering bike, sudden-stopping auto, bus.
- Three detail rings: full physics near the player, simple motion further away, statistics only beyond that. All pooled.
- Density comes from area and hour curves. Cows and dogs are slow obstacles with a wide avoid radius.
- People and animals always step clear. If the player is about to hit one, the vehicle brakes itself and the ride rating suffers. No injury is ever shown.

## 8. Characters

- One shared humanoid skeleton. 8 bodies x 6 outfits x 4 heads gives enough variety for Zone 1.
- Hands stay on the controls with IK. Feet use IK when standing.
- Get-on and get-off clips are authored per vehicle, with an alignment step so nobody slides or teleports.
- Dialogue is data: mood x situation x language. About 120 short lines per language for the vertical slice.

## 9. Audio, time and weather

- Engine: four RPM loops with separate load and coast layers, plus intake and tyre sounds.
- Ambience by zone: river wind, traffic roar, market, temple, night insects. Mixer groups for engine, traffic, voice, UI, ambience and music.
- Clock: 1 game day is 48 real minutes (start value). Weather: clear, summer haze, monsoon rain, winter fog.
- Rain lowers grip to about 0.7 of dry (start value), darkens roads and adds puddle masks. Reflections come from probes, not screen-space tracing.

**A conflict in the brief:** fully baked lighting and a moving day cycle do not work together. Plan: one real-time sun, probe lighting baked for four times of day and blended, and ambient occlusion baked into the assets. This must be proven on a phone in Phase 2 before the whole zone is lit.

## 10. Interface

- **Driving HUD:** the picture between 20 and 80 % of the width and 16 and 56 % of the height belongs to the road (`test_glass.gd`). On top only a slim strip: turn, next signal with countdown, three keys. Below: steering, round street map, digital instrument (speed, limit, fuel or battery, fare), pedals, horn, lamps. Tablets draw it smaller.
- **In-game phone:** Home, Requests, Navigation, Earnings, Garage, Missions, Profile, Settings. It opens over the world and slows the game to a safe pause when parked.
- Minimum touch target 48 dp, safe-area aware, contrast at least 4.5:1, left-handed layout, text size option, colour-blind safe route colours.
- English, Gujarati and Hindi from the first screen, never added later.

## 11. Progression

Levels unlock ride types and zones. Daily missions, streaks, demand heat map, upgrades, paint and seat covers, then hired drivers and a fleet. Events: Navratri night rush, Uttarayan, Diwali, monsoon, match day. Free drive, photo mode and a tutorial of under five minutes. Passenger mode, leaderboards and multiplayer wait until the core is proven fun.

## 12. Architecture

Folders under `game/`: core, vehicles, characters, world, rides, audio, ui, assets, tests. The exact contracts between them are in CONVENTIONS.md, which is the source of truth.

- Logic classes are plain and testable, and never touch the global event bus. Scene-level nodes connect them.
- Money changes only through the wallet, which writes a ledger entry for each change.
- Save is versioned JSON with a checksum, written to a temporary file and then swapped, with one backup.
- A city is a CityPack resource plus its own assets. Nothing outside `world/` may know which city is loaded.

## 13. Performance budgets

These are our own targets. They become real only after profiling on a phone.

| Per frame or total | Low | Medium | High |
|---|---|---|---|
| Target frame rate | 30 | 60 | 60 |
| CPU and GPU time, each | 26 ms | 12 ms | 12 ms |
| Render scale | 0.65 to 0.8 | 0.75 to 0.9 | 0.85 to 1.0 |
| Visible triangles | 150k | 350k | 600k |
| SetPass calls | 60 | 100 | 150 |
| Real-time shadow distance | 0, blob shadow | 35 m | 60 m |
| Active AI vehicles, near + far | 8 + 12 | 15 + 25 | 22 + 38 |
| Total app memory | 800 MB | 1.2 GB | 1.6 GB |

First download target 200 MB or less, later zones as extra packs. Thirty minutes of play must not cause a sustained frame-rate drop from heat.

## 14. Art direction and reference list

Look: grounded realism with slightly warm, dusty light. Not photo-real, because that would miss 60 FPS and age badly.

Palette start: dust beige `#C9B08A`, asphalt `#4B4A48`, faded lime wash `#DCD3BE`, river grey-green `#7C8B80`, marigold `#F2A71B`, indigo `#2B2F77`.

Reference photos to collect. Our own street photos are best, because they are free of licence problems:

| Subject | Shots needed |
|---|---|
| Ashram Road | Driver's eye view at 9 am, 2 pm and 8 pm; junction, divider, bus stop |
| Ellis Bridge | Old steel spans from the side and end; both road bridges |
| Riverfront | Road level, lower walkway, railings, lamps, trees |
| Auto-rickshaw | Front, rear, both sides, dashboard, seat, roof seams, with a tape measure in frame |
| Common 100-125 cc bike | Same set. Used for proportions only, the design stays original |
| Street texture | Kerb, asphalt patch, pothole, speed breaker, shutter, wall stains |
| Wet road | The same junction in rain, for reflections and colour |

## 15. Risks

| ID | Risk | Level | Response |
|---|---|---|---|
| R1 | Work lives in a temporary cloud workspace | **High** | Push to a private GitHub repository after every step |
| R2 | The cloud has no graphics card, so frame rate cannot be measured there | High | Count triangles and draw calls in the cloud, measure real speed on the owner's phone |
| R3 | The full scope is studio-sized | **High** | Strict phase gates. Stopping after Phase 2 should still leave a complete small game |
| R4 | "8 out of 10" for hand-made animation and characters may not be reached with free tools | High | Say so in each report. Spend first on characters and motion if there is a budget |
| R5 | No phone was tested | High | Name one mid-range and one low-end Android before Phase 1 |
| R6 | OSM lane, signal and building-height data may be thin | Medium | Audit first, then hand-correct Zone 1 |
| R7 | Gujarati and Hindi letters may join wrongly | Medium | Check real sentences in screenshots |
| R8 | A Play Store AAB needs Google's Android SDK, which is blocked in the cloud today | Medium | Test APKs work now. Allow dl.google.com or build the AAB on the PC before release |
| R9 | Free AI asset plans restrict commercial use or downloads | Closed | Not used. All assets are made by us |
| R10 | No Mac means no iOS build or haptics test | Medium | Android first, decide in Phase 5 |
| R11 | OSM share-alike duties | Medium | Keep and publish that dataset separately |
| R12 | Resemblance to real vehicles, brands or people | Medium | Original designs, fictional signs and plates, review before each milestone |

## 16. Cost list

Owner's rule, 29 December 2026: **build everything free, use no paid service.**

| Item | Cost |
|---|---|
| Godot, Blender, Git, Python, Android signing tools | Free |
| Models, textures, sounds, animation | Free, made by us |
| Fonts | Free, Open Font Licence |
| Direct APK for testing | Free |
| Google Play account | US$25 once. Google charges this and there is no way around it. Only if the game goes on Play |
| Apple Developer Program | US$99 a year. Only for the App Store |

## 17. Store checklist

- **Android:** AAB, API 36, ARM64, 16 KB page support including every plug-in. A personal Play account created after 13 November 2023 needs a closed test with at least 12 testers opted in for 14 days in a row before production.
- **iOS:** Xcode 26 or later with the iOS 26 SDK today. Press reports say Apple moves to the iOS 27 SDK in April 2027. Building, signing, device tests and upload all need a Mac and a paid Apple account.
- Privacy policy, data safety form, age rating, credits. No location permission. No login in the first release, so no account-deletion flow is needed until one is added.
