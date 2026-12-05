--======================================
-- *** BEGIN: DATA LOAD - AI SCRIPT ***
--======================================
USE SalesDB;
GO

SET NOCOUNT ON;

-- 4A. Populate 100,000 Customers across 6 Countries
;WITH E1(N) AS (SELECT 1 FROM (VALUES (1),(1),(1),(1),(1),(1),(1),(1),(1),(1)) v(N)),
      E2(N) AS (SELECT 1 FROM E1 a CROSS JOIN E1 b),
      E4(N) AS (SELECT 1 FROM E2 a CROSS JOIN E2 b),
      Tally(N) AS (SELECT TOP (100000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) FROM E4 a CROSS JOIN E1 b)
INSERT INTO dbo.Customers (
    CustomerCode, FirstName, LastName,
    --City, StateProvince, 
    CountryName, CreatedDate, IsActive
)
SELECT
    'CUST-' + RIGHT('000000' + CAST(N AS VARCHAR(6)), 6),
    CHOOSE((N % 10) + 1, N'Jimny', N'Tucson', N'Maverick', N'Chrysel', N'Chevvy', N'Kiya', N'Subee', N'Opal', N'Renau', N'Hyun-dei'),
    CHOOSE(((N * 3) % 10) + 1, N'Nis-an', N'Mitsuboshi', N'Ford', N'Dodgy', N'Porschee', N'Alfa Romero', N'Bentty', N'Peugotte', N'Cherys', N'Suzukie'),    
    --CHOOSE((N % 6) + 1, N'Calgary', N'New York', N'London', N'Sydney', N'Berlin', N'Tokyo'),
    --CHOOSE((N % 6) + 1, N'Alberta', N'New York', N'England', N'New South Wales', N'Berlin', N'Kanto'),    
    CHOOSE((N % 10) + 1, N'Canada', N'USA', N'United Kingdom', N'Australia', N'Germany', N'Japan', N'USA', N'Canada', N'USA', N'Japan'),
    DATEADD(DAY, -(N % 1500), '2023-01-01'),
    CASE WHEN N % 50 = 0 THEN 0 ELSE 1 END
FROM Tally;
GO

-- 4B. Populate 2,000 Products
;WITH E1(N) AS (SELECT 1 FROM (VALUES (1),(1),(1),(1),(1),(1),(1),(1),(1),(1)) v(N)),
      E2(N) AS (SELECT 1 FROM E1 a CROSS JOIN E1 b),
      Tally(N) AS (SELECT TOP (2000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) FROM E2 a CROSS JOIN E2 b)
INSERT INTO dbo.Products (
    SKU, ProductName, Category, SubCategory, Brand, ListPrice, StandardCost, IsActive
)
SELECT
    'SKU-' + RIGHT('00000' + CAST(N AS VARCHAR(5)), 5),
    CHOOSE((N % 5) + 1, N'Pro ', N'Ultra ', N'Core ', N'Elite ', N'Max ')
        + CHOOSE(((N * 7) % 6) + 1, N'Laptop', N'Monitor', N'Headset', N'Keyboard', N'Router', N'Camera')
        + N' Model ' + CAST(N AS NVARCHAR(10)),
    CHOOSE((N % 7) + 1, N'Computers', N'Accessories', N'Audio & Video', N'Accessories', N'Networking', N'Accessories', N'Computers'),
    CHOOSE(((N * 3) % 4) + 1, N'Enterprise', N'Consumer', N'Gaming', N'Portable'),
    CHOOSE((N % 5) + 1, 'Apex', 'Nova', 'Vanguards', 'Stratos', 'Omni') AS Brand,
    CAST(((N * 37) % 900) + 25.00 AS DECIMAL(10,2)),
    CAST((((N * 37) % 900) + 25.00) * 0.58 AS DECIMAL(10,2)),
    CASE WHEN N % 40 = 0 THEN 0 ELSE 1 END
FROM Tally;
GO

-- ============================================================================
-- 5. POPULATE SALESHEADER & SALESDETAIL IN YEARLY BATCHES
--    (2,500,000 Orders/Year x 4 Years = 10M Headers & 40M Details)
-- ============================================================================

DECLARE @Year        INT = 2023;
DECLARE @EndYear     INT = 2026;
DECLARE @OrdersPerYr BIGINT = 2500000;
DECLARE @YearStart   DATETIME2(0);
DECLARE @SecondsInYr BIGINT;
DECLARE @OrderOffset BIGINT;

--WHILE @Year <= @EndYear
--BEGIN
--    SET @YearStart   = DATETIME2FROMPARTS(@Year, 1, 1, 0, 0, 0, 0, 0);
--    SET @SecondsInYr = CASE WHEN @Year = 2026 THEN 27648000 ELSE 31536000 END; -- Up to Nov 17 for 2026
--    SET @OrderOffset = (@Year - 2023) * @OrdersPerYr;

