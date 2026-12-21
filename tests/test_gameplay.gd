extends SceneTree
## Headless gameplay rule tests. Run with:
##   godot --headless --path . --script tests/test_gameplay.gd
## Exits 0 when every check passes, 1 otherwise.

const Rules := preload("res://scripts/game_rules.gd")

var failures := 0
var checks := 0


func _init() -> void:
	_test_weapon_data()
	_test_damage_zones()
	_test_stagger()
	_test_city_integrity()
	_test_splash()
	if failures == 0:
		print("STARBOY TESTS PASSED (%d checks)" % checks)
		quit(0)
	else:
		printerr("STARBOY TESTS FAILED (%d of %d checks)" % [failures, checks])
		quit(1)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func check_near(actual: float, expected: float, message: String) -> void:
	check(absf(actual - expected) < 0.001,
		"%s (got %.3f, expected %.3f)" % [message, actual, expected])


func _test_weapon_data() -> void:
	check(Rules.weapon_count() == 7, "seven weapons for keys 1-7")
	var expected_ids := ["bazooka", "laser", "rocket", "sniper", "shotgun", "bow", "sword"]
	for i in Rules.weapon_count():
		var weapon := Rules.weapon(i)
		check(String(weapon["id"]) == expected_ids[i],
			"weapon %d is %s" % [i + 1, expected_ids[i]])
		check(float(weapon["damage"]) > 0.0, "weapon %d deals damage" % (i + 1))
		check(float(weapon["fire_rate"]) > 0.0, "weapon %d has a fire rate" % (i + 1))
		check(float(weapon["range"]) > 0.0, "weapon %d has range" % (i + 1))
		check(Rules.weapon_dps(i) > 20.0, "weapon %d DPS is playable" % (i + 1))
	# Bazooka and laser are the fully featured starter pair.
	check(float(Rules.weapon(0)["splash_radius"]) > 0.0, "bazooka has splash")
	check(bool(Rules.weapon(1)["auto"]), "laser is automatic")
	check(int(Rules.weapon(4)["pellets"]) > 1, "shotgun fires pellets")
	check(float(Rules.weapon(3)["damage"]) >= 120.0, "sniper hits hard")
	check(float(Rules.weapon(6)["range"]) < 10.0, "sword is melee range")


func _test_damage_zones() -> void:
	check_near(Rules.apply_damage(100.0, "body", false), 100.0, "body damage is base")
	check_near(Rules.apply_damage(100.0, "knee", false), 150.0, "knee damage is boosted")
	check_near(Rules.apply_damage(100.0, "core", true), 300.0, "exposed core triples")
	check_near(Rules.apply_damage(100.0, "core", false), 40.0, "covered core is armored")
	check_near(Rules.apply_damage(100.0, "armor", false), 40.0, "armor resists")
	check_near(Rules.apply_damage(100.0, "head", false), 125.0, "head bonus")
	check_near(Rules.apply_damage(100.0, "unknown_zone", false), 100.0,
		"unknown zone falls back to body")


func _test_stagger() -> void:
	check(not Rules.should_stagger(0.0, 0), "no stagger at zero leg damage")
	check(not Rules.should_stagger(Rules.stagger_threshold(0) - 1.0, 0),
		"no stagger just below threshold")
	check(Rules.should_stagger(Rules.stagger_threshold(0), 0),
		"stagger at the first threshold")
	check(Rules.stagger_threshold(1) > Rules.stagger_threshold(0),
		"second stagger needs more leg damage")
	check(Rules.stagger_threshold(3) > Rules.stagger_threshold(2),
		"stagger cost keeps rising")
	# A few bazooka knee hits should kneel the monster the first time.
	var bazooka_knee := Rules.apply_damage(float(Rules.weapon(0)["damage"]), "knee", false)
	check(Rules.should_stagger(bazooka_knee * 3.0, 0),
		"three bazooka knee hits stagger once")


func _test_city_integrity() -> void:
	check_near(Rules.city_integrity_after(100.0, Rules.CITY_SMASH_DAMAGE),
		100.0 - Rules.CITY_SMASH_DAMAGE, "smash reduces integrity")
	check_near(Rules.city_integrity_after(3.0, 50.0), 0.0, "integrity clamps at zero")
	check_near(Rules.city_integrity_after(100.0, -10.0), 100.0,
		"negative damage never heals past max")
	check(Rules.city_destroyed(0.0), "zero integrity means the city fell")
	check(not Rules.city_destroyed(0.5), "city survives above zero")
	check(Rules.monster_defeated(0.0), "zero monster HP is a win")
	check(not Rules.monster_defeated(1.0), "monster alive above zero HP")
	# The player gets a fair window: many smashes before the core falls.
	check(Rules.CITY_MAX_INTEGRITY / Rules.CITY_SMASH_DAMAGE >= 10.0,
		"at least ten smashes before defeat")


func _test_splash() -> void:
	check_near(Rules.splash_damage(100.0, 0.0, 7.0), 100.0, "splash center is full")
	check_near(Rules.splash_damage(100.0, 7.0, 7.0), 25.0, "splash edge is quarter")
	check_near(Rules.splash_damage(100.0, 3.5, 7.0), 62.5, "splash mid falloff")
	check_near(Rules.splash_damage(100.0, 99.0, 7.0), 25.0, "splash clamps past edge")
	check_near(Rules.splash_damage(55.0, 2.0, 0.0), 55.0, "no radius means direct hit")
