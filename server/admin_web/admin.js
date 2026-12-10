// Takar Admin (web). Memakai API yang sama dengan aplikasi: /api/akun/masuk lalu /api/admin/*.
// Keamanan: semua data ditampilkan sebagai teks (textContent / text node, tidak pernah dirakit jadi HTML),
// ikon dibuat dengan createElementNS dari daftar tetap di bawah, dan halaman dilindungi
// Content-Security-Policy dari server (hanya skrip & gaya dari server ini).
'use strict';

const KUNCI_TOKEN = 'takar_admin_token';
let token = sessionStorage.getItem(KUNCI_TOKEN);
let pengguna = [];
let halaman = 0;
let nomorMuat = 0;
let dipilih = null;
let sumberGalat = '';

const $ = (id) => document.getElementById(id);

/** Buat elemen; anak berupa teks selalu jadi text node (aman dari XSS). */
function el(tag, kelas, ...anak) {
  const e = document.createElement(tag);
  if (kelas) e.className = kelas;
  for (const a of anak) {
    if (a === null || a === undefined || a === false) continue;
    e.append(a instanceof Node ? a : document.createTextNode(String(a)));
  }
  return e;
}

// ---------- Ikon (garis gaya Lucide, sama dengan aplikasi) ----------
const IKON = {
  users: [['path', 'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'], ['circle', 9, 7, 4], ['path', 'M22 21v-2a4 4 0 0 0-3-3.87'], ['path', 'M16 3.13a4 4 0 0 1 0 7.75']],
  'user-plus': [['path', 'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'], ['circle', 9, 7, 4], ['path', 'M19 8v6'], ['path', 'M22 11h-6']],
  bug: [['path', 'm8 2 1.88 1.88'], ['path', 'M14.12 3.88 16 2'], ['path', 'M9 7.13v-1a3 3 0 1 1 6 0v1'], ['path', 'M12 20c-3.3 0-6-2.7-6-6v-3a4 4 0 0 1 4-4h4a4 4 0 0 1 4 4v3c0 3.3-2.7 6-6 6'], ['path', 'M12 20v-9'], ['path', 'M6.53 9C4.6 8.8 3 7.1 3 5'], ['path', 'M6 13H2'], ['path', 'M3 21c0-2.1 1.7-3.9 3.8-4'], ['path', 'M20.97 5c0 2.1-1.6 3.8-3.5 4'], ['path', 'M22 13h-4'], ['path', 'M17.2 17c2.1.1 3.8 1.9 3.8 4']],
  history: [['path', 'M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'], ['path', 'M3 3v5h5'], ['path', 'M12 7v5l4 2']],
  logout: [['path', 'M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4'], ['path', 'm16 17 5-5-5-5'], ['path', 'M21 12H9']],
  search: [['circle', 11, 11, 8], ['path', 'm21 21-4.3-4.3']],
  refresh: [['path', 'M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8'], ['path', 'M21 3v5h-5'], ['path', 'M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16'], ['path', 'M8 16H3v5']],
  trash: [['path', 'M3 6h18'], ['path', 'M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6'], ['path', 'M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2']],
  check: [['path', 'M20 6 9 17l-5-5']],
  x: [['path', 'M18 6 6 18'], ['path', 'm6 6 12 12']],
  crown: [['path', 'M11.56 3.27a.5.5 0 0 1 .88 0l2.95 5.6a1 1 0 0 0 1.52.3l4.27-3.67a.5.5 0 0 1 .8.52l-2.83 10.25a1 1 0 0 1-.96.73H5.81a1 1 0 0 1-.96-.73L2.02 6.02a.5.5 0 0 1 .8-.52l4.27 3.67a1 1 0 0 0 1.52-.3z'], ['path', 'M5 21h14']],
  key: [['path', 'M2.59 17.41A2 2 0 0 0 2 18.83V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.17a2 2 0 0 0 1.42-.59l.81-.81a6.5 6.5 0 1 0-4-4z'], ['circle', 16.5, 7.5, 0.5]],
  shield: [['path', 'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z'], ['path', 'm9 12 2 2 4-4']],
  alert: [['path', 'm21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3'], ['path', 'M12 9v4'], ['path', 'M12 17h.01']],
  cookie: [['path', 'M12 2a10 10 0 1 0 10 10 4 4 0 0 1-5-5 4 4 0 0 1-5-5'], ['path', 'M8.5 8.5v.01'], ['path', 'M16 15.5v.01'], ['path', 'M12 12v.01'], ['path', 'M11 17v.01'], ['path', 'M7 14v.01']],
  coffee: [['path', 'M10 2v2'], ['path', 'M14 2v2'], ['path', 'M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1'], ['path', 'M6 2v2']],
  chart: [['path', 'M3 3v16a2 2 0 0 0 2 2h16'], ['path', 'M18 17V9'], ['path', 'M13 17V5'], ['path', 'M8 17v-3']],
  sparkles: [['path', 'M9.94 15.5A2 2 0 0 0 8.5 14.06l-6.13-1.58a.5.5 0 0 1 0-.96L8.5 9.94A2 2 0 0 0 9.94 8.5l1.58-6.13a.5.5 0 0 1 .96 0l1.58 6.13a2 2 0 0 0 1.44 1.44l6.13 1.58a.5.5 0 0 1 0 .96l-6.13 1.58a2 2 0 0 0-1.44 1.44l-1.58 6.13a.5.5 0 0 1-.96 0z']],
  'mail-check': [['path', 'M22 13V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v12c0 1.1.9 2 2 2h8'], ['path', 'm22 7-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 7'], ['path', 'm16 19 2 2 4-4']],
  server: [['rect', 2, 2, 20, 8, 2], ['rect', 2, 14, 20, 8, 2], ['path', 'M6 6h.01'], ['path', 'M6 18h.01']],
  smartphone: [['rect', 5, 2, 14, 20, 2], ['path', 'M12 18h.01']],
  chevron: [['path', 'm6 9 6 6 6-6']],
};

