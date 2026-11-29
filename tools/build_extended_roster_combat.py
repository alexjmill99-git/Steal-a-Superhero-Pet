"""Build the S14–S58, L01–L18 and F01 runtime combat rows from their atlas.

Names, unlocks and footprint dimensions come from designs.json. The scores below
describe where and when each move applies damage. Numeric timing and damage are
proposed tuning. They do not assert unrecorded reference behavior.

Move ids are permanent. A move whose atlas row carries an explicit "id" keeps it
when its display name changes (the 28 November recast); other ids still derive
from the name.
"""

from __future__ import annotations

import argparse
import json
import re
from dataclasses import dataclass
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
ATLAS = ROOT / "reference-analysis/build/pet-atlas/designs.json"
OUTPUT = ROOT / "src/shared/Pets/ExtendedRosterCombatMoves.luau"
SPECIES = [f"S{i:02}" for i in range(14, 59)] + [f"L{i:02}" for i in range(1, 19)] + ["F01"]
SLOTS = ("M1", "E", "F", "R", "Q")
# Provisional wind-up seconds, cooldown seconds, and total cast damage factors.
SLOT_BASE = dict(zip(SLOTS, ((.11, .59, 1.02), (.33, 18, 3.65), (.23, 7.8, 1.90),
                            (.32, 11.8, 2.30), (.45, 30, 4.65)), strict=True))
# Proposal: documented Equip Best family tie order, production/05-collection-and-pen.
FAMILY_PRIORITY = {"Frostbite": 1, "Sparky": 2, "Brawler": 3, "Kicker": 4,
                   "Toxic": 5, "Slugger": 6, "Puncher": 7}


@dataclass(frozen=True)
class AreaRhythm:
    # Minimum transit/planting time after release, timings after first contact,
    # and the proposed wind-up adjustment from the input's base.
    plant: float
    offsets: tuple[float, ...] = (0,)
    wind: float = 0
    centered: bool = False


AREA = {
    "snap": AreaRhythm(.14, wind=-.03),
    "cut": AreaRhythm(.18, wind=-.01),
    "throw": AreaRhythm(.23, wind=-.02),
    "chip": AreaRhythm(.24, wind=.01),
    "rake": AreaRhythm(.21),
    "kick": AreaRhythm(.20, wind=.02),
    "jab": AreaRhythm(.17, wind=.02),
    "sweep": AreaRhythm(.25),
    "shore": AreaRhythm(.27, wind=.02),
    "roll": AreaRhythm(.33, wind=.03),
    "hinge": AreaRhythm(.34, wind=.05),
    "click": AreaRhythm(.20, wind=-.02),
    "ring": AreaRhythm(.38, wind=.01),
    "rotate": AreaRhythm(.43, wind=.02),
    "bloom": AreaRhythm(.37, wind=-.01),
    "seed": AreaRhythm(.29, wind=-.02),
    "gather": AreaRhythm(.45, wind=.03),
    "merge": AreaRhythm(.52, wind=.01),
    "press": AreaRhythm(.35, wind=.06),
    "rise": AreaRhythm(.40, wind=.04),
    "collapse": AreaRhythm(.53, wind=.05),
    "drop": AreaRhythm(.49, wind=.04),
    "eye": AreaRhythm(.64, wind=.03),
    "buried": AreaRhythm(.54, wind=.01),
    "focus": AreaRhythm(.57, wind=.01),
    "interrupt": AreaRhythm(.47, wind=-.03),
    "still": AreaRhythm(.65, wind=.03),
    "under": AreaRhythm(.44, wind=.02),
    "reveal": AreaRhythm(.62, wind=.02),
    "brace": AreaRhythm(.31, wind=.07),
    "lift": AreaRhythm(.28, wind=.04),
    "afterimage": AreaRhythm(.58, wind=-.04),
    "rebound": AreaRhythm(.46, wind=.06),
    "stomp": AreaRhythm(.30, wind=.05, centered=True),
    "stop": AreaRhythm(.41, wind=.01, centered=True),
    "localFlash": AreaRhythm(.22, wind=-.03, centered=True),
    "centerBrake": AreaRhythm(.51, wind=.04, centered=True),
    "perimeter": AreaRhythm(.78, wind=.03),
    "revolve": AreaRhythm(.67, wind=.02),
    "closure": AreaRhythm(.63, wind=.04),
    "contactDouble": AreaRhythm(.16, (0, .19), -.01),
    "riseDouble": AreaRhythm(.38, (0, .36), .03),
    "fastDouble": AreaRhythm(.24, (0, .27), -.03),
    "crossDouble": AreaRhythm(.31, (0, .37), .02),
    "reflectDouble": AreaRhythm(.36, (0, .49), .02),
    "flipDouble": AreaRhythm(.41, (0, .33), .04),
    "slowDouble": AreaRhythm(.46, (0, .55), .03),
    "lateDouble": AreaRhythm(.46, (0, .41), .02),
    "doubleFall": AreaRhythm(.53, (0, .40), .04),
    "splitDouble": AreaRhythm(.50, (0, .29), -.01),
    "behindDouble": AreaRhythm(.19, (0, .24), -.02),
    "speedDouble": AreaRhythm(.50, (0, .31), .03),
    "turnDouble": AreaRhythm(.31, (0, .31), .01),
    "reversePhase": AreaRhythm(.33, (0, .25), .01),
    "edgeDouble": AreaRhythm(.40, (0, .32), .02),
    "closeDouble": AreaRhythm(.54, (0, .46), .04),
    "tripleRapid": AreaRhythm(.28, (0, .22, .47), -.02),
    "tripleEven": AreaRhythm(.31, (0, .30, .60), .02),
    "tripleSlow": AreaRhythm(.48, (0, .45, .95), .05),
    "tripleVertical": AreaRhythm(.46, (0, .39, .82), .04),
    "tripleCross": AreaRhythm(.35, (0, .31, .69), .03),
    "tripleAdvance": AreaRhythm(.41, (0, .47, .80), .03),
    "tripleClose": AreaRhythm(.59, (0, .35, .62), .04),
    "tripleDown": AreaRhythm(.45, (0, .28, .64), .05),
    "tripleRecall": AreaRhythm(.50, (0, .48, .79), .01),
    "staggerFour": AreaRhythm(.39, (0, .24, .48, .78), .03),
    "sevenRidges": AreaRhythm(.37, (0, .16, .32, .50, .70, .89, 1.09), .04),
    "seventhAccent": AreaRhythm(1.08, wind=.06),
}


