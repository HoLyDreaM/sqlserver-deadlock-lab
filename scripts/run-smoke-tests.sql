/*
  DeadlockLab — smoke test
  sqlcmd: -i scripts/run-smoke-tests.sql
  Hata varsa severity 16.
*/
SET NOCOUNT ON;

IF DB_ID(N'DeadlockLab') IS NULL
BEGIN
    RAISERROR(N'[FAIL] DeadlockLab veritabanı yok.', 16, 1);
    RETURN;
END
ELSE
    PRINT N'[PASS] Veritabanı DeadlockLab mevcut.';
GO

USE [DeadlockLab];
GO

SET NOCOUNT ON;

DECLARE @Errors INT = 0;

IF OBJECT_ID(N'dbo.Accounts', N'U') IS NULL BEGIN PRINT N'[FAIL] Accounts yok.'; SET @Errors += 1; END ELSE PRINT N'[PASS] Accounts';
IF OBJECT_ID(N'dbo.Orders', N'U') IS NULL BEGIN PRINT N'[FAIL] Orders yok.'; SET @Errors += 1; END ELSE PRINT N'[PASS] Orders';
IF OBJECT_ID(N'dbo.RetryLog', N'U') IS NULL BEGIN PRINT N'[FAIL] RetryLog yok.'; SET @Errors += 1; END ELSE PRINT N'[PASS] RetryLog';

IF OBJECT_ID(N'dbo.usp_ResetLabData', N'P') IS NULL BEGIN PRINT N'[FAIL] usp_ResetLabData yok.'; SET @Errors += 1; END ELSE PRINT N'[PASS] usp_ResetLabData';
IF OBJECT_ID(N'dbo.usp_PayOrder', N'P') IS NULL BEGIN PRINT N'[FAIL] usp_PayOrder yok.'; SET @Errors += 1; END ELSE PRINT N'[PASS] usp_PayOrder';
IF OBJECT_ID(N'dbo.usp_PayOrder_WithRetry', N'P') IS NULL BEGIN PRINT N'[FAIL] usp_PayOrder_WithRetry yok.'; SET @Errors += 1; END ELSE PRINT N'[PASS] usp_PayOrder_WithRetry';

IF @Errors = 0
BEGIN
    IF (SELECT COUNT(*) FROM dbo.Accounts) <> 2 OR (SELECT COUNT(*) FROM dbo.Orders) <> 2
    BEGIN
        PRINT N'[FAIL] Örnek veri eksik (2 hesap, 2 sipariş beklenir).';
        SET @Errors += 1;
    END
    ELSE
        PRINT N'[PASS] Örnek veri: 2 hesap, 2 sipariş';
END

IF (SELECT is_read_committed_snapshot_on FROM sys.databases WHERE name = N'DeadlockLab') = 1
BEGIN
    PRINT N'[FAIL] READ_COMMITTED_SNAPSHOT açık; laboratuvar kapalı bekler.';
    SET @Errors += 1;
END
ELSE
    PRINT N'[PASS] READ_COMMITTED_SNAPSHOT kapalı';

IF NOT EXISTS (SELECT 1 FROM sys.dm_xe_sessions WHERE name = N'DeadlockLab')
BEGIN
    PRINT N'[FAIL] DeadlockLab Extended Events oturumu çalışmıyor.';
    SET @Errors += 1;
END
ELSE
    PRINT N'[PASS] Extended Events oturumu çalışıyor';

IF NOT EXISTS (SELECT 1 FROM sys.dm_xe_sessions WHERE name = N'system_health')
    PRINT N'[WARN] system_health oturumu çalışmıyor (lab 03 system-health.sql boş döner).';
ELSE
    PRINT N'[PASS] system_health oturumu çalışıyor';

IF @Errors > 0
BEGIN
    DECLARE @Msg NVARCHAR(200) = N'[FAIL] Smoke test hata sayısı=' + CONVERT(NVARCHAR(10), @Errors);
    RAISERROR(@Msg, 16, 1);
END
ELSE
    PRINT N'[PASS] Smoke test tamam.';
GO