const SVG = 'http://www.w3.org/2000/svg';
function ikon(nama) {
  const svg = document.createElementNS(SVG, 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('aria-hidden', 'true');
  for (const [jenis, ...a] of IKON[nama] || []) {
    const b = document.createElementNS(SVG, jenis);
    if (jenis === 'path') b.setAttribute('d', a[0]);
    if (jenis === 'circle') { b.setAttribute('cx', a[0]); b.setAttribute('cy', a[1]); b.setAttribute('r', a[2]); }
    if (jenis === 'rect') {
      b.setAttribute('x', a[0]); b.setAttribute('y', a[1]); b.setAttribute('width', a[2]);
      b.setAttribute('height', a[3]); b.setAttribute('rx', a[4]);
    }
    svg.append(b);
  }
  return svg;
}

/** Elemen ikon siap pakai: `<span data-ikon="x"><svg/></span>`. */
function spanIkon(nama, kelas) {
  const s = el('span', kelas);
  s.dataset.ikon = nama;
  s.append(ikon(nama));
  return s;
}

function pasangIkon(akar = document) {
  akar.querySelectorAll('[data-ikon]').forEach((e) => {
    if (!e.firstElementChild) e.prepend(ikon(e.dataset.ikon));
  });
}

// ---------- Pesan & konfirmasi ----------
function tampilkanPesan(teks, galat = false) {
  const p = $('pesan');
  p.textContent = teks;
  p.classList.toggle('galat-pesan', galat);
  p.hidden = true;
  void p.offsetWidth; // ulangi animasi masuk
  p.hidden = false;
  clearTimeout(tampilkanPesan.jeda);
  tampilkanPesan.jeda = setTimeout(() => { p.hidden = true; }, 3500);
}

/** Pengganti `confirm()`: dialog bergaya aplikasi. Hasil: true jika "Ya". */
function konfirmasi(judul, isi, labelYa = 'Ya, lanjutkan') {
  const d = $('dialog-konfirmasi');
  $('dk-judul').textContent = judul;
  $('dk-isi').textContent = isi;
  $('dk-ya').textContent = labelYa;
  return new Promise((selesai) => {
    const tutup = (hasil) => {
      $('dk-ya').onclick = null;
      $('dk-batal').onclick = null;
      d.onclose = null;
      if (d.open) d.close();
      selesai(hasil);
    };
    $('dk-ya').onclick = () => tutup(true);
    $('dk-batal').onclick = () => tutup(false);
    d.onclose = () => tutup(false);
    d.showModal();
    $('dk-batal').focus();
  });
}

class GalatApi extends Error {
  constructor(status, pesan) { super(pesan); this.status = status; }
}

async function api(metode, path, body) {
  const headers = {};
  if (body !== undefined) headers['content-type'] = 'application/json';
  if (token) headers.authorization = 'Bearer ' + token;
  let res;
  try {
    res = await fetch('/api' + path, {
      method: metode, headers, cache: 'no-store',
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  } catch {
    throw new GalatApi(0, 'Server tidak bisa dihubungi.');
  }
  const teks = await res.text();
  let data = null;
  try { data = teks ? JSON.parse(teks) : null; } catch { data = null; }
  if (res.status === 401 && path !== '/akun/masuk') {
    lupakanSesi();
    tampilkanMasuk('Sesi berakhir. Silakan masuk lagi.');
    throw new GalatApi(401, 'Sesi berakhir.');
  }
  if (res.status === 403 && data && data.kode === 'PERLU_KODE_ADMIN' && path !== '/admin/2fa') {
    tampilkanKode(data.pesan);
    throw new GalatApi(403, data.pesan);
  }
  if (!res.ok) throw new GalatApi(res.status, (data && data.pesan) || 'Gagal (HTTP ' + res.status + ')');
  return data;
}

// ---------- Format ----------
const fmtTanggal = new Intl.DateTimeFormat('id-ID', { dateStyle: 'medium', timeStyle: 'short' });
const fmtHari = new Intl.DateTimeFormat('id-ID', { dateStyle: 'medium' });
const fmtAngka = new Intl.NumberFormat('id-ID');
const tanggal = (iso) => (iso ? fmtTanggal.format(new Date(iso)) : '-');

function waktuLalu(iso) {
  if (!iso) return '-';
  const detik = (Date.now() - new Date(iso).getTime()) / 1000;
  if (detik < 60) return 'baru saja';
  if (detik < 3600) return Math.floor(detik / 60) + ' menit lalu';
  if (detik < 86400) return Math.floor(detik / 3600) + ' jam lalu';
  if (detik < 30 * 86400) return Math.floor(detik / 86400) + ' hari lalu';
  return fmtHari.format(new Date(iso));
}

function sapaan() {
  const jam = new Date().getHours();
  if (jam < 11) return 'Selamat pagi';
  if (jam < 15) return 'Selamat siang';
  if (jam < 18) return 'Selamat sore';
  return 'Selamat malam';
}

const inisial = (email) => (email || '?').trim().charAt(0).toUpperCase() || '?';

const LABEL_AKSI = {
  BERI_PRO: 'Beri Pro', CABUT_PRO: 'Cabut Pro', KELUARKAN: 'Keluarkan dari semua HP',
  KIRIM_RESET: 'Kirim kode reset sandi', HAPUS_GALAT: 'Kosongkan laporan galat',
  MASUK_2FA: 'Masuk admin (2FA)',
};
const IKON_AKSI = {
  BERI_PRO: ['crown', 'tile-lime'], CABUT_PRO: ['x', 'tile-merah'], KELUARKAN: ['logout', 'tile-oranye'],
  KIRIM_RESET: ['key', 'tile-biru'], HAPUS_GALAT: ['trash', 'tile-ungu'], MASUK_2FA: ['shield', 'tile-netral'],
};

function lencana(p) {
  const f = document.createDocumentFragment();
  f.append(p.pro ? el('span', 'lencana pro', 'PRO') : el('span', 'lencana gratis', 'GRATIS'));
  if (p.admin) f.append(el('span', 'lencana admin', 'ADMIN'));
  if (!p.email_terverifikasi) f.append(el('span', 'lencana belum', 'Belum verifikasi'));
  return f;
}

// ---------- Layar ----------
function tampilkanGerbang(bagian) {
  $('layar-utama').hidden = true;
  $('layar-gerbang').hidden = false;
  $('layar-masuk').hidden = bagian !== 'masuk';
  $('layar-kode').hidden = bagian !== 'kode';
  if ($('dialog-pengguna').open) $('dialog-pengguna').close();
}

function lupakanSesi() {
  token = null;
  sessionStorage.removeItem(KUNCI_TOKEN);
}

function tampilkanMasuk(pesan = '') {
  tampilkanGerbang('masuk');
  $('masuk-galat').textContent = pesan;
  $('masuk-sandi').value = '';
  $('masuk-email').focus();
}

async function masuk(ev) {
  ev.preventDefault();
  const tombol = $('tombol-masuk');
  tombol.disabled = true;
  tombol.textContent = 'Memeriksa…';
  $('masuk-galat').textContent = '';
  try {
    const hasil = await api('POST', '/akun/masuk', {
      email: $('masuk-email').value.trim(),
      sandi: $('masuk-sandi').value,
    });
    $('masuk-sandi').value = '';
    if (!hasil.akun.admin) {
      // Bukan admin: jangan simpan sesi, langsung akhiri di server.
      token = hasil.token;
      await api('POST', '/akun/keluar', {}).catch(() => {});
      lupakanSesi();
      $('masuk-galat').textContent = 'Akun ini bukan admin.';
      return;
    }
    token = hasil.token;
    sessionStorage.setItem(KUNCI_TOKEN, token);
    await mulai();
  } catch (e) {
    $('masuk-galat').textContent = e.message;
  } finally {
    tombol.disabled = false;
    tombol.textContent = 'Masuk';
  }
}

// ---------- 2FA ----------
function tampilkanKode(pesan = '') {
  tampilkanGerbang('kode');
  $('kode-keterangan').textContent = pesan || 'Masukkan kode 6 angka dari aplikasi authenticator.';
  $('kode-galat').textContent = '';
  $('kode-2fa').value = '';
  $('kode-2fa').focus();
}

async function kirimKode(ev) {
  ev.preventDefault();
  const tombol = $('tombol-kode');
  tombol.disabled = true;
  $('kode-galat').textContent = '';
  try {
    await api('POST', '/admin/2fa', { kode: $('kode-2fa').value.trim() });
    $('kode-2fa').value = '';
    await mulai();
  } catch (e) {
    $('kode-galat').textContent = e.message;
    $('kode-2fa').select();
  } finally {
    tombol.disabled = false;
  }
}

async function keluar() {
  await api('POST', '/akun/keluar', {}).catch(() => {});
  lupakanSesi();
  tampilkanMasuk();
}

async function mulai() {
  if (!token) return tampilkanMasuk();
  let akun;
  try {
    akun = await api('GET', '/akun');
  } catch (e) {
    if (e.status !== 401) tampilkanMasuk(e.message);
    return;
  }
  if (!akun.admin) {
    lupakanSesi();
    return tampilkanMasuk('Akun ini bukan admin.');
  }
  let dua;
  try {
    dua = await api('GET', '/admin/2fa');
  } catch (e) {
    if (e.status !== 401) tampilkanMasuk(e.message);
    return;
  }
  if (!dua.aktif) {
    await api('POST', '/akun/keluar', {}).catch(() => {});
    lupakanSesi();
    return tampilkanMasuk('2FA admin belum aktif. Jalankan di server: takar_server admin-2fa ' + akun.email);
  }
  if (!dua.terverifikasi) return tampilkanKode();
  $('email-admin').textContent = akun.email;
  $('avatar-admin').textContent = inisial(akun.email);
  $('sapaan').textContent = sapaan() + ', admin';
  $('layar-gerbang').hidden = true;
  $('layar-utama').hidden = false;
  pilihTab('pengguna');
}

// ---------- Ringkasan ----------
function kerangkaRingkasan() {
  const kotak = $('ringkasan');
  if (kotak.childElementCount) return;
  const kosong = (kelas) => el('div', 'stat ' + kelas,
    el('div', 'kerangka', ''), el('div', 'kerangka stat-bawah', ''));
  kotak.replaceChildren(kosong('hero'), kosong(''), kosong(''), kosong(''), kosong(''));
  kotak.querySelectorAll('.kerangka').forEach((k, i) => {
    k.style.height = i % 2 ? '34px' : '40px';
    k.style.width = i % 2 ? '60%' : '40px';
  });
}

async function muatRingkasan() {
  const kotak = $('ringkasan');
  kerangkaRingkasan();
  kotak.setAttribute('aria-busy', 'true');
  try {
    const r = await api('GET', '/admin/ringkasan');
    const persenPro = r.jumlah_pengguna ? Math.round((r.pro_aktif / r.jumlah_pengguna) * 100) : 0;
    const batang = el('div', 'batang', el('span', null));
    batang.firstChild.style.width = '0%';

    const hero = el('div', 'stat hero',
      el('div', 'judul-kecil', spanIkon('users'), 'Total pengguna'),
      el('div', null, el('div', 'angka', fmtAngka.format(r.jumlah_pengguna)),
        el('div', 'label', `${persenPro}% sudah berlangganan Pro`)),
      batang,
      el('div', 'chip-baris',
        el('span', 'chip', el('b', null, '+' + fmtAngka.format(r.baru_7_hari)), 'minggu ini'),
        el('span', 'chip', el('b', null, fmtAngka.format(r.pro_aktif)), 'Pro aktif')),
    );
    const stat = (ikonNama, tile, angka, label, bahaya = false) =>
      el('div', 'stat' + (bahaya ? ' bahaya' : ''),
        spanIkon(ikonNama, 'tile ' + tile),
        el('div', 'stat-bawah', el('div', 'angka', fmtAngka.format(angka)), el('div', 'label', label)));

    kotak.replaceChildren(
      hero,
      stat('user-plus', 'tile-biru', r.baru_7_hari, 'Daftar 7 hari terakhir'),
      stat('mail-check', 'tile-ungu', r.terverifikasi, 'Email terverifikasi'),
      stat('smartphone', 'tile-oranye', r.galat_app_24_jam, 'Crash HP 24 jam', r.galat_app_24_jam > 0),
      stat('server', 'tile-merah', r.galat_server_24_jam, 'Galat server 24 jam', r.galat_server_24_jam > 0),
    );
    requestAnimationFrame(() => { batang.firstChild.style.width = persenPro + '%'; });

    const totalGalat = r.galat_app_24_jam + r.galat_server_24_jam;
    $('jumlah-galat').textContent = totalGalat > 99 ? '99+' : String(totalGalat);
    $('jumlah-galat').hidden = totalGalat === 0;
  } catch (e) {
    kotak.replaceChildren(el('p', 'galat', e.message));
  } finally {
    kotak.setAttribute('aria-busy', 'false');
  }
}

// ---------- Pengguna ----------
async function muatPengguna(ulang) {
  const nomor = ++nomorMuat;
  if (ulang) { pengguna = []; halaman = 0; }
  const cari = encodeURIComponent($('cari').value.trim());
  try {
    const baru = await api('GET', `/admin/pengguna?cari=${cari}&halaman=${halaman}`);
    if (nomor !== nomorMuat) return; // hasil pencarian lama
    pengguna = pengguna.concat(baru);
    halaman += 1;
    $('muat-lagi').hidden = baru.length < 50;
    gambarPengguna();
  } catch (e) {
    if (nomor === nomorMuat) tampilkanPesan(e.message, true);
  }
}

function gambarPengguna() {
  const sel = (label, utama, sub) =>
    el('div', 'sel', el('span', 'sel-label', label), el('span', null, utama), sub ? el('span', 'sel-sub', sub) : null);
  const isi = pengguna.map((p) => {
    const avatar = el('span', 'avatar ' + (p.pro ? 'pro' : 'lembut'), inisial(p.email));
    const baris = el('div', 'baris-pengguna',
      el('div', 'sel-utama', avatar,
        el('div', 'sel-teks',
          el('span', 'sel-email', p.email),
          el('span', 'sel-sub', p.nama_usaha || 'Tanpa nama usaha'),
          el('div', 'lencana-baris', lencana(p)))),
      sel('Paket', p.pro ? 'Pro' : 'Gratis', p.pro ? 's.d. ' + fmtHari.format(new Date(p.pro_sampai)) : null),
      sel('Isi', `${p.jumlah_resep} resep`, `${p.jumlah_bahan} bahan`),
      sel('Daftar', fmtHari.format(new Date(p.dibuat_pada))),
      sel('Terakhir masuk', p.terakhir_masuk ? waktuLalu(p.terakhir_masuk) : 'Belum pernah'),
    );
    baris.tabIndex = 0;
    baris.setAttribute('role', 'button');
    baris.setAttribute('aria-label', 'Rincian ' + p.email);
    baris.addEventListener('click', () => bukaPengguna(p));
    baris.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); bukaPengguna(p); }
    });
    return el('li', null, baris);
  });
  $('daftar-pengguna').replaceChildren(...isi);
  $('pengguna-kosong').hidden = pengguna.length > 0;
}

