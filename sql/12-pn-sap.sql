-- =====================================================================
-- 12-pn-sap.sql -- Kolom PN SAP di tabel stok
--
-- Setiap part punya dua nomor:
--   parts_number : PN dari partsbook (sudah ada)
--   pn_sap       : nomor material SAP (BARU, boleh kosong)
--
-- Isi:
--   1. Kolom pn_sap di tabel stok
--   2. get_all_data: kirim 'pn_sap' ke web (versi 06-wo-ambil.sql + pn_sap)
--
-- Tidak ada fungsi lain yang berubah: input, ambil, transfer, edit baris
-- tidak menyentuh pn_sap, jadi isinya tetap aman. Web stock-spareparts
-- dan bot WA tetap jalan (hanya ada satu data tambahan yang diabaikan).
-- Jalankan SETELAH 01-11. Aman dijalankan ulang.
--
-- Mengisi PN SAP (langsung di database), contoh:
--   update public.stok set pn_sap = '10023541'
--   where parts_number = '708-2L-00500';
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Kolom pn_sap
-- ---------------------------------------------------------------------
alter table public.stok add column if not exists pn_sap text;


-- ---------------------------------------------------------------------
-- 2. get_all_data (versi 06-wo-ambil.sql + PN SAP)
-- ---------------------------------------------------------------------
create or replace function public.get_all_data(p_riwayat_limit integer default 50, p_show_hidden boolean default false)
returns jsonb
language sql
stable
as $function$
  select jsonb_build_object(
    'parts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id, 'unit', s.unit_model, 'pn', s.parts_number,
        'desc', s.parts_description, 'loc', s.lokasi, 'qty', s.quantity,
        'status', s.status_rfu, 'remarks', s.remarks,
        'wo', s.wo,
        'aging_sejak', s.aging_sejak,
        'pn_sap', s.pn_sap                                             -- PN SAP
      ) order by s.updated_at desc)
      from stok s
      where (p_show_hidden or s.is_filtered = false)
    ), '[]'::jsonb),
    'transactions', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'ts', extract(epoch from r.created_at) * 1000,
        'type', r.jenis, 'unit', r.unit_model, 'pn', r.parts_number,
        'desc', r.parts_description, 'qty', r.qty, 'note', r.keterangan, 'nama', r.nama,
        'status', r.status_rfu, 'loc', r.lokasi,
        'wo', r.wo, 'wo_lama', r.wo_lama, 'nrp', r.nrp,
        'wo_ambil', r.wo_ambil
      ) order by r.created_at desc)
      from (
        select r.*
        from riwayat r
        where not (r.jenis = 'masuk' and r.keterangan ilike 'TRANSFER DARI %')
          and (
            p_show_hidden
            or not exists (select 1 from stok s where s.parts_number = r.parts_number and s.unit_model = r.unit_model)
            or exists (select 1 from stok s where s.parts_number = r.parts_number and s.unit_model = r.unit_model and s.is_filtered is not true)
          )
        order by r.created_at desc
        limit p_riwayat_limit
      ) r
    ), '[]'::jsonb),
    'riwayatTotal', (
      select count(*) from riwayat r
      where not (r.jenis = 'masuk' and r.keterangan ilike 'TRANSFER DARI %')
        and (
          p_show_hidden
          or not exists (select 1 from stok s where s.parts_number = r.parts_number and s.unit_model = r.unit_model)
          or exists (select 1 from stok s where s.parts_number = r.parts_number and s.unit_model = r.unit_model and s.is_filtered is not true)
        )
    ),
    'riwayatShown', least(p_riwayat_limit, (
      select count(*) from riwayat r
      where not (r.jenis = 'masuk' and r.keterangan ilike 'TRANSFER DARI %')
        and (
          p_show_hidden
          or not exists (select 1 from stok s where s.parts_number = r.parts_number and s.unit_model = r.unit_model)
          or exists (select 1 from stok s where s.parts_number = r.parts_number and s.unit_model = r.unit_model and s.is_filtered is not true)
        )
    ))
  );
$function$;
