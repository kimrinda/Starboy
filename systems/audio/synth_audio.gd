class_name SynthAudio
extends RefCounted
## Procedural sound effects generated as AudioStreamWAV data at runtime.
## No audio files are shipped; every effect is a small synthesized buffer.
##
## Optional weapon sample slots (0.8.0): a clearly licensed recording may
## be dropped at res://assets/audio/weapons/<weapon_id>_<variant>.ogg
## (variant 0 to 3, .wav also accepted) and it replaces the synth buffer
## for that variant. Only use recordings whose license clearly allows
## redistribution inside a public repo and a shipped game, for example
## CC0 material from freesound.org (filter: CC0) or kenney.nl audio packs.
## Never drop raw Sonniss GDC bundle files or any unclear license file
## into the repo: bundle terms allow use in a product, not redistribution
## of the raw files from a public repository. When a slot is missing or
## fails to load, the synthesized profile below is the automatic fallback,
## so the game stays fully playable offline with zero shipped audio.

const SAMPLE_RATE := 44100
const CHANNELS := 2
const BYTES_PER_FRAME := 4 # 16 bit stereo

static var _cache: Dictionary = {}
static var _ambience_cache: Dictionary = {}
static var _music_cache_by_state: Dictionary = {}
static var _sample_misses: Dictionary = {}

const WEAPON_IDS: Array = ["bazooka", "laser", "rocket", "sniper",
	"shotgun", "bow", "sword", "minigun", "grenade", "railgun", "cryo"]
const WEAPON_VARIANT_COUNT := 4
const SAMPLE_SLOT_DIR := "res://assets/audio/weapons/"


