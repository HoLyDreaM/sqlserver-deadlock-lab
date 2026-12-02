/*
  DeadlockLab — veritabanı oluşturma
  sqlcmd: -i database/01-create-database.sql
  SQL Server 2019 (major 15) veya üzeri beklenir.

  READ_COMMITTED_SNAPSHOT bilerek KAPALI bırakılır: laboratuvar varsayılan
  kilit tabanlı READ COMMITTED davranışını gösterir.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF TRY_CONVERT(int, SERVERPROPERTY(N'ProductMajorVersion')) < 15
BEGIN
    RAISERROR(N'SQL Server 2019 (major 15) veya üzeri gerekir.', 16, 1);
    RETURN;
END

IF DB_ID(N'DeadlockLab') IS NULL
BEGIN
    CREATE DATABASE [DeadlockLab];
    PRINT N'Veritabanı oluşturuldu: DeadlockLab';
END
ELSE
    PRINT N'Veritabanı zaten var: DeadlockLab';
GO

ALTER DATABASE [DeadlockLab] SET RECOVERY SIMPLE;
GO

ALTER DATABASE [DeadlockLab] SET READ_COMMITTED_SNAPSHOT OFF WITH ROLLBACK IMMEDIATE;
GO

PRINT N'DeadlockLab hazır (READ_COMMITTED_SNAPSHOT = OFF).';
GO
