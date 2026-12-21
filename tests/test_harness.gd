extends SceneTree
## Shared headless test harness. Each suite extends this file, runs its
## checks, then calls finish with the expected check count so a silently
## dropped test function fails the suite instead of passing quietly.

var failures := 0
var checks := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func check_near(actual: float, expected: float, message: String) -> void:
	check(absf(actual - expected) < 0.001,
		"%s (got %.3f, expected %.3f)" % [message, actual, expected])


func finish(suite_name: String, expected_checks: int) -> void:
	if checks != expected_checks:
		failures += 1
		printerr("FAIL: %s ran %d checks, expected %d" % [suite_name, checks, expected_checks])
	if failures == 0:
		print("STARBOY %s TESTS PASSED (%d checks)" % [suite_name, checks])
		quit(0)
	else:
		printerr("STARBOY %s TESTS FAILED (%d of %d checks)" % [suite_name, failures, checks])
		quit(1)
