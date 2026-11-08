--*** Excerpt from production SP

DECLARE @BeginDate DATE = @BeginningDate
DECLARE @EndDate DATE = DATEADD(DAY, 6, @BeginDate) -- *** Report needs 7-day data

DECLARE @report_code VARCHAR(10)	= 'R0000'	-- *** Sample data		
	, @subreport INT				= 1			-- *** Sample data
	, @subreport_sda INT			= 4			-- *** Sample data
	, @entity_sda VARCHAR(10)		= 'ENT123'	-- *** Sample data

--------------------------------
---- *** DATA EXTRACTION --
--------------------------------

SELECT DISTINCT account_code -- *** there are duplicates in production
INTO #t_report_gl
FROM dbo.SQLTABLE_mapping
WHERE report_code = @report_code
AND ( sub_report = @subreport Or sub_report = @subreport_sda ) -- *** main report and schedule of domestic accounts

CREATE NONCLUSTERED INDEX idx_t_report_gl ON #t_report_gl (account_code)
	
-- *** Dump the result to a temp table because the main table has billions of records
SELECT effective_date
	, b.[currency]
	, k.entity
	, SUM(b.[ytd_lcl_amount]) total
	, SUM(b.[ytd_lcl_amount]) * -1 total_reverse_sign
	, k.account_code
INTO #t_data_temp
FROM dbo.SQLTABLE_balance b WITH (NOLOCK) -- *** more than 3 TB in the dev environment
INNER JOIN dbo.SQLTABLE_key k WITH (NOLOCK)
	ON b.ed_key = k.ed_key
	AND b.effective_date BETWEEN @BeginDate AND @EndDate
	AND k.entity IN ( SELECT en_id FROM dbo.SQLTABLE_entities )
INNER JOIN #t_report_gl m
	ON k.account_code = m.account_code
GROUP BY b.[effective_date]
	, b.[currency]
	, k.entity
	, k.account_code
	
-- *** Distinct mapping because there are duplicates in the table SQLTABLE_mapping
SELECT DISTINCT account_code
	, entity
	, currency
	, row_sequence
	, [status]
	, sub_report
	, CASE WHEN ISNULL(column_name, '') = 'REVERSE' THEN 1 ELSE 0 END IsReverse
INTO #t_report_mapping
FROM dbo.SQLTABLE_mapping
WHERE report_code = @report_code
	AND ( sub_report = @subreport Or sub_report = @subreport_sda )		
	AND account_code <> ''

CREATE NONCLUSTERED INDEX idx_t_report_map ON #t_report_mapping (account_code) INCLUDE (entity, currency, row_sequence)

SELECT tmp.effective_date
	, tmp.[currency]
	, tmp.entity
	, tmp.account_code
	, m.row_sequence
	, SUM(CASE WHEN IsReverse = 0 Then total Else total_reverse_sign END) total
INTO #t_data
FROM #t_data_temp tmp
INNER JOIN #t_report_mapping m
	ON tmp.account_code = m.account_code
	AND tmp.entity = m.entity
	AND tmp.currency = m.currency
	AND m.sub_report = @subreport
GROUP BY tmp.effective_date, tmp.[currency], tmp.entity, tmp.account_code, m.row_sequence

DECLARE @var_report_table TABLE ( -- *** Table variable to build the report
	report_no INT
	, row_sequence INT
	, account_name VARCHAR(4000)
	, account_name_formatting VARCHAR(10)
	, record_no	VARCHAR(4)
	, record_no_formatting VARCHAR(10)
	, [1] NUMERIC(28, 8), [formatting1] VARCHAR(10)	-- *** Day 1 (regardless of date)
	, [2] NUMERIC(28, 8), [formatting2] VARCHAR(10)	-- *** Day 2
	, [3] NUMERIC(28, 8), [formatting3] VARCHAR(10)	-- *** Day 3
	, [4] NUMERIC(28, 8), [formatting4] VARCHAR(10)	-- *** Day 4
	, [5] NUMERIC(28, 8), [formatting5] VARCHAR(10)	-- *** Day 5
	, [6] NUMERIC(28, 8), [formatting6] VARCHAR(10)	-- *** Day 6
	, [7] NUMERIC(28, 8), [formatting7] VARCHAR(10)	-- *** Day 7
	)
	
