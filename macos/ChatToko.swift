// Chat Toko untuk macOS: halaman chat Shopee Seller asli, satu tab per toko. Padanan
// windows/ChatTokoWeb.cs. Menutup jendela hanya menyembunyikannya. Dibangun dengan build.sh.
import AppKit
import ServiceManagement
import UserNotifications
import WebKit

private let alamat = URL(string: "https://seller.shopee.co.id/new-webchat/conversations")!
private let muatUlangDetik: TimeInterval = 30 * 60 // hanya saat jendela tersembunyi
private let galatJaringan = [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorCannotFindHost,
    NSURLErrorCannotConnectToHost, NSURLErrorNetworkConnectionLost, NSURLErrorDNSLookupFailed,
    NSURLErrorSecureConnectionFailed]

@MainActor private final class Toko {
    let nama: String
    let web: WKWebView
    let tombol: NSButton
    var pemantau: Pemantau
    var keadaan = Keadaan.chat
    var keChatSesudahLogin = false
    var namaLogin: String? // nama toko di Shopee; `nama` tetap jadi kunci sesi
    var cariNamaPada = Date.distantPast
    var tampil: String { namaLogin ?? nama }
    var dimuatPada = Date()

    init(nama: String, web: WKWebView, tombol: NSButton, mulai: Double) {
        (self.nama, self.web, self.tombol) = (nama, web, tombol)
        pemantau = Pemantau(mulai: mulai)
    }
}

