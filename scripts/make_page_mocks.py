"""Mock files of the map and season screens (rain sums, satellite, station map, weather chart, road,
winter, model runs, cycling window, DWD reports, soil and rivers, best hours, path of the air, climate) from the
recorded answers of the weather server's website.

    python scripts/make_page_mocks.py <path to the wetter-mcp checkout> [<saved weather_alerts?detail=full>]
    python scripts/make_page_mocks.py <path to the wetter-mcp checkout> --only soil air_path glossary

`--only` writes the named parts and leaves the other files as they are. The second file replaces the medium range report of the DWD: the recorded one has no chapters on
storm, snow and ice. Without it the medium range report in Resources stays as it is.

Cleaned like make_mocks.py (no coordinates in the location block, no how_to_read, no sources). The
maps get the coarse point below as their home mark, never the location of the server.
The images are copied as mock_<page>_<name>.png/.jpg and the catalogues list only the times that
have an example file. The station map is cut to about 90 stations, and distance and direction are
counted from a point rounded to 0.1 degrees, so the location cannot be calculated back from them.
Check every written file with privacy_problems() of wetter-mcp/web/scripts/record_fixtures.py.
"""

from __future__ import annotations

import json
import math
import shutil
import sys
from collections.abc import Callable
from pathlib import Path

from make_mocks import clean

TARGET = Path(__file__).resolve().parent.parent / "SpexardWetter" / "Resources"
CLEAR = [
    "geocolour_20261104T1350",
    "geocolour_20261104T1420",
    "geocolour_20261104T1450",
    "geocolour_20261104T1520",
    "geocolour_20261104T1550",
    "geocolour_20261104T1620",
]
FOG = ["nebel_20261104T1820"]
# coarse reference point of the station distances and home mark of the example maps (0.1 degrees)
COARSE = (51.9, 8.4)
POINTS = ("N", "NO", "O", "SO", "S", "SW", "W", "NW")


