-- Turnover Center (TOC / Figgro ERP, SQL Server) -> SAT MART item feed.
-- Read-only. {PROFILE_ID} is replaced by "profile_id" from config.json.
--
-- TOC stores one row per product in ItemMaster and one row per BATCH in Stock
-- (each batch has its own MRP / sale rate / quantity). For the app we use:
--   price, mrp : the newest batch (Stock.SrNo DESC), exactly as TOC's own item
--                lists do: (Select Top 1 SRate From Stock Where ISrNo = i.SrNo Order by SrNo Desc)
--   stock      : sum of all batches (same as TOC's own ItemMaster.CurrStock fix-up)
--   brand      : Company.CompanyName   (ItemMaster.CompanySrNo)
--   group      : chosen by "category_from" in config.json ({CATEGORY_EXPR}):
--                  "generic"  -> Generic.CompanyName via ItemMaster.DrugGroup ("DrugGroupName" in TOC)
--                  "category" -> GlobalVals.Data via ItemMaster.Category, DataCode 115 ("CategoryName" in TOC)
-- Items with CompanySrNo = -5 are excluded, as in TOC's item lists.
WITH batch AS (
    SELECT s.ISrNo, s.MRP, s.SRate,
           ROW_NUMBER() OVER (
               PARTITION BY s.ISrNo
               ORDER BY s.SrNo DESC) AS rn
    FROM dbo.Stock s
),
qty AS (
    SELECT s.ISrNo, SUM(s.CurrStock) AS stock
    FROM dbo.Stock s
    GROUP BY s.ISrNo
)
SELECT
    CAST(CAST(im.SrNo AS bigint) AS nvarchar(20))             AS code,      -- TOC internal item no. (stable)
    LTRIM(RTRIM(im.ItemName))                                  AS name,
    NULLIF(LTRIM(RTRIM(im.BarCode)), '')                       AS barcode,
    {CATEGORY_EXPR}                                            AS [group],
    (SELECT TOP 1 c.CompanyName FROM dbo.Company c
      WHERE c.SrNo = im.CompanySrNo)                           AS brand,
    NULLIF(LTRIM(RTRIM(im.Pack)), '')                          AS unit,
    b.MRP                                                      AS mrp,
    b.SRate                                                    AS price,
    COALESCE(q.stock, im.CurrStock, 0)                         AS stock,
    TRY_CAST(NULLIF(im.GSTPer, '') AS float)                   AS gst
FROM dbo.ItemMaster im
LEFT JOIN batch b ON b.ISrNo = im.SrNo AND b.rn = 1
LEFT JOIN qty   q ON q.ISrNo = im.SrNo
WHERE im.ProfileId = {PROFILE_ID}
  AND NULLIF(LTRIM(RTRIM(im.ItemName)), '') IS NOT NULL
  AND (im.CompanySrNo IS NULL OR im.CompanySrNo <> -5)
  {ECOMMERCE_FILTER}
