-- =====================================================================
-- 11-baris-rotable-qty-satu.sql
-- Part rotable: satu baris stok = satu komponen (qty selalu 1),
-- sama seperti spreadsheet.
--
-- "Rotable" = part di 7 lokasi yang tampil di cetok-online (SQL 07):
-- FABRIKASI, LAYDOWN, LEMARI HIJAU, LEMARI PLANNER, LOGISTIK,
-- TRACKINDO, VENDOR. Part di lokasi lain (stock-spareparts) TIDAK
-- berubah: qty part yang sama tetap digabung di satu baris.
--
-- Aturan baru untuk part rotable:
--   Input    : qty N -> N baris baru qty 1 (tidak digabung)
--   Ambil    : baris tetap ada, qty tetap 1, status jadi NOT RFU,
--              WO dikosongkan. Riwayat mencatat pemakaian + keterangan.
--   Transfer : barisnya sendiri yang pindah (lokasi, status, WO)
--
-- Isi file ini:
--   1. lokasi_rotable(): satu daftar lokasi, dipakai semua fungsi
--   2. Index unik hanya untuk part non-rotable
--   3. input_barang
--   4. ambil_barang
--   5. transfer_stok
--   6. Pecah data lama: baris rotable qty > 1 -> baris-baris qty 1
--
-- Parameter semua fungsi tidak berubah, jadi web stock-spareparts dan
-- bot WA tetap jalan tanpa diubah.
-- Jalankan SETELAH 01-10. Aman dijalankan ulang.
--
-- SEBELUM menjalankan, cek dulu berapa baris yang akan dipecah:
--   select count(*) as baris, sum(quantity) as jadi_baris
--   from public.stok
--   where is_filtered = false and quantity > 1;
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Daftar lokasi rotable (satu tempat saja)
--    Trigger is_filtered dari SQL 07 ikut memakai daftar ini.
-- ---------------------------------------------------------------------
create or replace function public.lokasi_rotable(p_lokasi text)
returns boolean
language sql
immutable
as $$
  select upper(trim(coalesce(p_lokasi, ''))) = any (array[
    'FABRIKASI',
    'LAYDOWN',
    'LEMARI HIJAU',
    'LEMARI PLANNER',
    'LOGISTIK',
    'TRACKINDO',
    'VENDOR'
  ]);
$$;

create or replace function public.sync_stok_is_filtered()
returns trigger
language plpgsql
as $function$
begin
  NEW.is_filtered := not public.lokasi_rotable(NEW.lokasi);
  return NEW;
end;
$function$;


-- ---------------------------------------------------------------------
-- 2. Index unik (unit, PN, lokasi, status, WO) hanya untuk part
--    non-rotable. Part rotable boleh punya baris kembar.
-- ---------------------------------------------------------------------
drop index if exists public.stok_unit_pn_loc_status_wo_uidx;
create unique index if not exists stok_unik_non_rotable
  on public.stok (unit_model, lower(parts_number), lower(coalesce(lokasi, '')), status_rfu, coalesce(wo, ''))
  where is_filtered;


-- ---------------------------------------------------------------------
-- 3. input_barang
--    Rotable     : buat p_qty baris baru, masing-masing qty 1.
--    Non-rotable : sama seperti SQL 10 (tambah qty / pakai baris kosong
--                  / baris baru).
--    Riwayat tetap satu catatan "masuk" dengan qty p_qty.
-- ---------------------------------------------------------------------
create or replace function public.input_barang(
  p_unit text, p_pn text, p_desc text, p_loc text, p_qty integer, p_nama text,
  p_status text default 'RFU', p_remarks text default null,
  p_wo text default null
)
returns void
language plpgsql
security definer
as $function$
declare
  v_status text;
  v_wo text;
  v_id uuid;
