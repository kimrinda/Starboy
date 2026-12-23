"""Pure unit tests: no Blender, no bpy, no project tree writes.

Run: python3 -m unittest discover -s tests -v
"""
import ast
import json
import pathlib
import struct
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

from starboy_assets.animation import (  # noqa: E402
    _cycle_table, gait_keys, strafe_keys, with_secondary)
from starboy_assets.cli import main as cli_main  # noqa: E402
from starboy_assets.core.config import GROUPS, BuildConfig  # noqa: E402
from starboy_assets.core.context import BuildContext  # noqa: E402
from starboy_assets.core.rng import rng  # noqa: E402
from starboy_assets.export import (  # noqa: E402
    _clean_node_name, _rename_glb_vehicle_nodes)
from starboy_assets.pipeline import resolve_groups  # noqa: E402
from starboy_assets.validation import (  # noqa: E402
    check_gltf_only, orientation_failures, read_accessor)


def write_glb(path, gltf, binary=b""):
    payload = json.dumps(gltf).encode()
    payload += b" " * ((4 - len(payload) % 4) % 4)
    chunks = struct.pack("<I", len(payload)) + b"JSON" + payload
    if binary:
        pad = b"\x00" * ((4 - len(binary) % 4) % 4)
        chunks += struct.pack("<I", len(binary) + len(pad)) + b"BIN\x00" \
            + binary + pad
    path.write_bytes(b"glTF" + struct.pack("<II", 2, 12 + len(chunks))
                     + chunks)


class ConfigTests(unittest.TestCase):
    def test_paths_match_monolith_layout(self):
        cfg = BuildConfig.from_root("/tmp/example")
        self.assertEqual(str(cfg.models_dir),
                         "/tmp/example/assets/models")
        self.assertEqual(str(cfg.weapons_dir),
                         "/tmp/example/assets/models/weapons")
        self.assertEqual(str(cfg.metrics_path),
                         "/tmp/example/docs/asset_metrics.json")
        self.assertEqual(str(cfg.blend_dir), "/tmp/example/blender")

    def test_groups_contract(self):
        self.assertEqual(GROUPS, ("starboy", "monster", "npcs",
                                  "weapons", "city"))
        self.assertEqual(resolve_groups([]), list(GROUPS))
        self.assertEqual(resolve_groups(["weapons"]), ["weapons"])
        with self.assertRaises(SystemExit):
            resolve_groups(["bogus"])

    def test_context_metrics_shape(self):
        ctx = BuildContext(config=BuildConfig.from_root("/tmp/x"))
        self.assertEqual(ctx.metrics["generator"],
                         "blender/build_starboy_assets.py")
        self.assertEqual(ctx.metrics["units"], "meters")
        self.assertEqual(ctx.metrics["fps"], 24)
        self.assertEqual(ctx.metrics["assets"], {})
        self.assertEqual(ctx.texture_inventory, {})

    def test_seed_determinism_and_offset(self):
        a = rng(307).random(4)
        b = rng(307).random(4)
        self.assertTrue((a == b).all())
        ctx0 = BuildContext(config=BuildConfig.from_root("/tmp/x"))
        self.assertTrue((ctx0.rng(307).random(4) == a).all(),
                        "default seed 0 must reproduce monolith output")
        ctx1 = BuildContext(config=BuildConfig.from_root("/tmp/x",
                                                         seed=1))
        self.assertFalse((ctx1.rng(307).random(4) == a).all())
        self.assertTrue((ctx1.rng(307).random(4)
                         == rng(308).random(4)).all())


