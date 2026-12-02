/*
  Lab 05 — Güvenli retry — Oturum B (ters sırada çalışan eski kod)
  Önce Orders, sonra Accounts günceller; Oturum A ile çevrim oluşturur.
  A kurban seçilir, B tamamlanır. A kısa bir bekleme sonrası yeniden dener
  ve bu kez B bittiği için başarılı olur.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

    -- 1) Sipariş 2 kilitlenir (durum değişmez, yalnızca not eklenir)
    UPDATE dbo.Orders
    SET Note = N'Teslimat notu güncellendi',
        UpdatedAt = SYSUTCDATETIME()
    WHERE OrderId = 2;

    PRINT N'B: Sipariş 2 kilitlendi, bekleniyor...';
    WAITFOR DELAY '00:00:10';

    -- 2) Hesap 2 istenir (A tutuyor)
    UPDATE dbo.Accounts
    SET UpdatedAt = SYSUTCDATETIME()
    WHERE AccountId = 2;

COMMIT TRANSACTION;

PRINT N'B: tamamlandı.';
GO
