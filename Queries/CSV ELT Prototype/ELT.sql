DECLARE @sql NVARCHAR(MAX)

DECLARE @ErrNo INT          = NULL
    , @ErrDesc VARCHAR(MAX) = NULL

DECLARE @RowCount INT = 0

IF OBJECT_ID('StagingTable') IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.StagingTable;

        BEGIN TRY
            BEGIN TRAN;
                             
            EXEC sp_executesql N'BULK INSERT StagingTable 
                FROM ''C:\CSV\dummy_data_1000.csv'' 
                WITH (
                    FORMAT = ''CSV'',
                    FIRSTROW = 2,
                    ROWTERMINATOR = ''0x0a'',
                    TABLOCK
                    );';

            SET @RowCount = @@ROWCOUNT;

            COMMIT TRAN;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 
                ROLLBACK TRANSACTION;

            SELECT @ErrNo   = ERROR_NUMBER() 
                , @ErrDesc  = ERROR_MESSAGE();

            --SELECT ERROR_NUMBER()   AS ErrorNumber
            --     , ERROR_MESSAGE()  AS ErrorMessage;    
        END CATCH
        
        IF @RowCount > 0
            BEGIN
                BEGIN TRAN;

                TRUNCATE TABLE dbo.MainTable;

                BEGIN TRY
                    INSERT INTO dbo.MainTable
                    SELECT * 
                    FROM (
                        SELECT [Employee_ID]
	                        , TRY_CONVERT(INT, PARSENAME(REPLACE([Employee_ID],'-','.'), 1))  AS [Employee_Number]
                            , [First_Name]
	                        , PARSENAME(REPLACE([Employee_ID],'-','.'), 3)  AS [Department_Code]
                            , PARSENAME(REPLACE([Employee_ID],'-','.'), 2)  AS [Cost_Center]
                            , [State]
                            , [Salary]
                            , TRY_CONVERT(DATE, [Joining_Date], 104)        AS [Joining_Date]
                            , [Status]
                        FROM dbo.StagingTable
                        ) AS NewStagingTable
                    WHERE [Employee_Number] IS NOT NULL
                        AND [Department_Code] IS NOT NULL
                        AND [Cost_Center] IS NOT NULL
                        AND [Joining_Date] IS NOT NULL;

                    IF @RowCount <> @@ROWCOUNT
                        BEGIN
                            ROLLBACK TRAN;

                            ;THROW 50001, 'Not all data is imported. Please check the staging table data.', 1;
                        END
                    ELSE
                        BEGIN
                            COMMIT TRAN;
                        END
                    
                END TRY
                BEGIN CATCH
                    IF @@TRANCOUNT > 0 
                        ROLLBACK TRANSACTION;

                    SELECT @ErrNo   = ERROR_NUMBER() 
                        , @ErrDesc  = ERROR_MESSAGE();

                    --SELECT ERROR_NUMBER()   AS ErrorNumber
                    --     , ERROR_MESSAGE()  AS ErrorMessage;   
                END CATCH
            END
    END
ELSE
    BEGIN
        SELECT @ErrNo   = 50002 
            , @ErrDesc  = 'The staging table is not found!'
    END

--SELECT @ErrNo, @ErrDesc

IF @ErrNo IS NOT NULL   
    BEGIN
        DECLARE @msg NVARCHAR(500) = FORMATMESSAGE('<p>Hello Team,</p><p> The employee list <strong>upload failed</strong>. The error encountered was: (%d) %s </p>', @ErrNo, @ErrDesc)

        EXEC msdb.dbo.sp_send_dbmail
            @profile_name = 'ABCDE',
            @recipients   = 'itg@itg.com',
            @subject      = 'Data Upload Failed',
            @body         = @msg,
            @body_format  = 'HTML'
    END