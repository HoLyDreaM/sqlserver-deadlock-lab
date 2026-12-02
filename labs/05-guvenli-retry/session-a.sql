/*
  Lab 05 — Güvenli retry — Oturum A (retry'lı ödeme)
  dbo.usp_PayOrder_WithRetry yalnızca 1205 hatasında, sınırlı sayıda ve
  artan + rastgele beklemeyle yeniden dener.

  DEADLOCK_PRIORITY LOW: bu oturumun kurban seçilmesini garanti eder; böylece
  retry her çalıştırmada gözlemlenir. Üretimde bunu yalnızca gerçekten
  "önce ben vazgeçeyim" denecek işlerde kullanın.

  Retry kök neden düzeltmesi DEĞİLDİR (bkz. lab 04). Burada güvenlidir çünkü:
  - kurbanın transaction'ı tamamen geri alınmıştır,
  - usp_PayOrder "Status = 'Pending'" koşuluyla çift ödemeyi engeller.

  Elle: önce bu dosyayı, 10 saniye içinde session-b.sql dosyasını çalıştırın.
  Önce scripts/reset-lab-state.sql çalıştırılmış olmalı (Sipariş 2 Pending).
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET DEADLOCK_PRIORITY LOW;

EXEC dbo.usp_PayOrder_WithRetry
    @AccountId = 2,
    @OrderId = 2,
    @Amount = 25,
    @HoldSeconds = 10,
    @MaxAttempts = 3,
    @BaseDelayMs = 200;

PRINT N'A: ödeme tamamlandı. Denemeler:';

SELECT Attempt, ErrorNumber, WaitMs, Outcome, LoggedAt
FROM dbo.RetryLog
ORDER BY RetryLogId;

SELECT a.AccountId, a.Balance, o.OrderId, o.Status
FROM dbo.Accounts AS a
JOIN dbo.Orders AS o
    ON o.AccountId = a.AccountId
WHERE o.OrderId = 2;
GO
