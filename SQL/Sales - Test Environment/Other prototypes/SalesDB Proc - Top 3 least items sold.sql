USE SalesDB;
GO

-- *** Put this is SP in a job and run it yearly 

CREATE OR ALTER PROCEDURE dbo.p_maintain_yearly_partitions
	  @In_Begin_Year INT
	, @In_End_Year	 INT
	, @IsMostSold	 Bit = 0 -- *** 1=Most sold products, 0=Least sold product
AS
BEGIN
    SET NOCOUNT ON;

	-- *** Local variables
	DECLARE @BeginDate DATETIME	= DATEFROMPARTS(@In_Begin_Year, 1, 1)
		  , @EndDate DATETIME	= DATEADD(YEAR, 1, DATEFROMPARTS(@In_End_Year, 1, 1))

	DECLARE @sql NVARCHAR(2000) -- *** Make it dynamic if both most sold and least sold have the same query structure
	DECLARE @parameters NVARCHAR(MAX) =
		 '@begindt DATETIME
		, @enddt   DATETIME'

	SET @sql = N'With SalesData AS (
				SELECT YEAR(OrderDate)	AS SalesYear
					, MONTH(OrderDate)	AS SalesMonth
					, ProductID			AS ProductID
					, SUM(Quantity)		AS TotalUnitsSold
					, COUNT(LineNumber)	AS TotalOrderCount
					, SUM(Quantity * (UnitPrice * (1 - DiscountPct))) 	AS TotalAmountSold
				FROM dbo.SalesDetail AS Sales
				WHERE OrderDate >= @begindt
					AND OrderDate < @enddt
				GROUP BY YEAR(OrderDate)
					, MONTH(OrderDate)
					, ProductID	)
			, SalesData_Ranked AS (
				SELECT *  
					, DENSE_RANK() OVER (
						Partition By SalesYear
								, SalesMonth
						ORDER BY TotalUnitsSold' + CASE WHEN @IsMostSold = 1 THEN ' DESC' ELSE ' ASC' END +
							', TotalOrderCount' + CASE WHEN @IsMostSold = 1 THEN ' DESC' ELSE ' ASC' END +
							', TotalAmountSold' + CASE WHEN @IsMostSold = 1 THEN ' DESC' ELSE ' ASC' END +  -- *** Comment if ranked by units sold and order count only
						') AS LeastSalesRank
				FROM SalesData )

			SELECT Ls.SalesYear
				, Ls.SalesMonth
				, Ls.ProductID
				, Pr.ProductSKU
				, Pr.ProductName
				, Pr.Category
				, Pr.SubCategory
				, Ls.TotalUnitsSold
				, Ls.TotalOrderCount
				, Ls.TotalAmountSold
				--, Ls.LeastSalesRank	
			FROM SalesData_Ranked AS Ls
			INNER JOIN dbo.Products AS Pr
				ON Ls.ProductID = Pr.ProductID
			WHERE Ls.LeastSalesRank <= 1 -- *** Top N to pick
			ORDER BY Ls.SalesYear DESC
				, Ls.SalesMonth
				, Ls.LeastSalesRank
				, Ls.TotalUnitsSold
				, Ls.TotalOrderCount
				, Ls.TotalAmountSold'

	EXEC sys.sp_executesql 
		  @stmt		= @sql
		, @params	= @parameters
		, @begindt	= @BeginDate
		, @enddt	= @EndDate
END