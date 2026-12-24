class_name PerformanceMetrics
extends RefCounted
## Frame budget snapshot and report helper. The histogram uses fixed
## 0.5 ms buckets and a rolling ten second ring, so recording a frame
## never sorts or allocates. Numbers from software rendering say
## nothing about a phone; the overlay exists so a device screenshot
## can prove quality, render width, governor level and frame cost.

const BUCKET_MS := 0.5
const BUCKET_COUNT := 101
const WINDOW_SECONDS := 10.0

var _frame_ms_ema := 0.0
var _worst_frame_ms := 0.0
var _frames := 0
var _buckets: PackedInt32Array = PackedInt32Array()
var _ring: Array = []
var _ring_time := 0.0


func _init() -> void:
	_buckets.resize(BUCKET_COUNT)


func record_frame(delta: float) -> void:
	if delta <= 0.0:
		return
	var ms := delta * 1000.0
	_frame_ms_ema = ms if _frames == 0 else lerpf(_frame_ms_ema, ms, 0.05)
	_worst_frame_ms = maxf(_worst_frame_ms, ms)
	_frames += 1
	var bucket := clampi(int(ms / BUCKET_MS), 0, BUCKET_COUNT - 1)
	_buckets[bucket] += 1
	_ring.append([delta, bucket, ms])
	_ring_time += delta
	while _ring_time > WINDOW_SECONDS and not _ring.is_empty():
		var old: Array = _ring.pop_front()
		_ring_time -= float(old[0])
		_buckets[int(old[1])] = maxi(_buckets[int(old[1])] - 1, 0)
	if _ring.is_empty():
		_worst_frame_ms = 0.0
	elif ms >= _worst_frame_ms:
		_worst_frame_ms = ms
	elif _frames % 120 == 0:
		_worst_frame_ms = 0.0
		for item in _ring:
			_worst_frame_ms = maxf(_worst_frame_ms, float(item[2]))


func reset() -> void:
	_frame_ms_ema = 0.0
	_worst_frame_ms = 0.0
	_frames = 0
	_ring.clear()
	_ring_time = 0.0
	for i in _buckets.size():
		_buckets[i] = 0


func percentile(fraction: float) -> float:
	var total := _ring.size()
	if total == 0:
		return 0.0
	var wanted := maxi(int(ceil(clampf(fraction, 0.0, 1.0) * float(total))), 1)
	var seen := 0
	for i in _buckets.size():
		seen += _buckets[i]
		if seen >= wanted:
			return (float(i) + 0.5) * BUCKET_MS
	return float(BUCKET_COUNT) * BUCKET_MS


func summary() -> Dictionary:
	var result := snapshot()
	result["frame_ms_avg"] = _frame_ms_ema
	result["frame_ms_p50"] = percentile(0.50)
	result["frame_ms_p95"] = percentile(0.95)
	result["frame_ms_p99"] = percentile(0.99)
	result["frame_ms_worst"] = _worst_frame_ms
	result["frames_sampled"] = _frames
	return result


static func snapshot() -> Dictionary:
	return {
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"process_ms": Performance.get_monitor(
			Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(
			Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"draw_calls": int(Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects_in_frame": int(Performance.get_monitor(
			Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives_in_frame": int(Performance.get_monitor(
			Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"video_mem_mb": Performance.get_monitor(
			Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"texture_mem_mb": Performance.get_monitor(
			Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"static_mem_mb": Performance.get_monitor(
			Performance.MEMORY_STATIC) / 1048576.0,
		"node_count": int(Performance.get_monitor(
			Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(
			Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"physics_active_objects": int(Performance.get_monitor(
			Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
	}


func report_text(state: Dictionary = {}) -> String:
	var data := summary()
	var quality := String(state.get("quality_name", "?"))
	var platform := String(state.get("platform", OS.get_name()))
	var line1 := "Q %s/%s  render %dx%d scale %.3f gov %s %d  view %dx%d" % [
		quality, platform,
		int(round(float(state.get("render_width", 0.0)))),
		int(round(float(state.get("render_height", 0.0)))),
		float(state.get("render_scale", 1.0)),
		String(state.get("governor_name", "TARGET")),
		int(round(float(state.get("governor_width", 0.0)))),
		int(round(float(state.get("viewport_width", 0.0)))),
		int(round(float(state.get("viewport_height", 0.0))))]
	var line2 := "FPS %.0f  frame %.1fms ema %.1f  p95 %.1f  p99 %.1f  worst10s %.1f" % [
		float(data["fps"]), float(data["frame_ms_p50"]),
		float(state.get("ema_ms", data["frame_ms_avg"])),
		float(data["frame_ms_p95"]), float(data["frame_ms_p99"]),
		float(data["frame_ms_worst"])]
	var line3 := "CPU process %.2fms physics %.2fms  draw %d  objects %d  prim %dk" % [
		float(data["process_ms"]), float(data["physics_ms"]),
		int(data["draw_calls"]), int(data["objects_in_frame"]),
		int(round(float(data["primitives_in_frame"]) / 1000.0))]
	var line4 := "VRAM %.0fMB tex %.0fMB nodes %d  MSAA %dx glow %s shadow %dm/%d PSSM%d" % [
		float(data["video_mem_mb"]), float(data["texture_mem_mb"]),
		int(data["node_count"]), int(state.get("msaa", 0)),
		"on" if bool(state.get("glow", false)) else "off",
		int(round(float(state.get("shadow_distance", 0.0)))),
		int(state.get("shadow_atlas", 0)),
		4 if int(state.get("shadow_mode", 1)) == 2 else 2]
	return line1 + "\n" + line2 + "\n" + line3 + "\n" + line4
