/*
  DeadlockLab — şema, örnek veri ve prosedürler
  sqlcmd: -d DeadlockLab -i database/02-create-schema.sql
  Tekrar çalıştırılabilir: tablolar yoksa oluşturur, prosedürleri günceller,
  veriyi başlangıç durumuna döndürür.

  İndeks kararı: bütün erişim birincil anahtar (AccountId / OrderId) üzerinden
  tek satırdır. Bu yüzden kümelenmiş PK dışında indeks yoktur; her UPDATE tek
  bir KEY kilidi alır ve deadlock grafiği sade kalır.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'dbo.Accounts', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Accounts
    (
        AccountId INT            NOT NULL CONSTRAINT PK_Accounts PRIMARY KEY CLUSTERED,
        OwnerName NVARCHAR(100)  NOT NULL,
        Balance   DECIMAL(18, 2) NOT NULL CONSTRAINT CK_Accounts_Balance CHECK (Balance >= 0),
        UpdatedAt DATETIME2(3)   NOT NULL CONSTRAINT DF_Accounts_UpdatedAt DEFAULT (SYSUTCDATETIME())
    );
    PRINT N'Tablo oluşturuldu: Accounts';
END
GO

IF OBJECT_ID(N'dbo.Orders', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Orders
    (
        OrderId   INT            NOT NULL CONSTRAINT PK_Orders PRIMARY KEY CLUSTERED,
        AccountId INT            NOT NULL CONSTRAINT FK_Orders_Accounts REFERENCES dbo.Accounts (AccountId),
        Amount    DECIMAL(18, 2) NOT NULL CONSTRAINT CK_Orders_Amount CHECK (Amount > 0),
        Status    VARCHAR(20)    NOT NULL CONSTRAINT CK_Orders_Status CHECK (Status IN ('Pending', 'Paid', 'Cancelled')),
        Note      NVARCHAR(200)  NULL,
        UpdatedAt DATETIME2(3)   NOT NULL CONSTRAINT DF_Orders_UpdatedAt DEFAULT (SYSUTCDATETIME())
    );
    PRINT N'Tablo oluşturuldu: Orders';
END
GO

IF OBJECT_ID(N'dbo.RetryLog', N'U') IS NULL
BEGIN
    -- Lab 05: her denemenin sonucu. Geri alınan transaction'ın dışında yazılır.
    CREATE TABLE dbo.RetryLog
    (
        RetryLogId  INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_RetryLog PRIMARY KEY CLUSTERED,
        RunLabel    NVARCHAR(80)  NOT NULL,
        Attempt     INT           NOT NULL,
        ErrorNumber INT           NULL,
        WaitMs      INT           NULL,
        Outcome     VARCHAR(20)   NOT NULL,
        LoggedAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_RetryLog_LoggedAt DEFAULT (SYSUTCDATETIME())
    );
    PRINT N'Tablo oluşturuldu: RetryLog';
END
GO

/* Veriyi başlangıç durumuna döndürür. Lab'ler arasında çağrılır. */
CREATE OR ALTER PROCEDURE dbo.usp_ResetLabData
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRANSACTION;
        DELETE FROM dbo.RetryLog;
        DELETE FROM dbo.Orders;
        DELETE FROM dbo.Accounts;

        INSERT INTO dbo.Accounts (AccountId, OwnerName, Balance)
        VALUES (1, N'Hesap A', 1000.00),
               (2, N'Hesap B', 1000.00);

        INSERT INTO dbo.Orders (OrderId, AccountId, Amount, Status)
        VALUES (1, 1, 10.00, 'Pending'),
               (2, 2, 25.00, 'Pending');
    COMMIT TRANSACTION;
END
GO

