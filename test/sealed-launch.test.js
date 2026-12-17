const { test } = require("node:test");
const assert = require("node:assert/strict");
const { ethers } = require("ethers");
const {
  setup,
  createAuction,
  commitBid,
  defaultConfig,
  increaseTime,
  expectRevert,
  rawBalance,
  E,
} = require("./harness");

const PRICE = (n) => E(n); // wei per whole token

test("happy path: oversubscribed, marginal pro-rata, uniform clearing, refunds, launch", async () => {
  const { provider, signers, artifacts } = await setup();
  const [creator, a, b, c, d] = signers;
  const { portal, launcher } = await createAuction({ signers });

  const bids = [
    [a, PRICE("0.000004"), E(200000), "a-salt"],
    [b, PRICE("0.000003"), E(200000), "b-salt"],
    [c, PRICE("0.000002"), E(200000), "c-salt"],
    [d, PRICE("0.000002"), E(200000), "d-salt"],
  ];
  const salts = {};
  for (const [signer, price, qty, label] of bids) {
    salts[signer.address] = (await commitBid(launcher, signer, price, qty, label)).salt;
  }
  // Uniform deposit: contract holds exactly 4 x 1 BNB, bid sizes invisible.
  assert.equal(
    await rawBalance(provider, await launcher.getAddress()),
    E(4)
  );

  await increaseTime(provider, 3601);
  for (const [signer, price, qty] of bids) {
    await (await launcher.connect(signer).reveal(price, qty, salts[signer.address])).wait();
  }
  await increaseTime(provider, 3601);
  await (await launcher.finalize()).wait();

  assert.equal(await launcher.clearingPrice(), PRICE("0.000002"));
  assert.equal(await launcher.totalRaised(), E(1));
  assert.equal(await launcher.totalFilled(), E(500000));

  const tokenAddress = await launcher.token();
  assert.notEqual(tokenAddress, ethers.ZeroAddress);
  assert.equal(await portal.poolQuoteOf(tokenAddress), E(1));
  const token = new ethers.Contract(tokenAddress, artifacts.MockTaxToken.abi, creator);
  const pool = await launcher.pool();
  assert.equal(await token.balanceOf(pool), E(500000)); // poolToken seeded
  assert.equal(await token.balanceOf(await launcher.getAddress()), E(500000)); // tranche

  const expected = new Map([
    [a.address, [E(200000), E("0.6")]],
    [b.address, [E(200000), E("0.6")]],
    [c.address, [E(50000), E("0.9")]], // marginal tier pro-rata
    [d.address, [E(50000), E("0.9")]],
  ]);
  for (const [signer] of bids) {
    const [fill, refund] = expected.get(signer.address);
    const [claimTokens, claimWei] = await launcher.claimable(signer.address);
    assert.equal(claimTokens, fill);
    assert.equal(claimWei, refund);
    const before = await rawBalance(provider, signer.address);
    const receipt = await (await launcher.connect(signer).claim()).wait();
    const gas = receipt.gasUsed * receipt.gasPrice;
    const after = await rawBalance(provider, signer.address);
    assert.equal(after - before + gas, refund);
    assert.equal(await token.balanceOf(signer.address), fill);
  }
  await expectRevert(launcher.connect(a).claim(), "double claim");

  await (await launcher.creatorWithdraw()).wait();
  assert.equal(await rawBalance(provider, await launcher.getAddress()), 0n);
  assert.equal(await token.balanceOf(await launcher.getAddress()), 0n);
});

test("undersubscribed: clearing is lowest filled price, unsold tranche reclaimable", async () => {
  const { provider, signers, artifacts } = await setup();
  const [creator, a, b] = signers;
  const config = defaultConfig({ minRaise: E("0.3") });
  const { launcher } = await createAuction({ signers, config });

  const sa = (await commitBid(launcher, a, PRICE("0.000004"), E(100000), "a")).salt;
  const sb = (await commitBid(launcher, b, PRICE("0.000002"), E(100000), "b")).salt;
  await increaseTime(provider, 3601);
  await (await launcher.connect(a).reveal(PRICE("0.000004"), E(100000), sa)).wait();
  await (await launcher.connect(b).reveal(PRICE("0.000002"), E(100000), sb)).wait();
  await increaseTime(provider, 3601);
  await (await launcher.finalize()).wait();

  assert.equal(await launcher.clearingPrice(), PRICE("0.000002"));
  assert.equal(await launcher.totalRaised(), E("0.4"));
  await (await launcher.connect(a).claim()).wait();
  await (await launcher.connect(b).claim()).wait();

  const token = new ethers.Contract(await launcher.token(), artifacts.MockTaxToken.abi, creator);
  await (await launcher.creatorWithdraw()).wait();
  assert.equal(await token.balanceOf(creator.address), E(300000)); // unsold only
  assert.equal(await token.balanceOf(await launcher.getAddress()), 0n);
});

