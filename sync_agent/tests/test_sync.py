"""Unit tests for sync.py. Run from sync_agent/:  python3 -m unittest discover -s tests -v

No network, database or Turnover Center needed: Supabase is replaced by a fake.
"""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import sync  # noqa: E402


class ToNumber(unittest.TestCase):
    def test_numbers(self):
        self.assertEqual(sync.to_number(5), 5.0)
        self.assertEqual(sync.to_number(5.5), 5.5)

    def test_strings_with_symbols(self):
        self.assertEqual(sync.to_number(" 1,234.50 "), 1234.5)
        self.assertEqual(sync.to_number("₹99"), 99.0)

    def test_blank_none_and_junk_are_zero(self):
        for v in (None, "", "   ", "abc", "1.2.3"):
            self.assertEqual(sync.to_number(v), 0.0, v)

    def test_negative(self):
        self.assertEqual(sync.to_number("-3"), -3.0)

    def test_decimal_type(self):
        from decimal import Decimal
        self.assertEqual(sync.to_number(Decimal("12.50")), 12.5)


class IsTrue(unittest.TestCase):
    def test_values(self):
        for v in (1, "1", True, "True", "yes", "Y", "1.0", " 1 "):
            self.assertTrue(sync.is_true(v), repr(v))
        for v in (0, "0", False, "False", None, "", "no", "2"):
            self.assertFalse(sync.is_true(v), repr(v))


class PlaceholderNames(unittest.TestCase):
    def test_placeholders(self):
        for n in ("10/-", "100/-", " 50/- ", "Rs 20", "XXXX", "AAA", "", "  ", "5.00"):
            self.assertTrue(sync.is_placeholder_name(n), repr(n))

    def test_real_items(self):
        for n in ("5 STAR 20/-", "A HING 10/-", "TATA SALT 1KG", "AA BATTERY", "7UP 250ML",
                  "BALAJI RATLAMI 10/-"):
            self.assertFalse(sync.is_placeholder_name(n), repr(n))


class Sanitize(unittest.TestCase):
    def row(self, **kw):
        return {"code": "1", "name": "A", **kw}

    def test_good_rows_untouched(self):
        rows, notes = sync.sanitize([self.row(price=275.0, mrp=305.0, stock=3.0)])
        self.assertEqual(rows[0]["mrp"], 305.0)
        self.assertEqual(notes, [])

    def test_barcode_after_mrp_is_recovered(self):
        rows, notes = sync.sanitize([self.row(price=540.0, mrp=735510000000000.0)])
        self.assertEqual(rows[0]["mrp"], 735.0)
        self.assertEqual(notes[0]["problem"], "MRP wrong")
        self.assertEqual(notes[0]["app_value"], "735")
        self.assertIn("worked out", notes[0]["text"])

    def test_mrp_that_fits_but_is_absurd_is_recovered(self):
        rows, _ = sync.sanitize([self.row(price=65.0, mrp=7589018.0)])
        self.assertEqual(rows[0]["mrp"], 75.0)

    def test_unrecoverable_mrp_falls_back_to_price(self):
        rows, notes = sync.sanitize([self.row(price=34.0, mrp=1200.0)])
        self.assertEqual(rows[0]["mrp"], 34.0)
        self.assertIn("selling price", notes[0]["text"])

    def test_mrp_exactly_ten_times_is_allowed(self):
        rows, notes = sync.sanitize([self.row(price=10.0, mrp=100.0)])
        self.assertEqual(rows[0]["mrp"], 100.0)
        self.assertEqual(notes, [])

    def test_negative_mrp(self):
        rows, _ = sync.sanitize([self.row(price=10.0, mrp=-5.0)])
        self.assertEqual(rows[0]["mrp"], 10.0)

    def test_big_mrp_with_zero_price(self):
        rows, _ = sync.sanitize([self.row(price=0.0, mrp=1e12)])
        self.assertEqual(rows[0]["mrp"], 0.0)

    def test_impossible_price_skips_item(self):
        rows, notes = sync.sanitize([self.row(price=1e9, mrp=1e9), self.row(code="2", price=5.0)])
        self.assertEqual([r["code"] for r in rows], ["2"])
        self.assertIn("skipped", notes[0]["text"])

    def test_impossible_stock_becomes_zero(self):
        rows, notes = sync.sanitize([self.row(price=5.0, stock=17802524030267.0)])
        self.assertEqual(rows[0]["stock"], 0.0)
        self.assertIn("stock", notes[0]["text"])

    def test_large_but_real_stock_kept(self):
        rows, notes = sync.sanitize([self.row(price=5.0, stock=-20.0), self.row(code="2", price=1.0, stock=50000.0)])
        self.assertEqual([r["stock"] for r in rows], [-20.0, 50000.0])
        self.assertEqual(notes, [])

    def test_missing_numbers_are_fine(self):
        rows, notes = sync.sanitize([self.row()])
        self.assertEqual(len(rows), 1)
        self.assertEqual(notes, [])


