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
  unit, mrp, price, stock, gst, hsn, ecommerce

Options in config.json:
  "include":    which items go to the app (see INCLUDE_RULES), default "all"
  "categorize": true (default) = pick an app category from TOC category, HSN code
                and item name (categories.py); false = use "group" as it is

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
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from categories import categorize

FIELDS = ["code", "name", "barcode", "group", "brand", "unit", "mrp", "price", "stock", "gst",
          "hsn", "ecommerce"]
NUMERIC = {"mrp", "price", "stock", "gst"}
BATCH = 500

log = logging.getLogger("sat-sync")


def is_true(v) -> bool:
    """TOC bit columns arrive as 1/0, True/False or "1"/"0" depending on the export."""
    return str(v).strip().lower() in ("1", "true", "yes", "y", "1.0")


_PRICE_ONLY = re.compile(r"^[\d\s/\-.,₹]*(rs\.?)?[\d\s/\-.,]*$", re.I)
_REPEATED = re.compile(r"^([a-z])\1{2,}$", re.I)


# Loose counter items billed by amount in TOC ("TEA" at Rs 1). They are not
# products a customer can order, so they never go to the app. Extend with
# "skip_names" / "skip_codes" in config.json.
DEFAULT_SKIP_NAMES = {"TEA", "MASALA", "WHEAT", "BISCUIT", "CAKE", "SAT MART 1"}


def _norm_name(name: str) -> str:
    return re.sub(r"\s+", " ", (name or "").strip()).upper()


def skip_rule(cfg: dict):
    """Returns a function telling whether a row is a configured counter item."""
    names = DEFAULT_SKIP_NAMES | {_norm_name(n) for n in cfg.get("skip_names", [])}
    codes = {str(c).strip() for c in cfg.get("skip_codes", [])}
    return lambda r: _norm_name(r.get("name", "")) in names or str(r.get("code", "")).strip() in codes


def is_placeholder_name(name: str) -> bool:
    """Billing shortcuts and test rows in TOC, e.g. "10/-", "100/-", "XXXX", "AAA"."""
    n = (name or "").strip()
    return not n or bool(_PRICE_ONLY.match(n)) or bool(_REPEATED.match(n))


# Database limits: price/mrp numeric(10,2) -> below 10^8; stock numeric(12,3) -> below 10^9.
MAX_PRICE = 99_999_999.0
MAX_STOCK = 999_999_999.0
# An MRP this many times the selling price is a typing mistake in TOC (usually a
# barcode or HSN code typed into the MRP box). Real MRPs are never 10x the sale rate.
MRP_SANITY_FACTOR = 10


# A recovered MRP must be at least the selling price and at most this many times it.
MRP_RECOVER_FACTOR = 3


def recover_mrp(price, bad_mrp) -> float | None:
    """Real MRP hidden in a mistyped one, or None if it can't be worked out.

    In TOC the usual mistake is extra digits typed after the MRP (often the
    start of a barcode): "10/-" items show 1089, Aashirvaad 10kg shows 542895.
    We take the shortest leading part of the number that lies between the
    selling price and 3x the selling price: 1089 -> 10, 542895 -> 542.
    """
    if not price or price <= 0 or bad_mrp is None or bad_mrp <= 0:
        return None
    digits = str(int(round(bad_mrp)))
    for n in range(1, len(digits)):
        v = float(digits[:n])
        if price <= v <= price * MRP_RECOVER_FACTOR:
            return v
    return None


