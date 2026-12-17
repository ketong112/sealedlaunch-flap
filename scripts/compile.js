// Compile all contracts with the pinned solc-js. No optimizer tricks:
// what tests run is what a reviewer reads.
const fs = require("fs");
const path = require("path");
const solc = require("solc");

const ROOT = path.join(__dirname, "..");
const FILES = [
  "contracts/interfaces/IFlapPortal.sol",
  "contracts/SealedLauncher.sol",
  "contracts/SealedLaunchFactory.sol",
  "contracts/mocks/MockFlapPortal.sol",
  "contracts/mocks/MockTaxToken.sol",
];

function compileAll() {
  const sources = {};
  for (const file of FILES) {
    sources[file] = { content: fs.readFileSync(path.join(ROOT, file), "utf8") };
  }
  const input = {
    language: "Solidity",
    sources,
    settings: {
      optimizer: { enabled: true, runs: 200 },
      viaIR: true,
      evmVersion: "paris",
      outputSelection: { "*": { "*": ["abi", "evm.bytecode.object"] } },
    },
  };
  const output = JSON.parse(
    solc.compile(JSON.stringify(input), {
      import: (p) => {
        // Resolve relative imports against the contracts tree.
        const candidates = [
          path.join(ROOT, p),
          path.join(ROOT, "contracts", p),
          path.join(ROOT, "contracts/interfaces", path.basename(p)),
          path.join(ROOT, "contracts/mocks", path.basename(p)),
        ];
        for (const c of candidates) {
          if (fs.existsSync(c)) return { contents: fs.readFileSync(c, "utf8") };
        }
        return { error: "not found: " + p };
      },
    })
  );
  const errors = (output.errors || []).filter((e) => e.severity === "error");
  if (errors.length) {
    for (const e of errors) console.error(e.formattedMessage);
    throw new Error("compile failed");
  }
  for (const w of output.errors || []) console.warn(w.formattedMessage);
  const artifacts = {};
  for (const file of Object.keys(output.contracts)) {
    for (const name of Object.keys(output.contracts[file])) {
      artifacts[name] = {
        abi: output.contracts[file][name].abi,
        bytecode: "0x" + output.contracts[file][name].evm.bytecode.object,
      };
    }
  }
  return artifacts;
}

if (require.main === module) {
  const artifacts = compileAll();
  const outDir = path.join(ROOT, "artifacts");
  fs.mkdirSync(outDir, { recursive: true });
  for (const [name, art] of Object.entries(artifacts)) {
    fs.writeFileSync(path.join(outDir, name + ".json"), JSON.stringify(art, null, 2));
    console.log(name, "bytecode bytes:", (art.bytecode.length - 2) / 2);
  }
  console.log("solc", solc.version());
}

module.exports = { compileAll };
