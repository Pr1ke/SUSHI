class_name SimRateProbe
extends Node
## Debug check that game time keeps pace with wall-clock time at the current
## speed (M0-02 acceptance: 4× runs 4× as fast, within 1%).
##
## [SimDriver] adds it when started with [code]--sim-rate-probe=<seconds>[/code]:
## [codeblock]
## tools/run.ps1 -GameArgs '--sim-speed=4','--sim-rate-probe=60'
## [/codeblock]
## After [member duration_sec] wall seconds it prints the measured ratio
## (ticks run ÷ ticks expected at the speed) and quits with exit code 0 when the
## ratio is within [member tolerance], 1 otherwise. Don't change speed while it runs.

## Wall-clock seconds to measure.
var duration_sec: float = 60.0
## Allowed relative error of the ratio.
var tolerance: float = 0.01

var _start_usec: int = -1
var _start_world_tick: int = 0
var _start_clock_ticks: int = 0
var _speed: float = 1.0


func _process(_delta: float) -> void:
	var world: SimWorld = SimDriver.world
	if _start_usec < 0:
		# Start on the first frame, after SimDriver has run its own ticks.
		_start_usec = Time.get_ticks_usec()
		_start_world_tick = world.tick
		_start_clock_ticks = world.clock.ticks
		_speed = SimDriver.effective_speed()
		print("[sim-probe] measuring %.0f s at %.2fx" % [duration_sec, _speed])
		return
	var wall: float = float(Time.get_ticks_usec() - _start_usec) / 1000000.0
	if wall < duration_sec:
		return
	var ticks: int = world.tick - _start_world_tick
	var clock_ticks: int = world.clock.ticks - _start_clock_ticks
	var expected: float = wall * GameClock.TICKS_PER_REAL_SECOND * _speed
	var ratio: float = float(ticks) / expected if expected > 0.0 else 0.0
	var ok: bool = absf(ratio - 1.0) <= tolerance
	print("[sim-probe] speed %.2fx, wall %.3f s, ticks %d (clock %d, %.2f game min), expected %.1f, ratio %.5f -> %s"
			% [_speed, wall, ticks, clock_ticks, GameClock.minutes_from_ticks(clock_ticks), expected, ratio,
			"PASS" if ok else "FAIL"])
	set_process(false)
	get_tree().quit(0 if ok else 1)
