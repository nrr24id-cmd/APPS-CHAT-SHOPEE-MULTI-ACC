// Logika tanpa antarmuka: daftar toko, sesi, dan aturan notifikasi (sama dengan versi Windows).
import CryptoKit
import Foundation

// Satu nama toko per baris. Karakter di luar huruf, angka, spasi, _ dan - dibuang.
func namaToko(_ teks: String?) -> [String] {
    var nama: [String] = []
    for baris in (teks ?? "").split(whereSeparator: \.isNewline) {
        let n = String(baris)
            .replacingOccurrences(of: #"[^\w \-]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if !n.isEmpty && !nama.contains(n) { nama.append(n) }
    }
    return nama.isEmpty ? ["toko1", "toko2"] : nama
}

// Pengenal penyimpanan sesi diturunkan dari nama, jadi tidak perlu file pemetaan.
func idSimpan(_ nama: String) -> UUID {
    var b = Array(SHA256.hash(data: Data(nama.utf8)).prefix(16))
    b[6] = b[6] & 0x0F | 0x50
    b[8] = b[8] & 0x3F | 0x80
    return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
}

enum Keadaan { case chat, login, diblokir, lain }

// Halaman apa yang sedang tampil. Chat hanya terpantau saat keadaannya .chat.
func keadaan(_ url: URL?) -> Keadaan {
    guard let url else { return .chat } // masih memuat
    let tempat = (url.host ?? "") + url.path
    func ada(_ pola: String) -> Bool { tempat.range(of: pola, options: [.regularExpression, .caseInsensitive]) != nil }
    if ada("verify/traffic") { return .diblokir } // pemblokiran Shopee, bukan sesi habis
    if ada("login|signin|verify|captcha") { return .login }
    return url.path.hasPrefix("/new-webchat") ? .chat : .lain
}

struct Chat: Decodable {
    let nama, pesan: String
    let id: String // nomor pesan terakhir
    let waktu: Double // milidetik
    let dariPembeli: Bool
    let belum: Int
}

struct Pemantau {
    private let mulai: Double
    private var dikenal: [String: (id: String, waktu: Double)] = [:]
    private(set) var sudahBaca = false
    private(set) var belum = 0

    init(mulai: Double) { self.mulai = mulai }

    // Mengembalikan "nama: pesan" untuk tiap pesan pembeli yang baru.
    mutating func olah(_ chat: [Chat]) -> [String] {
        var baru: [String] = []
        var jumlahBelum = 0
        for c in chat {
            jumlahBelum += c.belum
            if c.id.isEmpty { continue }
            let lama = dikenal[c.nama]
            if lama?.id == c.id { continue }
            dikenal[c.nama] = (c.id, c.waktu)
            // Chat lama yang baru muncul karena daftar digulir tidak dihitung: waktunya sebelum app dibuka.
            if sudahBaca && c.dariPembeli && c.waktu > mulai && c.waktu >= (lama?.waktu ?? 0) {
                baru.append(c.nama + ": " + c.pesan)
            }
        }
        if chat.isEmpty { return [] } // daftar sedang dimuat
        sudahBaca = true
        belum = jumlahBelum
        return baru
    }
}
