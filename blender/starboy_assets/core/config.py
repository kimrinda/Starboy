"""Core configuration: the single source for version, paths, groups.

Replaces the monolith globals ROOT, MODELS, WEAPONS, DOCS, BLEND_DIR,
SELECTED and SKIP_BLEND, which were computed at import time from
__file__ and sys.argv. Nothing here touches the filesystem or argv;
the CLI builds a BuildConfig and hands it to the pipeline.

Output contract:
- Groups: starboy, monster, npcs, weapons, city. A selective run
  regenerates only the named groups and writes no docs metrics.
- GLBs land in assets/models, weapons in assets/models/weapons,
  blend files in blender, metrics in docs/asset_metrics.json.
- Clean CC0 source members live in blender/source/clean and are
  reprocessed by domains/external_clean.py. Conditional assets are
  reference only and must not enter the source tree.
- Orientation, clip, bone, wheel and material names are contracts;
  they live in the domain builders and in validation.py.
"""
import math
import pathlib
from dataclasses import dataclass

D = math.radians

# One version string for builder, verifier and metrics. Bump this
# one constant per release and regenerate metrics in the same commit.
VERSION = "0.11.0"
FPS = 24
GROUPS = ("starboy", "monster", "npcs", "weapons", "city")
GENERATOR = "blender/build_starboy_assets.py"


@dataclass(frozen=True)
class BuildConfig:
    root: pathlib.Path
    version: str = VERSION
    # Deterministic seed offset. Every procedural texture already had
    # an explicit per call site seed; ctx.rng adds this offset, so the
    # default 0 reproduces the monolith output exactly and a nonzero
    # value is a deliberate, reproducible variation. Geometry roughen
    # and leaf_cluster keep their explicit local seeds by design.
    seed: int = 0
    skip_blend: bool = False
    fps: int = FPS

    @classmethod
    def from_root(cls, root, **kw):
        return cls(root=pathlib.Path(root).expanduser().resolve(), **kw)

    @property
    def models_dir(self):
        return self.root / "assets" / "models"

    @property
    def weapons_dir(self):
        return self.models_dir / "weapons"

    @property
    def docs_dir(self):
        return self.root / "docs"

    @property
    def blend_dir(self):
        return self.root / "blender"

    @property
    def metrics_path(self):
        return self.docs_dir / "asset_metrics.json"

    @property
    def clean_source_dir(self):
        return self.blend_dir / "source" / "clean"

    @property
    def textures_dir(self):
        return self.root / "assets" / "textures"

    def ensure_output_dirs(self):
        # The monolith created these at import time. Now only a real
        # build run creates them, so importing the package is inert.
        for path in (self.models_dir, self.weapons_dir, self.docs_dir,
                     self.blend_dir, self.textures_dir):
            path.mkdir(parents=True, exist_ok=True)
