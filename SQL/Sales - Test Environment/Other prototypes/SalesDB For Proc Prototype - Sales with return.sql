USE SalesDB
GO

DECLARE @In_Begin_Year	INT = 2024
	  , @In_End_Year	INT = 2026
	  , @ProductID		INT = 10006
	  , @ProductSKU		VARCHAR(15) = 'SKU-010246'

DECLARE @BeginDate DATETIME	= DATEFROMPARTS(@In_Begin_Year, 1, 1)
	  , @EndDate DATETIME	= DATEADD(YEAR, 1, DATEFROMPARTS(@In_End_Year, 1, 1))

; With SalesData AS (
	SELECT Pr.ProductID
		, Pr.ProductSKU
		, Pr.ProductName
		, Pr.Category
		, Pr.SubCategory
		, Pr.Brand
		, YEAR(Sa.OrderDate)		AS SalesYear
		, MONTH(Sa.OrderDate)		AS SalesMonth
		, SUM(Sa.Quantity)			AS TotalUnitsSold
		, SUM(Sa.Quantity * (Sa.UnitPrice * (1 - Sa.DiscountPct))) 	AS TotalAmountSold
		, SUM(Re.ReturnQuantity)	AS ReturnQuantity
		, SUM(Re.RefundAmount)		AS RefundAmount
	FROM dbo.SalesDetail AS Sa
	INNER JOIN dbo.SalesReturns AS Re
		ON Sa.SalesDetailID = Re.SalesDetailID
		AND Sa.ProductID = Re.ProductID
	INNER JOIN dbo.Products AS Pr
		ON Sa.ProductID = Pr.ProductID
	WHERE Sa.OrderDate >= @BeginDate
		AND Sa.OrderDate < @EndDate
		AND Sa.ProductID = @ProductID
	GROUP BY Pr.ProductID
		, Pr.ProductSKU
		, Pr.ProductName
		, Pr.Category
		, Pr.SubCategory
		, Pr.Brand
		, YEAR(Sa.OrderDate)
		, MONTH(Sa.OrderDate)
		, Sa.ProductID	)

SELECT SalesYear
	, ISNULL(SUM(CASE WHEN SalesMonth = 1 THEN RefundAmount END), 0.00) AS [January]
	, ISNULL(SUM(CASE WHEN SalesMonth = 2 THEN RefundAmount END), 0.00) AS [February]
	, ISNULL(SUM(CASE WHEN SalesMonth = 3 THEN RefundAmount END), 0.00) AS [March]
	, ISNULL(SUM(CASE WHEN SalesMonth = 4 THEN RefundAmount END), 0.00) AS [April]
	, ISNULL(SUM(CASE WHEN SalesMonth = 5 THEN RefundAmount END), 0.00) AS [May]
	, ISNULL(SUM(CASE WHEN SalesMonth = 6 THEN RefundAmount END), 0.00) AS [June]
	, ISNULL(SUM(CASE WHEN SalesMonth = 7 THEN RefundAmount END), 0.00) AS [July]
	, ISNULL(SUM(CASE WHEN SalesMonth = 8 THEN RefundAmount END), 0.00) AS [August]
	, ISNULL(SUM(CASE WHEN SalesMonth = 9 THEN RefundAmount END), 0.00) AS [September]
	, ISNULL(SUM(CASE WHEN SalesMonth = 10 THEN RefundAmount END), 0.00) AS [October]
	, ISNULL(SUM(CASE WHEN SalesMonth = 11 THEN RefundAmount END), 0.00) AS [November]
	, ISNULL(SUM(CASE WHEN SalesMonth = 12 THEN RefundAmount END), 0.00) AS [December]
FROM SalesData
GROUP BY SalesYear
