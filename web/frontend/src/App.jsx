import { useEffect, useState } from "react";
import {
  ArrowRight,
  Bike,
  BookOpen,
  Calculator,
  Check,
  ChevronDown,
  CloudUpload,
  FileText,
  Layers,
  LineChart,
  Menu,
  ShoppingBasket,
  SlidersHorizontal,
  TrendingUp,
  X,
} from "lucide-react";
import { HARGA, MENU_CONTOH, alamatApp, rupiah } from "./konten.js";

const LABEL_STATUS = { aman: "Aman", tipis: "Tipis", rugi: "Rugi" };

function Logo({ ukuran = 34 }) {
  return (
    <span className="logo">
      <img src={`${import.meta.env.BASE_URL}ikon.svg`} width={ukuran} height={ukuran} alt="" />
      <span>Takar</span>
    </span>
  );
}

function Status({ status }) {
  return <span className={`status status-${status}`}>{LABEL_STATUS[status]}</span>;
}

/** Munculkan elemen bertanda .muncul saat masuk layar. */
function useMunculSaatTerlihat() {
  useEffect(() => {
    const el = document.querySelectorAll(".muncul");
    if (!("IntersectionObserver" in window)) {
      el.forEach((e) => e.classList.add("terlihat"));
      return;
    }
    const pengamat = new IntersectionObserver(
      (isi) =>
        isi.forEach((i) => {
          if (i.isIntersecting) {
            i.target.classList.add("terlihat");
            pengamat.unobserve(i.target);
          }
        }),
      { rootMargin: "0px 0px -10% 0px" },
    );
    el.forEach((e) => pengamat.observe(e));
    return () => pengamat.disconnect();
  }, []);
}

function Kepala() {
  const [buka, setBuka] = useState(false);
  const tautan = [
    ["#fitur", "Fitur"],
    ["#cara-kerja", "Cara kerja"],
    ["#harga", "Harga"],
    ["#tanya", "Tanya jawab"],
  ];
  return (
    <header className="kepala">
      <div className="wadah kepala-isi">
        <a href="#" aria-label="Takar, ke atas">
          <Logo />
        </a>
        <nav className={buka ? "nav buka" : "nav"} aria-label="Navigasi utama">
          {tautan.map(([href, teks]) => (
            <a key={href} href={href} onClick={() => setBuka(false)}>
              {teks}
            </a>
          ))}
          <a className="tombol tombol-gelap tombol-kecil" href="#daftar" onClick={() => setBuka(false)}>
            Gabung daftar tunggu
          </a>
        </nav>
        <button
          className="tombol-menu"
          aria-label={buka ? "Tutup menu" : "Buka menu"}
          aria-expanded={buka}
          onClick={() => setBuka(!buka)}
        >
          {buka ? <X size={22} /> : <Menu size={22} />}
        </button>
      </div>
    </header>
  );
}

function MockupHp() {
  const rata = Math.round(MENU_CONTOH.reduce((t, m) => t + m.margin, 0) / MENU_CONTOH.length);
  const jumlah = (s) => MENU_CONTOH.filter((m) => m.status === s).length;
  return (
    <div className="hp" aria-label="Tampilan aplikasi Takar: daftar menu dengan HPP, harga jual, dan status margin">
      <div className="hp-layar">
        <div className="hp-status">
          <span>09.41</span>
          <span className="hp-kamera" />
          <span>100%</span>
        </div>
        <p className="hp-sapa">Selamat pagi,</p>
        <p className="hp-usaha">Usaha Ayam Geprek</p>
        <div className="hp-hero">
          <p className="hp-hero-label">Rata-rata margin menu</p>
          <p className="hp-hero-angka">
            {rata}
            <span>%</span>
          </p>
          <div className="hp-chip">
            <span className="chip-aman">● {jumlah("aman")} Aman</span>
            <span className="chip-tipis">● {jumlah("tipis")} Tipis</span>
            <span className="chip-rugi">● {jumlah("rugi")} Rugi</span>
          </div>
        </div>
        <p className="hp-judul-daftar">Menu kamu</p>
        {MENU_CONTOH.map((m) => (
          <div className="hp-baris" key={m.nama}>
            <div>
              <p className="hp-nama">{m.nama}</p>
              <p className="hp-detail">
                HPP {rupiah(m.hpp)} · jual {rupiah(m.jual)}
              </p>
            </div>
            <div className="hp-kanan">
              <Status status={m.status} />
              <p className={m.margin < 0 ? "hp-margin negatif" : "hp-margin"}>{m.margin}%</p>
            </div>
          </div>
        ))}
        <div className="hp-tab">
          <span className="aktif">Beranda</span>
          <span>Resep</span>
          <span className="hp-plus">+</span>
          <span>Bahan</span>
          <span>Lainnya</span>
        </div>
      </div>
    </div>
  );
}

