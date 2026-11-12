CREATE TRIGGER [tr_Do_Not_Drop_Database]
ON ALL SERVER
WITH ENCRYPTION
FOR DROP_DATABASE
AS 
BEGIN
	SET NOCOUNT ON;
	
	DECLARE @db   AS SYSNAME		= EVENTDATA().value('(/EVENT_INSTANCE/DatabaseName)[1]','SYSNAME')
		  , @user AS SYSNAME		= ORIGINAL_LOGIN() --*** Only works if each dev/user has their own user account
	DECLARE @subj AS VARCHAR(100)	= FORMATMESSAGE('ALERT! An attempt to drop the %s database was made.', @db)
		  , @body AS VARCHAR(250)	= FORMATMESSAGE('<p>User <b>%s</b> tried to drop the database <b>%s</b> on <b>%s</b></p>', @user, @db, CONVERT(VARCHAR(20), GETDATE(), 113));

	IF @DB = 'Helpdesk' --*** Remove this if you need to apply on all databases.
		BEGIN
			ROLLBACK;
			
			EXEC msdb.dbo.sp_send_dbmail
				  @profile_name	= 'MyProfile'
				, @recipients	= 'Arthur <arthur@testdomain.com>'
				, @subject		= @subj
				, @body			= @body				
				, @importance	= 'High'
				, @body_format	= 'HTML';

			RAISERROR ('This database is protected and cannot be dropped!', 10, 1);
		END		
END
GO



