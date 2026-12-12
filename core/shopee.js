// Jembatan ke halaman web chat Shopee. Semua fungsi sinkron karena evaluateJavascript tidak menunggu Promise.
// Mengandalkan atribut data-cy milik Shopee, bukan nama class yang diacak.
(function () {
  if (window.__ct) return;
  var ct = (window.__ct = { tab: false, klikKelompok: 0, cobaKelompok: 0 });

  // Halaman Shopee mengganti querySelector/querySelectorAll dengan versi yang makan beberapa milidetik
  // per panggilan (sekali cek bisa 0,5 detik, boros baterai). Jadi elemen ditelusuri sendiri.
  function telusur(cocok, akar, satuSaja) {
    var hasil = [];
    akar = akar || document.documentElement;
    var e = akar.firstElementChild;
    while (e) {
      if (cocok(e)) { hasil.push(e); if (satuSaja) break; }
      if (e.firstElementChild) { e = e.firstElementChild; continue; }
      while (e !== akar && !e.nextElementSibling) e = e.parentElement;
      e = e === akar ? null : e.nextElementSibling;
    }
    return hasil;
  }
  function semua(cocok, akar) { return telusur(cocok, akar, false); }
  function satu(cocok, akar) { return telusur(cocok, akar, true)[0] || null; }
  function apa() { return true; }
  function bertag(tag) { return function (e) { return e.tagName === tag; }; }
  function bercy(nama) { return function (e) { return e.getAttribute('data-cy') === nama; }; }
  function dalamRowgroup(e) { return e.parentElement.getAttribute('role') === 'rowgroup'; }
  function pesanApaPun(e) { return (e.getAttribute('data-cy') || '').indexOf('webchat-message-') === 0; }
  function cy(nama, akar) { return satu(bercy(nama), akar); }
  function teks(e) { return e ? (e.textContent || '').trim() : ''; }
  function daun(akar) { return semua(function (e) { return !e.firstElementChild; }, akar); }
  function klik(e) { e.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true })); }

  function barisChat() {
    var daftar = cy('webchat-conversation-list');
    if (!daftar) return [];
    return semua(bercy('webchat-conversation-cell-name'), daftar).map(function (n) {
      var b = n;
      while (b.parentElement && b.parentElement.getAttribute('role') !== 'rowgroup') b = b.parentElement;
      return { el: b, namaEl: n, nama: teks(n) };
    });
  }

  function belumDibaca(baris) {
    var n = 0;
    daun(baris).forEach(function (e) {
      var s = teks(e);
      if (!/^\d{1,2}\+?$/.test(s)) return;
      var c = getComputedStyle(e).backgroundColor.match(/[\d.]+/g);
      if (c && +c[0] > 180 && +c[1] < 130 && +c[2] < 110 && (c.length < 4 || +c[3] > 0)) n += parseInt(s, 10);
    });
    return n;
  }

  // Data percakapan dipegang React, bukan di DOM. Simpul DOM bisa menunjuk salinan lama,
  // jadi dari dua salinan (fiber dan alternate) dipakai yang pesannya paling baru.
  function fiber(el) {
    var k = Object.keys(el).filter(function (x) { return /^__react(Fiber|InternalInstance)/.test(x); })[0];
    return k && el[k];
  }

  function dataChat(baris) {
    for (var f = fiber(baris), i = 0; f && i < 6; i++, f = f.return) {
      var a = f.memoizedProps && f.memoizedProps.conversation;
      var b = f.alternate && f.alternate.memoizedProps && f.alternate.memoizedProps.conversation;
      if (!a && !b) continue;
      if (!a || !b) return a || b;
      var x = String(a.last_message_time_nano || ''), y = String(b.last_message_time_nano || '');
      return y.length > x.length || (y.length === x.length && y > x) ? b : a;
    }
    return null;
  }

  // 'belum': pesan terakhir dari pembeli. 'otomatis': baru dijawab balasan otomatis Shopee.
  function statusBalas(c) {
    if (String(c.latest_message_from_id) === String(c.to_id)) return 'belum';
    return c.latest_message_source === 'server' ? 'otomatis' : 'sudah';
  }

  // Shopee mengelompokkan daftar chat, dan hanya kelompok "Semua Pembeli" yang memuat seluruhnya.
  // Bila kelompok lain yang terbuka, chat di luar kelompok itu tidak terbaca dan tidak bernotif.
  function semuaPembeli() {
    var daftar = cy('webchat-conversation-list');
    var judul = [];
    semua(dalamRowgroup, daftar || document.createElement('div')).forEach(function (r) {
      if (cy('webchat-conversation-cell-name', r)) return;
      var e = r;
      while (e.children.length === 1) e = e.firstElementChild;
      for (var f = fiber(e), i = 0; f && i < 7; i++, f = f.return) {
        var p = f.memoizedProps;
        if (p && p.cell && 'singleFolderStatus' in p) { judul.push({ el: e, kunci: p.cell.key, buka: p.singleFolderStatus }); break; }
      }
    });
    if (!judul.length || judul.some(function (j) { return j.buka === 'all_buyers'; })) {
      ct.cobaKelompok = 0;
      return true;
    }
    // Judul "Semua Pembeli" belum tergambar bila kelompok di atasnya panjang: tutup dulu kelompok itu.
    var tuju = judul.filter(function (j) { return j.kunci === 'all_buyers'; })[0]
      || judul.filter(function (j) { return j.kunci === j.buka; })[0];
    if (tuju && Date.now() - ct.klikKelompok > 4000) {
      ct.klikKelompok = Date.now();
      ct.cobaKelompok++;
      klik(tuju.el);
    }
    return false;
  }

  // Daftar percakapan untuk inbox dan notifikasi.
  ct.pantau = function () {
    if (!ct.tab) {
      var tab = semua(bertag('DIV')).filter(function (d) {
        return d.firstChild && d.firstChild.nodeType === 3 && /^(Semua Chat|All Chats)$/.test(d.firstChild.textContent.trim());
      })[0];
      if (tab) { klik(tab); ct.tab = true; }
    }
    var lengkap = semuaPembeli();
    var chat = barisChat().map(function (b) {
      var c = dataChat(b.el);
      if (c && c.to_name !== b.nama) c = null;
      var belum = belumDibaca(b.el);
      return {
        avatar: (c && c.to_avatar) || '',
        waktu: (c && Date.parse(c.last_message_time)) || 0,
        // Data pengirim terakhir bisa telat sesaat; pesan yang belum dibaca pasti belum dibalas.
        balas: belum > 0 ? 'belum' : c ? statusBalas(c) : '',
        // Untuk notif: nomor pesan terakhir dan apakah pengirimnya pembeli.
        id: String((c && c.latest_message_id) || ''),
        dariPembeli: !!c && String(c.latest_message_from_id) === String(c.to_id),
        nama: b.nama,
        jam: teks(cy('webchat-conversation-cell-timestamp', b.el)),
        pesan: teks(cy('webchat-conversation-cell-message', b.el)),
        belum: belum
      };
    });
    // Setelah beberapa kali gagal, daftar sebagian tetap dipakai dan ditandai supaya aplikasi memberi peringatan.
    var siap = ct.tab && !!cy('webchat-conversation-list') && (lengkap || ct.cobaKelompok >= 4);
    return { hal: location.host + location.pathname, siap: siap, lengkap: lengkap, chat: chat };
  };

  // Nama di kepala percakapan yang sedang terbuka harus sama persis, supaya balasan tidak salah kirim.
  function terbuka(nama) {
    var rinci = cy('webchat-conversation-detail');
    return !!rinci && daun(rinci).some(function (e) {
      return teks(e) === nama && !e.closest('[data-cy="webchat-conversation-detail-chat"]');
    });
  }

  ct.buka = function (nama) {
    if (terbuka(nama)) return 'ok';
    var b = barisChat().filter(function (x) { return x.nama === nama; })[0];
    if (!b) return 'tidak ada';
    klik(b.namaEl);
    return 'klik';
  };

  // Menutup percakapan lewat fungsi milik halaman, tanpa memuat ulang. Setelah tertutup,
  // chat yang masuk tetap terhitung belum dibaca sehingga notifnya tetap muncul.
  ct.tutup = function () {
    var b = barisChat()[0];
    for (var f = b && fiber(b.el), i = 0; f && i < 6; i++, f = f.return) {
      var tutup = f.memoizedProps && f.memoizedProps.setCurrentConversationId;
      if (tutup) { tutup({ conversationId: '' }); return 'ok'; }
    }
    return 'gagal';
  };

  ct.tertutup = function () {
    return cy('webchat-conversation-list') && !satu(pesanApaPun) ? 'ok' : 'belum';
  };

  ct.pesan = function (nama) {
    if (!terbuka(nama)) return { siap: false, daftar: [] };
    var wadah = cy('webchat-conversation-detail-message-container') || cy('webchat-conversation-detail-chat');
    var temuan = [];
    semua(apa, wadah).forEach(function (e) {
      var jenis = e.getAttribute('data-cy') || '';
      var y = e.getBoundingClientRect().top;
      if (jenis === 'webchat-message-receive' || jenis === 'webchat-message-send') {
        // Jam diambil dari baris teks: pada pesan keluar elemennya punya anak (tanda baca) sehingga bukan daun.
        var baris = (e.innerText || '').split('\n').map(function (s) { return s.trim(); }).filter(Boolean);
        var jam = '';
        for (var i = baris.length - 1; i >= 0 && !jam; i--) {
          if (/^\d{1,2}:\d{2}$/.test(baris[i])) jam = baris.splice(i, 1)[0];
        }
        var isi = baris.join('\n');
        // Gambar kecil (emoji, ikon) dilewati.
        var gambar = semua(bertag('IMG'), e).filter(function (i) {
          return i.getBoundingClientRect().width > 48 && /^https:/.test(i.src);
        }).slice(0, 4).map(function (i) { return { url: i.src, l: i.naturalWidth, t: i.naturalHeight }; });
        if (isi.length > 2000) isi = isi.slice(0, 2000) + '...';
        if (!isi && !gambar.length) isi = '[Isi lain, lihat di Shopee]';
        temuan.push({ y: y, keluar: jenis === 'webchat-message-send', teks: isi, gambar: gambar, jam: jam });
      } else if (!e.children.length && !e.closest('[data-cy^="webchat-message-"]')
          && /^(Hari ini|Kemarin|Today|Yesterday|\d{1,2} [A-Za-z]{3,9}( \d{4})?)$/.test(teks(e))) {
        temuan.push({ y: y, hari: teks(e) });
      }
    });
    temuan.sort(function (a, b) { return a.y - b.y; });
    temuan.forEach(function (t) { delete t.y; });
    return { siap: true, daftar: temuan };
  };

  function kotak() { var a = cy('webchat-conversation-detail-input'); return a && satu(bertag('TEXTAREA'), a); }

  function setKotak(t, nilai) {
    Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(t, nilai);
    t.dispatchEvent(new Event('input', { bubbles: true }));
  }

  ct.isi = function (nama, pesan) {
    var t = kotak();
    if (!terbuka(nama) || !t) return 'gagal';
    setKotak(t, pesan);
    return 'ok';
  };

  // Dipanggil sesaat setelah isi(). Hanya satu cara kirim supaya pesan tidak pernah terkirim dua kali.
  ct.kirim = function (nama, pesan) {
    var t = kotak();
    if (!terbuka(nama) || !t || t.value !== pesan) return 'gagal';
    var ikon = semua(function (e) { return e.tagName === 'svg' && e.classList.contains('chat-icon'); },
      cy('webchat-conversation-detail-input')).pop();
    if (!ikon) return 'gagal';
    klik(ikon);
    return 'ok';
  };

  // Hanya mengintip: 'terkirim' bila kotak sudah kosong. Tidak mengubah apa pun, jadi aman dipanggil berulang.
  ct.terkirim = function () {
    var t = kotak();
    if (!t) return 'tidak pasti';
    return t.value ? 'belum' : 'terkirim';
  };

  // 'terkirim' bila kotak sudah kosong; selain itu draf dibersihkan agar tidak tertinggal.
  ct.hasilKirim = function () {
    var t = kotak();
    if (!t) return 'tidak pasti';
    if (!t.value) return 'terkirim';
    setKotak(t, '');
    return 'gagal';
  };
})();
