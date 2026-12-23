class_name MenuController
extends CanvasLayer

const Director := preload("res://systems/progression/run_director.gd")


var audio_manager: Node
var hud_controller: Node
var game_manager: Node
var save_manager: Node
var settings_manager: Node
var game_state: Node
var update_manager: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	hud_controller = dependencies["hud"]
	game_manager = dependencies["manager"]
	save_manager = dependencies["save"]
	settings_manager = dependencies["settings"]
	game_state = dependencies["state"]
	update_manager = dependencies["updates"]

var ui_layer: CanvasLayer
var menu_panel: Control
var pause_panel: Control
var settings_panel: Control
var help_panel: Control
var loading_panel: Control
var over_panel: Control
var over_title: Label
var over_stats: Label
var loading_bar: ProgressBar
var loading_label: Label
var continue_button: Button
var over_grade_label: Label
var over_build_label: Label

func _menu_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 22)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.12, 0.22, 0.88)
	style.border_color = Color(0.45, 0.85, 1.0, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.95, 0.62, 0.15, 0.95)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	var disabled := style.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.1, 0.1, 0.12, 0.6)
	button.add_theme_stylebox_override("disabled", disabled)
	button.pressed.connect(func() -> void:
		audio_manager.play_sound("ui_click", -10.0)
		action.call())
	parent.add_child(button)
	return button

func _make_panel(title: String, subtitle: String = "") -> Dictionary:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(box)
	var title_label = hud_controller._label(box, title, 54, Color(1.0, 0.85, 0.35))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if subtitle != "":
		var sub = hud_controller._label(box, subtitle, 18, Color(0.85, 0.92, 1.0))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.custom_minimum_size = Vector2(560, 0)
	root.visible = false
	return {"root": root, "box": box, "title": title_label}

func _build_menus() -> void:
	ui_layer = self
	layer = 10
	var is_android := OS.get_name() == "Android"
	# Main menu.
	var menu := _make_panel("STARBOY",
		"A giant monster is smashing the avenue. Keep city destruction under %d%%." %
		int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT))
	menu_panel = menu["root"]
	var menu_box: VBoxContainer = menu["box"]
	continue_button = _menu_button(menu_box, "Continue",
		func() -> void: game_manager._start_run(true))
	_menu_button(menu_box, "New Game", func() -> void:
		save_manager._clear_save()
		game_manager._start_run(false))
	_menu_button(menu_box, "Settings", func() -> void: game_manager._open_settings("menu"))
	_menu_button(menu_box, "How to Play", func() -> void:
		game_state.state = "help"
		menu_panel.visible = false
		help_panel.visible = true)
	if not is_android:
		_menu_button(menu_box, "Quit", func() -> void:
			save_manager._save_run()
			get_tree().quit())
	var version_label = hud_controller._label(menu_box, "Version " + GameStateRules.VERSION, 14,
		Color(1, 1, 1, 0.6))
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Pause menu.
	var pause := _make_panel("PAUSED")
	pause_panel = pause["root"]
	var pause_box: VBoxContainer = pause["box"]
	_menu_button(pause_box, "Resume", func() -> void: game_manager._set_paused(false))
	_menu_button(pause_box, "New Game", func() -> void:
		save_manager._clear_save()
		pause_panel.visible = false
		game_manager._start_run(false))
	_menu_button(pause_box, "Settings", func() -> void: game_manager._open_settings("paused"))
	_menu_button(pause_box, "Quit to Menu", func() -> void:
		save_manager._save_run()
		pause_panel.visible = false
		game_manager._show_menu())
	if not is_android:
		_menu_button(pause_box, "Quit Game", func() -> void:
			save_manager._save_run()
			get_tree().quit())
	# Help and credits.
	var help := _make_panel("HOW TO PLAY")
	help_panel = help["root"]
	var help_box: VBoxContainer = help["box"]
	var help_text = hud_controller._label(help_box, (
		"The monster smashes buildings, road, trees and cars as it walks. " +
		"Weighted destruction at %d%% loses the city. Your own splash " +
		"damage counts too, so aim carefully.\n\n" +
		"Break the fissure crystal to make it kneel, then blast the exposed " +
		"core for triple damage.\n\n" +
		"PC: WASD move, mouse camera, Shift dash, Space jump, right mouse " +
		"aim, left mouse fire, keys 1 to 4 quick weapons, hold Tab for the " +
		"weapon wheel, R reload, Esc pause.\n\n" +
		"Android: left joystick, drag to look, FIRE, JUMP, DASH, AIM, hold " +
		"WEAPON for the wheel, pause button top right.\n\n" +
		"Credits: Starboy original models and code, plus clean CC0 " +
		"assets reprocessed into one stylized serious city: Cethiel " +
		"Dragon by Drummyfish, city, vehicle, prop and blaster pieces " +
		"by Kenney, city filler and bow and sword pieces by Kay " +
		"Lousberg, PBR surfaces by ambientCG, sky by Greg Zaal and " +
		"Jarod Guest through Poly Haven. Sound mixes original " +
		"synthesis with CC0 recordings by Kenney, rubberduck, yd, " +
		"Emma_MA, Akikazer, StarNinjas, Yaroslav_Novikov, TinyWorlds, " +
		"qubodup and cynicmusic. Full ledgers: docs/ASSET_LICENSES.md " +
		"and docs/AUDIO_LICENSES.md in the repository. Built with " +
		"Godot 4.8.") %
		int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT), 18, Color(0.92, 0.95, 1.0))
	help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_text.custom_minimum_size = Vector2(640, 0)
	_menu_button(help_box, "Back", func() -> void:
		help_panel.visible = false
		game_manager._show_menu())
	# Loading screen.
	var loading := _make_panel("LOADING", "Preparing the avenue...")
	loading_panel = loading["root"]
	var loading_box: VBoxContainer = loading["box"]
	loading_label = hud_controller._label(loading_box, "Starting...", 20, Color.WHITE)
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_bar = hud_controller._bar(loading_box, Color(1.0, 0.78, 0.25), 460.0)
	loading_bar.custom_minimum_size = Vector2(460, 20)
	# Game over.
	var over := _make_panel("CITY SAVED!")
	over_panel = over["root"]
	over_title = over["title"]
	var over_box: VBoxContainer = over["box"]
	over_grade_label = hud_controller._label(over_box, "", 64,
		Color(1.0, 0.85, 0.35))
	over_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_stats = hud_controller._label(over_box, "", 20, Color.WHITE)
	over_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_build_label = hud_controller._label(over_box, "", 16,
		Color(0.85, 0.92, 1.0))
	over_build_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_build_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	over_build_label.custom_minimum_size = Vector2(640, 0)
	_menu_button(over_box, "Play Again", func() -> void:
		over_panel.visible = false
		game_manager._start_run(false))
	_menu_button(over_box, "Main Menu", func() -> void:
		over_panel.visible = false
		game_manager._show_menu())
	_build_settings_panel(is_android)
	update_manager._build_update_banner()
	refresh_continue_button()


