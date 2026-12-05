USE [SalesDB]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER VIEW [dbo].[v_SalesCalendar]
AS
	SELECT DISTINCT CONVERT(DATE, OrderDate)			AS OrderDate
		--, SUBSTRING(DATENAME(MONTH, OrderDate),1, 3)	AS OrderMonthName
		, DATEPART(QUARTER, OrderDate)					AS OrderQuarterNumber
		, DATENAME(MONTH, OrderDate)					AS OrderMonthName
		, DATEPART(MONTH, OrderDate)					AS OrderMonthNumber
		, YEAR(OrderDate)								AS OrderYear
	FROM dbo.SalesHeader
	WHERE OrderStatus <> 4	-- *** 1=Pending, 2=Shipped, 3=Delivered, 4=Cancelled
GO