## Layered effect profiles. Each layer is
## [kind, delay, duration, freq_start, freq_end, volume, decay] where kind
## is tone, sub, noise, crackle, growl, mech, crack, tail or clink.
const PROFILES: Dictionary = {
	# Weapon profiles follow one physical recipe, tuned per weapon:
	# mech = trigger, bolt or breech click in the first 15 ms,
	# crack = supersonic snap, sub or tone = low body punch,
	# tail = filtered city canyon echo. Four variants per weapon plus
	# pitch jitter in AudioManager keep rapid fire from sounding looped.
	"bazooka": [1.25, [["mech", 0.0, 0.05, 1400.0, 700.0, 0.55, 2.6], ["crack", 0.0, 0.09, 5200.0, 1600.0, 0.7, 2.4], ["sub", 0.0, 0.55, 165.0, 38.0, 1.0, 2.1], ["noise", 0.02, 0.75, 950.0, 280.0, 0.62, 1.6], ["tail", 0.16, 1.0, 1300.0, 320.0, 0.34, 1.35], ["crackle", 0.08, 0.85, 0.0, 0.0, 0.26, 1.5]]],
	"rocket": [1.15, [["mech", 0.0, 0.04, 1700.0, 900.0, 0.45, 2.6], ["crack", 0.0, 0.07, 4600.0, 1500.0, 0.55, 2.4], ["sub", 0.0, 0.42, 140.0, 44.0, 0.8, 2.2], ["noise", 0.0, 0.85, 1700.0, 480.0, 0.58, 1.4], ["tail", 0.14, 0.95, 1600.0, 380.0, 0.3, 1.35]]],
	"laser": [0.45, [["mech", 0.0, 0.03, 2600.0, 1500.0, 0.35, 2.6], ["crack", 0.0, 0.05, 6800.0, 2600.0, 0.4, 2.4], ["tone", 0.0, 0.24, 920.0, 120.0, 0.62, 1.7], ["tone", 0.0, 0.18, 2760.0, 720.0, 0.24, 1.9], ["tail", 0.06, 0.34, 2400.0, 700.0, 0.16, 1.6]]],
	"sniper": [1.35, [["mech", 0.0, 0.045, 1900.0, 950.0, 0.6, 2.6], ["crack", 0.0, 0.08, 7600.0, 1900.0, 1.0, 2.5], ["sub", 0.0, 0.5, 185.0, 38.0, 0.95, 2.3], ["noise", 0.03, 0.3, 2800.0, 700.0, 0.5, 1.9], ["tail", 0.18, 1.1, 1900.0, 360.0, 0.38, 1.3]]],
	"shotgun": [1.05, [["mech", 0.0, 0.05, 1200.0, 600.0, 0.6, 2.6], ["crack", 0.0, 0.1, 5600.0, 1300.0, 0.95, 2.3], ["sub", 0.0, 0.46, 160.0, 40.0, 0.95, 2.3], ["noise", 0.01, 0.4, 2300.0, 460.0, 0.62, 1.8], ["tail", 0.15, 0.85, 1500.0, 330.0, 0.34, 1.35], ["crackle", 0.04, 0.4, 0.0, 0.0, 0.28, 1.8]]],
	"bow": [0.6, [["mech", 0.0, 0.04, 900.0, 1400.0, 0.4, 2.4], ["crack", 0.0, 0.05, 3400.0, 1200.0, 0.3, 2.3], ["tone", 0.0, 0.2, 540.0, 1080.0, 0.42, 2.0], ["sub", 0.0, 0.18, 205.0, 105.0, 0.4, 2.4], ["tail", 0.05, 0.5, 1500.0, 520.0, 0.18, 1.6]]],
	"sword": [0.55, [["mech", 0.0, 0.035, 2100.0, 1200.0, 0.32, 2.5], ["crack", 0.01, 0.06, 4200.0, 1500.0, 0.3, 2.3], ["noise", 0.0, 0.3, 3300.0, 850.0, 0.48, 1.6], ["tone", 0.02, 0.34, 2150.0, 1420.0, 0.2, 1.8], ["tail", 0.08, 0.42, 2100.0, 640.0, 0.16, 1.6]]],
	"minigun": [0.3, [["mech", 0.0, 0.03, 2300.0, 1100.0, 0.5, 2.6], ["crack", 0.0, 0.055, 6200.0, 1700.0, 0.8, 2.5], ["sub", 0.0, 0.16, 175.0, 62.0, 0.62, 2.5], ["tail", 0.05, 0.22, 1800.0, 520.0, 0.2, 1.7]]],
	"minigun_spin": [0.7, [["mech", 0.0, 0.06, 800.0, 1600.0, 0.3, 2.0], ["tone", 0.0, 0.62, 230.0, 1020.0, 0.34, 1.05], ["noise", 0.0, 0.62, 850.0, 2700.0, 0.26, 1.15], ["tone", 0.08, 0.5, 460.0, 1560.0, 0.15, 1.15]]],
	"grenade": [0.9, [["mech", 0.0, 0.045, 1050.0, 560.0, 0.55, 2.6], ["crack", 0.0, 0.07, 3800.0, 1100.0, 0.55, 2.4], ["sub", 0.0, 0.38, 195.0, 52.0, 0.9, 2.2], ["noise", 0.01, 0.45, 1250.0, 360.0, 0.5, 1.7], ["tail", 0.13, 0.72, 1200.0, 320.0, 0.28, 1.4]]],
	"railgun": [1.35, [["mech", 0.0, 0.04, 3000.0, 1700.0, 0.5, 2.6], ["crack", 0.0, 0.09, 8200.0, 2100.0, 1.0, 2.4], ["tone", 0.0, 0.46, 2400.0, 160.0, 0.72, 1.7], ["sub", 0.0, 0.68, 155.0, 32.0, 0.95, 2.0], ["tail", 0.16, 1.12, 2600.0, 480.0, 0.36, 1.3]]],
	"cryo": [0.6, [["mech", 0.0, 0.04, 2400.0, 1400.0, 0.36, 2.5], ["crack", 0.0, 0.06, 7000.0, 2800.0, 0.42, 2.3], ["noise", 0.0, 0.4, 5200.0, 1700.0, 0.52, 1.5], ["tone", 0.0, 0.34, 1750.0, 2550.0, 0.24, 1.6], ["tail", 0.08, 0.46, 3200.0, 900.0, 0.18, 1.6], ["crackle", 0.05, 0.34, 0.0, 0.0, 0.24, 1.8]]],
	"cryo_hit": [0.55, [["crack", 0.0, 0.06, 7600.0, 3000.0, 0.45, 2.3], ["crackle", 0.0, 0.46, 0.0, 0.0, 0.52, 1.7], ["tone", 0.0, 0.36, 2850.0, 1450.0, 0.28, 1.8], ["tail", 0.06, 0.44, 3000.0, 850.0, 0.18, 1.6]]],
	# Tactile handling and impact sounds, scheduled at the physical
	# moment they belong to: shell on asphalt, bolt after the shot,
	# magazine beats across a reload, heat venting, string under draw.
	"shell_clink": [0.32, [["clink", 0.0, 0.26, 4200.0, 3900.0, 0.5, 2.2], ["clink", 0.07, 0.2, 5600.0, 5100.0, 0.3, 2.4], ["crack", 0.0, 0.03, 6500.0, 3000.0, 0.3, 2.5]]],
	"sniper_bolt": [0.5, [["mech", 0.0, 0.06, 1500.0, 800.0, 0.55, 2.5], ["clink", 0.1, 0.18, 3400.0, 3100.0, 0.3, 2.3], ["mech", 0.24, 0.07, 1100.0, 1900.0, 0.6, 2.5], ["tail", 0.05, 0.4, 1400.0, 500.0, 0.14, 1.7]]],
	"reload_mag_out": [0.34, [["mech", 0.0, 0.06, 900.0, 520.0, 0.55, 2.5], ["clink", 0.08, 0.2, 2600.0, 2300.0, 0.28, 2.3], ["noise", 0.03, 0.2, 1100.0, 420.0, 0.3, 1.9]]],
	"reload_mag_in": [0.36, [["mech", 0.0, 0.06, 700.0, 1300.0, 0.62, 2.5], ["sub", 0.0, 0.14, 220.0, 120.0, 0.4, 2.5], ["clink", 0.1, 0.18, 3100.0, 2800.0, 0.26, 2.3]]],
	"reload_rack": [0.44, [["mech", 0.0, 0.07, 1600.0, 850.0, 0.58, 2.5], ["noise", 0.05, 0.16, 2200.0, 800.0, 0.34, 2.0], ["mech", 0.2, 0.07, 1050.0, 1850.0, 0.64, 2.5], ["tail", 0.04, 0.36, 1500.0, 520.0, 0.14, 1.7]]],
	"reload_shell": [0.34, [["mech", 0.0, 0.05, 1200.0, 700.0, 0.5, 2.5], ["clink", 0.06, 0.18, 3800.0, 3400.0, 0.3, 2.3], ["sub", 0.0, 0.1, 240.0, 140.0, 0.32, 2.5]]],
	"overheat_hiss": [1.15, [["crack", 0.0, 0.08, 7200.0, 3400.0, 0.4, 2.2], ["noise", 0.0, 1.05, 5600.0, 1500.0, 0.52, 1.25], ["tone", 0.0, 0.7, 1900.0, 620.0, 0.2, 1.5], ["tail", 0.12, 0.95, 3400.0, 900.0, 0.18, 1.4]]],
	"bow_draw": [1.15, [["growl", 0.0, 1.05, 140.0, 210.0, 0.22, 0.85], ["noise", 0.0, 1.05, 900.0, 1500.0, 0.2, 0.9], ["tone", 0.1, 0.95, 420.0, 640.0, 0.14, 0.9]]],
	"rail_charge": [1.05, [["tone", 0.0, 0.98, 320.0, 2400.0, 0.34, 0.8], ["tone", 0.05, 0.92, 640.0, 3600.0, 0.16, 0.85], ["noise", 0.0, 0.98, 1200.0, 4200.0, 0.18, 0.9]]],
	"charge_full": [0.3, [["tone", 0.0, 0.2, 1180.0, 1560.0, 0.34, 1.9], ["clink", 0.0, 0.18, 3200.0, 3000.0, 0.2, 2.2]]],
	"armor_hit": [0.5, [["clink", 0.0, 0.34, 2350.0, 2050.0, 0.55, 2.0], ["crack", 0.0, 0.05, 5800.0, 2200.0, 0.5, 2.4], ["sub", 0.0, 0.2, 260.0, 130.0, 0.42, 2.4], ["tail", 0.05, 0.42, 1800.0, 560.0, 0.2, 1.6]]],
	"grenade_bounce": [0.4, [["clink", 0.0, 0.24, 1900.0, 1650.0, 0.48, 2.2], ["sub", 0.0, 0.16, 280.0, 150.0, 0.45, 2.5], ["crack", 0.0, 0.04, 4600.0, 2000.0, 0.32, 2.4]]],
	"explosion": [2.2, [["sub", 0.0, 1.4, 110.0, 26.0, 1.0, 1.7], ["noise", 0.0, 0.5, 3000.0, 300.0, 0.85, 2.0], ["noise", 0.08, 1.6, 700.0, 120.0, 0.55, 1.3], ["crackle", 0.15, 1.8, 0.0, 0.0, 0.42, 1.1], ["sub", 0.3, 1.2, 64.0, 30.0, 0.6, 1.5]]],
	"debris": [1.4, [["crackle", 0.0, 1.2, 0.0, 0.0, 0.5, 1.2], ["noise", 0.0, 0.9, 900.0, 200.0, 0.3, 1.4], ["sub", 0.1, 0.7, 80.0, 36.0, 0.4, 1.8]]],
	"glass_shatter": [0.8, [["crackle", 0.0, 0.6, 0.0, 0.0, 0.55, 1.6], ["tone", 0.0, 0.3, 3400.0, 2600.0, 0.2, 2.0], ["noise", 0.0, 0.25, 6000.0, 2500.0, 0.35, 2.2]]],
	"hit": [0.3, [["tone", 0.0, 0.14, 420.0, 180.0, 0.5, 2.2], ["noise", 0.0, 0.12, 1400.0, 500.0, 0.3, 2.2]]],
	"flesh_hit": [0.6, [["crack", 0.0, 0.05, 3200.0, 1100.0, 0.42, 2.3], ["sub", 0.0, 0.34, 170.0, 52.0, 0.78, 2.1], ["noise", 0.0, 0.3, 760.0, 200.0, 0.55, 1.8], ["crackle", 0.02, 0.38, 0.0, 0.0, 0.3, 1.7], ["tail", 0.07, 0.48, 900.0, 300.0, 0.18, 1.6]]],
	"core_hit": [0.6, [["tone", 0.0, 0.35, 880.0, 1760.0, 0.55, 1.6], ["tone", 0.0, 0.3, 1320.0, 2200.0, 0.3, 1.8], ["noise", 0.0, 0.2, 3000.0, 1200.0, 0.2, 2.0]]],
	"roar": [2.4, [["growl", 0.0, 1.9, 82.0, 52.0, 1.0, 1.1], ["growl", 0.05, 1.7, 164.0, 104.0, 0.55, 1.2], ["noise", 0.0, 1.8, 900.0, 260.0, 0.42, 1.1], ["sub", 0.0, 2.0, 48.0, 30.0, 0.8, 1.2], ["noise", 0.7, 1.4, 1400.0, 420.0, 0.18, 1.3]]],
	"stomp": [0.9, [["sub", 0.0, 0.6, 84.0, 30.0, 0.95, 2.0], ["noise", 0.0, 0.4, 600.0, 140.0, 0.45, 1.8], ["crackle", 0.03, 0.5, 0.0, 0.0, 0.25, 1.6]]],
	"honk": [0.35, [["tone", 0.0, 0.28, 392.0, 392.0, 0.4, 1.2], ["tone", 0.0, 0.28, 494.0, 494.0, 0.3, 1.2]]],
	"car_alarm": [1.1, [["tone", 0.0, 0.18, 880.0, 660.0, 0.32, 1.4], ["tone", 0.24, 0.18, 880.0, 660.0, 0.32, 1.4], ["tone", 0.48, 0.18, 880.0, 660.0, 0.32, 1.4], ["tone", 0.72, 0.18, 880.0, 660.0, 0.3, 1.4]]],
	"jump": [0.25, [["tone", 0.0, 0.18, 320.0, 640.0, 0.3, 1.8]]],
	"dash": [0.35, [["noise", 0.0, 0.26, 900.0, 2400.0, 0.4, 1.6], ["tone", 0.0, 0.2, 500.0, 1100.0, 0.2, 1.8]]],
	"swap": [0.18, [["tone", 0.0, 0.12, 660.0, 990.0, 0.35, 1.8]]],
	"alarm": [0.9, [["tone", 0.0, 0.4, 740.0, 520.0, 0.42, 1.3], ["tone", 0.42, 0.4, 740.0, 520.0, 0.42, 1.3]]],
	"ui_click": [0.12, [["tone", 0.0, 0.09, 880.0, 1180.0, 0.35, 2.0]]],
	"reload": [0.45, [["mech", 0.0, 0.06, 900.0, 520.0, 0.5, 2.5], ["noise", 0.16, 0.12, 1800.0, 700.0, 0.35, 2.2], ["mech", 0.3, 0.07, 1050.0, 1850.0, 0.55, 2.5]]],
	"empty": [0.15, [["mech", 0.0, 0.04, 1400.0, 800.0, 0.5, 2.5], ["tone", 0.0, 0.1, 1200.0, 700.0, 0.35, 2.2]]],
	"crumble": [1.8, [["noise", 0.0, 1.4, 500.0, 90.0, 0.8, 1.3], ["sub", 0.0, 1.2, 88.0, 34.0, 0.8, 1.5], ["crackle", 0.1, 1.5, 0.0, 0.0, 0.5, 1.1]]],
	"scream": [0.6, [["growl", 0.0, 0.5, 980.0, 1420.0, 0.3, 1.4], ["tone", 0.0, 0.45, 1470.0, 1900.0, 0.16, 1.5]]],
	"thock": [0.3, [["sub", 0.0, 0.16, 240.0, 110.0, 0.65, 2.6], ["noise", 0.0, 0.1, 1200.0, 400.0, 0.3, 2.4], ["tone", 0.01, 0.14, 520.0, 300.0, 0.2, 2.4]]],
	"sizzle": [0.35, [["noise", 0.0, 0.28, 5000.0, 1800.0, 0.3, 1.7], ["tone", 0.0, 0.2, 2400.0, 1600.0, 0.15, 1.9], ["crackle", 0.0, 0.25, 0.0, 0.0, 0.18, 1.8]]],
	"footstep": [0.18, [["noise", 0.0, 0.09, 700.0, 220.0, 0.46, 2.6], ["sub", 0.0, 0.1, 130.0, 70.0, 0.30, 2.8], ["crackle", 0.01, 0.10, 0.0, 0.0, 0.18, 2.1], ["tone", 0.03, 0.07, 1180.0, 760.0, 0.06, 2.4]]],
	"footstep_run": [0.16, [["noise", 0.0, 0.08, 1000.0, 300.0, 0.58, 2.4], ["sub", 0.0, 0.09, 150.0, 80.0, 0.40, 2.6], ["crackle", 0.0, 0.10, 0.0, 0.0, 0.24, 2.0], ["tone", 0.02, 0.06, 1320.0, 840.0, 0.07, 2.4]]],
	"footstep_debris": [0.22, [["crackle", 0.0, 0.18, 0.0, 0.0, 0.5, 1.8], ["noise", 0.0, 0.12, 900.0, 260.0, 0.4, 2.2]]],
	"building_creak": [1.6, [["growl", 0.0, 1.3, 96.0, 64.0, 0.4, 1.0], ["tone", 0.15, 0.9, 210.0, 150.0, 0.18, 1.1], ["crackle", 0.3, 1.0, 0.0, 0.0, 0.2, 1.2]]],
	"siren": [2.4, [["tone", 0.0, 1.1, 720.0, 1180.0, 0.34, 0.7], ["tone", 1.15, 1.1, 1180.0, 720.0, 0.34, 0.7]]],
	"alarm_bell": [1.2, [["tone", 0.0, 0.5, 1560.0, 1560.0, 0.3, 1.6], ["tone", 0.55, 0.5, 1560.0, 1560.0, 0.3, 1.6], ["tone", 0.0, 0.5, 2340.0, 2340.0, 0.12, 1.8]]],
	"crowd_gasp": [0.7, [["noise", 0.0, 0.55, 1600.0, 900.0, 0.4, 1.3], ["growl", 0.05, 0.45, 620.0, 880.0, 0.14, 1.4]]],
	"unlock": [0.7, [["tone", 0.0, 0.25, 660.0, 660.0, 0.35, 1.5], ["tone", 0.14, 0.25, 880.0, 880.0, 0.35, 1.5], ["tone", 0.28, 0.35, 1320.0, 1320.0, 0.4, 1.4]]],
	"checkpoint": [0.6, [["tone", 0.0, 0.3, 523.0, 523.0, 0.32, 1.5], ["tone", 0.18, 0.35, 784.0, 784.0, 0.36, 1.4]]],
	"ui_select": [0.12, [["tone", 0.0, 0.09, 760.0, 980.0, 0.28, 2.0]]],
	"ui_back": [0.14, [["tone", 0.0, 0.1, 720.0, 520.0, 0.28, 2.0]]],
	"ui_error": [0.22, [["tone", 0.0, 0.16, 220.0, 180.0, 0.34, 1.8]]],
	"ui_open": [0.16, [["tone", 0.0, 0.12, 520.0, 840.0, 0.28, 1.9]]],
	"ui_close": [0.16, [["tone", 0.0, 0.12, 840.0, 520.0, 0.28, 1.9]]],
	"act_clear": [0.8, [["tone", 0.0, 0.3, 523.0, 523.0, 0.3, 1.5], ["tone", 0.16, 0.34, 659.0, 659.0, 0.32, 1.45], ["tone", 0.32, 0.42, 784.0, 784.0, 0.34, 1.4]]],
	"victory_stinger": [1.0, [["tone", 0.0, 0.34, 523.0, 523.0, 0.32, 1.45], ["tone", 0.18, 0.38, 659.0, 659.0, 0.34, 1.4], ["tone", 0.36, 0.55, 1046.0, 1046.0, 0.36, 1.3]]],
	"defeat_stinger": [1.1, [["tone", 0.0, 0.42, 392.0, 392.0, 0.3, 1.35], ["tone", 0.24, 0.5, 311.0, 311.0, 0.3, 1.3], ["tone", 0.5, 0.55, 261.0, 220.0, 0.32, 1.25]]],
}


