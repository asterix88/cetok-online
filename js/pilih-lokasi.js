// =====================================================================
// pilih-lokasi.js -- Pilih lokasi dari daftar, tambah lokasi baru
//
// Berlaku untuk semua isian lokasi: tab Input (in_loc), tab Update
// (tf_loc), panel part (pa_loc), dan edit baris (data-isi="loc").
//   - Isian diklik  : daftar lokasi yang sudah dipakai muncul di bawahnya.
//   - Diketik       : daftar disaring, lokasi yang mirip tetap muncul.
//   - Lokasi baru   : ditambah lewat pilihan "Tambah lokasi" di akhir daftar.
//   - Saat disimpan : lokasi yang belum terdaftar ditahan lokasiTerdaftar().
// Dimuat SETELAH script.js (esc, getUniqueLocations) dan notif.js.
// =====================================================================

const ISIAN_LOKASI = '#in_loc,#tf_loc,#pa_loc,[data-isi="loc"]';
const BEDA_HURUF_MAKS = 2;   // "LAYDWON" dan "LAYDOWN" masih dianggap mirip

const FUNGSI_TIDAK_ADA = 'PGRST202';   // kode Supabase kalau sql/15 belum dijalankan
const JARAK_DAFTAR_PX = 4;   // antara isian dan daftar
const IKON_TAMBAH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>';

let plIsian = null;          // isian yang daftarnya sedang terbuka
let lokasiDatabase = [];            // dari daftar_lokasi (sql/15)
const lokasiTambahan = new Set();   // dipilih lewat "Tambah lokasi", belum tersimpan di database


// ---- Data lokasi --------------------------------------------------------

function semuaLokasi(){
  const dariPart = getUniqueLocations().map(l => l.toUpperCase());
  return [...new Set([...lokasiDatabase, ...dariPart, ...lokasiTambahan])].sort();
}

// Dipanggil sekali setelah masuk. Kalau gagal, daftar memakai lokasi dari part.
async function muatLokasi(){
  const { data, error } = await sb.rpc('daftar_lokasi');
  if(!error && data) lokasiDatabase = data;
}

// Dipanggil runScript sebelum menyimpan part. Hanya lokasi yang dipilih
// lewat "Tambah lokasi" yang dikirim ke database.
async function daftarkanLokasi(loc){
  const nama = loc.trim().toUpperCase();
  if(!lokasiTambahan.has(nama)) return;
  const { error } = await sb.rpc('tambah_lokasi', { p_nama: nama });
  if(error){
    lokasiTambahan.delete(nama);
    throw new Error(error.code === FUNGSI_TIDAK_ADA ? 'Lokasi baru belum bisa ditambah. Hubungi admin.' : error.message);
  }
  lokasiDatabase.push(nama);
  lokasiTambahan.delete(nama);
}

// Banyaknya huruf yang harus diubah supaya a sama dengan b (jarak Levenshtein)
function bedaHuruf(a, b){
  let baris = [...Array(b.length + 1).keys()];
  for(let i = 1; i <= a.length; i++){
    const baru = [i];
    for(let j = 1; j <= b.length; j++){
      const ganti = baris[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1);
      baru[j] = Math.min(ganti, baris[j] + 1, baru[j - 1] + 1);
    }
    baris = baru;
  }
  return baris[b.length];
}


// ---- Daftar di bawah isian ----------------------------------------------

function plTutup(){
  document.querySelector('.pl-daftar')?.remove();
  plIsian = null;
}