class RecoverMrp(unittest.TestCase):
    # (selling price, MRP typed in TOC, expected MRP) - all from the real export
    CASES = [
        (10, 1089, 10), (10, 1090, 10), (20, 20890, 20), (30, 30901, 30),
        (60, 6001, 60), (470, 542895, 542), (950, 120089, 1200), (50, 508, 50),
        (40, 5533, 55), (5, 58, 5), (14, 168902, 16), (249, 28906, 289),
        (1075, 137508, 1375), (29.55, 308, 30), (20, 2036620, 20), (440, 79960, 799),
        (65, 7589018, 75), (540, 735510000000000, 735),
    ]

    def test_real_cases(self):
        for price, bad, want in self.CASES:
            self.assertEqual(sync.recover_mrp(price, bad), want, f"{price} / {bad}")

    def test_never_below_price_or_above_three_times(self):
        for price, bad, _ in self.CASES:
            v = sync.recover_mrp(price, bad)
            self.assertGreaterEqual(v, price)
            self.assertLessEqual(v, price * 3)

    def test_no_sensible_prefix(self):
        self.assertIsNone(sync.recover_mrp(34, 1200))      # 1, 12, 120: none in 34..102
        self.assertIsNone(sync.recover_mrp(30859, 2.35891e15))

    def test_bad_inputs(self):
        for price, bad in [(0, 1089), (None, 1089), (-5, 1089), (10, None), (10, 0), (10, -1089)]:
            self.assertIsNone(sync.recover_mrp(price, bad), f"{price} / {bad}")

    def test_whole_number_is_never_returned(self):
        # Only a shorter leading part counts; the full (wrong) number is never used.
        self.assertIsNone(sync.recover_mrp(100, 250))


class FixReport(unittest.TestCase):
    def test_report_columns(self):
        _, notes = sync.sanitize([
            {"code": "1", "name": "KIT KAT 10/-", "price": 10.0, "mrp": 1090.0},
            {"code": "2", "name": "NESCAFE", "price": 5.0, "stock": 1.7e13},
        ])
        path = Path(tempfile.mkdtemp()) / "fix.csv"
        sync.write_fix_report(notes, path)
        import csv as _csv
        with path.open(encoding="utf-8-sig") as f:
            rows = list(_csv.reader(f))
        self.assertEqual(rows[0], ["TOC item no", "item name", "problem", "value in TOC", "app uses"])
        self.assertEqual(rows[1], ["1", "KIT KAT 10/-", "MRP wrong", "1090", "10"])
        self.assertEqual(rows[2][2:], ["Stock wrong", "17000000000000", "0"])

    def test_read_source_writes_report_next_to_config(self):
        base = Path(tempfile.mkdtemp())
        orig = sync.read_csv
        sync.read_csv = lambda src, cols: [{"code": "1", "name": "KIT KAT", "price": 10.0, "mrp": 1090.0}]
        try:
            sync.read_source({"source": {"type": "csv", "path": "x"}, "_base_dir": str(base)})
        finally:
            sync.read_csv = orig
        self.assertTrue((base / "fix_in_toc.csv").exists())

    def test_no_report_when_nothing_fixed(self):
        base = Path(tempfile.mkdtemp())
        orig = sync.read_csv
        sync.read_csv = lambda src, cols: [{"code": "1", "name": "A", "price": 10.0, "mrp": 12.0}]
        try:
            sync.read_source({"source": {"type": "csv", "path": "x"}, "_base_dir": str(base)})
        finally:
            sync.read_csv = orig
        self.assertFalse((base / "fix_in_toc.csv").exists())


