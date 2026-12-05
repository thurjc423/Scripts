USE master;
GO

--===========================
-- *** DATABASE CREATION ***
--===========================

DROP DATABASE IF EXISTS SalesDB;
GO

CREATE DATABASE SalesDB
ON PRIMARY 
(
    NAME = 'SalesDB_Data'
    , FILENAME = 'C:\Database\SalesDB_Data.mdf'
    --, SIZE = 100MB
    --, MAXSIZE = UNLIMITED
    --, FILEGROWTH = 100MB
)
LOG ON 
(
    NAME = 'SalesDB_Log'
    , FILENAME = 'C:\Database\SalesDB_Log.ldf'
    --, SIZE = 50MB
    --, MAXSIZE = UNLIMITED
    --, FILEGROWTH = 10%
);
GO

ALTER DATABASE SalesDB SET RECOVERY SIMPLE; -- *** This is only for testing

USE SalesDB;
GO

--============================
-- *** PARTITION CREATION ***
--============================

-- *** Partition based on the dates, a separate SP is used to automatically adjust the range
CREATE PARTITION FUNCTION PF_Sales_Yearly (DATETIME2(0))
AS RANGE RIGHT FOR VALUES (
    '2023-01-01',
    '2024-01-01',
    '2025-01-01',
    '2026-01-01' );
GO

-- *** Partition Scheme
CREATE PARTITION SCHEME PS_Sales_Yearly
AS PARTITION PF_Sales_Yearly
ALL TO ([PRIMARY]);
GO

--========================
-- *** TABLE CREATION ***
--========================

CREATE TABLE dbo.Customers (
      CustomerID       INT IDENTITY(1,1) NOT NULL
    , CustomerCode     VARCHAR(20)       NOT NULL
    , FirstName        NVARCHAR(60)      NOT NULL
    , LastName         NVARCHAR(60)      NOT NULL
    --, City             NVARCHAR(80)      NOT NULL
    --, StateProvince    NVARCHAR(80)      NOT NULL
    , CountryName      NVARCHAR(60)      NOT NULL
    , CreatedDate      DATE              NOT NULL
    , IsActive         BIT               NOT NULL CONSTRAINT DF_Customers_IsActive DEFAULT (1)
    CONSTRAINT PK_Customers PRIMARY KEY CLUSTERED (CustomerID),
    CONSTRAINT UQ_Customers_Code UNIQUE (CustomerCode)
);
GO

CREATE TABLE dbo.Products (
      ProductID      INT IDENTITY(1,1) NOT NULL
    , SKU            VARCHAR(30)       NOT NULL
    , ProductName    NVARCHAR(150)     NOT NULL
    , Category       NVARCHAR(60)      NOT NULL
    , SubCategory    NVARCHAR(60)      NOT NULL
    , Brand         NVARCHAR(50)    NOT NULL
    , ListPrice      DECIMAL(10,2)     NOT NULL
    , StandardCost   DECIMAL(10,2)     NOT NULL
    , IsActive       BIT               NOT NULL CONSTRAINT DF_Products_IsActive DEFAULT (1)
    CONSTRAINT PK_Products PRIMARY KEY CLUSTERED (ProductID),
    CONSTRAINT UQ_Products_SKU UNIQUE (SKU)
);
GO

CREATE TABLE dbo.SalesHeader (
      SalesOrderID   BIGINT            NOT NULL
    , OrderDate      DATETIME2(0)      NOT NULL
    , ShipDate       DATETIME2(0)      NULL
    , CustomerID     INT               NOT NULL    
    , OrderStatus    TINYINT           NOT NULL -- 1=Pending, 2=Shipped, 3=Delivered, 4=Cancelled
    CONSTRAINT PK_SalesHeader PRIMARY KEY CLUSTERED (
              OrderDate
            , SalesOrderID )
        ON PS_Sales_Yearly (OrderDate),
    CONSTRAINT FK_SalesHeader_Customers FOREIGN KEY (CustomerID)
        REFERENCES dbo.Customers (CustomerID)
);
GO

CREATE TABLE dbo.SalesDetail (
      SalesDetailID  BIGINT            NOT NULL
    , OrderDate      DATETIME2(0)      NOT NULL
    , SalesOrderID   BIGINT            NOT NULL
    , ProductID      INT               NOT NULL
    , Quantity       SMALLINT          NOT NULL
    , UnitPrice      DECIMAL(10,2)     NOT NULL
    , DiscountPct    DECIMAL(5,4)      NOT NULL CONSTRAINT DF_SalesDetail_Discount DEFAULT (0.0000)
    , TaxRate        DECIMAL(5,4)      NOT NULL CONSTRAINT DF_SalesDetail_TaxRate  DEFAULT (0.0800)

    , LineSubTotal AS (CONVERT(DECIMAL(12,2), Quantity * UnitPrice * (1.0 - DiscountPct))) PERSISTED
    , LineTaxAmt AS (CONVERT(DECIMAL(12,2), (Quantity * UnitPrice * (1.0 - DiscountPct)) * TaxRate)) PERSISTED
    , LineTotal AS (CONVERT(DECIMAL(12,2), (Quantity * UnitPrice * (1.0 - DiscountPct)) * (1.0 + TaxRate))) PERSISTED

    CONSTRAINT PK_SalesDetail PRIMARY KEY CLUSTERED (
              OrderDate
            , SalesDetailID )
        ON PS_Sales_Yearly (OrderDate),
    CONSTRAINT FK_SalesDetail_SalesHeader FOREIGN KEY (
              OrderDate
            , SalesOrderID )
        REFERENCES dbo.SalesHeader (
              OrderDate
            , SalesOrderID ),
    CONSTRAINT FK_SalesDetail_Products FOREIGN KEY (ProductID)
        REFERENCES dbo.Products (ProductID)
);
GO

