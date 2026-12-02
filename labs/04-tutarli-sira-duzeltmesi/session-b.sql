/*
  Lab 04 — Kalıcı düzeltme: tutarlı erişim sırası — Oturum B (iptal)
  Düzeltme: B de A ile AYNI sırayı izler (önce Accounts, sonra Orders).

  B ilk adımda A'nın tuttuğu Hesap 1'de bekler. Beklerken elinde başka kilit
  olmadığı için çevrim oluşamaz: bu artık deadlock değil, kısa bir bloklamadır.
  Bedeli: B, A bitene kadar bekler. Transaction ne kadar kısaysa bekleme o
  kadar kısadır.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Start DATETIME2(3) = SYSUTCDATETIME();

BEGIN TRANSACTION;

    -- 1) Accounts (A bitene kadar burada bekler)
    UPDATE dbo.Accounts
    SET Balance = Balance + 10,
        UpdatedAt = SYSUTCDATETIME()
    WHERE AccountId = 1;

    -- 2) Orders
    UPDATE dbo.Orders
    SET Status = 'Cancelled',
        UpdatedAt = SYSUTCDATETIME()
    WHERE OrderId = 1;

COMMIT TRANSACTION;

PRINT N'B: tamamlandı. Toplam süre (ms) = '
    + CONVERT(NVARCHAR(20), DATEDIFF(MILLISECOND, @Start, SYSUTCDATETIME()));
GO