static func effect_names() -> Array:
	return PROFILES.keys()


static func profile_layer_count(effect: String) -> int:
	if not PROFILES.has(effect):
		return 0
	return (PROFILES[effect][1] as Array).size()


## Test and tooling helpers: durations and layer recipes without
## rendering a buffer first.
static func profile_duration(effect: String) -> float:
	if not PROFILES.has(effect):
		return 0.0
	return float(PROFILES[effect][0])


static func profile_layer_kinds(effect: String) -> Array:
	var kinds: Array = []
	if PROFILES.has(effect):
		for layer in PROFILES[effect][1]:
			kinds.append(String(layer[0]))
	return kinds


## The four physical stages every weapon profile must declare. Tests
## pin this so a future profile edit cannot quietly regress a weapon
## back to a single tone or noise burst.
static func weapon_stage_layers(weapon_id: String) -> Array:
	var kinds := profile_layer_kinds(weapon_id)
	var stages: Array = []
	if "mech" in kinds:
		stages.append("mechanical")
	if "crack" in kinds:
		stages.append("crack")
	if "sub" in kinds or "tone" in kinds:
		stages.append("body")
	if "tail" in kinds:
		stages.append("canyon_tail")
	return stages


static func sample_slot_path(effect: String, variant: int) -> String:
	return SAMPLE_SLOT_DIR + effect + "_" \
		+ str(posmod(variant, WEAPON_VARIANT_COUNT)) + ".ogg"


