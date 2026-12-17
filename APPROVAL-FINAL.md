# Approval final SealedLaunch, track Flap, BNB Privacy Hackathon

Status 18 Des 2026: paket lengkap lokal, belum push, deploy, posting, atau submit.
Menunggu approval kualitas user, lalu izin terpisah per tindakan.

## Produk dan fungsi

SealedLaunch adalah lelang launch sealed bid commit reveal sebagai Flap Pool
Launch Launcher. Bid harga dan jumlah tersembunyi sampai reveal. Semua bidder
posting deposit seragam, jadi ukuran deposit tidak membocorkan ukuran bid.
Finalize mengisi tranche dari harga tertinggi, tier marginal berbagi pro rata,
semua pemenang bayar satu uniform clearing price. Loser dan excess direfund,
tidak reveal atau reveal invalid kena slash, di bawah soft cap lelang batal
dan deposit kembali.

Track Flap meminta aplikasi privacy di ekosistem Flap. Uniform Launch Flap
adalah batch auction publik dan MintLauncher contoh resmi adalah fixed price
raise. SealedLaunch mengisi bentuk yang hilang, price discovery dengan bid
tersembunyi, di jalur Pool Launch Portal asli.

## Bukti live

- BSC testnet chain 97 lewat Flap Portal asli.
- Factory 0x4809F07F5A704fF2e59Ae948Ea05Ac5473BBB11D, deploy tx
  0x3b10f074d486b831733d8153c6c71160c21314ff6c93f94d364de8d30b95db20.
- Dua launcher dibuat Portal, commit dan reveal live di keduanya.
- L1 0x9b5b74165049A5e675130E57712b4653a0d6A0E7 selesai penuh, finalize soft
  cap cancel, klaim refund 0,001 tBNB utuh, fase Cancelled, saldo nol.
- 11 dari 11 test lokal lulus, diverifikasi ulang 18 Des 2026.
- Wallet burn yang sama jadi creator sekaligus satu satunya bidder demo, jadi
  ini bukti mekanik live, bukan bukti pasar multi bidder.

## Limit jujur, risiko utama

Launch token sukses BELUM terbukti. Simulasi finalize di L2
0x30A8C03233B1fDA79FeB26C25Cd00D59C69FcEf9 revert di jalur Portal
launchTaxTokenV2, custom error selector 0xca4c5b2d belum teridentifikasi.
Transaksi tidak di broadcast, tidak ada token testnet, deposit 0,001 tBNB
masih tertahan di launcher L2. Jalur launch, distribusi, dan klaim token baru
terbukti lawan mock Portal lokal, dilabeli mock. Perbaikan butuh salt mined
berakhiran 7777, salt lock dibayar dari launcher, metadata CID asli, dan modal
floor creation. Bid privacy sampai reveal, bukan anonimitas. Alamat, timing,
dan bid book sesudah reveal publik. Limit ini tertulis di video, draft X, dan
draft submit, jangan dihapus.

Keputusan user yang masih dibutuhkan: perbaiki launch dulu sebelum submit,
atau submit apa adanya dengan limit jujur ini.

## Paket lengkap

- Video screen recording 38 detik, 1280x720, h264 plus aac, UI lokal diklik
  dan diisi dengan kursor terlihat dan caption Inggris, audio senyap:
  video/sealedlaunch-demo-screenrec.mp4. Slide pitch lama
  video/sealedlaunch-pitch.mp4 tidak dipakai.
- Logo baru 1024x1024, amplop tersegel emas di latar gelap, sudah dilihat
  bersih: logo.png.
- Empat images HackQuest 1280x720 dari UI asli frontend/index.html lewat
  headless Chromium, sudah dilihat satu satu: images/sealedlaunch-1-hero.png
  hero dan cara kerja, images/sealedlaunch-2-simulation.png simulasi alokasi
  sesudah Run simulation diklik dengan clearing price dan refund,
  images/sealedlaunch-3-bid.png form bid launcher L2 terisi,
  images/sealedlaunch-4-limits.png batas jujur dan tabel bid tersegel.
  Catatan, salt di image 3 adalah salt demo hasil generate halaman, bukan
  kunci wallet.
- Website lokal frontend/index.html satu file, nol referensi lokal, nol URL
  eksternal. URL publik masih placeholder sesudah approval.
- Codebase siap push, manifest di CODEBASE-MANIFEST.md, secret scan nol
  temuan 18 Des 2026. Keputusan tersisa sebelum push, scripts/deploy-live.js
  mereferensikan path file key di luar repo, ikut push atau dikeluarkan.
  TESTNET-DEPLOYMENT.json berisi salt bid demo yang sudah reveal, bukan
  private key, sadari sebelum push publik.
- Draft submit SUBMISSION-DRAFT-FINAL.md lengkap dengan limit menonjol.

## Draft X persis, 273 dari 280

Placeholder [link] diganti URL demo sesudah approval push dan deploy, hitungan
dicek lagi di composer sebelum posting. Gerbang izin, platform X, handle akun
utama, dan isi persis ditunjukkan ke user lalu izin eksplisit untuk posting itu.

SealedLaunch hides bids until reveal. Deposits match, winners pay a clearing price, and losers are refunded. Portal commit, reveal, and refund are proven on BSC testnet. Launch remains unproven. Built for the BNB Privacy Hackathon, Flap track. Demo: [link]

## Field HackQuest siap

Ecosystem BNB Smart Chain, Testnet, factory dan deploy tx di atas, Team Intro
ardi ketong solo builder, logo dan empat images di atas, wallet connect Wallet
HackQuest Ketong yang sama dengan QuietTill dan SealedClear, kalau tidak
langsung terkonek dibiarkan user yang konekin. Target skor 100, tanpa wallet
90. Catatan, batas entry per orang belum tertulis resmi, jadi submit track
berikutnya belum tentu diterima aturan.
