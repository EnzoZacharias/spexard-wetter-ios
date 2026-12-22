"""TEST scenario "sensor" for the simulator screenshots (launch arguments `-mock -scenario sensor`).

    python scripts/make_sensor_scenario.py

The history as the server sends it when the garden sensor misbehaves: today's values jump and do
not count (`unplausibel`), one day has no data, the sensor is silent, and the station has days with
replacement values per quantity. The values are MADE UP from the example answers and are only read
with `-mock -scenario sensor`.
"""

from __future__ import annotations

import json
from pathlib import Path

RES = Path(__file__).resolve().parent.parent / "SpexardWetter" / "Resources"
SUFFIX = "_szenario_sensor"


def load(name: str) -> dict:
    return json.loads((RES / f"{name}.json").read_text(encoding="utf-8"))


def save(name: str, data: dict, suffix: str = SUFFIX) -> None:
    text = json.dumps(data, ensure_ascii=False, separators=(",", ":"))
    (RES / f"{name}{suffix}.json").write_text(text + "\n", encoding="utf-8", newline="\n")
    print(f"{name}{suffix}.json ({len(text)} chars)")


def garden(data: dict) -> None:
    g = data["garten"]
    g["sensor"] = {
        "status": "still",
        "letzte_messung": "2026-11-04T14:20+01:00",
        "still_seit": "2026-11-04",
        "text": "Gartensensor meldet seit 14:20 Uhr nichts mehr",
    }
    today = g.get("heute") or {}
    today.update({"tmin_c": 4.1, "tmax_c": 21.6, "tmax_zeit": "2026-11-04T14:10+01:00", "unplausibel": True})
    g["heute"] = today


def days() -> None:
    d = load("mock_historie_tage")
    garden(d)
    periods = d["garten"]["perioden"]
    if len(periods) >= 3:
        periods[-1].update({"tmin_c": 4.1, "tmax_c": 21.6, "spanne_k": 17.5, "unplausibel": True})
        for key in ("tmin_c", "tmin_zeit", "tmax_c", "tmax_zeit", "tmittel_c", "spanne_k", "normal", "abweichung_k"):
            periods[-3][key] = None
        periods[-3].update({"stunden": 0, "vollstaendig": False})
    save("mock_historie_tage", d)


def months() -> None:
    d = load("mock_historie_monate")
    garden(d)
    d["garten"]["perioden"][-1]["tage_unplausibel"] = 2
    d["station"]["perioden"][-1]["ersatz_tage"] = {"fx_kmh": 5, "fm_kmh": 5}
    save("mock_historie_monate", d)


def between_patterns() -> None:
    """`-scenario uebergang`: the DWD names no Großwetterlage, only a line (as on 22.12.2026)."""
    d = load("mock_large_scale")
    d["grosswetterlage"].update({
        "code": None, "name": None, "grosswettertyp": None, "zirkulationsform": None, "zyklonal": None,
        "zusatz": "Übergang zu NWz", "zeile": "Übergang zu NWz", "hinweis": "Großwetterlage im Bericht nicht erkannt",
    })
    save("mock_large_scale", d, "_szenario_uebergang")


if __name__ == "__main__":
    between_patterns()
    days()
    months()
