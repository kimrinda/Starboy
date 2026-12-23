"""Thin pipeline: group registry, selective vs full run, metrics.

This is the whole of the old main() minus argv parsing. It knows the
group names and the domain entry points and nothing about geometry,
materials or rigging. Domain imports are lazy so that importing the
pipeline in pure tests does not pull Blender facing modules, and so a
subset run only loads the domains it builds.
"""
import importlib
import json

from .core.config import GROUPS
from .core.context import BuildContext

_DOMAIN_ENTRY = {
    "starboy": ("domains.hero", "build_starboy"),
    "monster": ("domains.monster_cethiel", "build_monster"),
    "npcs": ("domains.npc", "build_npcs"),
    "weapons": ("domains.weapons", "build_weapons"),
    "city": ("domains.city", "build_city"),
}


def resolve_groups(selected):
    """Validate group names. Empty means the full build, as before."""
    selected = list(selected or [])
    for name in selected:
        if name not in _DOMAIN_ENTRY:
            raise SystemExit("unknown asset group: " + name)
    return selected or list(GROUPS)


def run_build(config, selected=()):
    """Build the selected groups. Returns the BuildContext.

    Selective runs print SELECTIVE_METRICS and write no docs metrics,
    exactly like the monolith, so a partial pass cannot clobber the
    committed metrics. A full run stamps totals and usage text and
    writes docs/asset_metrics.json.
    """
    groups = resolve_groups(selected)
    selective = bool(selected)
    config.ensure_output_dirs()
    ctx = BuildContext(config=config)
    for name in groups:
        module_name, func_name = _DOMAIN_ENTRY[name]
        module = importlib.import_module("." + module_name, __package__)
        getattr(module, func_name)(ctx)
        # Clean CC0 installs ride the group that owns the output, so
        # subset weapons and subset city stay complete on their own.
        if name in ("weapons", "city"):
            external = importlib.import_module(
                ".domains.external_clean", __package__)
            if name == "weapons":
                external.install_weapons(ctx)
            else:
                external.install_city_pieces(ctx)
                external.install_textures_and_sky(ctx)
    if selective:
        print("SELECTIVE_METRICS", json.dumps(ctx.metrics["assets"]))
        return ctx
    finalize_metrics(ctx)
    with open(config.metrics_path, "w") as fh:
        json.dump(ctx.metrics, fh, indent=2)
    print("METRICS written", config.metrics_path)
    return ctx


def finalize_metrics(ctx):
    """Totals plus usage, orientation, tree wind and limitations text.

    Lifted verbatim from the monolith main(); only METRICS became
    ctx.metrics. Kept in the pipeline because it describes the whole
    asset set, not any single domain.
    """
    ctx.metrics["total_triangles"] = sum(
        entry["triangles"] for entry in ctx.metrics["assets"].values())
    ctx.metrics["total_bytes"] = sum(
        entry["bytes"] for entry in ctx.metrics["assets"].values())
    ctx.metrics["npc_usage"] = (
        "Load npc_a.glb through npc_e.glb per civilian; each has its own "
        "rig, secondary bones and Idle Walk Run Panic Fall Phone Chat Wave "
        "Point clips. NPC_A and NPC_B inside city_kit.glb stay as static "
        "backdrop figures for compatibility.")
    ctx.metrics["city_usage"] = (
        "Extract city_kit.glb nodes by name, reset the preview grid node "
        "translation to zero, then place the piece; every origin is its "
        "ground center. Buildings cars and props face +Z in Godot: east "
        "side of a Z avenue yaw -PI/2, west side yaw +PI/2. NPC_A and "
        "NPC_B face +Z, child yaw PI. Every fleet vehicle and the "
        "original EvacuationBus carry exactly four wheel child nodes "
        "Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR with origins on the "
        "axle hubs, front +Z and left +X in Godot local space. Spin "
        "wheels around local X, steer around vehicle Y. Authored "
        "buildings are the hero avenue face; Filler pieces are "
        "reprocessed clean CC0 backdrop and skyline only. Loading "
        "the whole kit shows the preview grid.")
    ctx.metrics["orientation"] = {
        "starboy_npc_weapons": "face +Z in Godot, gameplay child yaw PI, "
                               "do not flip the GLB",
        "giant_monster": "faces +Z in Godot, child yaw 0, weak points +Z",
        "city_buildings_cars_props": "face +Z in Godot, east yaw -PI/2, "
                                     "west yaw +PI/2 on a Z avenue",
        "road_segment": "length along Godot Z, 9 m carriageway along X",
        "vehicle_wheels": "Wheel_FL front left, Wheel_FR front right, "
                          "Wheel_RL rear left, Wheel_RR rear right in "
                          "Godot local space: front +Z, left +X, up +Y, "
                          "axle along X, spin around local X",
    }
    ctx.metrics["tree_wind"] = (
        "COLOR_0 red channel is wind sway weight, 0 at trunk and roots, "
        "1 at leaf card tips. Leaf materials are alpha MASK: "
        "LeavesWindAlpha, LeavesLightWindAlpha, BlossomWindAlpha, "
        "PineNeedlesWindAlpha, PalmFrondsWindAlpha.")
    ctx.metrics["limitations"] = [
        "Smooth skinning blends two to four influences at major joints; "
        "parts are still joined primitives, so silhouettes stay stylized "
        "and extreme poses can pinch at elbows and knees.",
        "No facial blendshapes or cloth simulation; scarf, backpack, "
        "hair, ears, bags and hands ride secondary bones with keyed lag "
        "plus runtime spring motion in the actor factory.",
        "Authored textures are procedural and embedded in the GLB "
        "files. Clean CC0 atlases are muted and reduced to 256 px, "
        "PBR maps ship at 512 px and the sky at 1K, so Android VRAM "
        "stays bounded. Godot import compression still applies.",
        "Weapons are separate GLB files with grip origins and muzzles "
        "toward +Z in Godot; gameplay child yaw PI turns them to aim.",
        "City kit pieces arrive in a preview grid; extract, reset node "
        "translation, and reposition the named nodes when building.",
        "Cethiel monster clips are ground corrected per frame; "
        "verify_assets.py samples foot vertices in every clip and "
        "fails below the sole tolerance in native scale. Walk is in "
        "place, so runtime ground speed matching carries foot plant.",
        "Leaf cards are alpha MASK planes with COLOR_0 red wind weights; "
        "the Godot foliage wind shader reads them at runtime.",
    ]
