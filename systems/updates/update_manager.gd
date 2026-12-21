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
var checksum_asset: Dictionary = {}
var downloaded_update_path := ""
var checksum_http: HTTPRequest
var last_update_error := ""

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
	checksum_http = HTTPRequest.new()
	checksum_http.timeout = 30.0
	add_child(checksum_http)
	checksum_http.request_completed.connect(_on_checksum_completed)
	_report_previous_update_result()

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
	checksum_asset = {}
	for asset in release.get("assets", []):
		if not (asset is Dictionary):
			continue
		var asset_name := String(asset.get("name", ""))
		if asset_name.ends_with(wanted_suffix) and update_asset.is_empty():
			update_asset = asset
		elif asset_name == "SHA256SUMS":
			checksum_asset = asset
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
	# Android scoped storage often refuses direct Downloads writes from
	# an app without a document provider. Probe with a tiny file and
	# fall back to the app folder, telling the player the exact path.
	if download_dir != "" and not _can_write_dir(download_dir):
		download_dir = ""
	if download_dir == "":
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

func _can_write_dir(dir_path: String) -> bool:
	var probe_path := dir_path.path_join(".starboy_write_test")
	var probe := FileAccess.open(probe_path, FileAccess.WRITE)
	if probe == null:
		return false
	probe.store_string("ok")
	probe.close()
	DirAccess.remove_absolute(probe_path)
	return true


