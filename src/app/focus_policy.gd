class_name FocusPolicy
extends RefCounted
## Pure rules of the background runtime (TECH §6): which focus state the game is
## in, and what each state does to frame rate, rendering and the sim's tick
## budget. No engine calls, so tests drive it directly; the [code]FocusManager[/code]
## autoload feeds it the window's real focus and minimize flags and applies the
## result.
##
## [codeblock]
## var policy: FocusPolicy = FocusPolicy.new()
## var state: FocusPolicy.State = FocusPolicy.decide(focused, minimized, watch)
## Engine.max_fps = policy.fps_cap(state)
## RenderingServer.render_loop_enabled = FocusPolicy.renders(state)
## [/codeblock]

## Focus states (TECH §6). WATCH is a stub until watch mode exists (M4).
enum State {
	ACTIVE,     ## Window focused: v-sync, uncapped up to the monitor rate.
	UNFOCUSED,  ## Another window has focus, ours is still visible: low fps cap.
	MINIMIZED,  ## Minimized: nothing is drawn, the main loop only paces the sim.
	WATCH,      ## Watch mode (stub): compact window at a fixed 30 fps.
}

## Log names of [enum State], in enum order.
const STATE_NAMES: PackedStringArray = ["ACTIVE", "UNFOCUSED", "MINIMIZED", "WATCH"]
## Highest player speed (SimDriver.PLAYER_SPEEDS). Background tick budgets are
## sized so this speed keeps exact time at the state's frame cap.
const MAX_PLAYER_SPEED: float = 4.0
## Headroom factor on the ticks needed per frame at [constant MAX_PLAYER_SPEED].
const TICK_HEADROOM: int = 2

## [member Engine.max_fps] while ACTIVE. 0 means uncapped (v-sync limits it).
## [code]FocusManager[/code] copies the project's own setting here at startup.
var active_fps: int = 0
## [member Engine.max_fps] while UNFOCUSED. A player setting later (TECH §6, default 20).
var unfocused_fps: int = 20
## Main-loop rate while MINIMIZED. Nothing is drawn, so this only sets how often
## the sim and the views' [code]_process[/code] run.
var minimized_fps: int = 10
## [member Engine.max_fps] in WATCH mode (TECH §6: 30).
var watch_fps: int = 30
## Real seconds of stall at [constant MAX_PLAYER_SPEED] that the sim catches up
## on afterwards, instead of dropping the time, in every state except ACTIVE.
var background_stall_sec: float = 2.0


## The state for the window's current flags. Minimized wins over everything,
## watch mode wins over focus (the watch window usually sits unfocused next to
## a movie), and otherwise focus decides.
static func decide(focused: bool, minimized: bool, watch: bool) -> State:
	if minimized:
		return State.MINIMIZED
	if watch:
		return State.WATCH
	return State.ACTIVE if focused else State.UNFOCUSED


## Frame cap for [param state], for [member Engine.max_fps] (0 = uncapped).
func fps_cap(state: State) -> int:
	match state:
		State.UNFOCUSED:
			return maxi(unfocused_fps, 1)
		State.MINIMIZED:
			return maxi(minimized_fps, 1)
		State.WATCH:
			return maxi(watch_fps, 1)
	return maxi(active_fps, 0)


## False when nothing should be drawn (MINIMIZED). Feeds
## [member RenderingServer.render_loop_enabled].
static func renders(state: State) -> bool:
	return state != State.MINIMIZED


## True for the states in which the player is not looking at the game.
static func is_background(state: State) -> bool:
	return state == State.UNFOCUSED or state == State.MINIMIZED


## Cap on sim ticks per frame for [param state]
## ([member TickAccumulator.max_ticks_per_frame]). ACTIVE keeps the TECH §3.6
## default of 8. Capped states get at least enough for
## [constant MAX_PLAYER_SPEED] at their frame cap, times [constant TICK_HEADROOM].
func max_ticks_per_frame(state: State) -> int:
	var base: int = TickAccumulator.DEFAULT_MAX_TICKS_PER_FRAME
	var fps: int = fps_cap(state)
	if state == State.ACTIVE or fps <= 0:
		return base
	var needed: int = ceili(MAX_PLAYER_SPEED * float(GameClock.TICKS_PER_REAL_SECOND) / float(fps))
	return maxi(base, needed * TICK_HEADROOM)


## Ticks of backlog kept before time is dropped
## ([member TickAccumulator.max_backlog_ticks]). ACTIVE keeps the default (a
## hitch in active play slows the game down rather than bursting). Every other
## state catches up a stall of [member background_stall_sec] at
## [constant MAX_PLAYER_SPEED], so the sim keeps exact time when Windows
## deprioritizes the window.
func max_backlog_ticks(state: State) -> float:
	var base: float = float(TickAccumulator.DEFAULT_MAX_TICKS_PER_FRAME)
	if state == State.ACTIVE:
		return base
	var stall: float = background_stall_sec * MAX_PLAYER_SPEED * float(GameClock.TICKS_PER_REAL_SECOND)
	return maxf(base, stall)


## Upper-case name of [param state] for logs ("ACTIVE", ...).
static func state_name(state: State) -> String:
	var index: int = state
	return STATE_NAMES[index] if index >= 0 and index < STATE_NAMES.size() else "UNKNOWN"