@MainActor private final class Aplikasi: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate,
    WKNavigationDelegate, WKUIDelegate, UNUserNotificationCenterDelegate {
    private var daftar: [Toko] = []
    private var aktif: Toko!
    private var jendela: NSWindow!
    private let wadah = NSView()
    private var ikonMenu: NSStatusItem!
    private let pilihanLogin = NSMenuItem(title: "Jalankan saat login", action: #selector(aturJalanOtomatis), keyEquivalent: "")
    private var sedangCek = false
    private var tersembunyi = false
    private var kegiatan: NSObjectProtocol?

    func applicationDidFinishLaunching(_ n: Notification) {
        // Supaya App Nap tidak memperlambat pemantauan; Mac tetap boleh tidur.
        kegiatan = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "memantau chat")
        catat("app mulai")
        pasangMenu()
        pasangJendela()
        pasangIkonMenu()
        let pusat = UNUserNotificationCenter.current()
        pusat.delegate = self
        pusat.requestAuthorization(options: [.alert, .sound]) { boleh, galat in
            catat(boleh ? "notifikasi diizinkan" : "notifikasi belum diizinkan " + (galat?.localizedDescription ?? ""))
        }
        let jam = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { self.cek() } }
        RunLoop.main.add(jam, forMode: .common)
        tampilkan()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        tampilkan()
        return false
    }

    func applicationWillTerminate(_ n: Notification) { catat("app ditutup") }

    // MARK: - Susunan

    private func berkasToko() -> URL {
        let folder = URL.applicationSupportDirectory.appending(path: "Chat Toko", directoryHint: .isDirectory)
        let berkas = folder.appending(path: "toko.txt")
        if !FileManager.default.fileExists(atPath: berkas.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? "toko1\ntoko2\n".write(to: berkas, atomically: true, encoding: .utf8)
        }
        return berkas
    }

    private func pasangJendela() {
        let layar = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1400, height: 900)
        jendela = NSWindow(contentRect: NSRect(x: 0, y: 0, width: min(1400, layar.width), height: min(900, layar.height - 40)),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        jendela.title = "Chat Toko"
        jendela.isReleasedWhenClosed = false
        jendela.delegate = self
        jendela.collectionBehavior = [.fullScreenNone] // disembunyikan saat layar penuh meninggalkan layar hitam
        jendela.center()
        jendela.setFrameAutosaveName("utama")

        let bar = NSStackView()
        bar.edgeInsets = NSEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)
        let tinggiBar: CGFloat = 40
        let isi = jendela.contentView!
        bar.frame = NSRect(x: 0, y: isi.bounds.height - tinggiBar, width: isi.bounds.width, height: tinggiBar)
        bar.autoresizingMask = [.width, .minYMargin]
        wadah.frame = NSRect(x: 0, y: 0, width: isi.bounds.width, height: isi.bounds.height - tinggiBar)
        wadah.autoresizingMask = [.width, .height]
        isi.addSubview(wadah)
        isi.addSubview(bar)

        let jembatan = Bundle.main.url(forResource: "shopee", withExtension: "js")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        guard let jembatan else {
            catat("shopee.js tidak ada di dalam paket")
            fatalError("shopee.js tidak ada di dalam paket")
        }
        let mulai = Date().timeIntervalSince1970 * 1000 - 60000
        for nama in namaToko(try? String(contentsOf: berkasToko(), encoding: .utf8)) {
            // Penyimpanan terpisah per toko, jadi login tidak saling menimpa.
            let web = buatWebView(simpanan: WKWebsiteDataStore(forIdentifier: idSimpan(nama)), jembatan: jembatan)
            web.frame = wadah.bounds
            web.autoresizingMask = [.width, .height]
            web.navigationDelegate = self
            web.uiDelegate = self
            wadah.addSubview(web)
            let tombol = NSButton(title: nama, target: self, action: #selector(klikTab(_:)))
            tombol.tag = daftar.count
            bar.addArrangedSubview(tombol)
            let toko = Toko(nama: nama, web: web, tombol: tombol, mulai: mulai)
            toko.namaLogin = UserDefaults.standard.string(forKey: "nama." + nama)
            daftar.append(toko)
            web.load(URLRequest(url: alamat))
            catat("[\(nama)] membuka halaman chat")
        }
        let ulang = NSButton(title: "Muat ulang", target: self, action: #selector(muatUlang))
        bar.addArrangedSubview(ulang)
        bar.setCustomSpacing(24, after: daftar[daftar.count - 1].tombol)
        pilih(daftar[0])
    }

    private func pasangMenu() {
        let utama = NSMenu()
        func submenu(_ judul: String, _ isi: [(String, Selector, String)]) {
            let menu = NSMenu(title: judul)
            for (teks, aksi, tombol) in isi { menu.addItem(withTitle: teks, action: aksi, keyEquivalent: tombol) }
            let induk = NSMenuItem()
            induk.submenu = menu
            utama.addItem(induk)
        }
        submenu("Chat Toko", [("Sembunyikan Chat Toko", #selector(NSApplication.hide(_:)), "h"),
                              ("Keluar", #selector(NSApplication.terminate(_:)), "q")])
        // Tanpa menu Edit, salin dan tempel tidak jalan di webview.
        submenu("Edit", [("Urungkan", Selector(("undo:")), "z"), ("Ulangi", Selector(("redo:")), "Z"),
                         ("Potong", #selector(NSText.cut(_:)), "x"), ("Salin", #selector(NSText.copy(_:)), "c"),
                         ("Tempel", #selector(NSText.paste(_:)), "v"), ("Pilih semua", #selector(NSText.selectAll(_:)), "a")])
        submenu("Jendela", [("Muat ulang", #selector(muatUlang), "r"), ("Kecilkan", #selector(NSWindow.performMiniaturize(_:)), "m"),
                            ("Tutup", #selector(NSWindow.performClose(_:)), "w")])
        NSApp.mainMenu = utama
    }

    private func pasangIkonMenu() {
        ikonMenu = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let gambar = NSApp.applicationIconImage.copy() as! NSImage
        gambar.size = NSSize(width: 18, height: 18)
        ikonMenu.button?.image = gambar
        ikonMenu.button?.imagePosition = .imageLeading
        ikonMenu.button?.toolTip = "Chat Toko"

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Buka chat", action: #selector(tampilkan), keyEquivalent: "")
        menu.addItem(withTitle: "Tes notifikasi", action: #selector(tesNotifikasi), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(pilihanLogin)
        menu.addItem(withTitle: "Ubah daftar toko (berlaku setelah dibuka ulang)", action: #selector(bukaDaftarToko), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Keluar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        ikonMenu.menu = menu
    }

    // MARK: - Aksi

    @objc private func klikTab(_ tombol: NSButton) { pilih(daftar[tombol.tag]) }

    private func pilih(_ t: Toko) {
        aktif = t
        wadah.addSubview(t.web, positioned: .above, relativeTo: nil) // tab lain tetap di belakang
        jendela.makeFirstResponder(t.web)
        for x in daftar { x.tombol.bezelColor = x === t ? NSColor(red: 238 / 255, green: 77 / 255, blue: 45 / 255, alpha: 1) : nil }
    }

    // Selalu kembali ke halaman chat, dari halaman mana pun.
    @objc private func muatUlang() { aktif.web.load(URLRequest(url: alamat)) }

    @objc private func tampilkan() {
        tersembunyi = false
        NSApp.setActivationPolicy(.regular)
        jendela.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // Tombol tutup hanya menyembunyikan; ikon Dock ikut hilang, pemantauan jalan terus.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender !== jendela { return true } // jendela login tambahan ditutup biasa
        tersembunyi = true
        jendela.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pilihanLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func aturJalanOtomatis() {
        let layanan = SMAppService.mainApp
        do {
            if layanan.status == .enabled { try layanan.unregister() } else { try layanan.register() }
            if layanan.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            tanya("Jalan otomatis gagal diatur", error.localizedDescription)
        }
    }

    @objc private func bukaDaftarToko() {
        NSWorkspace.shared.open([berkasToko()], withApplicationAt: URL(filePath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }

    @objc private func tesNotifikasi() {
        UNUserNotificationCenter.current().getNotificationSettings { atur in
            let ditolak = atur.authorizationStatus != .authorized
            Task { @MainActor in
                if ditolak {
                    self.tanya("Notifikasi belum diizinkan", "Buka System Settings > Notifications > Chat Toko, lalu aktifkan.")
                } else {
                    self.beritahu(nil, "Tes notifikasi", "Notifikasi chat baru akan muncul seperti ini.")
                }
            }
        }
    }

    // MARK: - Pemantauan

    private func cek() {
        if sedangCek { return }
        sedangCek = true
        Task {
            defer { sedangCek = false }
            for t in daftar { await cek(t) }
            perbaruiAngka()
        }
    }

    private func cek(_ t: Toko) async {
        let kini = keadaan(t.web.url)
        if kini != t.keadaan {
            t.keadaan = kini
            let tempat = (t.web.url?.host ?? "") + (t.web.url?.path ?? "")
            catat("[\(t.nama)] \(kini) di \(tempat)")
            // Halaman login sungguhan bisa berarti ganti akun: nama toko dicari lagi nanti.
            if kini == .login && tempat.contains("login") {
                t.keChatSesudahLogin = true
                t.namaLogin = nil
                t.cariNamaPada = .distantPast
                UserDefaults.standard.removeObject(forKey: "nama." + t.nama)
            }
            // Hanya yang terjadi di tengah jalan yang dinotifikasi.
            if t.pemantau.sudahBaca && kini == .login { beritahu(t, "Sesi Shopee habis - \(t.tampil)", "Klik untuk login lagi.") }
            if t.pemantau.sudahBaca && kini == .diblokir {
                beritahu(t, "Shopee memblokir sementara - \(t.tampil)", "Chat toko ini tidak terpantau. Jangan dimuat ulang berulang-ulang.")
            }
        }
        // Sesudah login Shopee membuka beranda Seller Centre; kembali ke chat sekali saja.
        if kini == .lain && t.keChatSesudahLogin && !t.web.isLoading {
            t.keChatSesudahLogin = false
            t.web.load(URLRequest(url: alamat))
        }
        if kini == .chat { t.keChatSesudahLogin = false } else { return }

        if tersembunyi && Date().timeIntervalSince(t.dimuatPada) > muatUlangDetik {
            t.dimuatPada = Date()
            t.web.reload()
            return
        }

        guard let hasil = await baca(t.web) else { return }
        if hasil.siap && t.namaLogin == nil && Date().timeIntervalSince(t.cariNamaPada) > 30 {
            t.cariNamaPada = Date()
            t.namaLogin = await bacaNamaLogin(t.web)
            if let nama = t.namaLogin {
                UserDefaults.standard.set(nama, forKey: "nama." + t.nama) // supaya tidak ditanyakan lagi ke Shopee
                catat("[\(t.nama)] nama toko: \(nama)")
            }
        }
        let pertama = !t.pemantau.sudahBaca
        let baru = t.pemantau.olah(hasil.chat)
        if pertama && t.pemantau.sudahBaca {
            catat("[\(t.nama)] terbaca \(hasil.chat.count) chat, \(t.pemantau.belum) belum dibaca, izin notifikasi halaman: \(hasil.izin)")
        }
        // Tidak perlu notif untuk chat yang sedang dilihat pemilik.
        let dilihat = !tersembunyi && NSApp.isActive && jendela.isKeyWindow && aktif === t && t.pemantau.belum == 0
        if let pertamaBaru = baru.first, !dilihat {
            beritahu(t, (baru.count == 1 ? "Chat baru - " : "\(baru.count) chat baru - ") + t.tampil, pertamaBaru)
        }
    }

    private func perbaruiAngka() {
        var total = 0
        var adaMasalah = false
        for t in daftar {
            total += t.pemantau.belum
            adaMasalah = adaMasalah || t.keadaan != .chat
            let status = switch t.keadaan {
                case .login: " - login"
                case .diblokir: " - diblokir"
                case .lain: " - bukan chat"
                case .chat: t.pemantau.belum > 0 ? " (\(t.pemantau.belum))" : ""
            }
            let label = t.tampil + status
            if t.tombol.title != label { t.tombol.title = label }
        }
        let angka = adaMasalah ? "!" : total > 0 ? String(total) : ""
        if ikonMenu.button?.title != angka {
            ikonMenu.button?.title = angka
            ikonMenu.button?.toolTip = adaMasalah ? "Chat Toko - ada toko yang tidak terpantau" : total > 0 ? "Chat Toko - \(total) belum dibaca" : "Chat Toko"
        }
    }

    // MARK: - Notifikasi

    private func beritahu(_ t: Toko?, _ judul: String, _ isi: String) {
        catat("notif: " + judul) // isi chat sengaja tidak dicatat
        let konten = UNMutableNotificationContent()
        konten.title = judul
        konten.body = String(isi.prefix(250))
        konten.sound = .default
        if let t { konten.userInfo = ["toko": t.nama] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: konten, trigger: nil)) { galat in
            if let galat { catat("notifikasi gagal: " + galat.localizedDescription) }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let nama = response.notification.request.content.userInfo["toko"] as? String
        await MainActor.run {
            if let t = daftar.first(where: { $0.nama == nama }) { pilih(t) }
            tampilkan()
        }
    }

    // MARK: - Webview

    private func namaUntuk(_ web: WKWebView) -> String { daftar.first { $0.web === web }?.nama ?? "?" }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        daftar.first { $0.web === web }?.dimuatPada = Date()
    }

    // Misalnya internet belum tersambung saat app jalan otomatis: dicoba lagi.
    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        guard e.domain == NSURLErrorDomain, galatJaringan.contains(e.code) else { return }
        catat("[\(namaUntuk(web))] gagal memuat, dicoba lagi 15 detik: \(e.localizedDescription)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            if !web.isLoading { web.load(URLRequest(url: alamat)) }
        }
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) {
        catat("[\(namaUntuk(web))] proses halaman mati, dimuat ulang")
        web.load(URLRequest(url: alamat))
    }

    // Jendela berukuran (login Google/Facebook) dibuka di dalam app supaya sesinya ikut;
    // tautan biasa yang minta tab baru dibuka di peramban.
    func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let lebar = windowFeatures.width?.doubleValue else {
            if let url = navigationAction.request.url, ["http", "https"].contains(url.scheme?.lowercased()) {
                NSWorkspace.shared.open(url)
            }
            return nil
        }
        let ukuran = NSRect(x: 0, y: 0, width: lebar, height: windowFeatures.height?.doubleValue ?? 650)
        let anak = WKWebView(frame: ukuran, configuration: configuration)
        anak.uiDelegate = self
        let sembul = NSWindow(contentRect: ukuran, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        sembul.title = "Chat Toko - \(daftar.first { $0.web === web }?.tampil ?? "login")"
        sembul.isReleasedWhenClosed = false
        sembul.contentView = anak
        sembul.center()
        sembul.delegate = self
        sembul.makeKeyAndOrderFront(nil)
        return anak
    }

    func webViewDidClose(_ web: WKWebView) {
        if web.window !== jendela { web.window?.close() }
    }

    // Mengirim foto ke pembeli.
    func webView(_ web: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.beginSheetModal(for: jendela) { completionHandler($0 == .OK ? panel.urls : nil) }
    }

    func webView(_ web: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        tanya("Shopee", message)
        completionHandler()
    }

    func webView(_ web: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        completionHandler(tanya("Shopee", message, batal: true))
    }

    @discardableResult private func tanya(_ judul: String, _ isi: String, batal: Bool = false) -> Bool {
        let kotak = NSAlert()
        kotak.messageText = judul
        kotak.informativeText = isi
        kotak.addButton(withTitle: "OK")
        if batal { kotak.addButton(withTitle: "Batal") }
        return kotak.runModal() == .alertFirstButtonReturn
    }
}

// Mencatat kejadian (nama toko, jumlah chat), bukan isi pesan.
private func catat(_ teks: String) {
    let berkas = URL.libraryDirectory.appending(path: "Logs/ChatToko.log")
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let baris = Data("\(format.string(from: Date())) \(teks)\n".utf8)
    if let f = try? FileHandle(forWritingTo: berkas) {
        defer { try? f.close() }
        _ = try? f.seekToEnd()
        try? f.write(contentsOf: baris)
    } else {
        try? baris.write(to: berkas)
    }
}

@main
struct Utama {
    @MainActor static func main() {
        let app = NSApplication.shared
        let aplikasi = Aplikasi()
        app.delegate = aplikasi
        app.setActivationPolicy(.regular)
        withExtendedLifetime(aplikasi) { app.run() }
    }
}
