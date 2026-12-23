// =====================================================================
// pilih-part.js -- Daftar hasil cari part di tab Ambil dan Update
//
// Part kembar (PN dan nama sama) dikumpulkan di bawah satu judul, lalu
// tiap baris menampilkan pembedanya di kolom yang tetap:
//   Status | Lokasi | WO | Unit | Aging
// Dimuat SETELAH script.js (memakai esc, statusBadge) dan aging.js.
// =====================================================================

// Kumpulkan part dengan PN + nama yang sama, urutan mengikuti daftar asal
function kelompokkanPartKembar(daftar){
  const grup = new Map();
  daftar.forEach(p => {
    const kunci = `${p.pn}|${p.desc}`.toLowerCase();
    if(!grup.has(kunci)) grup.set(kunci, []);
    grup.get(kunci).push(p);
  });
  return [...grup.values()];
}

function barisPilihPartHtml(p, namaFungsi){
  return `
    <button type="button" class="pp-baris" onclick="${namaFungsi}('${esc(p.id)}')">
      <span class="pp-status">${statusBadge(p.status)}</span>
      <span class="pp-lokasi">${esc(p.loc || '-')}</span>
      <span class="pp-wo mono">${esc(p.wo || '-')}</span>
      <span class="pp-unit mono">${esc(p.unit)}</span>
      <span class="pp-aging"><b>${hariAging(p) ?? '-'}</b> hari</span>
    </button>`;
}

// namaFungsi: fungsi yang dipanggil saat baris dipilih, mis. 'selectAmbilPart'
function daftarPilihPartHtml(daftar, namaFungsi){
  const isi = kelompokkanPartKembar(daftar).map(grup => `
    <div class="pp-judul"><b>${esc(grup[0].desc)}</b><span class="mono">${esc(grup[0].pn)}</span></div>
    ${grup.map(p => barisPilihPartHtml(p, namaFungsi)).join('')}`).join('');
  return `
    <div class="pp">
      <div class="pp-kepala"><span>Status</span><span>Lokasi</span><span>WO</span><span>Unit</span><span class="pp-aging">Aging</span></div>
      ${isi}
    </div>`;
}
