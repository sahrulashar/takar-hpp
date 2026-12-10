// Takar Admin (web). Memakai API yang sama dengan aplikasi: /api/akun/masuk lalu /api/admin/*.
// Keamanan: semua data ditampilkan sebagai teks (textContent / text node, tidak pernah dirakit jadi HTML), dan halaman
// dilindungi Content-Security-Policy dari server (hanya skrip & gaya dari server ini).
'use strict';

const KUNCI_TOKEN = 'takar_admin_token';
let token = sessionStorage.getItem(KUNCI_TOKEN);
let pengguna = [];
let halaman = 0;
let nomorMuat = 0;
let dipilih = null;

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

function tampilkanPesan(teks, galat = false) {
  const p = $('pesan');
  p.textContent = teks;
  p.classList.toggle('galat-pesan', galat);
  p.hidden = false;
  clearTimeout(tampilkanPesan.jeda);
  tampilkanPesan.jeda = setTimeout(() => { p.hidden = true; }, 3500);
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

const LABEL_AKSI = {
  BERI_PRO: 'Beri Pro', CABUT_PRO: 'Cabut Pro', KELUARKAN: 'Keluarkan dari semua HP',
  KIRIM_RESET: 'Kirim kode reset sandi', HAPUS_GALAT: 'Kosongkan laporan galat',
  MASUK_2FA: 'Masuk admin (2FA)',
};

function lencana(p) {
  const f = document.createDocumentFragment();
  if (p.pro) f.append(el('span', 'lencana pro', 'PRO'));
  if (p.admin) f.append(el('span', 'lencana admin', 'ADMIN'));
  if (!p.email_terverifikasi) f.append(el('span', 'lencana belum', 'Belum verifikasi'));
  return f;
}

// ---------- Masuk / keluar ----------
function lupakanSesi() {
  token = null;
  sessionStorage.removeItem(KUNCI_TOKEN);
}

function tampilkanMasuk(pesan = '') {
  $('layar-utama').hidden = true;
  $('layar-kode').hidden = true;
  $('layar-masuk').hidden = false;
  $('masuk-galat').textContent = pesan;
  $('masuk-sandi').value = '';
  $('masuk-email').focus();
}

async function masuk(ev) {
  ev.preventDefault();
  const tombol = $('tombol-masuk');
  tombol.disabled = true;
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
  }
}

// ---------- 2FA ----------
function tampilkanKode(pesan = '') {
  $('layar-utama').hidden = true;
  $('layar-masuk').hidden = true;
  $('layar-kode').hidden = false;
  if (pesan) $('kode-keterangan').textContent = pesan;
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
    return tampilkanMasuk('2FA admin belum aktif. Jalankan di server: takar_server admin-2fa ' + akun.email);
  }
  if (!dua.terverifikasi) return tampilkanKode();
  $('email-admin').textContent = akun.email;
  $('layar-kode').hidden = true;
  $('layar-masuk').hidden = true;
  $('layar-utama').hidden = false;
  muatRingkasan();
  muatPengguna(true);
}

