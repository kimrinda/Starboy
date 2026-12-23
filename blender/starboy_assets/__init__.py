"""Starboy asset builder package.

Dependency direction, one way only:
  core (config, context, rng, scene)
    <- materials, geometry
    <- rigging, animation, export
    <- domains (hero, monster, npc, weapons, vehicles, props, city)
    <- pipeline, cli
  validation depends on core.config only.
City depends on vehicles and props; no domain depends on city.
Importing this package is inert: no argv parsing, no directory
creation, no Blender requirement.
"""
