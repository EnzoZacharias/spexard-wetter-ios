"""Copy recorded answers of the weather server's website (web/fixtures) into the app's mock files.

    python scripts/make_mocks.py <path to the wetter-mcp checkout>

Strips what the app does not need and what must not land in this public repository: the
coordinates of the location block, how_to_read and the sources blocks. Check every written file
with privacy_problems() of wetter-mcp/web/scripts/record_fixtures.py before committing.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

# app mock name -> fixture below web/fixtures
MOCKS: dict[str, str] = {
    "mock_alerts": "scenarios/warnung/weather_alerts__include_reports-false.json",
    "mock_hours": "api/vorhersage__stunden.json",
    "mock_nowcast": "rain_nowcast.json",
    "mock_radar": "api/radar__bilder.json",
    "mock_bericht_heute": "api/wetterbericht__art-heute.json",
    "mock_bericht_wochenende": "api/wetterbericht__art-wochenende.json",
    "mock_bericht_woche": "api/wetterbericht__art-woche.json",
    "mock_gefahren_matrix": "api/gefahren__matrix.json",
    "mock_local_hazards": "local_hazards.json",
    "mock_gefahren_kreis": "scenarios/warnung/api/gefahren__kreis.json",
    "mock_messwerte_24": "api/messwerte__verlauf__stunden-24.json",
    "mock_messwerte_48": "api/messwerte__verlauf__stunden-48.json",
    "mock_messwerte_72": "api/messwerte__verlauf__stunden-72.json",
    "mock_meteogramm_icon_d2": "api/meteogramm__modell__modell-icon_d2.json",
    "mock_meteogramm_arome": "api/meteogramm__modell__modell-arome.json",
    "mock_meteogramm_ecmwf": "api/meteogramm__modell__modell-ecmwf.json",
    "mock_meteogramm_gfs": "api/meteogramm__modell__modell-gfs.json",
    "mock_modelle_stunden": "api/modelle__stunden.json",
    "mock_ensembles_temperatur_ecmwf": "api/ensembles__temperatur__modell-ecmwf.json",
    "mock_ensembles_temperatur_gefs": "api/ensembles__temperatur__modell-gefs.json",
    "mock_ensembles_regen": "api/ensembles__regen.json",
    "mock_ensembles_tage": "api/ensembles__tage.json",
    "mock_trend": "weather_trend.json",
    "mock_large_scale": "large_scale.json",
    "mock_grosswetterlage_katalog": "api/grosswetterlage__katalog.json",
    "mock_profil_sonde": "api/profil__sonde.json",
    "mock_verifikation_7": "api/verifikation__auswertung__tage-7.json",
    "mock_verifikation_30": "api/verifikation__auswertung__tage-30.json",
    "mock_verifikation_90": "api/verifikation__auswertung__tage-90.json",
    "mock_status": "api/status__uebersicht.json",
    "mock_radar_umkreis": "api/radar__umkreis.json",
    "mock_nowcast_full": "rain_nowcast__detail-full.json",
    "mock_profil_schnitt_icon_d2": "api/profil__schnitt__modell-icon_d2.json",
    "mock_profil_schnitt_ecmwf": "api/profil__schnitt__modell-ecmwf.json",
    "mock_umwelt": "api/umwelt.json",
    "mock_ort": "api/ort__lat-52.09__lon-8.74.json",
    "mock_orte_suche": "api/orte__suche__q-Bad_Salzuflen.json",
    "mock_historie_tage": "api/historie__zeitraum-tage.json",
    "mock_historie_wochen": "api/historie__zeitraum-wochen.json",
    "mock_historie_monate": "api/historie__zeitraum-monate.json",
    "mock_historie_jahre": "api/historie__zeitraum-jahre.json",
}

# keys the app does not read, per mock (keeps the files small)
EXTRA_DROP: dict[str, tuple[str, ...]] = {
    "mock_verifikation_7": ("zeitreihe", "inversion"),
    "mock_verifikation_30": ("zeitreihe", "inversion"),
    "mock_verifikation_90": ("zeitreihe", "inversion"),
    "mock_radar_umkreis": ("frames",),
    "mock_local_hazards": ("hinweise", "frost", "glaette", "nebel", "boeen_12h", "nicht_verfuegbar", "tabelle_3h"),
    "mock_profil_schnitt_icon_d2": ("isothermen", "wind", "flaechen", "inversionen", "routing"),
    "mock_profil_schnitt_ecmwf": ("isothermen", "wind", "flaechen", "inversionen", "routing"),
}

DROP_TOP = ("how_to_read", "sources")


def clean(value: object, drop: tuple[str, ...] = ()) -> object:
    if isinstance(value, dict):
        out = {}
        for key, item in value.items():
            if key in DROP_TOP or key in drop:
                continue
            if key == "location" and isinstance(item, dict):
                item = {k: v for k, v in item.items() if k not in ("lat", "lon")}
            out[key] = clean(item, drop)
        return out
    if isinstance(value, list):
        return [clean(v, drop) for v in value]
    return value


def main() -> int:
    fixtures = Path(sys.argv[1]) / "web" / "fixtures"
    target = Path(__file__).resolve().parent.parent / "SpexardWetter" / "Resources"
    only = set(sys.argv[2:])
    for name, rel in MOCKS.items():
        if only and name not in only:
            continue
        data = json.loads((fixtures / rel).read_text(encoding="utf-8"))
        text = json.dumps(clean(data, EXTRA_DROP.get(name, ())), ensure_ascii=False, separators=(",", ":"))
        (target / f"{name}.json").write_text(text + "\n", encoding="utf-8", newline="\n")
        print(f"{name}.json <- {rel} ({len(text)} chars)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
