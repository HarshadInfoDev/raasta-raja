# TASKS

Status words: `todo`, `doing`, `done`, `blocked`. A task is `done` only after it was run and checked.
Each phase ends with a run, screenshots, zero console errors, an Android build, an honest report, and the owner's approval.

## Phase 0: audit and plan

- [x] Inspect the PC and connected tools
- [x] Check current Unity, Google Play and Apple requirements
- [x] Design, architecture, risks and costs in GAME_DESIGN.md
- [x] Licence rules in ASSET_LICENSES.md
- [ ] Owner answers the five questions
- [ ] Owner approves the plan

Not done in Phase 0: nothing was installed, no Git repository exists yet, OSM data for Zone 1 was not checked, and no reference photos were collected.

## Phase 1: feel test

### 1A. Set up

- [ ] RAM upgraded to 16 GB (owner)
- [ ] Project folder on the C: SSD and a working terminal for Claude on this PC
- [ ] Install Git and Git LFS
- [ ] Install the Unity CLI, then Unity 6.7 LTS with Android support (SDK, NDK and JDK come with it)
- [ ] Unity sign-in, Personal licence and Editor terms (owner says yes, then completes the sign-in page)
- [ ] Create the URP project, first commit, private remote backup
- [ ] Empty scene running on the owner's phone. **Stop and fix here if this fails**
- [ ] Gujarati and Hindi text test on the phone

### 1B. Bike

- [ ] Test track: straight, 8 m, 15 m and 30 m curves, figure of eight, speed breaker, pothole, wet patch, slope
- [ ] Input layer with buttons, wheel and tilt
- [ ] Raycast-wheel core with automated tests for rest height, braking distance and lean angle
- [ ] Original bike model with LODs, materials, lights, indicators and working dials
- [ ] Rider with hand and foot IK
- [ ] Chase and first-person cameras
- [ ] Layered engine, horn, wind and tyre sound
- [ ] Android haptics

### 1C. Auto-rickshaw

- [ ] Three-wheel handling with warning lean
- [ ] Original auto model, cabin and driver pose
- [ ] Sound and haptics

### 1D. Gate

- [ ] 60 FPS for 10 minutes on the mid-range phone, or an honest number and the cause
- [ ] First visible response within 100 ms of touch
- [ ] Three people drive both vehicles and score the feel; the average must be 8 or more
- [ ] Score sheet: visuals, driving feel, animation, sound, UI, performance

## Phase 2: vertical slice (Zone 1)

- [ ] Fix the Zone 1 boundary and audit OSM roads, one-ways, signals and building heights
- [ ] OSM importer and road-graph validator
- [ ] Grey-block drive through the whole zone before any art
- [ ] Lighting test: moving sun with blended probes, on the phone
- [ ] Building kit, street props and landmarks
- [ ] Chunk streaming with no visible loading
- [ ] Traffic, signals, pedestrians, cows and dogs
- [ ] Ride state machine with tests for every exit and for resume after a kill
- [ ] One passenger, full boarding, OTP, dialogue, payment and rating
- [ ] HUD, phone Home, Requests and Navigation, with OSM credit on the map
- [ ] Gate: a new player finishes one ride without help

## Phase 3: depth

- [ ] Remaining five vehicles
- [ ] Economy, garage, fuel and charging, service, puncture, wash, parking, fines
- [ ] Passenger moods and dialogue in three languages
- [ ] Weather and full day cycle

## Phase 4: breadth

- [ ] More zones, one at a time
- [ ] Levels, missions, streaks, heat map, achievements
- [ ] Hired drivers and fleet
- [ ] Events, free drive, photo mode, tutorial

## Phase 5: quality

- [ ] Device matrix, 30 minute heat test, memory test
- [ ] Accessibility pass
- [ ] Bug fixing and save-migration tests
- [ ] Decide on iOS

## Phase 6: release

- [ ] Signed AAB, 16 KB check on every native library
- [ ] Privacy policy, data safety, age rating, store art
- [ ] Closed test: at least 12 testers, 14 days in a row
- [ ] Publish the OSM-derived dataset with its licence
- [ ] iOS build, only with a Mac and Apple account

## Working roles

One lead owns integration and the main branch. Map, Vehicle, Art, Gameplay, UI, Audio and QA work in separate folders matching the assemblies, one role at a time on this PC, because it cannot run several Unity Editors at once.
