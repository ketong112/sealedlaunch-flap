// BSC testnet (chain 97) deployment. NOT RUN: no tBNB proof exists in the
// workspace yet (see BLOCKED-TESTNET.md). The script refuses to run unless
// every guard passes, and it never prints the private key.
//
// Required env, supplied by the operator at run time only:
//   BSC_TESTNET_RPC   e.g. a public chain 97 RPC endpoint
//   DEPLOYER_KEY      burn wallet key holding tBNB, never a main wallet
// Optional:
//   FLAP_GUARDIAN     defaults to the deployer; set to Flap's Guardian when known
const { ethers } = require("ethers");
const { compileAll } = require("./compile");
const { defaultConfig, encodeConfig, E } = require("../test/harness");

const FLAP_PORTAL = "0x000042108465206185A077Edc3F3fd2b49060000"; // docs.flap.sh, chain 56 and 97

(async () => {
  const rpc = process.env.BSC_TESTNET_RPC;
  const key = process.env.DEPLOYER_KEY;
  if (!rpc || !key) {
    console.error("BLOCKED: set BSC_TESTNET_RPC and DEPLOYER_KEY (burn wallet with tBNB).");
    process.exit(2);
  }
  const provider = new ethers.JsonRpcProvider(rpc);
  const network = await provider.getNetwork();
  if (network.chainId !== 97n) {
    console.error("REFUSING: chain id is", network.chainId.toString(), "not 97. Testnet only.");
    process.exit(2);
  }
  const wallet = new ethers.Wallet(key, provider);
  const balance = await provider.getBalance(wallet.address);
  console.log("deployer", wallet.address, "balance", ethers.formatEther(balance), "tBNB");
  if (balance < E("0.05")) {
    console.error("BLOCKED: balance too low for factory deploy plus salt lock.");
    process.exit(2);
  }
  const portalCode = await provider.getCode(FLAP_PORTAL);
  if (portalCode === "0x") {
    console.error("BLOCKED: no code at Flap Portal address on this RPC. Stop and recheck docs.");
    process.exit(2);
  }

  const artifacts = compileAll();
  const factoryArt = artifacts.SealedLaunchFactory;
  const factory = await new ethers.ContractFactory(
    factoryArt.abi,
    factoryArt.bytecode,
    wallet
  ).deploy(FLAP_PORTAL, process.env.FLAP_GUARDIAN || wallet.address);
  await factory.waitForDeployment();
  console.log("SealedLaunchFactory:", await factory.getAddress());

  const portal = new ethers.Contract(
    FLAP_PORTAL,
    artifacts.IFlapPortal.abi,
    wallet
  );
  const saltFee = await portal.SALT_LOCK_FEE();
  console.log("SALT_LOCK_FEE:", ethers.formatEther(saltFee), "tBNB");
  const config = defaultConfig();
  const tx = await portal.newLauncher(
    await factory.getAddress(),
    encodeConfig(config),
    { value: saltFee }
  );
  const receipt = await tx.wait();
  console.log("newLauncher tx:", receipt.hash);
  console.log("launcher:", await factory.launchers(0));
  console.log("Next: commit, reveal, finalize from bidder wallets; record tx hashes in README.");
})().catch((err) => {
  console.error(err.message);
  process.exit(1);
});