## Optional recorded weapon sample. Only weapon ids have slots, misses
## are cached so rapid fire never touches the filesystem twice, and any
## load failure falls through to the synth profile.
static func _load_sample_slot(effect: String, variant: int) -> AudioStream:
	if effect not in WEAPON_IDS:
		return null
	var key := effect + "#" + str(posmod(variant, WEAPON_VARIANT_COUNT))
	if _sample_misses.has(key):
		return null
	for extension in ["ogg", "wav"]:
		var path: String = SAMPLE_SLOT_DIR + effect + "_" \
			+ str(posmod(variant, WEAPON_VARIANT_COUNT)) + "." + extension
		if ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path)
			if loaded is AudioStream:
				return loaded as AudioStream
	_sample_misses[key] = true
	return null


static func get_stream(effect: String) -> AudioStream:
	return get_stream_variant(effect, 0)


## Deterministic variants: same effect, different noise seed and a small
## frequency shift, so repeated hits and footsteps do not sound like one
## sample retriggered. Weapon variants first check the optional sample
## slot described at the top of this file.
static func get_stream_variant(effect: String, variant: int) -> AudioStream:
	var key := effect + "#" + str(posmod(variant, WEAPON_VARIANT_COUNT))
	if _cache.has(key):
		return _cache[key]
	var sample := _load_sample_slot(effect, variant)
	if sample != null:
		_cache[key] = sample
		return sample
	var profile: Array = PROFILES.get(effect,
		[0.2, [["tone", 0.0, 0.15, 440.0, 440.0, 0.4, 1.8]]])
	var stream := _make_layered(float(profile[0]), profile[1],
		987123 + variant * 7919,
		1.0 + float(posmod(variant, WEAPON_VARIANT_COUNT) - 1) * 0.035)
	_cache[key] = stream
	return stream


## Synth-only stream, bypassing sample slots. Preview renders and tests
## use this so they always hear the shipped fallback recipe.
static func get_synth_stream_variant(effect: String,
		variant: int) -> AudioStreamWAV:
	var profile: Array = PROFILES.get(effect,
		[0.2, [["tone", 0.0, 0.15, 440.0, 440.0, 0.4, 1.8]]])
	return _make_layered(float(profile[0]), profile[1],
		987123 + variant * 7919,
		1.0 + float(posmod(variant, WEAPON_VARIANT_COUNT) - 1) * 0.035)


static func frame_count(stream: AudioStreamWAV) -> int:
	return stream.data.size() / BYTES_PER_FRAME


static func stream_is_safe(stream: AudioStreamWAV) -> bool:
	var frames := frame_count(stream)
	if stream.mix_rate != SAMPLE_RATE or not stream.stereo:
		return false
	if stream.data.size() != frames * BYTES_PER_FRAME or frames <= 0:
		return false
	if stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		return true
	return stream.loop_begin >= 0 and stream.loop_end >= stream.loop_begin \
		and stream.loop_end < frames


