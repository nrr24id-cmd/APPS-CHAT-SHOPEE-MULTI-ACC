# APPS CHAT SHOPEE MULTI ACC

Aplikasi kecil di tray Windows atau menu bar macOS untuk chat beberapa toko Shopee sekaligus. Satu tab per toko, memakai halaman web chat Shopee Seller yang asli, ditambah notifikasi sistem saat pembeli mengirim pesan.

> Proyek pribadi. **Tidak berafiliasi dengan dan tidak didukung oleh Shopee.**

## Fitur

- Beberapa toko dalam satu jendela, sesi login tiap toko terpisah.
- Notifikasi Windows untuk pesan pembeli yang baru.
- Angka pesan belum dibaca di ikon tray dan di tab.
- Menutup jendela hanya menyembunyikannya ke tray, pemantauan jalan terus.
- Pemberitahuan kalau sesi login sebuah toko habis.
- Bisa otomatis menyala saat login Windows.

## Status

| Platform | Keadaan |
|---|---|
| Windows 10 / 11 (x64) | Tahap awal. Login dan pembacaan chat sudah jalan; notifikasi dari pesan pembeli sungguhan belum diuji menyeluruh. |
| macOS 14+ | Tahap awal. Login dan pembacaan chat sudah jalan dan tes notifikasi tampil; notifikasi dari pesan pembeli sungguhan belum diuji menyeluruh. Cara pasang di [docs/MACOS.md](docs/MACOS.md). |

## Pasang (Windows)

Butuh WebView2 Runtime (sudah ada di Windows 11). Kompiler C# bawaan Windows sudah cukup, tidak perlu Visual Studio.

1. Unduh atau `git clone` repo ini.
2. Unduh paket [Microsoft.Web.WebView2](https://www.nuget.org/packages/Microsoft.Web.WebView2) dari nuget.org (diuji dengan 1.0.4370.26), buka sebagai zip, lalu salin tiga file ini ke folder `windows/`:
   - `lib/net462/Microsoft.Web.WebView2.Core.dll`
   - `lib/net462/Microsoft.Web.WebView2.WinForms.dll`
   - `runtimes/win-x64/native/WebView2Loader.dll`
3. Buat `windows/toko.txt` berisi nama toko, satu per baris. Tanpa file ini yang muncul `toko1` dan `toko2`.

   ```
   toko-pertama
   toko-kedua
   ```

4. Bangun:

   ```powershell
   .\windows\build.cmd
   ```

5. Buka `windows\ChatTokoWeb.exe`, lalu login di tiap tab.

## Pakai

| Aksi | Hasil |
|---|---|
| Tutup jendela (X) | Sembunyi ke tray |
| Klik ikon tray atau notifikasi | Jendela terbuka lagi |
| Klik kanan ikon, **Tes notifikasi** | Mencoba notifikasi |
| Klik kanan ikon, **Keluar** | Berhenti total |

Jalan otomatis: jalankan `.\windows\pasang-autostart.cmd` sekali. Untuk membatalkan, Win+R, ketik `shell:startup`, hapus **Chat Toko**.

## Privasi

- Aplikasi membuka `seller.shopee.co.id` langsung. Tidak ada server perantara, analitik, atau telemetri dari proyek ini.
- Sesi login tersimpan di `windows/data/`. **Jangan bagikan folder itu**: siapa pun yang memegangnya bisa masuk ke toko.
- `app.log` mencatat kejadian (nama toko, jumlah chat), bukan isi pesan.

## Struktur

```
core/shopee.js   jembatan ke halaman chat, dipakai semua platform
windows/         aplikasi Windows (C#, WinForms, WebView2)
macos/           aplikasi macOS (Swift, AppKit, WKWebView)
docs/            cara kerja dan panduan macOS
```

## Batasan

- `core/shopee.js` bergantung pada susunan halaman Shopee. Kalau Shopee mengubahnya, daftar chat dan notifikasi bisa berhenti bekerja sampai skripnya disesuaikan.
- Pakai untuk toko milik sendiri, dan periksa ketentuan layanan Shopee. Risiko pemakaian ditanggung pemakai.

## Pengembangan

Cara kerjanya dijelaskan di [docs/ARSITEKTUR.md](docs/ARSITEKTUR.md). Perubahan dicatat di [CHANGELOG.md](CHANGELOG.md).

## Lisensi

[MIT](LICENSE)