function bukaPengguna(p) {
  dipilih = p;
  gambarRincian();
  $('dialog-pengguna').showModal();
}

function gambarRincian() {
  const p = dipilih;
  $('dp-email').textContent = p.email;
  $('dp-avatar').textContent = inisial(p.email);
  $('dp-avatar').className = 'avatar besar ' + (p.pro ? 'pro' : '');
  $('dp-lencana').replaceChildren(lencana(p));
  const baris = [
    ['Usaha', p.nama_usaha || '-'],
    ['Paket', p.pro ? 'Pro s.d. ' + tanggal(p.pro_sampai) : 'Gratis'],
    ['Isi', `${p.jumlah_resep} resep, ${p.jumlah_bahan} bahan`],
    ['Email', p.email_terverifikasi ? 'Terverifikasi' : 'Belum diverifikasi'],
    ['Daftar', tanggal(p.dibuat_pada)],
    ['Terakhir masuk', p.terakhir_masuk ? tanggal(p.terakhir_masuk) : 'Belum pernah'],
  ];
  $('dp-rincian').replaceChildren(...baris.map(([k, v]) => el('div', null, el('dt', null, k), el('dd', null, v))));
  document.querySelector('[data-aksi="cabut"]').hidden = !p.pro;
}

function perbaruiPengguna(baru) {
  dipilih = baru;
  pengguna = pengguna.map((p) => (p.id === baru.id ? baru : p));
  gambarRincian();
  gambarPengguna();
  muatRingkasan();
}

