/*
  Lab 01 — İzleme (isteğe bağlı üçüncü pencere)
  A ve B çalışırken bu sorguyu çalıştırın: kim kimi bekletiyor?
  Bloklamada tek yönlü bir zincir görürsünüz (B -> A). Deadlock'ta ise
  zincir kapanır ve SQL Server birkaç saniye içinde bir oturumu kurban seçer.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;

SELECT
    r.session_id          AS BekleyenOturum,
    r.blocking_session_id AS BekletenOturum,
    r.wait_type           AS BeklemeTuru,
    r.wait_time           AS BeklemeMs,
    r.wait_resource       AS Kaynak,
    t.text                AS CalisanKomut
FROM sys.dm_exec_requests AS r
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) AS t
WHERE r.blocking_session_id <> 0;
GO
