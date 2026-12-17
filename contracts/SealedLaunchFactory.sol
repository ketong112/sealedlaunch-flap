// SPDX-License-Identifier: MIT
pragma solidity >=0.8.24;

import {ILauncherFactory, LauncherDataSchema, LauncherDataField} from "./interfaces/IFlapPortal.sol";
import {SealedLauncher} from "./SealedLauncher.sol";

/// @title SealedLaunchFactory
/// @notice Creates SealedLauncher auctions. Only the Flap Pool Launch Portal
///         may call newLauncher, matching the documented Portal flow:
///         user -> Portal.newLauncher(factory, data) -> factory.newLauncher.
///
/// Honest deviations from the Flap mainnet path, stated plainly:
/// - Mainnet enablement requires inheriting LauncherFactoryBase and passing
///   Flap's audit. This factory is interface-compatible for the BSC testnet
///   preview form and does not claim mainnet enablement.
/// - Launchers here are immutable, not beacon proxies, so there is no
///   upgrade path and no upgrade rug. upgradeVaultImplementation exists for
///   interface compatibility, is guardian-gated, and reverts.
/// - launcherDataSchema mirrors the documented chainSchema JSON shape; its
///   exact ABI is UNVERIFIED against Flap's base contracts.
contract SealedLaunchFactory is ILauncherFactory {
    address public immutable portal;
    address public immutable guardian;
    address[] public launchers;

    event SealedLauncherCreated(address indexed launcher, address indexed creator);

    error NotPortal();
    error NotGuardian();
    error ImmutableLaunchers();

    constructor(address portal_, address guardian_) {
        require(portal_ != address(0) && guardian_ != address(0), "zero address");
        portal = portal_;
        guardian = guardian_;
    }

    /// @notice Portal-only. `data` is abi.encode(SealedLauncher.Config).
    ///         msg.value is forwarded to the Launcher, which uses it to lock
    ///         the token salt and refunds any excess to the creator.
    function newLauncher(address creator, bytes calldata data)
        external
        payable
        override
        returns (address launcher)
    {
        if (msg.sender != portal) revert NotPortal();
        SealedLauncher.Config memory config = abi.decode(data, (SealedLauncher.Config));
        SealedLauncher created = new SealedLauncher{value: msg.value}(portal, creator, config);
        launcher = address(created);
        launchers.push(launcher);
        emit SealedLauncherCreated(launcher, creator);
    }

    function factorySpecVersion() external pure override returns (string memory) {
        return "lf-v1";
    }

    /// @notice Field order matches SealedLauncher.Config member order, which
    ///         is the order abi.decode reads in newLauncher. A test pins this.
    function launcherDataSchema() external pure override returns (LauncherDataSchema memory schema) {
        schema.description = "Create a sealed-bid launch auction";
        schema.isArray = false;
        schema.fields = new LauncherDataField[](17);
        schema.fields[0] = _field("name", "string", "Token name", 0);
        schema.fields[1] = _field("symbol", "string", "Token symbol", 0);
        schema.fields[2] = _field("meta", "metadata", "Token details", 0);
        schema.fields[3] = _field("salt", "string", "Token salt, address ends 7777", 0);
        schema.fields[4] = _field("totalSupply", "amount:TOKEN", "Total supply", 18);
        schema.fields[5] = _field("poolToken", "amount:TOKEN", "Tokens seeded to pool", 18);
        schema.fields[6] = _field("depositAmount", "amount:BNB", "Uniform bidder deposit", 18);
        schema.fields[7] = _field("reservePrice", "amount:BNB", "Reserve price per token", 18);
        schema.fields[8] = _field("minRaise", "amount:BNB", "Minimum raise, soft cap", 18);
        schema.fields[9] = _field("commitDuration", "uint256", "Commit window seconds", 0);
        schema.fields[10] = _field("revealDuration", "uint256", "Reveal window seconds", 0);
        schema.fields[11] = _field("slashBps", "uint16", "Non-reveal slash bps", 0);
        schema.fields[12] = _field("buyTaxRate", "uint16", "Buy tax bps", 0);
        schema.fields[13] = _field("sellTaxRate", "uint16", "Sell tax bps", 0);
        schema.fields[14] = _field("taxDuration", "uint256", "Tax duration seconds", 0);
        schema.fields[15] = _field("antiFarmerDuration", "uint256", "Anti farmer seconds", 0);
        schema.fields[16] = _field("marketingBps", "uint16", "Tax share to creator bps", 0);
    }

    function upgradeVaultImplementation(address) external view override {
        if (msg.sender != guardian) revert NotGuardian();
        revert ImmutableLaunchers();
    }

    function launcherCount() external view returns (uint256) {
        return launchers.length;
    }

    function _field(string memory name, string memory fieldType, string memory description, uint8 decimals)
        internal
        pure
        returns (LauncherDataField memory)
    {
        return LauncherDataField({
            name: name,
            fieldType: fieldType,
            description: description,
            decimals: decimals
        });
    }
}