## Continue shows exactly what the player returns to: checkpoint phase,
## run time and score. That promise is the reason to tap it.
func refresh_continue_button() -> void:
	if continue_button == null or save_manager == null:
		return
	var summary := ""
	if save_manager.has_method("checkpoint_summary"):
		summary = save_manager.checkpoint_summary()
	if summary != "":
		continue_button.disabled = false
		continue_button.text = "Continue\n" + summary
	else:
		continue_button.disabled = not save_manager._has_save()
		continue_button.text = "Continue" if save_manager._has_save() \
			else "Continue (no save)"


## Replay screen: grade first, then why, then the build that got there.
## stats keys match RunDirector.score_run plus won and build.
func show_run_results(stats: Dictionary) -> void:
	var won := bool(stats.get("won", false))
	var score := Director.score_run(stats)
	over_title.text = "CITY SAVED!" if won else "THE CITY IS RUINED"
	over_title.add_theme_color_override("font_color",
		Color(0.55, 1.0, 0.6) if won else Color(1.0, 0.45, 0.35))
	over_grade_label.text = "GRADE %s   SCORE %d" % [
		String(score["grade"]), int(score["total"])]
	over_stats.text = "City kept: %d pts   People: %d pts\nStaggers: %d pts   Monster damage: %d pts\nTime: %d pts%s" % [
		int(score["city_points"]), int(score["people_points"]),
		int(score["stagger_points"]), int(score["damage_points"]),
		int(score["time_points"]),
		"   Victory: %d pts" % int(score["victory_points"]) if won else ""]
	var build: Dictionary = stats.get("build", {})
	over_build_label.text = "Build: " + Director.build_summary(build) \
		+ "\nPlay again to chase a better grade with a different build."
	over_panel.visible = true
	if audio_manager != null and audio_manager.has_method("set_music_state"):
		audio_manager.set_music_state("victory" if won else "defeat")
	if audio_manager != null and audio_manager.has_method("play_sound"):
		audio_manager.play_sound(
			"victory_stinger" if won else "defeat_stinger", -9.0)

