/*
  Lab 03 — Deadlock grafiğini oku
  DeadlockLab Extended Events oturumunun dosyasından son 5 deadlock'ı okur
  ve XML grafiğini üç tabloya ayırır:

    1) Özet      : ne zaman oldu, kurban hangi oturum
    2) Süreçler  : kim, hangi kilidi istiyordu, hangi komutu çalıştırıyordu
    3) Kaynaklar : hangi nesne/indeks, kim tutuyor, kim bekliyor
    4) Ham XML   : SSMS'te tıklayıp .xdl olarak kaydederseniz grafik çizilir

  Olay dosyaya yaklaşık 1 saniyede yazılır; deadlock'tan hemen sonra boş
  gelirse birkaç saniye bekleyip tekrar çalıştırın.
  XML metotları QUOTED_IDENTIFIER ON ister (sqlcmd'de -I).
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;

DECLARE @CurrentFile NVARCHAR(4000);
DECLARE @Pattern     NVARCHAR(4000);

SELECT @CurrentFile = CAST(t.target_data AS XML).value('(/EventFileTarget/File/@name)[1]', 'NVARCHAR(4000)')
FROM sys.dm_xe_sessions AS s
JOIN sys.dm_xe_session_targets AS t
    ON t.event_session_address = s.address
WHERE s.name = N'DeadlockLab'
  AND t.target_name = N'event_file';

IF @CurrentFile IS NULL
BEGIN
    RAISERROR(N'DeadlockLab oturumu çalışmıyor. Önce database/03-create-xe-session.sql çalıştırın.', 16, 1);
    RETURN;
END

-- Etkin dosyanın klasörü + DeadlockLab*.xel (Windows \ ve Linux / ayırıcıları)
SET @Pattern = LEFT(@CurrentFile, LEN(@CurrentFile) - PATINDEX('%[\/]%', REVERSE(@CurrentFile)) + 1)
             + N'DeadlockLab*.xel';

DECLARE @Deadlock TABLE
(
    DeadlockNo   INT          NOT NULL PRIMARY KEY,
    EventTimeUtc DATETIME2(3) NOT NULL,
    Graph        XML          NOT NULL
);

WITH RawEvent AS
(
    SELECT CAST(f.event_data AS XML) AS EventXml
    FROM sys.fn_xe_file_target_read_file(@Pattern, NULL, NULL, NULL) AS f
    WHERE f.object_name = N'xml_deadlock_report'
),
Parsed AS
(
    SELECT
        EventXml.value('(/event/@timestamp)[1]', 'DATETIME2(3)') AS EventTimeUtc,
        EventXml.query('/event/data[@name="xml_report"]/value/deadlock') AS Graph
    FROM RawEvent
)
INSERT INTO @Deadlock (DeadlockNo, EventTimeUtc, Graph)
SELECT TOP (5)
    ROW_NUMBER() OVER (ORDER BY EventTimeUtc DESC),
    EventTimeUtc,
    Graph
FROM Parsed
ORDER BY EventTimeUtc DESC;

IF NOT EXISTS (SELECT 1 FROM @Deadlock)
BEGIN
    PRINT N'Kayıtlı deadlock yok. Önce lab 02''yi çalıştırın.';
    RETURN;
END

PRINT N'1) Özet (DeadlockNo 1 = en yeni)';
SELECT
    d.DeadlockNo,
    d.EventTimeUtc,
    d.Graph.value('(/deadlock/process-list/process[@id = /deadlock/victim-list/victimProcess/@id]/@spid)[1]', 'INT') AS KurbanOturum,
    d.Graph.value('count(/deadlock/process-list/process)', 'INT') AS SurecSayisi,
    d.Graph.value('count(/deadlock/resource-list/*)', 'INT') AS KaynakSayisi
FROM @Deadlock AS d
ORDER BY d.DeadlockNo;

PRINT N'2) Süreçler: kim, hangi kilidi bekliyordu';
SELECT
    d.DeadlockNo,
    p.n.value('@spid', 'INT') AS Oturum,
    CASE
        WHEN p.n.value('@id', 'VARCHAR(50)') = d.Graph.value('(/deadlock/victim-list/victimProcess/@id)[1]', 'VARCHAR(50)')
            THEN 'KURBAN'
        ELSE 'devam etti'
    END AS Rol,
    p.n.value('@lockMode', 'VARCHAR(10)') AS IstenenKilit,
    p.n.value('@waitresource', 'VARCHAR(50)') AS BeklenenKaynak,
    p.n.value('@isolationlevel', 'VARCHAR(20)') AS Izolasyon,
    p.n.value('@lasttranstarted', 'DATETIME2(3)') AS TransactionBaslangicYerel,
    CONVERT(NVARCHAR(120), LTRIM(REPLACE(REPLACE(p.n.value('(inputbuf/text())[1]', 'NVARCHAR(MAX)'), CHAR(13), ' '), CHAR(10), ' '))) AS Komut
FROM @Deadlock AS d
CROSS APPLY d.Graph.nodes('/deadlock/process-list/process') AS p(n)
ORDER BY d.DeadlockNo, Oturum;

PRINT N'3) Kaynaklar: kim tutuyor, kim bekliyor';
SELECT
    d.DeadlockNo,
    r.n.value('local-name(.)', 'VARCHAR(15)') AS KaynakTuru,
    r.n.value('@objectname', 'NVARCHAR(60)') AS Nesne,
    r.n.value('@indexname', 'NVARCHAR(40)') AS Indeks,
    d.Graph.value('(/deadlock/process-list/process[@id = sql:column("ids.OwnerId")]/@spid)[1]', 'INT') AS TutanOturum,
    r.n.value('(owner-list/owner/@mode)[1]', 'VARCHAR(10)') AS TutulanKilit,
    d.Graph.value('(/deadlock/process-list/process[@id = sql:column("ids.WaiterId")]/@spid)[1]', 'INT') AS BekleyenOturum,
    r.n.value('(waiter-list/waiter/@mode)[1]', 'VARCHAR(10)') AS IstenenKilit
FROM @Deadlock AS d
CROSS APPLY d.Graph.nodes('/deadlock/resource-list/*') AS r(n)
CROSS APPLY
(
    SELECT
        r.n.value('(owner-list/owner/@id)[1]', 'VARCHAR(50)') AS OwnerId,
        r.n.value('(waiter-list/waiter/@id)[1]', 'VARCHAR(50)') AS WaiterId
) AS ids
ORDER BY d.DeadlockNo, Nesne;

PRINT N'4) Ham XML (SSMS: hücreye tıklayın, .xdl uzantısıyla kaydedip açın)';
SELECT d.DeadlockNo, d.Graph AS DeadlockGraph
FROM @Deadlock AS d
ORDER BY d.DeadlockNo;
GO
