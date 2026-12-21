class_name PerformanceMetrics
extends RefCounted
## Frame budget snapshot and report helper. Pure reads of engine monitors,
## so the HUD debug overlay, settings screen and headless checks can all
## use it without owning scene nodes. Numbers from a software renderer or
## headless run say nothing about a real phone or gaming PC; they only
## show relative cost between builds on the same machine.

var _frame_ms_ema := 0.0
var _worst_frame_ms := 0.0
var _frames := 0


## Feed real frame deltas (seconds) to track smoothed and worst frame
## time. The worst frame is what players feel as a hitch.
func record_frame(delta: float) -> void:
	if delta <= 0.0:
		return
	var ms := delta * 1000.0
	_frame_ms_ema = ms if _frames == 0 else lerpf(_frame_ms_ema, ms, 0.05)
	_worst_frame_ms = maxf(_worst_frame_ms, ms)
	_frames += 1


func reset() -> void:
	_frame_ms_ema = 0.0
	_worst_frame_ms = 0.0
	_frames = 0


func summary() -> Dictionary:
	var result := snapshot()
	result["frame_ms_avg"] = _frame_ms_ema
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


static func report_text() -> String:
	var data := snapshot()
	return "FPS %.0f  process %.2f ms  physics %.2f ms\n" % [
			float(data["fps"]), float(data["process_ms"]),
			float(data["physics_ms"])] \
		+ "draw calls %d  objects %d  primitives %d\n" % [
			int(data["draw_calls"]), int(data["objects_in_frame"]),
			int(data["primitives_in_frame"])] \
		+ "video %.1f MB  textures %.1f MB  nodes %d" % [
			float(data["video_mem_mb"]), float(data["texture_mem_mb"]),
			int(data["node_count"])]
