class_name UpdateVersion
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

static func parse_version(text: String) -> Array:
	var cleaned := text.strip_edges().trim_prefix("v").trim_prefix("V")
	var parts := cleaned.split("-")[0].split(".")
	var numbers: Array = []
	for part in parts:
		numbers.append(int(part) if part.is_valid_int() else 0)
	while numbers.size() < 3:
		numbers.append(0)
	return numbers


## Returns 1 when a is newer, -1 when b is newer, 0 when equal.

static func compare_versions(a: String, b: String) -> int:
	var left := parse_version(a)
	var right := parse_version(b)
	for i in maxi(left.size(), right.size()):
		var l := int(left[i]) if i < left.size() else 0
		var r := int(right[i]) if i < right.size() else 0
		if l != r:
			return 1 if l > r else -1
	return 0

static func is_newer_version(candidate: String, current: String) -> bool:
	return compare_versions(candidate, current) > 0