CREATE TABLE dbo.SalesReturns (
      ReturnID       BIGINT            NOT NULL
    , OrderDate      DATETIME2(0)      NOT NULL
    , SalesDetailID  BIGINT            NOT NULL
    , SalesOrderID   BIGINT            NOT NULL
    , ProductID      INT               NOT NULL
    , ReturnDate     DATETIME2(0)      NOT NULL
    , ReturnQuantity SMALLINT          NOT NULL
    , RefundAmount   DECIMAL(12,2)     NOT NULL
    , RefundTaxAmt   DECIMAL(12,2)     NOT NULL
    , ReturnReason   NVARCHAR(100)     NOT NULL
    , ReturnStatus   TINYINT           NOT NULL -- 1=Requested, 2=Approved, 3=Completed, 4=Rejected
    CONSTRAINT PK_Returns PRIMARY KEY CLUSTERED (
              OrderDate
            , ReturnID )
        ON PS_Sales_Yearly (OrderDate),
    CONSTRAINT FK_Returns_SalesDetail FOREIGN KEY (
              OrderDate
            , SalesDetailID )
        REFERENCES dbo.SalesDetail (
              OrderDate
            , SalesDetailID )
);
GO

ALTER TABLE dbo.SalesReturns WITH CHECK ADD CONSTRAINT FK_Returns_Products
    FOREIGN KEY (ProductID) REFERENCES dbo.Products (ProductID);

GO

--==========================
-- *** FULL TEXT SEARCH ***
--==========================

IF NOT EXISTS (
    SELECT 1
    FROM sys.fulltext_catalogs
    WHERE name = N'FTS_Products' )
BEGIN
    CREATE FULLTEXT CATALOG FTS_Products WITH ACCENT_SENSITIVITY = OFF; -- *** Create a Full-Text Catalog (accent-insensitive makes "Cafe" match "Café")
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.fulltext_indexes
    WHERE object_id = OBJECT_ID(N'dbo.Products') ) -- *** Create the Full-Text Index on dbo.Products (requires a single-column unique key: PK_Products)
BEGIN
    CREATE FULLTEXT INDEX ON dbo.Products (
          ProductName   LANGUAGE 1033
        , SKU           LANGUAGE 1033
        , Category      LANGUAGE 1033
        , Brand         LANGUAGE 1033
    )
    KEY INDEX PK_Products
    ON FTS_Products    
    WITH CHANGE_TRACKING AUTO;
    --, STOPLIST = OFF; -- *** Add if you want words like "a", "the", "of", "in" included 
END
GO

--=============================
-- -- *** Rowstore Indexes ***
--=============================

CREATE NONCLUSTERED INDEX IX_Customers_Country_Segment
    ON dbo.Customers (CustomerID)
INCLUDE (
      CountryName
    --, City 
    );
GO

CREATE NONCLUSTERED INDEX IX_SalesHeader_CustomerID
ON dbo.SalesHeader (
      CustomerID
    , OrderDate )
INCLUDE (
      SalesOrderID
    , OrderStatus )
ON PS_Sales_Yearly (OrderDate);
GO

CREATE NONCLUSTERED INDEX IX_SalesDetail_Order_Product
ON dbo.SalesDetail (
      OrderDate
    , SalesOrderID
    , ProductID )
INCLUDE (
      Quantity
    , LineSubTotal
    , LineTaxAmt
    , LineTotal )
ON PS_Sales_Yearly (OrderDate);
GO

CREATE NONCLUSTERED INDEX IX_Returns_ProductID
    ON dbo.SalesReturns (ProductID, ReturnDate)
    INCLUDE (
          ReturnQuantity
        , RefundAmount
        , ReturnStatus )
    WITH (DATA_COMPRESSION = PAGE)
    ON PS_Sales_Yearly (OrderDate);

----================================
---- -- *** Columnstore Indexes ***
----================================

--CREATE NONCLUSTERED COLUMNSTORE INDEX NCCI_SalesHeader_Analytics
--ON dbo.SalesHeader (
--      OrderDate
--    , SalesOrderID
--    , CustomerID
--    , CountryCode
--    , OrderStatus )
--ON PS_Sales_Yearly (OrderDate);
--GO

--CREATE NONCLUSTERED COLUMNSTORE INDEX NCCI_SalesDetail_Analytics
--ON dbo.SalesDetail (
--      OrderDate
--    , SalesOrderID
--    , ProductID
--    , Quantity
--    , UnitPrice
--    , DiscountPct
--    , TaxRate
--    , LineSubTotal
--    , LineTaxAmt
--    , LineTotal )
--ON PS_Sales_Yearly (OrderDate);
--GO

--CREATE NONCLUSTERED COLUMNSTORE INDEX NCCI_Returns_Analytics
--ON dbo.Returns (
--      OrderDate
--    , SalesDetailID
--    , SalesOrderID
--    , ProductID
--    , ReturnDate
--    , ReturnQuantity
--    , RefundAmount
--    , RefundTaxAmt
--    , ReturnStatus )
--ON PS_Sales_Yearly (OrderDate);
--GO
