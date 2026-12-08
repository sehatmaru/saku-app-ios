# Rencana pindah server Supabase: India (Mumbai) ke Singapura

Status: RENCANA, belum dijalankan. Dibuat 8 Des 2026. Pemilik yang menjalankan semua langkah di server (aturan proyek: Claude tidak menjalankan migrasi).

## Ringkasan

Supabase tidak bisa mengganti region project yang sudah berjalan. Jalannya: buat project baru di `ap-southeast-1` (Singapura), salin skema, data, login, penyimpanan, fungsi, dan rahasia, lalu arahkan app ke project baru.

Project lama: `tenopunaydfhtkpywldr` (URL dan kunci anon ada di `App/Services/SupabaseSDK.swift`).

## Waktu paling murah: sebelum rilis

- Datanya masih data uji, jadi tidak ada pengguna asli yang harus dipindah.
- Akun tamu (login anonim) tidak bisa masuk ulang. Setelah rilis, memindahkan project berarti tamu kehilangan datanya kecuali sesinya ikut disalin.
- Kebijakan Privasi bagian Perubahan menjanjikan pemberitahuan 14 hari di app sebelum pindah region dan persetujuan baru. Sebelum rilis janji ini belum berlaku.
- Rekomendasi: pindah sekarang, sebelum build TestFlight dibagikan ke penguji lain.

## Yang harus dipindah (hasil baca produksi)

| Bagian | Isi sekarang | Catatan |
|---|---|---|
| Skema dan data `public` | 79 file migrasi di `Supabase/migrations` | Tabel `supabase_migrations` di produksi hanya sampai 20261002, jadi JANGAN memutar ulang migrasi. Salin dengan dump dan restore. Migrasi hanya dipakai sebagai pembanding. |
| Ekstensi terpasang | `pg_cron`, `pg_net`, `supabase_vault`, `pgcrypto`, `uuid-ossp`, `pg_stat_statements`, `plpgsql` | Aktifkan di project baru sebelum restore. |
| Login (`auth`) | `auth.users`, `auth.identities`, pengguna anonim (tamu), Google (login lewat token ID bawaan perangkat) | Kunci JWT project baru berbeda: semua sesi lama tidak berlaku. Pengguna masuk ulang. Tamu kehilangan sesi. |
| Penyimpanan | Bucket foto profil dan gambar Workspace (`profile_avatar`, `workspace_m11_space_image`) | Salin berkas dengan skrip, cocokkan kebijakan bucket. |
| Edge Function | `smart-parse` (v11, verify_jwt aktif), `purge-accounts` (v7, verify_jwt mati). `apple-iap` ada di folder lokal tapi BELUM dipasang di produksi. | Pasang ulang dari `Supabase/functions`. |
| Rahasia fungsi | `ANTHROPIC_API_KEY`, `CRON_SECRET`, `SMART_PARSE_MODEL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` | Dua kunci Supabase terakhir otomatis baru. Isi tiga lainnya dari catatan pemilik. |
| Vault | `referral_identity_pepper`, `purge_accounts_url`, `purge_accounts_secret` | `referral_identity_pepper` HARUS sama persis dengan yang lama, kalau tidak hash identitas yang diblokir tidak cocok lagi. URL purge diganti ke project baru. Rahasia purge sama dengan `CRON_SECRET`. |
| Cron | `purge-accounts-daily` (02:00 WIB), `purge-spaces-daily`, `mark-stale-guests-daily` | Jadwalkan ulang. Cron tidak ikut dump. |
| Pengaturan Auth | Penyedia Google (client ID), login anonim aktif, batas laju, masa berlaku JWT, templat email, URL redirect | Salin satu per satu di dasbor. |

## Langkah

### 0. Persiapan (sehari sebelum)
1. Catat semua rahasia di atas dari project lama (dasbor dan Vault). Simpan di pengelola kata sandi, jangan di repo.
2. Catat setelan Auth dengan tangkapan layar.
3. Pastikan tidak ada tes aktif di Zahard atau Ruth yang datanya ingin dipertahankan.

### 1. Buat project baru
1. Dasbor Supabase, project baru, region Southeast Asia (Singapore), nama misalnya `saku-sg`.
2. Aktifkan ekstensi: `pg_cron`, `pg_net`, `supabase_vault`, `pgcrypto`, `uuid-ossp`.
3. Isi Vault: `referral_identity_pepper` (nilai lama), `purge_accounts_url` (URL project baru + `/functions/v1/purge-accounts`), `purge_accounts_secret`.