@dataclass(frozen=True)
class Sweep:
    motion: str
    duration: float
    after: float = 0
    beat: int | None = None
    span: tuple[float, float] | None = None
    instant: bool = False


@dataclass(frozen=True)
class LaneRhythm:
    sweeps: tuple[Sweep, ...]
    wind: float = 0


def runs(*sweeps: Sweep, wind: float = 0) -> LaneRhythm:
    return LaneRhythm(sweeps, wind)


LANE = {
    "rail": runs(Sweep("forward", .48), wind=.01),
    "quickRail": runs(Sweep("forward", .39), wind=-.02),
    "drag": runs(Sweep("forward", .65), wind=.01),
    "ridge": runs(Sweep("forward", .69, .05), wind=.02),
    "crawl": runs(Sweep("forward", .86, .13), wind=.02),
    "pressRail": runs(Sweep("forward", .57, .11), wind=.06),
    "tidal": runs(Sweep("forward", .68, .18), wind=.05),
    "skate": runs(Sweep("forward", .48, .07), wind=.03),
    "breach": runs(Sweep("forward", .66, .19), wind=.04),
    "bounceRail": runs(Sweep("forward", .63, .28), wind=.02),
    "stall": runs(Sweep("forward", .55, .40), wind=.04),
    "invert": runs(Sweep("reverse", .52, .37), wind=.02),
    "backtrace": runs(Sweep("reverse", .68, .19), wind=.03),
    "echoReturn": runs(Sweep("reverse", .56, .32), wind=-.01),
    "deepReturn": runs(Sweep("reverse", .57, .39), wind=.01),
    "snapReturn": runs(Sweep("reverse", .41, .31), wind=-.01),
    "curveReturn": runs(Sweep("forward", .57), Sweep("reverse", .49, .68), wind=.01),
    "swapReturn": runs(Sweep("reverse", .45, .13), wind=.01),
    "facingPair": runs(Sweep("forward", .62), Sweep("reverse", .58), wind=.02),
    "trailPair": runs(Sweep("forward", .52), Sweep("forward", .44, .22), wind=.01),
    "relayPair": runs(Sweep("forward", .54), Sweep("forward", .50, .26), wind=.04),
    "sheetPair": runs(Sweep("forward", .65), Sweep("forward", .62, .28), wind=.03),
    "vaultPair": runs(Sweep("forward", .60), Sweep("forward", .54, .34), wind=.02),
    "crossPair": runs(Sweep("forward", .54), Sweep("lateral", .49, .32), wind=.03),
    "transferPair": runs(Sweep("forward", .43), Sweep("backLateral", .50, .38), wind=.01),
    "alternatingThree": runs(Sweep("lateral", .54), Sweep("backLateral", .51, .29),
                             Sweep("lateral", .46, .73), wind=.03),
    "twinInward": runs(Sweep("leftToCenter", .52, .15, 1), Sweep("rightToCenter", .52, .15, 1), wind=.02),
    "lateralFall": runs(Sweep("lateral", .55, .23), wind=.04),
    "lateralRise": runs(Sweep("backLateral", .53, .14), wind=.02),
    "crossThunder": runs(Sweep("lateral", .47, .33), wind=.04),
    "dropLane": runs(Sweep("forward", .17, .51, instant=True), wind=.06),
    "drainLane": runs(Sweep("forward", .16, .47, instant=True), wind=.01),
    "gateStages": runs(Sweep("forward", .19, 0, 1, (0, 1 / 3)),
                       Sweep("forward", .22, .20, 1, (1 / 3, 2 / 3)),
                       Sweep("forward", .19, .44, 1, (2 / 3, 1)), wind=.04),
    "railSegments": runs(Sweep("forward", .15, .04, 1, (0, 1 / 3)),
                         Sweep("forward", .16, .25, 1, (1 / 3, 2 / 3)),
                         Sweep("forward", .14, .40, 1, (2 / 3, 1)), wind=-.03),
    "twoSegments": runs(Sweep("forward", .26, .04, 1, (0, .5)),
                        Sweep("forward", .23, .29, 1, (.5, 1)), wind=.02),
    "raiseField": runs(Sweep("forward", .67, .25), wind=.07),
}