class AnimationMathTests(unittest.TestCase):
    def test_cycle_table_wraps(self):
        table = [(0.0, 0.0), (0.5, 10.0)]
        self.assertAlmostEqual(_cycle_table(0.0, table), 0.0)
        self.assertAlmostEqual(_cycle_table(0.5, table), 10.0)
        self.assertAlmostEqual(_cycle_table(1.0, table), 0.0)
        self.assertAlmostEqual(_cycle_table(0.25, table), 5.0)

    def test_gait_loop_closes(self):
        keys = gait_keys(24)
        self.assertEqual(keys[0][0], 1)
        self.assertEqual(keys[-1][0], 25)
        for bone in keys[0][1]:
            for got, want in zip(keys[-1][1][bone], keys[0][1][bone]):
                self.assertAlmostEqual(got, want, places=6)

    def test_strafe_direction_mirrors(self):
        left = strafe_keys(1)
        right = strafe_keys(-1)
        self.assertAlmostEqual(left[4][1]["Hips"][1],
                               -right[4][1]["Hips"][1])

    def test_with_secondary_lags_and_respects_existing(self):
        clips = {"Walk": [(1, {"Chest": (10, 0, 0)}, (0, 0, 0)),
                          (5, {"Chest": (20, 0, 0), "Scarf": (1, 2, 3)},
                           (0, 0, 0))]}
        out = with_secondary(clips, {"Scarf": ("Chest", 0.5, 0.5, 0.0,
                                              0.1, 0.0, 0.0)},
                             {"Scarf", "Chest"})
        self.assertIn("Scarf", out["Walk"][0][1])
        self.assertEqual(out["Walk"][1][1]["Scarf"], (1, 2, 3),
                         "already keyed bones are left alone")


class ExportPureTests(unittest.TestCase):
    def test_clean_node_name(self):
        self.assertEqual(_clean_node_name("Wheel_FL.001"), "Wheel_FL")
        self.assertEqual(_clean_node_name("Fender_RR.012"), "Fender_RR")
        self.assertEqual(_clean_node_name("Car"), "Car")
        self.assertEqual(_clean_node_name("Wheel_FL"), "Wheel_FL")

    def test_rename_glb_vehicle_nodes_roundtrip(self):
        with tempfile.TemporaryDirectory() as td:
            path = pathlib.Path(td) / "city_kit.glb"
            write_glb(path, {"nodes": [{"name": "Wheel_FL.001"},
                                       {"name": "Car"}],
                             "meshes": [{"name": "Fender_RR.002"}]})
            _rename_glb_vehicle_nodes(str(path))
            from starboy_assets.validation import gltf_json
            gltf = gltf_json(str(path))
            self.assertEqual([n["name"] for n in gltf["nodes"]],
                             ["Wheel_FL", "Car"])
            self.assertEqual(gltf["meshes"][0]["name"], "Fender_RR")


class ValidationPureTests(unittest.TestCase):
    def test_read_accessor(self):
        binary = struct.pack("<6f", 1, 2, 3, 4, 5, 6)
        gltf = {"accessors": [{"bufferView": 0, "componentType": 5126,
                               "type": "VEC3", "count": 2}],
                "bufferViews": [{"byteOffset": 0, "byteLength": 24}]}
        self.assertEqual(read_accessor(gltf, binary, 0),
                         [(1.0, 2.0, 3.0), (4.0, 5.0, 6.0)])

    def test_orientation_failures_flags_flipped_hero(self):
        result = {"file": "assets/models/starboy.glb",
                  "material_godot_z": {"Glasses": [-1.0, -0.5],
                                       "BackpackRed": [0.5, 1.0]},
                  "clips": {}, "bones": [], "weights": None,
                  "images": [], "alpha_modes": {}, "objects": []}
        failures = orientation_failures(result)
        self.assertTrue(any("glasses" in f for f in failures))
        self.assertTrue(any("missing clip" in f for f in failures))

    def test_check_gltf_only_synthetic_weapon(self):
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            path = root / "assets" / "models" / "weapons" / "bow.glb"
            path.parent.mkdir(parents=True)
            write_glb(path, {"nodes": [{"name": "Bow"}],
                             "materials": [{"name": "Wood"}],
                             "meshes": [], "animations": []},
                      binary=b"\x00" * 4)
            result = check_gltf_only(str(path), str(root))
            self.assertEqual(result["objects"], ["Bow"])
            self.assertEqual(result["clips"], {})