WHILE @Year <= @EndYear
BEGIN
    SET @YearStart   = DATETIME2FROMPARTS(@Year, 1, 1, 0, 0, 0, 0, 0);
    SET @SecondsInYr = CASE 
                           WHEN @Year = YEAR(GETDATE()) THEN DATEDIFF(SECOND, @YearStart, GETDATE())
                           ELSE DATEDIFF(SECOND, @YearStart, DATEADD(YEAR, 1, @YearStart))
                       END;
    SET @OrdersPerYr = CASE 
                           WHEN @Year = YEAR(GETDATE()) THEN CAST((@SecondsInYr / 31536000.0) * 2500000 AS BIGINT)
                           ELSE 2500000
                       END;
    SET @OrderOffset = (@Year - 2023) * 2500000;

    -- 5A. Insert 2.5M SalesHeader rows for @Year
    ;WITH E1(N) AS (SELECT 1 FROM (VALUES (1),(1),(1),(1),(1),(1),(1),(1),(1),(1)) v(N)),
          E2(N) AS (SELECT 1 FROM E1 a CROSS JOIN E1 b),
          E4(N) AS (SELECT 1 FROM E2 a CROSS JOIN E2 b),
          E6(N) AS (SELECT 1 FROM E4 a CROSS JOIN E2 b),
          Tally(N) AS (
              SELECT TOP (@OrdersPerYr)
                  @OrderOffset + ROW_NUMBER() OVER (ORDER BY (SELECT NULL))
              FROM E6 a CROSS JOIN E1 b
          )
    INSERT INTO dbo.SalesHeader WITH (TABLOCK) (
        SalesOrderID, OrderDate, ShipDate, CustomerID, OrderStatus
    )
    SELECT
        t.N AS SalesOrderID,
        DATEADD(SECOND, (t.N * 13) % @SecondsInYr, @YearStart) AS OrderDate,
        DATEADD(DAY, (t.N % 5) + 1, DATEADD(SECOND, (t.N * 13) % @SecondsInYr, @YearStart)) AS ShipDate,
        c.CustomerID,
        CASE
            WHEN t.N % 25 = 0 THEN 4 -- Cancelled (4%)
            WHEN t.N % 20 = 0 THEN 1 -- Pending   (5%)
            WHEN t.N % 3  = 0 THEN 2 -- Shipped
            ELSE 3                   -- Delivered
        END AS OrderStatus
    FROM Tally t
    INNER JOIN dbo.Customers c
        ON c.CustomerID = ((t.N * 17) % 100000) + 1;

    -- 5B. Insert 10M SalesDetail rows (4 line items per order) with Pareto Product Skew
    INSERT INTO dbo.SalesDetail WITH (TABLOCK) (
        SalesDetailID, OrderDate, SalesOrderID, ProductID, Quantity, UnitPrice, DiscountPct, TaxRate
    )
    SELECT
        ((h.SalesOrderID - 1) * 4) + m.LineNum AS SalesDetailID,
        h.OrderDate,
        h.SalesOrderID,
        p.ProductID,
        -- Flagship products also sell in larger order quantities (4..10 vs 1..6)
        CASE 
            WHEN p.ProductID <= 50 THEN CAST(((h.SalesOrderID + m.LineNum) % 7) + 4 AS SMALLINT)
            ELSE                        CAST(((h.SalesOrderID + m.LineNum) % 6) + 1 AS SMALLINT)
        END AS Quantity,
        p.ListPrice AS UnitPrice,
        CASE ((h.SalesOrderID + m.LineNum) % 5)
            WHEN 0 THEN 0.0000
            WHEN 1 THEN 0.0500
            WHEN 2 THEN 0.1000
            WHEN 3 THEN 0.1500
            ELSE 0.0000
        END AS DiscountPct,
        0.1 AS TaxRate
    FROM dbo.SalesHeader h
    CROSS APPLY (VALUES (1),(2),(3),(4)) m(LineNum)
    CROSS APPLY (
        -- Deterministic hash per line item (0..999) + second hash for intra-tier spread
        SELECT 
            ABS(CHECKSUM(h.SalesOrderID, m.LineNum)) % 1000 AS Bucket,
            ABS(CHECKSUM(h.SalesOrderID * 31, m.LineNum * 17)) AS Spread
    ) rnd
    CROSS APPLY (
        -- Skewed Product Assignment:
        -- 50% of all order lines -> Top 50 Flagship Products (1..50)
        -- 30% of all order lines -> Next 250 Core Products (51..300)
        -- 20% of all order lines -> Remaining 1,700 Long-Tail Products (301..2000)
        -- Plus an extra boost for Top 10 Hero Products (1..10) within the Flagship tier
        SELECT CASE
            WHEN rnd.Bucket < 250 THEN (rnd.Spread % 10) + 1            -- 25% of all sales in Top 10 Hero SKUs!
            WHEN rnd.Bucket < 500 THEN (rnd.Spread % 40) + 11           -- 25% in ranks 11..50
            WHEN rnd.Bucket < 800 THEN (rnd.Spread % 250) + 51          -- 30% in ranks 51..300
            ELSE                       (rnd.Spread % 1700) + 301        -- 20% spread thin across 301..2000
        END AS TargetProductID
    ) skew
    INNER JOIN dbo.Products p
        ON p.ProductID = skew.TargetProductID
    WHERE h.OrderDate >= @YearStart
      AND h.OrderDate <  DATEADD(YEAR, 1, @YearStart);

    CHECKPOINT;
    SET @Year += 1;
