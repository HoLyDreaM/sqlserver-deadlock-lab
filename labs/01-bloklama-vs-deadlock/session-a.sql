/*
  Lab 01 — Bloklama (deadlock DEĞİL) — Oturum A
  A, Hesap 1 satırını kilitler ve 10 saniye elde tutar, sonra COMMIT eder.
  Bu sırada Oturum B aynı satırı ister ve BEKLER. A bitince B devam eder.
  Kimse kurban seçilmez, 1205 hatası oluşmaz.

  Elle: önce bu dosyayı, 10 saniye içinde session-b.sql dosyasını çalıştırın.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

    UPDATE dbo.Accounts
    SET Balance = Balance - 10,
        UpdatedAt = SYSUTCDATETIME()
    WHERE AccountId = 1;

    PRINT N'A: Hesap 1 kilitlendi, 10 saniye tutuluyor...';
    WAITFOR DELAY '00:00:10';

COMMIT TRANSACTION;

PRINT N'A: COMMIT edildi, kilit bırakıldı.';
GO
