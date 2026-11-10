/*
=================================================================================
*** OPTIMIZATION PROJECT ***
---------------------------------------------------------------------------------
The existing stored procedure (SP) uses a CURSOR to query records from the same 
table multiple times. Its execution time is approximately 1–2 hours, depending on
the time of day and system load.

Original code below:
---------------------------------------------------------------------------------

IF CURSOR_STATUS('global', 'gl_accounts') >= -1
BEGIN
	CLOSE gl_accounts;
	DEALLOCATE gl_accounts;
END

DECLARE gl_accounts CURSOR FOR
SELECT account_id, val_type, product_description
    FROM dbo.SqlTable_codes
WHERE active = 1
	AND  (account_id = @account_id OR @account_id IS NULL)
ORDER BY mpg_id;

OPEN gl_accounts

FETCH NEXT FROM gl_accounts INTO @account_id_mpg, @val_type, @product_description

WHILE @@FETCH_STATUS = 0
BEGIN

	TRUNCATE TABLE #tmp_sl_data;
	TRUNCATE TABLE #tmp_gl_balances;

	//////////////

END
CLOSE gl_accounts;
DEALLOCATE gl_accounts;

*/


-- *** A set based operation replaced the CURSOR loop from the original stored proc. A CTE is used to fetch all the mapped codes THEN an INNER JOIN is used to get the desired results.
DECLARE @parameters NVARCHAR(MAX) =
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
		'	FROM dbo.SqlTable_codes' + @nl +
		'	WHERE is_active = 1' + @nl +
	CASE WHEN @account_id IS NOT NULL
		THEN  '	AND account_id = ''' + @account_id + ''''
		ELSE '' END + @nl +
		'	)' + @nl +
		'SELECT effective_date	= @edate' + @nl +
		'	, account_id		= ac.account_id' + @nl +
		'	, p_center			= ln.p_center' + @nl +
		'	, enty				= ln.enty' + @nl +
		'	, currency			= ln.currency' + @nl +
		'	, d_id				= ln.d_id' + @nl +
		'	, t_balance			= SUM(ISNULL(lv.amount, 0))' + @nl +
		'FROM dbo.SqlTable_loan AS ln (NOLOCK)' + @nl +
		'INNER JOIN dbo.SqlTable_loan_val AS lv (NOLOCK)' + @nl +
		'	ON ln.d_id	= lv.d_id' + @nl +
		'	AND ln.enty	= lv.enty' + @nl +
		'	AND lv.val_date	= @edate' + @nl +
		'INNER JOIN vals AS vl' + @nl +
		'	ON lv.val_type	= vl.val_type' + @nl +
		'INNER JOIN dbo.SqlTable_loan_property AS lp (NOLOCK)' + @nl +
		'	ON lp.d_id		= ln.d_id' + @nl +
		'	AND lp.enty		= ln.enty' + @nl +
		'	AND lp.property	= ''PRODUCT_TYPE''' + @nl +
		'	AND @edate BETWEEN lp.start_date AND lp.end_date' + @nl +
	CASE WHEN @p_centre_group IS NOT NULL 
		THEN 'INNER JOIN dbo.SqlTable_group pcg' + @nl +
		'	ON pcg.p_center = ln.p_center'+ @nl +
		'	AND pcg.p_center_group = @pcrgp' + @nl
		ELSE '' END +
		'LEFT JOIN dbo.SqlTable_acct_codes ac' + @nl +
		'ON lv.val_type = ac.val_type' + @nl +
		'	AND lp.property_value = ac.product_description' + @nl +
		'WHERE ln.d_type = ''LN'' ' + @nl +
		'  AND @edate  BETWEEN ln.start_date AND ln.end_date' + @nl +
	CASE WHEN @account_id IS NOT NULL
		THEN '  AND account_id = @acode'
		ELSE '' END + @nl +
	CASE WHEN @p_centre IS NOT NULL
		THEN '  AND ln.p_center = @prctr'
		ELSE '' END + @nl +
	CASE WHEN @currency IS NOT NULL
		THEN '  AND ln.currency = @curcy'
		ELSE '' END + @nl +
	CASE WHEN @enty IS NOT NULL 
		THEN '  AND ln.enty = @entty' 
		ELSE '' END + @nl +
		'GROUP BY ac.account_id' + @nl +
		'	, ln.p_center' + @nl +
		'	, ln.enty' + @nl +
		'	, ln.d_id' + @nl +
		'	, ln.currency;'

INSERT INTO #tmp_sl_data
EXEC sys.sp_executesql 
	  @stmt		= @sqlcmd
	, @params	= @parameters
	, @edate	= @effective_date
	, @acode	= @account_id
	, @prctr	= @p_centre
	, @pcrgp	= @p_centre_group
	, @entty	= @enty
	, @curcy	= @currency

SET @sqlcmd =
	'WITH acct_code AS (' + @nl +
	'	SELECT DISTINCT account_id' + @nl +
	'	FROM #tmp_sl_data' + @nl +
	'	)' + @nl +
	'SELECT effective_date	= db.effective_date' + @nl +
	'	  , account_id		= ky.account_id' + @nl +
	'	  , p_center		= ky.p_center' + @nl +
	'	  , enty			= ky.enty' + @nl +
	'	  , currency		= db.currency' + @nl +
	'	  , d_id			= ky.d_id' + @nl +
	'	  , o_balance		= SUM(db.ytd_ccy_amount)' + @nl +
	'	  , t_balance		= 0' + @nl +
	'FROM dbo.SqlTable_balance AS db (NOLOCK)' + @nl + -- *** ~25M records per day 
	'INNER JOIN dbo.SqlTable_key AS ky (NOLOCK)' + @nl +
	'	ON ky.SqlTable_key = db.daily_key' + @nl +
	'INNER JOIN dbo.SqlTable_enty AS en (NOLOCK)' + @nl +
	'	ON ky.enty = en.enty' + @nl +
	'INNER JOIN acct_code AS acc' + @nl +
	'	ON ky.account_id = acc.account_id' + @nl +
CASE WHEN @p_centre_group IS NOT NULL 
	THEN
		'INNER JOIN dbo.SqlTable_p_center AS pcg' + @nl +
		'  ON pcg.p_center = ky.p_center'+ @nl +
		'  AND pcg.p_center_group = @pcrgp'
	ELSE '' END +
	'WHERE db.domain_id NOT IN (13, 14)' + @nl +
	'  AND db.effective_date = @edate' + @nl +
CASE WHEN @p_centre IS NOT NULL THEN 
		'  AND ky.p_center = @prctr'
		ELSE '' END + @nl +
CASE WHEN @currency IS NOT NULL THEN
		'  AND db.currency = @curcy' 
		ELSE '' END + @nl +
CASE WHEN @enty IS NOT NULL THEN '  AND ky.enty = @entty'
		ELSE '' END + @nl +
		'GROUP BY ky.account_id' + @nl +
		'	, db.effective_date' + @nl +
		'	, ky.d_id' + @nl +
		'	, ky.p_center' + @nl +
		'	, ky.enty' + @nl +
		'	, db.currency;'
	
INSERT INTO #tmp_gl_balances
EXEC sys.sp_executesql 
	  @stmt		= @sqlcmd
	, @params	= @parameters
	, @edate	= @effective_date
	, @acode	= @account_id
	, @prctr	= @p_centre
	, @pcrgp	= @p_centre_group
	, @entty	= @enty
	, @curcy	= @currency
