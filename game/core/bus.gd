extends Node
## Signals that modules use to talk to each other. See docs/PROTOCOL.md for the dictionaries.

signal connected(hello: Dictionary)
signal disconnected(reason: String)
signal notice(level: String, text: String, progress: float)

signal world_changed(world: Dictionary)
signal session_added(session: Dictionary)
signal session_removed(session_id: String)
signal session_changed(session: Dictionary)
## A window that moves to another session is removed from the one and added to the other. Store.windows has it all the time:
## ask there before you throw something away.
signal window_added(window: Dictionary)
signal window_removed(window_id: String, session_id: String)
signal window_changed(window: Dictionary)
## agent is empty when the agent left the pane.
signal agent_changed(window_id: String, agent: Dictionary, previous_state: String)

signal screen_updated(window_id: String, screen: Dictionary)
signal mail_received(mail: Dictionary)
## A command finished in a pane. exit is 0 when it went well.
signal command_finished(window_id: String, exit: int, line: String)
signal prompt_changed(window_id: String, prompt: Dictionary)
signal prompt_status(req_id: String, window_id: String, status: String, detail: String)
signal answer_ready(window_id: String, answer: Dictionary)
signal transcript_ready(req_id: String, text: String, error: String)
signal request_done(req_id: String, ok: bool, error: Dictionary, data: Dictionary)
## speech: {req_id, window, purpose, text, spoken, duration, visemes: Array, stream: AudioStreamWAV}
signal speech_ready(speech: Dictionary)
signal speech_failed(req_id: String)

## The manager, names and looks. See docs/MANAGER.md.
signal manager_changed(manager: Dictionary)
## line: {id, text, spoken, reply_to, urgency}
signal manager_said(line: Dictionary)
signal look_changed(session_id: String, look: Dictionary, by: String)
signal guide_requested(session_id: String, window_id: String)
signal build_mode_changed(on: bool, session_id: String)

## What the person sees and hears.
signal subtitle(speaker: String, text: String, seconds: float, color: Color)
signal toast(text: String, level: String)
## target: {kind: "character"|"station"|"door"|"lift"|"prop"|"", window, node, title, actions: Array}
signal focus_changed(target: Dictionary)
signal talk_started(window_id: String)
signal talk_ended(window_id: String)
signal terminal_opened(window_id: String)
signal terminal_closed(window_id: String)

signal build_progress(stage: String, fraction: float, detail: String)
signal level_ready()
signal room_entered(session_id: String)
signal room_left(session_id: String)
signal floor_changed(index: int, title: String)
