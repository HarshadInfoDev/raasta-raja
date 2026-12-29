extends Node
## Global events between areas. Logic classes must not use this directly; scene-level nodes may.
signal ride_state_changed(state: int, ride: Object)
signal wallet_changed(balance_paise: int, delta_paise: int, reason: String)
signal player_collided(strength: float)
signal toast(message_key: String, args: Dictionary)
signal horn_pressed(active: bool)
