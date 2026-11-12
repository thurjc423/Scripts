CREATE PROC dbo.p_delete_scrap_weight
	  @DeliveryId	INT				= NULL
	, @UserId		INT
	, @Msg			VARCHAR(250) OUTPUT
AS
BEGIN
	SET NOCOUNT ON;

	DECLARE @WeightIdExists		BIT
		  , @Today				DATETIME = GETDATE()
	
	SELECT @WeightIdExists	= 1
	FROM dbo.ScrapDeliveries
	WHERE DeliveryId = @DeliveryId

	IF @WeightIdExists IS NULL
		BEGIN
			SET @Msg = 'The scrap record no longer exists. Unable to proceed.';
		END
	ELSE
		BEGIN
			BEGIN
				BEGIN TRY
					BEGIN TRAN;

					DELETE FROM dbo.ScrapDeliveries					
					OUTPUT deleted.DeliveryId
						, 'D' AS ActionType
						, deleted.IncomingWeight
						, deleted.OutgoingWeight
						, deleted.UnusableWeight
						, @UserId
						, @Today
					INTO dbo.ScrapDeliveries_Audit(
						DeliveryId
						, ActionType
						, IncomingWeight_Old
						, OutgoingWeight_Old
						, UnusableWeight_Old
						, UserId
						, ActionDateTime )
					WHERE DeliveryId = @DeliveryId

					IF @@ROWCOUNT > 0
						BEGIN
							COMMIT TRAN;

							SET @Msg = 'Record deleted.';
						END
					ELSE
						BEGIN
							ROLLBACK TRAN;

							THROW 50001, 'Nothing was deleted.', 1;
						END
				END TRY
				BEGIN CATCH
					ROLLBACK TRAN;

					SET @Msg = FORMATMESSAGE('Unable to deleted record. An error occurred: %s (Error Number: %d)', ERROR_MESSAGE(), ERROR_NUMBER());
				END CATCH
			END				
		END
END
