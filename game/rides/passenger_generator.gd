class_name PassengerGenerator
extends RefCounted
## Makes fictional passengers. Same generator state in, same passenger out.

const MOODS: PackedStringArray = ["hurry", "talkative", "student", "family", "calm"]
const NAMES: PackedStringArray = [
	"Meena Patel", "Hetal Shah", "Jignesh Solanki", "Bhavna Trivedi", "Kiran Parmar", "Nilesh Chauhan",
	"Imran Shaikh", "Farida Pathan", "Salma Mansuri", "Yusuf Ansari", "Harpreet Gill", "Gurdeep Sandhu",
	"Lakshmi Iyer", "Karthik Raman", "Divya Menon", "Suresh Naidu", "Revathi Reddy", "Anitha Gowda",
	"Joseph Fernandes", "Maria D'Souza", "Thomas Kurian", "Sunita Yadav", "Ramesh Gupta", "Pooja Mishra",
	"Vikas Tiwari", "Neha Saxena", "Snehal Kulkarni", "Prakash Jadhav", "Ashwini Pawar", "Tushar Deshmukh",
	"Ananya Sen", "Subrata Ghosh", "Debjani Roy", "Bikash Mohanty", "Rituparna Das", "Lalrin Hmar",
	"Tenzin Dolma", "Mahendra Rathore", "Kavita Meena", "Deepak Bisht",
]


## Returns name, mood, rating (3.6 to 5.0) and look_seed, which Person.setup() can use.
static func generate(rng: RandomNumberGenerator, vehicle_kind: String) -> Dictionary:
	var mood: String = MOODS[rng.randi_range(0, MOODS.size() - 1)]
	# A family with luggage does not fit on a bike.
	while vehicle_kind == "bike" and mood == "family":
		mood = MOODS[rng.randi_range(0, MOODS.size() - 1)]
	return {
		"name": NAMES[rng.randi_range(0, NAMES.size() - 1)],
		"mood": mood,
		"rating": rng.randi_range(36, 50) / 10.0,
		"look_seed": rng.randi_range(1, 1 << 30),
	}
