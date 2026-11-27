"""
SAT MART sync agent: copies items, prices and stock from Turnover Center to Supabase.

Runs on the shop PC (Windows) next to Turnover Center. It only READS from
Turnover Center, so billing is never affected.

Sources supported (set "source.type" in config.json):
  - "csv":  a CSV/Excel-exported item list (works today, no database access needed)
  - "odbc": a direct SQL query against Turnover Center's database
            (SQL Server, MS Access, FoxPro... via an ODBC driver). We fill in the
            query once we know Turnover Center's table names.

Every source must produce these fields (map them in config.json):
  code (required, unique item code), name (required), barcode, group, brand,
  unit, mrp, price, stock, gst

Usage:
  python sync.py              # run forever, every interval_minutes
  python sync.py --once       # single run (good for Task Scheduler)
  python sync.py --dry-run    # read source and print, don't upload
"""

from __future__ import annotations

import argparse
import csv
import json
import logging
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

FIELDS = ["code", "name", "barcode", "group", "brand", "unit", "mrp", "price", "stock", "gst"]
NUMERIC = {"mrp", "price", "stock", "gst"}
BATCH = 500

log = logging.getLogger("sat-sync")


# ---------------------------------------------------------------------------
# Reading from Turnover Center
# ---------------------------------------------------------------------------
def to_number(v) -> float:
    if v is None:
        return 0.0
    if isinstance(v, (int, float)):
        return float(v)
    s = str(v).strip().replace(",", "").replace("₹", "")
    try:
        return float(s) if s else 0.0
    except ValueError:
        return 0.0


def clean(v):
    if v is None:
        return None
    s = str(v).strip()
    return s or None


def normalise(raw: dict, columns: dict) -> dict | None:
    """Map one source row to the standard FIELDS using the column mapping."""
    row = {}
    for field in FIELDS:
        col = columns.get(field, field)
        if col is None or col not in raw:
            continue
        row[field] = to_number(raw[col]) if field in NUMERIC else clean(raw[col])
    if not row.get("code") or not row.get("name"):
        return None
    return row


def read_csv(src: dict, columns: dict) -> list[dict]:
    path = Path(src["path"])
    encoding = src.get("encoding", "utf-8-sig")
    with path.open(newline="", encoding=encoding) as f:
        reader = csv.DictReader(f, delimiter=src.get("delimiter", ","))
        return [r for r in (normalise(raw, columns) for raw in reader) if r]


def build_query(src: dict, base_dir: Path) -> str:
    """SQL from "query" or "query_file", with {PROFILE_ID} / {ECOMMERCE_FILTER} filled in."""
    if src.get("query_file"):
        qpath = Path(src["query_file"])
        if not qpath.is_absolute():
            qpath = base_dir / qpath
        query = qpath.read_text(encoding="utf-8")
    else:
        query = src["query"]
    profile = int(src.get("profile_id", 1))  # int() also guards against SQL injection via config
    ecommerce = "AND im.IsEcommerce = 1" if src.get("ecommerce_only") else ""
    category_sql = TOC_CATEGORY_SOURCES.get(src.get("category_from", "generic"))
    if category_sql is None:
        raise ValueError(f"category_from must be one of {sorted(TOC_CATEGORY_SOURCES)}")
    return (query.replace("{PROFILE_ID}", str(profile))
                 .replace("{ECOMMERCE_FILTER}", ecommerce)
                 .replace("{CATEGORY_EXPR}", category_sql))


# Which TOC grouping becomes the app's category (fixed SQL, never taken from user input).
TOC_CATEGORY_SOURCES = {
    "generic": "(SELECT TOP 1 g.CompanyName FROM dbo.Generic g WHERE g.SRNO = im.DrugGroup)",
    "category": "(SELECT TOP 1 ca.Data FROM dbo.GlobalVals ca WHERE ca.SrNo = im.Category AND ca.DataCode = 115)",
}


