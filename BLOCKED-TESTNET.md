# BLOCKED: BSC testnet broadcast

Superseded on 18 Dec 2026: tBNB arrived in a workspace burn wallet and the
live run completed. Factory, two Portal created launchers, live commit and
reveal, and one soft cap cancel with refund claim are recorded in README.md
and TESTNET-DEPLOYMENT.json. Only the real Portal token launch remains
unproven, for the simulation revert documented there. The text below is the
earlier blocked state, kept as history.

Date: 18 Dec 2026.

What is blocked: deploying SealedLaunchFactory to BSC testnet chain 97 and
running one auction through the real Flap Pool Launch Portal at
0x000042108465206185A077Edc3F3fd2b49060000.

Why: the task allowed testnet deployment only if tBNB was already available
in a workspace burn wallet. The proof file
~/workspace/bnb-privacy-redo/tbnb/TBNB-PROOF.md does not exist and the tbnb
directory does not exist, so no funded burn wallet is proven. Free only rules
also forbid mainnet funds, and the bedah document records that the official
faucet requires a small mainnet BNB balance, so claiming tBNB is not proven
free either.

What was done instead: full local proof. Contracts compile, 11 tests pass on
a local EVM against a mock Portal that implements the documented Flap
behavior, the demo script runs the whole flow, and the frontend simulation
matches the contract rules. scripts/deploy-testnet.js is written and guarded:
it refuses any chain other than 97, refuses low balance, refuses when no code
exists at the Portal address, and never prints the key. Running it without
environment variables exits blocked, which was verified.

Unblock condition: a burn wallet with tBNB on chain 97, proven by a balance
check, with the key supplied at run time only. Then run
scripts/deploy-testnet.js, record factory address, launcher address and
transaction hashes in README.md, and run one commit, reveal, finalize, claim
cycle with separate bidder wallets before claiming testnet proof anywhere.
