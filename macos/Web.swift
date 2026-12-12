// Webview satu toko dan pembacaan halaman chat lewat core/shopee.js.
import WebKit

// Identitas bawaan WKWebView kemungkinan ditolak halaman chat.
private let identitas = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36"

// Melapor "granted" supaya Shopee tidak menampilkan banner "notifikasi diblokir", tapi diam
// karena app sudah memberi notifikasi sendiri.
private let penggantiNotifikasi = """
(function () {
  var N = function () { this.close = function () {}; this.addEventListener = function () {}; };
  N.permission = 'granted';
  N.requestPermission = function (cb) { if (cb) cb('granted'); return Promise.resolve('granted'); };
  window.Notification = N;
})();
"""

// Sama dengan SkripBaca versi Windows: klik otomatis shopee.js dimatikan sesudah halaman siap.
private let skripBaca = "(function(){if(!window.__ct)return null;var r=window.__ct.pantau();if(r.siap)window.__ct.klikKelompok=9e15;r.izin=Notification.permission;return JSON.stringify(r);})()"

struct Hasil: Decodable {
    let siap: Bool
    let chat: [Chat]
    let izin: String
}

@MainActor func buatWebView(simpanan: WKWebsiteDataStore, jembatan: String) -> WKWebView {
    let atur = WKWebViewConfiguration()
    atur.websiteDataStore = simpanan
    atur.preferences.inactiveSchedulingPolicy = .none // halaman tidak dibekukan saat di luar layar
    // Tanpa ini timer halaman tersembunyi melambat jadi sekali per detik. Kunci ini tidak resmi,
    // jadi diperiksa dulu supaya app tidak crash kalau macOS versi baru membuangnya.
    if atur.preferences.responds(to: NSSelectorFromString("_setHiddenPageDOMTimerThrottlingEnabled:")) {
        atur.preferences.setValue(false, forKey: "hiddenPageDOMTimerThrottlingEnabled")
    }
    for skrip in [penggantiNotifikasi, jembatan] {
        atur.userContentController.addUserScript(
            WKUserScript(source: skrip, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
    let web = WKWebView(frame: .zero, configuration: atur)
    web.customUserAgent = identitas
    return web
}

// Nama toko dari akun yang login. Jawaban Shopee juga berisi token, jadi hanya namanya yang keluar dari halaman.
private let skripNamaToko = """
const r = await fetch('/api/v2/login/', { credentials: 'same-origin' });
const d = await r.json();
return (d.shop_name || '').trim() || (d.username || '').trim() || null;
"""

@MainActor func bacaNamaLogin(_ web: WKWebView) async -> String? {
    (try? await web.callAsyncJavaScript(skripNamaToko, contentWorld: .page)) as? String
}

@MainActor func baca(_ web: WKWebView) async -> Hasil? {
    guard let teks = try? await web.evaluateJavaScript(skripBaca) as? String else { return nil }
    return try? JSONDecoder().decode(Hasil.self, from: Data(teks.utf8))
}