def read_odbc(src: dict, columns: dict) -> list[dict]:
    try:
        import pyodbc  # type: ignore
    except ImportError:
        sys.exit("pyodbc is not installed. Run: pip install pyodbc")
    conn = pyodbc.connect(src["connection_string"], readonly=True, timeout=30)
    try:
        cur = conn.cursor()
        cur.execute(src["_sql"])
        names = [d[0] for d in cur.description]
        rows = [dict(zip(names, rec)) for rec in cur.fetchall()]
    finally:
        conn.close()
    return [r for r in (normalise(raw, columns) for raw in rows) if r]


def read_source(cfg: dict) -> list[dict]:
    src = cfg["source"]
    columns = cfg.get("columns", {})
    kind = src.get("type", "csv")
    if kind == "csv":
        rows = read_csv(src, columns)
    elif kind == "odbc":
        src["_sql"] = build_query(src, Path(cfg.get("_base_dir", ".")))
        rows = read_odbc(src, columns)
    else:
        raise ValueError(f"Unknown source type {kind!r}")
    # Never publish an item without a selling price (it would show as Rs 0 in the app).
    # Skipped items are hidden from the app by the "discontinue missing" step.
    if cfg.get("skip_zero_price", True):
        before = len(rows)
        rows = [r for r in rows if r.get("price", 1) and r.get("price", 1) > 0]
        if before != len(rows):
            log.info("Skipped %d items with no selling price", before - len(rows))
    # Last row wins if a code repeats.
    return list({r["code"]: r for r in rows}.values())


# ---------------------------------------------------------------------------
# Writing to Supabase (PostgREST, service role key; stays on this PC only)
# ---------------------------------------------------------------------------
class Supabase:
    def __init__(self, url: str, key: str):
        import requests  # imported here so --dry-run works without it

        self.base = url.rstrip("/") + "/rest/v1"
        self.s = requests.Session()
        self.s.headers.update({
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        })

    def _check(self, r):
        if r.status_code >= 300:
            raise RuntimeError(f"Supabase {r.request.method} {r.url} -> {r.status_code}: {r.text[:500]}")
        return r

    def get_all(self, table: str, params: dict) -> list[dict]:
        out, offset, page = [], 0, 1000
        while True:
            r = self._check(self.s.get(
                f"{self.base}/{table}", params=params,
                headers={"Range-Unit": "items", "Range": f"{offset}-{offset + page - 1}"}))
            chunk = r.json()
            out.extend(chunk)
            if len(chunk) < page:
                return out
            offset += page

    def upsert(self, table: str, rows: list[dict], on_conflict: str, ignore_duplicates=False):
        prefer = "resolution=ignore-duplicates" if ignore_duplicates else "resolution=merge-duplicates"
        for i in range(0, len(rows), BATCH):
            self._check(self.s.post(
                f"{self.base}/{table}", params={"on_conflict": on_conflict},
                data=json.dumps(rows[i:i + BATCH]),
                headers={"Prefer": f"{prefer},return=minimal"}))

    def insert_one(self, table: str, row: dict) -> dict:
        r = self._check(self.s.post(f"{self.base}/{table}", data=json.dumps(row),
                                    headers={"Prefer": "return=representation"}))
        return r.json()[0]

    def patch(self, table: str, params: dict, values: dict, select="id") -> list[dict]:
        r = self._check(self.s.patch(f"{self.base}/{table}", params={**params, "select": select},
                                     data=json.dumps(values), headers={"Prefer": "return=representation"}))
        return r.json()


