class_name GameStateRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

const VERSION := "0.3.1"

static func pause_transition(state: String, event: String) -> String:
	match event:
		"pause":
			return "paused" if state == "playing" else state
		"resume":
			return "playing" if state == "paused" else state
		"toggle_pause":
			if state == "playing":
				return "paused"
			if state == "paused":
				return "playing"
			return state
		"open_settings":
			return "settings" if state in ["menu", "paused"] else state
		"close_overlay":
			return "paused" if state == "settings" else state
		"start":
			return "loading"
		"loaded":
			return "playing" if state == "loading" else state
		"quit_to_menu":
			return "menu"
		"finish":
			return "over" if state == "playing" else state
	return state


# --- Settings ---------------------------------------------------------------