def sanitize(rows: list[dict]) -> tuple[list[dict], list[dict]]:
    """Repairs impossible numbers instead of failing the whole sync.

    - price impossible        -> item skipped (we can't guess a selling price)
    - MRP impossible / > 10x  -> real MRP recovered from the digits if possible,
                                 else MRP = selling price (no fake "99% OFF")
    - stock impossible        -> 0 (shown as out of stock)
    Returns the kept rows and one note per repaired item (for the log and the
    fix_in_toc.csv report): {code, name, problem, toc_value, app_value, text}.
    """
    kept, notes = [], []

    def note(r, problem, toc_value, app_value, text):
        notes.append({"code": r["code"], "name": r["name"], "problem": problem,
                      "toc_value": toc_value, "app_value": app_value,
                      "text": f'{r["code"]} {r["name"]}: {text}'})

    for r in rows:
        price = r.get("price")
        if price is not None and (price > MAX_PRICE or price < 0):
            note(r, "Price wrong", f"{price:.0f}", "item skipped", f"price {price:.0f} is not possible, item skipped")
            continue
        mrp = r.get("mrp")
        if mrp is not None and (mrp > MAX_PRICE or mrp < 0 or
                                (price and mrp > price * MRP_SANITY_FACTOR)):
            real = recover_mrp(price, mrp)
            if real is not None:
                note(r, "MRP wrong", f"{mrp:.0f}", f"{real:g}",
                     f"MRP {mrp:.0f} looks wrong, using {real:g} (worked out from the digits)")
                r["mrp"] = real
            else:
                note(r, "MRP wrong", f"{mrp:.0f}", f"{price or 0:g}",
                     f"MRP {mrp:.0f} looks wrong, using selling price {price or 0:g}")
                r["mrp"] = price or 0.0
        stock = r.get("stock")
        if stock is not None and abs(stock) > MAX_STOCK:
            note(r, "Stock wrong", f"{stock:.0f}", "0", f"stock {stock:.0f} is not possible, set to 0")
            r["stock"] = 0.0
        kept.append(r)
    return kept, notes


def write_fix_report(notes: list[dict], path: Path) -> None:
    """CSV for the shop: which items to correct in Turnover Center."""
    with path.open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["TOC item no", "item name", "problem", "value in TOC", "app uses"])
        for n in notes:
            w.writerow([n["code"], n["name"], n["problem"], n["toc_value"], n["app_value"]])


def _in_stock(r: dict) -> bool:
    # A source without a stock column can't be filtered on stock: keep the item.
    return "stock" not in r or r["stock"] > 0


# Which items are published to the app. Items left out are hidden by the
# "discontinue missing" step and come back automatically when they qualify again.
INCLUDE_RULES = {
    "all": lambda r: True,
    "in_stock": _in_stock,
    "ecommerce": lambda r: is_true(r.get("ecommerce")),
    "in_stock_or_ecommerce": lambda r: _in_stock(r) or is_true(r.get("ecommerce")),
}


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
    category_sql = TOC_CATEGORY_SOURCES.get(src.get("category_from", "auto"))
    if category_sql is None:
        raise ValueError(f"category_from must be one of {sorted(TOC_CATEGORY_SOURCES)}")
    return (query.replace("{PROFILE_ID}", str(profile))
                 .replace("{ECOMMERCE_FILTER}", ecommerce)
                 .replace("{CATEGORY_EXPR}", category_sql))


