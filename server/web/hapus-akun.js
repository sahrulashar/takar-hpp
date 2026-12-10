// Hapus akun lewat web (untuk syarat Google Play: penghapusan akun tanpa membuka aplikasi).
// Masuk dengan email + sandi untuk mendapat token, lalu hapus akun dengan sandi yang sama.
// Semua teks ditampilkan lewat textContent; token tidak disimpan di mana pun.
'use strict';

const $ = (id) => document.getElementById(id);

function tampil(teks, ok) {
  const p = $('pesan');
  p.hidden = false;
  p.className = 'pesan ' + (ok ? 'ok' : 'galat');
  p.textContent = teks;
}

async function panggil(alamat, isi, token) {
  const kepala = { 'Content-Type': 'application/json' };
  if (token) kepala.Authorization = 'Bearer ' + token;
  let r;
  try {
    r = await fetch(alamat, { method: 'POST', headers: kepala, body: JSON.stringify(isi) });
  } catch (_) {
    throw new Error('Tidak bisa terhubung ke server. Periksa koneksi internet.');
  }
  if (r.status === 204) return null;
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(data.pesan || 'Terjadi kesalahan (' + r.status + ').');
  return data;
}

function perbaruiTombol() {
  $('tombol').disabled = !($('setuju').checked && $('email').value.trim() && $('sandi').value);
}

document.addEventListener('DOMContentLoaded', () => {
  for (const id of ['setuju', 'email', 'sandi']) $(id).addEventListener('input', perbaruiTombol);
  $('form-hapus').addEventListener('submit', async (e) => {
    e.preventDefault();
    const email = $('email').value.trim();
    const sandi = $('sandi').value;
    if (!email || !sandi || !$('setuju').checked) return;
    $('tombol').disabled = true;
    $('pesan').hidden = true;
    try {
      const masuk = await panggil('/api/akun/masuk', { email, sandi });
      await panggil('/api/akun/hapus', { sandi }, masuk.token);
      $('sandi').value = '';
      $('email').value = '';
      $('setuju').checked = false;
      tampil('Akun dan semua data sudah dihapus. Jangan lupa batalkan langganan Pro di Google Play jika masih aktif.', true);
    } catch (err) {
      tampil(err.message, false);
      perbaruiTombol();
    }
  });
});
