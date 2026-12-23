-- =====================================================================
-- 15-tambah-lokasi.sql -- Lokasi baru bisa ditambah dari web
--
-- Masalah:
--   Daftar lokasi rotable tertulis tetap di dalam fungsi lokasi_rotable()
--   (sql/11). Part yang dipindah ke lokasi lain hilang dari cetok-online.
--
-- Perubahan (keputusan Anas, 23 Des 2026: semua karyawan boleh menambah):
--   1. Tabel lokasi     : daftar lokasi rotable, diisi 7 lokasi yang ada
--   2. lokasi_rotable() : sekarang membaca tabel itu
--   3. daftar_lokasi()  : dipakai web untuk pilihan di isian Lokasi
--   4. tambah_lokasi()  : dipanggil web saat lokasi baru disimpan
--
-- Data stok dan riwayat tidak diubah. Web stock-spareparts dan bot WA
-- tetap jalan karena nama dan parameter fungsi lama tidak berubah.
-- Jalankan SETELAH 13. Aman dijalankan ulang. Kalau 11 dijalankan ulang,
-- jalankan file ini sekali lagi (11 menulis ulang lokasi_rotable).
--
-- Menghapus lokasi yang salah ditambah (pindahkan dulu part-nya):
--   delete from public.lokasi where nama = 'LAYDWON';
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Tabel lokasi. Hanya dibuka lewat fungsi di bawah.
-- ---------------------------------------------------------------------
create table if not exists public.lokasi (
  nama        text primary key check (nama = upper(trim(nama)) and nama <> ''),
  dibuat_oleh uuid,                                -- akun yang menambah
  dibuat_pada timestamptz not null default now()
);

alter table public.lokasi enable row level security;
revoke all on public.lokasi from anon, authenticated;

insert into public.lokasi (nama) values
  ('FABRIKASI'),
  ('LAYDOWN'),
  ('LEMARI HIJAU'),
  ('LEMARI PLANNER'),
  ('LOGISTIK'),
  ('TRACKINDO'),
  ('VENDOR')
on conflict (nama) do nothing;


-- ---------------------------------------------------------------------
-- 2. Lokasi rotable = ada di tabel lokasi
--    Dipakai trigger is_filtered, input_barang, ambil_barang,
--    transfer_stok, dan update_part.
-- ---------------------------------------------------------------------
create or replace function public.lokasi_rotable(p_lokasi text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from lokasi where nama = upper(trim(coalesce(p_lokasi, '')))
  );
$$;


-- ---------------------------------------------------------------------
-- 3. Daftar lokasi untuk web
-- ---------------------------------------------------------------------
create or replace function public.daftar_lokasi()
returns text[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(nama order by nama), '{}') from lokasi;
$$;


-- ---------------------------------------------------------------------
-- 4. Tambah lokasi. Lokasi yang sudah terdaftar dibiarkan.
-- ---------------------------------------------------------------------
create or replace function public.tambah_lokasi(p_nama text)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_nama text := upper(trim(coalesce(p_nama, '')));
  v_panjang_maks constant integer := 40;
begin
  if v_nama = '' then
    raise exception 'Lokasi wajib diisi';
  end if;
  if length(v_nama) > v_panjang_maks then
    raise exception 'Nama lokasi maksimal % huruf', v_panjang_maks;
  end if;
  if public.lokasi_rotable(v_nama) then
    return;
  end if;

  -- Nama yang sudah dipakai part non-rotable (stock-spareparts) ditolak,
  -- supaya qty gabungan di sana tidak tercampur aturan satu baris satu part
  if exists (select 1 from stok where upper(trim(lokasi)) = v_nama) then
    raise exception 'Lokasi % sudah dipakai part non-rotable. Pakai nama lain.', v_nama;
  end if;

  insert into lokasi (nama, dibuat_oleh)
  values (v_nama, auth.uid())
  on conflict (nama) do nothing;
end;
$function$;


-- ---------------------------------------------------------------------
-- 5. Hak akses: hanya karyawan yang sudah masuk
-- ---------------------------------------------------------------------
revoke execute on function public.daftar_lokasi()       from public, anon;
revoke execute on function public.tambah_lokasi(text)   from public, anon;
grant  execute on function public.daftar_lokasi()       to authenticated;
grant  execute on function public.tambah_lokasi(text)   to authenticated;
