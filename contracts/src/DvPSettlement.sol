// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./ComplianceAllowlist.sol";

/**
 * @title DvPSettlement
 * @notice Escrow contract that executes atomic DvP settlements
 * @dev Admin triggers settlement once both parties have deposited into escrow
 */
contract DvPSettlement {
    using SafeERC20 for IERC20;

    // Trade status enum
    enum TradeStatus {
        PENDING,
        READY_FOR_SETTLEMENT,
        SETTLED,
        REFUNDED,
        EXPIRED
    }

    // Settlement readiness check result
    enum SettlementCheck {
        OK,
        TRADE_NOT_FOUND,
        WRONG_STATUS,
        EXPIRED,
        MISSING_BUYER_DEPOSIT,
        MISSING_SELLER_DEPOSIT,
        BUYER_NOT_ALLOWLISTED,
        SELLER_NOT_ALLOWLISTED,
        INSUFFICIENT_STABLECOIN_ESCROW,
        INSUFFICIENT_ASSET_ESCROW
    }

    // Trade struct
    struct Trade {
        bytes32 tradeId;
        address buyer;
        address seller;
        address assetToken;
        uint256 assetAmount;
        address stablecoin;
        uint256 stablecoinAmount;
        uint256 createdAt;
        uint256 expiresAt;
        TradeStatus status;
        bool buyerDeposited;
        bool sellerDeposited;
    }

    // State variables
    mapping(bytes32 => Trade) public trades;
    ComplianceAllowlist public immutable allowlist;
    address public admin;

    // Events
    event TradeCreated(
        bytes32 indexed tradeId,
        address indexed buyer,
        address indexed seller,
        address assetToken,
        address stablecoin,
        uint256 assetAmount,
        uint256 stablecoinAmount,
        uint256 expiresAt,
        uint256 timestamp
    );

    event DepositReceived(
        bytes32 indexed tradeId,
        address indexed depositor,
        uint256 amount,
        bool isStablecoin,
        uint256 timestamp
    );

    event TradeReadyForSettlement(
        bytes32 indexed tradeId,
        uint256 timestamp
    );

    event Settled(
        bytes32 indexed tradeId,
        address indexed buyer,
        address indexed seller,
        uint256 timestamp
    );

    event Refunded(
        bytes32 indexed tradeId,
        uint256 timestamp
    );

    event AdminTransferred(
        address indexed previousAdmin,
        address indexed newAdmin
    );

    // Errors
    error NotAuthorized(address caller);
    error ZeroAddress();
    error TradeAlreadyExists(bytes32 tradeId);
    error TradeNotFound(bytes32 tradeId);
    error InvalidTradeStatus(TradeStatus current, TradeStatus required);
    error TradeExpired(bytes32 tradeId);
    error TradeNotExpired(bytes32 tradeId);
    error NotBuyer(address caller);
    error NotSeller(address caller);
    error NotAllowlisted(address participant);
    error SameAddress();
    error ZeroAmount();
    error InvalidTimeout();
    error TransferFailed();
    error AlreadyDeposited();

    // Modifiers
    modifier onlyAdmin() {
        if (msg.sender != admin) {
            revert NotAuthorized(msg.sender);
        }
        _;
    }

    /**
     * @notice Constructor initializes the contract
     * @param allowlist_ Address of the ComplianceAllowlist contract
     * @param admin_ Address of the admin
     */
    constructor(
        address allowlist_,
        address admin_
    ) {
        if (allowlist_ == address(0)) {
            revert ZeroAddress();
        }
        if (admin_ == address(0)) {
            revert ZeroAddress();
        }

        allowlist = ComplianceAllowlist(allowlist_);
        admin = admin_;

        emit AdminTransferred(address(0), admin_);
    }

    /**
     * @notice Get trade details
     * @param tradeId The trade ID
     * @return Trade struct
     */
    function getTrade(bytes32 tradeId) external view returns (Trade memory) {
        return trades[tradeId];
    }

    /**
     * @notice Check whether a trade is ready to settle
     * @param tradeId The trade ID
     * @return ok True if the trade satisfies all settlement readiness checks
     * @return reason Machine-readable reason when the trade is not ready
     */
    function canSettle(bytes32 tradeId) external view returns (bool ok, SettlementCheck reason) {
        Trade storage trade = trades[tradeId];

        if (trade.tradeId == bytes32(0)) {
            return (false, SettlementCheck.TRADE_NOT_FOUND);
        }
        if (block.timestamp >= trade.expiresAt) {
            return (false, SettlementCheck.EXPIRED);
        }
        if (!trade.buyerDeposited) {
            return (false, SettlementCheck.MISSING_BUYER_DEPOSIT);
        }
        if (!trade.sellerDeposited) {
            return (false, SettlementCheck.MISSING_SELLER_DEPOSIT);
        }
        if (trade.status != TradeStatus.READY_FOR_SETTLEMENT) {
            return (false, SettlementCheck.WRONG_STATUS);
        }
        if (!allowlist.isAllowlisted(trade.buyer)) {
            return (false, SettlementCheck.BUYER_NOT_ALLOWLISTED);
        }
        if (!allowlist.isAllowlisted(trade.seller)) {
            return (false, SettlementCheck.SELLER_NOT_ALLOWLISTED);
        }
        if (IERC20(trade.stablecoin).balanceOf(address(this)) < trade.stablecoinAmount) {
            return (false, SettlementCheck.INSUFFICIENT_STABLECOIN_ESCROW);
        }
        if (IERC20(trade.assetToken).balanceOf(address(this)) < trade.assetAmount) {
            return (false, SettlementCheck.INSUFFICIENT_ASSET_ESCROW);
        }

        return (true, SettlementCheck.OK);
    }

    /**
     * @notice Transfer admin role
     * @param newAdmin Address of the new admin
     */
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) {
            revert ZeroAddress();
        }

        address previousAdmin = admin;
        admin = newAdmin;
        emit AdminTransferred(previousAdmin, newAdmin);
    }

    /**
     * @notice Create a new trade
     * @param tradeId Unique identifier for the trade
     * @param buyer Address of the buyer (will deposit stablecoin)
     * @param seller Address of the seller (will deposit asset tokens)
     * @param assetToken Address of the tokenized asset contract
     * @param assetAmount Amount of asset tokens to trade
     * @param stablecoin Address of the stablecoin contract
     * @param stablecoinAmount Amount of stablecoin to trade
     * @param timeoutSeconds Number of seconds until trade expires
     */
    function createTrade(
        bytes32 tradeId,
        address buyer,
        address seller,
        address assetToken,
        uint256 assetAmount,
        address stablecoin,
        uint256 stablecoinAmount,
        uint256 timeoutSeconds
    ) external onlyAdmin {
        // Validate trade doesn't already exist
        if (trades[tradeId].tradeId != bytes32(0)) {
            revert TradeAlreadyExists(tradeId);
        }

        // Validate participants
        _validateParticipants(buyer, seller);

        // Validate token addresses
        if (assetToken == address(0) || stablecoin == address(0)) {
            revert ZeroAddress();
        }

        // Validate amounts
        if (assetAmount == 0 || stablecoinAmount == 0) {
            revert ZeroAmount();
        }

        // Validate timeout (between 1 hour and 7 days)
        if (timeoutSeconds < 3600 || timeoutSeconds > 604800) {
            revert InvalidTimeout();
        }

        // Calculate expiration timestamp
        uint256 expiresAt = block.timestamp + timeoutSeconds;

        // Create trade
        trades[tradeId] = Trade({
            tradeId: tradeId,
            buyer: buyer,
            seller: seller,
            assetToken: assetToken,
            assetAmount: assetAmount,
            stablecoin: stablecoin,
            stablecoinAmount: stablecoinAmount,
            createdAt: block.timestamp,
            expiresAt: expiresAt,
            status: TradeStatus.PENDING,
            buyerDeposited: false,
            sellerDeposited: false
        });

        emit TradeCreated(
            tradeId,
            buyer,
            seller,
            assetToken,
            stablecoin,
            assetAmount,
            stablecoinAmount,
            expiresAt,
            block.timestamp
        );
    }

    /**
     * @notice Deposit stablecoin into escrow for a trade
     * @param tradeId The trade ID
     * @dev Only the buyer can call this function
     * @dev Buyer must have approved this contract to spend stablecoin
     */
    function depositStablecoin(bytes32 tradeId) external {
        Trade storage trade = trades[tradeId];

        // Validate trade exists
        if (trade.tradeId == bytes32(0)) {
            revert TradeNotFound(tradeId);
        }

        // Validate trade status
        if (trade.status != TradeStatus.PENDING) {
            revert InvalidTradeStatus(trade.status, TradeStatus.PENDING);
        }

        // Validate caller is buyer
        if (msg.sender != trade.buyer) {
            revert NotBuyer(msg.sender);
        }

        // Validate not already deposited
        if (trade.buyerDeposited) {
            revert AlreadyDeposited();
        }

        // Validate trade not expired
        if (block.timestamp >= trade.expiresAt) {
            revert TradeExpired(tradeId);
        }

        // Transfer stablecoin from buyer to this contract
        IERC20(trade.stablecoin).safeTransferFrom(
            msg.sender,
            address(this),
            trade.stablecoinAmount
        );

        // Mark buyer as deposited
        trade.buyerDeposited = true;

        emit DepositReceived(
            tradeId,
            msg.sender,
            trade.stablecoinAmount,
            true, // isStablecoin
            block.timestamp
        );

        // Check if both deposits complete
        if (trade.sellerDeposited) {
            trade.status = TradeStatus.READY_FOR_SETTLEMENT;
            emit TradeReadyForSettlement(tradeId, block.timestamp);
        }
    }

    /**
     * @notice Deposit asset tokens into escrow for a trade
     * @param tradeId The trade ID
     * @dev Only the seller can call this function
     * @dev Seller must have approved this contract to spend asset tokens
     */
    function depositAssetToken(bytes32 tradeId) external {
        Trade storage trade = trades[tradeId];

        // Validate trade exists
        if (trade.tradeId == bytes32(0)) {
            revert TradeNotFound(tradeId);
        }

        // Validate trade status
        if (trade.status != TradeStatus.PENDING) {
            revert InvalidTradeStatus(trade.status, TradeStatus.PENDING);
        }

        // Validate caller is seller
        if (msg.sender != trade.seller) {
            revert NotSeller(msg.sender);
        }

        // Validate not already deposited
        if (trade.sellerDeposited) {
            revert AlreadyDeposited();
        }

        // Validate trade not expired
        if (block.timestamp >= trade.expiresAt) {
            revert TradeExpired(tradeId);
        }

        // Transfer asset tokens from seller to this contract
        IERC20(trade.assetToken).safeTransferFrom(
            msg.sender,
            address(this),
            trade.assetAmount
        );

        // Mark seller as deposited
        trade.sellerDeposited = true;

        emit DepositReceived(
            tradeId,
            msg.sender,
            trade.assetAmount,
            false, // isStablecoin
            block.timestamp
        );

        // Check if both deposits complete
        if (trade.buyerDeposited) {
            trade.status = TradeStatus.READY_FOR_SETTLEMENT;
            emit TradeReadyForSettlement(tradeId, block.timestamp);
        }
    }

    /**
     * @notice Execute atomic settlement — admin triggers once both parties have deposited
     * @param tradeId The trade ID
     * @dev Performs atomic swap: both transfers succeed or entire transaction reverts
     */
    function settle(bytes32 tradeId) external onlyAdmin {
        Trade storage trade = trades[tradeId];

        // Validate trade exists
        if (trade.tradeId == bytes32(0)) {
            revert TradeNotFound(tradeId);
        }

        // Validate trade status
        if (trade.status != TradeStatus.READY_FOR_SETTLEMENT) {
            revert InvalidTradeStatus(trade.status, TradeStatus.READY_FOR_SETTLEMENT);
        }

        // Validate trade not expired
        if (block.timestamp >= trade.expiresAt) {
            revert TradeExpired(tradeId);
        }

        // Validate both deposits are present
        if (!trade.buyerDeposited || !trade.sellerDeposited) {
            revert InvalidTradeStatus(trade.status, TradeStatus.READY_FOR_SETTLEMENT);
        }

        // Execute atomic settlement
        // Transfer stablecoin from contract to seller
        IERC20(trade.stablecoin).safeTransfer(trade.seller, trade.stablecoinAmount);

        // Transfer asset tokens from contract to buyer
        IERC20(trade.assetToken).safeTransfer(trade.buyer, trade.assetAmount);

        // Update trade status to SETTLED
        trade.status = TradeStatus.SETTLED;

        // Emit Settled event
        emit Settled(tradeId, trade.buyer, trade.seller, block.timestamp);
    }

    /**
     * @notice Refund escrowed assets after trade expiration
     * @param tradeId The trade ID
     * @dev Can be called by anyone after trade expires
     * @dev Returns stablecoin to buyer if deposited, asset tokens to seller if deposited
     * @dev Trade status transitions to REFUNDED
     */
    function refund(bytes32 tradeId) external {
        Trade storage trade = trades[tradeId];

        // Validate trade exists
        if (trade.tradeId == bytes32(0)) {
            revert TradeNotFound(tradeId);
        }

        // Validate trade is expired
        if (block.timestamp < trade.expiresAt) {
            revert TradeNotExpired(tradeId);
        }

        // Validate trade is not already settled
        if (trade.status == TradeStatus.SETTLED) {
            revert InvalidTradeStatus(trade.status, TradeStatus.PENDING);
        }

        // Validate trade is not already refunded
        if (trade.status == TradeStatus.REFUNDED) {
            revert InvalidTradeStatus(trade.status, TradeStatus.PENDING);
        }

        // Refund stablecoin to buyer if deposited
        if (trade.buyerDeposited) {
            IERC20(trade.stablecoin).safeTransfer(trade.buyer, trade.stablecoinAmount);
        }

        // Refund asset tokens to seller if deposited
        if (trade.sellerDeposited) {
            IERC20(trade.assetToken).safeTransfer(trade.seller, trade.assetAmount);
        }

        // Update trade status to REFUNDED
        trade.status = TradeStatus.REFUNDED;

        // Emit Refunded event
        emit Refunded(tradeId, block.timestamp);
    }

    /**
     * @notice Internal function to validate trade participants
     * @param buyer Buyer address
     * @param seller Seller address
     */
    function _validateParticipants(address buyer, address seller) internal view {
        if (buyer == address(0) || seller == address(0)) {
            revert ZeroAddress();
        }
        if (buyer == seller) {
            revert SameAddress();
        }
        if (!allowlist.isAllowlisted(buyer)) {
            revert NotAllowlisted(buyer);
        }
        if (!allowlist.isAllowlisted(seller)) {
            revert NotAllowlisted(seller);
        }
    }
}
