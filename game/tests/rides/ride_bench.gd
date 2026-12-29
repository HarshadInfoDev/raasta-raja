extends Node
## One vehicle, one world and one RideManager, with a driver that can bring the ride to any state.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const FakeWorld := preload("res://tests/rides/fake_world.gd")

var car: FakeVehicle
var world: FakeWorld
var rides: RideManager
var lines: PackedStringArray = []
var states: PackedInt32Array = []
var ends: PackedInt32Array = []
var ended: Ride
var dt: float = 1.0 / 20.0


func start(path: String = "", rng_seed: int = 7, tidy: bool = true) -> void:
	car = FakeVehicle.new()
	add_child(car)
	world = FakeWorld.new()
	world.graph.vehicle = car
	add_child(world)
	rides = RideManager.new()
	add_child(rides)
	rides.save_path = path
	if tidy:
		rides.rules.cancel_chance = 0.0
		rides.rules.wrong_pin_chance = 0.0
	rides.state_changed.connect(func(s: int, _r: Ride) -> void: states.append(s))
	rides.passenger_said.connect(func(k: String, _a: Dictionary) -> void: lines.append(k))
	rides.ride_ended.connect(func(r: Ride, why: int) -> void:
		ends.append(why)
		ended = r)
	rides.setup(car, world, rng_seed)


## Like the system killing the app: nothing gets a chance to save.
func kill() -> void:
	for c: Node in [rides, car, world]:
		remove_child(c)
		c.free()


func pass_time(seconds: float) -> void:
	var until: int = ceili(seconds / dt)
	for i in until: rides.tick(dt)


## One tick of a sensible driver who answers every prompt.
func drive_step(top_mps: float = 9.0) -> void:
	match rides.state:
		RideManager.State.OFFLINE: rides.go_online()
		RideManager.State.OFFERED: rides.accept()
		RideManager.State.TO_PICKUP, RideManager.State.DRIVING:
			car.drive_to(rides.target_stop().position, top_mps, dt)
		RideManager.State.OTP: rides.submit_otp(rides.ride.otp)
		RideManager.State.BOARDING: rides.boarding_finished()
		RideManager.State.PAYMENT: rides.collect_payment()
		RideManager.State.RATING: rides.finish_rating(5)
	rides.tick(dt)


## Drives on until the machine is in `goal`. False if that takes over an hour of game time.
func reach(goal: RideManager.State) -> bool:
	for i in int(3600.0 / dt):
		if rides.state == goal: return true
		drive_step()
	return false