function Hero() {
  return (
    <section className="hero">
      <div className="wadah hero-isi">
        <div className="hero-teks">
          <p className="lencana">Untuk UMKM makanan & minuman</p>
          <h1>
            Tahu <span className="sorot">untung</span> tiap porsi, sebelum terlambat.
          </h1>
          <p className="hero-sub">
            Takar menghitung modal (HPP) per porsi dari harga bahan dan takaran resepmu, lengkap dengan
            komisi GoFood, GrabFood, dan ShopeeFood. Kamu langsung tahu menu mana yang{" "}
            <strong>Aman</strong>, <strong>Tipis</strong>, atau <strong>Rugi</strong>.
          </p>
          <div className="hero-aksi">
            <a className="tombol tombol-lime" href="#daftar">
              Gabung daftar tunggu <ArrowRight size={18} />
            </a>
            <a className="tombol tombol-garis" href="#cara-kerja">
              Lihat cara kerja
            </a>
          </div>
          <ul className="hero-poin">
            <li>
              <Check size={16} /> Gratis untuk {HARGA.batasResepGratis} resep
            </li>
            <li>
              <Check size={16} /> Aplikasi Android
            </li>
            <li>
              <Check size={16} /> Bahasa Indonesia
            </li>
          </ul>
        </div>
        <MockupHp />
      </div>
    </section>
  );
}