-- *** Determine the dates of the report
DECLARE @dt TABLE ( 
	Dt DATE
	, DayCode INT
	)

; WITH DayCodes As (
	SELECT @BeginDate Dt
	UNION ALL
	SELECT DATEADD(DAY, 1, Dt) Dt
	FROM DayCodes
	WHERE Dt < @EndDate
	)

INSERT INTO @dt
SELECT Dt, ROW_NUMBER() OVER (ORDER BY Dt) DayCode
FROM DayCodes
		
INSERT INTO @var_report_table
SELECT 1, conf.row_sequence
	, conf.account_name
	, conf.account_name_formatting
	, conf.record_no
	, conf.record_no_formatting
	, ISNULL(recs.[1], 0), conf.amt15e_formatting	-- *** In order as per existing report expression: e, f, g, a, b, c, d
	, ISNULL(recs.[2], 0), conf.amt15f_formatting
	, ISNULL(recs.[3], 0), conf.amt15g_formatting
	, ISNULL(recs.[4], 0), conf.amt15a_formatting
	, ISNULL(recs.[5], 0), conf.amt15b_formatting
	, ISNULL(recs.[6], 0), conf.amt15c_formatting
	, ISNULL(recs.[7], 0), conf.amt15d_formatting
FROM dbo.SQLTABLE_report conf
LEFT JOIN (
	SELECT row_sequence
		, [1], [2], [3], [4], [5], [6], [7] -- *** Day number
	FROM (
		SELECT d.row_sequence, dc.DayCode, d.total
		FROM #t_data d
		INNER JOIN @dt dc
		ON CONVERT(DATE, d.effective_date) = dc.Dt
		) f
	PIVOT ( SUM(f.total) FOR DayCode IN ([1], [2], [3], [4], [5], [6], [7]) ) P
	) recs
ON conf.row_sequence = recs.row_sequence

DROP TABLE IF EXISTS #t_data -- *** to clear resources as the temp table has no use beyond this point

-- *** Step #1
UPDATE @var_report_table 
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT 64 rseq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM @var_report_table
	WHERE row_sequence IN (65, 66, 67)
	) src
WHERE row_sequence = src.rseq


-- *** Step #2
UPDATE @var_report_table 
SET	[1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT row_sequence rseq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM (
		SELECT
			CASE WHEN row_sequence IN (10, 11, 13) THEN 8
				WHEN row_sequence IN (63, 64) THEN 62
				WHEN row_sequence IN (59, 132, 60) THEN 58
				END row_sequence
			, [1], [2], [3], [4], [5], [6], [7]
		FROM @var_report_table
		WHERE row_sequence IN (10, 11, 13, 63, 64, 59, 132, 60)	-- *** the ones in the CASE condition, which is based on the business unit's formula spec
		) G
	GROUP BY row_sequence
	) src
WHERE row_sequence = src.rseq


-- *** Step #3
UPDATE @var_report_table 
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT row_sequence rseq, SUM([1]) [1], SUM([2]) [2], SUM([3]) [3], SUM([4]) [4], SUM([5]) [5], SUM([6]) [6], SUM([7]) [7]
	FROM (
		SELECT
			CASE WHEN row_sequence IN (7, 8) THEN 6										-- *** #1.e.
				WHEN row_sequence IN (15, 16, 17) THEN 14								-- *** #1.f.
				WHEN row_sequence IN (19, 20, 21) THEN 18								-- *** #1.f-a.
				WHEN row_sequence IN (24, 25, 27) THEN 22								-- *** #1.f-b.
				WHEN row_sequence IN (29, 30) THEN 28									-- *** #1.g.
				WHEN row_sequence IN (50, 51, 52) THEN 49								-- *** #3.e.
				WHEN row_sequence IN (57, 58, 61, 62) THEN 56							-- *** #6.a.
				WHEN row_sequence IN (69, 70, 71) THEN 68								-- *** #6.b.
				WHEN row_sequence IN (92, 93, 94) THEN 91								-- *** #11.f.
				WHEN row_sequence IN (114, 115) THEN 113								-- *** #24.a)
				WHEN row_sequence IN (117, 118, 119, 120, 121, 122, 123) THEN 116		-- *** #24.b)
				WHEN row_sequence IN (127, 128) THEN 126								-- *** #25.a)
				END row_sequence
			, [1], [2], [3], [4], [5], [6], [7]											--*** Day number
		FROM @var_report_table	
		WHERE row_sequence IN (7, 8, 15, 16, 17, 19, 20, 21, 24, 25, 27, 29, 30, 50, 51, 52, 57, 58, 61, 62, 69, 70, 71, 92, 93, 94, 114, 115, 117, 118, 119, 120, 121, 122, 123, 127, 128)		
		) G
	GROUP BY row_sequence
	) src
