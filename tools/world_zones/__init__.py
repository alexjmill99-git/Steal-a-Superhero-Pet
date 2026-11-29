"""Per-zone generator modules for World 1 zones 5–10.

Each late zone owns one module in this package, so separate builders can work on
different zones without editing the shared generators. The shared defaults in
world_fields.py and world_courts.py apply wherever a module leaves a name out.
A module may define any of these:

Data, applied before the first field or court is built
  FIELD_COLORS   (base, shadow, face, cap, accent) hex tuple, replaces world_fields.COLORS
  FIELD_GLOW     emissive hex, replaces world_fields.GLOW
  BATTLEMENT     painted Blender battlement asset (zones 1–4 convention: 32 x 32 footprint,
                 Blender X along the cliff, -Y toward the path). Switches the field edge and
                 the court-approach returns to the painted escarpment path.
  COURT_KIT      world_courts.CourtKit, replaces the court palette
  GATE           blender_block_gates.Gate, replaces the parts-built onward arch layout

Builders, each replacing the shared function of the same name
  floor(field, zone)                            must leave a part named "Floor" in `field`
  perimeter(field, zone, rng)                   field edge, collision hulls included
  field_kit(field, zone, rng)                   biome dressing for the field
  islands(field, zone, rng)                     far-side prop clusters across from pockets
  entrance(field, zone)                         field-to-court approach and 22-stud doorway
  pave_court(court, zone, kit, start)
  court_rim(court, zone, kit, start)
  cliff_silhouettes(court, zone, kit, start)
  forward_gate(court, zone, kit, z, next_width) must return the gate model
  court_extra(court, zone, kit, start)          runs after the standard court pieces

Keep every module importable at all times: the full world is regenerated from all
ten zones, so a broken module stops other builders' regeneration too.
"""

import importlib

MODULES = {
    "CinderWorks": "cinder",
    "ReclaimYard": "reclaim",
    "ConductorTerrace": "conductor",
    "BulwarkSpan": "bulwark",
    "MeridianReach": "meridian",
    "SealSpire": "seal",
}


def module(zone_name):
    name = MODULES.get(zone_name)
    return importlib.import_module(f"world_zones.{name}") if name else None


def hook(zone_name, attr, default=None):
    found = module(zone_name)
    return getattr(found, attr, default) if found else default


def overrides(attr):
    """Map zone name -> value for every zone module that defines `attr`."""
    result = {}
    for zone_name in MODULES:
        value = hook(zone_name, attr)
        if value is not None:
            result[zone_name] = value
    return result
