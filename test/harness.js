// Shared local-EVM harness: ganache in-process, ethers v6, pinned solc.
// No network, no keys with value, no testnet. Accounts are ganache defaults.
const ganache = require("ganache");
const { ethers } = require("ethers");
const { compileAll } = require("../scripts/compile");

let artifacts = null;

async function setup() {
  if (!artifacts) artifacts = compileAll();
  const provider = new ethers.BrowserProvider(
    ganache.provider({ logging: { quiet: true }, chain: { chainId: 97 } })
  );
  const signers = [];
  for (let i = 0; i < 10; i++) signers.push(await provider.getSigner(i));
  return { provider, signers, artifacts };
}

async function deploy(signer, name, args = [], value = 0n) {
  const art = artifacts[name];
  const factory = new ethers.ContractFactory(art.abi, art.bytecode, signer);
  const contract = await factory.deploy(...args, { value });
  await contract.waitForDeployment();
  return contract;
}

const E = (n) => ethers.parseEther(String(n));

// Default auction: supply 1,000,000, half to pool, half (500,000) sold here.
// Uniform deposit 1 BNB caps every bid; reserve 0.000001 BNB per token, so a
// full deposit can bid for up to 1,000,000 tokens at reserve.
function defaultConfig(overrides = {}) {
  return {
    name: "Sealed Demo",
    symbol: "SEAL",
    meta: "bafy-demo-metadata-cid",
    salt: ethers.id("sealed-launch-demo-salt"),
    totalSupply: E(1000000),
    poolToken: E(500000),
    depositAmount: E(1),
    reservePrice: E("0.000001"),
    minRaise: E("0.5"),
    commitDuration: 3600n,
    revealDuration: 3600n,
    slashBps: 1000n, // 10 percent
    buyTaxRate: 300n,
    sellTaxRate: 300n,
    taxDuration: 2592000n,
    antiFarmerDuration: 86400n,
    marketingBps: 8000n,
    ...overrides,
  };
}

const CONFIG_TYPES = [
  "tuple(string name,string symbol,string meta,bytes32 salt,uint256 totalSupply,uint256 poolToken,uint256 depositAmount,uint256 reservePrice,uint256 minRaise,uint256 commitDuration,uint256 revealDuration,uint16 slashBps,uint16 buyTaxRate,uint16 sellTaxRate,uint32 taxDuration,uint32 antiFarmerDuration,uint16 marketingBps)",
];

function encodeConfig(config) {
  return ethers.AbiCoder.defaultAbiCoder().encode(CONFIG_TYPES, [config]);
}

// Deploy portal + factory, create one launcher through the portal exactly as
// the Flap docs describe. Creator pays the 0.01 salt lock fee by default.
async function createAuction({ signers, config = defaultConfig(), saltFee = E("0.01") }) {
  const [creator] = signers;
  const portal = await deploy(creator, "MockFlapPortal");
  const factory = await deploy(creator, "SealedLaunchFactory", [
    await portal.getAddress(),
    creator.address,
  ]);
  const tx = await portal
    .connect(creator)
    .newLauncher(await factory.getAddress(), encodeConfig(config), { value: saltFee });
  const receipt = await tx.wait();
  const launcherAddress = await factory.launchers(0);
  const launcher = new ethers.Contract(
    launcherAddress,
    artifacts.SealedLauncher.abi,
    creator
  );
  return { portal, factory, launcher, receipt, config };
}

async function commitBid(launcher, signer, price, quantity, saltLabel) {
  const salt = ethers.id(saltLabel);
  const commitment = await launcher.hashBid(signer.address, price, quantity, salt);
  const deposit = (await launcher.config()).depositAmount;
  const tx = await launcher.connect(signer).commit(commitment, { value: deposit });
  await tx.wait();
  return { salt, commitment };
}

async function increaseTime(provider, seconds) {
  await provider.send("evm_increaseTime", [seconds]);
  await provider.send("evm_mine", []);
}

// ethers BrowserProvider can serve a stale cached balance against ganache;
// raw eth_getBalance is the ground truth for accounting assertions.
async function rawBalance(provider, address) {
  return BigInt(await provider.send("eth_getBalance", [address, "latest"]));
}

async function expectRevert(promise, label) {
  try {
    const tx = await promise;
    if (tx && tx.wait) await tx.wait();
  } catch (err) {
    return err;
  }
  throw new Error("expected revert: " + label);
}

module.exports = {
  setup,
  deploy,
  createAuction,
  commitBid,
  defaultConfig,
  encodeConfig,
  increaseTime,
  expectRevert,
  rawBalance,
  E,
};
