# Website SealedLaunch

Status: lokal saja, belum deploy. URL publik: [sesudah approval]

## File deploy

Satu file saja: `frontend/index.html`. Cek 18 Des 2026: tidak ada referensi
lokal (`src=`/`href=` kosong), tidak ada URL eksternal, tidak ada CDN, font,
atau gambar. Semua CSS dan JS inline. Wallet lewat `window.ethereum` bawaan
browser user. Jadi deploy cukup upload file itu apa adanya ke static host
mana pun, tanpa build step.

Isi halaman: penjelasan mekanisme, simulasi alokasi lokal (aturan sama dengan
kontrak), dan panel wallet untuk commit, reveal, claim, baca state launcher
di BSC testnet chain 97. Hash komitmen dihitung lewat eth_call ke helper
`hashBid` kontrak, salt tidak keluar halaman sampai reveal.

Limit jujur di halaman sudah tertulis: bid privacy sampai reveal, bukan
anonimitas. Launch token sukses belum terbukti, halaman tidak mengklaim itu.

## Jalan lokal

    cd frontend
    python3 -m http.server 8000
    # buka http://localhost:8000

Atau buka `frontend/index.html` langsung sebagai file. Simulasi jalan tanpa
wallet. Panel wallet butuh browser wallet di chain 97 dan alamat launcher
yang sudah deploy, misalnya L1 soft cap cancel
0x9b5b74165049A5e675130E57712b4653a0d6A0E7 untuk baca state.

## Deploy nanti, sesudah approval

1. Upload `frontend/index.html` ke static host pilihan user.
2. URL hasil: [sesudah approval]
3. URL itu baru dimasukkan ke X-DRAFT-FINAL.md dan
   SUBMISSION-DRAFT-FINAL.md mengganti placeholder [SESUDAH APPROVAL].
4. Jangan deploy sebelum izin eksplisit user untuk deploy itu.
