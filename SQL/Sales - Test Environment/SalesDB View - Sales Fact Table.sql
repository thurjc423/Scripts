USE [SalesDB]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER VIEW [dbo].[v_PBI_SalesFactTable]
AS
	With SalesRet As (
		SELECT SalesOrderID
			, SalesDetailID
			, ProductID
			, OrderDate
			, SUM(ReturnQuantity)	AS ReturnQuantity
			, SUM(RefundTaxAmt)		AS RefundTaxAmt
			, SUM(RefundAmount)		AS RefundAmount
		FROM dbo.SalesReturns
		WHERE ReturnStatus = 3 -- *** 1=Requested, 2=Received, 3=Refunded, 4=Rejected
		GROUP BY SalesOrderID
			, SalesDetailID
			, ProductID
			, OrderDate
		)

	SELECT Hdr.SalesOrderID
		, Hdr.CustomerID
		, FORMATMESSAGE('%s %s', Cst.FirstName, Cst.LastName)	AS FullName		
		, Cst.CountryName
		, Hdr.OrderStatus
		, Hdr.OrderDate											AS OrderDateTime
		, CONVERT(DATE, Hdr.OrderDate)							AS OrderDate
		, Dtl.ProductID
		, Pro.SKU
		, Pro.ProductName
		, Pro.Category
		, Pro.SubCategory
		, Pro.Brand
		, Dtl.DiscountPct
		, Pro.ListPrice
		, Pro.ListPrice * (1 - ISNULL(Dtl.DiscountPct, 0))		AS PriceDsc
		, Dtl.Quantity
		, Dtl.LineSubTotal
		, Dtl.TaxRate
		, Dtl.LineTaxAmt
		, Dtl.LineTotal	

		, ISNULL(Rtn.ReturnQuantity, 0)							AS ReturnQuantity
		, ISNULL(Rtn.RefundAmount, 0)							AS RefundAmount
		, ISNULL(Rtn.RefundTaxAmt, 0)							AS RefundTaxAmt
		, Dtl.LineTaxAmt - (ISNULL(Rtn.RefundTaxAmt, 0))		AS FinalTaxAmount
		, Dtl.LineTotal - (ISNULL(Rtn.RefundAmount, 0))			AS Revenue
	FROM dbo.SalesHeader AS Hdr
	INNER JOIN dbo.Customers AS Cst
		ON Hdr.CustomerID = Cst.CustomerID
	INNER JOIN dbo.SalesDetail AS Dtl
		ON Hdr.SalesOrderID = Dtl.SalesOrderID
	INNER JOIN dbo.Products AS Pro
		ON Dtl.ProductID = Pro.ProductID
	LEFT JOIN SalesRet AS Rtn
		ON Dtl.SalesDetailID = Rtn.SalesDetailID
		AND Dtl.ProductID = Rtn.ProductID
	WHERE Hdr.OrderStatus <> 4	-- *** 1=Pending, 2=Shipped, 3=Delivered, 4=Cancelled
GO