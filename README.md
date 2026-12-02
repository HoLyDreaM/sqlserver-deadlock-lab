# SQL Server Deadlock Lab

**Proje kökü:** `sqlserver-deadlock-lab/`

SQL Server deadlock'ını **iki oturumla bilerek üretmek**, Extended Events ile grafiğini yakalamak, XML'ini okumak, kök nedeni düzeltmek ve güvenli retry kurmak için küçük bir laboratuvar. Amaç 1205 hatasını gizlemek değil; çevrimin neden oluştuğunu görmek ve onu ortadan kaldırmaktır.

> Bu depo bir **demo / öğrenme** ortamıdır. Üretim veritabanına doğrudan uygulanmamalıdır.

## Proje amacı

- Bloklama ile deadlock arasındaki farkı aynı tabloda göstermek
- İki tabloyu ters sırada güncelleyen iki oturumla 1205 hatasını tekrarlanabilir biçimde üretmek
- `xml_deadlock_report` olayını ayrı bir Extended Events oturumuyla dosyaya yazmak
- Grafiği süreç / kaynak / bekleme ilişkisi olarak tabloya dökmek
- Kalıcı düzeltmeyi (tutarlı erişim sırası) aynı yük altında doğrulamak
- Yalnızca 1205'i tanıyan, sınırlı ve rastgele beklemeli retry örneği vermek

Senaryo makaledeki örnekle aynıdır: **Oturum A** önce `Accounts` sonra `Orders`, **Oturum B** önce `Orders` sonra `Accounts` satırını günceller.

```text
Oturum A (ödeme)                      Oturum B (iptal)
----------------                      ----------------
UPDATE Accounts (Hesap 1)   X kilidi
                                      UPDATE Orders (Sipariş 1)   X kilidi
UPDATE Orders (Sipariş 1)   bekler -> B
                                      UPDATE Accounts (Hesap 1)   bekler -> A
              çevrim: SQL Server birini kurban seçer (hata 1205)
```

## Kurulum

### Önkoşullar

