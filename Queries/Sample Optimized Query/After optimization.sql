--*** Excerpt from SP

SET @sqlcmd = 
		'WITH vals AS (' + @nl +
		'	SELECT DISTINCT val_type' + @nl +
		'	FROM dbo.SQLTABLE_codes' + @nl +	--*** Mapping table (recommended design should be 3 base tables - not normalized)
		'	WHERE is_active = 1' + @nl +
CASE WHEN @account_code IS NOT NULL THEN 
		'	AND account_code = ''' + @account_code + ''''
		ELSE '' END + @nl +
		'	)' + @nl +
		'SELECT effective_date	= ''' + CONVERT(VARCHAR(50), @effective_date,120) + '''' + @nl +
		'	, account_code		= ac.account_code' + @nl +
		'	, profit_ctr		= ln.profit_ctr' + @nl +
		'	, entity			= ln.entity' + @nl +
		'	, currency			= ln.currency' + @nl +
		'	, deal_id			= ln.deal_id' + @nl +
		'	, _balance			= SUM(ISNULL(lv.amount, 0))' + @nl +
		'FROM dbo.SQLTABLE_loan ln (NOLOCK)' + @nl +
		'INNER JOIN dbo.SQLTABLE_loan_val lv (NOLOCK)' + @nl +
		'	ON ln.deal_id = lv.deal_id' + @nl +
		'	AND ln.entity = lv.entity' + @nl +
		'	AND lv.val_date = ''' + CONVERT(VARCHAR(50), @effective_date,120) + '''' + @nl +
		'INNER JOIN vals vl' + @nl + --*** val types in the mapping table are the only ones that must be taken
		'	ON lv.val_type = vl.val_type' + @nl +
		'INNER JOIN dbo.SQLTABLE_loan_property lp (NOLOCK)' + @nl +
		'	ON lp.deal_id = ln.deal_id' + @nl +
		'	AND lp.entity = ln.entity' + @nl +
		'	AND lp.property_name = ''PRODUCT_TYPE''' + @nl +
		'	AND ''' + CONVERT(VARCHAR(50), @effective_date,120) + ''' BETWEEN lp.start_validity_date AND lp.end_validity_date' + @nl +
CASE WHEN @profit_ctr_group IS NOT NULL THEN
		'INNER JOIN dbo.SQLTABLE_grouping pcg' + @nl +
		'	ON pcg.profit_ctr = ln.profit_ctr'+ @nl +
		'	AND pcg.profit_ctr_group = ''' + @profit_ctr_group + ''''
		ELSE '' END + @nl +
		'LEFT JOIN dbo.SQLTABLE_acct_codes ac' + @nl + --*** val type is filled but the product description has blanks
		'ON lv.val_type = ac.val_type' + @nl +
		'	AND lp.property_value = ac.product_description' + @nl +
		'WHERE ln.deal_type = ''LN'' ' + @nl +
		'  AND ''' + CONVERT(varchar(50), @effective_date,120) + '''  BETWEEN ln.start_validity_date AND ln.end_validity_date' + @nl +
CASE WHEN @account_code IS NOT NULL
		THEN '	AND account_code = ''' + @account_code + ''''
		ELSE '' END + @nl +
CASE WHEN @profit_ctr IS NOT NULL THEN 
		'  AND ln.profit_ctr = ''' + @profit_ctr + ''''
		ELSE '' END + @nl +
CASE WHEN @currency IS NOT NULL THEN 
		'  AND ln.currency = ''' + @currency + ''''
		ELSE '' END + @nl +
CASE WHEN @entity IS NOT NULL THEN 
		'  AND ln.entity = ''' + @entity + '''' 
		ELSE '' END + @nl +
	
		'GROUP BY ac.account_code' + @nl +
		'	, ln.profit_ctr' + @nl +
		'	, ln.entity' + @nl +
		'	, ln.deal_id' + @nl +
		'	, ln.currency;'

INSERT INTO #tmp_sl_data
EXEC sys.sp_executesql @sqlcmd

--------------------------------
--*** Fetch all GL balances
--------------------------------
--*** SET BASED OPERATION replaced the CURSOR - used CTE to remove it
SET @sqlcmd =
		'WITH acct_code AS (' + @nl + --*** CTE to fetch the mapped GL codes that exist in the retrieved SL data
		'	SELECT DISTINCT account_code' + @nl +
		'	FROM #tmp_sl_data' + @nl +
		'	)' + @nl +
		'SELECT effective_date = db.effective_date' + @nl +
		'	  , account_code   = ky.account_code' + @nl +
		'	  , profit_ctr  = ky.profit_ctr' + @nl +
		'	  , entity         = ky.entity' + @nl +
		'	  , currency       = db.currency' + @nl +
		'	  , deal_id        = ky.deal_id' + @nl +
		'	  , o_balance    = SUM(db.ytd_ccy_amount)' + @nl +
		'	  , t_balance    = 0' + @nl +
		'FROM dbo.SQLTABLE_balance db (NOLOCK)' + @nl + --*** hundreds of millions/billions of data
		'INNER JOIN dbo.SQLTABLE_key ky (NOLOCK)' + @nl +
		'	ON ky.daily_ed_key = db.daily_ed_key' + @nl +
		'INNER JOIN dbo.SQLTABLE_entity en (NOLOCK)' + @nl +
		'	ON ky.entity = en.entity' + @nl +
		'INNER JOIN acct_code acc' + @nl +
		'	ON ky.account_code = acc.account_code' + @nl +
CASE WHEN @profit_ctr_group IS NOT NULL THEN
		'INNER JOIN dbo.SQLTABLE_profit_ctr pcg' + @nl +
		'	ON pcg.profit_ctr = ky.profit_ctr'+ @nl +
		'	AND pcg.profit_ctr_group = ''' + @profit_ctr_group + ''''
		ELSE '' END + @nl +
		'WHERE db.domain_id NOT IN (13, 14)' + @nl +
		'  AND ky.amount_class = ''ACT''' + @nl +
		'  AND db.effective_date = ''' + CONVERT(VARCHAR(50), @effective_date,120) + '''' + @nl +
CASE WHEN @profit_ctr IS NOT NULL THEN 
		'  AND ky.profit_ctr = ''' + @profit_ctr + ''''
		ELSE '' END + @nl +
CASE WHEN @currency IS NOT NULL THEN
		'  AND db.currency = ''' + @currency + '''' 
		ELSE '' END + @nl +
CASE WHEN @entity IS NOT NULL THEN '  AND ky.entity = ''' + @entity + ''''
		ELSE '' END + @nl +
	
		'GROUP BY ky.account_code' + @nl +
		'	, db.effective_date' + @nl +
		'	, ky.deal_id' + @nl +
		'	, ky.profit_ctr' + @nl +
		'	, ky.entity' + @nl +
		'	, db.currency;'
	
INSERT INTO #tmp_gl_balances
EXEC sys.sp_executesql @sqlcmd
	
DROP TABLE IF EXISTS #tmp_all_balances;

--------------------------------------------
--*** Records that exists in both GL and SL tables
--------------------------------------------

-- *** OTHER CODES