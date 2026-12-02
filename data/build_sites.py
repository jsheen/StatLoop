"""Build the public inputs for site selection (standard library only).

    python3 data/build_sites.py

Writes data/docs/sites/:
  us_counties_diabetes.json  CDC PLACES county estimates: diagnosed diabetes among adults
                             (crude prevalence), adult population, county centroid.
  t2d_sites.json             US facilities that hosted interventional Phase 3 type 2 diabetes
                             trials starting 2015 or later (ClinicalTrials.gov API v2), with the
                             number of such trials (experience) and how many were recruiting at
                             retrieval (competition). Only candidates and competitors are kept.
Only public, aggregate data: no patient-level information.
"""
import datetime as dt
import json
import re
import urllib.parse
import urllib.request
from collections import defaultdict
from pathlib import Path

OUT = Path(__file__).resolve().parent / "docs" / "sites"
UA = {"User-Agent": "statloop-data-build/0.1"}
MIN_TRIALS = 3


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def counties():
    q = urllib.parse.urlencode({"measureid": "DIABETES", "datavaluetypeid": "CrdPrv", "$limit": 5000})
    rows = get(f"https://data.cdc.gov/resource/swc5-untb.json?{q}")
    out = []
    for r in rows:
        if not {"geolocation", "totalpop18plus", "data_value"} <= r.keys():  # suppressed or summary rows
            continue
        lon, lat = r["geolocation"]["coordinates"]
        out.append({"fips": r["locationid"], "state": r["stateabbr"], "county": r["locationname"],
                    "lat": round(lat, 5), "lon": round(lon, 5), "adults": int(r["totalpop18plus"]),
                    "diabetes_prev": float(r["data_value"]) / 100,
                    "prev_low": float(r["low_confidence_limit"]) / 100, "prev_high": float(r["high_confidence_limit"]) / 100,
                    "year": int(r["year"])})
    return out, rows[0]["year"] if rows else None


def trials():
    fields = ("NCTId,OverallStatus,StartDate,EnrollmentCount,LeadSponsorName,"
              "LocationFacility,LocationCity,LocationState,LocationCountry,LocationGeoPoint")
    base = {"query.cond": "type 2 diabetes", "filter.advanced": "AREA[Phase]PHASE3 AND AREA[StartDate]RANGE[2015-01-01,MAX]",
            "query.locn": "United States", "fields": fields, "pageSize": 1000}
    studies, token = [], None
    while True:
        q = dict(base, **({"pageToken": token} if token else {}))
        page = get("https://clinicaltrials.gov/api/v2/studies?" + urllib.parse.urlencode(q))
        studies += page["studies"]
        token = page.get("nextPageToken")
        if not token:
            return studies


def norm(s):
    return re.sub(r"[^a-z0-9]+", " ", (s or "").lower()).strip()


def sites(studies):
    agg = defaultdict(lambda: {"trials": set(), "recruiting": set()})
    meta = {}
    for s in studies:
        p = s["protocolSection"]
        nct = p["identificationModule"]["nctId"]
        status = p["statusModule"]["overallStatus"]
        for loc in p.get("contactsLocationsModule", {}).get("locations", []):
            g = loc.get("geoPoint")
            if loc.get("country") != "United States" or not g:
                continue
            # Generic names ("Research Site", "Investigational Site") are distinct sites only by place.
            key = (norm(loc.get("facility")), norm(loc.get("city")), norm(loc.get("state")))
            agg[key]["trials"].add(nct)
            if status in ("RECRUITING", "NOT_YET_RECRUITING", "ENROLLING_BY_INVITATION"):
                agg[key]["recruiting"].add(nct)
            meta.setdefault(key, {"facility": loc.get("facility"), "city": loc.get("city"), "state": loc.get("state"),
                                  "lat": round(g["lat"], 5), "lon": round(g["lon"], 5)})
    out = []
    for i, (k, v) in enumerate(sorted(agg.items(), key=lambda kv: (-len(kv[1]["trials"]), kv[0]))):
        # Keep what site selection uses: candidates (MIN_TRIALS+) and sites competing for patients.
        if len(v["trials"]) >= MIN_TRIALS or v["recruiting"]:
            out.append({"site_id": f"S{i + 1:04d}", **meta[k], "n_trials": len(v["trials"]),
                        "n_recruiting": len(v["recruiting"]), "example_trial": sorted(v["trials"])[0]})
    return out, len(agg)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    today = dt.date.today().isoformat()
    c, year = counties()
    (OUT / "us_counties_diabetes.json").write_text(json.dumps({
        "provenance": {"source": "CDC PLACES: Local Data for Better Health, county data (data.cdc.gov dataset swc5-untb)",
                       "measure": "Diagnosed diabetes among adults aged 18 and over, crude prevalence (model-based BRFSS estimate)",
                       "data_year": year, "retrieved": today, "n_counties": len(c)},
        "counties": c}, separators=(",", ":")))
    st = trials()
    s, n_all = sites(st)
    (OUT / "t2d_sites.json").write_text(json.dumps({
        "provenance": {"source": "ClinicalTrials.gov API v2",
                       "query": "condition 'type 2 diabetes', interventional Phase 3, start date 2015 or later, a US location",
                       "retrieved": today, "n_trials": len(st), "n_us_sites": n_all, "n_sites_kept": len(s),
                       "note": f"Sites are facility + city + state; facilities without coordinates are dropped. "
                               f"Kept: sites with {MIN_TRIALS}+ trials (candidates) or recruiting at retrieval "
                               f"(competition for patients)."},
        "sites": s}, separators=(",", ":")))
    print(f"{len(c)} counties ({year}); {len(st)} trials; {n_all} US sites, {len(s)} kept")


if __name__ == "__main__":
    main()