// ---------- Ringkasan ----------
async function muatRingkasan() {
  const kotak = $('ringkasan');
  try {
    const r = await api('GET', '/admin/ringkasan');
    const stat = (angka, label, kelas = '') =>
      el('div', 'stat ' + kelas, el('div', 'angka', angka), el('div', 'label', label));
    kotak.replaceChildren(
      stat(r.jumlah_pengguna, 'Pengguna', 'gelap'),
      stat(r.baru_7_hari, 'Baru 7 hari'),
      stat(r.pro_aktif, 'Pro aktif'),
      stat(r.terverifikasi, 'Email terverifikasi'),
      stat(r.galat_app_24_jam, 'Crash HP 24 jam', r.galat_app_24_jam > 0 ? 'bahaya' : ''),
      stat(r.galat_server_24_jam, 'Galat server 24 jam', r.galat_server_24_jam > 0 ? 'bahaya' : ''),
    );
  } catch (e) {
    kotak.replaceChildren(el('p', 'galat', e.message));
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
  const isi = pengguna.map((p) => {
    const tr = el('tr', 'bisa-klik',
      el('td', null, el('div', 'utama-sel', p.email), lencana(p)),
      el('td', null, p.nama_usaha || '-'),
      el('td', null, p.pro ? 'Pro s.d. ' + fmtHari.format(new Date(p.pro_sampai)) : 'Gratis'),
      el('td', null, `${p.jumlah_resep} resep`, el('div', 'kecil', `${p.jumlah_bahan} bahan`)),
      el('td', null, fmtHari.format(new Date(p.dibuat_pada))),
      el('td', null, p.terakhir_masuk ? waktuLalu(p.terakhir_masuk) : 'Belum pernah'),
    );
    tr.tabIndex = 0;
    tr.addEventListener('click', () => bukaPengguna(p));
    tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') bukaPengguna(p); });
    return tr;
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
  $('dp-lencana').replaceChildren(lencana(p));
  const baris = [
    ['Usaha', p.nama_usaha || '-'],
    ['Daftar', tanggal(p.dibuat_pada)],
    ['Terakhir masuk', p.terakhir_masuk ? tanggal(p.terakhir_masuk) : 'Belum pernah'],
    ['Paket', p.pro ? 'Pro sampai ' + tanggal(p.pro_sampai) : 'Gratis'],
    ['Isi', `${p.jumlah_resep} resep, ${p.jumlah_bahan} bahan`],
    ['Email', p.email_terverifikasi ? 'Terverifikasi' : 'Belum diverifikasi'],
  ];
  $('dp-rincian').replaceChildren(...baris.flatMap(([k, v]) => [el('dt', null, k), el('dd', null, v)]));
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
      if (!confirm(`Cabut Pro ${p.email}?\nLangganan Google Play-nya (jika ada) tidak ikut dibatalkan.`)) return;
      return pro(0);
    case 'reset':
      if (!confirm(`Kirim kode reset sandi ke ${p.email}?\nKamu tidak akan melihat kodenya.`)) return;
      return jalankan(async () => {
        await api('POST', `/admin/pengguna/${p.id}/kirim-reset`, {});
        return `Kode reset dikirim ke ${p.email}`;
      });
    case 'keluarkan':
      if (!confirm(`Keluarkan ${p.email} dari semua HP?\nDatanya tidak hilang; dia harus masuk lagi.`)) return;
      return jalankan(async () => {
        const r = await api('POST', `/admin/pengguna/${p.id}/keluarkan`, {});
        return `${r.jumlah} sesi ${p.email} diakhiri`;
      });
  }
}

// ---------- Galat ----------
async function muatGalat() {
  const sumber = $('saring-galat').value;
  try {
    const isi = await api('GET', '/admin/galat' + (sumber ? '?sumber=' + sumber : ''));
    $('daftar-galat').replaceChildren(...isi.map((g) => {
      const meta = [g.lokasi, g.versi_app && 'v' + g.versi_app, g.platform, g.email, waktuLalu(g.dibuat_pada)]
        .filter(Boolean).join(' · ');
      const d = el('details', 'galat-item',
        el('summary', null,
          el('span', 'lencana ' + (g.sumber === 'SERVER' ? 'server' : 'app'),
            g.sumber === 'SERVER' ? 'SERVER' : 'APLIKASI'),
          el('div', 'judul', g.pesan),
          el('div', 'meta', meta)),
        el('pre', null, [g.pesan, 'Waktu: ' + tanggal(g.dibuat_pada), g.rincian || '(tanpa rincian)'].join('\n\n')));
      return d;
    }));
    $('galat-kosong').hidden = isi.length > 0;
  } catch (e) {
    tampilkanPesan(e.message, true);
  }
}

async function kosongkanGalat() {
  if (!confirm('Kosongkan semua laporan galat?\nPakai setelah masalahnya dibereskan. Tidak bisa dikembalikan.')) return;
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
    $('daftar-jejak').replaceChildren(...isi.map((l) => el('tr', null,
      el('td', null, tanggal(l.dibuat_pada)),
      el('td', null, (LABEL_AKSI[l.aksi] || l.aksi) + (l.rincian ? ` (${l.rincian})` : '')),
      el('td', null, l.target_email === '-' ? '-' : l.target_email),
      el('td', null, l.admin || 'admin terhapus'),
    )));
    $('jejak-kosong').hidden = isi.length > 0;
  } catch (e) {
    tampilkanPesan(e.message, true);
  }
}

// ---------- Tab ----------
function pilihTab(nama) {
  document.querySelectorAll('.tab button').forEach((b) => b.classList.toggle('aktif', b.dataset.tab === nama));
  for (const t of ['pengguna', 'galat', 'jejak']) $('panel-' + t).hidden = t !== nama;
  if (nama === 'galat') muatGalat();
  if (nama === 'jejak') muatJejak();
}

document.addEventListener('DOMContentLoaded', () => {
  $('form-masuk').addEventListener('submit', masuk);
  $('form-kode').addEventListener('submit', kirimKode);
  $('kode-keluar').addEventListener('click', keluar);
  $('tombol-keluar').addEventListener('click', keluar);
  document.querySelectorAll('.tab button').forEach((b) => b.addEventListener('click', () => pilihTab(b.dataset.tab)));
  let jeda;
  $('cari').addEventListener('input', () => { clearTimeout(jeda); jeda = setTimeout(() => muatPengguna(true), 350); });
  $('segarkan-pengguna').addEventListener('click', () => { muatRingkasan(); muatPengguna(true); });
  $('muat-lagi').addEventListener('click', () => muatPengguna(false));
  $('saring-galat').addEventListener('change', muatGalat);
  $('segarkan-galat').addEventListener('click', muatGalat);
  $('kosongkan-galat').addEventListener('click', kosongkanGalat);
  $('segarkan-jejak').addEventListener('click', muatJejak);
  $('dp-tutup').addEventListener('click', () => $('dialog-pengguna').close());
  document.querySelectorAll('#dialog-pengguna [data-aksi]').forEach((b) =>
    b.addEventListener('click', () => aksiPengguna(b.dataset.aksi)));
  mulai();
});
