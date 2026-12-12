// Chat Toko versi webview: halaman chat Shopee Seller asli, satu tab per toko, jadi chat
// masuk seketika seperti di browser. Notifikasi dibaca dari halaman itu lewat shopee.js.
// Menutup jendela hanya menyembunyikannya ke tray. Dibangun dengan build.cmd.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: AssemblyTitle("Chat Toko")]
[assembly: AssemblyProduct("Chat Toko")]

class Toko
{
    public string Nama;
    public WebView2 Web;
    public Button Tombol;
    // nama pembeli -> (nomor pesan terakhir, waktunya)
    public readonly Dictionary<string, KeyValuePair<string, double>> Dikenal = new Dictionary<string, KeyValuePair<string, double>>();
    public bool SudahBaca, PerluLogin;
    public int Belum;
    public DateTime DimuatPada = DateTime.Now;
}

class ChatTokoWeb : Form
{
    const string Alamat = "https://seller.shopee.co.id/new-webchat/conversations";
    static readonly string[] NamaToko = BacaNamaToko();
    // Klik otomatis shopee.js (membuka "Semua Chat") hanya dibutuhkan saat halaman baru dimuat;
    // sesudah siap dimatikan supaya tidak merebut klik pemilik.
    const string SkripBaca = "(function(){if(!window.__ct)return null;var r=window.__ct.pantau();if(r.siap)window.__ct.klikKelompok=9e15;r.izin=Notification.permission;return r;})()";
    const int MuatUlangMenit = 30; // hanya saat jendela tersembunyi

