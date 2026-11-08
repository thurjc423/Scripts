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

	    SET @sqlcmd = ''
		SET @sqlcmd = 
		'SELECT effective_date = ''' + CONVERT(varchar(50), @effective_date,120) + ''',' + @nl +
		'		account_code   = ''' + @account_code_mpg + ''',' + @nl +
		'		product_code   = ln.char_cust_element3,' + @nl +
		'		product_desc   = lnp.property_value,' + @nl +
		'		deal_id        = ln.deal_id,' + @nl +
		'		profit_ctr  = ln.profit_ctr,' + @nl +
		'		entity         = ln.entity,' + @nl +
		'		currency       = ln.currency,' + @nl +
		'		T24_balance    = SUM(ISNULL(lnv.amount,0)),' + @nl +
		'		deal_type      = ln.deal_type,' + @nl +
		'		deal_subtype   = ln.deal_subtype' + @nl +
		' FROM dbo.SQLTABLE_loan ln (NOLOCK)' + @nl +
		' JOIN dbo.SQLTABLE_loan_val lnv (NOLOCK)' + @nl +
		'	ON ln.deal_id = lnv.deal_id' + @nl +
		'   AND ln.entity = lnv.entity' + @nl +
		'   AND lnv.valuation_date = ''' + CONVERT(varchar(50), @effective_date,120) + '''' + @nl +
		'   AND lnv.valuation_type = ''' + @valuation_type + '''' + @nl +
		' JOIN dbo.SQLTABLE_loan_property lnp (NOLOCK)' + @nl +
		'   ON lnp.deal_id = ln.deal_id' + @nl +
		'  AND lnp.entity = ln.entity' + @nl +
		'  AND lnp.property_name = ''PRODUCT_TYPE''' + @nl +
		'  AND ''' + CONVERT(varchar(50), @effective_date,120) + ''' BETWEEN lnp.start_validity_date AND lnp.end_validity_date' + @nl +
		CASE WHEN ISNULL(@product_description,'') = '' THEN ''
		ELSE '  AND lnp.property_value IN (' + @product_description + ')' END + @nl +
		CASE WHEN @profit_ctr_group IS NOT NULL THEN
		' JOIN dbo.SQLTABLE_grouping pcg' + @nl +
		'   ON pcg.profit_ctr = ln.profit_ctr'+ @nl +
		'  AND pcg.profit_ctr_group = ''' + @profit_ctr_group + ''''
		ELSE '' END + @nl +
		'WHERE ln.deal_type      = ''LN'' ' + @nl +
		'  AND ''' + CONVERT(varchar(50), @effective_date,120) + '''  BETWEEN ln.start_validity_date AND ln.end_validity_date' + @nl +
		CASE WHEN @profit_ctr IS NOT NULL    THEN '  AND ln.profit_ctr = ''' + @profit_ctr + '''' ELSE '' END + @nl +
		CASE WHEN @currency IS NOT NULL         THEN '  AND ln.currency = ''' + @currency + '''' ELSE '' END + @nl +
		CASE WHEN @entity IS NOT NULL           THEN '  AND ln.entity = ''' + @entity + '''' ELSE '' END + @nl +
		'GROUP BY ln.char_cust_element3,' + @nl +
		'		  lnp.property_value,' + @nl +
		'		  ln.deal_id,' + @nl +
		'		  ln.profit_ctr,' + @nl +
		'		  ln.entity,' + @nl +
		'		  ln.currency,' + @nl +
		'		  ln.deal_type,' + @nl +
		'		  ln.deal_subtype;'

		INSERT INTO #tmp_sl_data
        EXEC (@sqlcmd)
