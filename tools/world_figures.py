"""Spawn markers for the World 1 encounter pockets.

The live encounter service spawns dressed rigs at these markers
(reference-analysis/build/phases/12-enemy-runtime-contract.md). The place
itself carries no static enemy figures or nameplates. The guardian spawns at
each court's GuardianMark.
"""

from build_review_world import attributes, model, part, prop

# Mirrors the per-pocket counts and template lists in src/shared/Enemies/Roster.luau.
# Slot k uses templates[(k - 1) % #templates + 1], as the roster does.
YARD_MIX = ("Pusher", "Charger", "Sweeper", "Pusher")
POCKETS = {
    "CalibrationYard": (
        (3, YARD_MIX),
        (3, ("Charger", "Sweeper", "Pusher")),
        (4, ("Pusher", "Charger", "Pusher", "Sweeper")),
    ),
    "RelayGrove": ((4, ("RelayScout",)),) * 3,
    "SunwellBasin": ((4, ("DuneSalvager",)),) * 3,
    "RimeArray": ((4, ("RimeAcolyte",)), (4, ("RimeAcolyte",)), (5, ("RimeAcolyte",))),
    "CinderWorks": ((4, ("VentStoker",)),) * 3,
    "ReclaimYard": ((4, ("FilterScavenger",)),) * 3,
    "ConductorTerrace": ((4, ("SurgeLineman",)),) * 3,
    "BulwarkSpan": ((4, ("BraceWarden",)),) * 3,
    "MeridianReach": ((4, ("SightSurveyor",)),) * 3,
    "SealSpire": ((4, ("SealBearer",)),) * 3,
}

# Floor offsets from the pocket center and yaw of each slot. These are the
# positions and facings of the retired static figures, so the first four
# fields keep their recognizable slots; the later fields reuse the pattern.
# Yaw 0 faces -Z, toward the field entrance; the rig's local -Z is its front.
OFFSETS = ((-4.4, -3.5), (4.6, -1.3), (-0.7, 4.8), (5.8, 5.7), (-6.3, 3.2))
YAWS = (12, -28, 37, -48, 22)


def spawn_markers(field, zone):
    pockets = next(child for child in field.findall("Item") if child.findtext("Properties/string") == "Pockets")
    for pocket, (cx, dz), (count, templates) in zip(
        pockets.findall("Item"), zone.pockets, POCKETS[zone.name], strict=True
    ):
        markers = model(pocket, "SpawnMarkers")
        for k in range(count):
            ox, oz = OFFSETS[k]
            # The CFrame position is the floor point (floor tops sit at Y 0).
            slot = part(
                markers,
                f"Slot{k + 1}",
                (cx + ox, 0, zone.start + dz + oz),
                (1, 0.2, 1),
                "FFFFFF",
                yaw=YAWS[k],
                collide=False,
            )
            props = slot.find("Properties")
            prop(props, "float", "Transparency", 1)
            prop(props, "bool", "CastShadow", "false")
            attributes(slot, {"EnemyTemplate": templates[k % len(templates)], "SlotIndex": k + 1})
