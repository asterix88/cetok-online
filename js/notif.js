// =====================================================================
// notif.js -- Tiga cara memberi tahu pengguna
//
//   notif('TURBOCHARGER diambil')
//       Hasil yang sudah beres. Satu kalimat di bawah layar, hilang sendiri.
//   isianSalah('in_wo', 'WO harus 12 angka')
//       Isian perlu dibetulkan. Pesan tepat di bawah isiannya, hilang
//       begitu isian itu diubah.
//   gagalSimpan('btnAmbil', error)
//       Data belum tersimpan. Pesan di dekat tombol simpan dan menetap
//       sampai dicoba lagi; isian form tidak dihapus.
//
// Dimuat SETELAH script.js.
// =====================================================================

const LAMA_NOTIF_MS = 4000;
const PESAN_KONEKSI_PUTUS = 'Belum tersimpan, koneksi terputus. Coba lagi.';

let notifTimer = null;

// Satu notifikasi pada satu waktu: yang baru menggantikan yang lama
function notif(kalimat){
  const el = document.getElementById('notif');
  el.textContent = kalimat;
  el.classList.add('tampil');
  clearTimeout(notifTimer);
  notifTimer = setTimeout(() => el.classList.remove('tampil'), LAMA_NOTIF_MS);
}


function tutupNotif(){
  document.getElementById('notif').classList.remove('tampil');
}


// ---- Isian perlu dibetulkan ---------------------------------------------

// isian: id atau elemen <input>. Selalu mengembalikan false, supaya
// pemanggil bisa menulis: return isianSalah(...)
function isianSalah(isian, pesan){
  const el = typeof isian === 'string' ? document.getElementById(isian) : isian;
  tutupNotif();   // hasil sebelumnya jangan menutupi pesan baru
  hapusPesanIsian(el);
  const teks = document.createElement('div');
  teks.className = 'pesan-salah';
  teks.setAttribute('role', 'alert');
  teks.textContent = pesan;
  el.setAttribute('aria-invalid', 'true');
  (el.closest('.wo-inp, .qty-step') || el).after(teks);
  el.focus();
  el.addEventListener('input', () => hapusPesanIsian(el), { once: true });
  return false;
}

function hapusPesanIsian(el){
  el.removeAttribute('aria-invalid');
  const wadah = el.closest('.wo-inp, .qty-step') || el;
  wadah.parentElement.querySelector(':scope > .pesan-salah')?.remove();
}


// ---- Gagal menyimpan ----------------------------------------------------

function pesanGagal(error){
  const asli = error?.message || '';
  return !asli || /failed to fetch|network|load failed/i.test(asli) ? PESAN_KONEKSI_PUTUS : asli;
}

function gagalSimpan(idTombol, error){
  tutupNotif();
  bersihkanGagal(idTombol);
  const teks = document.createElement('div');
  teks.className = 'pesan-salah pesan-gagal';
  teks.setAttribute('role', 'alert');
  teks.textContent = pesanGagal(error);
  document.getElementById(idTombol).before(teks);
}

function bersihkanGagal(idTombol){
  const sebelum = document.getElementById(idTombol).previousElementSibling;
  if(sebelum?.matches('.pesan-gagal')) sebelum.remove();
}
