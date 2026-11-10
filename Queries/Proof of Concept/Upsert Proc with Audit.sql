CREATE PROC dbo.p_upsert_MorseFallNotes
	  @MorseNoteId		INT				= NULL
	, @VisitNo			INT				= NULL
	, @Diagnosis		VARCHAR(500)
	, @DocNotes			VARCHAR(500)
	, @UserId			VARCHAR(7)
	, @Msg				VARCHAR(250)	OUTPUT
AS
BEGIN
	SET NOCOUNT ON;

	DECLARE @VisitInfo TABLE (
		  VisitNumber		INT
		, DischargeDateTime DATETIME )
	
	DECLARE @ErrDesc	VARCHAR(MAX)	= NULL
		, @ErrLine		INT				= NULL
		, @Today		DATETIME		= GETDATE()
	
	INSERT INTO @VisitInfo
	SELECT VisitNumber
		, DischargeDateTime
	FROM dbo.PatientVisits
	WHERE VisitNumber = @VisitNo
		AND DeletedDateTime IS NULL -- *** Will be empty if the row is physically deleted or is marked deleted

	IF NOT EXISTS (
		SELECT 1
		FROM @VisitInfo )
		BEGIN
			SET @Msg = 'The visit number no longer exists. Unable to proceed.';
		END
	ELSE IF EXISTS (
		SELECT 1
		FROM @VisitInfo
		WHERE DischargeDateTime IS NULL )  -- *** Hospital policy: Changes to the visit record are not allowed after the patient is discharged.
		BEGIN
			IF @MorseNoteId IS NULL -- *** Means insert/new if blank
				BEGIN
					BEGIN TRY
						BEGIN TRAN;

						INSERT INTO dbo.MorseFallNotes (
							VisitNumber
							, Diagnosis
							, DoctorNotes
							, VisitDateTime
							, AddedBy)						
						OUTPUT inserted.MorseNoteId
							, 'I' AS ActionType
							, inserted.Diagnosis
							, inserted.DoctorNotes
							, inserted.AddedBy
							, inserted.VisitDateTime
						INTO dbo.MorseFallNotes_Audit (
							MorseNoteId
							, ActionType
							, Diagnosis_New
							, DoctorNotes_New
							, LoggedBy
							, DateTimeLogged )
						VALUES (
							@VisitNo
							, @Diagnosis
							, @DocNotes
							, @Today
							, @UserId );

						IF @@ROWCOUNT > 0
							BEGIN
								COMMIT TRAN;

								SET @Msg = 'New record saved.';
							END
						ELSE
							BEGIN
								ROLLBACK TRAN;

								THROW 50001, 'Nothing was inserted. Please try again.', 1;
							END
					END TRY
					BEGIN CATCH
						ROLLBACK TRAN;

						SET @Msg = FORMATMESSAGE('Unable to save. An error occurred: %s', ERROR_MESSAGE());
					END CATCH
				END
			ELSE IF EXISTS (
				SELECT 1 
				FROM dbo.MorseFallNotes
				WHERE MorseNoteId = @MorseNoteId
					AND VisitDateTime >= CONVERT(DATE, @Today)  -- *** Will be empty if the note is deleted or if the note's date is not today
					AND VisitDateTime < DATEADD(DAY, 1, CONVERT(DATE, @Today))
					AND DeletedDateTime IS NULL )
				BEGIN
					BEGIN TRY
						BEGIN TRAN;

						DECLARE @StagingUpdate TABLE (
							  MorseNoteId	INT
							, NewDiagnosis	VARCHAR(500)
							, NewDocNotes	VARCHAR(500) )

						INSERT @StagingUpdate
						SELECT @MorseNoteId
							, @Diagnosis
							, @DocNotes

						UPDATE dbo.MorseFallNotes
						SET	Diagnosis = CASE WHEN Old.Diagnosis IS DISTINCT FROM New.NewDiagnosis
										THEN New.NewDiagnosis
										ELSE Old.Diagnosis END
							, DoctorNotes = CASE WHEN Old.DoctorNotes IS DISTINCT FROM New.NewDocNotes
											THEN New.NewDocNotes
											ELSE Old.DoctorNotes END
							, UpdatedBy = @UserId
							, UpdatedDateTime = @Today
						OUTPUT inserted.MorseNoteId
							, 'U' AS ActionType
							, CASE WHEN deleted.Diagnosis IS DISTINCT FROM inserted.Diagnosis
								THEN inserted.Diagnosis
								ELSE NULL END AS NewDiagnosis
							, CASE WHEN deleted.Diagnosis IS DISTINCT FROM inserted.Diagnosis
								THEN deleted.Diagnosis ELSE NULL
								END AS OldDiagnosis							
							, CASE WHEN deleted.DoctorNotes IS DISTINCT FROM inserted.DoctorNotes
								THEN inserted.DoctorNotes
								ELSE NULL END AS NewDoctorNotes
							, CASE WHEN deleted.DoctorNotes IS DISTINCT FROM inserted.DoctorNotes
								THEN deleted.DoctorNotes
								ELSE NULL END AS OldDoctorNotes
							, inserted.AddedBy
							, @Today
						INTO dbo.MorseFallNotes_Audit (
							MorseNoteId
							, ActionType
							, Diagnosis_New
							, Diagnosis_Old
							, DoctorNotes_New
							, DoctorNotes_Old
							, LoggedBy
							, DateTimeLogged )
						FROM dbo.MorseFallNotes AS Old
						INNER JOIN @StagingUpdate AS New
							ON Old.MorseNoteId = New.MorseNoteId

						WHERE Old.Diagnosis IS DISTINCT FROM New.NewDiagnosis -- *** New method from MS SQL 2022
							OR Old.DoctorNotes IS DISTINCT FROM New.NewDocNotes

						--WHERE	((Old.Diagnosis <> New.NewDiagnosis) 
						--		OR (Old.Diagnosis IS NULL AND New.NewDiagnosis IS NOT NULL) 
						--		OR (Old.Diagnosis IS NOT NULL AND New.NewDiagnosis IS NULL))
						--	OR 
						--		((Old.DoctorNotes <> New.NewDocNotes) 
						--		OR (Old.DoctorNotes IS NULL AND New.NewDocNotes IS NOT NULL)
						--		OR (Old.DoctorNotes IS NOT NULL AND New.NewDocNotes IS NULL))
						
						IF @@ROWCOUNT > 0
							BEGIN
								COMMIT TRAN;

								SET @Msg = 'Record updated.';
							END
						ELSE
							BEGIN
								ROLLBACK TRAN;

								SET @Msg = 'No changes were detected. No records were updated.';
							END
					END TRY
					BEGIN CATCH
						ROLLBACK TRAN;

						SET @Msg = FORMATMESSAGE('Unable to save. An error occurred: %s', ERROR_MESSAGE());
					END CATCH
				END
			ELSE
				BEGIN
					SET @Msg = 'No records were updated. You can only update an undeleted note on the same day it was written.';
				END
		END
	ELSE
		BEGIN
			SET @Msg = 'Unable to save. The patient file is already closed.'
		END
END