def read(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write(name: str, data: object, *, home: bool = False) -> None:
    cleaned = clean(data)
    if home and isinstance(cleaned, dict):
        cleaned["location"] |= {"lat": COARSE[0], "lon": COARSE[1]}
    text = json.dumps(cleaned, ensure_ascii=False, separators=(",", ":"))
    (TARGET / f"{name}.json").write_text(text + "\n", encoding="utf-8", newline="\n")
    print(f"{name}.json ({len(text)} chars)")


def iso(stamp: str) -> str:
    """geocolour_20261104T1350 -> 2026-11-04T13:50Z"""
    t = stamp.rsplit("_", 1)[1]
    return f"{t[:4]}-{t[4:6]}-{t[6:8]}T{t[9:11]}:{t[11:13]}Z"


def satellite(api: Path) -> None:
    for name in CLEAR + FOG:
        shutil.copyfile(api / "satellit" / f"{name}.jpg", TARGET / f"mock_satellit_{name}.jpg")
    data = read(api / "satellit.json")
    data.pop("zeiten", None)
    for product in data["produkte"]:
        if product["id"] == "geocolour":
            product["zeiten"] = [iso(n) for n in CLEAR]
    write("mock_satellit", data, home=True)
    # the evening after: the fog image can be used
    data["generated_at"] = "2026-11-04T19:31+01:00"
    for product in data["produkte"]:
        if product["id"] == "nebel":
            product.update(zeiten=[iso(n) for n in FOG], wieder_ab=None, aussagekraeftig=True)
    write("mock_satellit_szenario_nacht", data, home=True)


def rain(api: Path) -> None:
    data = read(api / "regenmenge.json")
    write("mock_regenmenge", data, home=True)
    for period in data["zeitraeume"]:
        shutil.copyfile(api / "regenmenge" / f"{period['id']}.png", TARGET / f"mock_regenmenge_{period['id']}.png")
    # made-up sums of a tapped place, only for the screenshots
    sums = {"1h": 0.0, "24h": 0.2, "7d": 3.4, "30d": 118.0}
    write("mock_regenmenge_ort", {"stand": data["stand"]["id"], "werte": {k: {"mm": v, "fehlende_stunden": 0} for k, v in sums.items()}})


def chart(api: Path, web: Path) -> None:
    data = read(api / "druckkarte.json")
    drawn = {int(p.stem): p for p in sorted((api / "druckkarte").glob("*.json"))}
    data["frames"] = [f for f in data["frames"] if f["stunde"] in drawn]
    write("mock_druckkarte", data)
    for hour, path in drawn.items():
        drawing = read(path)
        for centre in drawing["zentren"]:
            centre.pop("lat", None)
            centre.pop("lon", None)
        write(f"mock_druckkarte_{hour:03d}", drawing)
    # coasts and borders of the chart (own drawing of the website, also used by the real screen)
    write("wetterkarte_linien", read(web / "src/components/druckkarte/linien.json"))


def stations(api: Path) -> None:
    data = read(api / "messkarte.json")
    keep: list[str] = [s["id"] for s in data["stationen"][:45]]
    for quantity in data["groessen"]:
        for entry in quantity["listen"]:
            keep += entry["ids"][:3]
            entry["ids"] = entry["ids"][:3]
    wanted = set(keep)
    data["stationen"] = [s for s in data["stationen"] if s["id"] in wanted]
    for s in data["stationen"]:
        dy = (s["lat"] - COARSE[0]) * 111.2
        dx = (s["lon"] - COARSE[1]) * 111.2 * math.cos(math.radians(COARSE[0]))
        s["entfernung_km"] = round(math.hypot(dx, dy))
        s["richtung"] = POINTS[round(math.degrees(math.atan2(dx, dy)) / 45) % 8]
    # made up: the value of the own sensor in mock_now, so the home mark shows one
    data["zuhause"] = {"werte": {"temperatur": 5.4}, "zeit": "2026-11-04T17:30+01:00"}
    write("mock_messkarte", data, home=True)
    print(f"  {len(data['stationen'])} stations")


def roads(api: Path, web: Path) -> None:
    write("mock_strasse", read(api / "strasse.json"))
    write("mock_strasse_szenario_glaette", read(web / "fixtures/scenarios/strassenglaette/api/strasse.json"))
    # what the server answers when the DWD does not deliver (endpoints/strasse.py, EMPTY)
    data = read(api / "strasse.json")
    data.update(lauf=None, orte=[], kaelteste=None, hinweis=None, satz=None)
    data["source_errors"] = [{"source": "dwd-strasse", "kind": "timeout", "message": "Timeout nach 10 s"}]
    write("mock_strasse_szenario_ausfall", data)


def reports(web: Path, newer: Path | None) -> None:
    data = read(web / "fixtures" / "weather_alerts__detail-full.json")
    medium = newer or TARGET / "mock_dwd_berichte.json"
    data["berichte"]["mittelfrist"] = read(medium)["berichte"]["mittelfrist"]
    data.pop("warnungen", None)
    # the names of the forecasters stay out of the public repository
    for report in data["berichte"].values():
        report.pop("autor", None)
    write("mock_dwd_berichte", data)


def soil(api: Path, web: Path) -> None:
    write("mock_boden", read(api / "boden.json"))
    for name in ("frost", "trocken"):
        write(f"mock_boden_szenario_{name}", read(web / f"fixtures/scenarios/boden_{name}/api/boden.json"))


def air_path(api: Path) -> None:
    data = read(api / "zugweg.json")
    for height in data["hoehen"]:
        for point in height["punkte"]:
            if point.get("weg"):
                # the way ends at the location of the server
                point["weg"][-1] = list(COARSE)
    write("mock_zugweg", data, home=True)
    # what the server answers before its first calculation (endpoints/zugweg.py)
    data.update(run=None, stand=None, saetze=[], hoehen=[], regen_auf_dem_weg=None, regen_bekannt=False, luftmasse=[], temperatur=None, vergleichslauf=None)
    data["source_errors"] = [{"source": "noaa-gfs", "kind": "unavailable", "message": "Noch kein Zugweg berechnet"}]
    write("mock_zugweg_szenario_leer", data, home=True)


def runs(api: Path) -> None:
    for quantity in ("regen", "tmax", "tmin", "boeen"):
        write(f"mock_laeufe_{quantity}", read(api / f"modelle__laeufe__groesse-{quantity}.json"))
    write("mock_ki", read(api / "modelle__ki.json"))


def main() -> int:
    words = sys.argv[1:]
    only: list[str] = []
    if "--only" in words:
        cut = words.index("--only")
        words, only = words[:cut], words[cut + 1 :]
    web = Path(words[0]) / "web"
    api = web / "fixtures" / "api"
    parts: dict[str, Callable[[], object]] = {
        "satellite": lambda: satellite(api),
        "rain": lambda: rain(api),
        "chart": lambda: chart(api, web),
        "stations": lambda: stations(api),
        "roads": lambda: roads(api, web),
        "winter": lambda: write("mock_winter", read(api / "winter.json")),
        "runs": lambda: runs(api),
        "briefing": lambda: write("mock_briefing", read(web / "fixtures" / "weather_briefing.json")),
        "reports": lambda: reports(web, Path(words[1]) if len(words) > 1 else None),
        "soil": lambda: soil(api, web),
        "best_time": lambda: write("mock_beste_zeit", read(api / "beste-zeit.json")),
        "air_path": lambda: air_path(api),
        "climate": lambda: write("mock_klima", read(api / "klima.json")),
        "glossary": lambda: shutil.copyfile(api / "glossar.json", TARGET / "glossar.json"),
    }
    if unknown := [name for name in only if name not in parts]:
        sys.exit(f"unknown: {', '.join(unknown)}; there are {', '.join(parts)}")
    for name, build in parts.items():
        if not only or name in only:
            build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