WHERE row_sequence = src.rseq


-- *** Step #4
UPDATE @var_report_table 
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT row_sequence rseq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM (
		SELECT
			CASE WHEN row_sequence IN (2, 3, 4, 5, 6, 14, 18, 22, 28, 31, 32, 33) THEN 1	-- *** #1.
				WHEN row_sequence IN (35, 36, 37, 38, 39, 40) THEN  34						-- *** #2.
				WHEN row_sequence IN (42, 44, 46, 47, 49) THEN 41							-- *** #3.
				WHEN row_sequence IN (56, 68) THEN 55										-- *** #6.
				WHEN row_sequence IN (77, 79) THEN 75										-- *** #9.
				WHEN row_sequence IN (84, 86, 88, 89, 90, 91) THEN 82						-- *** #11.
				WHEN row_sequence IN (113, 116, 124) THEN 112								-- *** #24.
				WHEN row_sequence IN (126, 129) THEN 125									-- *** #25.
				END row_sequence
			, [1], [2], [3], [4], [5], [6], [7]
		FROM @var_report_table
		WHERE row_sequence IN (2, 3, 4, 5, 6, 14, 18, 22, 28, 31, 32, 33, 35, 36, 37, 38, 39, 40, 42, 44, 46, 47, 49, 56, 68, 77, 79, 84, 86, 88, 89, 90, 91, 113, 116, 124, 126, 129) -- *** the ones in the CASE condition
		) G
	GROUP BY row_sequence
	) src
WHERE row_sequence = src.rseq

-- *** Step #5
UPDATE @var_report_table 
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT row_sequence rseq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM (
		SELECT
			CASE WHEN row_sequence IN (1, 34, 41) THEN 53											-- *** #4.
				WHEN row_sequence IN (54, 55, 72, 73, 74, 75, 133, 82, 95, 96, 97) THEN 98			-- *** #15.
				WHEN row_sequence IN (112, 125) THEN 111											-- *** #23.
				END row_sequence
			, [1], [2], [3], [4], [5], [6], [7]
		FROM @var_report_table
		WHERE row_sequence IN (1, 34, 41, 54, 55, 72, 73, 74, 75, 133, 82, 95, 96, 97, 112, 125)	-- *** the ones in the CASE condition
		) G
	GROUP BY row_sequence
	) src
WHERE row_sequence = src.rseq

---------------------------------------
-- *** Schedule of Domestic Accounts --
---------------------------------------

SELECT tmp.effective_date
	, tmp.[currency]
	, tmp.entity
	, tmp.account_code
	, m.row_sequence	
	, SUM(CASE WHEN m.IsReverse = 0 Then total Else total_reverse_sign END) total
	, [status]
INTO #t_data_sda
FROM #t_data_temp tmp
INNER JOIN #t_report_mapping m
	ON tmp.account_code = m.account_code
	AND tmp.entity = m.entity
	AND tmp.currency = m.currency
	AND m.sub_report = @subreport_sda
GROUP BY tmp.effective_date, tmp.[currency], tmp.entity, tmp.account_code, m.row_sequence, [status]

DROP TABLE IF EXISTS #t_report_mapping -- *** to clear resources as the temp table has no use beyond this point

INSERT INTO @var_report_table
SELECT 3					-- *** Report identifier
	, conf.row_sequence
	, conf.account_name
	, conf.account_name_formatting
	, conf.record_no
	, conf.record_no_formatting
	, ISNULL(recs.[1], 0), conf.amt15e_formatting
	, ISNULL(recs.[2], 0), conf.amt15f_formatting
	, ISNULL(recs.[3], 0), conf.amt15g_formatting
	, ISNULL(recs.[4], 0), conf.amt15a_formatting
	, ISNULL(recs.[5], 0), conf.amt15b_formatting
	, ISNULL(recs.[6], 0), conf.amt15c_formatting
	, ISNULL(recs.[7], 0), conf.amt15d_formatting