async function aksiPengguna(aksi) {
  const p = dipilih;
  const tombol = document.querySelectorAll('#dialog-pengguna .aksi button');
  const jalankan = async (fn) => {
    tombol.forEach((b) => { b.disabled = true; });
    try { tampilkanPesan(await fn()); } catch (e) { tampilkanPesan(e.message, true); }
    finally { tombol.forEach((b) => { b.disabled = false; }); }
  };
  const pro = (hari) => jalankan(async () => {
    perbaruiPengguna(await api('POST', `/admin/pengguna/${p.id}/pro`, { hari }));
    return hari === 0 ? `Pro ${p.email} dicabut` : `Pro ${p.email} diperpanjang ${hari} hari`;
  });
  switch (aksi) {
    case 'pro30': return pro(30);
    case 'pro365': return pro(365);
    case 'cabut':
      if (!await konfirmasi('Cabut Pro?', `Pro dari admin untuk ${p.email} dicabut.\nLangganan Google Play-nya (jika ada) tidak ikut dibatalkan.`, 'Ya, cabut')) return;
      return pro(0);
    case 'reset':
      if (!await konfirmasi('Kirim kode reset sandi?', `Kode dikirim ke ${p.email}.\nKamu tidak akan melihat kodenya.`, 'Ya, kirim')) return;
      return jalankan(async () => {
        await api('POST', `/admin/pengguna/${p.id}/kirim-reset`, {});
        return `Kode reset dikirim ke ${p.email}`;
      });
    case 'keluarkan':
      if (!await konfirmasi('Keluarkan dari semua HP?', `${p.email} harus masuk lagi di setiap HP.\nDatanya tidak hilang.`, 'Ya, keluarkan')) return;
      return jalankan(async () => {
        const r = await api('POST', `/admin/pengguna/${p.id}/keluarkan`, {});
        return `${r.jumlah} sesi ${p.email} diakhiri`;
      });
  }
}