### 2. Salin skema dan data (jendela henti, sekitar 30 menit)
1. Hentikan penulisan: ganti app ke mode pemeliharaan atau lakukan saat tidak ada yang memakai.
2. Dump dari project lama (string koneksi dari dasbor):
   ```bash
   supabase db dump --db-url "$OLD_DB_URL" -f schema.sql
   supabase db dump --db-url "$OLD_DB_URL" --data-only --use-copy -f data.sql
   supabase db dump --db-url "$OLD_DB_URL" --schema auth --data-only --use-copy -f auth-data.sql
   ```
3. Pulihkan ke project baru, urut: `schema.sql`, `auth-data.sql`, `data.sql` (psql dengan `--single-transaction`, `session_replication_role = replica` untuk data).
4. Jadwalkan ulang tiga cron (isi dari `20261015000000_account_deletion.sql`, `20261117090000_workspace_m5_delete_space.sql`, `20261201050000_guest_inactivity_purge.sql`).

### 3. Pasang fungsi
```bash
supabase link --project-ref <ref-baru>
supabase secrets set ANTHROPIC_API_KEY=... CRON_SECRET=... SMART_PARSE_MODEL=...
supabase functions deploy smart-parse
supabase functions deploy purge-accounts --no-verify-jwt
```
`apple-iap` ditunda sampai akun Apple Developer dan produk App Store Connect siap.

### 4. Pindahkan penyimpanan
Buat bucket dengan nama dan kebijakan yang sama, salin berkas (skrip unduh dari lama, unggah ke baru). Cek satu foto profil dan satu gambar Workspace.

### 5. Setelan Auth
Aktifkan login anonim, tambahkan Google (client ID iOS sama seperti sebelumnya), sesuaikan JWT dan batas laju, salin templat email.

### 6. Verifikasi sebelum app diarahkan (di project baru, baca saja)
```sql
select count(*) from auth.users;                      -- sama dengan lama
select count(*) from public.user_profiles;            -- sama
select count(*) from public.transactions;             -- sama
select count(*) from public.spaces;                   -- sama
select jobname from cron.job order by 1;              -- tiga cron
select name from vault.decrypted_secrets order by 1;  -- tiga rahasia
```
Bandingkan angka dengan project lama. Cek saldo dompet dan total per Workspace untuk dua akun (xcodeid200 dan satu akun lain), sama seperti di project lama.

### 7. Arahkan app
1. Ganti `supabaseURL` dan kunci anon di `App/Services/SupabaseSDK.swift` (Claude mengerjakan setelah URL dan kunci baru diberikan).
2. Build ke Zahard, masuk dengan Google, cek: Beranda, tambah transaksi, Smart Tracker (AI), foto profil, Workspace, hapus akun uji.
3. Baru build ke Ruth dan TestFlight.

### 8. Setelah pindah
1. Project lama dijeda (bukan dihapus) selama 14 hari sebagai cadangan.
2. Perbarui teks lokasi di `Docs/PRD/Legal/kebijakan-privasi.md` dan `privacy-policy-en.md` dari "India" menjadi "Singapura", beserta halaman web kebijakan yang sudah terbit. Tinjau juga catatan Pasal 56 UU PDP: transfer ke Singapura tetap transfer lintas negara, dasar persetujuannya perlu dicek ulang oleh penasihat hukum.
3. Hapus project lama setelah 14 hari tanpa masalah.

## Rollback
Sebelum langkah 7 selesai: app masih menunjuk ke project lama, cukup berhenti dan hapus project baru. Setelah build baru dibagikan: project lama masih ada (dijeda), kembalikan URL di app dan pasang ulang. Data yang ditulis di project baru sesudah pindah tidak ikut kembali.

## Risiko utama
1. Sesi dan akun tamu hilang (diterima sebelum rilis, tidak diterima setelah rilis).
2. `referral_identity_pepper` salah atau lupa disalin merusak pemblokiran referral.
3. Pemulihan data `auth` ke project baru bisa gagal karena versi skema Auth berbeda. Uji dulu di project percobaan tanpa data penting kalau ragu.
4. Latensi: Singapura dekat dengan Indonesia, jadi harusnya membaik. Ukur ulang waktu muat Beranda sesudahnya.

## Yang perlu keputusan pemilik
1. Pindah sekarang (sebelum rilis) atau tunda?
2. Nama dan organisasi project baru, dan paket (Free/Pro) untuk project baru.
3. Apakah ada pengguna nyata yang sudah masuk sejauh ini selain akun uji?