func _on_update_download_completed(result: int, response_code: int,
		_headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		last_update_error = "Download failed (result %d, HTTP %d)." % [
			result, response_code]
		update_status.text = "Download failed. Check your connection and try again.\n" + last_update_error
		return
	var digest := String(update_asset.get("digest", ""))
	if digest.begins_with("sha256:"):
		_verify_download(digest.trim_prefix("sha256:").to_lower())
	elif not checksum_asset.is_empty():
		update_status.text = "Downloaded. Verifying against SHA256SUMS..."
		var headers := PackedStringArray(
			["User-Agent: Starboy/" + GameStateRules.VERSION])
		var error := checksum_http.request(
			String(checksum_asset.get("browser_download_url", "")), headers)
		if error != OK:
			_finish_download(false,
				"Could not fetch SHA256SUMS, so the download is unverified.")
	else:
		_finish_download(false, "No checksum was published for this build.")


func _on_checksum_completed(result: int, response_code: int,
		_headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_finish_download(false,
			"Could not fetch SHA256SUMS, so the download is unverified.")
		return
	var asset_name := String(update_asset.get("name", ""))
	for line in body.get_string_from_utf8().split("\n"):
		var parts := line.strip_edges().split(" ", false)
		if parts.size() >= 2 and String(parts[parts.size() - 1]) \
				.trim_prefix("*") == asset_name:
			_verify_download(String(parts[0]).to_lower())
			return
	_finish_download(false,
		"SHA256SUMS did not list this file, so it is unverified.")


func _verify_download(expected: String) -> void:
	var actual := _sha256_of_file(downloaded_update_path)
	if actual == "" or actual != expected:
		last_update_error = "Checksum mismatch. Expected %s, got %s." % [
			expected, actual]
		update_status.text = "Checksum mismatch. The download was deleted and not trusted. Try again later."
		DirAccess.remove_absolute(downloaded_update_path)
		downloaded_update_path = ""
		return
	_finish_download(true, "SHA-256 checksum verified.")


func _finish_download(verified: bool, note: String) -> void:
	update_status.text = "%s\nSaved to: %s" % [note, downloaded_update_path]
	if OS.get_name() == "Android":
		update_status.text += "\nTap Install Update. If Android does not open the installer, open this APK from your Downloads or files app and allow installs from that app. A first release signed build may require uninstalling the old debug signed build once."
		update_install_button.text = "Install Update"
	else:
		update_status.text += "\nTap Install and Restart to swap this copy safely with a backup kept beside it, or close the game and replace Starboy.exe yourself."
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

func _report_previous_update_result() -> void:
	# The Windows helper leaves a result file next to the download. If a
	# previous update rolled back, say so instead of failing silently.
	var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if downloads == "":
		return
	var result_path := downloads.path_join("starboy_update_result.txt")
	if not FileAccess.file_exists(result_path):
		return
	var file := FileAccess.open(result_path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text().strip_edges()
	DirAccess.remove_absolute(result_path)
	if text.begins_with("ERROR") or text.begins_with("ROLLBACK"):
		last_update_error = text
		update_label.text = "Update did not finish"
		update_status.text = text + "\nYour previous version was kept. You can retry from the release page."
		update_banner.visible = true


func _install_downloaded_update() -> void:
	if downloaded_update_path == "" or not FileAccess.file_exists(downloaded_update_path):
		update_status.text = "No downloaded update found. Tap Update first."
		return
	if OS.get_name() == "Android":
		# Without a custom Gradle template and FileProvider, Godot cannot
		# hand Android a content URI for the APK, and file URIs are
		# blocked on modern Android. Try the shell open anyway, then give
		# exact manual steps. This path is not device verified.
		var error := OS.shell_open("file://" + downloaded_update_path)
		if error != OK:
			last_update_error = "Android installer could not be opened automatically (error %d)." % error
		update_status.text = "If the system installer did not open, install manually:\n1. Open your Downloads or files app.\n2. Tap %s\n3. Allow installs from that app if Android asks.\n4. If Android refuses because the signing key changed, uninstall the old Starboy once, then install this APK. Future updates keep the same key." % downloaded_update_path
		return
	# Windows: helper waits for this process, backs up the current exe,
	# swaps in the new one, relaunches, and rolls back on failure while
	# leaving a result file the next launch reports.
	var current_exe := OS.get_executable_path()
	if current_exe.contains("\"") or downloaded_update_path.contains("\""):
		update_status.text = "Update path contains a quote character. Close the game and replace Starboy.exe manually."
		return
	var backup_exe := current_exe + ".bak"
	var result_path := downloaded_update_path.get_base_dir().path_join(
		"starboy_update_result.txt")
	var helper_path := downloaded_update_path.get_base_dir().path_join(
		"starboy_update_helper.bat")
	var helper := FileAccess.open(helper_path, FileAccess.WRITE)
	if helper == null:
		last_update_error = "Could not write the update helper."
		update_status.text = last_update_error + " Close the game and replace Starboy.exe manually."
		return
	var pid := OS.get_process_id()
	helper.store_string("@echo off\r\n"
		+ "setlocal\r\n"
		+ ":waitloop\r\n"
		+ "tasklist /FI \"PID eq " + str(pid) + "\" | findstr /I \"Starboy\" > nul\r\n"
		+ "if not errorlevel 1 (\r\n"
		+ "  timeout /t 1 /nobreak > nul\r\n"
		+ "  goto waitloop\r\n"
		+ ")\r\n"
		+ "copy /Y \"" + current_exe + "\" \"" + backup_exe + "\" > nul\r\n"
		+ "if errorlevel 1 goto rollback\r\n"
		+ "copy /Y \"" + downloaded_update_path + "\" \"" + current_exe + ".new\" > nul\r\n"
		+ "if errorlevel 1 goto rollback\r\n"
		+ "move /Y \"" + current_exe + ".new\" \"" + current_exe + "\" > nul\r\n"
		+ "if errorlevel 1 goto rollback\r\n"
		+ "echo OK Updated. Backup kept at " + backup_exe + " > \"" + result_path + "\"\r\n"
		+ "start \"\" \"" + current_exe + "\"\r\n"
		+ "del \"%~f0\"\r\n"
		+ "exit /b 0\r\n"
		+ ":rollback\r\n"
		+ "if exist \"" + backup_exe + "\" copy /Y \"" + backup_exe + "\" \"" + current_exe + "\" > nul\r\n"
		+ "echo ROLLBACK The update could not replace Starboy.exe, so the previous version was restored. > \"" + result_path + "\"\r\n"
		+ "start \"\" \"" + current_exe + "\"\r\n"
		+ "del \"%~f0\"\r\n")
	helper.close()
	save_manager._save_run()
	update_status.text = "Installing. Starboy will restart. A backup of this version stays beside the exe as Starboy.exe.bak."
	var helper_pid := OS.create_process("cmd.exe",
		PackedStringArray(["/c", "start", "", helper_path]))
	if helper_pid < 0:
		last_update_error = "Could not start the update helper."
		update_status.text = last_update_error + " Close the game and replace Starboy.exe manually."
		return
	get_tree().quit()