// ---------- Galat ----------
async function muatGalat() {
  try {
    const isi = await api('GET', '/admin/galat' + (sumberGalat ? '?sumber=' + sumberGalat : ''));
    $('daftar-galat').replaceChildren(...isi.map((g) => {
      const server = g.sumber === 'SERVER';
      const meta = [g.lokasi, g.versi_app && 'v' + g.versi_app, g.platform, g.email, waktuLalu(g.dibuat_pada)]
        .filter(Boolean).join(' · ');
      return el('details', 'galat-item',
        el('summary', null,
          spanIkon(server ? 'server' : 'smartphone', 'tile ' + (server ? 'tile-ungu' : 'tile-oranye')),
          el('div', 'isi-ringkas',
            el('span', 'lencana ' + (server ? 'server' : 'app'), server ? 'SERVER' : 'APLIKASI'),
            el('div', 'judul', g.pesan),
            el('div', 'meta', meta)),
          spanIkon('chevron', 'panah')),
        el('pre', null, [g.pesan, 'Waktu: ' + tanggal(g.dibuat_pada), g.rincian || '(tanpa rincian)'].join('\n\n')));
    }));
    $('galat-kosong').hidden = isi.length > 0;
    $('kosongkan-galat').disabled = isi.length === 0;
  } catch (e) {
    tampilkanPesan(e.message, true);
  }
}

