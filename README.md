# Cetok Online

Web inventori part (stok, ambil, transfer, input, riwayat). Live di Vercel:
https://cetok-online.vercel.app. Data disimpan di Supabase.

Tidak ada proses build. Vercel langsung menyajikan file apa adanya, jadi
setiap merge ke `main` langsung tampil di web.

## Struktur folder

```
index.html   halaman utama (harus tetap di folder utama)
css/         tampilan
js/          logika web
sql/         perubahan database, dijalankan manual di Supabase
```

## File CSS

| File | Isi |
|---|---|
| `style.css` | gaya dasar, warna, form, tabel stok |
| `tata-letak.css` | tata letak desktop (sidebar) dan HP |
| `tema-hidup.css` | bayangan, tema gelap/terang, halaman masuk |
| `edit-baris.css` | edit langsung di baris stok (admin) |
| `log-admin.css` | halaman Log Admin |
| `pilih-part.css` | daftar hasil cari part di Ambil dan Update |
| `pilih-lokasi.css` | daftar pilihan di isian Lokasi |
| `notif.css` | notifikasi, pesan salah isi, pesan gagal simpan |
| `layar.css` | penyesuaian HP dan laptop kecil |

## File JS

Urutan `<script>` di `index.html` penting: `script.js` dimuat pertama,
`auth.js` terakhir.

| File | Isi |
|---|---|
| `script.js` | inti: koneksi Supabase, tab Stok, Ambil, Transfer, Input, Riwayat |
| `notif.js` | `notif()` hasil berhasil, `isianSalah()` pesan di bawah isian, `gagalSimpan()` pesan di dekat tombol simpan |
| `wo.js` | kolom WO di form |
| `aging.js` | hitungan aging (hari sejak input) |
| `pilih-part.js` | daftar hasil cari part di Ambil dan Update |
| `pilih-lokasi.js` | daftar pilihan di isian Lokasi, tambah lokasi baru |
| `riwayat-kartu.js` | kartu riwayat (HP dan desktop) |
| `stok-kartu.js` | kartu stok di HP |
| `edit-baris.js` | edit, ubah aging, dan hapus baris stok (admin) |
| `stok-filter.js` | tombol Semua / RFU / NOT RFU di tab Stok |
| `form-desktop.js` | form Ambil/Transfer/Input versi desktop |
| `log-admin.js` | halaman Log Admin |
| `link-ambil.js` | link `?ambil=<id>` dari WA bot, langsung membuka tab Ambil |
| `auth.js` | masuk dengan NRP + PIN, ganti PIN, keluar otomatis |

## Database

Lihat [`sql/README.md`](sql/README.md) untuk daftar file SQL, urutan
menjalankan, dan perintah kelola akun karyawan.
