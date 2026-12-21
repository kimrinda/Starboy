class_name HudController
extends CanvasLayer


var destruction_manager: Node
var monster_controller: Node
var npc_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var touch_controller: Node
var weapon_manager: Node
var radial_wheel_node: Node

func setup(dependencies: Dictionary) -> void:
	destruction_manager = dependencies["destruction"]
	monster_controller = dependencies["monster"]
	npc_controller = dependencies["npc"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	touch_controller = dependencies["touch"]
	weapon_manager = dependencies["weapons"]
	radial_wheel_node = dependencies["radial"]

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
var radial_wheel: Control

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
	left_box.position = Vector2(16, 12)
	left_box.add_theme_constant_override("separation", 3)
	hud_root.add_child(left_box)
	destruction_label = _label(left_box, "CITY DESTRUCTION 0.0%", 18,
		Color(1.0, 0.75, 0.45))
	destruction_bar = _bar(left_box, Color(1.0, 0.55, 0.25), 250.0)
	destruction_bar.max_value = DestructionCalculator.DESTRUCTION_LIMIT_PERCENT
	destruction_bar.value = 0.0
	breakdown_label = _label(left_box, "", 13, Color(1, 1, 1, 0.8))
	_label(left_box, "STARBOY", 14, Color(1.0, 0.85, 0.4))
	player_bar = _bar(left_box, Color(1.0, 0.75, 0.25), 250.0)
	# Top center: objective and monster health.
	var center_box := VBoxContainer.new()
	center_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center_box.position = Vector2(-230, 10)
	center_box.custom_minimum_size = Vector2(460, 0)
	hud_root.add_child(center_box)
	objective_label = _label(center_box, "STOP THE MONSTER", 20, Color.WHITE)
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	monster_bar = _bar(center_box, Color(1.0, 0.35, 0.25), 460.0)
	monster_bar.max_value = MonsterCombatRules.MONSTER_MAX_HP
	monster_bar.value = monster_controller.monster_hp
	timer_label = _label(center_box, "0:00", 14, Color(1, 1, 1, 0.75))
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair_label = _label(hud_root, "+", 30, Color(1, 1, 1, 0.9))
	crosshair_label.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_label.position = Vector2(-9, -24)
	message_label = _label(hud_root, "", 24, Color(1.0, 0.95, 0.75))
	message_label.set_anchors_preset(Control.PRESET_CENTER)
	message_label.position = Vector2(-420, -160)
	message_label.custom_minimum_size = Vector2(840, 80)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.visible = false
	# Bottom right: current weapon, ammo and cooldown. Clean and small.
	var weapon_box := VBoxContainer.new()
	weapon_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_box.position = Vector2(-276, -104)
	weapon_box.custom_minimum_size = Vector2(260, 0)
	hud_root.add_child(weapon_box)
	weapon_label = _label(weapon_box, "", 24, Color(1.0, 0.9, 0.5))
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label = _label(weapon_box, "", 18, Color.WHITE)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cooldown_bar = _bar(weapon_box, Color(0.45, 0.85, 1.0), 260.0)
	cooldown_bar.custom_minimum_size = Vector2(260, 7)
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_END
	slots.add_theme_constant_override("separation", 8)
	weapon_box.add_child(slots)
	for i in WeaponData.SHORTCUT_WEAPON_COUNT:
		var slot := _label(slots, "%d %s" % [i + 1,
			String(WeaponData.weapon(i)["name"]).split(" ")[0]], 13,
			Color(1, 1, 1, 0.6))
		slot_labels.append(slot)
	var hint := _label(hud_root,
		"WASD move  Shift dash  Space jump  RMB aim  LMB fire  1-4 weapons  Hold Tab wheel  R reload  Esc pause",
		14, Color(1, 1, 1, 0.55))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(16, -30)
	# Weapon radial wheel, centered, hidden until Tab or touch hold.
	radial_wheel = radial_wheel_node
	radial_wheel.set_anchors_preset(Control.PRESET_CENTER)
	radial_wheel.position = Vector2(-280, -280)
	radial_wheel.size = Vector2(560, 560)
	radial_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radial_wheel.visible = false
	touch_controller._build_touch_controls(hud_root)
	touch_controller.set_touch_mode(DisplayServer.is_touchscreen_available()
		or OS.get_name() == "Android")

func _refresh_slots() -> void:
	if weapon_label == null:
		return
	weapon_label.text = String(WeaponData.weapon(weapon_manager.weapon_index)["name"]).to_upper()
	for i in slot_labels.size():
		var slot: Label = slot_labels[i]
		slot.add_theme_color_override("font_color",
			Color(1.0, 0.85, 0.3) if i == weapon_manager.weapon_index else Color(1, 1, 1, 0.6))

func show_message(text: String, duration: float) -> void:
	if message_label == null:
		return
	message_label.text = text
	message_label.visible = true
	message_timer = duration

func _update_hud(_delta: float) -> void:
	if destruction_bar == null or not hud_root.visible:
		return
	destruction_bar.value = destruction_manager.destruction_percent
	destruction_label.text = "CITY DESTRUCTION %.1f%% / %d%%" % [
		destruction_manager.destruction_percent, int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT)]
	destruction_label.add_theme_color_override("font_color",
		Color(1.0, 0.4, 0.3) if destruction_manager.destruction_percent > 42.0
		else Color(1.0, 0.75, 0.45))
	breakdown_label.text = "Buildings %.0f%%  Roads %.0f%%  Trees %.0f%%  Cars %.0f%%\nPeople: %d down, %d rescued, %d escaped" % [
		DestructionCalculator.category_destruction_percent(destruction_registry.destructibles, "building"),
		DestructionCalculator.category_destruction_percent(destruction_registry.destructibles, "road"),
		DestructionCalculator.category_destruction_percent(destruction_registry.destructibles, "tree"),
		DestructionCalculator.category_destruction_percent(destruction_registry.destructibles, "car"),
		npc_controller.npc_casualties, npc_controller.npc_rescued, npc_controller.npc_escaped]
	player_bar.value = player_state.player_hp
	monster_bar.value = monster_controller.monster_hp
	timer_label.text = "%d:%02d" % [int(game_state.elapsed) / 60, int(game_state.elapsed) % 60]
	var weapon := WeaponData.weapon(weapon_manager.weapon_index)
	var magazine := int(weapon["magazine"])
	if weapon_manager.reload_timer > 0.0:
		ammo_label.text = "RELOADING..."
	elif magazine <= 0:
		ammo_label.text = "AMMO INF"
	else:
		ammo_label.text = "AMMO %d / %d" % [int(weapon_manager.ammo[weapon_manager.weapon_index]), magazine]
	var cooldown_total := maxf(float(weapon["fire_rate"]), 0.01)
	cooldown_bar.value = 100.0 * (1.0 - clampf(weapon_manager.fire_cooldown / cooldown_total, 0.0, 1.0))
	crosshair_label.visible = game_state.state == "playing"
	if monster_controller.monster_state == "kneel":
		objective_label.text = "CORE EXPOSED - %.1fs" % maxf(monster_controller.kneel_timer, 0.0)
		objective_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.25))
	elif monster_controller.monster_state == "dead":
		objective_label.text = "MONSTER DOWN"
		objective_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6))
	elif not monster_controller.monster_target.is_empty():
		objective_label.text = "MONSTER IS SMASHING A %s" % \
			String(monster_controller.monster_target["kind"]).to_upper()
		objective_label.add_theme_color_override("font_color", Color.WHITE)
	else:
		objective_label.text = "STOP THE MONSTER"
		objective_label.add_theme_color_override("font_color", Color.WHITE)


# --- Touch controls ------------------------------------------------------------------------