# Input order is M1/E/F/R/Q. Each generated row also retains its full authored
# move identity, server reach and the actual stride/damage beat parameters.
SCORES = {
    "S14": ("cut", "snapReturn", "gather", "crossDouble", "stall"),
    "S15": ("click", "trailPair", "tripleRapid", "merge", "tripleClose"),
    "S16": ("seed", "drag", "collapse", "rake", "tripleSlow"),
    "S17": ("brace", "ring", "tidal", "press", "merge"),
    "S18": ("snap", "twoSegments", "rotate", "crossDouble", "pressRail"),
    "S19": ("chip", "focus", "lift", "twinInward", "tripleVertical"),
    "S20": ("kick", "drag", "stomp", "crossDouble", "reflectDouble"),
    "S21": ("jab", "gateStages", "press", "transferPair", "tripleDown"),
    "S22": ("contactDouble", "tripleRapid", "echoReturn", "speedDouble", "staggerFour"),
    "S23": ("seed", "ridge", "rise", "bloom", "closure"),
    "S24": ("throw", "railSegments", "drop", "roll", "merge"),
    "S25": ("snap", "ring", "raiseField", "gather", "tripleAdvance"),
    "S26": ("kick", "vaultPair", "stop", "fastDouble", "drop"),
    "S27": ("click", "buried", "deepReturn", "riseDouble", "tripleRecall"),
    "S28": ("seed", "sheetPair", "gather", "rotate", "drop"),
    "S29": ("rake", "staggerFour", "backtrace", "splitDouble", "collapse"),
    "S30": ("lift", "press", "dropLane", "rebound", "tripleVertical"),
    "S31": ("localFlash", "railSegments", "afterimage", "fastDouble", "tripleCross"),
    "S32": ("jab", "ridge", "buried", "lateralRise", "tripleAdvance"),
    "S33": ("press", "ring", "pressRail", "tripleDown", "tripleCross"),
    "S34": ("click", "lateralFall", "interrupt", "turnDouble", "tripleEven"),
    "S35": ("chip", "tripleEven", "skate", "still", "tripleAdvance"),
    "S36": ("kick", "drag", "under", "facingPair", "drop"),
    "S37": ("lift", "pressRail", "rise", "hinge", "drop"),
    "S38": ("shore", "tripleVertical", "bounceRail", "crossDouble", "perimeter"),
    "S39": ("seed", "gateStages", "riseDouble", "rake", "reveal"),
    "S40": ("snap", "crossPair", "rotate", "lateDouble", "alternatingThree"),
    "S41": ("roll", "collapse", "invert", "rotate", "merge"),
    "S42": ("cut", "curveReturn", "hinge", "crossPair", "revolve"),
    "S43": ("cut", "reflectDouble", "trailPair", "flipDouble", "reveal"),
    "S44": ("shore", "reflectDouble", "echoReturn", "riseDouble", "tripleRecall"),
    "S45": ("quickRail", "ring", "interrupt", "swapReturn", "staggerFour"),
    "S46": ("seed", "sheetPair", "sweep", "tripleEven", "merge"),
    "S47": ("jab", "stall", "centerBrake", "press", "tripleCross"),
    "S48": ("cut", "tripleDown", "ridge", "fastDouble", "doubleFall"),
    "S49": ("press", "drop", "tidal", "riseDouble", "breach"),
    "S50": ("shore", "sevenRidges", "curveReturn", "tripleVertical", "seventhAccent"),
    "S51": ("snap", "rail", "gather", "turnDouble", "revolve"),
    "S52": ("chip", "hinge", "skate", "flipDouble", "tripleClose"),
    "S53": ("seed", "crawl", "rebound", "drop", "tripleEven"),
    "S54": ("lift", "drag", "crossDouble", "shore", "edgeDouble"),
    "S55": ("jab", "pressRail", "drop", "swapReturn", "doubleFall"),
    "S56": ("behindDouble", "tripleVertical", "drag", "turnDouble", "collapse"),
    "S57": ("kick", "tripleEven", "railSegments", "tripleAdvance", "perimeter"),
    "S58": ("sweep", "twinInward", "rotate", "tripleCross", "closeDouble"),
    "L01": ("click", "crossThunder", "rebound", "tripleRapid", "collapse"),
    "L02": ("cut", "tidal", "roll", "tripleDown", "twoSegments"),
    "L03": ("sweep", "drop", "drainLane", "tripleAdvance", "still"),
    "L04": ("bloom", "crawl", "rebound", "riseDouble", "tripleClose"),
    "L05": ("click", "riseDouble", "echoReturn", "shore", "tripleEven"),
    "L06": ("jab", "pressRail", "rebound", "rake", "stall"),
    "L07": ("kick", "ridge", "rise", "behindDouble", "closure"),
    "L08": ("snap", "rise", "ridge", "bloom", "tripleCross"),
    "L09": ("lift", "hinge", "breach", "flipDouble", "roll"),
    "L10": ("chip", "tripleDown", "skate", "splitDouble", "tripleVertical"),
    "L11": ("click", "rail", "interrupt", "tripleRapid", "rotate"),
    "L12": ("shore", "buried", "bounceRail", "sweep", "tripleRecall"),
    "L13": ("cut", "tripleClose", "lateralFall", "splitDouble", "reveal"),
    "L14": ("press", "twoSegments", "flipDouble", "gateStages", "closure"),
    "L15": ("cut", "trailPair", "stomp", "transferPair", "perimeter"),
    "L16": ("snap", "relayPair", "ring", "reversePhase", "merge"),
    "L17": ("brace", "hinge", "gateStages", "crossDouble", "closure"),
    "L18": ("click", "riseDouble", "raiseField", "collapse", "revolve"),
    "F01": ("jab", "pressRail", "eye", "turnDouble", "slowDouble"),
}