/*
  Ödeme: önce Accounts, sonra Orders.
  @HoldSeconds iki güncelleme arasında kilidi elde tutar; ikinci oturumun
  araya girmesi için zaman kazandırır (gerçek hayatta: yavaş bir adım).
  "Status = 'Pending'" koşulu, aynı siparişin iki kez ödenmesini engeller.
*/
CREATE OR ALTER PROCEDURE dbo.usp_PayOrder
    @AccountId   INT,
    @OrderId     INT,
    @Amount      DECIMAL(18, 2),
    @HoldSeconds INT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Delay CHAR(8) = CONVERT(CHAR(8), DATEADD(SECOND, @HoldSeconds, 0), 108);

    BEGIN TRANSACTION;

        UPDATE dbo.Accounts
        SET Balance = Balance - @Amount,
            UpdatedAt = SYSUTCDATETIME()
        WHERE AccountId = @AccountId;

        IF @HoldSeconds > 0
            WAITFOR DELAY @Delay;

        UPDATE dbo.Orders
        SET Status = 'Paid',
            UpdatedAt = SYSUTCDATETIME()
        WHERE OrderId = @OrderId
          AND Status = 'Pending';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            THROW 50001, N'Sipariş Pending durumunda değil; ödeme uygulanmadı.', 1;
        END

    COMMIT TRANSACTION;
END
GO

/*
  Güvenli retry: yalnızca 1205 (deadlock kurbanı) hatasında yeniden dener.
  - Deneme sayısı sınırlıdır (@MaxAttempts).
  - Bekleme her denemede katlanır ve rastgele pay (jitter) eklenir.
  - Diğer bütün hatalar olduğu gibi yukarı fırlatılır.
*/
CREATE OR ALTER PROCEDURE dbo.usp_PayOrder_WithRetry
    @AccountId   INT,
    @OrderId     INT,
    @Amount      DECIMAL(18, 2),
    @HoldSeconds INT = 0,
    @MaxAttempts INT = 3,
    @BaseDelayMs INT = 200,
    @RunLabel    NVARCHAR(80) = N'05-guvenli-retry'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Attempt INT = 0;
    DECLARE @Error   INT;
    DECLARE @WaitMs  INT;
    DECLARE @Delay   VARCHAR(12);

    WHILE 1 = 1
    BEGIN
        SET @Attempt += 1;

        BEGIN TRY
            EXEC dbo.usp_PayOrder
                @AccountId = @AccountId,
                @OrderId = @OrderId,
                @Amount = @Amount,
                @HoldSeconds = @HoldSeconds;

            INSERT INTO dbo.RetryLog (RunLabel, Attempt, Outcome)
            VALUES (@RunLabel, @Attempt, 'Success');

            RETURN 0;
        END TRY
        BEGIN CATCH
            SET @Error = ERROR_NUMBER();

            IF XACT_STATE() <> 0
                ROLLBACK TRANSACTION;

            IF @Error <> 1205 OR @Attempt >= @MaxAttempts
            BEGIN
                INSERT INTO dbo.RetryLog (RunLabel, Attempt, ErrorNumber, Outcome)
                VALUES (@RunLabel, @Attempt, @Error, 'GaveUp');

                THROW;
            END

            -- 200, 400, 800... ms + 0..@BaseDelayMs arası rastgele pay
            SET @WaitMs = @BaseDelayMs * POWER(2, @Attempt - 1)
                        + ABS(CHECKSUM(NEWID())) % (@BaseDelayMs + 1);

            INSERT INTO dbo.RetryLog (RunLabel, Attempt, ErrorNumber, WaitMs, Outcome)
            VALUES (@RunLabel, @Attempt, @Error, @WaitMs, 'Retry');

            SET @Delay = CONVERT(VARCHAR(12), DATEADD(MILLISECOND, @WaitMs, CONVERT(TIME(3), '00:00:00')));
            WAITFOR DELAY @Delay;
        END CATCH
    END
END
GO

EXEC dbo.usp_ResetLabData;
PRINT N'Şema ve örnek veri hazır.';
GO
