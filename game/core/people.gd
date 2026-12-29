class_name People
extends RefCounted
## Age and sleep of the people in the keep. See docs/MANAGER.md.

const YOUNGEST := 22.0
const OLDEST := 84.0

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

## Only someone who has nothing to do sleeps. Someone whose finished work was not seen yet stays up.
static func is_asleep(agent: Dictionary) -> bool:
	var state: String = agent.get("state", "")
	if state != "idle" and (state != "done" or agent.get("finished_unread", false)):
		return false
	if int(agent.get("queued", 0)) > 0 or float(agent.get("state_since", 0)) <= 0.0:
		return false
	return Store.now_ms() - float(agent["state_since"]) >= Settings.sleep_after * 1000.0