function pilihSumberGalat(sumber) {
  sumberGalat = sumber;
  document.querySelectorAll('#saring-galat button').forEach((b) => {
    const aktif = b.dataset.sumber === sumber;
    b.classList.toggle('aktif', aktif);
    b.setAttribute('aria-checked', String(aktif));
  });
  muatGalat();
}

async function kosongkanGalat() {
  if (!await konfirmasi('Kosongkan semua laporan galat?', 'Pakai setelah masalahnya dibereskan.\nLaporan yang dihapus tidak bisa dikembalikan.', 'Ya, kosongkan')) return;
  try {
    const r = await api('DELETE', '/admin/galat');
    tampilkanPesan(`${r.jumlah} laporan dihapus`);
    muatGalat();
    muatRingkasan();
  } catch (e) {
    tampilkanPesan(e.message, true);
  }
}

// ---------- Jejak ----------
async function muatJejak() {
  try {
    const isi = await api('GET', '/admin/log');
    $('daftar-jejak').replaceChildren(...isi.map((l) => {
      const [nama, tile] = IKON_AKSI[l.aksi] || ['history', 'tile-netral'];
      const sasaran = l.target_email && l.target_email !== '-' ? l.target_email : null;
      const waktu = el('time', null, waktuLalu(l.dibuat_pada));
      waktu.dateTime = l.dibuat_pada;
      waktu.title = tanggal(l.dibuat_pada);
      return el('li', null,
        spanIkon(nama, 'tile ' + tile),
        el('div', 'teks',
          el('span', 'aksi-judul', LABEL_AKSI[l.aksi] || l.aksi,
            l.rincian ? el('span', 'rincian-aksi', ' · ' + l.rincian) : null),
          el('span', 'meta', [sasaran && 'Untuk ' + sasaran, 'oleh ' + (l.admin || 'admin terhapus')].filter(Boolean).join(' · '))),
        waktu);
    }));
    $('daftar-jejak').hidden = isi.length === 0;
    $('jejak-kosong').hidden = isi.length > 0;
  } catch (e) {
    tampilkanPesan(e.message, true);
  }
}