    readonly List<Toko> daftar = new List<Toko>();
    readonly NotifyIcon tray = new NotifyIcon();
    readonly System.Windows.Forms.Timer jam = new System.Windows.Forms.Timer();
    readonly string berkasLog = Path.Combine(Application.StartupPath, "app.log");
    readonly double mulaiPantau = (DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalMilliseconds - 60000;
    readonly EventWaitHandle panggilan;

    Toko aktif, tokoNotif;
    bool sedangCek, tersembunyi, keluar, tadinyaPenuh;
    Rectangle batasTerakhir;
    string ikonKini = null;

    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr w);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr w, int perintah);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr w, int indeks);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr w, int indeks, int nilai);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    // Satu nama toko per baris di toko.txt (di sebelah .exe). Nama juga dipakai sebagai nama folder sesi.
    static string[] BacaNamaToko()
    {
        string berkas = Path.Combine(Application.StartupPath, "toko.txt");
        var nama = new List<string>();
        if (File.Exists(berkas))
            foreach (string baris in File.ReadAllLines(berkas))
            {
                string n = Regex.Replace(baris, @"[^\w \-]", "").Trim();
                if (n != "" && !nama.Contains(n)) nama.Add(n);
            }
        if (nama.Count == 0) nama.AddRange(new[] { "toko1", "toko2" });
        return nama.ToArray();
    }

    [STAThread]
    static void Main()
    {
        bool pertama;
        var panggil = new EventWaitHandle(false, EventResetMode.AutoReset, "ChatTokoWeb-buka", out pertama);
        // Dibuka kedua kali: minta app yang sudah jalan menampilkan jendelanya.
        if (!pertama) { panggil.Set(); return; }
        SetProcessDPIAware();
        Application.EnableVisualStyles();
        Application.Run(new ChatTokoWeb(panggil));
    }

    ChatTokoWeb(EventWaitHandle panggil)
    {
        panggilan = panggil;
        Text = "Chat Toko";
        using (var s = BukaIkon()) Icon = new Icon(s);
        var layar = Screen.PrimaryScreen.WorkingArea;
        Size = new Size(Math.Min(1400, layar.Width), Math.Min(900, layar.Height));
        StartPosition = FormStartPosition.CenterScreen;

        var isi = new Panel { Dock = DockStyle.Fill };
        var bar = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, Padding = new Padding(4), BackColor = Color.White };
        Controls.Add(isi);
        Controls.Add(bar);

        foreach (string nama in NamaToko)
        {
            var t = new Toko { Nama = nama, Web = new WebView2 { Dock = DockStyle.Fill } };
            t.Tombol = new Button { Text = nama, AutoSize = true, FlatStyle = FlatStyle.Flat, Padding = new Padding(14, 2, 14, 2) };
            t.Tombol.Click += delegate { Pilih(t); };
            bar.Controls.Add(t.Tombol);
            isi.Controls.Add(t.Web);
            daftar.Add(t);
        }
        var ulang = new Button { Text = "Muat ulang", AutoSize = true, FlatStyle = FlatStyle.Flat, Margin = new Padding(24, 3, 3, 3) };
        ulang.Click += delegate { if (aktif.Web.CoreWebView2 != null) aktif.Web.CoreWebView2.Reload(); };
        bar.Controls.Add(ulang);
        Pilih(daftar[0]);

        var menu = new ContextMenuStrip();
        var buka = new ToolStripMenuItem("Buka chat", null, delegate { Tampilkan(); });
        buka.Font = new Font(buka.Font, FontStyle.Bold);
        menu.Items.Add(buka);
        menu.Items.Add("Tes notifikasi", null, delegate { Beritahu(null, "Tes notifikasi", "Notifikasi chat baru akan muncul seperti ini."); });
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Keluar", null, delegate { keluar = true; Close(); });
        tray.ContextMenuStrip = menu;
        tray.MouseClick += delegate(object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) Tampilkan(); };
        tray.BalloonTipClicked += delegate { if (tokoNotif != null) Pilih(tokoNotif); Tampilkan(); };
        PasangIkon(0, false);
        tray.Visible = true;

        jam.Interval = 1000;
        jam.Tick += delegate { Cek(); };
    }

    protected override void OnLoad(EventArgs e)
    {
        base.OnLoad(e);
        ThreadPool.RegisterWaitForSingleObject(panggilan, delegate { BeginInvoke((Action)Tampilkan); }, null, -1, false);
        Log("app mulai");
        Siapkan();
    }

    async void Siapkan()
    {
        string skrip = File.ReadAllText(Path.GetFullPath(Path.Combine(Application.StartupPath, @"..\core\shopee.js")));
        foreach (var t in daftar)
        {
            try
            {
                // Halaman harus tetap hidup walau tabnya di belakang atau jendelanya disembunyikan.
                var opsi = new CoreWebView2EnvironmentOptions("--disable-background-timer-throttling --disable-backgrounding-occluded-windows --disable-renderer-backgrounding --disable-features=CalculateNativeWinOcclusion");
                // Folder data terpisah per toko, jadi login kedua toko tidak saling menimpa.
                var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Application.StartupPath, "data", t.Nama), opsi);
                await t.Web.EnsureCoreWebView2Async(env);
                await t.Web.CoreWebView2.AddScriptToExecuteOnDocumentCreatedAsync(skrip);
                // Izin diberikan supaya Shopee tidak menampilkan banner "notifikasi diblokir", tapi
                // notifikasi bawaan halaman diredam karena app sudah memberi notifikasi sendiri.
                await t.Web.CoreWebView2.Profile.SetPermissionStateAsync(CoreWebView2PermissionKind.Notifications, "https://seller.shopee.co.id", CoreWebView2PermissionState.Allow);
                t.Web.CoreWebView2.NotificationReceived += delegate(object s, CoreWebView2NotificationReceivedEventArgs e) { e.Handled = true; };
                var toko = t;
                t.Web.CoreWebView2.NavigationCompleted += delegate { toko.DimuatPada = DateTime.Now; };
                t.Web.CoreWebView2.Navigate(Alamat);
                Log("[" + t.Nama + "] membuka halaman chat");
            }
            catch (Exception ex)
            {
                Log("[" + t.Nama + "] gagal membuka webview: " + ex.Message);
                MessageBox.Show(this, "Webview toko " + t.Nama + " gagal dibuka:\n" + ex.Message, "Chat Toko");
            }
        }
        jam.Start();
    }

    async void Cek()
    {
        if (sedangCek) return;
        sedangCek = true;
        try
        {
            foreach (var t in daftar)
            {
                if (t.Web.CoreWebView2 == null) continue;
                bool perluLogin = Regex.IsMatch(t.Web.Source.AbsolutePath + t.Web.Source.Host, "login|signin|verify|captcha", RegexOptions.IgnoreCase);
                if (perluLogin != t.PerluLogin)
                {
                    t.PerluLogin = perluLogin;
                    Log("[" + t.Nama + "] " + (perluLogin ? "perlu login" : "sudah login"));
                    // Hanya sesi yang putus di tengah jalan yang dinotifikasi.
                    if (perluLogin && t.SudahBaca) Beritahu(t, "Sesi Shopee habis - " + t.Nama, "Klik untuk login lagi.");
                }
                if (perluLogin) continue;

                if (tersembunyi && (DateTime.Now - t.DimuatPada).TotalMinutes > MuatUlangMenit)
                {
                    t.DimuatPada = DateTime.Now;
                    t.Web.CoreWebView2.Reload();
                    continue;
                }

                string json = await t.Web.CoreWebView2.ExecuteScriptAsync(SkripBaca);
                if (string.IsNullOrEmpty(json) || json == "null") continue;
                var hasil = new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Deserialize<Dictionary<string, object>>(json);
                bool pertamaBaca = !t.SudahBaca;
                Olah(t, (IEnumerable)hasil["chat"]);
                if (pertamaBaca && t.SudahBaca) Log("[" + t.Nama + "] izin notifikasi halaman: " + hasil["izin"]);
            }

            int total = 0;
            bool adaLogin = false;
            foreach (var t in daftar)
            {
                total += t.Belum;
                adaLogin |= t.PerluLogin;
                string label = t.Nama + (t.PerluLogin ? " - login" : t.Belum > 0 ? " (" + t.Belum + ")" : "");
                if (t.Tombol.Text != label) t.Tombol.Text = label;
            }
            PasangIkon(total, adaLogin);
        }
        catch (Exception e) { Log("galat: " + e.Message); }
        finally { sedangCek = false; }
    }

    void Olah(Toko t, IEnumerable chat)
    {
        int jumlah = 0, belum = 0;
        var baru = new List<string>();
        foreach (Dictionary<string, object> c in chat)
        {
            jumlah++;
            belum += Convert.ToInt32(c["belum"]);
            string nama = (string)c["nama"], id = (string)c["id"];
            double waktu = Convert.ToDouble(c["waktu"]);
            if (id == "") continue;
            KeyValuePair<string, double> lama;
            bool kenal = t.Dikenal.TryGetValue(nama, out lama);
            if (kenal && lama.Key == id) continue;
            t.Dikenal[nama] = new KeyValuePair<string, double>(id, waktu);
            // Chat lama yang baru muncul karena daftar digulir tidak dihitung: waktunya sebelum app dibuka.
            if (t.SudahBaca && (bool)c["dariPembeli"] && waktu > mulaiPantau && (!kenal || waktu >= lama.Value))
                baru.Add(nama + ": " + (string)c["pesan"]);
        }
        if (jumlah == 0) return; // daftar sedang dimuat
        if (!t.SudahBaca) Log("[" + t.Nama + "] terbaca " + jumlah + " chat, " + belum + " belum dibaca");
        t.SudahBaca = true;
        t.Belum = belum;

        // Tidak perlu notif untuk chat yang sedang dilihat pemilik.
        bool sedangDilihat = !tersembunyi && Form.ActiveForm == this && aktif == t && belum == 0;
        if (baru.Count > 0 && !sedangDilihat)
            Beritahu(t, (baru.Count == 1 ? "Chat baru - " : baru.Count + " chat baru - ") + t.Nama, baru[0]);
    }

    void Pilih(Toko t)
    {
        aktif = t;
        t.Web.BringToFront(); // tab lain tetap "tampil" di belakang supaya halamannya terus diperbarui
        foreach (var x in daftar)
        {
            x.Tombol.BackColor = x == t ? Color.FromArgb(238, 77, 45) : Color.White;
            x.Tombol.ForeColor = x == t ? Color.White : Color.Black;
        }
    }

    // Jendela yang disembunyikan dipindah ke luar layar, bukan di-Hide, supaya webview tetap bekerja.
    void Sembunyikan()
    {
        if (tersembunyi) return;
        tadinyaPenuh = WindowState == FormWindowState.Maximized;
        if (WindowState != FormWindowState.Normal) WindowState = FormWindowState.Normal;
        batasTerakhir = Bounds;
        tersembunyi = true;
        Location = new Point(-32000, -32000);
        AturTaskbar(false);
    }

    void Tampilkan()
    {
        if (tersembunyi)
        {
            tersembunyi = false;
            AturTaskbar(true);
            Bounds = batasTerakhir;
            if (tadinyaPenuh) WindowState = FormWindowState.Maximized;
        }
        else if (WindowState == FormWindowState.Minimized) ShowWindow(Handle, 9);
        Activate();
        SetForegroundWindow(Handle);
    }

    void AturTaskbar(bool tampil)
    {
        const int GayaTambahan = -20, JendelaAlat = 0x80, JendelaApp = 0x40000;
        ShowWindow(Handle, 0);
        int gaya = GetWindowLong(Handle, GayaTambahan);
        gaya = tampil ? (gaya & ~JendelaAlat) | JendelaApp : (gaya & ~JendelaApp) | JendelaAlat;
        SetWindowLong(Handle, GayaTambahan, gaya);
        ShowWindow(Handle, tampil ? 5 : 4);
    }

    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (!keluar && e.CloseReason == CloseReason.UserClosing)
        {
            e.Cancel = true;
            Sembunyikan();
            return;
        }
        jam.Stop();
        tray.Visible = false;
        Log("app ditutup");
        base.OnFormClosing(e);
    }

    void Beritahu(Toko t, string judul, string isi)
    {
        tokoNotif = t;
        Log("notif: " + judul); // isi chat sengaja tidak dicatat
        tray.ShowBalloonTip(8000, judul, isi.Length > 250 ? isi.Substring(0, 250) : isi, ToolTipIcon.None);
    }

    static Stream BukaIkon()
    {
        return Assembly.GetExecutingAssembly().GetManifestResourceStream("ChatToko.ico");
    }

    // Ikon tray: ikon aplikasi, ditambah lencana angka belum dibaca (atau "!" bila perlu login).
    void PasangIkon(int belum, bool masalah)
    {
        string tulisan = masalah ? "!" : belum > 9 ? "9+" : belum > 0 ? belum.ToString() : "";
        tray.Text = masalah ? "Chat Toko - perlu login" : belum > 0 ? "Chat Toko - " + belum + " belum dibaca" : "Chat Toko";
        if (tulisan == ikonKini) return;
        ikonKini = tulisan;
        using (var gambar = new Bitmap(32, 32))
        {
            using (var g = Graphics.FromImage(gambar))
            using (var s = BukaIkon())
            using (var dasar = new Icon(s, 32, 32))
            using (var gambarDasar = dasar.ToBitmap())
            {
                g.DrawImage(gambarDasar, 0, 0, 32, 32);
                if (tulisan != "")
                {
                    using (var kuas = new SolidBrush(masalah ? Color.FromArgb(17, 24, 39) : Color.FromArgb(37, 99, 235)))
                    using (var huruf = new Font("Segoe UI", tulisan.Length > 1 ? 13 : 17, FontStyle.Bold, GraphicsUnit.Pixel))
                    using (var tengah = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                    {
                        g.SmoothingMode = SmoothingMode.AntiAlias;
                        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
                        g.FillEllipse(Brushes.White, 9, 9, 23, 23);
                        g.FillEllipse(kuas, 11, 11, 20, 20);
                        g.DrawString(tulisan, huruf, Brushes.White, new RectangleF(9, 9, 24, 24), tengah);
                    }
                }
            }
            IntPtr h = gambar.GetHicon();
            var ikon = (Icon)Icon.FromHandle(h).Clone();
            DestroyIcon(h);
            tray.Icon = ikon;
        }
    }

    void Log(string s)
    {
        try { File.AppendAllText(berkasLog, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + s + Environment.NewLine); }
        catch (IOException) { }
    }
}
