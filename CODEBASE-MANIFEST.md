# Codebase manifest, siap push tapi BELUM push

Status 18 Des 2026: disiapkan lokal saja. Tidak ada push, tidak ada repo
publik, tidak ada posting. Push butuh izin eksplisit user.

## Isi repo yang akan ikut

- `contracts/SealedLauncher.sol`, `contracts/SealedLaunchFactory.sol`,
  `contracts/interfaces/IFlapPortal.sol`, `contracts/mocks/` (test double,
  bukan buat deploy).
- `test/sealed-launch.test.js`, `test/harness.js` (11 test).
- `scripts/compile.js`, `scripts/demo.js`, `scripts/deploy-testnet.js`,
  `scripts/render-video.py`.
- `scripts/deploy-live.js` PERLU KEPUTUSAN: script ini mereferensikan file
  key burn wallet di luar folder flap (`../tbnb/burn-key.json`). Nilainya
  tidak ada di repo dan tidak dicetak, tapi path-nya kelihatan. Pilihan:
  ikut push apa adanya, atau keluarkan dari repo publik. Belum diputuskan.
- `frontend/index.html` satu file, tanpa dependensi eksternal.
- `README.md`, `TESTNET-DEPLOYMENT.json`, `BLOCKED-TESTNET.md` (sejarah),
  `WEBSITE.md`, `CODEBASE-MANIFEST.md`, `APPROVAL.md`,
  `X-DRAFT-FINAL.md`, `SUBMISSION-DRAFT-FINAL.md`.
- `video/sealedlaunch-pitch.mp4` (954 KB, slide pitch, bukan screen
  recording).
- `package.json`, `package-lock.json` (ethers 6.17.0, ganache 7.9.2,
  solc 0.9.0, pinned exact).

Catatan `TESTNET-DEPLOYMENT.json`: berisi alamat, hash tx, salt token dan
salt bid demo yang sudah reveal di testnet. Bukan private key. Tetap sadari
isinya sebelum push publik.

## Yang dikecualikan .gitignore

- `node_modules/` (364 MB, wajib kecualikan).
- `artifacts/` (hasil compile, bisa dibuat ulang).
- `.env`, `.env.*` kecuali `.env.example`, `*.key`, `*.pem`,
  `burn-key.json`.
- `video/slides/`, `video/frame-*.png` (bahan render, bisa dibuat ulang
  dari `scripts/render-video.py`).

## Secret scan 18 Des 2026

Scan lokal di luar `node_modules`, nilai tidak pernah dicetak. Pola:
assignment private key, mnemonic atau seed phrase, api key atau token,
blok PEM private key, file `.env`, file `*.key` atau `*.pem`.
Hasil: nol temuan. File key burn wallet ada di luar folder flap dan tidak
dibaca dalam scan ini.

## Install, test, demo

    npm install --ignore-scripts
    npm test
    npm run demo

`npm test` terverifikasi ulang 18 Des 2026: 11 pass, 0 fail, durasi
175 detik. Ada warning ganache uWS tidak kompatibel dengan Node di mesin
ini, fallback ke implementasi NodeJS, test tetap jalan. Detail mekanisme,
bukti testnet, dan limit ada di README.md. Limit utama: launch token sukses
lewat Portal asli BELUM terbukti, simulasi finalize revert di jalur Portal.

Video dirender ulang dengan:

    python3 scripts/render-video.py
