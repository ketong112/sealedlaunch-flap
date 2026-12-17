// SPDX-License-Identifier: MIT
pragma solidity >=0.8.24;

/// @title Flap Pool Launch Portal interface (documented subset)
/// @notice Types and functions copied from the public Flap developer docs
///         "Build on the Pool Launch Protocol" (docs.flap.sh), read 18 Dec 2026.
///         The Pool Launch Portal is 0x000042108465206185A077Edc3F3fd2b49060000
///         on BNB Chain and BNB Chain Testnet (chain 97) per those docs.
///         Only the surface SealedLaunch uses is declared here. The exact ABI of
///         LauncherDataSchema is NOT in the public page text we read, so the
///         schema struct below mirrors the documented chainSchema JSON shape
///         and is marked UNVERIFIED against Flap's base contracts.

enum FeeSlotType {
    NONE,
    DEFLATION,
    LP_BPS,
    MARKETING,
    VAULT,
    DIVIDEND
}

struct FeeConfig {
    FeeSlotType feeType;
    uint16 bps;
    bytes configData;
}

struct CreateTaxTokenParams {
    string name;
    string symbol;
    string meta; // metadata CID
    uint256 totalSupply; // 100 to 10^15 tokens, 18 decimals
    bytes32 salt; // token address must end in 7777
    address quoteToken; // address(0) = native
    uint8 dexId; // 0
    uint256 poolQuote; // quote put into the pool, > 0
    uint256 poolToken; // tokens put into the pool, > 0, <= totalSupply
    uint16 buyTaxRate; // bps, at most 1000
    uint16 sellTaxRate; // bps, at most 1000
    uint32 taxDuration; // seconds
    uint32 antiFarmerDuration; // seconds
    FeeConfig[] feeConfigs; // active slots must sum to 10000 bps
    uint8 antiSniperMode; // must be 0
    uint32 exemptWindow; // pass 0
    address[] exemptAddrs; // pass []
    uint256 creatorBuyQuote; // 0 = none
    bytes32 extensionID;
    bytes extensionData;
    address commissionReceiver; // address(0) = none
}

enum DistributionTarget {
    NONE,
    EXPLICIT,
    VAULT
}

struct Distribution {
    DistributionTarget target;
    address strategy; // EXPLICIT only
    uint128 amount; // totalSupply - poolToken
    bytes configData;
}

struct CreatorBuyParams {
    uint256 minOutputAmount;
    bytes permitData;
}

struct LauncherRecord {
    address launcherFactory;
}

/// @notice UNVERIFIED ABI: mirrors the documented chainSchema JSON shape
///         { description, fields[{name, fieldType, description, decimals}], isArray }.
struct LauncherDataField {
    string name;
    string fieldType;
    string description;
    uint8 decimals;
}

struct LauncherDataSchema {
    string description;
    LauncherDataField[] fields;
    bool isArray;
}

interface IFlapPortal {
    event FlapNewLauncherCreated(
        address launcher, address launcherFactory, address creator, string description
    );

    function newLauncher(address launcherFactory, bytes calldata data)
        external
        payable
        returns (address launcher);

    function launchTaxTokenV2(
        CreateTaxTokenParams calldata p,
        Distribution calldata distribution,
        CreatorBuyParams calldata creatorBuy
    ) external payable returns (address token, address pool);

    function lockSalt(bytes32 salt, uint8 kind) external payable;
    function SALT_LOCK_FEE() external view returns (uint256);
    function getLauncher(address launcher) external view returns (LauncherRecord memory);
    function launcherFactoryMultiplier(address factory)
        external
        view
        returns (bool enabled, uint16 multiplierBps);
}

/// @notice Documented factory surface. Flap mainnet enablement additionally
///         requires inheriting LauncherFactoryBase and passing Flap's audit;
///         SealedLaunchFactory is interface-compatible for testnet preview and
///         does not claim mainnet enablement.
interface ILauncherFactory {
    function newLauncher(address creator, bytes calldata data)
        external
        payable
        returns (address launcher);
    function factorySpecVersion() external pure returns (string memory);
    function launcherDataSchema() external pure returns (LauncherDataSchema memory);
    function upgradeVaultImplementation(address newImplementation) external;
}

/// @notice Reserve recipient surface. The Portal approves the strategy for
///         exactly `amount` and calls initializeDistribution.
interface IStrategy {
    event FlapDistributionInitialized(address token, uint256 amount);
    function initializeDistribution(
        address token,
        uint256 amount,
        bytes calldata configData,
        bytes32 salt
    ) external;
}

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}
