// Semua angka & teks yang sering diubah ada di sini.

/** Alamat server aplikasi Takar (dari Django; saat `npm run dev` pakai bawaan). */
export function alamatApp() {
  const isi = document.getElementById("root")?.dataset.alamatApp ?? "";
  return isi && !isi.includes("{{") ? isi : "https://takar.sahrulashar.site";
}

export const HARGA = {
  proBulanan: "Rp29.000",
  proTahunan: "Rp249.000",
  batasResepGratis: 5,
  hariRiwayatGratis: 30,
};

// Contoh data di mockup HP (dihitung oleh aplikasi Takar sungguhan).
export const MENU_CONTOH = [
  { nama: "Ayam Geprek Original", hpp: 13814, jual: 24000, margin: 42, status: "aman" },
  { nama: "Ayam Geprek Keju", hpp: 17049, jual: 26000, margin: 34, status: "tipis" },
  { nama: "Nasi Telur Geprek", hpp: 9843, jual: 9000, margin: -9, status: "rugi" },
  { nama: "Es Teh Manis", hpp: 1918, jual: 5000, margin: 62, status: "aman" },
];

export const rupiah = (n) => "Rp" + Math.round(n).toLocaleString("id-ID");
