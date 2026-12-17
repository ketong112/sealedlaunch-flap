# SealedLaunch

A sealed bid launch auction for the Flap track of the BNB Privacy Hackathon.
It is built as a Flap Pool Launch Launcher: the auction raises the pool quote,
then the Launcher creates the tax token through the Flap Portal and winners
claim their allocation from the reserve tranche.

Status on 18 Dec 2026: contracts, tests, local demo and frontend are done and
passing on a local EVM. BSC testnet broadcast is done: the factory and two
demo launchers are live on chain 97 through the real Flap Pool Launch Portal,
with live commit and reveal on both, and one full soft cap cancel, finalize
and refund claim cycle. The real Portal token launch itself is not proven:
finalize on the second launcher was simulated first and reverted inside the
Portal launch path, so it was not broadcast. See the testnet section below
and TESTNET-DEPLOYMENT.json. Nothing here has been posted, pushed or
submitted.

## Why this exists

Public launch allocation leaks intent. In a public batch auction every bid is
visible while the window is open, so large bidders can react to demand,
copycats can follow informed wallets, and snipers can wait for the last block.
Uniform Launch already covers the public batch auction shape on Flap, and the
official MintLauncher example covers a fixed price raise with refunds.
SealedLaunch covers the missing shape: price discovery where bids are hidden
until the reveal window, so nobody can react to anybody else.

## Mechanism

1. Create. The creator calls Portal.newLauncher with our factory and the
   auction config. The factory deploys one immutable SealedLauncher and the
   Launcher locks the token salt from its own address when the creation value
   covers the salt lock fee.
2. Commit. Every bidder posts the same fixed deposit and a hash commitment to
   bidder, price, quantity and a secret salt. One commit per address, capped
   at 128 bidders so finalize stays inside block gas.
3. Reveal. Bidders open their commitments. A bid is valid when the hash
   matches, the price is at or above reserve, and price times quantity fits
   inside the deposit. Not revealing, or revealing invalid economics, forfeits
   the slash share of the deposit. The slash prices the free option of walking
   away after seeing other reveals.
4. Finalize. Anyone can call it after the reveal window. Valid bids fill the
   tranche greedily by price. Bids tied at the marginal price share the
   remainder pro rata, so commit order gives no advantage. Everyone filled
   pays one uniform clearing price. Below the minimum raise the auction
   cancels and deposits become refundable, slash still applied.
5. Launch and claim. On success the raised BNB becomes poolQuote in
   Portal.launchTaxTokenV2. The auction tranche returns to the Launcher
   through the EXPLICIT distribution. Winners claim tokens plus their refund
   in one pull payment. Losers claim a full refund. The creator collects the
   slash pool and the unsold remainder, and unclaimed fills only after a
   30 day claim deadline, so a winner fill can never be taken early.

The creator may abort only while bids are still sealed, with full refunds and
no slash. Aborting during reveal is forbidden because early reveals would let
the creator peek and selectively kill the launch.

## Trust shift and privacy analysis

What becomes private: bid price and bid quantity during the commit window.
Nobody, including the creator, can see demand forming. Reactive bidding,
copycat allocation and last block sniping of the allocation have nothing to
react to.

What still leaks, admitted plainly:

- Participation. A commit transaction shows that an address joined. The
  deposit is uniform for everyone, which mitigates the size leak: the deposit
  reveals no upper bound tighter than the shared cap every bidder posts. The
  naive design, deposit equal to bid value, would leak each bidder maximum
  spend. This design does not.
- Timing. Commit and reveal timestamps are public. Pro rata filling at the
  marginal price removes the allocation advantage of committing early, but
  timing correlation with outside events remains possible.
- Identity linkage. Bidder addresses are public and reveals are public, so
  after reveal the full bid book is known. This is bid privacy until reveal,
  not anonymity. Funding source linkage of the deposit address is out of
  scope.
- Sybil bidding. One person can bid from several addresses. Each extra
  address locks another full uniform deposit, so splitting is priced in
  locked capital, but it is not prevented. A per person cap would need an
  identity layer this design deliberately does not add.
- Reveal griefing. The last revealer sees earlier reveals before deciding.
  The commitment cannot be changed, only withheld, and withholding costs the
  slash. Copying another bidder reveal does not work because the hash binds
  the bidder address. Both properties are covered by tests.