function Masalah() {
  const isi = [
    ["Harga bahan berubah tiap minggu", "Cabai, minyak, dan ayam naik pelan-pelan. Harga jual tetap, untung menipis tanpa terasa."],
    ["Komisi ojol sering lupa dihitung", "Potongan aplikasi 20% bisa mengubah menu yang terlihat untung jadi rugi."],
    ["Hitung di kertas makan waktu", "Takaran sdm, gram, butir, ditambah susut bahan. Satu resep bisa setengah jam."],
  ];
  return (
    <section className="masalah">
      <div className="wadah">
        <h2 className="muncul">Ramai pembeli, tapi kok untungnya tipis?</h2>
        <div className="grid-3">
          {isi.map(([judul, teks], i) => (
            <div className="kartu muncul" key={judul} style={{ "--tunda": `${i * 80}ms` }}>
              <p className="masalah-no">0{i + 1}</p>
              <h3>{judul}</h3>
              <p>{teks}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

const FITUR = [
  [Calculator, "lime", "HPP per porsi otomatis", "Masukkan takaran dalam g, ml, sdm, sdt, butir, atau pcs. Takar mengonversi dan menghitung susut bahan."],
  [Bike, "oranye", "Harga per channel", "Atur komisi GoFood, GrabFood, ShopeeFood. Lihat margin bersih tiap channel, bukan cuma di kasir."],
  [LineChart, "biru", "Status Aman · Tipis · Rugi", "Tetapkan target untungmu. Menu yang margin-nya di bawah target langsung ditandai."],
  [TrendingUp, "merah", "Update harga pasar sekaligus", "Ubah harga beberapa bahan sekaligus dan lihat resep mana yang terdampak sebelum disimpan."],
  [SlidersHorizontal, "ungu", "Simulasi harga jual", "Geser harga jual dan lihat margin berubah. Takar juga memberi harga saran yang sudah dibulatkan."],
  [Layers, "kuning", "Sub-resep", "Sambal, saus, atau adonan dasar dihitung sekali, lalu dipakai di banyak menu."],
  [FileText, "netral", "Kartu resep PDF", "Cetak atau bagikan kartu resep lengkap dengan takaran dan HPP untuk karyawan."],
  [CloudUpload, "lime", "Data aman di server", "Data tersimpan di akunmu. Ganti HP tinggal masuk lagi, dan bisa unduh cadangan kapan saja."],
];

function Fitur() {
  return (
    <section className="fitur" id="fitur">
      <div className="wadah">
        <p className="kicker muncul">Fitur</p>
        <h2 className="muncul">Semua hitungan dapur, di satu aplikasi.</h2>
        <div className="grid-4">
          {FITUR.map(([Ikon, warna, judul, teks], i) => (
            <div className="kartu kartu-fitur muncul" key={judul} style={{ "--tunda": `${(i % 4) * 70}ms` }}>
              <span className={`tile tile-${warna}`}>
                <Ikon size={22} strokeWidth={2.2} />
              </span>
              <h3>{judul}</h3>
              <p>{teks}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

function HargaPasar() {
  const bahan = [
    ["Cabai rawit", "1 kg", 45000, 60000],
    ["Minyak goreng", "1 L", 32000, 36000],
    ["Ayam potong", "1 kg", 46000, 50000],
  ];
  const resep = [
    ["Ayam Geprek Keju", "aman", "tipis"],
    ["Nasi Telur Geprek", "tipis", "rugi"],
  ];
  return (
    <section className="gelap">
      <div className="wadah gelap-isi">
        <div className="gelap-teks muncul">
          <p className="kicker kicker-lime">Harga pasar</p>
          <h2>Cabai naik lagi? Lihat dampaknya sebelum disimpan.</h2>
          <p>
            Pulang dari pasar, ubah harga yang berubah saja. Takar langsung menunjukkan resep mana yang ikut
            terdampak, dan status mana yang turun dari Aman ke Tipis atau Rugi. Kamu bisa naikkan harga jual
            sebelum terlambat.
          </p>
        </div>
        <div className="panel muncul" aria-label="Contoh update harga pasar">
          {bahan.map(([nama, satuan, lama, baru]) => (
            <div className="panel-baris" key={nama}>
              <div>
                <p className="panel-nama">{nama}</p>
                <p className="panel-satuan">per {satuan}</p>
              </div>
              <div className="panel-harga">
                <s>{rupiah(lama)}</s>
                <span className="harga-baru">{rupiah(baru)}</span>
              </div>
            </div>
          ))}
          <div className="panel-dampak">
            <p className="panel-dampak-judul">2 resep ikut terdampak</p>
            {resep.map(([nama, dari, ke]) => (
              <div className="panel-resep" key={nama}>
                <span>{nama}</span>
                <span className="panel-arah">
                  <Status status={dari} /> <ArrowRight size={14} /> <Status status={ke} />
                </span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

function CaraKerja() {
  const langkah = [
    [ShoppingBasket, "Catat bahan & harga beli", "Misalnya cabai rawit Rp60.000/kg, susut 10%. Cukup sekali, ubah saat harga pasar berubah."],
    [BookOpen, "Susun resep dengan takaran", "Ayam 120 g, sambal 30 g, nasi 150 g. Takar menghitung HPP per porsi beserta kemasan."],
    [LineChart, "Lihat untung & harga saran", "Margin bersih per channel, status Aman/Tipis/Rugi, dan harga jual saran sesuai target untungmu."],
  ];
  return (
    <section className="cara" id="cara-kerja">
      <div className="wadah">
        <p className="kicker muncul">Cara kerja</p>
        <h2 className="muncul">Tiga langkah, lalu Takar yang menghitung.</h2>
        <ol className="grid-3 langkah">
          {langkah.map(([Ikon, judul, teks], i) => (
            <li className="kartu muncul" key={judul} style={{ "--tunda": `${i * 90}ms` }}>
              <div className="langkah-atas">
                <span className="langkah-no">{i + 1}</span>
                <Ikon size={22} />
              </div>
              <h3>{judul}</h3>
              <p>{teks}</p>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}

function Harga() {
  const gratis = [
    `Sampai ${HARGA.batasResepGratis} resep`,
    "Bahan tanpa batas",
    "HPP, margin & harga saran",
    "Komisi channel ojol",
    `Riwayat harga ${HARGA.hariRiwayatGratis} hari`,
  ];
  const pro = [
    "Resep tanpa batas",
    "Semua fitur Gratis",
    "Riwayat harga lengkap",
    "Kartu resep PDF",
    "Dukung pengembangan Takar",
  ];
  return (
    <section className="harga" id="harga">
      <div className="wadah">
        <p className="kicker muncul">Harga</p>
        <h2 className="muncul">Mulai gratis. Upgrade saat menu bertambah.</h2>
        <div className="grid-2 paket">
          <div className="kartu paket-kartu muncul">
            <p className="paket-nama">Gratis</p>
            <p className="paket-harga">Rp0</p>
            <p className="paket-ket">Selamanya, untuk usaha yang baru mulai.</p>
            <ul>
              {gratis.map((t) => (
                <li key={t}>
                  <Check size={18} /> {t}
                </li>
              ))}
            </ul>
            <a className="tombol tombol-garis" href="#daftar">
              Gabung daftar tunggu
            </a>
          </div>
          <div className="kartu paket-kartu paket-pro muncul" style={{ "--tunda": "90ms" }}>
            <p className="paket-nama">
              Pro <span className="paket-label">Paling lengkap</span>
            </p>
            <p className="paket-harga">
              {HARGA.proBulanan}
              <span>/bulan</span>
            </p>
            <p className="paket-ket">atau {HARGA.proTahunan}/tahun. Bayar lewat Google Play, batal kapan saja.</p>
            <ul>
              {pro.map((t) => (
                <li key={t}>
                  <Check size={18} /> {t}
                </li>
              ))}
            </ul>
            <a className="tombol tombol-lime" href="#daftar">
              Kabari saya saat rilis
            </a>
          </div>
        </div>
      </div>
    </section>
  );
}

function Tanya() {
  const isi = [
    ["Takar bisa dipakai di HP apa?", "Saat ini aplikasi Android. Takar butuh internet untuk menyimpan dan menghitung, supaya datamu aman walau HP hilang atau ganti."],
    ["Apakah gratis?", `Ya. Paket Gratis bisa dipakai selamanya untuk ${HARGA.batasResepGratis} resep. Pro hanya perlu kalau menumu lebih banyak atau butuh riwayat harga lengkap dan kartu resep PDF.`],
    ["Bagaimana menghitung komisi GoFood, GrabFood, ShopeeFood?", "Atur persentase komisi tiap channel sekali di menu Lainnya. Takar menampilkan margin bersih per channel dan harga jual saran agar target untungmu tetap tercapai."],
    ["Apakah resep saya aman?", "Data disimpan di akunmu dan hanya bisa dibuka olehmu. Kata sandi tidak disimpan apa adanya (di-hash), dan kamu bisa mengunduh cadangan atau menghapus akun beserta semua data kapan saja."],
    ["Kapan Takar rilis di Google Play?", "Segera. Gabung daftar tunggu di bawah, kami kirim email saat Takar bisa diunduh."],
  ];
  return (
    <section className="tanya" id="tanya">
      <div className="wadah wadah-sempit">
        <p className="kicker muncul">Tanya jawab</p>
        <h2 className="muncul">Yang sering ditanyakan</h2>
        <div className="tanya-daftar">
          {isi.map(([t, j]) => (
            <details key={t} className="muncul">
              <summary>
                {t}
                <ChevronDown size={20} />
              </summary>
              <p>{j}</p>
            </details>
          ))}
        </div>
      </div>
    </section>
  );
}

function ambilCookie(nama) {
  return document.cookie
    .split("; ")
    .find((c) => c.startsWith(nama + "="))
    ?.split("=")[1];
}

function DaftarTunggu() {
  const [kirim, setKirim] = useState("diam"); // diam | kirim | berhasil | gagal
  const [pesan, setPesan] = useState("");

  async function onSubmit(e) {
    e.preventDefault();
    const data = Object.fromEntries(new FormData(e.currentTarget));
    setKirim("kirim");
    try {
      const r = await fetch("/api/daftar-tunggu", {
        method: "POST",
        headers: { "Content-Type": "application/json", "X-CSRFToken": ambilCookie("csrftoken") ?? "" },
        body: JSON.stringify(data),
      });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.pesan || "Gagal mengirim. Coba lagi sebentar lagi.");
      setPesan(j.pesan);
      setKirim("berhasil");
    } catch (err) {
      setPesan(err.message === "Failed to fetch" ? "Tidak tersambung ke internet." : err.message);
      setKirim("gagal");
    }
  }

  return (
    <section className="daftar" id="daftar">
      <div className="wadah">
        <div className="daftar-kotak muncul">
          <div className="daftar-teks">
            <h2>Jadi yang pertama memakai Takar.</h2>
            <p>Tinggalkan email, kami kabari saat Takar rilis di Google Play. Tanpa spam, satu email saja.</p>
          </div>
          {kirim === "berhasil" ? (
            <div className="daftar-berhasil" role="status">
              <span className="tile tile-lime">
                <Check size={22} />
              </span>
              <p>{pesan}</p>
            </div>
          ) : (
            <form className="daftar-form" onSubmit={onSubmit}>
              <label>
                Email
                <input name="email" type="email" required maxLength={254} placeholder="nama@email.com" autoComplete="email" />
              </label>
              <div className="daftar-dua">
                <label>
                  <span>
                    Nama usaha <span className="opsional">(opsional)</span>
                  </span>
                  <input name="nama_usaha" maxLength={80} placeholder="Geprek Bu Ayu" autoComplete="organization" />
                </label>
                <label>
                  <span>
                    Jenis usaha <span className="opsional">(opsional)</span>
                  </span>
                  <select name="jenis_usaha" defaultValue="">
                    <option value="">Pilih…</option>
                    <option value="makanan">Makanan</option>
                    <option value="minuman">Minuman / kopi</option>
                    <option value="kue">Kue & roti</option>
                    <option value="katering">Katering</option>
                    <option value="lainnya">Lainnya</option>
                  </select>
                </label>
              </div>
              {/* Kolom jebakan bot: disembunyikan dari manusia. */}
              <input className="jebakan" name="situs" tabIndex={-1} autoComplete="off" aria-hidden="true" />
              <button className="tombol tombol-lime" type="submit" disabled={kirim === "kirim"}>
                {kirim === "kirim" ? "Mengirim…" : "Gabung daftar tunggu"}
              </button>
              {kirim === "gagal" && (
                <p className="daftar-galat" role="alert">
                  {pesan}
                </p>
              )}
            </form>
          )}
        </div>
      </div>
    </section>
  );
}

function Kaki() {
  const app = alamatApp();
  return (
    <footer className="kaki">
      <div className="wadah kaki-isi">
        <div>
          <Logo ukuran={30} />
          <p className="kaki-ket">Kalkulator HPP & harga jual untuk UMKM makanan dan minuman. Dibuat di Indonesia.</p>
        </div>
        <nav className="kaki-tautan" aria-label="Tautan kaki">
          <a href={`${app}/privasi`}>Kebijakan privasi</a>
          <a href={`${app}/syarat`}>Syarat layanan</a>
          <a href={`${app}/hapus-akun`}>Hapus akun</a>
        </nav>
      </div>
      <div className="wadah kaki-bawah">© {new Date().getFullYear()} Takar</div>
    </footer>
  );
}

export default function App() {
  useMunculSaatTerlihat();
  return (
    <>
      <a className="lewati" href="#utama">
        Lewati ke isi
      </a>
      <Kepala />
      <main id="utama">
        <Hero />
        <Masalah />
        <Fitur />
        <HargaPasar />
        <CaraKerja />
        <Harga />
        <Tanya />
        <DaftarTunggu />
      </main>
      <Kaki />
    </>
  );
}