function plBuka(isian, saring){
  const sudahTerbuka = plIsian === isian;
  plTutup();
  const teks = isian.value.trim().replace(/\s+/g, ' ').toUpperCase();   // spasi ganda dirapikan
  const cocok = semuaLokasi().filter(l => !saring || l.includes(teks) || bedaHuruf(teks, l) <= BEDA_HURUF_MAKS);
  const baru = saring && teks !== '' && !semuaLokasi().includes(teks);
  if(cocok.length === 0 && !baru) return;

  const daftar = document.createElement('div');
  daftar.className = 'pl-daftar';
  daftar.innerHTML = cocok.map(l => `<button type="button" tabindex="-1" data-lokasi="${esc(l)}" class="${l === teks ? 'on' : ''}"><span class="pl-nama">${esc(l)}</span></button>`).join('')
    + (baru ? `<button type="button" tabindex="-1" data-lokasi="${esc(teks)}" data-baru class="pl-tambah">${IKON_TAMBAH}<span class="pl-nama">Tambah lokasi ${esc(teks)}</span></button>` : '');
  isian.parentElement.classList.add('pl-wadah');
  daftar.classList.toggle('pl-diam', sudahTerbuka);
  daftar.style.top = `${isian.offsetTop + isian.offsetHeight + JARAK_DAFTAR_PX}px`;
  isian.after(daftar);
  plIsian = isian;
}

// tombol: salah satu pilihan di daftar
function plAmbil(tombol){
  const isian = plIsian;
  if('baru' in tombol.dataset) lokasiTambahan.add(tombol.dataset.lokasi);
  isian.value = tombol.dataset.lokasi;
  isian.dispatchEvent(new Event('input', { bubbles: true }));
  plTutup();   // event input di atas membuka daftar lagi
}

document.addEventListener('focusin', e => { if(e.target.matches(ISIAN_LOKASI)) plBuka(e.target, false); else plTutup(); });
document.addEventListener('input', e => { if(e.target.matches(ISIAN_LOKASI)) plBuka(e.target, true); });

// Panah atas/bawah menyorot pilihan, Enter memilih yang disorot. Enter tanpa
// sorotan tetap pindah ke isian berikutnya (setupEnterNavigation).
document.addEventListener('keydown', e => {
  if(!plIsian) return;
  const pilihan = [...document.querySelectorAll('.pl-daftar button')];
  const posisi = pilihan.findIndex(b => b.classList.contains('sorot'));
  if(e.key === 'ArrowDown' || e.key === 'ArrowUp'){
    e.preventDefault();
    const langkah = e.key === 'ArrowDown' ? 1 : -1;
    const tujuan = pilihan[(posisi + langkah + pilihan.length) % pilihan.length] || pilihan[0];
    pilihan[posisi]?.classList.remove('sorot');
    tujuan.classList.add('sorot');
    tujuan.scrollIntoView({ block: 'nearest' });
  } else if(e.key === 'Enter' && posisi >= 0){
    e.preventDefault(); e.stopPropagation();
    plAmbil(pilihan[posisi]);
  } else if(e.key === 'Escape'){
    e.stopPropagation();   // hanya menutup daftar, bukan form edit atau panel
    plTutup();
  } else if(e.key === 'Enter'){
    plTutup();
  }
}, true);
// mousedown (bukan click) supaya isian tidak kehilangan fokus lebih dulu
document.addEventListener('mousedown', e => {
  const pilihan = e.target.closest('.pl-daftar [data-lokasi]');
  if(pilihan){ e.preventDefault(); plAmbil(pilihan); }
  else if(e.target.matches(ISIAN_LOKASI) && !plIsian) plBuka(e.target, true);
  else if(plIsian && e.target !== plIsian) plTutup();
});


// ---- Pemeriksaan saat disimpan ------------------------------------------

// Lokasi hanya diterima kalau sudah dipakai part lain, atau sengaja
// ditambahkan lewat pilihan "Tambah lokasi" di daftar.
function lokasiTerdaftar(isian){
  const el = typeof isian === 'string' ? document.getElementById(isian) : isian;
  if(semuaLokasi().includes(el.value.trim().toUpperCase())) return true;
  isianSalah(el, 'Belum terdaftar. Pilih atau tambahkan dari daftar.');   // notif.js
  plTutup();   // fokus membuka daftar; tutup dulu supaya pesannya terbaca
  return false;
}