- Creator power. Config is immutable after creation and the creator cannot
  see bids early, cannot abort after commit closes, and cannot touch winner
  fills before the claim deadline. The creator does receive the unsold
  remainder and the marketing tax slot, which is disclosed in the config and
  the description. Opening pool price is poolQuote divided by poolToken, set
  by the creator ratio; when it differs from the clearing price the market
  will arbitrage the gap. That is a known limitation, not hidden.

Who must be trusted: the Flap Portal for token creation and pool seeding, and
the contract code itself. There is no operator, no offchain auctioneer, no
relayer and no upgrade key. Launchers are immutable, which deviates from the
beacon proxy pattern in the Flap examples and is stated in the factory code.
Mainnet enablement would still need Flap audit and inheriting their base
contracts; this entry targets the BSC testnet preview path and does not claim
mainnet enablement.

## Flap integration surface

Grounded in the public Flap docs page "Build on the Pool Launch Protocol"
read on 18 Dec 2026:

- Pool Launch Portal 0x000042108465206185A077Edc3F3fd2b49060000 on BNB Chain
  and BNB Chain Testnet, chain 97.
- Portal.newLauncher(factory, data) creates the Launcher through the factory,
  records it, reads description() and emits FlapNewLauncherCreated.
- Launcher calls launchTaxTokenV2 exactly once with exact native value
  poolQuote plus creatorBuyQuote.
- Distribution EXPLICIT with the Launcher itself as strategy, the same shape
  the MintLauncher example uses.
- description() returns the spec v1 JSON shape, v as the only number.
- lockSalt from the Launcher address, fee read from SALT_LOCK_FEE.

Known unverified points: the exact ABI of launcherDataSchema is not in the
public page text, so our schema struct mirrors the documented chainSchema
JSON shape and is marked unverified in code. Live Portal behavior on chain 97
is now partly proven, see below: newLauncher through the real Portal works
before factory enablement, while launchTaxTokenV2 from our launcher reverts
in simulation with an unidentified custom error. The local MockFlapPortal
implements only the documented behavior and is labelled a test double
everywhere, and the successful token launch flow remains mock proven only.

## Repository layout

- contracts/SealedLauncher.sol, the auction and launch logic.
- contracts/SealedLaunchFactory.sol, portal only factory, spec version lf-v1.
- contracts/interfaces/IFlapPortal.sol, documented Portal surface subset.
- contracts/mocks/, local test doubles, never for deployment.
- test/sealed-launch.test.js, 11 tests on a local EVM.
- scripts/demo.js, narrated local end to end run for the video pitch.
- scripts/deploy-testnet.js, earlier guarded chain 97 deployment draft.
- scripts/deploy-live.js, the resumable live run that produced the testnet
  addresses below, with fresh nonce handling for parallel wallet use.
- TESTNET-DEPLOYMENT.json, machine readable record of that run.
- frontend/index.html, single file demo page, no external dependencies.
  Simulation of the allocation rules plus wallet commit, reveal and claim
  against a deployed launcher. The commitment hash comes from an eth_call to
  the contract hashBid helper, so the salt stays in the page until reveal.

## Run it

Downloads were measured before installing: solc 10.9 MB, ganache 55.2 MB,
ethers 13.0 MB unpacked, pinned exact in package.json with a lockfile,
installed with install scripts disabled. The npm audit endpoint was blocked
by registry policy in this environment, so audit status is unproven; the
packages are the official ethereum, Consensys and ethers releases.

    npm install --ignore-scripts
    npm test
    npm run demo

Compile settings: solc 0.9.0, viaIR, optimizer 200 runs, evmVersion paris.
Paris is used because ganache 7.9 rejects newer default opcodes from solc
0.9; paris bytecode also runs on BSC. Launcher bytecode is about 13.9 KB and
factory about 19.1 KB, both under the contract size limit.

## Test coverage

Happy path with marginal pro rata and exact refund accounting, undersubscribed
clearing, soft cap cancel with slash, invalid reveal slash for below reserve
and over deposit, commitment binding against wrong salt and copied reveal,
phase and deposit guards, creator abort window, factory portal only guard and
schema field order, description JSON shape and salt lock ownership, commit
event carrying no price or quantity, and unclaimed fill sweep timing. Final
contract balance is asserted to reach zero in the accounting tests.

