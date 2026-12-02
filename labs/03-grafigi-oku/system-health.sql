/*
  Lab 03 — system_health oturumundan okuma
  Özel bir oturum kurmadıysanız da SQL Server deadlock grafiğini varsayılan
  system_health oturumunda tutar. Dosyalar döngüsel yazıldığı için yoğun
  sistemlerde eski kayıtlar silinmiş olabilir; kalıcı gözlem için lab'deki
  gibi ayrı bir oturum daha öngörülebilirdir.
*/
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;

WITH RawEvent AS
(
    SELECT CAST(f.event_data AS XML) AS EventXml
    FROM sys.fn_xe_file_target_read_file(N'system_health*.xel', NULL, NULL, NULL) AS f
    WHERE f.object_name = N'xml_deadlock_report'
)
SELECT TOP (5)
    EventXml.value('(/event/@timestamp)[1]', 'DATETIME2(3)') AS EventTimeUtc,
    EventXml.value('(/event/data[@name="xml_report"]/value/deadlock/process-list/process[@id = /event/data[@name="xml_report"]/value/deadlock/victim-list/victimProcess/@id]/@spid)[1]', 'INT') AS KurbanOturum,
    EventXml.query('/event/data[@name="xml_report"]/value/deadlock') AS DeadlockGraph
FROM RawEvent
ORDER BY EventTimeUtc DESC;
GO