class CounterItems(unittest.TestCase):
    def test_default_loose_items(self):
        rule = sync.skip_rule({})
        for n in ("TEA", "tea", " Masala ", "WHEAT", "BISCUIT", "CAKE", "SAT MART 1", "SAT  MART 1"):
            self.assertTrue(rule({"code": "1", "name": n}), n)

    def test_real_products_are_kept(self):
        rule = sync.skip_rule({})
        for n in ("TATA TEA 500GM", "TEA MASALA 50GM", "PARLE BISCUIT", "SAT MART DABUR AMLA 275ML", "CAKE RUSK"):
            self.assertFalse(rule({"code": "1", "name": n}), n)

    def test_config_adds_names_and_codes(self):
        rule = sync.skip_rule({"skip_names": ["loose sugar"], "skip_codes": [31588, " 999 "]})
        self.assertTrue(rule({"code": "5", "name": "LOOSE  SUGAR"}))
        self.assertTrue(rule({"code": "31588", "name": "anything"}))
        self.assertTrue(rule({"code": "999", "name": "x"}))
        self.assertTrue(rule({"code": "5", "name": "TEA"}), "defaults still apply")
        self.assertFalse(rule({"code": "5", "name": "SUGAR 1KG"}))


class ShortOutput(unittest.TestCase):
    def run_read(self, n_bad, verbose=False):
        orig = sync.read_csv
        sync.read_csv = lambda src, cols: [
            {"code": str(i), "name": f"ITEM {i}", "price": 10.0, "mrp": 1089.0} for i in range(n_bad)]
        try:
            with self.assertLogs("sat-sync", level="WARNING") as cm:
                sync.read_source({"source": {"type": "csv", "path": "x"}, "fix_report": None,
                                  "_verbose": verbose})
        finally:
            sync.read_csv = orig
        return cm.output

    def test_few_lines_by_default(self):
        out = self.run_read(40)
        self.assertLessEqual(len(out), 7)
        self.assertTrue(any("and 35 more" in l for l in out))

    def test_verbose_lists_everything(self):
        self.assertEqual(len(self.run_read(12, verbose=True)), 13)


class Clean(unittest.TestCase):
    def test_trims(self):
        self.assertEqual(sync.clean("  Atta "), "Atta")

    def test_blank_is_none(self):
        self.assertIsNone(sync.clean("   "))
        self.assertIsNone(sync.clean(""))
        self.assertIsNone(sync.clean(None))

    def test_non_strings(self):
        self.assertEqual(sync.clean(1001), "1001")


class Normalise(unittest.TestCase):
    COLS = {"code": "Item Code", "name": "Item Name", "price": "Sale Rate", "stock": "Stock"}

    def test_maps_columns(self):
        r = sync.normalise({"Item Code": "TC-1", "Item Name": " Atta ", "Sale Rate": "275", "Stock": "3"}, self.COLS)
        self.assertEqual(r, {"code": "TC-1", "name": "Atta", "price": 275.0, "stock": 3.0})

    def test_missing_code_or_name_skips_row(self):
        self.assertIsNone(sync.normalise({"Item Code": "", "Item Name": "Atta"}, self.COLS))
        self.assertIsNone(sync.normalise({"Item Code": "TC-1", "Item Name": "  "}, self.COLS))
        self.assertIsNone(sync.normalise({}, self.COLS))

    def test_unmapped_fields_default_to_same_name(self):
        r = sync.normalise({"code": "1", "name": "A", "mrp": "10"}, {})
        self.assertEqual(r["mrp"], 10.0)

    def test_absent_columns_are_left_out_not_zeroed(self):
        # Important: a missing "stock" column must not set stock to 0 in the app.
        r = sync.normalise({"Item Code": "1", "Item Name": "A"}, self.COLS)
        self.assertNotIn("stock", r)
        self.assertNotIn("price", r)

    def test_column_mapped_to_none_is_ignored(self):
        r = sync.normalise({"code": "1", "name": "A", "brand": "X"}, {"brand": None})
        self.assertNotIn("brand", r)