FROM dbo.SQLTABLE_report_sda conf
LEFT JOIN (
	SELECT row_sequence, [1], [2], [3], [4], [5], [6], [7]
	FROM (
		SELECT d.row_sequence, dc.DayCode, d.total
		FROM #t_data_sda d
		INNER JOIN @dt dc
		ON CONVERT(DATE, d.effective_date) = dc.Dt
		) f
	PIVOT ( SUM(f.total) FOR DayCode IN ([1], [2], [3], [4], [5], [6], [7]) ) P
	) recs
ON conf.row_sequence = recs.row_sequence

-- *** SDA Step #1
UPDATE @var_report_table 
SET [1] = src.[1]
	, [2] = src.[2], [3] = src.[3]
	, [4] = src.[4], [5] = src.[5]
	, [6] = src.[6], [7] = src.[7]
FROM (
	SELECT row_sequence rseq, SUM([1]) [1], SUM([2]) [2], SUM([3]) [3], SUM([4]) [4], SUM([5]) [5], SUM([6]) [6], SUM([7]) [7]
	FROM (
		SELECT
			CASE WHEN row_sequence IN (10, 11, 12, 13, 14) THEN 9	-- *** a.
				WHEN row_sequence IN (4, 5, 6) THEN 3				-- *** Checks and Other Cash Items
				END row_sequence
			, [1], [2], [3], [4], [5], [6], [7]
		FROM @var_report_table
		WHERE row_sequence IN (10, 11, 12, 13, 14, 4, 5, 6)			-- *** the ones in the CASE condition
		AND report_no = 3
		) G
	GROUP BY row_sequence
	) src
WHERE row_sequence = src.rseq
AND report_no = 3

-- *** SDA Step #2
UPDATE @var_report_table 
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT row_sequence rseq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM (
		SELECT
			CASE WHEN row_sequence IN (9, 15) THEN 8	-- *** DDL (Demand, Savings, Time)
				END row_sequence
			, [1], [2], [3], [4], [5], [6], [7]
		FROM @var_report_table
		WHERE row_sequence IN (9, 15)					-- *** the ones in the CASE condition
		AND report_no = 3
		) G
	GROUP BY row_sequence
	) src
WHERE row_sequence = src.rseq
AND report_no = 3
	
DECLARE @reserves TABLE (
	row_sequence INT
	, account_name VARCHAR(500)
	, account_name_formatting VARCHAR(10)
	, [1] NUMERIC(28, 8), [formatting1] VARCHAR(10)
	, [2] NUMERIC(28, 8), [formatting2] VARCHAR(10)
	, [3] NUMERIC(28, 8), [formatting3] VARCHAR(10)
	, [4] NUMERIC(28, 8), [formatting4] VARCHAR(10)
	, [5] NUMERIC(28, 8), [formatting5] VARCHAR(10)
	, [6] NUMERIC(28, 8), [formatting6] VARCHAR(10)
	, [7] NUMERIC(28, 8), [formatting7] VARCHAR(10)
	, aveamt NUMERIC(28, 8), weekly_avg_formatting VARCHAR(10)
	)
		
-- *** Report: Pre-build
INSERT INTO @reserves (row_sequence
	, account_name, account_name_formatting
	, [1], [formatting1]
	, [2], [formatting2]
	, [3], [formatting3]
	, [4], [formatting4]
	, [5], [formatting5]
	, [6], [formatting6]
	, [7], [formatting7]
	, weekly_avg_formatting)
SELECT r.row_sequence, r.account_name
	, r.account_name_formatting		
	, c.[1], r.amt1e_formatting	-- *** IN order as per existing report expression: e, f, g, a, b, c, d
	, c.[2], r.amt1f_formatting
	, c.[3], r.amt1g_formatting
	, c.[4], r.amt1a_formatting
	, c.[5], r.amt1b_formatting
	, c.[6], r.amt1c_formatting
	, c.[7], r.amt1d_formatting
	, r.weekly_avg_formatting
