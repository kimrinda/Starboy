class_name UpdateManager
extends Node


const UPDATE_API_URL := "https://api.github.com/repos/kimrinda/Starboy/releases/latest"
const UPDATE_PAGE_URL := "https://github.com/kimrinda/Starboy/releases"
var hud_controller: Node
var menu_controller: Node
var save_manager: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	hud_controller = dependencies["hud"]
	menu_controller = dependencies["menus"]
	save_manager = dependencies["save"]
	game_state = dependencies["state"]

var update_banner: Control
var update_label: Label
var update_status: Label
var update_install_button: Button
var update_http: HTTPRequest
var download_http: HTTPRequest
var update_checked := false
var latest_version := ""
var latest_release_url := UPDATE_PAGE_URL
var update_asset: Dictionary = {}
var downloaded_update_path := ""

func _build_update_banner() -> void:
	update_banner = PanelContainer.new()
	update_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	update_banner.position = Vector2(-470, 16)
	update_banner.custom_minimum_size = Vector2(450, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.1, 0.2, 0.94)
	style.border_color = Color(1.0, 0.78, 0.25, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	update_banner.add_theme_stylebox_override("panel", style)
	menu_controller.ui_layer.add_child(update_banner)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	update_banner.add_child(box)
	update_label = hud_controller._label(box, "New release available", 20, Color(1.0, 0.88, 0.5))
	update_status = hud_controller._label(box, "", 15, Color(0.9, 0.94, 1.0))
	update_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_status.custom_minimum_size = Vector2(420, 0)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	var update_button := Button.new()
	update_button.text = "Update"
	update_button.focus_mode = Control.FOCUS_NONE
	update_button.add_theme_font_size_override("font_size", 18)
	update_button.pressed.connect(_download_update)
	buttons.add_child(update_button)
	var changelog_button := Button.new()
	changelog_button.text = "Changelog"
	changelog_button.focus_mode = Control.FOCUS_NONE
	changelog_button.add_theme_font_size_override("font_size", 18)
	changelog_button.pressed.connect(func() -> void:
		OS.shell_open(latest_release_url))
	buttons.add_child(changelog_button)
	var later_button := Button.new()
	later_button.text = "Later"
	later_button.focus_mode = Control.FOCUS_NONE
	later_button.add_theme_font_size_override("font_size", 18)
	later_button.pressed.connect(func() -> void: update_banner.visible = false)
	buttons.add_child(later_button)
	update_install_button = Button.new()
	update_install_button.text = "Install and Restart"
	update_install_button.focus_mode = Control.FOCUS_NONE
	update_install_button.add_theme_font_size_override("font_size", 18)
	update_install_button.visible = false
	update_install_button.pressed.connect(_install_downloaded_update)
	box.add_child(update_install_button)
	update_banner.visible = false
	update_http = HTTPRequest.new()
	update_http.timeout = 8.0
	add_child(update_http)
	update_http.request_completed.connect(_on_update_check_completed)
	download_http = HTTPRequest.new()
	download_http.timeout = 120.0
	add_child(download_http)
	download_http.request_completed.connect(_on_update_download_completed)

func _check_for_updates() -> void:
	if update_checked or game_state.state != "menu":
		return
	update_checked = true
	var headers := PackedStringArray([
		"User-Agent: Starboy/" + GameStateRules.VERSION,
		"Accept: application/vnd.github+json",
	])
	var error := update_http.request(UPDATE_API_URL, headers)
	if error != OK:
		return # Offline or blocked: stay silent.

func _on_update_check_completed(result: int, response_code: int,
		_headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		return
	var release: Dictionary = parsed
	latest_version = String(release.get("tag_name", "")).trim_prefix("v")
	latest_release_url = String(release.get("html_url", UPDATE_PAGE_URL))
	if latest_version == "" or not UpdateVersion.is_newer_version(latest_version, GameStateRules.VERSION):
		return
	var wanted_suffix := ".apk" if OS.get_name() == "Android" else ".exe"
	update_asset = {}
	for asset in release.get("assets", []):
		if asset is Dictionary and String(asset.get("name", "")).ends_with(wanted_suffix):
			update_asset = asset
			break
	update_label.text = "New release: Starboy v" + latest_version
	update_status.text = "You have v%s. Download the update here, or read the changelog first." % GameStateRules.VERSION
	if game_state.state == "menu":
		update_banner.visible = true

func _download_update() -> void:
	if update_asset.is_empty():
		OS.shell_open(latest_release_url)
		return
	var asset_name := String(update_asset.get("name", "Starboy-update"))
	var download_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if download_dir == "" or OS.get_name() == "Android":
		download_dir = ProjectSettings.globalize_path("user://updates")
		DirAccess.make_dir_recursive_absolute(download_dir)
	downloaded_update_path = download_dir.path_join(asset_name)
	download_http.download_file = downloaded_update_path
	update_status.text = "Downloading " + asset_name + "..."
	var headers := PackedStringArray(["User-Agent: Starboy/" + GameStateRules.VERSION])
	var error := download_http.request(
		String(update_asset.get("browser_download_url", "")), headers)
	if error != OK:
		update_status.text = "Download could not start. Use Changelog to open the release page."

func _on_update_download_completed(result: int, response_code: int,
		_headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		update_status.text = "Download failed. Check your connection and try again."
		return
	var digest := String(update_asset.get("digest", ""))
	if digest.begins_with("sha256:"):
		var expected := digest.trim_prefix("sha256:").to_lower()
		var actual := _sha256_of_file(downloaded_update_path)
		if actual != expected:
			update_status.text = "Checksum mismatch. The download was not trusted. Try again later."
			DirAccess.remove_absolute(downloaded_update_path)
			downloaded_update_path = ""
			return
		update_status.text = "Download verified (SHA-256 match).\nSaved to: " + downloaded_update_path
	else:
		update_status.text = "Downloaded.\nSaved to: " + downloaded_update_path
	if OS.get_name() == "Android":
		update_status.text += "\nTap Install and Restart, then confirm the system install prompt."
		update_install_button.text = "Install Update"
	else:
		update_status.text += "\nTap Install and Restart to replace this copy safely, or close the game and replace Starboy.exe with the downloaded file yourself."
		update_install_button.text = "Install and Restart"
	update_install_button.visible = true

func _sha256_of_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	while not file.eof_reached():
		hashing.update(file.get_buffer(65536))
	return hashing.finish().hex_encode()

func _install_downloaded_update() -> void:
	if downloaded_update_path == "" or not FileAccess.file_exists(downloaded_update_path):
		update_status.text = "No downloaded update found. Tap Update first."
		return
	if OS.get_name() == "Android":
		# Hand the APK to Android, which shows its own install confirmation.
		var error := OS.shell_open("file://" + downloaded_update_path)
		if error != OK:
			update_status.text = "Could not open the installer. Open the APK from your files app: " + downloaded_update_path
		return
	# Windows: a tiny helper waits for this process to exit, copies the new
	# single exe over the current one, then relaunches it. The downloaded
	# file stays in Downloads as a backup either way.
	var current_exe := OS.get_executable_path()
	var helper_path := downloaded_update_path.get_base_dir().path_join(
		"starboy_update_helper.bat")
	var helper := FileAccess.open(helper_path, FileAccess.WRITE)
	if helper == null:
		update_status.text = "Could not write the update helper. Close the game and replace Starboy.exe manually."
		return
	helper.store_string("@echo off\r\n" +
		"timeout /t 2 /nobreak > nul\r\n" +
		"copy /Y \"" + downloaded_update_path + "\" \"" + current_exe + "\" > nul\r\n" +
		"start \"\" \"" + current_exe + "\"\r\n" +
		"del \"%~f0\"\r\n")
	helper.close()
	save_manager._save_run()
	var pid := OS.create_process("cmd.exe",
		PackedStringArray(["/c", "start", "", helper_path]))
	if pid < 0:
		update_status.text = "Could not start the update helper. Close the game and replace Starboy.exe manually."
		return
	get_tree().quit()
