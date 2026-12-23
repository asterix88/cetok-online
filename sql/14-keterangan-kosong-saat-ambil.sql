-- =====================================================================
-- 14-keterangan-kosong-saat-ambil.sql -- Keterangan lama dikosongkan
--                                        setelah komponen diambil
--
-- Masalah (23 Des 2026):
--   Setelah Ambil, baris rotable berganti jadi komponen bekas (NOT RFU),
--   tetapi keterangan komponen lama tetap menempel, misalnya "NEW".
--
-- Perbaikan:
--   ambil_barang mengosongkan stok.remarks di lokasi rotable, sama seperti
--   WO yang sudah dikosongkan sejak sql/11. Bagian lain tidak berubah.
--
-- Lokasi non-rotable tidak berubah: sisa part di baris itu masih part
-- yang sama, jadi keterangannya tetap berlaku.
-- Baris yang sudah telanjur diambil sebelum file ini dijalankan tidak diubah.
--
-- Parameter tidak berubah, jadi web dan bot WA tetap jalan.
-- Jalankan SETELAH 11. Aman dijalankan ulang.
-- =====================================================================

create or replace function public.ambil_barang(
  p_id uuid, p_qty integer, p_note text, p_nama text,
  p_wo_ambil text default null
)
returns void
language plpgsql
security definer
as $function$
declare
  v_row stok%rowtype;
  v_new_qty integer;
  v_wo_ambil text := public.rapikan_wo(p_wo_ambil);
  v_status_setelah_ambil constant text := 'NOT RFU';
begin
  if p_qty is null or p_qty <= 0 then
    raise exception 'Quantity harus lebih dari 0';
  end if;
  if p_note is null or trim(p_note) = '' then
    raise exception 'Keterangan keperluan wajib diisi';
  end if;
  if p_nama is null or trim(p_nama) = '' then
    raise exception 'Nama pengambil wajib diisi';
  end if;

  p_note := upper(trim(p_note));

  select * into v_row from stok where id = p_id for update;

  if not found then
    raise exception 'Part tidak ditemukan di stok';
  end if;
  if p_qty > v_row.quantity then
    raise exception 'Stok tidak cukup. Stok tersedia: %', v_row.quantity;
  end if;

  if public.lokasi_rotable(v_row.lokasi) then
    -- Rotable: komponen bekas menggantikan, baris tetap ada.
    -- WO dan keterangan lama milik komponen yang diambil, jadi dikosongkan
    update stok
    set status_rfu = v_status_setelah_ambil,
        wo = null,
        remarks = null,
        updated_at = now()
    where id = v_row.id;

  else
    -- Non-rotable: qty dikurangi
    v_new_qty := v_row.quantity - p_qty;
    update stok
    set quantity = v_new_qty,
        status_rfu = case when v_new_qty <= 0 then NULL else status_rfu end,
        updated_at = now()
    where id = v_row.id;
  end if;

  insert into riwayat (jenis, unit_model, parts_number, parts_description, qty, keterangan, nama, status_rfu, lokasi, wo, wo_ambil, nrp)
  values ('keluar', v_row.unit_model, v_row.parts_number, v_row.parts_description, p_qty, p_note, p_nama, v_row.status_rfu, v_row.lokasi,
          v_row.wo, v_wo_ambil, public.nrp_saya());
end;
$function$;