FROM (
	SELECT row_sequence
		, account_name
		-- *** matches
		, CASE row_sequence
			WHEN 2 THEN 57		-- *** DD
			WHEN 3 THEN 73		-- *** Add: Due to Local (f)
			WHEN 5 THEN 3		-- *** Less: Due from Local - Clearing 
			WHEN 6 THEN 35		-- *** Less: Due from Local - Demand 
			WHEN 8 THEN 130		-- *** Less: DD - Banks 
			WHEN 15 THEN 58		-- *** SD
			WHEN 16 THEN 63		-- *** TD
			WHEN 18 THEN 65		-- *** LTNCD 1
			WHEN 19 THEN 66		-- *** LTNCD 2
			WHEN 24 THEN 65		-- *** LTNCD of TD (1)
			WHEN 25 THEN 66		-- *** LTNCD of TD (2)
			WHEN 26 THEN 77		-- *** DS evidenced by Repo
			WHEN 27 THEN 80		-- *** IB - Call
			WHEN 28 THEN 67		-- *** Due to HO/Br/Ag Abroad
			WHEN 29 THEN 133	-- *** BP

			WHEN 33 THEN 65		-- *** LTNCD 1 (4%) - raw
			WHEN 34 THEN 66		-- *** LTNCD 2 (4%) - raw
			WHEN 35 THEN 77		-- *** DS evidenced by Repo (0%) - raw
			WHEN 36 THEN 80		-- *** IB - Call (0%) - raw
			WHEN 37 THEN 67		-- *** Due to HO/Br/Agen.(17%) - raw				
			WHEN 38 THEN 133	-- *** BP (3%) - raw
		ELSE 0 END report_match
		, account_name_formatting
		, '' record_no_formatting
		, amt1e_formatting
		, amt1f_formatting
		, amt1g_formatting
		, amt1a_formatting
		, amt1b_formatting
		, amt1c_formatting
		, amt1d_formatting			
		, weekly_avg_formatting
	FROM dbo.SQLTABLE_report_reserves_comp
	) r
LEFT JOIN @var_report_table c
ON r.report_match = c.row_sequence
	
