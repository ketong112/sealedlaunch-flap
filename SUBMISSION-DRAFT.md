# Submission draft, Flap track, BNB Privacy Hackathon

Status: draft only. Not submitted. Submission needs its own explicit approval
after the exact form content is shown. Placeholders must be replaced with real
links and testnet addresses before any claim below is used.

## Project name

SealedLaunch

## One line summary

Sealed bid commit reveal launch auction as a Flap Pool Launch Launcher, so
launch allocation price discovery happens without public bid leakage.

## Problem

Public batch auctions and bonding curve launches expose demand while the
window is open. Large bidders react to each other, copycats follow informed
wallets, and snipers take allocation in the last block. A naive sealed design
also leaks: when the deposit equals the bid value, the deposit itself reveals
each bidder maximum spend.

## Solution

SealedLaunch runs the raise inside a Flap Launcher. Bidders commit a hash of
price, quantity and salt together with a uniform deposit that is identical for
everyone, so deposit size carries no information about the bid. After the
commit window, bidders reveal. Invalid bids and non reveals forfeit a slash
share, which prices the option of walking away after seeing other reveals.
Finalize fills the tranche by price, shares the marginal tier pro rata, and
charges one uniform clearing price. The raised BNB seeds the Flap pool through
launchTaxTokenV2, the tranche returns through the EXPLICIT distribution, and
winners claim tokens plus refund while losers claim a full refund. Below the
soft cap the auction cancels with refunds.

## What is private and what is not

Private until reveal: bid price and quantity, including from the creator.
Still public, stated plainly: participation, addresses, timing and the full
bid book after reveal. Sybil bidding is priced by one locked uniform deposit
per address, not prevented. This is bid privacy for fair allocation, not
anonymity, and the README contains the full analysis including creator power
limits and the opening price arbitrage limitation.

## How it uses Flap

The factory is created for the Pool Launch Portal flow on BSC testnet chain
97. Portal.newLauncher creates each Launcher, description() follows the spec
v1 JSON shape, launchTaxTokenV2 creates the tax token and seeds the pool
with the auction raise, and the reserve
tranche is handed to the Launcher as EXPLICIT strategy for winner claims, the
same shape as the official MintLauncher example. Differences from existing
entries: Uniform Launch is a public batch auction, MintLauncher is a fixed
price raise. SealedLaunch adds hidden bids, a uniform deposit that hides bid
size, slashing for non reveal, and clearing price discovery.

## Proof status, honest

Proven locally on 18 Dec 2026: contracts compile with pinned solc, 11 tests
pass on a local EVM covering allocation math, refunds, slash, cancellation,
commitment binding, guards and description shape, and a narrated demo script
runs the full flow against a mock Portal implementing the documented Flap
behavior. Proven live on BSC testnet chain 97 the same day: the factory is
deployed, two launchers were created through the real Flap Portal, commit
and reveal ran live on both, and one launcher completed finalize at the soft
cap with a full refund claim. The same burn wallet was creator and sole demo
bidder. Not proven live: token creation through launchTaxTokenV2. Finalize
on the second launcher was simulated first and reverted inside the Portal
launch path with an unidentified custom error, so it was not broadcast and
no testnet token exists. That path needs a mined 7777 salt, the salt lock,
real metadata and creation floor capital, and until then it is proven only
against the local mock Portal, labelled as a mock. Full addresses and
transaction hashes are in README.md and TESTNET-DEPLOYMENT.json.

## Links

Codebase: [link]
Website demo: [link]
X post: [link]
Video pitch: [link]
Factory on BSC testnet: 0x4809F07F5A704fF2e59Ae948Ea05Ac5473BBB11D
Launcher example, soft cap cancel: 0x9b5b74165049A5e675130E57712b4653a0d6A0E7
Launcher example, launch attempt: 0x30A8C03233B1fDA79FeB26C25Cd00D59C69FcEf9

## Video pitch outline

1. The leak: public bids during a launch window, reaction and sniping.
2. Commit: five identical deposits and hashes on screen, nothing else visible.
3. Reveal and finalize: clearing price, marginal pro rata fills, ghost bidder
   slashed for staying silent.
4. Launch: raise becomes poolQuote, token and pool created, claims with
   refunds, contract balance back to zero.
5. Honest limits: privacy until reveal, not anonymity, sybil priced not
   prevented, testnet status stated as it is at recording time.
