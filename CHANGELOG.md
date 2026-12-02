# Changelog

## 2026-12-02

- Deadlock laboratuvarının ilk sürümü eklendi.
- Bloklama, iki oturumlu deadlock, Extended Events grafiğini okuma, tutarlı erişim sırası düzeltmesi ve güvenli retry ayrı lab klasörlerine ayrıldı.
- `xml_deadlock_report` için dosya hedefli, boyutu sınırlı `DeadlockLab` Extended Events oturumu eklendi.
- `run-two-sessions.ps1` iki oturumu eşzamanlı çalıştırır ve 1205 sayısını doğrular; script'ler Docker dışındaki instance'lar için `-Server` ve `-WindowsAuth` kabul eder.
- SQL Server yalnızca `127.0.0.1` üzerinde yayımlanır; SA şifresi `.env` içindedir.
