// Uji untuk logika inti dan pembacaan halaman. Jalankan: ./macos/uji.sh
import AppKit
import WebKit

var gagal = 0

func periksa(_ benar: Bool, _ nama: String) {
    print(benar ? "  lulus  " : "  GAGAL  ", nama)
    if !benar { gagal += 1 }
}

func chat(_ nama: String, id: String, waktu: Double, pembeli: Bool = true, belum: Int = 0) -> Chat {
    Chat(nama: nama, pesan: "halo", id: id, waktu: waktu, dariPembeli: pembeli, belum: belum)
}

func ujiInti() {
    periksa(namaToko(nil) == ["toko1", "toko2"], "tanpa toko.txt pakai toko1 dan toko2")
    periksa(namaToko("\n  \n") == ["toko1", "toko2"], "toko.txt kosong pakai toko1 dan toko2")
    periksa(namaToko("a\r\n\r\nb/../c\r\na\r\n") == ["a", "bc"], "nama dibersihkan dan unik")

    periksa(idSimpan("toko-a") == idSimpan("toko-a"), "sesi toko tetap sama antar pembukaan")
    periksa(idSimpan("toko-a") != idSimpan("toko-b"), "sesi tiap toko terpisah")

    func di(_ alamat: String) -> Keadaan { keadaan(URL(string: alamat)) }
    periksa(di("https://seller.shopee.co.id/new-webchat/conversations?a=login") == .chat, "halaman chat dikenali")
    periksa(di("https://seller.shopee.co.id/buyer/login?next=x") == .login, "halaman login dikenali")
    periksa(di("https://shopee.co.id/verify/captcha") == .login, "captcha perlu tindakan pemilik")
    periksa(di("https://shopee.co.id/verify/traffic/error?x=1") == .diblokir, "blokir lalu lintas bukan sesi habis")
    periksa(di("https://seller.shopee.co.id/") == .lain, "beranda Seller Centre bukan halaman chat")
    periksa(keadaan(nil) == .chat, "belum ada alamat dianggap sedang memuat chat")

    var p = Pemantau(mulai: 1000)
    periksa(p.olah([chat("ani", id: "1", waktu: 2000, belum: 2), chat("budi", id: "5", waktu: 500, belum: 1)]) == [], "bacaan pertama tidak dinotifikasi")
    periksa(p.sudahBaca && p.belum == 3, "belum dibaca dijumlahkan")
    periksa(p.olah([chat("ani", id: "2", waktu: 3000)]) == ["ani: halo"], "pesan baru pembeli dinotifikasi")
    periksa(p.olah([chat("ani", id: "3", waktu: 4000, pembeli: false)]) == [], "pesan penjual tidak dinotifikasi")
    periksa(p.olah([]) == [] && p.belum == 0, "daftar kosong diabaikan")
    periksa(p.olah([chat("ani", id: "3", waktu: 4000, pembeli: false)]) == [], "tidak dinotifikasi ulang sesudah daftar kosong")
    periksa(p.olah([chat("citra", id: "9", waktu: 900)]) == [], "chat lama yang tergulir tidak dinotifikasi")
    periksa(p.olah([chat("dodi", id: "7", waktu: 5000)]) == ["dodi: halo"], "pembeli baru dinotifikasi")
    periksa(p.olah([chat("eka", id: "", waktu: 6000)]) == [], "chat tanpa nomor pesan dilewati")
}

// Tiruan halaman chat dengan atribut dan props React yang dibaca shopee.js.
let halamanTiruan = """
<!doctype html><body>
<div>Semua Chat</div>
<div data-cy="webchat-conversation-list"><div role="rowgroup"><div id="baris">
<div data-cy="webchat-conversation-cell-name">Ani</div>
<div data-cy="webchat-conversation-cell-message">stok ada?</div>
</div></div></div>
<script>
document.getElementById('baris')['__reactFiber$uji'] = { memoizedProps: { conversation: {
  to_name: 'Ani', to_id: '7', latest_message_from_id: '7', latest_message_id: 'm1',
  last_message_time: '2026-12-12T10:00:00Z', last_message_time_nano: '1' } } };
window.n = 0; setInterval(function () { window.n++; }, 100);
</script></body>
"""

func tunggu(_ detik: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(detik * 1e9))
}

@MainActor func ujiWeb() async {
    let jembatan = try! String(contentsOfFile: "core/shopee.js", encoding: .utf8)
    let web = buatWebView(simpanan: .nonPersistent(), jembatan: jembatan)
    web.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
    let jendela = NSWindow(contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
    jendela.contentView = web
    jendela.orderFront(nil)
    web.loadHTMLString(halamanTiruan, baseURL: URL(string: "https://seller.shopee.co.id/new-webchat/conversations"))

    var hasil: Hasil?
    for _ in 0..<50 where hasil?.siap != true {
        await tunggu(0.2)
        hasil = await baca(web)
    }
    periksa(hasil?.siap == true, "shopee.js asli membaca halaman")
    periksa(hasil?.chat.count == 1 && hasil?.chat.first?.id == "m1" && hasil?.chat.first?.dariPembeli == true, "isi chat terbaca")
    periksa(hasil?.izin == "granted", "Notification bawaan halaman diganti dan diizinkan")
    let agen = try? await web.evaluateJavaScript("navigator.userAgent") as? String
    periksa(agen?.contains("Version/") == true && agen?.contains("Safari/605") == true && agen?.contains("Chrome") == false,
            "identitas sesuai mesinnya (Safari), bukan mengaku Chrome")

    jendela.orderOut(nil)
    await tunggu(1)
    let awal = (try? await web.evaluateJavaScript("window.n") as? Int) ?? 0
    await tunggu(3)
    let akhir = (try? await web.evaluateJavaScript("window.n") as? Int) ?? 0
    print("  timer tersembunyi: \(akhir - awal) kali dalam 3 detik")
    periksa(akhir - awal >= 20, "halaman tetap hidup saat jendela tersembunyi")
}

@MainActor func ujiNamaToko() async {
    // fetch diganti di halaman tiruan, jadi uji ini tidak memanggil Shopee.
    for (jawaban, harap, nama) in [
        ("{ shop_name: ' Toko Ani ', username: 'ani.id', token: 'rahasia' }", "Toko Ani", "tab memakai nama toko yang login"),
        ("{ shop_name: '', username: 'ani.id' }", "ani.id", "tanpa nama toko pakai nama akun"),
        ("{ errcode: 2 }", nil, "jawaban tanpa nama diabaikan"),
    ] as [(String, String?, String)] {
        let web = buatWebView(simpanan: .nonPersistent(), jembatan: "")
        web.loadHTMLString("<script>window.fetch = async function () { return { json: async function () { return \(jawaban); } }; }; window.siap = 1;</script>",
                           baseURL: URL(string: "https://seller.shopee.co.id/new-webchat/conversations"))
        for _ in 0..<50 {
            await tunggu(0.1)
            if (try? await web.evaluateJavaScript("window.siap") as? Int) == 1 { break }
        }
        let hasil = await bacaNamaLogin(web)
        periksa(hasil == harap, nama)
    }
}

@main
struct Uji {
    @MainActor static func main() async {
        NSApplication.shared.setActivationPolicy(.accessory)
        ujiInti()
        await ujiWeb()
        await ujiNamaToko()
        print(gagal == 0 ? "semua uji lulus" : "\(gagal) uji gagal")
        exit(gagal == 0 ? 0 : 1)
    }
}