// ---------- Menu ----------
const JUDUL = { pengguna: 'Pengguna', galat: 'Laporan galat', jejak: 'Jejak admin' };

function pilihTab(nama) {
  document.querySelectorAll('[data-tab]').forEach((b) => {
    const aktif = b.dataset.tab === nama;
    b.classList.toggle('aktif', aktif);
    if (aktif) b.setAttribute('aria-current', 'page'); else b.removeAttribute('aria-current');
  });
  for (const t of Object.keys(JUDUL)) $('panel-' + t).hidden = t !== nama;
  $('judul-halaman').textContent = JUDUL[nama];
  window.scrollTo({ top: 0 });
  if (nama === 'pengguna') { muatRingkasan(); muatPengguna(true); }
  if (nama === 'galat') muatGalat();
  if (nama === 'jejak') muatJejak();
}

document.addEventListener('DOMContentLoaded', () => {
  pasangIkon();
  $('form-masuk').addEventListener('submit', masuk);
  $('form-kode').addEventListener('submit', kirimKode);
  $('kode-keluar').addEventListener('click', keluar);
  $('tombol-keluar').addEventListener('click', keluar);
  $('tombol-keluar-hp').addEventListener('click', keluar);
  document.querySelectorAll('[data-tab]').forEach((b) => b.addEventListener('click', () => pilihTab(b.dataset.tab)));
  let jeda;
  $('cari').addEventListener('input', () => { clearTimeout(jeda); jeda = setTimeout(() => muatPengguna(true), 350); });
  $('segarkan-pengguna').addEventListener('click', () => { muatRingkasan(); muatPengguna(true); });
  $('muat-lagi').addEventListener('click', () => muatPengguna(false));
  document.querySelectorAll('#saring-galat button').forEach((b) =>
    b.addEventListener('click', () => pilihSumberGalat(b.dataset.sumber)));
  $('segarkan-galat').addEventListener('click', muatGalat);
  $('kosongkan-galat').addEventListener('click', kosongkanGalat);
  $('segarkan-jejak').addEventListener('click', muatJejak);
  $('dp-tutup').addEventListener('click', () => $('dialog-pengguna').close());
  // Klik di luar kotak dialog = tutup.
  for (const d of document.querySelectorAll('dialog')) {
    d.addEventListener('click', (e) => {
      if (e.target !== d) return;
      const k = d.getBoundingClientRect();
      const diLuar = e.clientX < k.left || e.clientX > k.right || e.clientY < k.top || e.clientY > k.bottom;
      if (diLuar) d.close();
    });
  }
  document.querySelectorAll('#dialog-pengguna [data-aksi]').forEach((b) =>
    b.addEventListener('click', () => aksiPengguna(b.dataset.aksi)));
  mulai();
});