static func _make_stream(frames: int, data: PackedByteArray,
		looping: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = true
	stream.data = data
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		# Godot 4.8 treats loop_end as an inclusive decode limit in the
		# WAV mixer. frames would read one PCM frame past the buffer in
		# the native audio callback; frames - 1 is the last valid frame.
		stream.loop_end = maxi(frames - 1, 0)
	return stream


static func _encode_stereo_frame(data: PackedByteArray, frame: int,
		value: float) -> void:
	var sample := int(clampf(value, -1.0, 1.0) * 32767.0)
	data.encode_s16(frame * BYTES_PER_FRAME, sample)
	data.encode_s16(frame * BYTES_PER_FRAME + 2, sample)


static func is_cached(effect: String) -> bool:
	return _cache.has(effect + "#0")


## Builds streams ahead of first use. AudioManager calls this in small
## deferred chunks so synthesis never blocks a gameplay frame.
static func prewarm(effects: Array) -> void:
	for effect in effects:
		get_stream(String(effect))


## Mixes the profile layers into one buffer. Noise runs through a one pole
## lowpass whose cutoff follows the layer sweep, crackle is sparse random
## pops for debris and glass, growl is amplitude modulated harmonics.
## Weapon stages: mech is a band passed click with a metallic partial,
## crack is high passed noise with a fast snap envelope, tail is low
## passed noise the World reverb bus stretches into a canyon echo,
## clink is inharmonic
## brass partials. The right channel is a short delayed, slightly darker
## copy of the mix so tails feel wide instead of mono pasted twice.
static func _make_layered(duration: float, layers: Array,
		seed_value: int = 987123, freq_scale: float = 1.0) -> AudioStreamWAV:
	_ensure_sine_table()
	var frames := int(duration * SAMPLE_RATE)
	var mix := PackedFloat32Array()
	mix.resize(frames)
	# Inline LCG noise and wavetable oscillators with recursive
	# envelopes. The naive version used sin, pow and randf_range per
	# sample and took over half a second for one bazooka variant on a
	# throttled CPU, which is a visible hitch on first fire.
	var lcg := seed_value & 0x7fffffff
	for layer in layers:
		var kind := String(layer[0])
		var start := int(float(layer[1]) * SAMPLE_RATE)
		var count := int(float(layer[2]) * SAMPLE_RATE)
		var step := float(layer[3]) * freq_scale * 4096.0 / SAMPLE_RATE
		var step_end := float(layer[4]) * freq_scale * 4096.0 / SAMPLE_RATE
		var step_delta := (step_end - step) / float(maxi(count, 1))
		var volume := float(layer[5])
		var decay := float(layer[6])
		if kind == "crack":
			decay += 1.1
		elif kind == "mech":
			decay += 0.7
		var decay_factor := exp(-decay * 2.4 / float(maxi(count, 1)))
		var attack_frames := maxi(count / 60, 1)
		var fade_frames := maxi(count / 12, 1)
		var index := 0.0
		var am_index := 0.0
		var noise_state := 0.0
		var slow_state := 0.0
		var envelope := 1.0
		for i in count:
			var target := start + i
			if target >= frames:
				break
			index += step
			step += step_delta
			if index >= 4096.0:
				index -= 4096.0
			var base := int(index) & 4095
			var sample := 0.0
			match kind:
				"tone":
					sample = _sine_table[base] \
						+ 0.3 * _sine_table[int(index * 2.0) & 4095]
				"sub":
					sample = _sine_table[base] * 1.15
				"growl":
					am_index += 11.0 * 4096.0 / SAMPLE_RATE
					if am_index >= 4096.0:
						am_index -= 4096.0
					sample = (_sine_table[base]
						+ 0.55 * _sine_table[int(index * 2.0) & 4095]
						+ 0.3 * _sine_table[int(index * 3.01) & 4095]) \
						* (0.55 + 0.45 * _sine_table[int(am_index) & 4095])
				"noise", "tail":
					lcg = (lcg * 1103515245 + 12345) & 0x7fffffff
					var raw := float(lcg >> 8) / 8388608.0 - 1.0
					var freq := step * SAMPLE_RATE / 4096.0
					noise_state = lerpf(noise_state, raw,
						clampf(freq / 9000.0, 0.02, 0.85))
					sample = noise_state * 1.6
					if kind == "tail":
						sample *= 1.06
				"crackle":
					lcg = (lcg * 1103515245 + 12345) & 0x7fffffff
					if (lcg & 0x3ff) < 12:
						noise_state = (0.5 + float(lcg >> 10)
							/ 4194304.0) \
							* (1.0 if (lcg & 0x400) == 0 else -1.0)
					noise_state *= 0.82
					sample = noise_state
				"mech":
					lcg = (lcg * 1103515245 + 12345) & 0x7fffffff
					var raw_mech := float(lcg >> 8) / 8388608.0 - 1.0
					var freq_mech := step * SAMPLE_RATE / 4096.0
					noise_state = lerpf(noise_state, raw_mech,
						clampf(freq_mech / 7000.0, 0.05, 0.8))
					slow_state = lerpf(slow_state, noise_state, 0.08)
					sample = (noise_state - slow_state) * 2.1 \
						+ _sine_table[int(index * 2.76) & 4095] \
							* 0.35 * envelope * envelope
				"crack":
					lcg = (lcg * 1103515245 + 12345) & 0x7fffffff
					var raw_crack := float(lcg >> 8) / 8388608.0 - 1.0
					var freq_crack := step * SAMPLE_RATE / 4096.0
					slow_state = lerpf(slow_state, raw_crack,
						clampf(freq_crack / 16000.0, 0.04, 0.55))
					sample = (raw_crack - slow_state) * 1.5
				"clink":
					sample = _sine_table[base] \
						+ 0.62 * _sine_table[int(index * 2.74) & 4095] \
						+ 0.38 * _sine_table[int(index * 4.31) & 4095] \
						+ 0.18 * _sine_table[int(index * 6.17) & 4095]
			var env := envelope
			if i < attack_frames:
				env *= 0.15 + 0.85 * float(i) / float(attack_frames)
			if i > count - fade_frames:
				env *= float(count - i) / float(fade_frames)
			mix[target] += sample * env * volume
			envelope *= decay_factor
	var data := PackedByteArray()
	data.resize(frames * BYTES_PER_FRAME)
	var delay_frames := 13
	var right_state := 0.0
	for i in frames:
		var left_raw := mix[i] * 0.9
		var left := left_raw / (1.0 + absf(left_raw) * 0.55) * 1.12
		var delayed := mix[i - delay_frames] if i >= delay_frames else 0.0
		right_state = lerpf(right_state, delayed, 0.62)
		var right_raw := right_state * 0.82
		var right := right_raw / (1.0 + absf(right_raw) * 0.55) * 1.12
		data.encode_s16(i * BYTES_PER_FRAME,
			int(clampf(left, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * BYTES_PER_FRAME + 2,
			int(clampf(right, -1.0, 1.0) * 32767.0))
	return _make_stream(frames, data)


static var _music_cache: AudioStreamWAV = null
static var _sine_table: PackedFloat32Array = PackedFloat32Array()

const MUSIC_STATES: Array = ["menu", "calm", "combat", "kneel",
	"enrage", "climax", "victory", "defeat"]

## Music stems (0.8.0): long evolving loops, never a fast arpeggio.
## Menu and calm are a warm drone with sparse piano chords, combat adds
## a low cinematic ostinato and taiko style low drums on the strong
## beats, kneel, enrage and climax add dissonant sub brass swells and
## denser drums. There are no noise hats and no drive distortion; a
## slow breathing gain and rests in every pattern leave silence for
## SFX and ambience to own. AudioManager low passes the Music bus per
## state and ducks it further when the player is idle.
## Fields: duration, chord_time, chords, drone, pad, piano,
## ostinato_time, ostinato, drum, brass, breath_cycles.
const MUSIC_CONFIGS: Dictionary = {
	"menu": {"duration": 20.0, "chord_time": 2.0,
		"chords": [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63],
			[261.63, 329.63, 392.0], [196.0, 246.94, 293.66]],
		"drone": 0.15, "pad": 0.045, "piano": 0.15,
		"ostinato_time": 0.0, "ostinato": 0.0, "drum": 0.0,
		"brass": 0.0, "breath_cycles": 2},
	"calm": {"duration": 24.0, "chord_time": 2.4,
		"chords": [[261.63, 329.63, 392.0], [220.0, 261.63, 329.63],
			[174.61, 220.0, 261.63], [196.0, 246.94, 293.66]],
		"drone": 0.14, "pad": 0.05, "piano": 0.13,
		"ostinato_time": 0.0, "ostinato": 0.0, "drum": 0.0,
		"brass": 0.0, "breath_cycles": 2},
	"combat": {"duration": 20.0, "chord_time": 2.0,
		"chords": [[220.0, 261.63, 329.63], [220.0, 261.63, 329.63],
			[174.61, 220.0, 261.63], [196.0, 246.94, 311.13]],
		"drone": 0.16, "pad": 0.03, "piano": 0.07,
		"ostinato_time": 0.45, "ostinato": 0.13, "drum": 0.42,
		"brass": 0.03, "breath_cycles": 3},
	"kneel": {"duration": 16.0, "chord_time": 2.0,
		"chords": [[220.0, 261.63, 329.63], [233.08, 293.66, 349.23],
			[220.0, 261.63, 329.63], [246.94, 311.13, 392.0]],
		"drone": 0.17, "pad": 0.025, "piano": 0.05,
		"ostinato_time": 0.42, "ostinato": 0.15, "drum": 0.5,
		"brass": 0.07, "breath_cycles": 3},
	"enrage": {"duration": 20.0, "chord_time": 2.0,
		"chords": [[196.0, 233.08, 293.66], [196.0, 233.08, 293.66],
			[185.0, 220.0, 277.18], [207.65, 261.63, 311.13]],
		"drone": 0.18, "pad": 0.02, "piano": 0.04,
		"ostinato_time": 0.42, "ostinato": 0.16, "drum": 0.58,
		"brass": 0.09, "breath_cycles": 4},
	"climax": {"duration": 16.0, "chord_time": 1.6,
		"chords": [[220.0, 261.63, 329.63], [207.65, 261.63, 311.13],
			[196.0, 246.94, 293.66], [233.08, 293.66, 349.23]],
		"drone": 0.19, "pad": 0.025, "piano": 0.05,
		"ostinato_time": 0.4, "ostinato": 0.17, "drum": 0.66,
		"brass": 0.11, "breath_cycles": 4},
	"victory": {"duration": 20.0, "chord_time": 2.0,
		"chords": [[261.63, 329.63, 392.0], [349.23, 440.0, 523.25],
			[392.0, 493.88, 587.33], [523.25, 659.25, 783.99]],
		"drone": 0.13, "pad": 0.05, "piano": 0.14,
		"ostinato_time": 0.0, "ostinato": 0.0, "drum": 0.18,
		"brass": 0.0, "breath_cycles": 2},
	"defeat": {"duration": 24.0, "chord_time": 2.4,
		"chords": [[220.0, 261.63, 329.63], [196.0, 233.08, 293.66],
			[174.61, 207.65, 261.63], [164.81, 196.0, 246.94]],
		"drone": 0.15, "pad": 0.055, "piano": 0.11,
		"ostinato_time": 0.0, "ostinato": 0.0, "drum": 0.0,
		"brass": 0.02, "breath_cycles": 2},
}


static func music_stem_duration(state: String) -> float:
	var key := state if MUSIC_STATES.has(state) else "menu"
	return float(MUSIC_CONFIGS[key]["duration"])


static func music_stem_layers(state: String) -> Array:
	var key := state if MUSIC_STATES.has(state) else "menu"
	var config: Dictionary = MUSIC_CONFIGS[key]
	var layers: Array = ["warm_drone", "pad_chords", "breathing_gain"]
	if float(config["piano"]) > 0.0:
		layers.append("sparse_piano")
	if float(config["ostinato"]) > 0.0:
		layers.append("low_ostinato")
	if float(config["drum"]) > 0.0:
		layers.append("low_drums")
	if float(config["brass"]) > 0.0:
		layers.append("sub_brass")
	return layers


static func get_music_loop() -> AudioStreamWAV:
	if _music_cache != null:
		return _music_cache
	_music_cache = get_music_stem("menu")
	return _music_cache


static func _ensure_sine_table() -> void:
	if _sine_table.size() == 4096:
		return
	_sine_table.resize(4096)
	for i in 4096:
		_sine_table[i] = sin(TAU * float(i) / 4096.0)


## Music rendering is segment based for speed. One chord segment is
## rendered at half rate with every layer summed in a single loop
## (drone, pad, sparse piano, ostinato, low drums, sub brass), then
## the four chord segments are tiled natively into the full stem and
## encoded once per segment. A naive full length render took 11 to
## 25 seconds per stem on a throttled CPU. Rendered stems are also
## cached under user:// so repeat launches skip synthesis entirely.
const MUSIC_RENDER_RATE := 22050
const MUSIC_CACHE_VERSION := 8


static func _music_cache_path(state: String) -> String:
	return "user://music_cache/starboy_music_" + state + "_v" \
		+ str(MUSIC_CACHE_VERSION) + ".wav"


static func _load_cached_music_stem(state: String,
		expected_frames: int) -> AudioStreamWAV:
	var path := _music_cache_path(state)
	if not FileAccess.file_exists(path):
		return null
	var stream := AudioStreamWAV.load_from_file(path)
	if stream == null or stream.mix_rate != SAMPLE_RATE \
			or not stream.stereo \
			or frame_count(stream) != expected_frames:
		return null
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = maxi(expected_frames - 1, 0)
	return stream


static func _save_cached_music_stem(state: String,
		stream: AudioStreamWAV) -> void:
	DirAccess.make_dir_recursive_absolute("user://music_cache")
	# save_to_wav appends .wav to names without that extension, so
	# the temp name must already end in .wav for the rename to work.
	var temp_path := "user://music_cache/starboy_music_" + state \
		+ "_tmp" + str(OS.get_process_id()) + ".wav"
	if stream.save_to_wav(temp_path) == OK:
		DirAccess.rename_absolute(temp_path, _music_cache_path(state))


## Renders one chord segment into stereo half rate mixes. Phases for
## drone and pad carry across segments through the phases array.
static func _render_music_segment(config: Dictionary, chord: Array,
		segment_index: int, phases: Array, lcg_seed: int) -> Dictionary:
	var chord_time := float(config["chord_time"])
	var seg_frames := int(chord_time * MUSIC_RENDER_RATE)
	var mix_left := PackedFloat32Array()
	var mix_right := PackedFloat32Array()
	mix_left.resize(seg_frames)
	mix_right.resize(seg_frames)
	var root := float(chord[0])
	var drone_gain := float(config["drone"])
	var pad_gain := float(config["pad"])
	var drone_steps := [root * 0.5, root * 0.75, float(chord[1]),
		float(chord[2])]
	for osc in 4:
		drone_steps[osc] = float(drone_steps[osc]) * 4096.0 \
			/ MUSIC_RENDER_RATE
	var drone_gains := [drone_gain, drone_gain * 0.55, pad_gain,
		pad_gain]
	# Sparse piano notes: two staggered tones, one under combat.
	var piano_gain := float(config["piano"])
	var note_starts: Array = []
	var note_steps: Array = []
	var note_gains: Array = []
	var note_pans: Array = []
	if piano_gain > 0.0:
		var tone_indexes := [0, 2] \
			if float(config["ostinato"]) <= 0.0 else [1]
		for slot in tone_indexes.size():
			var tone_index := int(tone_indexes[slot])
			note_starts.append(int((0.45 + float(slot) * 0.3)
				* MUSIC_RENDER_RATE))
			note_steps.append(float(chord[tone_index]) * 2.0 * 4096.0
				/ MUSIC_RENDER_RATE)
			note_gains.append(piano_gain * (1.0 - float(slot) * 0.18))
			note_pans.append(float(tone_index - 1) * 0.55)
	var note_phases := [0.0, 0.0]
	var note_envs := [0.0, 0.0]
	var note_decay := exp(-2.1 / MUSIC_RENDER_RATE)
	# Ostinato pulses with rests.
	var ostinato_gain := float(config["ostinato"])
	var ostinato_time := float(config["ostinato_time"])
	var pulse_frames := int(ostinato_time * MUSIC_RENDER_RATE) \
		if ostinato_time > 0.0 else 0
	var pulse_pattern := [0, -1, 0, 0, -1, 0, 7, 0, 0, -1, 3, 0]
	var pulse_step := 0.0
	var pulse_phase := 0.0
	var pulse_env := 0.0
	var pulse_age := 999999
	var pulse_decay := exp(-7.5 / MUSIC_RENDER_RATE)
	# Low drums on strong beats, tension states add a soft extra hit.
	var drum_gain := float(config["drum"])
	var drum_starts := [0, seg_frames / 2]
	var drum_gains := [drum_gain, drum_gain * 0.82]
	if float(config["brass"]) >= 0.09:
		drum_starts.append(seg_frames * 3 / 4)
		drum_gains.append(drum_gain * 0.45)
	var drum_phase := 0.0
	var drum_step := 98.0 * 4096.0 / MUSIC_RENDER_RATE
	var drum_env := 0.0
	var drum_age := 999999
	var drum_decay := exp(-5.2 / MUSIC_RENDER_RATE)
	var drum_noise := 0.0
	var lcg := lcg_seed & 0x7fffffff
	# Sub brass dissonant swell.
	var brass_gain := float(config["brass"])
	var brass_step_a := root * 0.75 * 4096.0 / MUSIC_RENDER_RATE
	var brass_step_b := brass_step_a * 1.0594631
	var brass_phase_a := 0.0
	var brass_phase_b := 0.0
	var swell_step := 2048.0 / float(maxi(seg_frames, 1))
	var swell_index := 0.0
	var fade_frames := int(0.03 * MUSIC_RENDER_RATE)
	for i in seg_frames:
		var swell := _sine_table[int(swell_index) & 4095]
		swell_index += swell_step
		var drone_swell := 0.72 + 0.28 * swell
		var sample := 0.0
		for osc in 4:
			phases[osc] += float(drone_steps[osc])
			if phases[osc] >= 4096.0:
				phases[osc] -= 4096.0
			sample += _sine_table[int(phases[osc]) & 4095] \
				* float(drone_gains[osc])
		sample *= drone_swell
		var left := sample
		var right := sample * 0.95
		for slot in note_starts.size():
			if i == int(note_starts[slot]):
				note_envs[slot] = 0.0
				note_phases[slot] = 0.0
			if i >= int(note_starts[slot]) and note_envs[slot] >= 0.0:
				var age := i - int(note_starts[slot])
				if age < 264:
					note_envs[slot] = float(age) / 264.0
				elif age == 264:
					note_envs[slot] = 1.0
				else:
					note_envs[slot] *= note_decay
				if note_envs[slot] < 0.004 and age > 264:
					note_envs[slot] = -1.0
					continue
				note_phases[slot] += float(note_steps[slot])
				if note_phases[slot] >= 4096.0:
					note_phases[slot] -= 4096.0
				var note_sample := _sine_table[
						int(note_phases[slot]) & 4095] \
					+ 0.42 * _sine_table[
						int(note_phases[slot] * 2.0) & 4095]
				var pan := float(note_pans[slot])
				var gain := float(note_gains[slot]) \
					* float(note_envs[slot])
				left += note_sample * gain \
					* (1.0 - maxf(pan, 0.0) * 0.55)
				right += note_sample * gain \
					* (1.0 + minf(pan, 0.0) * 0.55)
		if pulse_frames > 0:
			if i % pulse_frames == 0:
				var pulse_index := i / pulse_frames \
					+ segment_index * 3
				var semitone := int(pulse_pattern[
					pulse_index % pulse_pattern.size()])
				if semitone >= 0:
					pulse_step = root * pow(2.0,
						float(semitone) / 12.0) * 4096.0 \
						/ MUSIC_RENDER_RATE
					pulse_phase = 0.0
					pulse_env = 0.0
					pulse_age = 0
				else:
					pulse_age = 999999
			if pulse_age < 999999:
				pulse_age += 1
				if pulse_age < 400:
					pulse_env = float(pulse_age) / 400.0
				elif pulse_age == 400:
					pulse_env = 1.0
				else:
					pulse_env *= pulse_decay
				pulse_phase += pulse_step
				if pulse_phase >= 4096.0:
					pulse_phase -= 4096.0
				var pulse_sample := _sine_table[
						int(pulse_phase) & 4095] \
					+ 0.48 * _sine_table[
						int(pulse_phase * 2.0) & 4095] \
					+ 0.26 * _sine_table[
						int(pulse_phase * 3.0) & 4095] \
					+ 0.12 * _sine_table[
						int(pulse_phase * 4.0) & 4095]
				left += pulse_sample * pulse_env * ostinato_gain
				right += pulse_sample * pulse_env * ostinato_gain * 0.94
		if drum_gain > 0.0:
			for hit in drum_starts.size():
				if i == int(drum_starts[hit]):
					drum_phase = 0.0
					drum_step = 98.0 * 4096.0 / MUSIC_RENDER_RATE
					drum_env = float(drum_gains[hit])
					drum_age = 0
			if drum_age < 999999:
				drum_age += 1
				drum_step = maxf(drum_step * 0.99955,
					43.0 * 4096.0 / MUSIC_RENDER_RATE)
				drum_phase += drum_step
				if drum_phase >= 4096.0:
					drum_phase -= 4096.0
				lcg = (lcg * 1103515245 + 12345) & 0x7fffffff
				drum_noise = lerpf(drum_noise,
					float(lcg >> 8) / 8388608.0 - 1.0, 0.05)
				var attack := minf(float(drum_age) / 132.0, 1.0)
				var drum_sample := (_sine_table[
						int(drum_phase) & 4095] * 1.1
					+ drum_noise * 0.55) * drum_env * attack
				left += drum_sample
				right += drum_sample * 0.96
				drum_env *= drum_decay
				if drum_env < 0.004:
					drum_age = 999999
		if brass_gain > 0.0:
			brass_phase_a += brass_step_a
			brass_phase_b += brass_step_b
			if brass_phase_a >= 4096.0:
				brass_phase_a -= 4096.0
			if brass_phase_b >= 4096.0:
				brass_phase_b -= 4096.0
			var brass_sample := (_sine_table[
					int(brass_phase_a) & 4095]
				+ 0.4 * _sine_table[int(brass_phase_a * 2.0) & 4095]
				+ 0.75 * _sine_table[int(brass_phase_b) & 4095]
				+ 0.3 * _sine_table[int(brass_phase_b * 2.0) & 4095]) \
				* swell * swell * brass_gain
			left += brass_sample
			right += brass_sample * 0.92
		# Short boundary dip masks segment tiling joins and doubles
		# as the breathing gap between chords.
		var boundary := 1.0
		if i < fade_frames:
			boundary = 0.25 + 0.75 * float(i) / float(fade_frames)
		elif i > seg_frames - fade_frames:
			boundary = 0.25 + 0.75 * float(seg_frames - i) \
				/ float(fade_frames)
		mix_left[i] = left * boundary
		mix_right[i] = right * boundary
	return {"left": mix_left, "right": mix_right}


## Encodes one segment at full rate with linear upsampling, breathing
## gain for its place in the cycle, and gentle soft limiting.
static func _encode_music_segment(mix_left: PackedFloat32Array,
		mix_right: PackedFloat32Array, breath: float) -> PackedByteArray:
	var seg_frames := mix_left.size()
	var out_frames := seg_frames * 2
	var data := PackedByteArray()
	data.resize(out_frames * BYTES_PER_FRAME)
	for i in out_frames:
		var src := i >> 1
		var left: float
		var right: float
		if i % 2 == 0 or src + 1 >= seg_frames:
			left = mix_left[src]
			right = mix_right[src]
		else:
			left = (mix_left[src] + mix_left[src + 1]) * 0.5
			right = (mix_right[src] + mix_right[src + 1]) * 0.5
		left *= breath
		right *= breath
		left = left / (1.0 + absf(left) * 0.55) * 1.12
		right = right / (1.0 + absf(right) * 0.55) * 1.12
		data.encode_s16(i * BYTES_PER_FRAME,
			int(clampf(left, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * BYTES_PER_FRAME + 2,
			int(clampf(right, -1.0, 1.0) * 32767.0))
	return data


static func get_music_stem(state: String) -> AudioStreamWAV:
	var key := state if MUSIC_STATES.has(state) else "menu"
	if _music_cache_by_state.has(key):
		return _music_cache_by_state[key]
	_ensure_sine_table()
	var config: Dictionary = MUSIC_CONFIGS[key]
	var duration := float(config["duration"])
	var chord_time := float(config["chord_time"])
	var chords: Array = config["chords"]
	var frames := int(duration * SAMPLE_RATE)
	var cached := _load_cached_music_stem(key, frames)
	if cached != null:
		_music_cache_by_state[key] = cached
		return cached
	var chord_count := int(round(duration / chord_time))
	var breath_cycles := float(config["breath_cycles"])
	var phases := [0.0, 0.0, 0.0, 0.0]
	var segment_data: Array = []
	for segment in chords.size():
		var rendered := _render_music_segment(config,
			chords[segment], segment, phases,
			777001 + MUSIC_STATES.find(key) * 131 + segment * 17)
		var breath := 0.84 + 0.16 * sin(TAU * breath_cycles
			* float(segment) / float(chords.size()) - PI * 0.5)
		segment_data.append(_encode_music_segment(
			rendered["left"], rendered["right"], breath))
	var data := PackedByteArray()
	for segment in chord_count:
		data.append_array(segment_data[segment % chords.size()])
	# Chord tiling can land a few frames off the exact duration when
	# chord_time does not divide evenly; trim or pad silence to fit.
	var target_bytes := frames * BYTES_PER_FRAME
	if data.size() > target_bytes:
		data.resize(target_bytes)
	elif data.size() < target_bytes:
		var padded := PackedByteArray()
		padded.resize(target_bytes - data.size())
		data.append_array(padded)
	var stream := _make_stream(frames, data, true)
	_music_cache_by_state[key] = stream
	_save_cached_music_stem(key, stream)
	return stream


const AMBIENCE_KINDS: Array = ["traffic", "wind", "crowd", "siren",
	"alarm", "rain_spray", "monster_breath"]

## Seamless city ambience loops. Traffic is low rumble with passing
## swells, wind is slow filtered noise, crowd is murmur with soft
## chirps, siren and alarm are distant loops the director fades in as
## destruction climbs. All loop points crossfade by construction: the
## modulation periods divide the loop length.
static func get_ambience_loop(kind: String) -> AudioStreamWAV:
	var key := kind if AMBIENCE_KINDS.has(kind) else "wind"
	if _ambience_cache.has(key):
		return _ambience_cache[key]
	var duration := 8.0
	var frames := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(frames * BYTES_PER_FRAME)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13579 + AMBIENCE_KINDS.find(key) * 101
	var noise_state := 0.0
	var slow_state := 0.0
	for i in frames:
		var t := float(i) / SAMPLE_RATE
		var phase := t / duration
		var sample := 0.0
		match key:
			"traffic":
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.045)
				slow_state = lerpf(slow_state, noise_state, 0.01)
				var swell := 0.65 + 0.35 * sin(TAU * 2.0 * phase)
				sample = slow_state * 2.4 * swell \
					+ sin(TAU * 55.0 * t) * 0.05
			"wind":
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.08)
				var gust := 0.55 + 0.45 * sin(TAU * phase - 1.2) \
					* sin(TAU * 3.0 * phase)
				sample = noise_state * 1.1 * maxf(gust, 0.12)
			"crowd":
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.22)
				var murmur := 0.7 + 0.3 * sin(TAU * 5.0 * phase) \
					* sin(TAU * 2.0 * phase + 0.7)
				sample = noise_state * 0.5 * murmur
				sample += sin(TAU * (520.0 + 140.0
					* sin(TAU * 4.0 * phase)) * t) * 0.035 * murmur
			"siren":
				var wail := 760.0 + 340.0 * sin(TAU * 2.0 * phase)
				sample = sin(TAU * wail * t) * 0.16 \
					+ sin(TAU * wail * 2.0 * t) * 0.04
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.05)
				sample += noise_state * 0.25
			"alarm":
				var bell: float = 0.5 + 0.5 * signf(sin(TAU * 2.0 * phase))
				sample = sin(TAU * 1244.0 * t) * 0.10 * bell \
					+ sin(TAU * 1866.0 * t) * 0.04 * bell
			"rain_spray":
				# After rain avenue bed: soft spray wash plus sparse
				# drips whose periods divide the eight second loop.
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.34)
				slow_state = lerpf(slow_state, noise_state, 0.035)
				var spray := 0.55 + 0.45 * sin(TAU * 2.0 * phase + 0.6)
				sample = (noise_state * 0.20 + slow_state * 0.34) * spray
				for drip in [[0.73, 2.0, 1480.0], [1.91, 2.6666667, 1120.0],
						[3.37, 4.0, 1760.0]]:
					var local := fmod(t - float(drip[0]), float(drip[1]))
					if local < 0.16:
						var decay := exp(-local * 24.0)
						sample += sin(TAU * float(drip[2]) * local) \
							* decay * 0.075
			"monster_breath":
				# Very low synth breath under the CC0 monster layers.
				# Two slow cycles per loop, no voice like formant.
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.025)
				var breath := pow(maxf(sin(TAU * 2.0 * phase - 0.7), 0.0), 2.0)
				sample = noise_state * breath * 0.85 \
					+ sin(TAU * 48.0 * t) * breath * 0.035
		# Short crossfade at the loop seam kills clicks.
		var seam := minf(phase, 1.0 - phase) * duration
		var fade := clampf(seam / 0.25, 0.25, 1.0)
		_encode_stereo_frame(data, i, sample * fade)
	var stream := _make_stream(frames, data, true)
	_ambience_cache[key] = stream
	return stream
