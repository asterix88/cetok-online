// link-ambil.js
// Link pengambilan dari WA bot: cetok-online.vercel.app/?ambil=<id part>
//
// Alur:
//   1. Mekanik tekan link dari WA bot.
//   2. Belum masuk -> layar Masuk (NRP + PIN) dulu. Alamat link tidak
//      hilang karena masuk tidak memuat ulang halaman.
//   3. Setelah data stok dimuat (loadData di script.js), tab Ambil dibuka
//      dengan part itu sudah terpilih. Mekanik tinggal isi qty, WO
//      pengambilan (boleh kosong) dan keperluan.
//   4. Hanya part berstatus RFU dengan stok > 0 yang boleh diambil lewat link.
//
// Butuh: script.js (parts, switchTab, selectAmbilPart) dan notif.js.

const idAmbilDariLink = new URLSearchParams(window.location.search).get('ambil');

// Dipanggil loadData() setiap selesai memuat stok. Hanya bekerja sekali.
function bukaLinkAmbil(){
  if(!idAmbilDariLink || bukaLinkAmbil.sudah) return;
  bukaLinkAmbil.sudah = true;
  hapusParamLink();

  const part = parts.find(p => p.id === idAmbilDariLink);
  if(!part){ notif('Part dari link tidak ditemukan.'); return; }
  if((part.status || '').toUpperCase() !== 'RFU'){ notif('Part ini NOT RFU, tidak bisa diambil.'); return; }
  if(!(part.qty > 0)){ notif('Stok part ini kosong.'); return; }

  switchTab('ambil');
  selectAmbilPart(part.id);
  document.getElementById('ax_note').focus();
}

// Buang ?ambil=... dari alamat supaya refresh tidak membuka part yang sama lagi
function hapusParamLink(){
  const url = new URL(window.location.href);
  url.searchParams.delete('ambil');
  history.replaceState(null, '', url.pathname + url.search + url.hash);
}
