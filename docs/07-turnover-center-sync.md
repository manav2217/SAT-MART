# 7. Turnover Center Sync

**Status: not running yet.** The SQL export works for SAT MART, but barcode, group and unit come out empty. The next step is to find the right columns (see 7.6).

## 7.1 What we know about Turnover Center

| Item | Value |
|---|---|
| Software | Turnover Center (TOC), built on Figgro ERP |
| Database | Microsoft SQL Server, instance like `localhost\SQL2012`, port 1456 (to confirm on the shop PC) |
| Database name | `ERPDB_…` (exact name is on the shop PC) |
| SAT MART ProfileId | **1317** (from `SELECT ProfileId, FirmName FROM dbo.Profile`) |

Tables used (all read-only):

| Table | Used for |
|---|---|
| `ItemMaster` | One row per product: `SrNo` (item number), `ItemName`, `BarCode`, `Pack`, `CompanySrNo`, `DrugGroup`, `Category`, `GSTPer`, `CurrStock`, `ProfileId`, `IsEcommerce` |
| `Stock` | One row per batch: `ISrNo` (item), `SrNo`, `MRP`, `SRate` (sale rate), `CurrStock` |
| `Company` | Brand name (`ItemMaster.CompanySrNo` → `Company.SrNo`) |
| `Generic` | Group name via `ItemMaster.DrugGroup` |
| `GlobalVals` | Category name via `ItemMaster.Category` where `DataCode = 115` |
| `ItemCmpBar` | Probably extra barcodes per item (columns not confirmed) |
| `Profile` | Shops/firms in the database |

Rules taken from how TOC itself shows items:

- **Price and MRP:** newest batch (`Stock` ordered by `SrNo` descending).
- **Stock:** sum of `CurrStock` over all batches.
- **Hidden items:** `CompanySrNo = -5` are excluded.

## 7.2 Files

| File | Purpose |
|---|---|
| `sync_agent/sync.py` | The sync program |
| `sync_agent/config.toc.example.json` | Config template for direct database read (ProfileId 1317 already set) |
| `sync_agent/config.example.json` | Config template for CSV file input |
| `sync_agent/requirements.txt` | Python packages (`requests`, and `pyodbc` for database read) |
| `sync_agent/toc/toc_items.sql` | Item query used by `sync.py` (placeholders filled from config) |
| `sync_agent/toc/toc_export_manual.sql` | Same query, ready to paste in SSMS for a manual CSV export |
| `sync_agent/toc/toc_find_columns.sql` | Read-only query to find barcode / group / unit columns |
| `sync_agent/toc/toc_check.sql` | Read-only overview of profiles, groups, brands, sample items |
| `sync_agent/toc/create_readonly_login.sql` | Creates SQL login `satmart_sync` that can only read the 7 item tables |

## 7.3 What `sync.py` does on each run

1. Writes a `sync_runs` row with status `running`.
2. Reads items from the source (CSV file or SQL query).
3. Creates any missing categories (by group name).
4. Upserts items by `external_id` (TOC item number). It sends only TOC-owned fields: name, barcode, brand, unit, MRP, price, stock, GST. Photos, descriptions, offers and visibility set in the dashboard are kept. Category is set only for new items, so the owner can change it later.
5. Items that came from TOC before but are missing now are marked `discontinued` (hidden from the app).
6. Updates the `sync_runs` row to `ok` or `error` with counts.

Commands:

```bash
python sync.py --dry-run   # read and print only, no upload
python sync.py --once      # one run (use with Windows Task Scheduler)
python sync.py             # keep running, every interval_minutes
```

`config.json` needs the Supabase **secret** key. It must exist only on the machine that runs the sync and is in `.gitignore`.

## 7.4 Option A: automatic sync on the shop PC (planned)

1. Install Python 3 (tick "Add to PATH"), then `pip install requests pyodbc`.
2. Make sure "ODBC Driver 17 for SQL Server" is installed.
3. Admin runs `create_readonly_login.sql` (with the real database name and a strong password).
4. Copy `config.toc.example.json` to `config.json`, fill in the connection string and the secret key.
5. Test with `--dry-run`, then `--once`, then check the dashboard.
6. Windows Task Scheduler: run `python sync.py --once` every 5 minutes, "whether user is logged on or not".

## 7.5 Option B: manual CSV export (chosen for now)

At the shop, in SQL Server Management Studio:

1. Connect with Windows Authentication, select the `ERPDB_…` database, New Query.
2. Paste `toc/toc_export_manual.sql` and run (F5).
3. Tools → Options → Query Results → SQL Server → Results to Grid → tick "Include column headers…". Run again.
4. Right-click results → Save Results As → CSV → `items.csv`.

The CSV columns (`code, name, barcode, group, brand, unit, mrp, price, stock, gst`) match what `sync.py` expects, so it can be uploaded with `"source": {"type": "csv", "path": "items.csv"}`. A dashboard CSV import button was offered as an easier way but is **not built**.

## 7.6 Open problems

| Problem | Next step |
|---|---|
| `barcode`, `group`, `unit` are empty in the export | Run `toc/toc_find_columns.sql` at the shop and send the results. Then update `toc_items.sql` and `toc_export_manual.sql` |
| Exact server/instance, port and database name not confirmed | Read from SSMS connection or the TOC `get tables.txt` file |
| No decision yet: automatic agent or manual CSV | Owner to decide. Manual needs a dashboard CSV import (not built) |
| Working from home | Do not open SQL Server to the internet. If needed, use a private network tool such as Tailscale (owner's decision) |

## 7.7 Privacy

- The read-only login and all queries touch only item tables: no customers, bills or accounts.
- Files copied from TOC (`toc_reference/`, `metadata/`) are in `.gitignore`. A full database backup, if taken, must not be put in the project folder.
