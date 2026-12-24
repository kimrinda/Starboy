class_name HudController
extends CanvasLayer

const Perf := preload("res://systems/performance/performance_metrics.gd")
const Director := preload("res://systems/progression/run_director.gd")
const CrosshairControl := preload("res://ui/hud/crosshair.gd")

signal reward_chosen(upgrade_id: String)
signal phase_changed(phase_id: String)


var destruction_manager: Node
var monster_controller: Node
var monster_ai: Node
var npc_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var touch_controller: Node
var weapon_manager: Node
var radial_wheel_node: Node
var save_manager: Node
var audio_manager: Node
var settings_manager: Node

func setup(dependencies: Dictionary) -> void:
	destruction_manager = dependencies["destruction"]
	monster_controller = dependencies["monster"]
	monster_ai = dependencies.get("monster_ai")
	npc_controller = dependencies["npc"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	touch_controller = dependencies["touch"]
	weapon_manager = dependencies["weapons"]
	radial_wheel_node = dependencies["radial"]
	save_manager = dependencies.get("save")
	audio_manager = dependencies.get("audio")
	settings_manager = dependencies.get("settings")

var hud_layer: CanvasLayer
var hud_root: Control
var destruction_bar: ProgressBar
var destruction_label: Label
var breakdown_label: Label
var monster_bar: ProgressBar
var player_bar: ProgressBar
var weapon_label: Label
var ammo_label: Label
var cooldown_bar: ProgressBar
var objective_label: Label
var timer_label: Label
var message_label: Label
var message_timer := 0.0
var slot_labels: Array = []
var crosshair_label: Label
var crosshair: Control
var radial_wheel: Control
var performance_label: Label
var performance_overlay_enabled := false
# HUD update caches. Text shaping and the destruction breakdown are the
# expensive parts, so they refresh on a throttle and only when the cached
# string actually changes. Bars still move every frame.
var _text_timer := 0.0
var _overlay_timer := 0.0
var _cache: Dictionary = {}
# Retention state: phase, build, rewards, banners and toasts.
var phase_label: Label
var tracker_label: Label
var score_label: Label
var district_bar: ProgressBar
var rescue_bar: ProgressBar
var rescue_label: Label
var banner_label: Label
var banner_sub_label: Label
var toast_label: Label
var tutorial_label: Label
var reward_panel: PanelContainer
var reward_title: Label
var reward_buttons: Array = []
var reward_choices: Array = []
var build: Dictionary = {}
var reward_slot := 0
var auto_reward_choices := false
var tutorial_enabled := true
var _phase_index := -1
var _banner_timer := 0.0
var _toast_timer := 0.0
var _toast_queue: Array = []
var _last_elapsed := -1.0
var _last_rescued := 0
var _last_escaped := 0
var _build_restored := false

func _label(parent: Control, text: String, size: int,
		color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _bar(parent: Control, color: Color, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, 13.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar

func _build_hud() -> void:
	hud_layer = self
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)
	# Top left: destruction percent, breakdown and hero health.
	var left_box := VBoxContainer.new()
	left_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_box.position = Vector2(18, 14)
	left_box.add_theme_constant_override("separation", 7)
	hud_root.add_child(left_box)
	destruction_label = _label(left_box, "CITY 0.0% / 60%", 19,
		Color(1.0, 0.75, 0.45))
	destruction_bar = _bar(left_box, Color(1.0, 0.55, 0.25), 230.0)
	destruction_bar.max_value = DestructionCalculator.DESTRUCTION_LIMIT_PERCENT
	destruction_bar.value = 0.0
	breakdown_label = _label(left_box, "", 12, Color(1, 1, 1, 0.8))
	breakdown_label.visible = false
	_label(left_box, "STARBOY", 13, Color(1.0, 0.85, 0.4))
	player_bar = _bar(left_box, Color(1.0, 0.75, 0.25), 230.0)
	phase_label = _label(left_box, "", 15, Color(0.65, 0.9, 1.0))
	tracker_label = _label(left_box, "", 13, Color(1, 1, 1, 0.85))
	tracker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tracker_label.custom_minimum_size = Vector2(335, 0)
	var district_caption := _label(left_box, "DISTRICT", 10, Color(0.7, 1.0, 0.8, 0.8))
	district_caption.visible = false
	district_bar = _bar(left_box, Color(0.4, 0.95, 0.6), 250.0)
	district_bar.custom_minimum_size = Vector2(230, 7)
	district_bar.visible = false
	rescue_label = _label(left_box, "PEOPLE SAFE 0", 11,
		Color(0.8, 0.9, 1.0, 0.85))
	rescue_bar = _bar(left_box, Color(0.45, 0.8, 1.0), 250.0)
	rescue_bar.custom_minimum_size = Vector2(230, 7)
	rescue_bar.visible = false
	score_label = _label(left_box, "", 14, Color(1.0, 0.9, 0.55))
	# Top center: objective and monster health.
	var center_box := VBoxContainer.new()
	center_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center_box.offset_left = -280.0
	center_box.offset_top = 12.0
	center_box.offset_right = 280.0
	center_box.offset_bottom = 92.0
	center_box.custom_minimum_size = Vector2(560, 0)
	hud_root.add_child(center_box)
	objective_label = _label(center_box, "STOP THE MONSTER", 19, Color.WHITE)
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	monster_bar = _bar(center_box, Color(1.0, 0.35, 0.25), 520.0)
	monster_bar.max_value = MonsterCombatRules.MONSTER_MAX_HP
	monster_bar.value = monster_controller.monster_hp
	timer_label = _label(center_box, "0:00", 14, Color(1, 1, 1, 0.75))
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair_label = _label(hud_root, "", 1, Color.WHITE)
	crosshair_label.visible = false
	crosshair = CrosshairControl.new()
	hud_root.add_child(crosshair)
	message_label = _label(hud_root, "", 24, Color(1.0, 0.95, 0.75))
	message_label.set_anchors_preset(Control.PRESET_CENTER)
	message_label.offset_left = -360.0
	message_label.offset_top = -150.0
	message_label.offset_right = 360.0
	message_label.offset_bottom = -82.0
	message_label.custom_minimum_size = Vector2(720, 68)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.visible = false
	banner_label = _label(hud_root, "", 42, Color(1.0, 0.88, 0.45))
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.offset_left = -380.0
	banner_label.offset_top = 104.0
	banner_label.offset_right = 380.0
	banner_label.offset_bottom = 156.0
	banner_label.custom_minimum_size = Vector2(760, 52)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.visible = false
	banner_sub_label = _label(hud_root, "", 19, Color(0.92, 0.96, 1.0))
	banner_sub_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_sub_label.offset_left = -380.0
	banner_sub_label.offset_top = 158.0
	banner_sub_label.offset_right = 380.0
	banner_sub_label.offset_bottom = 188.0
	banner_sub_label.custom_minimum_size = Vector2(760, 30)
	banner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub_label.visible = false
	toast_label = _label(hud_root, "", 18, Color(0.75, 1.0, 0.85))
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -380.0
	toast_label.offset_top = 192.0
	toast_label.offset_right = 380.0
	toast_label.offset_bottom = 220.0
	toast_label.custom_minimum_size = Vector2(760, 28)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.visible = false
	tutorial_label = _label(hud_root, "", 17, Color(1, 1, 1, 0.92))
	tutorial_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tutorial_label.offset_left = -360.0
	tutorial_label.offset_top = -78.0
	tutorial_label.offset_right = 360.0
	tutorial_label.offset_bottom = -48.0
	tutorial_label.custom_minimum_size = Vector2(720, 30)
	tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_label.visible = false
	_build_reward_panel()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Bottom right: current weapon, ammo and cooldown. Clean and small.
	var weapon_box := VBoxContainer.new()
	weapon_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_box.offset_left = -318.0
	weapon_box.offset_top = -238.0
	weapon_box.offset_right = -18.0
	weapon_box.offset_bottom = -150.0
	weapon_box.custom_minimum_size = Vector2(300, 88)
	hud_root.add_child(weapon_box)
	weapon_label = _label(weapon_box, "", 22, Color(1.0, 0.9, 0.5))
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label = _label(weapon_box, "", 17, Color.WHITE)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cooldown_bar = _bar(weapon_box, Color(0.45, 0.85, 1.0), 300.0)
	cooldown_bar.custom_minimum_size = Vector2(300, 7)
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_END
	slots.add_theme_constant_override("separation", 4)
	weapon_box.add_child(slots)
	for i in WeaponData.SHORTCUT_WEAPON_COUNT:
		var slot := _label(slots, "%d %s" % [i + 1,
			String(WeaponData.weapon(i).get("short_name", WeaponData.weapon(i)["name"]))], 13,
			Color(1, 1, 1, 0.6))
		slot.add_theme_font_size_override("font_size", 11)
		slot_labels.append(slot)
	var hint := _label(hud_root,
		"WASD move  Shift dash  Space jump  RMB aim  LMB fire  1-4 weapons  Hold Tab wheel  R reload  Esc pause",
		14, Color(1, 1, 1, 0.55))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 18.0
	hint.offset_top = -34.0
	hint.offset_right = 760.0
	hint.offset_bottom = -10.0
	hint.visible = OS.get_name() != "Android"
	performance_label = _label(hud_root, "", 13, Color(0.75, 1.0, 0.85, 0.95))
	performance_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	performance_label.offset_left = 14.0
	performance_label.offset_top = -118.0
	performance_label.offset_right = 760.0
	performance_label.offset_bottom = -40.0
	performance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var overlay_style := StyleBoxFlat.new()
	overlay_style.bg_color = Color(0.01, 0.02, 0.03, 0.62)
	overlay_style.set_content_margin_all(7.0)
	performance_label.add_theme_stylebox_override("normal", overlay_style)
	performance_label.visible = performance_overlay_enabled
	# Weapon radial wheel, centered, hidden until Tab or touch hold.
	radial_wheel = radial_wheel_node
	if radial_wheel.get_parent() != hud_root:
		radial_wheel.reparent(hud_root)
	radial_wheel.anchor_left = 0.5
	radial_wheel.anchor_top = 0.5
	radial_wheel.anchor_right = 0.5
	radial_wheel.anchor_bottom = 0.5
	radial_wheel.offset_left = -220.0
	radial_wheel.offset_top = -220.0
	radial_wheel.offset_right = 220.0
	radial_wheel.offset_bottom = 220.0
	radial_wheel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	radial_wheel.grow_vertical = Control.GROW_DIRECTION_BOTH
	radial_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radial_wheel.visible = false
	touch_controller._build_touch_controls(hud_root)
	touch_controller.set_touch_mode(DisplayServer.is_touchscreen_available()
		or OS.get_name() == "Android")


func _build_reward_panel() -> void:
	reward_panel = PanelContainer.new()
	reward_panel.set_anchors_preset(Control.PRESET_CENTER)
	reward_panel.offset_left = -410.0
	reward_panel.offset_top = -200.0
	reward_panel.offset_right = 410.0
	reward_panel.offset_bottom = 200.0
	reward_panel.custom_minimum_size = Vector2(820, 400)
	reward_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.09, 0.18, 0.96)
	style.border_color = Color(1.0, 0.78, 0.25, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(22)
	reward_panel.add_theme_stylebox_override("panel", style)
	hud_root.add_child(reward_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	reward_panel.add_child(box)
	reward_title = _label(box, "CHOOSE AN UPGRADE", 34,
		Color(1.0, 0.88, 0.45))
	reward_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var subtitle := _label(box,
		"Checkpoint saved. Pick 1 of 3 for the next phase. Keys 1 to 3 work too.",
		16, Color(0.9, 0.94, 1.0))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for i in 3:
		var button := Button.new()
		button.custom_minimum_size = Vector2(258, 190)
		button.focus_mode = Control.FOCUS_NONE
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 20)
		var index := i
		button.pressed.connect(func() -> void: _choose_reward(index))
		row.add_child(button)
		reward_buttons.append(button)
	reward_panel.visible = false


func build_modifiers() -> Dictionary:
	return Director.build_modifiers(build)


func current_build() -> Dictionary:
	return build.duplicate()


func restore_build(saved_build: Dictionary, saved_slot: int) -> void:
	build = saved_build.duplicate()
	reward_slot = maxi(saved_slot, 0)
	_build_restored = true


func show_phase_banner(title: String, subtitle: String) -> void:
	if banner_label == null:
		return
	banner_label.text = title
	banner_sub_label.text = subtitle
	banner_label.visible = true
	banner_sub_label.visible = true
	_banner_timer = 3.6


func show_unlock_toast(text: String) -> void:
	_toast_queue.append(text)


func show_reward_choice() -> void:
	if reward_panel == null or reward_panel.visible:
		return
	# Authoritative reward flow is the act director in GameState. The
	# older timed Director choices stay only as a fallback if no act
	# reward is pending, so the player never sees two build systems.
	if game_state != null and not game_state.pending_reward_choices.is_empty():
		reward_choices = []
		for reward_id in game_state.pending_reward_choices:
			var reward: Dictionary = GameStateRules.reward(String(reward_id)).duplicate()
			reward["id"] = String(reward_id)
			reward["description"] = String(reward.get("text", ""))
			reward["max_picks"] = 1
			reward_choices.append(reward)
	else:
		reward_choices = Director.reward_choices(reward_slot, build)
	if reward_choices.is_empty():
		reward_slot += 1
		return
	reward_title.text = "PHASE REWARD: CHOOSE 1 OF 3"
	for i in reward_buttons.size():
		var button: Button = reward_buttons[i]
		if i < reward_choices.size():
			var upgrade: Dictionary = reward_choices[i]
			var owned := int(build.get(String(upgrade["id"]), 0))
			button.text = "%d. %s\n\n%s\n\nOwned: %d / %d" % [i + 1,
				String(upgrade["name"]), String(upgrade["description"]),
				owned, int(upgrade["max_picks"])]
			button.visible = true
		else:
			button.visible = false
	reward_panel.visible = true
	get_tree().paused = true
	if audio_manager != null:
		audio_manager.play_sound("unlock", -8.0)


func _choose_reward(index: int) -> void:
	if index < 0 or index >= reward_choices.size():
		return
	var upgrade: Dictionary = reward_choices[index]
	var upgrade_id := String(upgrade["id"])
	if game_state != null and upgrade_id in game_state.pending_reward_choices \
			and monster_ai != null and monster_ai.has_method("apply_reward_choice"):
		monster_ai.apply_reward_choice(upgrade_id)
		build[upgrade_id] = int(build.get(upgrade_id, 0)) + 1
	else:
		build[upgrade_id] = int(build.get(upgrade_id, 0)) + 1
		reward_slot += 1
	reward_panel.visible = false
	get_tree().paused = false
	show_unlock_toast("Unlocked: %s x%d. %s" % [String(upgrade["name"]),
		int(build[upgrade_id]), Director.build_summary(build)])
	if audio_manager != null:
		audio_manager.play_sound("checkpoint", -8.0)
	_register_checkpoint()
	reward_chosen.emit(upgrade_id)


func _unhandled_input(event: InputEvent) -> void:
	if reward_panel != null and reward_panel.visible \
			and event is InputEventKey and event.pressed \
			and not event.echo:
		var key := (event as InputEventKey).keycode
		if key in [KEY_1, KEY_2, KEY_3]:
			_choose_reward(int(key) - int(KEY_1))


func _register_checkpoint() -> void:
	if save_manager == null:
		return
	save_manager.register_additive_state("build", build.duplicate())
	save_manager.register_additive_state("reward_slot", reward_slot)
	save_manager.register_additive_state("phase_index",
		maxi(_phase_index, 0))
	if game_state != null and String(game_state.state) == "playing":
		save_manager._save_run()


func _reset_retention_for_new_run() -> void:
	build = {}
	reward_slot = 0
	_phase_index = -1
	_build_restored = false
	_last_rescued = 0
	_last_escaped = 0
	_toast_queue.clear()
	if reward_panel != null:
		reward_panel.visible = false


func _update_retention(delta: float) -> void:
	var elapsed := float(game_state.elapsed)
	if _last_elapsed >= 0.0 and elapsed < _last_elapsed - 1.0:
		_reset_retention_for_new_run()
	_last_elapsed = elapsed
	if not _build_restored and save_manager != null:
		var loaded: Dictionary = save_manager.loaded_additive_state
		if loaded.has("build"):
			restore_build(loaded["build"],
				int(loaded.get("reward_slot", 0)))
		else:
			_build_restored = true
	# Banner and toast timers run on the fast path.
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			banner_label.visible = false
			banner_sub_label.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false
	elif not _toast_queue.is_empty():
		toast_label.text = String(_toast_queue.pop_front())
		toast_label.visible = true
		_toast_timer = 3.2
	var phase := Director.phase_for_elapsed(elapsed)
	var phase_index := int(phase["index"])
	if phase_index != _phase_index:
		var first := _phase_index < 0
		_phase_index = phase_index
		show_phase_banner(String(phase["title"]),
			String(phase["objective"]))
		phase_changed.emit(String(phase["id"]))
		if not first:
			show_unlock_toast("Checkpoint saved: "
				+ String(phase["title"]).to_lower().capitalize())
			if audio_manager != null:
				audio_manager.play_sound("checkpoint", -10.0)
		_register_checkpoint()
	# Rescue feedback the moment it happens.
	if npc_controller.npc_rescued > _last_rescued:
		show_unlock_toast("Resident rescued. Keep them coming.")
	if npc_controller.npc_escaped > _last_escaped:
		show_unlock_toast("A resident escaped the avenue.")
	_last_rescued = npc_controller.npc_rescued
	_last_escaped = npc_controller.npc_escaped
	if game_state != null and not game_state.pending_reward_choices.is_empty() \
			and String(game_state.state) == "playing" \
			and reward_panel != null and not reward_panel.visible:
		show_reward_choice()
	# Timed rewards are disabled by default now that act rewards drive
	# the build. Kept behind the flag for smoke tests only.
	if auto_reward_choices and reward_slot < Director.REWARD_TIMES.size() \
			and elapsed >= float(Director.REWARD_TIMES[reward_slot]) \
			and String(game_state.state) == "playing":
		show_reward_choice()


func _refresh_retention_text() -> void:
	var elapsed := float(game_state.elapsed)
	var act: Dictionary = game_state.current_act() if game_state != null else {}
	_set_label_cached("phase", phase_label, "ACT %d/%d: %s - %s" % [
		int(game_state.act_index) + 1, GameStateRules.act_count(),
		String(act.get("name", "Hold the city")),
		String(act.get("district", ""))])
	var tracker: String = game_state.objective_text() if game_state != null else ""
	if game_state != null and float(game_state.calm_timer) > 0.0:
		tracker += "\nCalm window: reload and rescue."
	_set_label_cached("tracker", tracker_label, tracker)
	_set_bar_cached("district", district_bar,
		100.0 - destruction_manager.destruction_percent)
	var safe: int = npc_controller.npc_rescued + npc_controller.npc_escaped
	var total_people: int = maxi(npc_controller.npcs.size(), 1)
	_set_bar_cached("rescue", rescue_bar,
		float(safe) / float(total_people) * 100.0)
	_set_label_cached("rescue_label", rescue_label,
		"PEOPLE SAFE %d / %d" % [
			safe, total_people])
	var score := Director.score_run({
		"destruction_percent": destruction_manager.destruction_percent,
		"npc_rescued": npc_controller.npc_rescued,
		"npc_escaped": npc_controller.npc_escaped,
		"npc_casualties": npc_controller.npc_casualties,
		"staggers_done": monster_controller.staggers_done,
		"timer": elapsed, "won": false,
		"monster_hp_fraction": monster_controller.monster_hp
			/ MonsterCombatRules.MONSTER_MAX_HP,
		"build": build})
	var live_grade := GameStateRules.run_grade(
		destruction_manager.destruction_percent, npc_controller.npc_casualties,
		npc_controller.npc_rescued, elapsed, int(game_state.deaths),
		int(game_state.checkpoint_restores))
	_set_label_cached("score", score_label, "SCORE %d  GRADE PACE %s" % [
		int(game_state.score) + int(score["total"]) / 10, live_grade])
	var prompt := Director.tutorial_prompt(elapsed) \
		if tutorial_enabled else ""
	if _cache.get("tutorial", "") != prompt:
		_cache["tutorial"] = prompt
		tutorial_label.text = prompt
		tutorial_label.visible = prompt != ""


func _refresh_slots() -> void:
	if weapon_label == null:
		return
	var weapon_name: String = weapon_manager.weapon_display_name(
		weapon_manager.weapon_index).to_upper() \
		if weapon_manager.has_method("weapon_display_name") else String(
		WeaponData.weapon(weapon_manager.weapon_index)["name"]).to_upper()
	if _cache.get("weapon_name", "") != weapon_name:
		_cache["weapon_name"] = weapon_name
		weapon_label.text = weapon_name
	var slot_key := "%d:%s" % [weapon_manager.weapon_index,
		str(weapon_manager.unlocked) if "unlocked" in weapon_manager else ""]
	if String(_cache.get("slot_key", "")) == slot_key:
		return
	_cache["slot_key"] = slot_key
	for i in slot_labels.size():
		var slot: Label = slot_labels[i]
		var locked: bool = weapon_manager.has_method("is_unlocked") \
			and not weapon_manager.is_unlocked(i)
		slot.text = "%d %s%s" % [i + 1,
			String(WeaponData.weapon(i).get("short_name", WeaponData.weapon(i)["name"])),
			"*" if locked else ""]
		slot.add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.3) if i == weapon_manager.weapon_index \
			else Color(1, 0.45, 0.4, 0.75) if locked else Color(1, 1, 1, 0.6))

