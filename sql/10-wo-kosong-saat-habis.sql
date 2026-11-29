-- =====================================================================
-- 10-wo-kosong-saat-habis.sql
-- WO di baris stok dikosongkan saat qty-nya habis (0).
--
-- Alasan:
--   WO (22xxx / 25xxx) melekat pada barang fisiknya. Setelah barang itu
--   dipakai sampai habis, WO-nya tidak berlaku lagi. Part bekas yang
--   masuk kemudian tidak punya WO, jadi harus bisa masuk ke baris kosong
--   itu, bukan membuat baris baru dan meninggalkan baris WO lama qty 0.
--   WO lama tetap tercatat di riwayat Ambil / Transfer.
--
-- Isi file ini:
--   1. Trigger: qty jadi 0 -> stok.wo dikosongkan otomatis
--      (berlaku untuk Ambil, Transfer, edit admin, dan WA bot)
--   2. input_barang: urutan cari baris dirapikan
--        a. baris yang persis sama (unit, PN, lokasi, status, WO) -> qty ditambah
--        b. kalau tidak ada: baris kosong (qty 0) dengan unit, PN, lokasi,
--           dan WO sama -> dipakai lagi, status diganti
--        c. kalau tidak ada juga: baris baru
--      Sebelumnya baris kosong dari Ambil (status kosong) tidak pernah
--      terpakai lagi karena pengecekan status_rfu <> status baru
--      bernilai NULL untuk status kosong.
--   3. Membersihkan WO di baris qty 0 yang sudah ada sekarang
--
-- Jalankan SETELAH 03-wo.sql dan 04-aging.sql. Aman dijalankan ulang.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Trigger kosongkan WO saat qty habis
--    Riwayat tetap mencatat WO lama karena fungsi Ambil / Transfer
--    membaca baris stok SEBELUM qty diubah.
-- ---------------------------------------------------------------------
create or replace function public.kosongkan_wo_saat_habis()
returns trigger
language plpgsql
as $$
begin
  if new.quantity <= 0 then
    new.wo := null;
  end if;
  return new;
end;
$$;

drop trigger if exists stok_kosongkan_wo on public.stok;
create trigger stok_kosongkan_wo
  before update of quantity on public.stok
  for each row
  execute function public.kosongkan_wo_saat_habis();


-- ---------------------------------------------------------------------
-- 2. input_barang (versi 03-wo.sql, bagian cari baris ditulis ulang)
--    Parameter sama persis, jadi web dan WA bot tidak perlu diubah.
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

  -- a. Baris yang persis sama -> qty ditambah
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
    -- b. Baris kosong (qty 0) di lokasi yang sama -> dipakai lagi.
    --    WO baris kosong sudah dikosongkan trigger no. 1, jadi part bekas
    --    tanpa WO cocok di sini.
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
          status_rfu = v_status,          -- aging mulai dari 0 (trigger 04-aging)
          parts_description = p_desc,
          remarks = coalesce(p_remarks, remarks),
          updated_at = now()
      where id = v_id;

    else
      -- c. Baris baru
      insert into stok (unit_model, parts_number, parts_description, lokasi, quantity, status_rfu, remarks, wo)
      values (p_unit, p_pn, p_desc, p_loc, p_qty, v_status, p_remarks, v_wo);
    end if;
  end if;

  insert into riwayat (jenis, unit_model, parts_number, parts_description, qty, keterangan, nama, status_rfu, lokasi, wo, nrp)
  values ('masuk', p_unit, p_pn, p_desc, p_qty, coalesce(p_remarks, ''), p_nama, v_status, p_loc, v_wo, public.nrp_saya());
end;
$function$;


-- ---------------------------------------------------------------------
-- 3. Bersihkan WO di baris qty 0 yang sudah ada.
--    Lewati baris yang akan bentrok dengan baris lain tanpa WO
--    (unit, PN, lokasi, status sama) supaya tidak gagal.
--
--    Cek dulu berapa baris yang akan berubah:
--      select count(*) from public.stok where quantity <= 0 and wo is not null;
-- ---------------------------------------------------------------------
update public.stok s
set wo = null
where s.quantity <= 0
  and s.wo is not null
  and not exists (
    select 1 from public.stok lain
    where lain.id <> s.id
      and lain.unit_model = s.unit_model
      and lower(lain.parts_number) = lower(s.parts_number)
      and lower(coalesce(lain.lokasi,'')) = lower(coalesce(s.lokasi,''))
      and lain.status_rfu = s.status_rfu
      and lain.wo is null
  );


-- ---------------------------------------------------------------------
-- Cek hasil:
--   select count(*) from public.stok where quantity <= 0 and wo is not null;
--   -> seharusnya 0 (atau hanya baris yang dilewati di no. 3)
-- ---------------------------------------------------------------------