begin
  if p_pn is null or trim(p_pn) = '' or p_desc is null or trim(p_desc) = '' then
    raise exception 'Parts Number dan Description wajib diisi';
  end if;
  if p_qty is null or p_qty <= 0 then
    raise exception 'Quantity harus lebih dari 0';
  end if;
  if p_nama is null or trim(p_nama) = '' then
    raise exception 'Nama penginput wajib diisi';
  end if;

  p_pn := upper(trim(p_pn));
  p_desc := upper(trim(p_desc));
  p_loc := upper(nullif(trim(p_loc), ''));
  p_remarks := upper(nullif(trim(p_remarks), ''));
  v_status := coalesce(nullif(p_status,''), 'RFU');
  v_wo := public.rapikan_wo(p_wo);

  if public.lokasi_rotable(p_loc) then
    -- Rotable: satu baris per komponen
    insert into stok (unit_model, parts_number, parts_description, lokasi, quantity, status_rfu, remarks, wo)
    select p_unit, p_pn, p_desc, p_loc, 1, v_status, p_remarks, v_wo
    from generate_series(1, p_qty);

  else
    -- Non-rotable a. Baris yang persis sama -> qty ditambah
    select id into v_id
    from stok
    where unit_model = p_unit
      and lower(parts_number) = lower(p_pn)
      and lower(coalesce(lokasi,'')) = lower(coalesce(p_loc,''))
      and status_rfu = v_status
      and coalesce(wo,'') = coalesce(v_wo,'')
    limit 1;

    if v_id is not null then
      update stok
      set quantity = quantity + p_qty,
          parts_description = p_desc,
          remarks = coalesce(p_remarks, remarks),
          updated_at = now()
      where id = v_id;

    else
      -- Non-rotable b. Baris kosong (qty 0) di lokasi yang sama -> dipakai lagi
      select id into v_id
      from stok
      where unit_model = p_unit
        and lower(parts_number) = lower(p_pn)
        and lower(coalesce(lokasi,'')) = lower(coalesce(p_loc,''))
        and coalesce(wo,'') = coalesce(v_wo,'')
        and quantity = 0
      limit 1;

      if v_id is not null then
        update stok
        set quantity = p_qty,
            status_rfu = v_status,
            parts_description = p_desc,
            remarks = coalesce(p_remarks, remarks),
            updated_at = now()
        where id = v_id;

      else
        -- Non-rotable c. Baris baru
        insert into stok (unit_model, parts_number, parts_description, lokasi, quantity, status_rfu, remarks, wo)
        values (p_unit, p_pn, p_desc, p_loc, p_qty, v_status, p_remarks, v_wo);
      end if;
    end if;
  end if;

  insert into riwayat (jenis, unit_model, parts_number, parts_description, qty, keterangan, nama, status_rfu, lokasi, wo, nrp)
  values ('masuk', p_unit, p_pn, p_desc, p_qty, coalesce(p_remarks, ''), p_nama, v_status, p_loc, v_wo, public.nrp_saya());
end;
$function$;


-- ---------------------------------------------------------------------
-- 4. ambil_barang
--    Rotable     : qty tetap 1, status jadi NOT RFU, WO dikosongkan.
--                  Aging mulai 0 kalau sebelumnya RFU (trigger SQL 04).
--    Non-rotable : sama seperti SQL 06 (qty dikurangi).
--    Riwayat mencatat status & WO SEBELUM diambil.
-- ---------------------------------------------------------------------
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
    -- Rotable: komponen bekas menggantikan, baris tetap ada
    update stok
    set status_rfu = v_status_setelah_ambil,
        wo = null,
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


-- ---------------------------------------------------------------------
-- 5. transfer_stok
--    Asal rotable  -> tujuan rotable     : baris itu sendiri yang pindah.
--    Asal non-rot. -> tujuan rotable     : qty asal dikurangi, di tujuan
--                                          dibuat p_qty baris qty 1.
--    Tujuan non-rotable                  : sama seperti SQL 04 (digabung
--                                          ke baris tujuan). Baris asal
--                                          rotable yang habis dihapus.
--    Aging: status sama -> ikut dibawa, status beda -> mulai 0.
-- ---------------------------------------------------------------------
create or replace function public.transfer_stok(
  p_source_id uuid, p_qty integer, p_dest_loc text, p_dest_status text, p_note text, p_nama text,
  p_wo text default null
)
returns void
language plpgsql
security definer
as $function$
declare
  v_row stok%rowtype;
  v_dest_loc text;
  v_dest_status text;
  v_dest_wo text;
  v_wo_lama text;
  v_dest_aging timestamptz;
  v_note text;
  v_note_suffix text;
  v_new_source_qty integer;
  v_dest_id uuid;