class ReadCsv(unittest.TestCase):
    def write(self, text: str, encoding="utf-8") -> Path:
        f = tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, encoding=encoding, newline="")
        f.write(text)
        f.close()
        self.addCleanup(Path(f.name).unlink)
        return Path(f.name)

    def test_reads_sample_with_bom(self):
        p = self.write("﻿Item Code,Item Name,Sale Rate\nTC-1,Atta,275\n,No code,1\nTC-2,,5\n")
        rows = sync.read_csv({"path": str(p)}, {"code": "Item Code", "name": "Item Name", "price": "Sale Rate"})
        self.assertEqual(rows, [{"code": "TC-1", "name": "Atta", "price": 275.0}])

    def test_semicolon_delimiter(self):
        p = self.write("code;name;price\n1;A;10\n")
        rows = sync.read_csv({"path": str(p), "delimiter": ";"}, {})
        self.assertEqual(rows[0]["price"], 10.0)

    def test_quoted_commas(self):
        p = self.write('code,name,price\n1,"Biscuits, Cream",10\n')
        self.assertEqual(sync.read_csv({"path": str(p)}, {})[0]["name"], "Biscuits, Cream")

    def test_bundled_sample_file(self):
        cfg_cols = {"code": "Item Code", "name": "Item Name", "barcode": "Barcode", "group": "Group",
                    "brand": "Brand", "unit": "Pack", "mrp": "MRP", "price": "Sale Rate",
                    "stock": "Stock", "gst": "GST %"}
        rows = sync.read_csv({"path": str(Path(sync.__file__).with_name("sample_items.csv"))}, cfg_cols)
        self.assertGreater(len(rows), 0)
        self.assertTrue(all(r["code"] and r["name"] for r in rows))


class BuildQuery(unittest.TestCase):
    BASE = "SELECT {CATEGORY_EXPR} WHERE p = {PROFILE_ID} {ECOMMERCE_FILTER}"

    def test_fills_placeholders(self):
        q = sync.build_query({"query": self.BASE, "profile_id": 1317}, Path("."))
        self.assertIn("p = 1317", q)
        self.assertNotIn("{", q)

    def test_default_category_is_category_then_drug_group(self):
        q = sync.build_query({"query": self.BASE}, Path("."))
        self.assertIn("COALESCE(", q)
        self.assertLess(q.index("GlobalVals"), q.index("dbo.Generic"))
        self.assertIn("NULLIF(g.CompanyName, 'NA')", q)

    def test_category_text_is_cast_safely(self):
        q = sync.build_query({"query": self.BASE, "category_from": "category"}, Path("."))
        self.assertIn("TRY_CAST(im.Category AS int)", q)

    def test_generic_only(self):
        q = sync.build_query({"query": self.BASE, "category_from": "generic"}, Path("."))
        self.assertIn("dbo.Generic", q)
        self.assertNotIn("GlobalVals", q)

    def test_ecommerce_filter(self):
        q = sync.build_query({"query": self.BASE, "ecommerce_only": True}, Path("."))
        self.assertIn("IsEcommerce = 1", q)

    def test_category_source(self):
        q = sync.build_query({"query": self.BASE, "category_from": "category"}, Path("."))
        self.assertIn("GlobalVals", q)

    def test_bad_category_source(self):
        with self.assertRaises(ValueError):
            sync.build_query({"query": self.BASE, "category_from": "x; DROP TABLE"}, Path("."))

    def test_profile_id_must_be_a_number(self):
        with self.assertRaises(ValueError):
            sync.build_query({"query": self.BASE, "profile_id": "1; DROP TABLE x"}, Path("."))

    def test_default_profile(self):
        self.assertIn("p = 1", sync.build_query({"query": self.BASE}, Path(".")))

    def test_query_file_relative_to_config(self):
        q = sync.build_query({"query_file": "toc/toc_items.sql", "profile_id": 7},
                             Path(sync.__file__).parent)
        self.assertIn("im.ProfileId = 7", q)
        self.assertIn("dbo.ItemCmpBar", q)
        self.assertNotIn("{", q)


