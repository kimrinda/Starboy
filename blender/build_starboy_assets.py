"""Thin Blender entry shim. All logic lives in starboy_assets.

Legacy interface preserved:
  blender -b --factory-startup -noaudio --python build_starboy_assets.py
  blender -b --factory-startup -noaudio --python build_starboy_assets.py -- starboy monster npcs
New interface:
  ... -- build | subset weapons | verify --gltf-only
Orientation contract: see starboy_assets/core/config.py and
starboy_assets/validation.py. Do not flip models here.
"""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
for _candidate in (_HERE, os.path.dirname(_HERE)):
    if os.path.isdir(os.path.join(_candidate, "starboy_assets")):
        sys.path.insert(0, _candidate)
        break

from starboy_assets.cli import main

if __name__ == "__main__":
    _argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    sys.exit(main(_argv))