test("soft cap missed: cancel, valid refunded in full, non-revealer slashed", async () => {
  const { provider, signers } = await setup();
  const [creator, a, ghost] = signers;
  const config = defaultConfig({ minRaise: E(2) });
  const { launcher } = await createAuction({ signers, config });

  const sa = (await commitBid(launcher, a, PRICE("0.000002"), E(200000), "a")).salt;
  await commitBid(launcher, ghost, PRICE("0.000002"), E(200000), "ghost");
  await increaseTime(provider, 3601);
  await (await launcher.connect(a).reveal(PRICE("0.000002"), E(200000), sa)).wait();
  await increaseTime(provider, 3601);
  await (await launcher.finalize()).wait();

  assert.equal(await launcher.phase(), 3n); // Cancelled
  assert.equal(await launcher.token(), ethers.ZeroAddress);
  const [, refundA] = await launcher.claimable(a.address);
  const [, refundGhost] = await launcher.claimable(ghost.address);
  assert.equal(refundA, E(1));
  assert.equal(refundGhost, E("0.9")); // 10 percent slash
  await (await launcher.connect(a).claim()).wait();
  await (await launcher.connect(ghost).claim()).wait();
  const before = await rawBalance(provider, creator.address);
  const receipt = await (await launcher.creatorWithdraw()).wait();
  const after = await rawBalance(provider, creator.address);
  assert.equal(after - before + receipt.gasUsed * receipt.gasPrice, E("0.1"));
  assert.equal(await rawBalance(provider, await launcher.getAddress()), 0n);
});

test("invalid reveals are slashed: below reserve and over deposit", async () => {
  const { provider, signers } = await setup();
  const [, a, low, over] = signers;
  const { launcher } = await createAuction({ signers });

  const sa = (await commitBid(launcher, a, PRICE("0.000002"), E(400000), "a")).salt;
  const sLow = (await commitBid(launcher, low, PRICE("0.0000005"), E(100000), "low")).salt;
  const sOver = (await commitBid(launcher, over, PRICE("0.000004"), E(400000), "over")).salt;
  await increaseTime(provider, 3601);
  await (await launcher.connect(a).reveal(PRICE("0.000002"), E(400000), sa)).wait();
  await (await launcher.connect(low).reveal(PRICE("0.0000005"), E(100000), sLow)).wait();
  await (await launcher.connect(over).reveal(PRICE("0.000004"), E(400000), sOver)).wait();
  assert.equal((await launcher.bids(low.address)).valid, false);
  assert.equal((await launcher.bids(over.address)).valid, false);
  await increaseTime(provider, 3601);
  await (await launcher.finalize()).wait();

  assert.equal(await launcher.phase(), 2n); // Finalized, a alone raises 0.8
  for (const signer of [low, over]) {
    const [tokens, refund] = await launcher.claimable(signer.address);
    assert.equal(tokens, 0n);
    assert.equal(refund, E("0.9"));
  }
});

test("commitment binds bidder: wrong salt and copied reveal revert, retry works", async () => {
  const { provider, signers } = await setup();
  const [, a, copycat] = signers;
  const { launcher } = await createAuction({ signers });

  const price = PRICE("0.000002");
  const qty = E(400000);
  const sa = (await commitBid(launcher, a, price, qty, "real-salt")).salt;
  await commitBid(launcher, copycat, price, qty, "copycat-salt");
  await increaseTime(provider, 3601);
  await expectRevert(
    launcher.connect(a).reveal(price, qty, ethers.id("wrong")),
    "wrong salt"
  );
  // Copycat knows a's price, quantity and salt after a reveals, but the hash
  // binds a's address, so the copied opening cannot open copycat's commit.
  await (await launcher.connect(a).reveal(price, qty, sa)).wait();
  await expectRevert(
    launcher.connect(copycat).reveal(price, qty, sa),
    "copied reveal"
  );
});

test("phase and deposit guards", async () => {
  const { provider, signers } = await setup();
  const [, a, b] = signers;
  const { launcher } = await createAuction({ signers });
  const commitment = await launcher.hashBid(a.address, PRICE("0.000002"), E(1000), ethers.id("x"));

  await expectRevert(launcher.connect(a).commit(commitment, { value: E("0.5") }), "wrong deposit");
  await (await launcher.connect(a).commit(commitment, { value: E(1) })).wait();
  await expectRevert(launcher.connect(a).commit(commitment, { value: E(1) }), "double commit");
  await expectRevert(
    launcher.connect(a).reveal(PRICE("0.000002"), E(1000), ethers.id("x")),
    "reveal during commit"
  );
  await expectRevert(launcher.claim(), "claim before finalize");
  await increaseTime(provider, 3601);
  const cb = await launcher.hashBid(b.address, PRICE("0.000002"), E(1000), ethers.id("y"));
  await expectRevert(launcher.connect(b).commit(cb, { value: E(1) }), "commit after deadline");
  await expectRevert(launcher.finalize(), "finalize during reveal");
});