begin
  if p_qty is null or p_qty <= 0 then
    raise exception 'Quantity harus lebih dari 0';
  end if;
  if p_nama is null or trim(p_nama) = '' then
    raise exception 'Nama wajib diisi';
  end if;

  v_dest_loc := nullif(upper(trim(p_dest_loc)), '');
  if v_dest_loc is null then
    raise exception 'Lokasi tujuan wajib diisi';
  end if;
  v_dest_status := coalesce(nullif(trim(p_dest_status), ''), 'RFU');
  v_note := nullif(upper(trim(p_note)), '');
  v_note_suffix := case when v_note is not null then ' - ' || v_note else '' end;

  select * into v_row from stok where id = p_source_id for update;
  if not found then
    raise exception 'Part sumber tidak ditemukan';
  end if;
  if p_qty > v_row.quantity then
    raise exception 'Stok tidak cukup. Stok tersedia: %', v_row.quantity;
  end if;

  -- WO tujuan: isian baru, atau WO lama kalau dikosongkan
  v_dest_wo := coalesce(public.rapikan_wo(p_wo), v_row.wo);
  v_wo_lama := case when v_dest_wo is distinct from v_row.wo then v_row.wo end;
  v_dest_aging := case when v_dest_status = v_row.status_rfu then v_row.aging_sejak else now() end;

  if v_dest_loc = upper(coalesce(v_row.lokasi,''))
     and v_dest_status = v_row.status_rfu
     and v_dest_wo is not distinct from v_row.wo then
    raise exception 'Lokasi, status, dan WO tujuan sama dengan asal';
  end if;

  if public.lokasi_rotable(v_row.lokasi) and public.lokasi_rotable(v_dest_loc) then
    -- Rotable -> rotable: pindahkan barisnya sendiri
    -- (aging di-reset trigger SQL 04 kalau status berganti)
    update stok
    set lokasi = v_dest_loc,
        status_rfu = v_dest_status,
        wo = v_dest_wo,
        updated_at = now()
    where id = v_row.id;

  else
    -- Kurangi qty baris asal
    v_new_source_qty := v_row.quantity - p_qty;
    if v_new_source_qty <= 0 and public.lokasi_rotable(v_row.lokasi) then
      delete from stok where id = v_row.id;     -- baris rotable tidak dibiarkan qty 0
    else
      update stok
      set quantity = v_new_source_qty,
          status_rfu = case when v_new_source_qty <= 0 then NULL else status_rfu end,
          updated_at = now()
      where id = v_row.id;
    end if;

    if public.lokasi_rotable(v_dest_loc) then
      -- Tujuan rotable: satu baris per komponen
      insert into stok (unit_model, parts_number, parts_description, lokasi, quantity, status_rfu, wo, aging_sejak)
      select v_row.unit_model, v_row.parts_number, v_row.parts_description, v_dest_loc, 1, v_dest_status, v_dest_wo, v_dest_aging
      from generate_series(1, p_qty);

    else
      -- Tujuan non-rotable: gabung ke baris yang sama, atau baris baru
      select id into v_dest_id from stok
        where unit_model = v_row.unit_model
          and lower(parts_number) = lower(v_row.parts_number)
          and upper(coalesce(lokasi,'')) = v_dest_loc
          and status_rfu = v_dest_status
          and coalesce(wo,'') = coalesce(v_dest_wo,'')
        for update;

      if v_dest_id is not null then
        update stok set quantity = quantity + p_qty, updated_at = now() where id = v_dest_id;
      else
        insert into stok (unit_model, parts_number, parts_description, lokasi, quantity, status_rfu, wo, aging_sejak)
        values (v_row.unit_model, v_row.parts_number, v_row.parts_description, v_dest_loc, p_qty, v_dest_status, v_dest_wo, v_dest_aging);
      end if;
    end if;
  end if;

  insert into riwayat (jenis, unit_model, parts_number, parts_description, qty, keterangan, nama, status_rfu, lokasi, wo, wo_lama, nrp)
  values ('keluar', v_row.unit_model, v_row.parts_number, v_row.parts_description, p_qty,
    'TRANSFER KE ' || v_dest_loc || ' (' || v_dest_status || ')' || v_note_suffix, p_nama, v_row.status_rfu, v_row.lokasi,
    v_dest_wo, v_wo_lama, public.nrp_saya());

  insert into riwayat (jenis, unit_model, parts_number, parts_description, qty, keterangan, nama, status_rfu, lokasi, wo, wo_lama, nrp)
  values ('masuk', v_row.unit_model, v_row.parts_number, v_row.parts_description, p_qty,
    'TRANSFER DARI ' || upper(coalesce(v_row.lokasi, '-')) || ' (' || v_row.status_rfu || ')' || v_note_suffix, p_nama, v_dest_status, v_dest_loc,
    v_dest_wo, v_wo_lama, public.nrp_saya());
end;
$function$;


-- ---------------------------------------------------------------------
-- 6. Pecah data lama: baris rotable dengan qty > 1
--    Contoh: 1 baris qty 3 -> baris asal jadi qty 1 + 2 baris baru qty 1.
--    Status, WO, remarks, aging, dan tanggal input ikut baris asal.
--    Riwayat tidak berubah. Kalau dijalankan ulang, tidak ada yang
--    dipecah lagi karena semua sudah qty 1.
-- ---------------------------------------------------------------------
insert into public.stok (unit_model, parts_number, parts_description, lokasi, quantity, status_rfu, remarks, wo, aging_sejak, created_at)
select s.unit_model, s.parts_number, s.parts_description, s.lokasi, 1, s.status_rfu, s.remarks, s.wo, s.aging_sejak, s.created_at
from public.stok s
cross join generate_series(2, s.quantity)
where s.is_filtered = false
  and s.quantity > 1;

update public.stok
set quantity = 1
where is_filtered = false
  and quantity > 1;


-- ---------------------------------------------------------------------
-- Cek hasil:
--   select count(*) from public.stok where is_filtered = false and quantity > 1;
--   -> seharusnya 0
--
-- Baris rotable qty 0 (sisa logika lama) TIDAK dihapus di sini.
-- Lihat jumlahnya dengan:
--   select count(*) from public.stok where is_filtered = false and quantity = 0;
-- =====================================================================
