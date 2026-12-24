class_name Places
extends RefCounted
## The places one can own on the street. All have the garage's room; they differ in their wiring and their air.
## `x` is where each stands in the town, `circuit` the breaker's watts as bought and rewired, `air` how fast
## the room loses heat by itself. build_garage.py puts their walls at the same `x`.

const LIST := {
	"garage": {"name": "The garage", "x": 0.0, "price": 0.0, "circuit": [650.0, 2400.0], "air": 1.0},
	"workshop": {"name": "The brick workshop", "x": -11.0, "price": 6000.0, "circuit": [4800.0, 9600.0], "air": 1.5},
}


static func x(id: String) -> float:
	return float(LIST[id].x)
