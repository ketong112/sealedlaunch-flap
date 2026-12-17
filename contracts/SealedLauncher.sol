// SPDX-License-Identifier: MIT
pragma solidity >=0.8.24;

import {
    IFlapPortal,
    IStrategy,
    IERC20Minimal,
    CreateTaxTokenParams,
    Distribution,
    DistributionTarget,
    CreatorBuyParams,
    FeeConfig,
    FeeSlotType
} from "./interfaces/IFlapPortal.sol";

/// @title SealedLauncher
/// @notice A Flap Pool Launch Launcher that raises the pool quote through a
///         sealed-bid commit-reveal auction instead of a public batch or a
///         fixed-price mint.
///
/// Mechanism
/// ---------
/// 1. Commit phase. Every bidder posts the SAME fixed deposit and a hash
///    commitment to (bidder, price, quantity, salt). Price and quantity are
///    not visible on chain. Because the deposit is uniform, its size leaks
///    nothing about the bid; participation, address and timing still leak.
/// 2. Reveal phase. Bidders open their commitments. A bid is valid when the
///    hash matches, price >= reservePrice, and price * quantity <= deposit.
///    Not revealing, or revealing an invalid bid, forfeits slashBps of the
///    deposit. That prices the free option of walking away after seeing
///    other reveals.
/// 3. Finalize (anyone). Valid bids fill the auction tranche greedily by
///    price; bids tied at the marginal price share the remainder pro-rata,
///    so commit order gives no advantage. Everyone filled pays the same
///    uniform clearing price (the marginal price, or the lowest filled
///    price when undersubscribed). If total raised is below minRaise the
///    auction cancels and deposits are refundable (slash still applies).
/// 4. Launch. On success the raised BNB becomes poolQuote in
///    Portal.launchTaxTokenV2, the tranche arrives back here through the
///    EXPLICIT distribution, winners claim tokens plus their refund
///    (deposit - cost) in one pull payment, losers claim a full refund.
///
/// Privacy statement (honest): bids are hidden only until reveal. This
/// prevents reactive bidding, copycat demand and last-block sniping of the
/// allocation, and the uniform deposit hides bid size during commit. It is
/// not anonymity: bidder addresses are public, reveals are public, and one
/// person can bid from several addresses at the cost of one locked deposit
/// per address.
contract SealedLauncher is IStrategy {
    uint256 public constant MAX_BIDDERS = 128;
    uint16 public constant MAX_SLASH_BPS = 2000;
    uint256 internal constant WAD = 1e18;

    struct Config {
        string name;
        string symbol;
        string meta; // Flap metadata CID
        bytes32 salt; // token address must end in 7777
        uint256 totalSupply;
        uint256 poolToken; // supply share seeded into the DEX pool
        uint256 depositAmount; // uniform deposit every bidder posts
        uint256 reservePrice; // wei per whole token (1e18 units), floor price
        uint256 minRaise; // soft cap in wei; below this the auction cancels
        uint256 commitDuration; // seconds
        uint256 revealDuration; // seconds
        uint16 slashBps; // forfeited on non-reveal or invalid reveal
        uint16 buyTaxRate; // bps, at most 1000
        uint16 sellTaxRate; // bps, at most 1000
        uint32 taxDuration;
        uint32 antiFarmerDuration;
        uint16 marketingBps; // tax share to creator; remainder to LP
    }

    enum Phase {
        Commit,
        Reveal,
        Finalized,
        Cancelled
    }

    struct Bid {
        bytes32 commitment;
        uint256 price; // wei per whole token, set at reveal
        uint256 quantity; // token units (18 decimals), set at reveal
        uint256 fill; // token units won, set at finalize
        uint256 cost; // wei owed at clearing price, set at finalize
        bool committed;
        bool revealed;
        bool valid;
        bool claimed;
    }

    IFlapPortal public immutable portal;
    address public immutable creator;
    Config public config;

    uint256 public immutable commitEnd;
    uint256 public immutable revealEnd;
    uint256 public immutable tranche; // totalSupply - poolToken, sold here

    Phase public phase;
    address[] public bidders;
    mapping(address => Bid) public bids;

    uint256 public clearingPrice;
    uint256 public totalRaised;
    uint256 public totalFilled;
    uint256 public slashPool;
    address public token;
    address public pool;
    bool public distributionReceived;
    bool public creatorWithdrawn;
    bool public creatorAborted;
    uint256 public claimDeadline;

    uint256 private _lock = 1;

    event Committed(address indexed bidder, bytes32 commitment);
    event Revealed(address indexed bidder, uint256 price, uint256 quantity, bool valid);
    event Finalized(uint256 clearingPrice, uint256 totalRaised, uint256 totalFilled);
    event AuctionCancelled(uint256 totalRaised, uint256 minRaise);
    event Launched(address indexed token, address indexed pool, uint256 poolQuote);
    event Claimed(address indexed bidder, uint256 tokenAmount, uint256 refundWei);
    event CreatorWithdrew(uint256 slashWei, uint256 unsoldTokens);
    event CancelledByCreator();

    error WrongPhase();
    error WrongDeposit(uint256 sent, uint256 required);
    error AlreadyCommitted();
    error TooManyBidders();
    error NotCommitted();
    error AlreadyRevealed();
    error BadReveal();
    error AlreadyClaimed();
    error NotCreator();
    error NotPortal();
    error BadConfig(string what);
    error TransferFailed();
    error Reentrant();

    modifier nonReentrant() {
        if (_lock != 1) revert Reentrant();
        _lock = 2;
        _;
        _lock = 1;
    }

    /// @param portal_ Flap Pool Launch Portal (chain 97 testnet or mainnet).
    /// @param creator_ wallet that called Portal.newLauncher.
    /// @param config_ auction and token parameters, fixed forever.
    /// msg.value, when it covers Portal.SALT_LOCK_FEE(), locks the token salt
    /// from this Launcher so nobody can take the token address first. Any
    /// excess value is refunded to the creator.
    constructor(address portal_, address creator_, Config memory config_) payable {
        if (portal_ == address(0) || creator_ == address(0)) revert BadConfig("zero address");
        if (config_.totalSupply == 0) revert BadConfig("totalSupply");
        if (config_.poolToken == 0 || config_.poolToken >= config_.totalSupply) {
            revert BadConfig("poolToken");
        }
        if (config_.depositAmount == 0) revert BadConfig("depositAmount");
        if (config_.reservePrice == 0) revert BadConfig("reservePrice");
        if (config_.minRaise == 0) revert BadConfig("minRaise");
        if (config_.commitDuration == 0 || config_.revealDuration == 0) {
            revert BadConfig("duration");
        }
        if (config_.slashBps > MAX_SLASH_BPS) revert BadConfig("slashBps");
        if (config_.buyTaxRate > 1000 || config_.sellTaxRate > 1000) {
            revert BadConfig("taxRate");
        }
        if (config_.marketingBps > 10000) revert BadConfig("marketingBps");
        // The tranche must be sellable: even at reserve price one full
        // deposit must be able to buy something, and minRaise must be
        // reachable by MAX_BIDDERS deposits.
        if (config_.minRaise > config_.depositAmount * MAX_BIDDERS) {
            revert BadConfig("minRaise unreachable");
        }

        portal = IFlapPortal(portal_);
        creator = creator_;
        config = config_;
        tranche = config_.totalSupply - config_.poolToken;
        commitEnd = block.timestamp + config_.commitDuration;
        revealEnd = commitEnd + config_.revealDuration;
        phase = Phase.Commit;

        if (msg.value > 0) {
            uint256 fee = portal.SALT_LOCK_FEE();
            if (msg.value >= fee && fee > 0) {
                portal.lockSalt{value: fee}(config_.salt, 0);
                uint256 excess = msg.value - fee;
                if (excess > 0) _send(creator_, excess);
            } else {
                _send(creator_, msg.value);
            }
        }
    }

    // ------------------------------------------------------------------
    // Bidding
    // ------------------------------------------------------------------

    /// @notice Commitment hash. Frontends eth_call this so no local keccak
    ///         implementation is needed; the salt never leaves the bidder
    ///         until reveal.
    function hashBid(address bidder, uint256 price, uint256 quantity, bytes32 salt)
        public
        pure
        returns (bytes32)
    {
        return keccak256(abi.encode(bidder, price, quantity, salt));
    }

    /// @notice Post the uniform deposit and a sealed commitment.
    function commit(bytes32 commitment) external payable {
        if (phase != Phase.Commit || block.timestamp >= commitEnd) revert WrongPhase();
        if (msg.value != config.depositAmount) {
            revert WrongDeposit(msg.value, config.depositAmount);
        }
        Bid storage bid = bids[msg.sender];
        if (bid.committed) revert AlreadyCommitted();
        if (bidders.length >= MAX_BIDDERS) revert TooManyBidders();
        if (commitment == bytes32(0)) revert BadConfig("empty commitment");
        bid.commitment = commitment;
        bid.committed = true;
        bidders.push(msg.sender);
        emit Committed(msg.sender, commitment);
    }

    /// @notice Open a commitment. A matching hash with invalid economics
    ///         (below reserve, or cost above the deposit) is recorded as an
    ///         invalid reveal and slashed like a non-reveal; a mismatched
    ///         hash reverts so an honest bidder can retry with the right salt.
    function reveal(uint256 price, uint256 quantity, bytes32 salt) external {
        if (phase != Phase.Commit && phase != Phase.Reveal) revert WrongPhase();
        if (block.timestamp < commitEnd || block.timestamp >= revealEnd) revert WrongPhase();
        phase = Phase.Reveal;
        Bid storage bid = bids[msg.sender];
        if (!bid.committed) revert NotCommitted();
        if (bid.revealed) revert AlreadyRevealed();
        if (hashBid(msg.sender, price, quantity, salt) != bid.commitment) revert BadReveal();
        bid.revealed = true;
        bid.price = price;
        bid.quantity = quantity;
        bid.valid = price >= config.reservePrice && quantity > 0
            && quantity <= tranche && (price * quantity) / WAD <= config.depositAmount;
        emit Revealed(msg.sender, price, quantity, bid.valid);
    }

    /// @notice Creator may abort only while bids are still sealed. After the
    ///         commit window the creator has seen nothing yet either, but
    ///         allowing abort during reveal would let the creator peek at
    ///         early reveals and selectively kill the launch, so it is
    ///         forbidden. Creator abort refunds everyone in full, no slash.
    function cancelByCreator() external {
        if (msg.sender != creator) revert NotCreator();
        if (phase != Phase.Commit || block.timestamp >= commitEnd) revert WrongPhase();
        phase = Phase.Cancelled;
        creatorAborted = true;
        emit CancelledByCreator();
    }

    // ------------------------------------------------------------------
    // Finalize and launch
    // ------------------------------------------------------------------

    /// @notice Compute the clearing price and fills, then either launch the
    ///         token through the Flap Portal or cancel below the soft cap.
    ///         Callable by anyone after the reveal window.
    function finalize() external nonReentrant {
        if (phase == Phase.Finalized || phase == Phase.Cancelled) revert WrongPhase();
        if (block.timestamp < revealEnd) revert WrongPhase();

        uint256 n = bidders.length;
        // Collect valid revealed bids.
        address[] memory valid = new address[](n);
        uint256 validCount = 0;
        uint256 slash = 0;
        uint256 slashPerBid = (config.depositAmount * config.slashBps) / 10000;
        for (uint256 a = 0; a < n; a++) {
            Bid storage bid = bids[bidders[a]];
            if (bid.revealed && bid.valid) {
                valid[validCount++] = bidders[a];
            } else {
                slash += slashPerBid;
            }
        }
        slashPool = slash;

        if (validCount == 0) {
            phase = Phase.Cancelled;
            emit AuctionCancelled(0, config.minRaise);
            return;
        }

        // Insertion sort valid bidders by price, descending. n <= 128.
        for (uint256 sIdx = 1; sIdx < validCount; sIdx++) {
            address cur = valid[sIdx];
            uint256 curPrice = bids[cur].price;
            uint256 j = sIdx;
            while (j > 0 && bids[valid[j - 1]].price < curPrice) {
                valid[j] = valid[j - 1];
                j--;
            }
            valid[j] = cur;
        }

        // Greedy fill by price tier; marginal tier shares pro-rata.
        uint256 remaining = tranche;
        uint256 clearing = 0;
        uint256 i = 0;
        while (i < validCount && remaining > 0) {
            uint256 tierPrice = bids[valid[i]].price;
            uint256 tierQty = 0;
            uint256 j = i;
            while (j < validCount && bids[valid[j]].price == tierPrice) {
                tierQty += bids[valid[j]].quantity;
                j++;
            }
            clearing = tierPrice;
            if (tierQty <= remaining) {
                for (uint256 k = i; k < j; k++) {
                    bids[valid[k]].fill = bids[valid[k]].quantity;
                }
                remaining -= tierQty;
            } else {
                for (uint256 k = i; k < j; k++) {
                    bids[valid[k]].fill = (bids[valid[k]].quantity * remaining) / tierQty;
                }
                remaining = 0;
            }
            i = j;
        }

        clearingPrice = clearing;
        uint256 raised = 0;
        uint256 filled = 0;
        for (uint256 k = 0; k < validCount; k++) {
            Bid storage bid = bids[valid[k]];
            bid.cost = (bid.fill * clearing) / WAD;
            raised += bid.cost;
            filled += bid.fill;
        }
        totalRaised = raised;
        totalFilled = filled;

        if (raised < config.minRaise) {
            phase = Phase.Cancelled;
            emit AuctionCancelled(raised, config.minRaise);
            return;
        }

        phase = Phase.Finalized;
        claimDeadline = block.timestamp + 30 days;
        emit Finalized(clearing, raised, filled);
        _launch(raised);
    }

    function _launch(uint256 raised) internal {
        FeeConfig[] memory feeConfigs = new FeeConfig[](2);
        feeConfigs[0] = FeeConfig({
            feeType: FeeSlotType.MARKETING,
            bps: config.marketingBps,
            configData: abi.encode(creator)
        });
        feeConfigs[1] = FeeConfig({
            feeType: FeeSlotType.LP_BPS,
            bps: 10000 - config.marketingBps,
            configData: bytes("")
        });

        CreateTaxTokenParams memory p = CreateTaxTokenParams({
            name: config.name,
            symbol: config.symbol,
            meta: config.meta,
            totalSupply: config.totalSupply,
            salt: config.salt,
            quoteToken: address(0),
            dexId: 0,
            poolQuote: raised,
            poolToken: config.poolToken,
            buyTaxRate: config.buyTaxRate,
            sellTaxRate: config.sellTaxRate,
            taxDuration: config.taxDuration,
            antiFarmerDuration: config.antiFarmerDuration,
            feeConfigs: feeConfigs,
            antiSniperMode: 0,
            exemptWindow: 0,
            exemptAddrs: new address[](0),
            creatorBuyQuote: 0,
            extensionID: bytes32(0),
            extensionData: bytes(""),
            commissionReceiver: address(0)
        });

        Distribution memory distribution = Distribution({
            target: DistributionTarget.EXPLICIT,
            strategy: address(this),
            amount: uint128(tranche),
            configData: bytes("")
        });

        CreatorBuyParams memory creatorBuy =
            CreatorBuyParams({minOutputAmount: 0, permitData: bytes("")});

        (address token_, address pool_) =
            portal.launchTaxTokenV2{value: raised}(p, distribution, creatorBuy);
        token = token_;
        pool = pool_;
        emit Launched(token_, pool_, raised);
    }

    /// @notice Portal hands the auction tranche here during launch.
    function initializeDistribution(
        address token_,
        uint256 amount,
        bytes calldata,
        bytes32
    ) external override {
        if (msg.sender != address(portal)) revert NotPortal();
        if (distributionReceived) revert WrongPhase();
        if (amount != tranche) revert BadConfig("distribution amount");
        distributionReceived = true;
        uint256 before = IERC20Minimal(token_).balanceOf(address(this));
        if (!IERC20Minimal(token_).transferFrom(msg.sender, address(this), amount)) {
            revert TransferFailed();
        }
        uint256 received = IERC20Minimal(token_).balanceOf(address(this)) - before;
        if (received != amount) revert TransferFailed();
        emit FlapDistributionInitialized(token_, amount);
    }

    // ------------------------------------------------------------------
    // Claims and refunds (pull payments)
    // ------------------------------------------------------------------

    /// @notice What a bidder can claim right now: token fill and wei refund.
    function claimable(address bidder) public view returns (uint256 tokenAmount, uint256 refundWei) {
        Bid storage bid = bids[bidder];
        if (!bid.committed || bid.claimed) return (0, 0);
        uint256 slashPerBid = (config.depositAmount * config.slashBps) / 10000;
        if (phase == Phase.Cancelled) {
            // Creator abort during commit: nobody revealed, no slash.
            // Soft-cap cancel: non-reveal and invalid reveal still slashed.
            if (creatorAborted) return (0, config.depositAmount);
            if (bid.revealed && bid.valid) return (0, config.depositAmount);
            return (0, config.depositAmount - slashPerBid);
        }
        if (phase != Phase.Finalized) return (0, 0);
        if (bid.revealed && bid.valid) {
            return (bid.fill, config.depositAmount - bid.cost);
        }
        return (0, config.depositAmount - slashPerBid);
    }

    function claim() external nonReentrant {
        if (phase != Phase.Finalized && phase != Phase.Cancelled) revert WrongPhase();
        Bid storage bid = bids[msg.sender];
        if (!bid.committed) revert NotCommitted();
        if (bid.claimed) revert AlreadyClaimed();
        (uint256 tokenAmount, uint256 refundWei) = claimable(msg.sender);
        bid.claimed = true;
        if (tokenAmount > 0) {
            if (!IERC20Minimal(token).transfer(msg.sender, tokenAmount)) {
                revert TransferFailed();
            }
        }
        if (refundWei > 0) _send(msg.sender, refundWei);
        emit Claimed(msg.sender, tokenAmount, refundWei);
    }

    /// @notice Creator collects the slash pool and, after the claim deadline,
    ///         unsold plus unclaimed tranche tokens. Before the deadline
    ///         only the slash pool and the never-sold remainder move, so a
    ///         winner's fill can never be taken early.
    function creatorWithdraw() external nonReentrant {
        if (msg.sender != creator) revert NotCreator();
        if (phase != Phase.Finalized && phase != Phase.Cancelled) revert WrongPhase();
        uint256 slashWei = creatorWithdrawn ? 0 : slashPool;
        creatorWithdrawn = true;
        uint256 unsold = 0;
        if (phase == Phase.Finalized && distributionReceived) {
            uint256 balance = IERC20Minimal(token).balanceOf(address(this));
            if (block.timestamp >= claimDeadline) {
                unsold = balance;
            } else {
                uint256 reserved = 0;
                for (uint256 i = 0; i < bidders.length; i++) {
                    Bid storage bid = bids[bidders[i]];
                    if (!bid.claimed) reserved += bid.fill;
                }
                unsold = balance > reserved ? balance - reserved : 0;
            }
            if (unsold > 0 && !IERC20Minimal(token).transfer(creator, unsold)) {
                revert TransferFailed();
            }
        }
        if (slashWei > 0) _send(creator, slashWei);
        emit CreatorWithdrew(slashWei, unsold);
    }

    // ------------------------------------------------------------------
    // Flap display surface
    // ------------------------------------------------------------------

    /// @notice Launcher description JSON, spec v1 shape from Flap docs:
    ///         v is the only number, every other value a string.
    function description() external view returns (string memory) {
        uint256 poolRatio = (config.poolToken * WAD) / config.totalSupply;
        return string(
            abi.encodePacked(
                '{"v":1,"name":"',
                _escape(config.name),
                '","symbol":"',
                _escape(config.symbol),
                '","quoteToken":"0x0000000000000000000000000000000000000000","targetRaise":"',
                _toString(config.minRaise),
                '","poolTokenRatio":"',
                _toString(poolRatio),
                '","titleZh":"Sealed bid launch","titleEn":"Sealed bid launch auction",',
                '"summaryZh":"Commit reveal sealed bid auction. Bids stay hidden until reveal.",',
                '"summaryEn":"Sealed-bid commit-reveal auction. Uniform deposit hides bid size, ',
                'one clearing price for all winners, refunds for losers and excess, ',
                'non-reveal is slashed. Raised BNB seeds the Flap pool."}'
            )
        );
    }

    function bidderCount() external view returns (uint256) {
        return bidders.length;
    }

    function _send(address to, uint256 amount) internal {
        (bool ok,) = payable(to).call{value: amount}("");
        if (!ok) revert TransferFailed();
    }

    function _escape(string memory s) internal pure returns (string memory) {
        bytes memory b = bytes(s);
        bytes memory out = new bytes(b.length * 2);
        uint256 o = 0;
        for (uint256 i = 0; i < b.length; i++) {
            if (b[i] == '"' || b[i] == "\\") {
                out[o++] = "\\";
            }
            out[o++] = b[i];
        }
        bytes memory trimmed = new bytes(o);
        for (uint256 i = 0; i < o; i++) trimmed[i] = out[i];
        return string(trimmed);
    }

    function _toString(uint256 value) internal pure returns (string memory) {
        if (value == 0) return "0";
        uint256 digits = 0;
        uint256 tmp = value;
        while (tmp > 0) {
            digits++;
            tmp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value > 0) {
            buffer[--digits] = bytes1(uint8(48 + (value % 10)));
            value /= 10;
        }
        return string(buffer);
    }

    /// @notice No plain BNB deposits: every wei here is a bidder deposit, a
    ///         slash, or raise money on its way to the Portal.
    receive() external payable {
        revert WrongPhase();
    }
}
