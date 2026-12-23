"""Deterministic RNG factory. Pure, no Blender, no global state."""


def rng(seed, offset=0):
    import numpy as _np
    return _np.random.default_rng(int(seed) + int(offset))