func show_hit_marker(strong: bool = false) -> void:
	if crosshair != null:
		crosshair.show_hit(strong)


func show_message(text: String, duration: float) -> void:
	if message_label == null:
		return
	message_label.text = text
	message_label.visible = true
	message_timer = duration


func set_performance_overlay_enabled(enabled: bool) -> void:
	performance_overlay_enabled = enabled
	if performance_label != null:
		performance_label.visible = enabled
		_overlay_timer = 0.0


func _set_label_cached(key: String, label: Label, text: String) -> void:
	if _cache.get(key, "") != text:
		_cache[key] = text
		label.text = text


func _set_bar_cached(key: String, bar: ProgressBar, value: float,
		epsilon: float = 0.05) -> void:
	if absf(float(_cache.get(key, -100000.0)) - value) > epsilon:
		_cache[key] = value
		bar.value = value


## One pass over the registry instead of four category scans per frame.
func _breakdown_text() -> String:
	var totals := {"building": 0.0, "road": 0.0, "tree": 0.0, "car": 0.0}
	var damaged := {"building": 0.0, "road": 0.0, "tree": 0.0, "car": 0.0}
	for entry in destruction_registry.destructibles:
		var kind := String(entry.get("kind", ""))
		if not totals.has(kind):
			continue
		var weight := float(entry.get("weight",
			DestructionCalculator.destruction_weight(kind)))
		totals[kind] = float(totals[kind]) + weight
		damaged[kind] = float(damaged[kind]) + weight * clampf(
			float(entry.get("damage", 0.0)), 0.0, 1.0)
	var percents: Array = []
	for kind in ["building", "road", "tree", "car"]:
		var total := float(totals[kind])
		percents.append(0.0 if total <= 0.0 else clampf(
			float(damaged[kind]) / total * 100.0, 0.0, 100.0))
	return "Buildings %.0f%%  Roads %.0f%%  Trees %.0f%%  Cars %.0f%%\nPeople: %d down, %d rescued, %d escaped" % [
		percents[0], percents[1], percents[2], percents[3],
		npc_controller.npc_casualties, npc_controller.npc_rescued,
		npc_controller.npc_escaped]


