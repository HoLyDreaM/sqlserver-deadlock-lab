/*
  Lab 01 — Bloklama (deadlock DEĞİL) — Oturum B
  B, A'nın tuttuğu Hesap 1 satırını ister. A COMMIT edene kadar bekler,
  sonra hatasız tamamlanır. B başka hiçbir kilit tutmadığı için çevrim yoktur.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Start DATETIME2(3) = SYSUTCDATETIME();

UPDATE dbo.Accounts
SET Balance = Balance + 5,
    UpdatedAt = SYSUTCDATETIME()
WHERE AccountId = 1;

PRINT N'B: tamamlandı. Bekleme (ms) = '
    + CONVERT(NVARCHAR(20), DATEDIFF(MILLISECOND, @Start, SYSUTCDATETIME()));
GO
