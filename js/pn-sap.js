// =====================================================================
// pn-sap.js -- PN SAP di tab Stok
//
// Setiap part punya dua nomor:
//   PN     : parts number dari partsbook (kolom parts_number)
//   PN SAP : nomor material di SAP (kolom pn_sap, sql/12-pn-sap.sql),
//            diisi admin langsung di database. Boleh kosong.
//
// Desktop: satu kolom "PN / PN SAP", dua baris berlabel.
// HP     : dua baris berlabel di kartu stok.
// File ini dimuat SETELAH script.js (pakai fmtPN, esc).
// =====================================================================

const PN_SAP_KOSONG = '-';

function pnSapHtml(p, q){
  return p.pn_sap ? fmtPN(p.pn_sap, q) : `<span class="pn-kosong">${PN_SAP_KOSONG}</span>`;
}

// Dua baris "PN ..." dan "PN SAP ...", dipakai di tabel dan kartu
function duaPnHtml(p, q){
  return `
    <div class="pn-baris"><span class="pn-label">PN</span><span class="mono">${fmtPN(p.pn, q)}</span></div>
    <div class="pn-baris"><span class="pn-label">PN SAP</span><span class="mono">${pnSapHtml(p, q)}</span></div>`;
}

// Sel tabel desktop
function selPnHtml(p, q){
  return `<td class="pn-gabung">${duaPnHtml(p, q)}</td>`;
}