END
GO

-- ============================================================================
-- 6. POPULATE 200,000 RETURNS (Random ReturnQuantity 1 to 10, Capped at Purchased Qty)
-- ============================================================================
;WITH EligibleDetails AS (
    SELECT TOP (200000)
        ROW_NUMBER() OVER (ORDER BY d.OrderDate, d.SalesDetailID) AS ReturnID,
        d.OrderDate,
        d.SalesDetailID,
        d.SalesOrderID,
        d.ProductID,
        d.Quantity,
        d.UnitPrice,
        d.DiscountPct,
        d.TaxRate
    FROM dbo.SalesDetail d
    INNER JOIN dbo.SalesHeader h
        ON h.OrderDate = d.OrderDate
       AND h.SalesOrderID = d.SalesOrderID
    WHERE h.OrderStatus IN (2, 3)
      AND d.SalesDetailID % 181 = 0
)
INSERT INTO dbo.SalesReturns WITH (TABLOCK) (
    ReturnID, OrderDate, SalesDetailID, SalesOrderID, ProductID,
    ReturnDate, ReturnQuantity, RefundAmount, RefundTaxAmt, ReturnReason, ReturnStatus
)
SELECT
    e.ReturnID,
    e.OrderDate,
    e.SalesDetailID,
    e.SalesOrderID,
    e.ProductID,
    DATEADD(DAY, (ABS(CHECKSUM(NEWID())) % 28) + 2, e.OrderDate) AS ReturnDate,
    r.RetQty AS ReturnQuantity,
    CONVERT(DECIMAL(12,2), r.RetQty * e.UnitPrice * (1.0 - e.DiscountPct)) AS RefundAmount,
    CONVERT(DECIMAL(12,2), (r.RetQty * e.UnitPrice * (1.0 - e.DiscountPct)) * e.TaxRate) AS RefundTaxAmt,
    CHOOSE((e.ReturnID % 5) + 1,
        N'Defective item',
        N'Wrong item shipped',
        N'No longer needed',
        N'Damaged in transit',
        N'Item not as described'
    ) AS ReturnReason,
    CASE
        WHEN e.ReturnID % 20 = 0 THEN 4 -- Rejected (5%)
        WHEN e.ReturnID % 10 = 0 THEN 1 -- Requested (10%)
        WHEN e.ReturnID % 5  = 0 THEN 2 -- Approved (15%)
        ELSE 3                          -- Completed (70%)
    END AS ReturnStatus
FROM EligibleDetails e
CROSS APPLY (
    SELECT CAST((ABS(CHECKSUM(NEWID())) % e.Quantity) + 1 AS SMALLINT) AS RetQty
) r;
GO

-- *** Verify Exact Row Counts & Space Usage Across All 4 Tables
SELECT t.name       AS TableName
    , i.name        AS IndexName
    , i.type_desc   AS IndexType
    , SUM(p.rows)   AS TotalRows
    , CAST(ROUND(((SUM(a.total_pages) * 8) / 1024.00), 2) AS NUMERIC(36, 2))            AS SpaceMB
    , CAST(ROUND(((SUM(a.total_pages) * 8) / 1024.00 / 1024.00), 2) AS NUMERIC(36, 2))  AS SpaceGB
FROM sys.tables AS t
INNER JOIN sys.indexes AS i 
    ON t.object_id = i.object_id
INNER JOIN sys.partitions AS p 
    ON i.object_id = p.object_id
    AND i.index_id = p.index_id
INNER JOIN sys.allocation_units AS a 
    ON p.partition_id = a.container_id
WHERE t.is_ms_shipped = 0
GROUP BY t.name
    , i.name
    , i.type_desc
ORDER BY TableName
    , SpaceMB DESC;
GO

--====================================
-- *** END: DATA LOAD - AI SCRIPT ***
--====================================