UPDATE @reserves
SET [1] = CASE row_sequence																-- *** Day 1
		WHEN 4 THEN ( SELECT SUM([1]) FROM @reserves WHERE row_sequence IN (2, 3) )		-- *** Total : DD/DT (a)
		WHEN 7 THEN ( SELECT SUM([1]) FROM @reserves WHERE row_sequence IN (5, 6) )		-- *** Due from Local - Clearing and Demand (b)	
		WHEN 17 THEN ( SELECT SUM([1]) FROM @reserves WHERE row_sequence IN (18, 19) )	-- *** Total : DD ( c )	
		WHEN 33 THEN [1] * 0.04															-- *** LTNCD 1 - computed
		WHEN 34 THEN [1] * 0.04 														-- *** LTNCD 2 - computed
		WHEN 35 THEN [1] * 0															-- *** DS (0%) - computed
		WHEN 36 THEN [1] * 0															-- *** IB - Call (0%) - computed
		WHEN 37 THEN [1] * 0.17															-- *** Due to HO/Br/Ag (17%) - computed
		WHEN 38 THEN [1] * 0.03															-- *** BP (3%) - computed
		ELSE [1] END
	, [2] = CASE row_sequence															-- *** Day 2
		WHEN 4 THEN ( SELECT SUM([2]) FROM @reserves WHERE row_sequence IN (2, 3) )
		WHEN 7 THEN ( SELECT SUM([2]) FROM @reserves WHERE row_sequence IN (5, 6) )
		WHEN 17 THEN ( SELECT SUM([2]) FROM @reserves WHERE row_sequence IN (18, 19) )
		WHEN 33 THEN [2] * 0.04
		WHEN 34 THEN [2] * 0.04
		WHEN 35 THEN [2] * 0
		WHEN 36 THEN [2] * 0
		WHEN 37 THEN [2] * 0.17
		WHEN 38 THEN [2] * 0.03
		ELSE [2] END
	, [3] = CASE row_sequence															-- *** Day 3
		WHEN 4 THEN ( SELECT SUM([3]) FROM @reserves WHERE row_sequence IN (2, 3) )
		WHEN 7 THEN ( SELECT SUM([3]) FROM @reserves WHERE row_sequence IN (5, 6) )
		WHEN 17 THEN ( SELECT SUM([3]) FROM @reserves WHERE row_sequence IN (18, 19) )
		WHEN 33 THEN [3] * 0.04
		WHEN 34 THEN [3] * 0.04
		WHEN 35 THEN [3] * 0
		WHEN 36 THEN [3] * 0
		WHEN 37 THEN [3] * 0.17
		WHEN 38 THEN [3] * 0.03
		ELSE [3] END
	, [4] = CASE row_sequence															-- *** Day 4
		WHEN 4 THEN ( SELECT SUM([4]) FROM @reserves WHERE row_sequence IN (2, 3) )
		WHEN 7 THEN ( SELECT SUM([4]) FROM @reserves WHERE row_sequence IN (5, 6) )
		WHEN 17 THEN ( SELECT SUM([4]) FROM @reserves WHERE row_sequence IN (18, 19) )
		WHEN 33 THEN [4] * 0.04
		WHEN 34 THEN [4] * 0.04
		WHEN 35 THEN [4] * 0
		WHEN 36 THEN [4] * 0
		WHEN 37 THEN [4] * 0.17
		WHEN 38 THEN [4] * 0.03
		ELSE [5] END
	, [5] = CASE row_sequence															-- *** Day 2
		WHEN 4 THEN ( SELECT SUM([5]) FROM @reserves WHERE row_sequence IN (2, 3) )
		WHEN 7 THEN ( SELECT SUM([5]) FROM @reserves WHERE row_sequence IN (5, 6) )
		WHEN 17 THEN ( SELECT SUM([5]) FROM @reserves WHERE row_sequence IN (18, 19) )
		WHEN 33 THEN [5] * 0.04
		WHEN 34 THEN [5] * 0.04
		WHEN 35 THEN [5] * 0
		WHEN 36 THEN [5] * 0
		WHEN 37 THEN [5] * 0.17
		WHEN 38 THEN [5] * 0.03
		ELSE [5] END		
	, [6] = CASE row_sequence															-- *** Day 6
		WHEN 4 THEN ( SELECT SUM([6]) FROM @reserves WHERE row_sequence IN (2, 3) )
		WHEN 7 THEN ( SELECT SUM([6]) FROM @reserves WHERE row_sequence IN (5, 6) )
		WHEN 17 THEN ( SELECT SUM([6]) FROM @reserves WHERE row_sequence IN (18, 19) )
		WHEN 33 THEN [6] * 0.04
		WHEN 34 THEN [6] * 0.04
		WHEN 35 THEN [6] * 0
		WHEN 36 THEN [6] * 0
		WHEN 37 THEN [6] * 0.17
		WHEN 38 THEN [6] * 0.03
		ELSE [6] END		 
	, [7] = CASE row_sequence															-- *** Day 7
		WHEN 4 THEN ( SELECT SUM([7]) FROM @reserves WHERE row_sequence IN (2, 3) )
		WHEN 7 THEN ( SELECT SUM([7]) FROM @reserves WHERE row_sequence IN (5, 6) )
		WHEN 17 THEN ( SELECT SUM([7]) FROM @reserves WHERE row_sequence IN (18, 19) )
		WHEN 33 THEN [7] * 0.04
		WHEN 34 THEN [7] * 0.04
		WHEN 35 THEN [7] * 0
		WHEN 36 THEN [7] * 0
		WHEN 37 THEN [7] * 0.17
		WHEN 38 THEN [7] * 0.03
		ELSE [7] END
WHERE row_sequence IN (4, 7, 17, 33, 34, 35, 36, 37, 38) -- *** the ones in the CASE condition


-- *** Less: Net Due (e)
-- *** Prerequisite of Total : DD - Banks and Net DT Banks (c)
UPDATE @reserves
SET [1] = src_matrix.[1]
	, [2] = src_matrix.[2]
	, [3] = src_matrix.[3]
	, [4] = src_matrix.[4]
	, [5] = src_matrix.[5]
	, [6] = src_matrix.[6]
	, [7] = src_matrix.[7]
