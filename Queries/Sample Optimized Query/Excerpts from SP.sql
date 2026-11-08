/*
=================================================================================
*** OPTIMIZATION PROJECT ***
---------------------------------------------------------------------------------
The existing stored procedure (SP) uses a CURSOR to query records from the same 
table multiple times. Its execution time is approximately 1–2 hours, depending on
the time of day and system load.

Original code below:
---------------------------------------------------------------------------------

IF CURSOR_STATUS('global', 'ln_gl_acct_cursor') >= -1
BEGIN
	CLOSE ln_gl_acct_cursor;
	DEALLOCATE ln_gl_acct_cursor;
END

DECLARE ln_gl_acct_cursor CURSOR FOR
SELECT account_code, valuation_type, product_description
    FROM dbo.SQLTABLE_codes
WHERE active = 1
	AND  (account_code = @account_code OR @account_code IS NULL)
ORDER BY mpg_id;

OPEN ln_gl_acct_cursor

FETCH NEXT FROM ln_gl_acct_cursor INTO @account_code_mpg, @valuation_type, @product_description

WHILE @@FETCH_STATUS = 0
BEGIN

	TRUNCATE TABLE #tmp_sl_data;
	TRUNCATE TABLE #tmp_gl_balances;

	//////////////

END
CLOSE ln_gl_acct_cursor;
DEALLOCATE ln_gl_acct_cursor;

*/

-- *** A set based operation replaced the CURSOR loop from the original stored proc. A CTE is used to fetch all the mapped codes THEN an INNER JOIN is used to get the desired results.

DECLARE @parameters NVARCHAR(MAX) =  -- *** internal SP variables
	 '@edate DATETIME
	, @pcrgp INT = NULL
	, @acode VARCHAR(50) = NULL
	, @prctr VARCHAR(50) = NULL
	, @curcy VARCHAR(50) = NULL
	, @entty VARCHAR(50) = NULL'

DECLARE @sqlcmd NVARCHAR(MAX)

SET @sqlcmd = 
	'WITH vals AS (' + @nl +
	'	SELECT DISTINCT val_type' + @nl +
	'	FROM dbo.SQLTABLE_codes' + @nl +
	'	WHERE is_active = 1' + @nl +
CASE WHEN @account_code IS NOT NULL
	THEN  '	AND account_code = ''' + @account_code + ''''
	ELSE '' END + @nl +
	'	)' + @nl +
	'SELECT effective_date = @edate' + @nl +
	'	, account_code = ac.account_code' + @nl +
	'	, profit_ctr = ln.profit_ctr' + @nl +
	'	, entity = ln.entity' + @nl +
	'	, currency = ln.currency' + @nl +
	'	, deal_id = ln.deal_id' + @nl +
	'	, t_balance = SUM(ISNULL(lv.amount, 0))' + @nl +
	'FROM dbo.SQLTABLE_loan ln (NOLOCK)' + @nl +
	'INNER JOIN dbo.SQLTABLE_loan_val lv (NOLOCK)' + @nl +
	'	ON ln.deal_id = lv.deal_id' + @nl +
	'	AND ln.entity = lv.entity' + @nl +
	'	AND lv.val_date = @edate' + @nl +
	'INNER JOIN vals vl' + @nl +
	'	ON lv.val_type = vl.val_type' + @nl +
	'INNER JOIN dbo.SQLTABLE_loan_property lp (NOLOCK)' + @nl +
	'	ON lp.deal_id = ln.deal_id' + @nl +
	'	AND lp.entity = ln.entity' + @nl +
	'	AND lp.property_name = ''PRODUCT_TYPE''' + @nl +
	'	AND @edate BETWEEN lp.start_validity_date AND lp.end_validity_date' + @nl +
CASE WHEN @profit_centre_group IS NOT NULL 
	THEN 'INNER JOIN dbo.SQLTABLE_grouping pcg' + @nl +
	'	ON pcg.profit_ctr = ln.profit_ctr'+ @nl +
	'	AND pcg.profit_ctr_group = @pcrgp' + @nl
	ELSE '' END +
	'LEFT JOIN dbo.SQLTABLE_acct_codes ac' + @nl +
	'ON lv.val_type = ac.val_type' + @nl +
	'	AND lp.property_value = ac.product_description' + @nl +
	'WHERE ln.deal_type = ''LN'' ' + @nl +
	'  AND @edate  BETWEEN ln.start_validity_date AND ln.end_validity_date' + @nl +
