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
| `ItemCmpBar` | Barcodes per item (`ISrNo` → `BarCode`). `ItemMaster.BarCode` is filled for only 15 of 12,030 items, so the sync uses the latest barcode from here |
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

## Findings from the real TOC data (28 Nov 2026)

- SAT MART is `ProfileId = 1317`, with 12,030 items in `ItemMaster`.
- Barcodes: `ItemMaster.BarCode` is almost always empty; real barcodes are in `ItemCmpBar`. The `BarCode` table is empty (it is the label-printing queue).
- Categories: about 455 items have a TOC Category and about 160 have a Drug group (the rest are blank or `NA`). The sync uses Category first, then Drug group (`category_from: "auto"`). Other items arrive without a category, for the owner to assign.
- Photos: `ItemImages` holds 1 file name and no image data, so photos must be added in the dashboard.
- HSN codes: about 6,300 items have a real HSN code; about 5,740 have `00`/`0` (not filled).
- Stock and flags: 7,511 items in stock, 12,002 with a price, 4,401 marked `IsEcommerce`. `IStatus = 1` marks 3 blocked placeholder items (excluded).
- `ItemType`, `IClass`, `MatType`, `Location` are almost all empty or `-2`, so they are not used.
- `GujName` (Gujarati name) is filled for most items. Not synced yet (needs a new column in `items`).
- 336 published items have negative stock in TOC (sold without a purchase entry). The app shows them as out of stock.
- `TSalesRate` usually equals the newest batch rate; the sync uses the batch rate (`Stock.SRate`).

## Categories (`sync_agent/categories.py`)

With `"categorize": true` (default) every item gets one of ~20 app categories, worked out in this order:

1. TOC's own Category or Drug group, mapped to ours (e.g. `TOOTHPEST` → Personal Care).
2. HSN code: 6-digit, then 4-digit heading, then 2-digit chapter (e.g. `0902` → Tea & Coffee, `09` → Masala & Spices).
3. Keywords in the item name, English and Gujarati transliterations (e.g. `TOOR DAL` → Atta, Rice & Dal, `SUNTH` → Masala & Spices).
4. Others.

First dry run on the real export (28 Nov 2026): 8,763 items published (`in_stock_or_ecommerce`), 6,549 with a barcode. About 1,000 (12%) still land in "Others", mostly short brand codes; the owner moves these in the dashboard. Placeholder rows such as `10/-`, `100/-`, `XXXX` are skipped.

The category is set only when an item is first created, so the owner's changes in the dashboard are never overwritten.

## Which items are published (`"include"`)

| Value | Items |
|---|---|
| `all` (default) | Every item with a price |
| `in_stock` | Stock above 0 |
| `ecommerce` | Marked `IsEcommerce` in TOC |
| `in_stock_or_ecommerce` (used in the example configs) | Either of the above |

Items left out are hidden in the app ("discontinued") and come back automatically when they qualify again.

## Checking an export before uploading

```bash
cd sync_agent
cp config.export.example.json config.json     # path points to toc_items.csv
python3 sync.py --dry-run --dry-run-csv preview.csv
```

The dry run never connects to Supabase. It prints items per category and writes every item with its category to `preview.csv` for checking in Excel. Exported CSV files in `sync_agent/` are ignored by git.

## Running automatically on the shop PC (Windows)

1. Install Python 3.12 from python.org (tick "Add python.exe to PATH") and the Microsoft "ODBC Driver 17 for SQL Server".
2. Copy the `sync_agent` folder to the shop PC.
3. Create the read-only SQL login with `toc/create_readonly_login.sql` (in SSMS, as an admin).
4. Copy `config.toc.example.json` to `config.json`; fill in the Supabase secret key and the read-only SQL password.
5. In PowerShell inside `sync_agent`:
   `powershell -ExecutionPolicy Bypass -File windows\setup_sync.ps1`
   It installs what is needed, does a dry run, and registers the task **SAT MART Sync** (every 5 minutes, also when nobody is logged in).
6. `windows\run_sync_now.bat` runs one sync on demand. Logs: `sync_agent\logs\sync.log` (rotated, max 5 MB). Every run also shows on the dashboard's Sync page.

Loose counter items (TEA, MASALA, WHEAT, BISCUIT, CAKE, SAT MART 1) are never published. Add more in `config.json`:
`"skip_names": ["LOOSE SUGAR"], "skip_codes": [31588]`.

