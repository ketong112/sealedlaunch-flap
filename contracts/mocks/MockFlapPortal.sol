// SPDX-License-Identifier: MIT
pragma solidity >=0.8.24;

import {
    IFlapPortal,
    ILauncherFactory,
    IStrategy,
    CreateTaxTokenParams,
    Distribution,
    DistributionTarget,
    CreatorBuyParams,
    LauncherRecord
} from "../interfaces/IFlapPortal.sol";
import {MockTaxToken} from "./MockTaxToken.sol";

/// @title MockFlapPortal
/// @notice LOCAL TEST DOUBLE ONLY. Implements the Portal behavior described
///         in Flap's public docs so the auction can be proven end to end on a
///         local EVM without tBNB: newLauncher forwards to the factory,
///         records the launcher, reads description() best-effort and emits
///         FlapNewLauncherCreated; launchTaxTokenV2 enforces exact native
///         value, creates the token, seeds poolToken to a pool sink, hands
///         the reserve to the EXPLICIT strategy, and launches once per
///         launcher; lockSalt records the locker for a fee.
///         It is not Flap code and proves nothing about the live Portal.
contract MockFlapPortal is IFlapPortal {
    uint256 public constant SALT_LOCK_FEE_VALUE = 0.01 ether;

    mapping(address => LauncherRecord) private _launchers;
    mapping(address => bool) public launched;
    mapping(bytes32 => address) public saltLocker;
    mapping(address => address) public poolOf;
    mapping(address => uint256) public poolQuoteOf;

    error LauncherFactoryNotEnabled();
    error LauncherAlreadyLaunched(address launcher);
    error IncorrectNativeValue(uint256 sent, uint256 required);
    error FlapSaltLockedByAnotherUser(bytes32 salt, address locker);
    error ExplicitStrategyRequired();
    error ExcessiveRemainder();
    error NotRecordedLauncher();

    function SALT_LOCK_FEE() external pure override returns (uint256) {
        return SALT_LOCK_FEE_VALUE;
    }

    function newLauncher(address launcherFactory, bytes calldata data)
        external
        payable
        override
        returns (address launcher)
    {
        launcher = ILauncherFactory(launcherFactory).newLauncher{value: msg.value}(
            msg.sender, data
        );
        require(launcher != address(0) && launcher.code.length > 0, "not a contract");
        require(_launchers[launcher].launcherFactory == address(0), "already recorded");
        _launchers[launcher] = LauncherRecord({launcherFactory: launcherFactory});
        string memory description = "";
        try ILauncherDescription(launcher).description() returns (string memory d) {
            description = d;
        } catch {}
        emit FlapNewLauncherCreated(launcher, launcherFactory, msg.sender, description);
    }

    function lockSalt(bytes32 salt, uint8) external payable override {
        if (msg.value != SALT_LOCK_FEE_VALUE) {
            revert IncorrectNativeValue(msg.value, SALT_LOCK_FEE_VALUE);
        }
        require(saltLocker[salt] == address(0), "salt already locked");
        saltLocker[salt] = msg.sender;
    }

    function launchTaxTokenV2(
        CreateTaxTokenParams calldata p,
        Distribution calldata distribution,
        CreatorBuyParams calldata
    ) external payable override returns (address token, address pool) {
        if (_launchers[msg.sender].launcherFactory == address(0)) revert NotRecordedLauncher();
        if (launched[msg.sender]) revert LauncherAlreadyLaunched(msg.sender);
        uint256 required = p.poolQuote + p.creatorBuyQuote;
        if (msg.value != required) revert IncorrectNativeValue(msg.value, required);
        address locker = saltLocker[p.salt];
        if (locker != address(0) && locker != msg.sender) {
            revert FlapSaltLockedByAnotherUser(p.salt, locker);
        }
        require(p.poolQuote > 0 && p.poolToken > 0 && p.poolToken <= p.totalSupply, "pool amounts");
        uint256 remainder = p.totalSupply - p.poolToken;
        if (distribution.target == DistributionTarget.NONE) {
            if (remainder > 1 ether) revert ExcessiveRemainder();
        } else if (distribution.target == DistributionTarget.EXPLICIT) {
            if (distribution.strategy == address(0)) revert ExplicitStrategyRequired();
            if (uint256(distribution.amount) != remainder) revert ExcessiveRemainder();
        } else {
            revert("mock: VAULT distribution unsupported");
        }

        launched[msg.sender] = true;
        MockTaxToken created = new MockTaxToken(p.name, p.symbol, p.totalSupply, address(this));
        token = address(created);
        pool = address(uint160(uint256(keccak256(abi.encodePacked("pool", token)))));
        poolOf[token] = pool;
        poolQuoteOf[token] = p.poolQuote;
        require(created.transfer(pool, p.poolToken), "pool seed");
        if (distribution.target == DistributionTarget.EXPLICIT && distribution.amount > 0) {
            require(
                created.approve(distribution.strategy, distribution.amount), "approve strategy"
            );
            IStrategy(distribution.strategy).initializeDistribution(
                token, distribution.amount, distribution.configData, p.salt
            );
        }
    }

    function getLauncher(address launcher)
        external
        view
        override
        returns (LauncherRecord memory)
    {
        return _launchers[launcher];
    }

    function launcherFactoryMultiplier(address)
        external
        pure
        override
        returns (bool enabled, uint16 multiplierBps)
    {
        return (true, 10000);
    }
}

interface ILauncherDescription {
    function description() external view returns (string memory);
}
