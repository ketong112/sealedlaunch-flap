# X post draft, Flap track

Status: draft only. Not posted. Posting needs the approval gate: platform and
main account handle named and matched, exact text shown, explicit permission
for that post. Links are placeholders until the codebase and demo are public.

## Main post

Public launch auctions leak intent. Every bid is visible while the window is
open, so whales react, copycats follow and snipers wait for the last block.

SealedLaunch is a sealed bid auction built as a Flap Pool Launch Launcher for
the BNB Privacy Hackathon.

Bids stay hidden until reveal. Everyone posts the same deposit, so deposit
size leaks nothing. One clearing price for all winners, refunds for losers and
excess, non reveal is slashed. The raise seeds the Flap pool and winners claim
from the reserve tranche.

Honest limit: bid privacy until reveal, not anonymity. Addresses and reveals
are public, and we say so in the README.

Code: [codebase link]
Demo: [website link]
Video: [video link]

## Optional follow up post

How it works: commit a hash of price, quantity and salt with a uniform
deposit. Reveal in the second window. Highest prices fill first, the marginal
tier shares pro rata, everyone filled pays the clearing price. Below the soft
cap the auction cancels and deposits come back.

Built on the Flap Pool Launch Portal flow: Portal.newLauncher creates the
Launcher, launchTaxTokenV2 seeds the pool, the tranche returns through the
EXPLICIT distribution for claims.