# Which TOC grouping becomes the app's category (fixed SQL, never taken from user input).
# ItemMaster.Category is text, so TRY_CAST keeps a non-numeric value from breaking the query.
# "NA" is TOC's placeholder drug group and is treated as no group.
_TOC_CATEGORY = "(SELECT TOP 1 ca.Data FROM dbo.GlobalVals ca WHERE ca.SrNo = TRY_CAST(im.Category AS int) AND ca.DataCode = 115)"
_TOC_GENERIC = "(SELECT TOP 1 NULLIF(g.CompanyName, 'NA') FROM dbo.Generic g WHERE g.SRNO = im.DrugGroup)"
TOC_CATEGORY_SOURCES = {
    "auto": f"COALESCE({_TOC_CATEGORY}, {_TOC_GENERIC})",
    "category": _TOC_CATEGORY,
    "generic": _TOC_GENERIC,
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
    before = len(rows)
    rows = [r for r in rows if not is_placeholder_name(r["name"])]
    if before != len(rows):
        log.info("Skipped %d placeholder items (e.g. \"10/-\", \"XXXX\")", before - len(rows))
    is_counter_item = skip_rule(cfg)
    before = len(rows)
    rows = [r for r in rows if not is_counter_item(r)]
    if before != len(rows):
        log.info("Skipped %d loose counter items (skip_names / skip_codes)", before - len(rows))
    rows, notes = sanitize(rows)
    cfg["_fixed_count"] = len(notes)
    report = cfg.get("fix_report", "fix_in_toc.csv")
    if notes:
        log.warning("Fixed %d items with wrong MRP/stock in Turnover Center", len(notes))
        # Full list goes to the report file; the console shows a few examples
        # (all of them with --verbose).
        shown = notes if cfg.get("_verbose") else notes[:5]
        for n in shown:
            log.warning("  %s", n["text"])
        if len(shown) < len(notes):
            log.warning("  ... and %d more", len(notes) - len(shown))
        if report:
            report_path = Path(report)
            if not report_path.is_absolute():
                report_path = Path(cfg.get("_base_dir", ".")) / report_path
            write_fix_report(notes, report_path)
            log.warning("List saved to %s", report_path)
    include = cfg.get("include", "all")
    rule = INCLUDE_RULES.get(include)
    if rule is None:
        raise ValueError(f"include must be one of {sorted(INCLUDE_RULES)}")
    before = len(rows)
    rows = [r for r in rows if rule(r)]
    if before != len(rows):
        log.info("Left out %d items (include = %s)", before - len(rows), include)
    if cfg.get("categorize", True):
        for r in rows:
            r["group"] = categorize(r["name"], r.get("hsn"), r.get("group"))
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


def print_dry_run(rows: list[dict], csv_out: str | None = None) -> None:
    """Shows what a sync would upload, without connecting to Supabase."""
    from collections import Counter
    for r in rows[:20]:
        print(r)
    print(f"... {len(rows)} items total (dry run, nothing uploaded)\n")
    with_barcode = sum(1 for r in rows if r.get("barcode"))
    in_stock = sum(1 for r in rows if r.get("stock", 0) > 0)
    print(f"With barcode: {with_barcode}   In stock: {in_stock}")
    print("Items per category:")
    for name, n in Counter(r.get("group") or "(none)" for r in rows).most_common():
        print(f"  {n:6d}  {name}")
    if csv_out:
        # Full list for checking in Excel: item, category, price, stock.
        with open(csv_out, "w", newline="", encoding="utf-8-sig") as f:
            w = csv.writer(f)
            w.writerow(["code", "name", "category", "hsn", "price", "mrp", "stock", "barcode"])
            for r in sorted(rows, key=lambda r: (r.get("group") or "", r["name"])):
                w.writerow([r["code"], r["name"], r.get("group"), r.get("hsn"), r.get("price"),
                            r.get("mrp"), r.get("stock"), r.get("barcode")])
        print(f"\nFull list written to {csv_out}")


def sync_once(cfg: dict, dry_run=False) -> None:
    started = datetime.now(timezone.utc)
    started_iso = started.isoformat()
    rows = read_source(cfg)
    log.info("Read %d items from Turnover Center", len(rows))

    if dry_run:
        print_dry_run(rows, cfg.get("dry_run_csv"))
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
            "message": "; ".join(m for m in (
                f"{len(new_rows)} new" if new_rows else None,
                f"{cfg.get('_fixed_count')} items had wrong MRP/stock in TOC" if cfg.get("_fixed_count") else None,
            ) if m) or None,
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
    ap.add_argument("--verbose", action="store_true", help="list every repaired item on screen")
    ap.add_argument("--log-file", metavar="FILE",
                    help="also write the log to FILE (kept small: 5 files of 1 MB)")
    ap.add_argument("--dry-run-csv", metavar="FILE",
                    help="with --dry-run: also write every item and its category to FILE")
    args = ap.parse_args()

    handlers: list[logging.Handler] = [logging.StreamHandler()]
    if args.log_file:
        from logging.handlers import RotatingFileHandler
        Path(args.log_file).parent.mkdir(parents=True, exist_ok=True)
        handlers.append(RotatingFileHandler(args.log_file, maxBytes=1_000_000, backupCount=4,
                                            encoding="utf-8"))
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s",
                        handlers=handlers)
    cfg_path = Path(args.config).resolve()
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    cfg["_base_dir"] = str(cfg_path.parent)
    cfg["_verbose"] = args.verbose
    if args.dry_run_csv:
        cfg["dry_run_csv"] = args.dry_run_csv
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
