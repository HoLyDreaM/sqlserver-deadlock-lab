/*
  Lab 02 — Deadlock üret — Oturum B (iptal)
  Sıra: önce Orders, sonra Accounts. Oturum A'nın TERSİ — kök neden budur.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

    -- 1) Sipariş 1 kilitlenir
    UPDATE dbo.Orders
    SET Status = 'Cancelled',
        UpdatedAt = SYSUTCDATETIME()
    WHERE OrderId = 1;

    PRINT N'B: Sipariş 1 kilitlendi, bekleniyor...';
    WAITFOR DELAY '00:00:10';

    -- 2) Hesap 1 istenir (A tutuyor)
    UPDATE dbo.Accounts
    SET Balance = Balance + 10,
        UpdatedAt = SYSUTCDATETIME()
    WHERE AccountId = 1;

COMMIT TRANSACTION;

PRINT N'B: tamamlandı (kurban A oldu).';
GO
