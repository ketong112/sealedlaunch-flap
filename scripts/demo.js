// Local end-to-end demo on an in-process EVM (ganache, chain id 97 shape).
// No network, no real keys, no tBNB. This is the exact flow the video pitch
// walks through; on BSC testnet the same calls go to the real Flap Portal
// at 0x000042108465206185A077Edc3F3fd2b49060000 once tBNB is available.
const { ethers } = require("ethers");
const {
  setup,
  createAuction,
  commitBid,
  increaseTime,
  rawBalance,
  E,
} = require("../test/harness");

const fmt = (wei) => ethers.formatEther(wei);

(async () => {
  const { provider, signers, artifacts } = await setup();
  const [creator, a, b, c, d, ghost] = signers;
  console.log("SealedLaunch demo, local EVM, mock Flap Portal");
  console.log("creator", creator.address);

  const { portal, launcher } = await createAuction({ signers });
  console.log("launcher created through Portal:", await launcher.getAddress());
  console.log("description:", await launcher.description());
  console.log(
    "salt locked by launcher:",
    (await portal.saltLocker((await launcher.config()).salt)) ===
      (await launcher.getAddress())
  );

  const plan = [
    ["A", a, "0.000004", 200000],
    ["B", b, "0.000003", 200000],
    ["C", c, "0.000002", 200000],
    ["D", d, "0.000002", 200000],
    ["ghost (never reveals)", ghost, "0.000005", 100000],
  ];
  const salts = {};
  console.log("\nCOMMIT phase: everyone posts the same 1 BNB deposit and a hash.");
  console.log("On chain you see addresses and hashes only. No price, no quantity.");
  for (const [label, signer, price, qty] of plan) {
    salts[signer.address] = (
      await commitBid(launcher, signer, E(price), E(qty), label + "-salt")
    ).salt;
    console.log(" ", label, "committed");
  }
  console.log("contract balance:", fmt(await rawBalance(provider, await launcher.getAddress())), "BNB = 5 uniform deposits");

  await increaseTime(provider, 3601);
  console.log("\nREVEAL phase: bids open. Ghost stays silent and will be slashed 10%.");
  for (const [label, signer, price, qty] of plan.slice(0, 4)) {
    await (await launcher.connect(signer).reveal(E(price), E(qty), salts[signer.address])).wait();
    console.log(" ", label, "revealed price", price, "qty", qty);
  }

  await increaseTime(provider, 3601);
  console.log("\nFINALIZE: anyone can call it. Clearing price, fills, launch.");
  await (await launcher.finalize()).wait();
  console.log("clearing price:", fmt(await launcher.clearingPrice()), "BNB per token");
  console.log("total raised:", fmt(await launcher.totalRaised()), "BNB, becomes poolQuote");
  console.log("token:", await launcher.token(), "pool:", await launcher.pool());
  console.log("slash pool:", fmt(await launcher.slashPool()), "BNB");

  const token = new ethers.Contract(await launcher.token(), artifacts.MockTaxToken.abi, creator);
  console.log("\nCLAIMS: tokens plus refund in one pull payment.");
  for (const [label, signer] of plan) {
    const [tokens, refund] = await launcher.claimable(signer.address);
    await (await launcher.connect(signer).claim()).wait();
    console.log(
      " ", label, "claimed", fmt(tokens), "SEAL, refund", fmt(refund), "BNB,",
      "wallet token balance", fmt(await token.balanceOf(signer.address))
    );
  }
  await (await launcher.creatorWithdraw()).wait();
  console.log("\ncreator collected slash; contract BNB balance:",
    fmt(await rawBalance(provider, await launcher.getAddress())));
  console.log("pool holds", fmt(await token.balanceOf(await launcher.pool())), "SEAL seeded by the raise");
  console.log("\nDone. Testnet broadcast is BLOCKED until tBNB exists; see BLOCKED-TESTNET.md");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