Not proven: a successful live launchTaxTokenV2 token creation through the
real Portal, gas cost of finalize at the full 128 bidder cap on BSC, tax
token transfer restrictions on claim, and the launcherDataSchema ABI against
Flap base contracts.

## BSC testnet live run, 18 Dec 2026

Run between about 02:14 and 02:21 WIB from a burn wallet on chain 97 through
RPC https://bsc-testnet.bnbchain.org. The same burn wallet was creator and
sole demo bidder, so this proves the live mechanics, not a multi bidder
market. Each demo used a uniform deposit of 0.001 tBNB and one bid of
100000 tokens at 0.000000005 tBNB per token, a bid cost of 0.0005 tBNB.
Commit windows were 150 seconds and reveal windows 240 seconds. No salt lock
was paid, because the demo salts were not mined to a token address ending in
7777 and lockSalt rejects unmined salts, so newLauncher was sent with zero
value. Total gas for the whole run was 0.0010149541 tBNB at 0.1 gwei.

Factory: 0x4809F07F5A704fF2e59Ae948Ea05Ac5473BBB11D
Portal: 0x000042108465206185A077Edc3F3fd2b49060000
Launcher L1, soft cap cancel: 0x9b5b74165049A5e675130E57712b4653a0d6A0E7
Launcher L2, launch attempt: 0x30A8C03233B1fDA79FeB26C25Cd00D59C69FcEf9

The Portal recorded both launchers against our factory, read back with
getLauncher, even though launcherFactoryMultiplier reports enabled false
with multiplier 10000. That matches the Flap docs: on BSC testnet a factory
can be tested before Flap enables it, while mainnet requires enablement.

Transactions, all status 1 when rechecked by RPC after the run:

- deploy factory 0x3b10f074d486b831733d8153c6c71160c21314ff6c93f94d364de8d30b95db20 block 149056101
- Portal.newLauncher L1 0xbcc5b9b3981bc7fb046ae2ed255dee1e0f00c2c6ae1eb8cfd6e95e50c23baf8b block 149056113
- Portal.newLauncher L2 0x3efa4bd074afc51af54c13b3e935fda990cdfb43b473d664a44230b966be3472 block 149056125
- commit L1 0x462af8cd8c9ba96af1ef816f9cc5dbab6537e5aad00a0fc08ca33f779719f9f5 block 149056130
- commit L2 0xf55ff7dee8c697b68900620b7544797ac92d04a256fc5be787ad2ecd44ab8122 block 149056141
- reveal L1 0x88f6ca23d326b52f021b3731d07daadbfd883201e7c78c11402d438f24234a03 block 149056474
- reveal L2 0xd653a630f815b6d6b530fb650e3de51278c6852a43aaf64689d622abc556cb62 block 149056495
- finalize L1 0x59e49dcaaabf2027f183dfc0ea4a56681edd745c4e17c5fbd6b9fbc665612ef1 block 149057003
- claim L1 0x273c86df53c0a453e762df7faeed02528b9e434aa6a6ab0c62accc6a4dca8ea9 block 149057019

L1 had minRaise 0.0006 tBNB above the 0.0005 bid cost, so finalize cancelled
the auction at the soft cap, clearing price read back as 0.000000005, and
claim returned the full 0.001 deposit. L1 ended in phase Cancelled with zero
balance. L2 had minRaise 0.0004 below the bid cost, so finalize would call
the real Portal launchTaxTokenV2. That finalize was simulated with eth_call
first and reverted with custom error data
0xca4c5b2d000000000000000000000000e2ba7fe4c03d0581754e7b95a90fc716041c831a,
selector 0xca4c5b2d with one address argument ending 831a, not 7777, holding
no code. The error name was not identified from the public docs error table.
It was therefore not broadcast, no token was created on testnet, and the
0.001 deposit remains in L2. A real launch still needs a mined 7777 salt,
the salt lock paid from the launcher, a real metadata CID, creation floor
capital, and factory enablement for mainnet. Until then the successful
launch, distribution and token claim path is proven only against the local
mock Portal, labelled as a mock.
