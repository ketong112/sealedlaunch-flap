# Approval SealedLaunch, track Flap

Satu halaman buat keputusan user. Semua masih LOKAL. Belum ada posting,
submit, push, deploy website, outreach, atau transaksi baru.

## Produk

SealedLaunch: lelang launch sealed bid commit reveal sebagai Flap Pool
Launch Launcher. Bid harga dan jumlah tersembunyi sampai reveal. Deposit
seragam buat semua bidder, jadi ukuran deposit tidak membocorkan ukuran bid.
Finalize: harga tertinggi isi duluan, tier marginal berbagi pro rata, semua
pemenang bayar satu uniform clearing price. Tidak reveal atau reveal invalid
kena slash. Di bawah soft cap lelang batal dan deposit kembali.

## Kenapa track Flap

Uniform Launch di Flap adalah batch auction publik, MintLauncher contoh
resmi adalah fixed price raise. Bentuk yang hilang adalah price discovery
dengan bid tersembunyi. SealedLaunch mengisi bentuk itu di jalur Pool Launch
Portal asli: Portal.newLauncher bikin Launcher, raise jadi poolQuote di
launchTaxTokenV2, tranche kembali lewat distribusi EXPLICIT buat klaim
pemenang. Bid privacy sampai reveal, bukan anonimitas.

## Bukti terbukti

- BSC testnet chain 97 lewat Flap Portal asli. Factory
  0x4809F07F5A704fF2e59Ae948Ea05Ac5473BBB11D.
- Dua launcher dibuat Portal, commit dan reveal live di keduanya.
- L1 selesai penuh: finalize soft cap cancel, klaim refund 0,001 tBNB utuh,
  fase Cancelled, saldo nol.
- 11/11 test lokal lulus, diverifikasi ulang 18 Des 2026, 175 detik.
- Wallet burn yang sama jadi creator sekaligus satu satunya bidder demo,
  jadi ini bukti mekanik live, bukan bukti pasar multi bidder.

## Limit, risiko utama

**Launch token sukses BELUM terbukti. Ini risiko utama paket ini.**
Simulasi finalize di L2 revert di jalur Portal launchTaxTokenV2, custom
error selector 0xca4c5b2d belum teridentifikasi. Transaksi tidak di
broadcast, tidak ada token testnet, deposit 0,001 tBNB masih tertahan di
launcher L2. Jalur launch, distribusi, dan klaim token baru terbukti lawan
mock Portal lokal, dilabeli mock. Perbaikan butuh salt mined berakhiran
7777, salt lock dibayar dari launcher, metadata CID asli, dan modal floor
creation. Limit ini tertulis menonjol di video, draft X, dan draft submit.

## Checklist paket lokal

- [x] Video `video/sealedlaunch-pitch.mp4`: 1280x720, 65 detik, h264 plus
  aac, 7 slide PIL dan ffmpeg, bukti asli plus slide limit launch belum
  terbukti. Slide pitch, bukan screen recording, track audio senyap tanpa
  narasi. Script `scripts/render-video.py`, 3 frame dicek visual.
- [x] Website `frontend/index.html`: satu file, nol referensi lokal, nol
  URL eksternal. Cara lokal dan file deploy di `WEBSITE.md`, URL masih
  placeholder [sesudah approval].
- [x] Codebase siap push tanpa push: `.gitignore` mengecualikan
  node_modules 364 MB, .env, *.key, artifacts. `CODEBASE-MANIFEST.md` ada.
  Secret scan nol temuan, nilai tidak dicetak. README install, test, demo
  ada. Keputusan tersisa: `scripts/deploy-live.js` mereferensikan path file
  key di luar repo, ikut push atau dikeluarkan.
- [x] Draft X `X-DRAFT-FINAL.md` dan draft submit
  `SUBMISSION-DRAFT-FINAL.md`: placeholder [SESUDAH APPROVAL], gerbang izin
  eksplisit tertulis, limit tetap menonjol.
- [x] Test ulang: 11 pass, 0 fail. Warning ganache uWS fallback NodeJS,
  test tetap jalan.

## Butuh izin apa

Tidak ada yang jalan tanpa izin eksplisit per tindakan: push codebase ke
repo mana dan akun apa, deploy website ke mana, posting X di akun utama
handle apa dengan teks persis, submit form dengan akun apa dan isi persis,
dan transaksi testnet baru kalau memilih perbaiki launch dulu. Izin garapan
bukan izin posting, push, atau submit.

## Keputusan user

Dua opsi, tanpa rekomendasi submit sebelum user putuskan:

1. Perbaiki launch dulu: mining salt 7777, bayar salt lock, metadata asli,
   modal floor, lalu buktikan launchTaxTokenV2 sukses di testnet sebelum
   paket keluar. Bukti jadi utuh, tapi butuh waktu dan transaksi baru.
2. Submit apa adanya: paket keluar dengan limit launch belum terbukti
   tertulis jujur di semua materi. Lebih cepat, risiko penilaian turun
   karena jalur launch inti belum terbukti live.

User putuskan opsi mana, plus izin per tindakan di atas.
