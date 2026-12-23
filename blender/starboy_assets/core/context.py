"""BuildContext: the explicit replacement for mutable module globals.

The monolith kept METRICS and TEXTURE_INVENTORY as module dicts that
make_image, belly_textures and export_glb mutated from inside domain
builders. Here one context object is created per run by the pipeline
and threaded as the first argument into exactly the 23 functions that
transitively touched globals. The other 92 top level functions keep
their original signatures because they never touched global state.
"""
from dataclasses import dataclass, field

from .config import GENERATOR
from .rng import rng as _rng


@dataclass
class BuildContext:
    config: object
    metrics: dict = field(default_factory=dict)
    texture_inventory: dict = field(default_factory=dict)

    def __post_init__(self):
        if not self.metrics:
            self.metrics = {
                "generator": GENERATOR,
                "version": self.config.version,
                "units": "meters",
                "fps": self.config.fps,
                "assets": {},
                "textures": {},
            }

    def rng(self, seed):
        """Seeded RNG with the run level deterministic offset applied."""
        return _rng(seed, offset=self.config.seed)
