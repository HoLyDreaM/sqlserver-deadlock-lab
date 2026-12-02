/*
  Lab 02 — Deadlock üret — Oturum A (ödeme)
  Sıra: önce Accounts, sonra Orders.

  Oturum B aynı iki satırı TERS sırada günceller. A Hesap 1'i tutarken
  Sipariş 1'i ister; B Sipariş 1'i tutarken Hesap 1'i ister. Çevrim oluşur,
  SQL Server bir oturumu kurban seçer ve 1205 hatası döndürür.

  Elle: önce bu dosyayı, 10 saniye içinde session-b.sql dosyasını çalıştırın.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

    -- 1) Hesap 1 kilitlenir
    UPDATE dbo.Accounts
    SET Balance = Balance - 10,
        UpdatedAt = SYSUTCDATETIME()
    WHERE AccountId = 1;

    PRINT N'A: Hesap 1 kilitlendi, bekleniyor...';
    WAITFOR DELAY '00:00:10';

    -- 2) Sipariş 1 istenir (B tutuyor)
    UPDATE dbo.Orders
    SET Status = 'Paid',
        UpdatedAt = SYSUTCDATETIME()
    WHERE OrderId = 1;

COMMIT TRANSACTION;

PRINT N'A: tamamlandı (kurban B oldu).';
GO