class ReadSource(unittest.TestCase):
    SRC = {"type": "csv", "path": "x"}

    def cfg(self, **extra):
        return {"source": self.SRC, "categorize": False, "fix_report": None, **extra}

    def test_counter_items_skipped(self):
        self.rows = [{"code": "1", "name": "TEA", "price": 1.0},
                     {"code": "2", "name": "TATA TEA 250GM", "price": 120.0}]
        self.assertEqual([r["code"] for r in sync.read_source(self.cfg())], ["2"])

    def setUp(self):
        self.rows = []
        self._orig = sync.read_csv
        sync.read_csv = lambda src, cols: list(self.rows)

    def tearDown(self):
        sync.read_csv = self._orig

    def test_zero_price_items_skipped_by_default(self):
        self.rows = [{"code": "1", "name": "A", "price": 0.0}, {"code": "2", "name": "B", "price": 5.0}]
        out = sync.read_source(self.cfg())
        self.assertEqual([r["code"] for r in out], ["2"])

    def test_negative_price_skipped(self):
        self.rows = [{"code": "1", "name": "A", "price": -1.0}]
        self.assertEqual(sync.read_source(self.cfg()), [])

    def test_zero_price_kept_when_disabled(self):
        self.rows = [{"code": "1", "name": "A", "price": 0.0}]
        out = sync.read_source(self.cfg(skip_zero_price=False))
        self.assertEqual(len(out), 1)

    def test_rows_without_price_column_are_kept(self):
        self.rows = [{"code": "1", "name": "A"}]
        self.assertEqual(len(sync.read_source(self.cfg())), 1)

    def test_duplicate_codes_last_wins(self):
        self.rows = [{"code": "1", "name": "Old", "price": 1.0}, {"code": "1", "name": "New", "price": 2.0}]
        out = sync.read_source(self.cfg())
        self.assertEqual(out, [{"code": "1", "name": "New", "price": 2.0}])

    def test_placeholder_items_skipped(self):
        self.rows = [{"code": "1", "name": "10/-", "price": 10.0},
                     {"code": "2", "name": "XXXX", "price": 1.0},
                     {"code": "3", "name": "5 STAR 20/-", "price": 20.0}]
        self.assertEqual([r["code"] for r in sync.read_source(self.cfg())], ["3"])

    def test_include_all_is_default(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0, "stock": 0.0}]
        self.assertEqual(len(sync.read_source(self.cfg())), 1)

    def test_include_in_stock(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0, "stock": 0.0},
                     {"code": "2", "name": "B", "price": 5.0, "stock": -3.0},
                     {"code": "3", "name": "C", "price": 5.0, "stock": 0.5}]
        out = sync.read_source(self.cfg(include="in_stock"))
        self.assertEqual([r["code"] for r in out], ["3"])

    def test_include_in_stock_without_stock_column_keeps_items(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        self.assertEqual(len(sync.read_source(self.cfg(include="in_stock"))), 1)

    def test_include_ecommerce_flag_formats(self):
        self.rows = [{"code": str(i), "name": "A", "price": 5.0, "stock": 0.0, "ecommerce": v}
                     for i, v in enumerate(["1", "True", "true", "0", "False", None, "", "1.0"])]
        out = sync.read_source(self.cfg(include="ecommerce"))
        self.assertEqual(sorted(r["code"] for r in out), ["0", "1", "2", "7"])

    def test_include_in_stock_or_ecommerce(self):
        self.rows = [{"code": "dead", "name": "A", "price": 5.0, "stock": 0.0, "ecommerce": "0"},
                     {"code": "live", "name": "B", "price": 5.0, "stock": 4.0, "ecommerce": "0"},
                     {"code": "picked", "name": "C", "price": 5.0, "stock": 0.0, "ecommerce": "1"}]
        out = sync.read_source(self.cfg(include="in_stock_or_ecommerce"))
        self.assertEqual(sorted(r["code"] for r in out), ["live", "picked"])

    def test_unknown_include_value(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        with self.assertRaises(ValueError):
            sync.read_source(self.cfg(include="everything"))

    def test_categorize_on_by_default(self):
        self.rows = [{"code": "1", "name": "TOOR DAL 1KG", "price": 5.0, "hsn": "00", "group": None},
                     {"code": "2", "name": "X", "price": 5.0, "hsn": "09021010", "group": None},
                     {"code": "3", "name": "X", "price": 5.0, "hsn": "00", "group": "PERSONAL CARE"},
                     {"code": "4", "name": "ZQ 123", "price": 5.0}]
        out = {r["code"]: r["group"] for r in sync.read_source({"source": self.SRC})}
        self.assertEqual(out, {"1": "Atta, Rice & Dal", "2": "Tea & Coffee",
                               "3": "Personal Care", "4": "Others"})

    def test_categorize_off_keeps_group(self):
        self.rows = [{"code": "1", "name": "TOOR DAL", "price": 5.0, "group": "GRP-KIRANA"}]
        self.assertEqual(sync.read_source(self.cfg())[0]["group"], "GRP-KIRANA")

    def test_filter_runs_before_dedupe_and_categorize(self):
        self.rows = [{"code": "1", "name": "OLD", "price": 5.0, "stock": 3.0},
                     {"code": "1", "name": "NEW", "price": 5.0, "stock": 0.0}]
        out = sync.read_source(self.cfg(include="in_stock"))
        self.assertEqual([r["name"] for r in out], ["OLD"])

    def test_unknown_source_type(self):
        with self.assertRaises(ValueError):
            sync.read_source({"source": {"type": "ftp"}})


class FakeSupabase:
    """Records calls; behaves like the small part of PostgREST sync.py uses."""

    instances: list["FakeSupabase"] = []

    def __init__(self, url, key, existing=(), categories=(), fail_on=None):
        self.calls = []
        self.existing = list(existing)
        self.categories = {c: f"cat-{c}" for c in categories}
        self.fail_on = fail_on
        FakeSupabase.instances.append(self)

    def insert_one(self, table, row):
        self.calls.append(("insert_one", table, row))
        return {"id": "run-1"}

    def upsert(self, table, rows, on_conflict, ignore_duplicates=False):
        if self.fail_on == table:
            raise RuntimeError("Supabase POST -> 500: secret detail")
        self.calls.append(("upsert", table, rows, on_conflict, ignore_duplicates))
        if table == "categories":
            for r in rows:
                self.categories.setdefault(r["external_id"], f"cat-{r['external_id']}")

    def get_all(self, table, params):
        if table == "categories":
            return [{"id": v, "external_id": k} for k, v in self.categories.items()]
        if table == "items":
            return [{"external_id": e} for e in self.existing]
        return []

    def patch(self, table, params, values, select="id"):
        self.calls.append(("patch", table, params, values))
        if table == "items":
            return [{"id": "gone-1"}]
        return []

    def upserts(self, table):
        return [c for c in self.calls if c[0] == "upsert" and c[1] == table]

    def run_update(self):
        return [c for c in self.calls if c[0] == "patch" and c[1] == "sync_runs"][-1][3]


class SyncOnce(unittest.TestCase):
    def setUp(self):
        FakeSupabase.instances.clear()
        self._orig_db, self._orig_read = sync.Supabase, sync.read_source
        self.rows = []
        sync.read_source = lambda cfg: list(self.rows)
        self.db_kwargs = {}
        sync.Supabase = lambda url, key: FakeSupabase(url, key, **self.db_kwargs)

    def tearDown(self):
        sync.Supabase, sync.read_source = self._orig_db, self._orig_read

    def run_sync(self, **cfg):
        sync.sync_once({"supabase_url": "u", "service_role_key": "k", **cfg})
        return FakeSupabase.instances[-1]

    def test_dry_run_never_connects(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        sync.sync_once({"supabase_url": "u", "service_role_key": "k"}, dry_run=True)
        self.assertEqual(FakeSupabase.instances, [])

    def test_dry_run_summary_and_csv(self):
        import io, contextlib, csv as _csv
        self.rows = [{"code": "1", "name": "TOOR DAL", "price": 5.0, "stock": 2.0,
                      "group": "Atta, Rice & Dal", "barcode": "890"},
                     {"code": "2", "name": "X", "price": 1.0, "stock": 0.0, "group": "Others"}]
        out_csv = Path(tempfile.mkdtemp()) / "preview.csv"
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            sync.sync_once({"supabase_url": "u", "service_role_key": "k",
                            "dry_run_csv": str(out_csv)}, dry_run=True)
        text = buf.getvalue()
        self.assertIn("With barcode: 1   In stock: 1", text)
        self.assertIn("Atta, Rice & Dal", text)
        with out_csv.open(encoding="utf-8-sig") as f:
            rows = list(_csv.DictReader(f))
        self.assertEqual([r["category"] for r in rows], ["Atta, Rice & Dal", "Others"])
        self.assertEqual(FakeSupabase.instances, [])

    def test_new_item_gets_category_existing_item_does_not(self):
        self.db_kwargs = {"existing": ["2"]}
        self.rows = [
            {"code": "1", "name": "New", "group": "Kirana", "price": 10.0, "mrp": 12.0, "stock": 3.0},
            {"code": "2", "name": "Old", "group": "Dairy", "price": 20.0, "mrp": 20.0, "stock": 1.0},
        ]
        db = self.run_sync()
        items = [r for c in db.upserts("items") for r in c[2]]
        new = next(r for r in items if r["external_id"] == "1")
        old = next(r for r in items if r["external_id"] == "2")
        self.assertEqual(new["category_id"], "cat-Kirana")
        self.assertNotIn("category_id", old, "owner may have re-categorised it")

    def test_categories_created_without_renaming(self):
        self.rows = [{"code": "1", "name": "A", "group": "Kirana", "price": 1.0}]
        db = self.run_sync()
        cat_call = db.upserts("categories")[0]
        self.assertEqual(cat_call[2], [{"external_id": "Kirana", "name": "Kirana"}])
        self.assertTrue(cat_call[4], "ignore_duplicates keeps owner's names")

    def test_no_groups_no_category_upsert(self):
        self.rows = [{"code": "1", "name": "A", "price": 1.0}]
        self.assertEqual(self.run_sync().upserts("categories"), [])

    def test_hsn_and_ecommerce_are_not_sent_to_supabase(self):
        self.rows = [{"code": "1", "name": "A", "price": 1.0, "hsn": "1006", "ecommerce": "1"}]
        item = self.run_sync().upserts("items")[0][2][0]
        self.assertNotIn("hsn", item)
        self.assertNotIn("ecommerce", item)

    def test_dashboard_fields_never_sent(self):
        self.rows = [{"code": "1", "name": "A", "price": 1.0}]
        item = self.run_sync().upserts("items")[0][2][0]
        for owned_by_dashboard in ("image_url", "description", "is_featured", "is_active"):
            self.assertNotIn(owned_by_dashboard, item)
        self.assertEqual(item["source"], "turnover")
        self.assertFalse(item["discontinued"])

    def test_missing_mrp_falls_back_to_price(self):
        self.rows = [{"code": "1", "name": "A", "price": 50.0, "mrp": 0.0}]
        item = self.run_sync().upserts("items")[0][2][0]
        self.assertEqual(item["mrp"], 50.0)

    def test_fields_not_in_source_are_not_overwritten(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        item = self.run_sync().upserts("items")[0][2][0]
        for f in ("stock", "barcode", "brand", "unit", "gst_rate"):
            self.assertNotIn(f, item)

    def test_gst_maps_to_gst_rate(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0, "gst": 18.0}]
        self.assertEqual(self.run_sync().upserts("items")[0][2][0]["gst_rate"], 18.0)

    def test_missing_items_discontinued(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        db = self.run_sync()
        patch = next(c for c in db.calls if c[0] == "patch" and c[1] == "items")
        self.assertEqual(patch[2]["source"], "eq.turnover")
        self.assertTrue(patch[2]["synced_at"].startswith("lt."))
        self.assertEqual(patch[3], {"discontinued": True})
        self.assertEqual(db.run_update()["items_discontinued"], 1)

    def test_empty_source_never_hides_the_whole_catalog(self):
        self.rows = []
        db = self.run_sync()
        self.assertFalse([c for c in db.calls if c[0] == "patch" and c[1] == "items"])
        self.assertEqual(db.run_update()["status"], "ok")

    def test_discontinue_can_be_turned_off(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        db = self.run_sync(discontinue_missing=False)
        self.assertFalse([c for c in db.calls if c[0] == "patch" and c[1] == "items"])

    def test_fixed_items_noted_in_run_message(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        upd = self.run_sync(_fixed_count=3).run_update()
        self.assertEqual(upd["message"], "1 new; 3 items had wrong MRP/stock in TOC")

    def test_run_recorded_ok(self):
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        upd = self.run_sync().run_update()
        self.assertEqual(upd["status"], "ok")
        self.assertEqual(upd["items_upserted"], 1)
        self.assertEqual(upd["message"], "1 new")

    def test_failure_recorded_and_raised(self):
        self.db_kwargs = {"fail_on": "items"}
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        with self.assertRaises(RuntimeError):
            self.run_sync()
        upd = FakeSupabase.instances[-1].run_update()
        self.assertEqual(upd["status"], "error")
        self.assertTrue(upd["finished_at"])

    def test_failure_message_is_truncated(self):
        class Boom(FakeSupabase):
            def upsert(self, *a, **k):
                raise RuntimeError("x" * 2000)
        sync.Supabase = lambda url, key: Boom(url, key)
        self.rows = [{"code": "1", "name": "A", "price": 5.0}]
        with self.assertRaises(RuntimeError):
            self.run_sync()
        self.assertLessEqual(len(FakeSupabase.instances[-1].run_update()["message"]), 500)


if __name__ == "__main__":
    unittest.main()
