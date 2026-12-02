/*
  DeadlockLab — temizlik
  sqlcmd: -i scripts/cleanup.sql
  Extended Events oturumunu ve DeadlockLab veritabanını kaldırır.
  Docker kullanıyorsanız "docker compose down -v" yeterlidir; bu betik
  laboratuvarı mevcut bir SQL Server instance'ına kuranlar içindir.
  Not: .xel olay dosyaları log klasöründe kalır; isterseniz elle silin.
*/
SET NOCOUNT ON;

IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = N'DeadlockLab')
BEGIN
    DROP EVENT SESSION [DeadlockLab] ON SERVER;
    PRINT N'Extended Events oturumu kaldırıldı: DeadlockLab';
END
GO

IF DB_ID(N'DeadlockLab') IS NOT NULL
BEGIN
    ALTER DATABASE [DeadlockLab] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [DeadlockLab];
    PRINT N'Veritabanı kaldırıldı: DeadlockLab';
END
GO