FROM (
	SELECT 9 seq
		, CASE WHEN [C15].[1] > [C11].[1] THEN 0 ELSE [C11].[1] - [C15].[1] END [1]
		, CASE WHEN [C15].[2] > [C11].[2] THEN 0 ELSE [C11].[2] - [C15].[2] END [2]
		, CASE WHEN [C15].[3] > [C11].[3] THEN 0 ELSE [C11].[3] - [C15].[3] END [3]
		, CASE WHEN [C15].[4] > [C11].[4] THEN 0 ELSE [C11].[4] - [C15].[4] END [4]
		, CASE WHEN [C15].[5] > [C11].[5] THEN 0 ELSE [C11].[5] - [C15].[5] END [5]
		, CASE WHEN [C15].[6] > [C11].[6] THEN 0 ELSE [C11].[6] - [C15].[6] END [6]
		, CASE WHEN [C15].[7] > [C11].[7] THEN 0 ELSE [C11].[7] - [C15].[7] END [7]
	FROM @reserves [C15]
	LEFT JOIN (
		SELECT 7 row_sequence, [1], [2], [3], [4], [5], [6], [7]
		FROM @reserves
		WHERE row_sequence = 3
		) [C11]
	ON [C15].row_sequence = [C11].row_sequence
	WHERE [C15].row_sequence IN (7)
	) src_matrix
WHERE row_sequence = src_matrix.seq


-- *** Total : DD - Banks and Net DT Banks (c)
-- *** Prerequisite of DD subject to Reserves (d) **
UPDATE @reserves
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT 10 seq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM @reserves 
	WHERE row_sequence IN (8, 9)
	) src
WHERE row_sequence = src.seq


-- *** DD subject to Reserves (d) **
-- *** Prerequisite of DL (12%) and Total DL Subject to Reserves
UPDATE @reserves
SET [1] = src_matrix.[1]
	, [2] = src_matrix.[2]
	, [3] = src_matrix.[3]
	, [4] = src_matrix.[4]
	, [5] = src_matrix.[5]
	, [6] = src_matrix.[6]
	, [7] = src_matrix.[7]
FROM (
	SELECT 11 seq
		, CASE WHEN [C15].[1] < [C18].[1] THEN [C12].[1] - [C15].[1] ELSE [C12].[1] - [C18].[1] END [1]
		, CASE WHEN [C15].[2] < [C18].[2] THEN [C12].[2] - [C15].[2] ELSE [C12].[2] - [C18].[2] END [2]
		, CASE WHEN [C15].[3] < [C18].[3] THEN [C12].[3] - [C15].[3] ELSE [C12].[3] - [C18].[3] END [3]
		, CASE WHEN [C15].[4] < [C18].[4] THEN [C12].[4] - [C15].[4] ELSE [C12].[4] - [C18].[4] END [4]
		, CASE WHEN [C15].[5] < [C18].[5] THEN [C12].[5] - [C15].[5] ELSE [C12].[5] - [C18].[5] END [5]
		, CASE WHEN [C15].[6] < [C18].[6] THEN [C12].[6] - [C15].[6] ELSE [C12].[6] - [C18].[6] END [6]
		, CASE WHEN [C15].[7] < [C18].[7] THEN [C12].[7] - [C15].[7] ELSE [C12].[7] - [C18].[7] END [7]
	FROM @reserves [C15] -- ***  Due from LB - Clearing and Demand (b)
	LEFT JOIN (
		SELECT 7 row_sequence, [1], [2], [3], [4], [5], [6], [7]
		FROM @reserves
		WHERE row_sequence = 10  -- *** Total : DD - Banks and Net DT Banks ( c )
		) [C18]
	ON [C15].row_sequence = [C18].row_sequence
	LEFT JOIN (
		SELECT 7 row_sequence, [1], [2], [3], [4], [5], [6], [7]
		FROM @reserves
		WHERE row_sequence = 4 -- *** Total : DD/DT Local Banks (a)
		) [C12]
	ON [C15].row_sequence = [C12].row_sequence
	WHERE [C15].row_sequence IN (7)
	) src_matrix
WHERE row_sequence = src_matrix.seq


