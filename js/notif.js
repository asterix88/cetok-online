// =====================================================================
// notif.js -- Notifikasi singkat di bawah layar
//
//   notif('Lokasi wajib diisi')               pesan biasa
//   notifBerhasil('PIN tersimpan')            transaksi berhasil (HP bergetar)
//   notifPart('Ambil tersimpan', part, 'NOT RFU')   berhasil + data part-nya
//   notifGagal('Gagal menyimpan', pesanError) gagal, tampil lebih lama
//
// Dimuat SETELAH script.js (memakai esc, statusBadge).
// =====================================================================

const LAMA_NOTIF_MS = 4000;
const LAMA_NOTIF_GAGAL_MS = 7000;
const LAMA_GETAR_MS = 60;
const MAKS_NOTIF = 3;   // yang paling lama dibuang kalau lebih dari ini

function tampilkanNotif(judul, rincianHtml, gagal){
  const wadah = document.getElementById('notif');
  const el = document.createElement('div');
  el.className = gagal ? 'notif gagal' : 'notif';
  el.innerHTML = `<b>${esc(judul)}</b>${rincianHtml ? `<div class="notif-rincian">${rincianHtml}</div>` : ''}`;
  el.addEventListener('click', () => el.remove());
  wadah.append(el);
  while(wadah.children.length > MAKS_NOTIF) wadah.firstElementChild.remove();
  setTimeout(() => el.remove(), gagal ? LAMA_NOTIF_GAGAL_MS : LAMA_NOTIF_MS);
}

function notif(judul){
  tampilkanNotif(judul, '', false);
}

function notifBerhasil(judul, rincianHtml = ''){
  if(navigator.vibrate) navigator.vibrate(LAMA_GETAR_MS);
  tampilkanNotif(judul, rincianHtml, false);
}

// part: { desc, pn, loc }. status = status part setelah disimpan.
function notifPart(judul, part, status){
  notifBerhasil(judul, `
    <span>${esc(part.desc)}</span>
    <span class="mono">${esc(part.pn)}</span>
    ${part.loc ? `<span>${esc(part.loc.toUpperCase())}</span>` : ''}
    ${statusBadge(status)}`);
}

function notifGagal(judul, pesan = ''){
  tampilkanNotif(judul, esc(pesan), true);
}