def sync_once(cfg: dict, dry_run=False) -> None:
    started = datetime.now(timezone.utc)
    started_iso = started.isoformat()
    rows = read_source(cfg)
    log.info("Read %d items from Turnover Center", len(rows))

    if dry_run:
        for r in rows[:20]:
            print(r)
        print(f"... {len(rows)} items total (dry run, nothing uploaded)")
        return

    db = Supabase(cfg["supabase_url"], cfg["service_role_key"])
    run = db.insert_one("sync_runs", {"status": "running"})

    try:
        # 1. Categories: create new Turnover Center groups; never rename existing ones
        #    (the owner may have renamed them in the dashboard).
        groups = sorted({r["group"] for r in rows if r.get("group")})
        if groups:
            db.upsert("categories", [{"external_id": g, "name": g} for g in groups],
                      on_conflict="external_id", ignore_duplicates=True)
        cat_ids = {c["external_id"]: c["id"] for c in
                   db.get_all("categories", {"select": "id,external_id", "external_id": "not.is.null"})}

        existing = {i["external_id"] for i in
                    db.get_all("items", {"select": "external_id", "external_id": "not.is.null"})}

        # 2. Items. Only fields Turnover Center owns are sent, so photos, descriptions,
        #    offers and visibility set in the dashboard are kept.
        present = {f for r in rows for f in r}

        def payload(r: dict, is_new: bool) -> dict:
            p = {
                "external_id": r["code"],
                "name": r["name"],
                "source": "turnover",
                "discontinued": False,
                "synced_at": started_iso,
            }
            for src_field, col in (("barcode", "barcode"), ("brand", "brand"), ("unit", "unit"),
                                   ("mrp", "mrp"), ("price", "price"), ("stock", "stock"), ("gst", "gst_rate")):
                if src_field in present:
                    p[col] = r.get(src_field)
            if "mrp" in p and "price" in p and not p["mrp"]:
                p["mrp"] = p["price"]
            # Category only for new items, so the owner can re-categorise later.
            if is_new and "group" in present:
                p["category_id"] = cat_ids.get(r.get("group"))
            return p

        new_rows = [payload(r, True) for r in rows if r["code"] not in existing]
        old_rows = [payload(r, False) for r in rows if r["code"] in existing]
        if new_rows:
            db.upsert("items", new_rows, on_conflict="external_id")
        if old_rows:
            db.upsert("items", old_rows, on_conflict="external_id")
        log.info("Upserted %d items (%d new)", len(rows), len(new_rows))

        # 3. Items no longer in Turnover Center: hide them (never delete; old orders reference them).
        removed = []
        if cfg.get("discontinue_missing", True) and rows:
            removed = db.patch("items",
                               {"source": "eq.turnover", "discontinued": "eq.false",
                                "synced_at": f"lt.{started_iso}"},
                               {"discontinued": True})
            if removed:
                log.info("Marked %d items discontinued", len(removed))

        db.patch("sync_runs", {"id": f"eq.{run['id']}"}, {
            "status": "ok",
            "finished_at": datetime.now(timezone.utc).isoformat(),
            "items_upserted": len(rows),
            "items_discontinued": len(removed),
            "message": f"{len(new_rows)} new" if new_rows else None,
        })
    except Exception as e:
        db.patch("sync_runs", {"id": f"eq.{run['id']}"}, {
            "status": "error",
            "finished_at": datetime.now(timezone.utc).isoformat(),
            "message": str(e)[:500],
        })
        raise


def main():
    ap = argparse.ArgumentParser(description="Sync Turnover Center items to SAT MART")
    ap.add_argument("--config", default=str(Path(__file__).with_name("config.json")))
    ap.add_argument("--once", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    cfg_path = Path(args.config).resolve()
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    cfg["_base_dir"] = str(cfg_path.parent)
    src = cfg.get("source", {})
    if src.get("type", "csv") == "csv" and not Path(src["path"]).is_absolute():
        src["path"] = str(cfg_path.parent / src["path"])

    if args.once or args.dry_run:
        sync_once(cfg, dry_run=args.dry_run)
        return

    interval = max(1, int(cfg.get("interval_minutes", 5))) * 60
    while True:
        try:
            sync_once(cfg)
        except Exception:
            log.exception("Sync failed; will retry")
        time.sleep(interval)


if __name__ == "__main__":
    main()