- Docker Desktop (veya uyumlu runtime) **ya da** erişebildiğiniz bir SQL Server 2019+ instance'ı
- `sqlcmd` (PATH içinde); grafiği çizdirmek için SSMS
- `sqlcmd` çağrılarında `-I` ve `-f 65001` kullanılır. XML okuma sorguları `QUOTED_IDENTIFIER ON` ister.
- Extended Events oturumu sunucu düzeyindedir: `ALTER ANY EVENT SESSION` izni gerekir (Docker'da `sa` yeterli).

### Ortam dosyası ve güvenlik

```powershell
copy .env.example .env
```

- **Şifreleri repoya yazmayın** — yalnızca `.env` (gitignore).
- `.env.example` içindeki `MSSQL_SA_PASSWORD=YourStrong!Passw0rd` **örnek / varsayılandır**. Laboratuvar dışında kullanmayın; kendi güçlü SA şifrenizi `.env` içinde tanımlayın.
- Port yayını **yalnızca localhost**: `127.0.0.1:${MSSQL_HOST_PORT}:1433` — LAN'a açık değildir.
- Varsayılan host portu **14337** (yerel `1433` ve diğer lab'lerle çakışmasın diye).
- Script'ler şifreyi komut satırına yazmaz; `SQLCMDPASSWORD` ortam değişkeniyle geçirir.

### Docker ile

```powershell
.\scripts\setup.ps1
.\scripts\run-lab.ps1
```

`setup.ps1` yoksa `.env` kopyalar ve container'ı ayağa kaldırır. `run-lab.ps1` healthy olmasını bekler, veritabanını, şemayı ve Extended Events oturumunu kurar, smoke testleri çalıştırır.

Durdurma: `docker compose down`. Veri volume'unu silmek için `docker compose down -v`.

### Mevcut bir SQL Server ile (Docker'sız)

Bütün script'ler `-Server` ve `-WindowsAuth` parametrelerini kabul eder:

```powershell
.\scripts\run-lab.ps1 -Server "localhost\SQL2019" -WindowsAuth
```

Bu yol instance'ta `DeadlockLab` adında bir veritabanı ve aynı adlı bir Extended Events oturumu oluşturur. İşiniz bitince kaldırın:

```powershell
.\scripts\run-sql.ps1 -File .\scripts\cleanup.sql -Server "localhost\SQL2019" -WindowsAuth
```

### Elle bootstrap (sıra önemli)

`<port>` = `.env` içindeki `MSSQL_HOST_PORT` (varsayılan `14337`):

```bash
sqlcmd -S localhost,<port> -U sa -P "<sifre>" -C -I -f 65001 -i database/01-create-database.sql
sqlcmd -S localhost,<port> -U sa -P "<sifre>" -C -I -f 65001 -i database/02-create-schema.sql
sqlcmd -S localhost,<port> -U sa -P "<sifre>" -C -I -f 65001 -i database/03-create-xe-session.sql
sqlcmd -S localhost,<port> -U sa -P "<sifre>" -C -I -f 65001 -i scripts/run-smoke-tests.sql
```

Betikler tekrar çalıştırılabilir. `02-create-schema.sql` veriyi başlangıç durumuna döndürür; `03-create-xe-session.sql` oturumu silip yeniden kurar.

## Domain modeli

| Nesne | Rol |
|-------|-----|
| `Accounts` | 2 hesap, başlangıç bakiyesi 1000 |
| `Orders` | 2 sipariş, başlangıç durumu `Pending` |
| `RetryLog` | Lab 05'te her denemenin sonucu (`Retry` / `Success` / `GaveUp`) |
| `dbo.usp_PayOrder` | Ödeme: önce `Accounts`, sonra `Orders`; `Status = 'Pending'` koşulu çift ödemeyi engeller |
| `dbo.usp_PayOrder_WithRetry` | Yalnızca 1205'te, sınırlı sayıda, artan + rastgele beklemeyle yeniden dener |
| `dbo.usp_ResetLabData` | Veriyi başlangıç durumuna döndürür |
| XE oturumu `DeadlockLab` | Yalnızca `xml_deadlock_report`; dosya hedefi 10 MB × 4, döngüsel |

**İndeks kararı:** bütün erişim birincil anahtar üzerinden tek satırdır, bu yüzden kümelenmiş PK dışında indeks yoktur. Her `UPDATE` tek bir KEY kilidi alır ve grafik sade kalır. Geniş tarama ve fazladan kilit bu laboratuvarın konusu değildir.

**İzolasyon:** `READ_COMMITTED_SNAPSHOT` bilerek kapalıdır. Senaryo yazma-yazma çakışmasıdır; satır sürümleme bu çevrimi zaten çözmez.

## Lab listesi

| # | Klasör | Makale adımı | Ne gösterir? |
|---|--------|--------------|--------------|
| 01 | `labs/01-bloklama-vs-deadlock` | 1 | B bekler, A bitince devam eder — hata yok |
| 02 | `labs/02-deadlock-uret` | 1–2 | Ters erişim sırası → çevrim → 1205 |
| 03 | `labs/03-grafigi-oku` | 2–3 | XE dosyasından grafiği okuma; `system_health` karşılığı |
| 04 | `labs/04-tutarli-sira-duzeltmesi` | 4–5 | Aynı iş, aynı sıra → deadlock yok, yalnızca kısa bekleme |
| 05 | `labs/05-guvenli-retry` | 6 | Kurban oturum yeniden dener ve başarılı olur |

### Script ile (önerilen)

`run-two-sessions.ps1` veriyi sıfırlar, `session-a.sql` ve `session-b.sql` dosyalarını iki ayrı bağlantıda (B, A'dan 1 saniye sonra) çalıştırır ve çıktıdaki 1205 sayısını beklenenle karşılaştırır.

```powershell
.\scripts\run-two-sessions.ps1 -Lab 01
.\scripts\run-two-sessions.ps1 -Lab 02
.\scripts\run-sql.ps1 -File .\labs\03-grafigi-oku\read-deadlock-graph.sql
.\scripts\run-two-sessions.ps1 -Lab 04
.\scripts\run-two-sessions.ps1 -Lab 05
```

### Elle (SSMS'te iki pencere)

1. `scripts/reset-lab-state.sql` çalıştırın.
2. Birinci pencerede `session-a.sql` dosyasını başlatın.
3. **10 saniye içinde** ikinci pencerede `session-b.sql` dosyasını başlatın.
4. Lab 01'de üçüncü bir pencerede `who-is-blocked.sql` ile bekleme zincirini izleyebilirsiniz.

## Beklenen çıktı

Aşağıdaki çıktılar laboratuvarın SQL Server 2019 üzerinde çalıştırılmasından alınmıştır. Oturum numaraları ve süreler sizde farklı olur.

**Lab 02 — bir oturum kurban seçilir:**

```text
----- Session A -----
A: Hesap 1 kilitlendi, bekleniyor...
Msg 1205, Level 13, State 51, Server ..., Line 17
Transaction (Process ID 53) was deadlocked on lock resources with another process
and has been chosen as the deadlock victim. Rerun the transaction.

----- Session B -----
B: Sipariş 1 kilitlendi, bekleniyor...
B: tamamlandı (kurban A oldu).
```

**Lab 03 — grafiğin tablo hali (sütunlar kısaltılmıştır):**

```text
2) Süreçler
Oturum  Rol         IstenenKilit  Komut
53      KURBAN      X             ... UPDATE dbo.Accounts ...   (A: Accounts -> Orders)
54      devam etti  X             ... UPDATE dbo.Orders ...     (B: Orders -> Accounts)

3) Kaynaklar
KaynakTuru  Nesne                     Indeks       TutanOturum  BekleyenOturum
keylock     DeadlockLab.dbo.Accounts  PK_Accounts  53           54
keylock     DeadlockLab.dbo.Orders    PK_Orders    54           53
```

Çevrim son tabloda okunur: 53 `Accounts` satırını tutup `Orders` bekliyor, 54 `Orders` satırını tutup `Accounts` bekliyor. Dördüncü sonuç kümesindeki ham XML'i SSMS'te `.xdl` uzantısıyla kaydedip açarsanız aynı ilişki grafik olarak çizilir.

**Lab 04 — aynı iş, deadlock yok:** B yaklaşık 9 saniye bekler (A'nın transaction süresi) ve hatasız biter.

**Lab 05 — retry:**

```text
Attempt  ErrorNumber  WaitMs  Outcome
1        1205         347     Retry
2        NULL         NULL    Success

AccountId  Balance  OrderId  Status
2          975.00   2        Paid
```

Bakiye yalnızca bir kez düşer: kurbanın ilk denemesi tamamen geri alınmıştır.

## Grafik okuma notları

- `victim-list`: SQL Server'ın geri aldığı süreç. Varsayılan olarak geri alması en ucuz olan seçilir; `SET DEADLOCK_PRIORITY` bunu değiştirir (lab 05 bu yüzden `LOW` kullanır).
- `process-list`: her süreç için oturum, istenen kilit (`lockMode`), beklenen kaynak (`waitresource`), izolasyon seviyesi ve çalışan komut (`inputbuf`).
- `resource-list`: nesne ve indeks adı, kilidi tutan (`owner-list`) ve bekleyen (`waiter-list`) süreçler.
- Olay zamanı (`EventTimeUtc`) UTC'dir; süreçlerdeki transaction başlangıcı sunucunun yerel saatidir.
- Olay dosyaya yaklaşık 1 saniyede yazılır. Deadlock'tan hemen sonra sorgu boş dönerse birkaç saniye bekleyin.
- `labs/03-grafigi-oku/system-health.sql`, özel oturum olmadan varsayılan `system_health` oturumundan aynı grafiği okur.

## Production notları

- Demo sonucu üretim davranışı değildir. Gerçek deadlock'lar çoğu zaman geniş tarama, eksik indeks veya paralel planlar içerir.
- Düzeltmede ilk bakılacak yer **erişim sırası** ve **transaction kapsamıdır**; izolasyon seviyesini yükseltmek ya da her tabloya indeks eklemek ilk hamle değildir.
- Lab 04'teki düzeltmenin bedeli beklemedir. Deadlock sayısının sıfıra inmesi tek başına başarı ölçütü değildir; süreyi de ölçün.
- Retry kök neden düzeltmesinin yerine geçmez. Yalnızca 1205'i yakalayın, deneme sayısını ve toplam süreyi sınırlayın, yan etkisi olan işlemleri idempotent tutun.
- Örnekteki retry T-SQL içindedir; aynı politika uygulama katmanında da (ör. .NET'te `SqlException.Number == 1205`) uygulanır.
- Özel Extended Events oturumunda dosya boyutunu ve saklama süresini sınırlayın. `inputbuf` sorgu metni içerir; kişisel veri taşıyabileceği için dosyaya erişimi kısıtlayın.
- `DEADLOCK_PRIORITY` çevrimi önlemez, yalnızca kurbanı belirler.

## Dosya yapısı

```text
sqlserver-deadlock-lab/
├── database/
│   ├── 01-create-database.sql
│   ├── 02-create-schema.sql
│   └── 03-create-xe-session.sql
├── labs/
│   ├── 01-bloklama-vs-deadlock/
│   ├── 02-deadlock-uret/
│   ├── 03-grafigi-oku/
│   ├── 04-tutarli-sira-duzeltmesi/
│   └── 05-guvenli-retry/
├── scripts/
│   ├── setup.ps1
│   ├── run-lab.ps1
│   ├── run-two-sessions.ps1
│   ├── run-sql.ps1
│   ├── lab-common.ps1
│   ├── reset-lab-state.sql
│   ├── run-smoke-tests.sql
│   └── cleanup.sql
├── docker/
│   └── wait-healthy.sh
├── docker-compose.yml
├── .env.example
├── .gitattributes
├── .gitignore
├── LICENSE
├── CHANGELOG.md
└── README.md
```

## Kaynaklar

- [Deadlocks guide](https://learn.microsoft.com/sql/relational-databases/sql-server-deadlocks-guide?view=sql-server-ver17)
- [Use the system_health session](https://learn.microsoft.com/sql/relational-databases/extended-events/use-the-system-health-session)
- [Transaction locking and row versioning guide](https://learn.microsoft.com/sql/relational-databases/sql-server-transaction-locking-and-row-versioning-guide?view=sql-server-ver17)

## İlgili Makale

[SQL Server Deadlock'larını Anlama ve Önleme: Extended Events ile 6 Adım](https://www.mehmet-ozdemir.com.tr/sql-server-deadlock-extended-events-teshis/)

İlgili diğer örnek projeler:

- [sql-server-query-store-regression-demo](https://github.com/HoLyDreaM/sql-server-query-store-regression-demo) — Query Store ile plan regresyonları
- [sqlserver-performance-lab](https://github.com/HoLyDreaM/sqlserver-performance-lab) — yavaş sorgu analizi
- [aspnetcore-api-idempotency](https://github.com/HoLyDreaM/aspnetcore-api-idempotency) — retry'ı güvenli kılan idempotency desenleri

## Yazar

Mehmet Özdemir | https://www.mehmet-ozdemir.com.tr/

## Lisans

MIT — bkz. `LICENSE`.