func _build_settings_panel(is_android: bool) -> void:
	var panel := _make_panel("SETTINGS")
	settings_panel = panel["root"]
	var box: VBoxContainer = panel["box"]
	var rows: Array = [
		["master_volume", "Master Volume", 0.0, 1.0, 0.01],
		["music_volume", "Music Volume", 0.0, 1.0, 0.01],
		["sfx_volume", "SFX Volume", 0.0, 1.0, 0.01],
		["ambience_volume", "Ambience Volume", 0.0, 1.0, 0.01],
		["sensitivity", "Camera Sensitivity", 0.25, 2.5, 0.05],
	]
	for row in rows:
		var key := String(row[0])
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		box.add_child(line)
		var name_label = hud_controller._label(line, String(row[1]), 19, Color.WHITE)
		name_label.custom_minimum_size = Vector2(220, 0)
		var slider := HSlider.new()
		slider.min_value = float(row[2])
		slider.max_value = float(row[3])
		slider.step = float(row[4])
		slider.custom_minimum_size = Vector2(260, 36)
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(func(value: float) -> void:
			settings_manager.settings[key] = value
			settings_manager._apply_settings()
			settings_manager._save_settings())
		line.add_child(slider)
		settings_manager.setting_controls[key] = slider
	var quality_line := HBoxContainer.new()
	quality_line.add_theme_constant_override("separation", 14)
	box.add_child(quality_line)
	var quality_label = hud_controller._label(quality_line, "Quality", 19, Color.WHITE)
	quality_label.custom_minimum_size = Vector2(220, 0)
	var quality := OptionButton.new()
	quality.add_item("Low", 0)
	quality.add_item("Medium", 1)
	quality.add_item("High", 2)
	quality.custom_minimum_size = Vector2(260, 44)
	quality.focus_mode = Control.FOCUS_NONE
	quality.item_selected.connect(func(index: int) -> void:
		settings_manager.settings["quality"] = index
		settings_manager._apply_settings()
		settings_manager._save_settings())
	quality_line.add_child(quality)
	settings_manager.setting_controls["quality"] = quality
	if not is_android:
		var fullscreen := CheckBox.new()
		fullscreen.text = "Fullscreen"
		fullscreen.add_theme_font_size_override("font_size", 19)
		fullscreen.focus_mode = Control.FOCUS_NONE
		fullscreen.toggled.connect(func(pressed: bool) -> void:
			settings_manager.settings["fullscreen"] = pressed
			settings_manager._apply_settings()
			settings_manager._save_settings())
		box.add_child(fullscreen)
		settings_manager.setting_controls["fullscreen"] = fullscreen
	var overlay := CheckBox.new()
	overlay.text = "Performance Overlay (FPS, draw calls)"
	overlay.add_theme_font_size_override("font_size", 19)
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.toggled.connect(func(pressed: bool) -> void:
		settings_manager.settings["performance_overlay"] = pressed
		hud_controller.set_performance_overlay_enabled(pressed)
		settings_manager._save_settings())
	box.add_child(overlay)
	settings_manager.setting_controls["performance_overlay"] = overlay
	hud_controller.set_performance_overlay_enabled(
		bool(settings_manager.settings.get("performance_overlay", false)))
	var ambient_only := CheckBox.new()
	ambient_only.text = "Ambient Only / Music Off"
	ambient_only.add_theme_font_size_override("font_size", 19)
	ambient_only.focus_mode = Control.FOCUS_NONE
	ambient_only.toggled.connect(func(pressed: bool) -> void:
		settings_manager.settings["ambient_only"] = pressed
		settings_manager._apply_settings()
		settings_manager._save_settings()
		if audio_manager != null \
				and audio_manager.has_method("set_ambient_only"):
			audio_manager.set_ambient_only(pressed))
	box.add_child(ambient_only)
	settings_manager.setting_controls["ambient_only"] = ambient_only
	var audio_safe := CheckBox.new()
	audio_safe.text = "Audio Safe Mode (restart to apply)"
	audio_safe.add_theme_font_size_override("font_size", 19)
	audio_safe.focus_mode = Control.FOCUS_NONE
	audio_safe.toggled.connect(func(pressed: bool) -> void:
		settings_manager.settings["audio_safe_mode"] = pressed
		settings_manager._save_settings())
	box.add_child(audio_safe)
	settings_manager.setting_controls["audio_safe_mode"] = audio_safe
	var quality_hint = hud_controller._label(box,
		"Android starts on Low quality. Raise it if your phone stays smooth.",
		14, Color(1, 1, 1, 0.65))
	quality_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_button(box, "Back", func() -> void: game_manager._close_settings())

func _refresh_setting_controls() -> void:
	for key in settings_manager.setting_controls.keys():
		var control: Control = settings_manager.setting_controls[key]
		if control is HSlider:
			(control as HSlider).set_value_no_signal(float(settings_manager.settings[key]))
		elif control is OptionButton:
			(control as OptionButton).select(int(settings_manager.settings[key]))
		elif control is CheckBox:
			(control as CheckBox).set_pressed_no_signal(bool(settings_manager.settings[key]))


# --- Update notifier -------------------------------------------------------------------------
# One quiet check in the main menu. Offline or any error means no banner.
