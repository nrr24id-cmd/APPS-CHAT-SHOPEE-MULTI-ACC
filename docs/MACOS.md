# Membuat versi macOS

Belum ada kodenya. Ini rencana dan hal yang perlu diperhatikan. Padanan tiap bagian ada di `windows/ChatTokoWeb.cs`, dan `core/shopee.js` dipakai apa adanya.

## Alat

```sh
xcode-select --install
```

Cukup Swift dan `swiftc` dari Command Line Tools; proyek Xcode tidak wajib.

## Padanan

| Kebutuhan | Windows | macOS |
|---|---|---|
| Webview | WebView2 | `WKWebView` |
| Sesi terpisah per toko | folder data per toko | `WKWebsiteDataStore(forIdentifier:)`, butuh macOS 14 |
| Menyuntik skrip | `AddScriptToExecuteOnDocumentCreatedAsync` | `WKUserScript` |
| Membaca hasil | `ExecuteScriptAsync` | `evaluateJavaScript` |
| Ikon tray | `NotifyIcon` | `NSStatusItem` (menu bar) |
| Notifikasi | balon tray | `UNUserNotificationCenter` |
| Tetap hidup di latar | jendela dipindah ke luar layar | `ProcessInfo.beginActivity`, `inactiveSchedulingPolicy = .none` |
| Jalan otomatis | shortcut Startup | `SMAppService` |

## Yang perlu diperhatikan

- Setel `customUserAgent` menjadi Chrome desktop. Identitas bawaan `WKWebView` kemungkinan ditolak halaman chat.
- `UNUserNotificationCenter` hanya bekerja di dalam paket `.app` yang punya bundle identifier. Untuk pemakaian sendiri, tanda tangan ad-hoc (`codesign --sign -`) biasanya cukup.
- Jangan keluar saat jendela terakhir ditutup (`applicationShouldTerminateAfterLastWindowClosed` mengembalikan `false`).
- Jangan membuka percakapan secara otomatis, karena itu menandainya sudah dibaca.

## Urutan kerja yang disarankan

1. Satu jendela, satu `WKWebView`, login, pastikan halaman chat terbuka.
2. Suntik `shopee.js`, cetak hasil `__ct.pantau()` tiap detik.
3. Tambah notifikasi dengan aturan di [ARSITEKTUR.md](ARSITEKTUR.md).
4. Tambah toko kedua dengan data store terpisah.
5. Ikon menu bar, sembunyikan jendela, jalan otomatis.
