/*
  DeadlockLab — veriyi başlangıç durumuna döndür
  sqlcmd: -i scripts/reset-lab-state.sql
  Hesap bakiyeleri 1000, siparişler Pending olur; RetryLog temizlenir.
  Extended Events oturumuna ve kayıtlı deadlock grafiklerine dokunmaz.
*/
USE [DeadlockLab];
GO

SET NOCOUNT ON;

EXEC dbo.usp_ResetLabData;
PRINT N'Lab verisi sıfırlandı.';
GO