test("creator abort only while sealed, full refunds, no slash", async () => {
  const { provider, signers } = await setup();
  const [creator, a] = signers;
  const { launcher } = await createAuction({ signers });
  await commitBid(launcher, a, PRICE("0.000002"), E(100000), "a");
  await expectRevert(launcher.connect(a).cancelByCreator(), "non-creator cancel");
  await (await launcher.cancelByCreator()).wait();
  const [, refund] = await launcher.claimable(a.address);
  assert.equal(refund, E(1));
  await (await launcher.connect(a).claim()).wait();
  assert.equal(await rawBalance(provider, await launcher.getAddress()), 0n);

  const second = await createAuction({ signers });
  await increaseTime(provider, 3601); // commit window over
  await expectRevert(second.launcher.cancelByCreator(), "cancel after commit window");
  assert.equal(creator.address, signers[0].address);
});

test("factory is portal-only, spec version, schema order, immutable launchers", async () => {
  const { signers } = await setup();
  const [creator, other] = signers;
  const { factory, launcher, config } = await createAuction({ signers });
  assert.equal(await factory.factorySpecVersion(), "lf-v1");
  const schema = await factory.launcherDataSchema();
  assert.deepEqual(
    schema.fields.map((f) => f.name),
    Object.keys(config)
  );
  await expectRevert(
    factory.connect(other).newLauncher(other.address, "0x"),
    "direct factory call"
  );
  await expectRevert(
    factory.connect(other).upgradeVaultImplementation(other.address),
    "non-guardian upgrade"
  );
  await expectRevert(factory.upgradeVaultImplementation(other.address), "guardian upgrade reverts");
  assert.equal(await factory.launcherCount(), 1n);
  assert.equal(await launcher.creator(), creator.address);
});

test("description JSON follows Flap spec v1 shape; salt locked by launcher", async () => {
  const { signers } = await setup();
  const { portal, launcher, config } = await createAuction({ signers });
  const description = JSON.parse(await launcher.description());
  assert.deepEqual(Object.keys(description), [
    "v", "name", "symbol", "quoteToken", "targetRaise", "poolTokenRatio",
    "titleZh", "titleEn", "summaryZh", "summaryEn",
  ]);
  assert.equal(description.v, 1);
  assert.equal(description.name, config.name);
  assert.equal(description.targetRaise, config.minRaise.toString());
  assert.equal(description.poolTokenRatio, E("0.5").toString());
  for (const key of Object.keys(description)) {
    if (key !== "v") assert.equal(typeof description[key], "string", key);
  }
  assert.equal(await portal.saltLocker(config.salt), await launcher.getAddress());
  const record = await portal.getLauncher(await launcher.getAddress());
  assert.notEqual(record.launcherFactory, ethers.ZeroAddress);
});

test("privacy surface: commit event carries no price or quantity", async () => {
  const { artifacts } = await setup();
  const committed = artifacts.SealedLauncher.abi.find(
    (x) => x.type === "event" && x.name === "Committed"
  );
  assert.deepEqual(
    committed.inputs.map((i) => i.name),
    ["bidder", "commitment"]
  );
});

test("unclaimed fills sweep to creator only after claim deadline", async () => {
  const { provider, signers, artifacts } = await setup();
  const [creator, a] = signers;
  const { launcher } = await createAuction({ signers });
  const sa = (await commitBid(launcher, a, PRICE("0.000002"), E(400000), "a")).salt;
  await increaseTime(provider, 3601);
  await (await launcher.connect(a).reveal(PRICE("0.000002"), E(400000), sa)).wait();
  await increaseTime(provider, 3601);
  await (await launcher.finalize()).wait();

  const token = new ethers.Contract(await launcher.token(), artifacts.MockTaxToken.abi, creator);
  await (await launcher.creatorWithdraw()).wait();
  // Only the never-sold 100,000 moves early; a's 400,000 fill stays reserved.
  assert.equal(await token.balanceOf(creator.address), E(100000));
  assert.equal(await token.balanceOf(await launcher.getAddress()), E(400000));
  await increaseTime(provider, 31 * 24 * 3600);
  await (await launcher.creatorWithdraw()).wait();
  assert.equal(await token.balanceOf(await launcher.getAddress()), 0n);
});
