# Cara kerja

```
webview toko A ─┐
webview toko B ─┼─ halaman web chat Shopee + core/shopee.js ─ dibaca tiap 1 detik ─ notifikasi
webview toko …  ┘
```

Tiap toko punya webview dengan folder data sendiri, jadi cookie dan login tidak saling menimpa. `shopee.js` disuntikkan sebelum halaman dimuat dan memasang objek `window.__ct`.

## Jembatan `window.__ct`

Semua fungsi sinkron.

| Fungsi | Kegunaan |
|---|---|
| `pantau()` | Daftar percakapan untuk inbox dan notifikasi |
| `buka(nama)` / `tutup()` / `tertutup()` | Membuka dan menutup percakapan |
| `pesan(nama)` | Isi percakapan yang sedang terbuka |
| `isi(nama, teks)` / `kirim(nama, teks)` / `terkirim()` / `hasilKirim()` | Membalas |

Aplikasi Windows hanya memakai `pantau()`; membalas dilakukan langsung di halaman.

`pantau()` mengembalikan `{ hal, siap, lengkap, chat: [...] }`. Tiap chat berisi `nama`, `pesan`, `jam`, `waktu` (milidetik), `id` (nomor pesan terakhir), `dariPembeli`, `belum` (jumlah belum dibaca), `balas`, `avatar`.

## Aturan notifikasi

Notifikasi muncul kalau `id` pesan terakhir sebuah percakapan berubah, pengirimnya pembeli, dan waktunya sesudah aplikasi dibuka (dikurangi 60 detik). Chat yang sedang dilihat pemilik tidak dinotifikasi.

## Hal yang mudah terlewat

- Halaman Shopee mengganti `querySelector` dengan versi yang lambat, jadi elemen ditelusuri manual.
- Data percakapan diambil dari props React, elemen dicari lewat atribut `data-cy`.
- Membuka percakapan menandainya sudah dibaca di Shopee.
- Webview yang disembunyikan bisa diperlambat oleh sistem. Di Windows, jendela dipindah ke luar layar (bukan di-`Hide`) dan pembatasan latar belakang dimatikan.
- Shopee bisa menampilkan banner "notifikasi diblokir". Izin notifikasi halaman diberikan, lalu notifikasi bawaan halaman diredam supaya tidak dobel.
