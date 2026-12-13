# Versi macOS

Butuh macOS 14 ke atas. Jalan di Mac Intel dan Apple Silicon.

## Pasang

```sh
xcode-select --install   # sekali saja, kalau belum punya swiftc
./macos/build.sh
cp -R "build/Chat Toko.app" /Applications/
open "/Applications/Chat Toko.app"
```

Saat pertama dibuka, pilih **Allow** pada permintaan notifikasi. Kalau terlewat: System Settings > Notifications > Chat Toko. Lalu login Shopee di tiap tab.

## Daftar toko

Tab dan notifikasi memakai nama toko dari akun yang login. Nama di `toko.txt` hanya tampil sebelum login, dan menentukan jumlah serta urutan tab.

Klik ikon di menu bar, **Ubah daftar toko**, tulis satu nama per baris, simpan, lalu keluar dan buka lagi aplikasinya. Berkasnya `~/Library/Application Support/Chat Toko/toko.txt`.

Sesi login terikat pada nama toko: nama yang diganti harus login ulang.

## Pakai

| Aksi | Hasil |
|---|---|
| Tombol tutup jendela atau Cmd+W | Sembunyi, pemantauan jalan terus, ikon Dock hilang |
| Ikon menu bar > **Buka chat**, atau klik notifikasi | Jendela terbuka lagi |
| Ikon menu bar > **Tes notifikasi** | Mencoba notifikasi |
| Ikon menu bar > **Jalankan saat login** | Menyalakan atau mematikan jalan otomatis |
| Cmd+Q atau **Keluar** | Berhenti total |

Angka di ikon menu bar adalah pesan belum dibaca. Tanda `!` berarti ada toko yang tidak terpantau; tabnya bertuliskan `login`, `diblokir`, atau `bukan chat`. **Muat ulang** selalu kembali ke halaman chat.

Kalau tab bertuliskan `diblokir`, Shopee menganggap aksesnya otomatis. Jangan dimuat ulang berulang-ulang. Kalau sering terjadi, berhenti memakai aplikasi ini untuk toko tersebut supaya akunnya tidak terkena pembatasan.

## Privasi

Sesi login disimpan macOS di `~/Library/WebKit/id.chattoko.mac/`. Log di `~/Library/Logs/ChatToko.log` mencatat kejadian (nama toko, jumlah chat), bukan isi pesan.

## Pengembangan

```sh
./macos/uji.sh
```

| Berkas | Isi |
|---|---|
| `macos/Inti.swift` | daftar toko, sesi, aturan notifikasi |
| `macos/Web.swift` | webview dan pembacaan lewat `core/shopee.js` |
| `macos/ChatToko.swift` | jendela, menu bar, notifikasi |
| `macos/uji.swift` | uji untuk dua berkas pertama |

Beda dengan WebView2 yang perlu diketahui:

- Identitas peramban mengikuti Safari yang terpasang. Versi pertama mengaku Chrome, dan Shopee mengalihkannya ke `/verify/traffic/error`.
- Halaman tidak memakai `Notification` bawaan webview: diberi pengganti yang diam dan melapor `granted`.
- `inactiveSchedulingPolicy = .none` saja tidak cukup; timer halaman tersembunyi tetap melambat jadi sekali per detik. Aplikasi mematikan `hiddenPageDOMTimerThrottlingEnabled`, pengaturan WebKit yang tidak resmi.
- Halaman tersembunyi tetap melapor `document.visibilityState` sebagai `hidden`.
