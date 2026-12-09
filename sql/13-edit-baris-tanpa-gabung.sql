-- =====================================================================
-- 13-edit-baris-tanpa-gabung.sql -- Edit baris admin tidak lagi
--                                    menggabungkan baris
--
-- Masalah (9 Des 2026):
--   update_part versi lama mencari baris lain dengan unit, PN, lokasi,
--   dan status yang sama, lalu MENAMBAH qty baris itu dan MENGHAPUS
--   baris yang diedit. WO tidak ikut dicek, dan aturan rotable (satu
--   baris = satu komponen, sql/11) tidak dipakai. Akibatnya: edit aging
--   di baris tanpa WO membuat komponennya "masuk" ke baris kembar yang
--   ber-WO (qty jadi 2), lalu simpan aging gagal karena barisnya sudah
--   terhapus.
--
-- Perbaikan:
--   1. update_part
--      - Lokasi rotable : selalu mengubah baris itu sendiri, tidak pernah
--                         digabung (sama seperti Input/Update di sql/11).
--      - Lokasi lain    : digabung hanya kalau unit, PN, lokasi, status,
--                         DAN WO sama (sesuai index stok_unik_non_rotable).
--      - Tanda log admin (sql/09) tetap ada di baris pertama.
--
-- Parameter tidak berubah, jadi web dan bot WA tetap jalan.
-- Jalankan SETELAH 01-12. Aman dijalankan ulang.
-- =====================================================================

create or replace function public.update_part(
  p_id      uuid,
  p_unit    text,
  p_pn      text,
  p_desc    text,
  p_loc     text,
  p_qty     integer,
  p_status  text,
  p_remarks text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_baris        stok%rowtype;
  v_status_akhir text;
  v_target_id    uuid;
begin
  perform set_config('cetok.aksi_admin', 'edit_stok', true);   -- log admin (sql/09)
  if not public.is_admin() then
    raise exception 'Unauthorized: fitur ini khusus admin, silakan login dulu';
  end if;
  if p_qty is null or p_qty < 0 then
    raise exception 'Quantity tidak boleh minus';
  end if;

  select * into v_baris from stok where id = p_id;
  if not found then
    raise exception 'Part tidak ditemukan';
  end if;

  p_pn      := upper(trim(p_pn));
  p_desc    := upper(trim(p_desc));
  p_loc     := upper(nullif(trim(p_loc), ''));
  p_remarks := upper(nullif(trim(p_remarks), ''));
  v_status_akhir := case when p_qty <= 0 then null
                         else coalesce(nullif(upper(trim(p_status)), ''), v_baris.status_rfu) end;

  -- Non-rotable saja: cari baris yang benar-benar sama (termasuk WO)
  if not public.lokasi_rotable(p_loc) then
    select id into v_target_id
    from stok
    where id <> p_id
      and unit_model = p_unit
      and lower(parts_number) = lower(p_pn)
      and lower(coalesce(lokasi, '')) = lower(coalesce(p_loc, ''))
      and status_rfu is not distinct from v_status_akhir
      and coalesce(wo, '') = coalesce(v_baris.wo, '')
    limit 1;
  end if;

  if v_target_id is not null then
    update stok
    set quantity          = quantity + p_qty,
        parts_description = p_desc,
        remarks           = coalesce(p_remarks, remarks),
        updated_at        = now()
    where id = v_target_id;

    delete from stok where id = p_id;
    return;
  end if;

  update stok
  set unit_model        = p_unit,
      parts_number      = p_pn,
      parts_description = p_desc,
      lokasi            = p_loc,
      quantity          = p_qty,
      status_rfu        = v_status_akhir,
      remarks           = p_remarks,
      updated_at        = now()
  where id = p_id;
end;
$function$;

revoke execute on function public.update_part(uuid, text, text, text, text, integer, text, text) from public, anon;
grant execute on function public.update_part(uuid, text, text, text, text, integer, text, text) to authenticated;
