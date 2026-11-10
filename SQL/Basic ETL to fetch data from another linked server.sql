BEGIN TRY
	EXEC sp_executesql N'
		INSERT INTO dbo.t_AppointmentSentSms ( 
			SmsId
			, AppointmentId
			, SmsStatus
			, DateTimeSent )
		SELECT SmsId
			, AppointmentId
			, SmsStatus
			, TRY_CONVERT(DATE, DateTimeSent, 104) AS DateTimeSent
		FROM OPENQUERY(SMS_SERVER, 
			''SELECT SmsId
				, AppointmentId
				, Status
				, DateTimeSent
			FROM v_SmsList
			WHERE Status IN (1, 2) AS src
		WHERE NOT EXISTS (
			SELECT 1
			FROM dbo.t_AppointmentSentSms AS svr
			WHERE svr.SmsId = src.SmsId )'
END TRY
BEGIN CATCH
	DECLARE @msg NVARCHAR(500) = FORMATMESSAGE('<p>Hello Team,</p><p>The SMS data <strong>import failed</strong>. The error encountered was: (%d) %s </p>', ERROR_NUMBER(), ERROR_MESSAGE())

    EXEC msdb.dbo.sp_send_dbmail
        @profile_name = 'ABCDE',
        @recipients   = 'itg@itg.com',
        @subject      = 'SMS Data Import Failed',
        @body         = @msg,
        @body_format  = 'HTML'
END CATCH