def action_id(species: str, name: str) -> str:
    return species + "".join(word[0].upper() + word[1:] for word in re.findall(r"[A-Za-z0-9]+", name))


def quoted(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def number(value: float) -> str:
    return f"{value:.4f}".rstrip("0").rstrip(".")


def serial_sweep(sweep: Sweep) -> str:
    fields = [f"motion = {quoted(sweep.motion)}", f"duration = {number(sweep.duration)}",
              f"after = {number(sweep.after)}"]
    if sweep.beat is not None:
        fields.append(f"beat = {sweep.beat}")
    if sweep.span is not None:
        first, last = sweep.span
        fields.extend((f"from = {number(first)}", f"to = {number(last)}"))
    if sweep.instant:
        fields.append("instant = true")
    return "{ " + ", ".join(fields) + " }"


def geometry(move: dict, score: str) -> tuple[list[str], float, int, float]:
    shape = move["shape"]
    if shape == "lane":
        rhythm = LANE[score]
        size = re.search(r"(\d+) × (\d+) studs", move["footprint"])
        if size is None or int(size[1]) != move["studs"]:
            raise ValueError(f"Expected a lane footprint: {move}")
        sweeps = ",\n".join(f"\t\t\t\t\t{serial_sweep(sweep)}" for sweep in rhythm.sweeps)
        hits = len({sweep.beat if sweep.beat is not None else index
                    for index, sweep in enumerate(rhythm.sweeps, 1)})
        finish = max(sweep.after + sweep.duration for sweep in rhythm.sweeps)
        fields = [f"lane = {size[1]}, distance = {size[2]}", f"sweeps = {{\n{sweeps},\n\t\t\t\t}}"]
        return fields, rhythm.wind, hits, finish
    rhythm = AREA[score]
    radius = move["studs"]
    if shape == "fan":
        angle = re.match(r"(\d+)° fan", move["footprint"])
        if angle is None:
            raise ValueError(f"Expected a fan footprint: {move}")
        fields = [f"sector = {angle[1]}, distance = {radius}"]
        transit = rhythm.plant
    elif shape == "disc":
        # Proposal: ranged seed impacts and targeted fields use a separate aim radius.
        extra_reach = {"M1": 11, "E": 15, "F": 10, "R": 13, "Q": 13}[move["input"]]
        reach = radius if rhythm.centered else radius + extra_reach
        fields = [f"disc = {radius}, distance = {reach}"]
        transit = max(rhythm.plant, 0 if rhythm.centered else reach / 68)
    else:
        raise ValueError(f"Unsupported area shape: {shape}")
    fields.append(f"plantDelay = {number(rhythm.plant)}")
    if rhythm.centered:
        fields.append("fixedCenter = true")
    if len(rhythm.offsets) > 1:
        beats = ", ".join(number(offset) for offset in rhythm.offsets)
        fields.append(f"beats = {{ {beats} }}")
    return fields, rhythm.wind, len(rhythm.offsets), transit + rhythm.offsets[-1]


def render(atlas: dict) -> str:
    ids = set()
    sections = ["-- Generated with tools/build_extended_roster_combat.py.",
                "-- Footprints and unlocks come from the pet atlas. Damage, ranges and clocks are proposals.",
                "return {"]
    if set(SCORES) != set(SPECIES):
        raise ValueError("The extended score must cover each permanent species exactly once")
    for species in SPECIES:
        pet = atlas[species]
        sections.extend([f"\t{species} = {{", f"\t\tPower = {quoted(pet['power'])},",
                         f"\t\tPriority = {FAMILY_PRIORITY[pet['sourceCard']]},", "\t\tMoves = {"])
        for move, score, slot in zip(pet["moves"], SCORES[species], SLOTS, strict=True):
            if move["input"] != slot or move["level"] != (3 if slot == "R" else 5 if slot == "Q" else 1):
                raise ValueError(f"Unexpected input mapping: {species}/{move}")
            action = move.get("id") or action_id(species, move["name"])
            if not re.fullmatch(rf"{species}[A-Za-z0-9]+", action):
                raise ValueError(f"Malformed action id: {species}/{action}")
            if action in ids:
                raise ValueError(f"Non-unique action: {action}")
            ids.add(action)
            area, adjusted_wind, hits, terminal = geometry(move, score)
            wind, cooldown, damage = SLOT_BASE[slot]
            # Proposal: leave enough time for the last basic pulse and its next ready frame.
            if slot == "M1":
                cooldown = max(cooldown, wind + adjusted_wind + terminal + .20)
            fields = [f"id = {quoted(action)}, name = {quoted(move['name'])}",
                      f"level = {move['level']}, rhythm = {quoted(score)}", f"delay = {number(wind + adjusted_wind)}, "
                      f"cooldown = {number(cooldown)}, damage = {number(damage / hits)}", *area]
            sections.append("\t\t\t{\n\t\t\t\t" + ",\n\t\t\t\t".join(fields) + ",\n\t\t\t},")
        sections.extend(["\t\t},", "\t},"])
    sections.append("}")
    if len(ids) != 320:
        raise ValueError("Expected 320 extended roster actions")
    return "\n".join(sections) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Confirm the runtime module is up to date")
    parser.add_argument("--atlas", type=Path, default=ATLAS, help="Atlas designs.json to read")
    parser.add_argument("--output", type=Path, default=OUTPUT,
                        help="Runtime module to write or check, for example a private test source")
    options = parser.parse_args()
    roster = render(json.loads(options.atlas.read_text(encoding="utf-8"))["pets"])
    if options.check:
        if options.output.read_text(encoding="utf-8") != roster:
            raise SystemExit("The extended roster module is stale. Regenerate it without --check.")
        print("320 extended roster moves match the authored score.")
    else:
        options.output.write_text(roster, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
