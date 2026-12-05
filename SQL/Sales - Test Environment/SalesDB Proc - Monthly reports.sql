USE SalesDB;
GO

-- *** Put this is SP in a job and run it yearly 

CREATE OR ALTER PROCEDURE dbo.p_rpt_monthly_gross_sales
	  @In_Begin_Year INT
	, @In_End_Year	 INT
AS
BEGIN
    SET NOCOUNT ON;

	DECLARE @BeginDate DATETIME	= DATEFROMPARTS(@In_Begin_Year, 1, 1)
		  , @EndDate DATETIME	= DATEADD(YEAR, 1, DATEFROMPARTS(@In_End_Year, 1, 1))

	SELECT CASE WHEN GROUPING(YEAR(OrderDate)) = 1 
			THEN 'GRAND TOTAL'
			WHEN GROUPING(PaymentMethod) = 1
			THEN FORMATMESSAGE('Total for %d', YEAR(OrderDate))
			ELSE CONVERT(VARCHAR(4), YEAR(OrderDate))
			END AS SalesYear
		, PaymentMethod
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 1 THEN SubTotal + TaxAmt END), 0.00) AS [January] -- *** TotalDue is a computed column in this case. It is more optimized to use fixed columns, especially if the table has columnstore index
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 2 THEN SubTotal + TaxAmt END), 0.00) AS [February]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 3 THEN SubTotal + TaxAmt END), 0.00) AS [March]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 4 THEN SubTotal + TaxAmt END), 0.00) AS [April]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 5 THEN SubTotal + TaxAmt END), 0.00) AS [May]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 6 THEN SubTotal + TaxAmt END), 0.00) AS [June]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 7 THEN SubTotal + TaxAmt END), 0.00) AS [July]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 8 THEN SubTotal + TaxAmt END), 0.00) AS [August]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 9 THEN SubTotal + TaxAmt END), 0.00) AS [September]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 10 THEN SubTotal + TaxAmt END), 0.00) AS [October]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 11 THEN SubTotal + TaxAmt END), 0.00) AS [November]
		, ISNULL(SUM(CASE WHEN MONTH(OrderDate) = 12 THEN SubTotal + TaxAmt END), 0.00) AS [December]
		, SUM(SubTotal + TaxAmt) AS YearTotal
	FROM dbo.SalesHeader
	WHERE OrderStatus <> 4 -- *** 4 is cancelled from the table data def
		AND OrderDate >= @BeginDate AND OrderDate < @EndDate
	GROUP BY GROUPING SETS (
		(YEAR(OrderDate), PaymentMethod)
		, (YEAR(OrderDate))            -- *** Yearly subtotal row
		, ()                           -- *** Overall Grand Total row (remove this line if not needed)
	)
	ORDER BY GROUPING(YEAR(OrderDate)) ASC
		, YEAR(OrderDate) DESC
		, GROUPING(PaymentMethod) ASC
		, PaymentMethod
END;
GO
