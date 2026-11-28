-- SAT MART: MANUAL export of items from Turnover Center (read-only).
-- Paste into SQL Server Management Studio (SSMS) on the shop PC, pick the
-- Turnover Center database (ERPDB_...), run, then save the results as CSV.
-- It only SELECTs item data. It changes nothing and reads no bills/customers.
--
-- STEP 1: run only this line first to see your shop's ProfileId:
--   SELECT ProfileId, FirmName FROM dbo.Profile;
-- STEP 2: if SAT MART's ProfileId is not 1, change the 1 in the last WHERE.
-- STEP 3: run the whole query below and save the results as CSV (with headers).
SET NOCOUNT ON;

WITH batch AS (
    SELECT s.ISrNo, s.MRP, s.SRate,
           ROW_NUMBER() OVER (PARTITION BY s.ISrNo ORDER BY s.SrNo DESC) AS rn
    FROM dbo.Stock s
),
qty AS (
    SELECT s.ISrNo, SUM(s.CurrStock) AS stock
    FROM dbo.Stock s
    GROUP BY s.ISrNo
)
SELECT
    CAST(CAST(im.SrNo AS bigint) AS nvarchar(20))                           AS code,
    LTRIM(RTRIM(im.ItemName))                                                AS name,
    NULLIF(LTRIM(RTRIM(im.BarCode)), '')                                     AS barcode,
    (SELECT TOP 1 g.CompanyName FROM dbo.Generic g WHERE g.SRNO = im.DrugGroup) AS [group],
    (SELECT TOP 1 c.CompanyName FROM dbo.Company c WHERE c.SrNo = im.CompanySrNo) AS brand,
    NULLIF(LTRIM(RTRIM(im.Pack)), '')                                        AS unit,
    b.MRP                                                                    AS mrp,
    b.SRate                                                                  AS price,
    COALESCE(q.stock, im.CurrStock, 0)                                       AS stock,
    TRY_CAST(NULLIF(im.GSTPer, '') AS float)                                 AS gst
FROM dbo.ItemMaster im
LEFT JOIN batch b ON b.ISrNo = im.SrNo AND b.rn = 1
LEFT JOIN qty   q ON q.ISrNo = im.SrNo
WHERE im.ProfileId = 1317   -- SAT MART (from dbo.Profile)
  AND NULLIF(LTRIM(RTRIM(im.ItemName)), '') IS NOT NULL
  AND (im.CompanySrNo IS NULL OR im.CompanySrNo <> -5)
ORDER BY name;