class CleanAssetContractTests(unittest.TestCase):
    def test_clean_tables_cover_fleet_and_weapons(self):
        from starboy_assets.domains.external_clean import (
            BLASTERS, FILLER, ROAD_PROPS, VEHICLES as CLEAN_TABLE)
        from starboy_assets.validation import VEHICLES
        roots = [row[1] for row in CLEAN_TABLE]
        self.assertEqual(len(roots), 11)
        for root in roots:
            self.assertIn(root, VEHICLES)
        self.assertIn("EvacuationBus", VEHICLES)
        self.assertEqual([row[1] for row in BLASTERS],
                         ["laser", "railgun", "cryo_cannon"])
        self.assertTrue(any(row[1].startswith("Filler_Skyscraper")
                            for row in FILLER))
        self.assertTrue(any(row[1] == "CurvedStreetLamp"
                            for row in ROAD_PROPS))

    def test_monster_contract_names(self):
        from starboy_assets.validation import MONSTER_BONES, MONSTER_CLIPS
        self.assertEqual(MONSTER_CLIPS,
                         ("Idle", "Walk", "Attack", "Death", "Roar",
                          "Hurt", "Stagger", "Kneel", "TailSweep"))
        self.assertIn("neck1", MONSTER_BONES)
        self.assertIn("tail3", MONSTER_BONES)
        self.assertNotIn("Hand.L", MONSTER_BONES)


class DependencyDirectionTests(unittest.TestCase):
    def test_import_graph_is_one_way(self):
        pkg = pathlib.Path(__file__).resolve().parent.parent \
            / "starboy_assets"
        layer = {"core": 0, "config": 0, "context": 0, "rng": 0, "scene": 0, "materials": 1, "geometry": 1,
                 "rigging": 2, "animation": 2, "export": 2,
                 "validation": 2, "domains": 3, "pipeline": 4,
                 "cli": 5, "__main__": 6, "__init__": 4}
        for path in pkg.rglob("*.py"):
            rel = path.relative_to(pkg)
            own = rel.parts[0][:-3] if len(rel.parts) == 1 \
                else rel.parts[0]
            tree = ast.parse(path.read_text())
            for node in ast.walk(tree):
                if isinstance(node, ast.ImportFrom) and node.level:
                    target = (node.module or "").split(".")[0]
                    if not target:
                        continue
                    if own == "domains" and target not in layer:
                        # Sibling domain imports are a short allowlist:
                        # city composes vehicles and props, the Cethiel
                        # domain reuses pure GLB helpers from the clean
                        # external domain for metrics.
                        allowed = {
                            "city.py": ("vehicles", "props"),
                            "monster_cethiel.py": ("external_clean",),
                        }
                        self.assertIn(target,
                                      allowed.get(path.name, ()),
                                      (path, target))
                        continue
                    self.assertIn(target, layer, (path, target))
                    if own == "domains" and target == "domains":
                        self.assertEqual(path.name, "city.py")
                        self.assertIn(node.module,
                                      ("domains.vehicles",
                                       "domains.props"))
                    elif own == "core" and layer[target] == 0:
                        pass  # intra core imports stay in layer 0
                    else:
                        self.assertLess(layer[target], layer[own],
                                        "%s imports %s" % (rel, target))

    def test_no_module_level_argv_or_mkdir(self):
        pkg = pathlib.Path(__file__).resolve().parent.parent \
            / "starboy_assets"
        for path in pkg.rglob("*.py"):
            tree = ast.parse(path.read_text())
            for node in tree.body:
                if isinstance(node, (ast.FunctionDef, ast.ClassDef,
                                     ast.Import, ast.ImportFrom)):
                    continue
                if isinstance(node, ast.Expr) and isinstance(
                        node.value, ast.Constant):
                    continue  # docstring
                src = ast.dump(node)
                self.assertNotIn("argv", src, path)
                self.assertNotIn("makedirs", src, path)
                self.assertNotIn("mkdir", src, path)


class CliTests(unittest.TestCase):
    def test_verify_gltf_only_empty_root_no_metrics(self):
        with tempfile.TemporaryDirectory() as td:
            rc = cli_main(["verify", "--root", td, "--gltf-only",
                           "--no-metrics-check"])
            self.assertEqual(rc, 0)

    def test_subset_without_blender_fails_clearly(self):
        # In this environment bpy is absent outside Blender; if the
        # tests ever run inside Blender this assertion is skipped by
        # the ImportError guard in cli itself.
        try:
            import bpy  # noqa: F401
            self.skipTest("running inside Blender")
        except ImportError:
            pass
        with self.assertRaises(SystemExit):
            cli_main(["subset", "weapons", "--root", "/tmp/x"])


if __name__ == "__main__":
    unittest.main()