UPDATE @reserves
SET [1] = CASE WHEN src.seq = 32 THEN src.[1] * 0.12 ELSE src.[1] END
	, [2] = CASE WHEN src.seq = 32 THEN src.[2] * 0.12 ELSE src.[2] END
	, [3] = CASE WHEN src.seq = 32 THEN src.[3] * 0.12 ELSE src.[3] END
	, [4] = CASE WHEN src.seq = 32 THEN src.[4] * 0.12 ELSE src.[4] END
	, [5] = CASE WHEN src.seq = 32 THEN src.[5] * 0.12 ELSE src.[5] END
	, [6] = CASE WHEN src.seq = 32 THEN src.[6] * 0.12 ELSE src.[6] END
	, [7] = CASE WHEN src.seq = 32 THEN src.[7] * 0.12 ELSE src.[7] END
FROM (
	SELECT 32 seq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM @reserves 
	WHERE row_sequence IN (11, 15, 16) -- *** DL (12%): Prerequsite of TOTAL REQUIRED RESERVES
	UNION
	SELECT 21 seq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM @reserves 
	WHERE row_sequence IN (11, 15, 16, 17) -- *** Total DL Subject to Reserves
	) src
WHERE row_sequence = src.seq

-- *** TOTAL REQUIRED RESERVES
UPDATE @reserves
SET [1] = src.[1]
	, [2] = src.[2]
	, [3] = src.[3]
	, [4] = src.[4]
	, [5] = src.[5]
	, [6] = src.[6]
	, [7] = src.[7]
FROM (
	SELECT 39 seq
		, SUM([1]) [1]
		, SUM([2]) [2]
		, SUM([3]) [3]
		, SUM([4]) [4]
		, SUM([5]) [5]
		, SUM([6]) [6]
		, SUM([7]) [7]
	FROM @reserves 
	WHERE row_sequence BETWEEN 32 AND 38
	) src
WHERE row_sequence = src.seq

-- *** Get the weekly average if one amount is greater than 0
UPDATE @reserves
SET aveamt = CASE WHEN [1] Is Null THEN Null ELSE ([1] + [2] + [3] + [4] + [5] + [6] + [7])/7 END

-- *** Put a default value (0) to the rows with account names but no values
UPDATE @reserves
SET [1] = 0
	, [2] = 0
	, [3] = 0
	, [4] = 0
	, [5] = 0
	, [6] = 0
	, [7] = 0
WHERE row_sequence IN (41, 43, 44, 47, 50, 53, 54, 55, 61, 62, 63, 65, 69)
	
	
---- *** Merge the three result sets that share the same source
		
--------------------
--*** MAIN REPORT --
--------------------
	
SELECT report_no -- *** Identifier for the main report
	, row_sequence	
	, account_name, account_name_formatting
	, record_no, record_no_formatting
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([1], 0) END [1], [formatting1]
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([2], 0) END [2], [formatting2]
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([3], 0) END [3], [formatting3]
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([4], 0) END [4], [formatting4]
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([5], 0) END [5], [formatting5]
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([6], 0) END [6], [formatting6]
	, CASE WHEN LEN(LTRIM(ISNULL(record_no, ''))) < 1 THEN NULL ELSE ISNULL([7], 0) END [7], [formatting7]

	, Null aveamt, Null weekly_avg_formatting
FROM @var_report_table recs
WHERE row_sequence NOT IN (
	45				-- *** Remove as per message of BU on 2022-09-20
	, 78, 80, 81	-- *** Not in the mapping based on Revised BSP Circular - Nov. 2021 (email received from XXXXX on 2022-09-19)
	)
	
UNION

SELECT 2 report_no -- *** Identifier for the reserves report
	, CONVERT(NUMERIC(5,1), row_sequence) row_sequence
	, account_name, account_name_formatting
	, Null record_no, Null record_no_formatting
	, [1], [formatting1]
	, [2], [formatting2]
	, [3], [formatting3]
	, [4], [formatting4]
	, [5], [formatting5]
	, [6], [formatting6]
	, [7], [formatting7]
	, aveamt, weekly_avg_formatting
FROM @reserves
WHERE row_sequence NOT BETWEEN 48 AND 69 AND row_sequence <> 27-- *** Not in the mapping based on Revised BSP Circular - Nov. 2021
		
ORDER BY report_no, row_sequence