CASE WHEN @account_code IS NOT NULL
	THEN '  AND account_code = @acode'
	ELSE '' END + @nl +
CASE WHEN @profit_centre IS NOT NULL
	THEN '  AND ln.profit_ctr = @prctr'
	ELSE '' END + @nl +
CASE WHEN @currency IS NOT NULL
	THEN '  AND ln.currency = @curcy'
	ELSE '' END + @nl +
CASE WHEN @entity IS NOT NULL 
	THEN '  AND ln.entity = @entty' 
	ELSE '' END + @nl +
	'GROUP BY ac.account_code' + @nl +
	'	, ln.profit_ctr' + @nl +
	'	, ln.entity' + @nl +
	'	, ln.deal_id' + @nl +
	'	, ln.currency;'

INSERT INTO #tmp_sl_data
EXEC sys.sp_executesql 
	  @stmt		= @sqlcmd
	, @params	= @parameters
	, @edate	= @effective_date
	, @acode	= @account_code
	, @prctr	= @profit_centre
	, @pcrgp	= @profit_centre_group
	, @entty	= @entity
	, @curcy	= @currency

SET @sqlcmd =
	'WITH acct_code AS (' + @nl +
	'	SELECT DISTINCT account_code' + @nl +
	'	FROM #tmp_sl_data' + @nl +
	'	)' + @nl +
	'SELECT effective_date = db.effective_date' + @nl +
	'	  , account_code = ky.account_code' + @nl +
	'	  , profit_ctr = ky.profit_ctr' + @nl +
	'	  , entity = ky.entity' + @nl +
	'	  , currency = db.currency' + @nl +
	'	  , deal_id = ky.deal_id' + @nl +
	'	  , o_balance = SUM(db.ytd_ccy_amount)' + @nl +
	'	  , t_balance = 0' + @nl +
	'FROM dbo.SQLTABLE_balance db (NOLOCK)' + @nl + -- *** ~25M records per day 
	'INNER JOIN dbo.SQLTABLE_key ky (NOLOCK)' + @nl +
	'	ON ky.SQLTABLE_key = db.daily_key' + @nl +
	'INNER JOIN dbo.SQLTABLE_entity en (NOLOCK)' + @nl +
	'	ON ky.entity = en.entity' + @nl +
	'INNER JOIN acct_code acc' + @nl +
	'	ON ky.account_code = acc.account_code' + @nl +
CASE WHEN @profit_centre_group IS NOT NULL 
	THEN
		'INNER JOIN dbo.SQLTABLE_profit_ctr pcg' + @nl +
		'  ON pcg.profit_ctr = ky.profit_ctr'+ @nl +
		'  AND pcg.profit_ctr_group = @pcrgp'
	ELSE '' END +
	'WHERE db.domain_id NOT IN (13, 14)' + @nl +
	'  AND ky.amount_class = ''ACT''' + @nl +
	'  AND db.effective_date = @edate' + @nl +
CASE WHEN @profit_centre IS NOT NULL THEN 
		'  AND ky.profit_ctr = @prctr'
		ELSE '' END + @nl +
CASE WHEN @currency IS NOT NULL THEN
		'  AND db.currency = @curcy' 
		ELSE '' END + @nl +
CASE WHEN @entity IS NOT NULL THEN '  AND ky.entity = @entty'
		ELSE '' END + @nl +
		'GROUP BY ky.account_code' + @nl +
		'	, db.effective_date' + @nl +
		'	, ky.deal_id' + @nl +
		'	, ky.profit_ctr' + @nl +
		'	, ky.entity' + @nl +
		'	, db.currency;'
	
INSERT INTO #tmp_gl_balances
EXEC sys.sp_executesql 
	  @stmt		= @sqlcmd
	, @params	= @parameters
	, @edate	= @effective_date
	, @acode	= @account_code
	, @prctr	= @profit_centre
	, @pcrgp	= @profit_centre_group
	, @entty	= @entity
	, @curcy	= @currency
