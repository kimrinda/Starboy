"""Command line: build, subset, verify.

Examples:
  blender -b --factory-startup -noaudio \
      --python blender/build_starboy_assets.py -- build
  blender -b --factory-startup -noaudio \
      --python blender/build_starboy_assets.py -- subset weapons
  blender -b --factory-startup -noaudio \
      --python blender/build_starboy_assets.py -- starboy monster
  python3 -m starboy_assets verify --root . --gltf-only

The bare group list form is the legacy monolith interface and keeps
working through the shim. build with no groups is the full build and
writes docs/asset_metrics.json; subset never writes metrics.
"""
import argparse
import pathlib
import sys

from .core.config import GROUPS, VERSION, BuildConfig


def _default_root():
    # Package lives in blender/starboy_assets after integration, so the
    # project root is two levels above the package directory. In this
    # proof tree the same relative layout is kept.
    return pathlib.Path(__file__).resolve().parent.parent.parent


def _parser():
    p = argparse.ArgumentParser(prog="starboy_assets")
    sub = p.add_subparsers(dest="command")
    for name in ("build", "subset"):
        sp = sub.add_parser(name)
        sp.add_argument("groups", nargs="*", choices=list(GROUPS))
        sp.add_argument("--root", default=None)
        sp.add_argument("--seed", type=int, default=0,
                        help="deterministic seed offset, default 0 "
                             "reproduces current output")
        sp.add_argument("--version", default=VERSION)
        sp.add_argument("--skip-blend", action="store_true")
    vp = sub.add_parser("verify")
    vp.add_argument("paths", nargs="*")
    vp.add_argument("--root", default=None)
    vp.add_argument("--gltf-only", action="store_true",
                    help="pure Python checks, no Blender pose sampling")
    vp.add_argument("--expected-version", default=None)
    vp.add_argument("--no-metrics-check", action="store_true")
    return p


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    # Legacy form: bare group names, as the monolith accepted after --.
    if argv and all(a in GROUPS for a in argv):
        argv = ["subset"] + argv
    if not argv:
        argv = ["build"]
    args = _parser().parse_args(argv)
    root = pathlib.Path(args.root).expanduser() if args.root \
        else _default_root()
    if args.command in ("build", "subset"):
        if args.command == "subset" and not args.groups:
            raise SystemExit("subset needs at least one group: "
                             + " ".join(GROUPS))
        try:
            import bpy  # noqa: F401
        except ImportError:
            raise SystemExit(
                "build needs Blender: run through blender --python "
                "blender/build_starboy_assets.py -- " + args.command)
        from .pipeline import run_build
        config = BuildConfig.from_root(
            root, version=args.version, seed=args.seed,
            skip_blend=args.skip_blend)
        run_build(config, selected=args.groups)
        return 0
    if args.command == "verify":
        from .validation import verify
        failures = verify(
            root, paths=args.paths,
            expected_version=args.expected_version,
            gltf_only=args.gltf_only,
            check_metrics=not args.no_metrics_check)
        if failures:
            print("VERIFY_FAILED", "; ".join(failures))
            return 1
        print("VERIFY_OK clips move, orientation and textures checked"
              if not args.gltf_only else
              "VERIFY_OK gltf-only subset, pose sampling not run")
        return 0
    raise SystemExit("unknown command")
