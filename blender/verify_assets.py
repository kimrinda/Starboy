"""Thin Blender entry shim for validation. See starboy_assets.validation.

  blender -b --factory-startup -noaudio --python verify_assets.py
  blender -b --factory-startup -noaudio --python verify_assets.py -- --gltf-only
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
    sys.exit(main(["verify"] + _argv))
