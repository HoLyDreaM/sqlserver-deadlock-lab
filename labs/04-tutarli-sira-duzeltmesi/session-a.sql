/*
  Lab 04 — Kalıcı düzeltme: tutarlı erişim sırası — Oturum A (ödeme)
  Lab 02 ile aynı iş, aynı bekleme. Tek fark Oturum B'dedir: artık o da
  önce Accounts, sonra Orders günceller.

  Elle: önce bu dosyayı, 10 saniye içinde session-b.sql dosyasını çalıştırın.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

    -- 1) Accounts
    UPDATE dbo.Accounts
    SET Balance = Balance - 10,
        UpdatedAt = SYSUTCDATETIME()
    WHERE AccountId = 1;

    PRINT N'A: Hesap 1 kilitlendi, bekleniyor...';
    WAITFOR DELAY '00:00:10';

    -- 2) Orders
    UPDATE dbo.Orders
    SET Status = 'Paid',
        UpdatedAt = SYSUTCDATETIME()
    WHERE OrderId = 1;

COMMIT TRANSACTION;

PRINT N'A: tamamlandı.';
GO
