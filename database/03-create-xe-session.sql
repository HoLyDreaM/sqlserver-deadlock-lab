/*
  DeadlockLab — Extended Events oturumu
  sqlcmd: -i database/03-create-xe-session.sql

  Yalnızca xml_deadlock_report olayı toplanır. Hedef dosya sınırlıdır:
  10 MB x 4 dosya, döngüsel. Dosya adı yolsuz verildiği için instance'ın
  varsayılan log klasörüne yazılır (Docker: /var/opt/mssql/log).

  STARTUP_STATE = OFF: instance yeniden başlarsa oturum kendiliğinden açılmaz.
  İşiniz bitince scripts/cleanup.sql ile kaldırın.
*/
SET NOCOUNT ON;

IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = N'DeadlockLab')
BEGIN
    DROP EVENT SESSION [DeadlockLab] ON SERVER;
    PRINT N'Eski DeadlockLab oturumu kaldırıldı.';
END
GO

CREATE EVENT SESSION [DeadlockLab] ON SERVER
ADD EVENT sqlserver.xml_deadlock_report
ADD TARGET package0.event_file
(
    SET filename = N'DeadlockLab.xel',
        max_file_size = (10),
        max_rollover_files = (4)
)
WITH
(
    MAX_MEMORY = 4096 KB,
    EVENT_RETENTION_MODE = ALLOW_SINGLE_EVENT_LOSS,
    MAX_DISPATCH_LATENCY = 1 SECONDS,
    STARTUP_STATE = OFF
);
GO

ALTER EVENT SESSION [DeadlockLab] ON SERVER STATE = START;
GO

PRINT N'Extended Events oturumu çalışıyor: DeadlockLab (xml_deadlock_report).';
GO
