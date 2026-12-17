#!/usr/bin/env python3
"""Render SealedLaunch pitch video from PIL slides + ffmpeg.

Slide deck only. This is NOT a screen recording and must not be described
as one. All numbers come from README.md / TESTNET-DEPLOYMENT.json.
Output: video/sealedlaunch-pitch.mp4 (1280x720, h264 + aac silent track).
"""
import os
import subprocess
import textwrap

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "video")
SLIDE_DIR = os.path.join(OUT_DIR, "slides")
W, H = 1280, 720
BG = (13, 17, 23)
FG = (230, 237, 243)
ACCENT = (240, 185, 11)   # BNB-ish yellow
MUTED = (139, 148, 158)
RED = (248, 81, 73)
GREEN = (63, 185, 80)
FONT_DIR = "/usr/share/fonts/truetype/dejavu"
BOLD = os.path.join(FONT_DIR, "DejaVuSans-Bold.ttf")
REG = os.path.join(FONT_DIR, "DejaVuSans.ttf")
MONO = os.path.join(FONT_DIR, "DejaVuSansMono.ttf")

# (seconds, kicker, title, [(text, color, mono)], footer)
SLIDES = [
    (8, "BNB PRIVACY HACKATHON - FLAP TRACK", "SealedLaunch",
     [("Sealed-bid commit-reveal launch auction", FG, False),
      ("built as a Flap Pool Launch Launcher.", FG, False),
      ("", FG, False),
      ("Bids stay hidden until reveal.", ACCENT, False),
      ("Slide pitch, not a screen recording.", MUTED, False)],
     "BSC testnet chain 97 - 18 Dec 2026"),
    (9, "THE PROBLEM", "Public launches leak intent",
     [("Every bid is visible while the window is open.", FG, False),
      ("Whales react to demand. Copycats follow informed wallets.", FG, False),
      ("Snipers wait for the last block.", FG, False),
      ("", FG, False),
      ("Naive sealed design leaks too: deposit = bid value", RED, False),
      ("reveals each bidder's maximum spend.", RED, False)],
     "Uniform Launch = public batch. MintLauncher = fixed price."),
    (10, "MECHANISM 1/2", "Commit, then reveal",
     [("Commit: hash of bidder + price + quantity + salt,", FG, False),
      ("plus the SAME uniform deposit from everyone.", ACCENT, False),
      ("Deposit size leaks nothing about bid size.", FG, False),
      ("", FG, False),
      ("Reveal: hash must match, price at or above reserve,", FG, False),
      ("price x quantity must fit inside the deposit.", FG, False),
      ("No reveal or invalid reveal = slash share forfeited.", RED, False)],
     "One commit per address, capped at 128 bidders."),
    (10, "MECHANISM 2/2", "Uniform clearing, pro-rata margin",
     [("Finalize: anyone can call after reveal window.", FG, False),
      ("Highest prices fill first. Bids tied at the marginal", FG, False),
      ("price share the remainder pro-rata. Commit order", FG, False),
      ("gives no advantage.", FG, False),
      ("", FG, False),
      ("Everyone filled pays ONE uniform clearing price.", ACCENT, False),
      ("Below soft cap: auction cancels, deposits refundable.", FG, False)],
     "Creator abort only while bids are still sealed."),
    (10, "PROVEN ON BSC TESTNET", "Real Flap Portal, chain 97",
     [("Factory 0x4809F07F...BBB11D deployed.", FG, True),
      ("Portal.newLauncher created L1 and L2 launchers.", FG, False),
      ("Live commit + reveal on both launchers.", FG, False),
      ("L1: soft-cap cancel, finalize, full 0.001 tBNB", GREEN, False),
      ("refund claimed. L1 ended Cancelled, zero balance.", GREEN, False),
      ("11/11 local tests pass (allocation, slash, refunds,", FG, False),
      ("commitment binding, guards, description shape).", FG, False)],
     "Same burn wallet was creator and sole demo bidder."),
    (10, "HONEST LIMIT - READ THIS", "Token launch NOT proven",
     [("Successful launch token: NOT proven.", RED, False),
      ("Finalize on L2 was simulated first and REVERTED", RED, False),
      ("inside the Portal launch path (launchTaxTokenV2,", RED, False),
      ("custom error selector 0xca4c5b2d). Not broadcast.", RED, False),
      ("No testnet token exists. 0.001 tBNB deposit is", FG, False),
      ("still held in launcher L2.", FG, False),
      ("Launch path proven only vs local mock Portal.", MUTED, False)],
     "Still needs mined 7777 salt, salt lock, real metadata, floor capital."),
    (8, "PRIVACY, STATED PLAINLY", "Bid privacy, not anonymity",
     [("Private until reveal: bid price and quantity,", FG, False),
      ("including from the creator.", FG, False),
      ("Public: participation, addresses, timing,", FG, False),
      ("and the full bid book after reveal.", FG, False),
      ("Sybil bidding is priced by locked deposits,", FG, False),
      ("not prevented. No operator, no upgrade key.", FG, False)],
     "SealedLaunch - code, demo and proof in README.md"),
]


def render_slide(idx, kicker, title, lines, footer):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 10], fill=ACCENT)
    d.text((80, 64), kicker, font=ImageFont.truetype(BOLD, 26), fill=ACCENT)
    # wrap title if needed
    tfont = ImageFont.truetype(BOLD, 62)
    y = 112
    for part in textwrap.wrap(title, width=30):
        d.text((80, y), part, font=tfont, fill=FG)
        y += 76
    y += 18
    for text, color, mono in lines:
        if not text:
            y += 22
            continue
        font = ImageFont.truetype(MONO if mono else REG, 34)
        d.text((80, y), text, font=font, fill=color)
        y += 50
    d.line([(80, H - 92), (W - 80, H - 92)], fill=(48, 54, 61), width=2)
    d.text((80, H - 72), footer, font=ImageFont.truetype(REG, 24), fill=MUTED)
    d.text((W - 170, H - 72), f"{idx + 1} / {len(SLIDES)}",
           font=ImageFont.truetype(REG, 24), fill=MUTED)
    path = os.path.join(SLIDE_DIR, f"slide-{idx:02d}.png")
    img.save(path)
    return path


def main():
    os.makedirs(SLIDE_DIR, exist_ok=True)
    paths = [render_slide(i, s[1], s[2], s[3], s[4]) for i, s in enumerate(SLIDES)]
    total = sum(s[0] for s in SLIDES)
    concat = os.path.join(SLIDE_DIR, "concat.txt")
    with open(concat, "w") as f:
        for s, p in zip(SLIDES, paths):
            f.write(f"file '{p}'\nduration {s[0]}\n")
        f.write(f"file '{paths[-1]}'\n")
    out = os.path.join(OUT_DIR, "sealedlaunch-pitch.mp4")
    cmd = [
        "ffmpeg", "-y",
        "-f", "concat", "-safe", "0", "-i", concat,
        "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
        "-vf", "fps=30,format=yuv420p",
        "-c:v", "libx264", "-preset", "medium", "-crf", "20",
        "-c:a", "aac", "-b:a", "128k",
        "-t", str(total), "-movflags", "+faststart", out,
    ]
    subprocess.run(cmd, check=True)
    print(f"wrote {out} ({total}s, {len(SLIDES)} slides)")


if __name__ == "__main__":
    main()
