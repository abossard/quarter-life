class_name People
extends RefCounted
## Age and sleep of the people in the keep. See docs/MANAGER.md.

const YOUNGEST := 22.0
const OLDEST := 84.0

static var _sleepers := {}       ## window id -> true

## Years of someone whose session has run for this many hours.
static func age_for_hours(hours: float) -> float:
	return clampf(YOUNGEST + 9.5 * log(1.0 + 2.0 * maxf(hours, 0.0)), YOUNGEST, OLDEST)

## 0 young … 1 oldest. For hair, skin, posture and pace.
static func age_weight(years: float) -> float:
	return clampf((years - YOUNGEST) / (OLDEST - YOUNGEST), 0.0, 1.0)

static func age_of(agent: Dictionary) -> float:
	var since := float(agent.get("since", 0))
	if since <= 0.0 or not Settings.aging:
		return 30.0
	return age_for_hours((Store.now_ms() - since) / 3600000.0)

## How fast somebody speaks and moves their hands, 1 for the young. For speech, multiply the rate of the voice by it.
static func pace_of(agent: Dictionary) -> float:
	return pace_at(age_of(agent))

static func pace_at(years: float) -> float:
	return lerpf(1.0, 0.84, smoothstep(38.0, OLDEST, years))

## Only someone who has nothing to do sleeps. Someone whose finished work was not seen yet stays up.
static func is_asleep(agent: Dictionary) -> bool:
	var state: String = agent.get("state", "")
	if state != "idle" and (state != "done" or agent.get("finished_unread", false)):
		return false
	if int(agent.get("queued", 0)) > 0 or float(agent.get("state_since", 0)) <= 0.0:
		return false
	return Store.now_ms() - float(agent["state_since"]) >= Settings.sleep_after * 1000.0

## Whether the person of that window really sleeps now: eyes shut, at the desk. is_asleep says when it is time, which is
## a little earlier. For night lights and snoring.
static func sleeps(window_id: String) -> bool:
	return _sleepers.has(window_id)

## Character reports here.
static func note_sleep(window_id: String, on: bool) -> void:
	if on:
		_sleepers[window_id] = true
	else:
		_sleepers.erase(window_id)