func _update_hud(delta: float) -> void:
	if destruction_bar == null or not hud_root.visible:
		return
	_update_retention(delta)
	# Fast path every frame: bars and crosshair only, all cached.
	_set_bar_cached("destruction_bar", destruction_bar,
		destruction_manager.destruction_percent)
	_set_bar_cached("player_bar", player_bar, player_state.player_hp)
	_set_bar_cached("monster_bar", monster_bar, monster_controller.monster_hp)
	var weapon := WeaponData.weapon(weapon_manager.weapon_index)
	var cooldown_total := maxf(float(weapon["fire_rate"]), 0.01)
	_set_bar_cached("cooldown_bar", cooldown_bar,
		100.0 * (1.0 - clampf(weapon_manager.fire_cooldown / cooldown_total,
			0.0, 1.0)), 0.5)
	var crosshair_visible: bool = game_state.state == "playing"
	if crosshair != null:
		crosshair.visible = crosshair_visible
		crosshair.tick(delta)
		var current_weapon := WeaponData.weapon(weapon_manager.weapon_index)
		crosshair.set_scope(bool(player_state.aiming) and String(current_weapon["id"]) in ["sniper", "railgun"])
	# Ammo can change on a shot, so it stays on the fast path but cached.
	var magazine := int(weapon["magazine"])
	var reserve := int(weapon_manager.reserve_ammo[weapon_manager.weapon_index]) \
		if weapon_manager.reserve_ammo.size() > weapon_manager.weapon_index else 0
	var ammo_text := "RELOADING..." if weapon_manager.reload_timer > 0.0 \
		else "INF" if magazine <= 0 else "%d / %d  RES %d" % [
			int(weapon_manager.ammo[weapon_manager.weapon_index]), magazine, reserve]
	if String(weapon["id"]) == "laser":
		ammo_text += "  HEAT %d%%%s" % [int(weapon_manager.heat),
			" VENTING" if weapon_manager.overheated else ""]
	if String(weapon["id"]) == "minigun":
		ammo_text += "  SPIN %d%%" % int(clampf(weapon_manager.spin_time / WeaponData.MINIGUN_SPIN_TIME, 0.0, 1.0) * 100.0)
	if monster_controller.chill_stacks > 0:
		ammo_text += "  CHILL x%d" % int(monster_controller.chill_stacks)
	var charge: float = weapon_manager.charge_fraction() \
		if weapon_manager.has_method("charge_fraction") else 0.0
	if crosshair != null and crosshair.has_method("set_charge"):
		crosshair.set_charge(charge, weapon["color"])
	if charge > 0.02:
		ammo_text += "  CHARGE %d%%" % int(charge * 100.0)
	_set_label_cached("ammo", ammo_label, ammo_text)
	_refresh_slots()
	# Throttled text path: destruction label, breakdown, timer, objective.
	_text_timer -= delta
	if _text_timer <= 0.0:
		_text_timer = 0.12
		_set_label_cached("destruction", destruction_label,
			"CITY %.1f%% / %d%%" % [
				destruction_manager.destruction_percent,
				int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT)])
		var danger: bool = destruction_manager.destruction_percent > 42.0
		if bool(_cache.get("danger", false)) != danger:
			_cache["danger"] = danger
			destruction_label.add_theme_color_override("font_color",
				Color(1.0, 0.4, 0.3) if danger else Color(1.0, 0.75, 0.45))
		_set_label_cached("breakdown", breakdown_label, _breakdown_text())
		_refresh_retention_text()
		_set_label_cached("timer", timer_label, "%d:%02d" % [
			int(game_state.elapsed) / 60, int(game_state.elapsed) % 60])
		var objective: String = game_state.objective_text().to_upper() \
			if game_state != null else "STOP THE MONSTER"
		var objective_color := Color.WHITE
		if monster_controller.monster_state == "kneel":
			objective = "CORE EXPOSED - %.1fs" % maxf(
				monster_controller.kneel_timer, 0.0)
			objective_color = Color(1.0, 0.6, 0.25)
		elif monster_controller.monster_state == "dead":
			objective = "MONSTER DOWN"
			objective_color = Color(0.55, 1.0, 0.6)
		elif not monster_controller.monster_target.is_empty():
			objective = "MONSTER IS SMASHING A %s" % String(
				monster_controller.monster_target["kind"]).to_upper()
		if _cache.get("objective", "") != objective:
			_cache["objective"] = objective
			objective_label.text = objective
			objective_label.add_theme_color_override(
				"font_color", objective_color)
	if performance_overlay_enabled and performance_label != null:
		_overlay_timer -= delta
		if _overlay_timer <= 0.0:
			_overlay_timer = 0.5
			performance_label.text = settings_manager.performance_metrics.report_text(
				settings_manager.debug_state()) if settings_manager != null else ""


# --- Touch controls ------------------------------------------------------------------------
