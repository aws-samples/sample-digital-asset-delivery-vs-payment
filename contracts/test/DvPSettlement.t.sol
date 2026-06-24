// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/DvPSettlement.sol";
import "../src/ComplianceAllowlist.sol";
import "../src/TokenizedAsset.sol";
import "../src/MockUSDC.sol";

contract DvPSettlementTest is Test {
    DvPSettlement public settlement;
    ComplianceAllowlist public allowlist;
    TokenizedAsset public assetToken;
    MockUSDC public usdc;

    address public admin;
    address public buyer;
    address public seller;
    address public issuer;

    bytes4 internal constant BALANCE_OF_SELECTOR = bytes4(keccak256("balanceOf(address)"));

    function setUp() public {
        admin = address(this);
        buyer = address(0x1);
        seller = address(0x2);
        issuer = address(0x3);

        // Deploy allowlist
        allowlist = new ComplianceAllowlist();

        // Deploy tokens
        usdc = new MockUSDC();
        assetToken = new TokenizedAsset(
            "Test Bond",
            "BOND",
            address(allowlist),
            issuer
        );

        // Deploy settlement contract
        settlement = new DvPSettlement(
            address(allowlist),
            admin
        );

        // Add participants to allowlist (settlement contract must be allowlisted to hold tokens)
        allowlist.addToAllowlist(buyer);
        allowlist.addToAllowlist(seller);
        allowlist.addToAllowlist(issuer);
        allowlist.addToAllowlist(address(settlement));
    }

    /*//////////////////////////////////////////////////////////////
                        PROPERTY-BASED TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 36: Contract Initialization
     * @dev For any deployed DvP_Settlement_Contract, the contract should be
     * initialized with valid allowlist and admin addresses that are non-zero.
     */
    function testFuzz_ContractInitialization(
        address allowlistAddr,
        address adminAddr
    ) public {
        vm.assume(allowlistAddr != address(0));
        vm.assume(adminAddr != address(0));
        // Skip precompile addresses (0x1–0x9)
        vm.assume(uint160(allowlistAddr) > 9);

        // Deploy a mock allowlist at the address
        vm.etch(allowlistAddr, address(allowlist).code);

        DvPSettlement testSettlement = new DvPSettlement(
            allowlistAddr,
            adminAddr
        );

        // Assert: Contract should be initialized with correct values
        assertEq(address(testSettlement.allowlist()), allowlistAddr, "Allowlist address should match");
        assertEq(testSettlement.admin(), adminAddr, "Admin address should match");
    }

    /**
     * @notice Property test: Constructor reverts for zero allowlist
     */
    function testFuzz_Constructor_RevertsForZeroAllowlist(address adminAddr) public {
        vm.assume(adminAddr != address(0));

        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        new DvPSettlement(address(0), adminAddr);
    }

    /**
     * @notice Property test: Constructor reverts for zero admin
     */
    function testFuzz_Constructor_RevertsForZeroAdmin(address allowlistAddr) public {
        vm.assume(allowlistAddr != address(0));
        vm.assume(uint160(allowlistAddr) > 9); // Skip precompile addresses
        vm.etch(allowlistAddr, address(allowlist).code);

        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        new DvPSettlement(allowlistAddr, address(0));
    }

    /*//////////////////////////////////////////////////////////////
                            UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Constructor() public {
        assertEq(address(settlement.allowlist()), address(allowlist));
        assertEq(settlement.admin(), admin);
    }

    function test_Constructor_RevertsForZeroAllowlist() public {
        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        new DvPSettlement(address(0), admin);
    }

    function test_Constructor_RevertsForZeroAdmin() public {
        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        new DvPSettlement(address(allowlist), address(0));
    }

    function test_Constructor_EmitsAdminTransferredEvent() public {
        vm.expectEmit(true, true, false, false);
        emit DvPSettlement.AdminTransferred(address(0), admin);

        new DvPSettlement(address(allowlist), admin);
    }

    function test_TransferAdmin() public {
        address newAdmin = address(0x888);

        vm.expectEmit(true, true, false, false);
        emit DvPSettlement.AdminTransferred(admin, newAdmin);

        settlement.transferAdmin(newAdmin);

        assertEq(settlement.admin(), newAdmin);
    }

    function test_TransferAdmin_RevertsForZeroAddress() public {
        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        settlement.transferAdmin(address(0));
    }

    function test_TransferAdmin_RevertsForNonAdmin() public {
        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAuthorized.selector, buyer));
        settlement.transferAdmin(address(0x888));
    }

    function test_GetTrade_ReturnsEmptyForNonExistentTrade() public {
        bytes32 tradeId = keccak256("nonexistent");
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);

        assertEq(trade.tradeId, bytes32(0));
        assertEq(trade.buyer, address(0));
        assertEq(trade.seller, address(0));
    }

    /*//////////////////////////////////////////////////////////////
                    TRADE CREATION TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 10: On-Chain Trade Creation
     * For any trade created, calling getTrade(tradeId) should return a Trade
     * struct with status=PENDING and all parameters matching the creation request.
     */
    function testFuzz_OnChainTradeCreation(
        bytes32 tradeId,
        uint256 assetAmount,
        uint256 stablecoinAmount,
        uint256 timeoutSeconds
    ) public {
        // Bound inputs to valid ranges
        assetAmount = bound(assetAmount, 1, type(uint128).max);
        stablecoinAmount = bound(stablecoinAmount, 1, type(uint128).max);
        timeoutSeconds = bound(timeoutSeconds, 3600, 604800); // 1 hour to 7 days

        // Assume tradeId doesn't exist yet
        vm.assume(settlement.getTrade(tradeId).tradeId == bytes32(0));

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            assetAmount,
            address(usdc),
            stablecoinAmount,
            timeoutSeconds
        );

        // Get trade and verify all fields
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);

        assertEq(trade.tradeId, tradeId, "Trade ID should match");
        assertEq(trade.buyer, buyer, "Buyer should match");
        assertEq(trade.seller, seller, "Seller should match");
        assertEq(trade.assetToken, address(assetToken), "Asset token should match");
        assertEq(trade.assetAmount, assetAmount, "Asset amount should match");
        assertEq(trade.stablecoin, address(usdc), "Stablecoin should match");
        assertEq(trade.stablecoinAmount, stablecoinAmount, "Stablecoin amount should match");
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.PENDING), "Status should be PENDING");
        assertFalse(trade.buyerDeposited, "Buyer deposited should be false");
        assertFalse(trade.sellerDeposited, "Seller deposited should be false");
        assertEq(trade.expiresAt, block.timestamp + timeoutSeconds, "Expiration should be correct");
    }

    /**
     * @notice Property 24: Timeout Calculation
     * For any trade created with timeoutSeconds, trade.expiresAt should equal
     * trade.createdAt + timeoutSeconds.
     */
    function testFuzz_TimeoutCalculation(uint256 timeoutSeconds) public {
        timeoutSeconds = bound(timeoutSeconds, 3600, 604800);
        bytes32 tradeId = _createTradeId("timeout-test");

        uint256 beforeTimestamp = block.timestamp;

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            timeoutSeconds
        );

        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);

        assertEq(trade.createdAt, beforeTimestamp, "Created at should be block timestamp");
        assertEq(trade.expiresAt, beforeTimestamp + timeoutSeconds, "Expires at should be created + timeout");
        assertEq(trade.expiresAt - trade.createdAt, timeoutSeconds, "Timeout calculation should be correct");
    }

    /**
     * @notice Property test: Only admin can create trades
     */
    function testFuzz_OnlyAdminCanCreateTrade(address caller, bytes32 tradeId) public {
        vm.assume(caller != admin);
        vm.assume(settlement.getTrade(tradeId).tradeId == bytes32(0));

        vm.prank(caller);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAuthorized.selector, caller));
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    /*//////////////////////////////////////////////////////////////
                    TRADE CREATION UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_CreateTrade() public {
        bytes32 tradeId = _createTradeId("trade1");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400 // 24 hours
        );

        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);

        assertEq(trade.tradeId, tradeId);
        assertEq(trade.buyer, buyer);
        assertEq(trade.seller, seller);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.PENDING));
    }

    function test_CreateTrade_EmitsEvent() public {
        bytes32 tradeId = _createTradeId("trade2");
        uint256 expiresAt = block.timestamp + 86400;

        vm.expectEmit(true, true, true, true);
        emit DvPSettlement.TradeCreated(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            address(usdc),
            1000,
            1000 * 10**6,
            expiresAt,
            block.timestamp
        );

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForDuplicateTradeId() public {
        bytes32 tradeId = _createTradeId("trade3");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeAlreadyExists.selector, tradeId));
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForNonAllowlistedBuyer() public {
        address nonAllowlisted = address(0x999);
        bytes32 tradeId = _createTradeId("trade4");

        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAllowlisted.selector, nonAllowlisted));
        settlement.createTrade(
            tradeId,
            nonAllowlisted,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForNonAllowlistedSeller() public {
        address nonAllowlisted = address(0x999);
        bytes32 tradeId = _createTradeId("trade5");

        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAllowlisted.selector, nonAllowlisted));
        settlement.createTrade(
            tradeId,
            buyer,
            nonAllowlisted,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForSameBuyerAndSeller() public {
        bytes32 tradeId = _createTradeId("trade6");

        vm.expectRevert(DvPSettlement.SameAddress.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            buyer,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForZeroAssetAmount() public {
        bytes32 tradeId = _createTradeId("trade7");

        vm.expectRevert(DvPSettlement.ZeroAmount.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            0,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForZeroStablecoinAmount() public {
        bytes32 tradeId = _createTradeId("trade8");

        vm.expectRevert(DvPSettlement.ZeroAmount.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            0,
            86400
        );
    }

    function test_CreateTrade_RevertsForZeroAssetToken() public {
        bytes32 tradeId = _createTradeId("trade9");

        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(0),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForZeroStablecoin() public {
        bytes32 tradeId = _createTradeId("trade10");

        vm.expectRevert(DvPSettlement.ZeroAddress.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(0),
            1000 * 10**6,
            86400
        );
    }

    function test_CreateTrade_RevertsForTimeoutTooShort() public {
        bytes32 tradeId = _createTradeId("trade11");

        vm.expectRevert(DvPSettlement.InvalidTimeout.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3599 // Less than 1 hour
        );
    }

    function test_CreateTrade_RevertsForTimeoutTooLong() public {
        bytes32 tradeId = _createTradeId("trade12");

        vm.expectRevert(DvPSettlement.InvalidTimeout.selector);
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            604801 // More than 7 days
        );
    }

    function test_CreateTrade_RevertsForNonAdmin() public {
        bytes32 tradeId = _createTradeId("trade13");

        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAuthorized.selector, buyer));
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );
    }

    /*//////////////////////////////////////////////////////////////
                    DEPOSIT FUNCTION TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 14: Escrow Deposit Transfers
     * For any valid trade and deposit call, the DvP_Settlement_Contract balance
     * should increase by the exact deposit amount, and the depositor's balance
     * should decrease by the same amount.
     */
    function testFuzz_EscrowDepositTransfers(uint256 assetAmount, uint256 stablecoinAmount) public {
        assetAmount = bound(assetAmount, 1, type(uint64).max);
        stablecoinAmount = bound(stablecoinAmount, 1, type(uint64).max);

        bytes32 tradeId = _createTradeId("deposit-test");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            assetAmount,
            address(usdc),
            stablecoinAmount,
            86400
        );

        // Mint and approve tokens
        vm.prank(issuer);
        assetToken.mint(seller, assetAmount);
        usdc.mint(buyer, stablecoinAmount);

        // Test stablecoin deposit
        uint256 buyerBalanceBefore = usdc.balanceOf(buyer);
        uint256 contractBalanceBefore = usdc.balanceOf(address(settlement));

        vm.prank(buyer);
        usdc.approve(address(settlement), stablecoinAmount);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);

        assertEq(usdc.balanceOf(buyer), buyerBalanceBefore - stablecoinAmount, "Buyer balance should decrease");
        assertEq(usdc.balanceOf(address(settlement)), contractBalanceBefore + stablecoinAmount, "Contract balance should increase");

        // Test asset token deposit
        uint256 sellerBalanceBefore = assetToken.balanceOf(seller);
        uint256 contractAssetBalanceBefore = assetToken.balanceOf(address(settlement));

        vm.prank(seller);
        assetToken.approve(address(settlement), assetAmount);

        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        assertEq(assetToken.balanceOf(seller), sellerBalanceBefore - assetAmount, "Seller balance should decrease");
        assertEq(assetToken.balanceOf(address(settlement)), contractAssetBalanceBefore + assetAmount, "Contract asset balance should increase");
    }

    /**
     * @notice Property 15: Trade Status Transition to Ready
     * For any trade in PENDING status, when both buyerDeposited and sellerDeposited
     * become true, the trade status should transition to READY_FOR_SETTLEMENT.
     */
    function testFuzz_TradeStatusTransitionToReady(uint256 depositOrder) public {
        bytes32 tradeId = _createTradeId("status-test");
        depositOrder = bound(depositOrder, 0, 1);

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        // Setup tokens
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        // Deposit in different orders
        if (depositOrder == 0) {
            // Buyer first
            vm.prank(buyer);
            settlement.depositStablecoin(tradeId);

            DvPSettlement.Trade memory trade1 = settlement.getTrade(tradeId);
            assertEq(uint256(trade1.status), uint256(DvPSettlement.TradeStatus.PENDING), "Should still be PENDING");

            vm.prank(seller);
            settlement.depositAssetToken(tradeId);
        } else {
            // Seller first
            vm.prank(seller);
            settlement.depositAssetToken(tradeId);

            DvPSettlement.Trade memory trade1 = settlement.getTrade(tradeId);
            assertEq(uint256(trade1.status), uint256(DvPSettlement.TradeStatus.PENDING), "Should still be PENDING");

            vm.prank(buyer);
            settlement.depositStablecoin(tradeId);
        }

        // Verify final status
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.READY_FOR_SETTLEMENT), "Should be READY_FOR_SETTLEMENT");
        assertTrue(trade.buyerDeposited, "Buyer should be deposited");
        assertTrue(trade.sellerDeposited, "Seller should be deposited");
    }

    /*//////////////////////////////////////////////////////////////
                    DEPOSIT UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_DepositStablecoin() public {
        bytes32 tradeId = _createTradeId("deposit1");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);

        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertTrue(trade.buyerDeposited);
        assertEq(usdc.balanceOf(address(settlement)), 1000 * 10**6);
    }

    function test_DepositStablecoin_EmitsEvent() public {
        bytes32 tradeId = _createTradeId("deposit2");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        usdc.mint(buyer, 1000 * 10**6);
        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);

        vm.expectEmit(true, true, false, true);
        emit DvPSettlement.DepositReceived(tradeId, buyer, 1000 * 10**6, true, block.timestamp);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
    }

    function test_DepositAssetToken() public {
        bytes32 tradeId = _createTradeId("deposit3");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(issuer);
        assetToken.mint(seller, 1000);

        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertTrue(trade.sellerDeposited);
        assertEq(assetToken.balanceOf(address(settlement)), 1000);
    }

    function test_DepositAssetToken_EmitsEvent() public {
        bytes32 tradeId = _createTradeId("deposit4");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.expectEmit(true, true, false, true);
        emit DvPSettlement.DepositReceived(tradeId, seller, 1000, false, block.timestamp);

        vm.prank(seller);
        settlement.depositAssetToken(tradeId);
    }

    function test_BothDeposits_TransitionsToReady() public {
        bytes32 tradeId = _createTradeId("deposit5");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        // Setup
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        // Deposit stablecoin
        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);

        // Deposit asset - should emit TradeReadyForSettlement
        vm.expectEmit(true, false, false, true);
        emit DvPSettlement.TradeReadyForSettlement(tradeId, block.timestamp);

        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.READY_FOR_SETTLEMENT));
    }

    function test_DepositStablecoin_RevertsForNonExistentTrade() public {
        bytes32 tradeId = _createTradeId("nonexistent");

        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeNotFound.selector, tradeId));
        settlement.depositStablecoin(tradeId);
    }

    function test_DepositStablecoin_RevertsForNonBuyer() public {
        bytes32 tradeId = _createTradeId("deposit6");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(seller);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotBuyer.selector, seller));
        settlement.depositStablecoin(tradeId);
    }

    function test_DepositAssetToken_RevertsForNonSeller() public {
        bytes32 tradeId = _createTradeId("deposit7");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotSeller.selector, buyer));
        settlement.depositAssetToken(tradeId);
    }

    function test_DepositStablecoin_RevertsForExpiredTrade() public {
        bytes32 tradeId = _createTradeId("deposit8");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600 // 1 hour
        );

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        usdc.mint(buyer, 1000 * 10**6);
        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);

        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeExpired.selector, tradeId));
        settlement.depositStablecoin(tradeId);
    }

    function test_DepositAssetToken_RevertsForExpiredTrade() public {
        bytes32 tradeId = _createTradeId("deposit9");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(seller);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeExpired.selector, tradeId));
        settlement.depositAssetToken(tradeId);
    }

    /*//////////////////////////////////////////////////////////////
                    SETTLEMENT READINESS TESTS
    //////////////////////////////////////////////////////////////*/

    function test_CanSettle_ReturnsOkForReadyTrade() public {
        bytes32 tradeId = _createTradeId("can-settle-ok");
        _prepareReadyTrade(tradeId);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertTrue(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.OK));
    }

    function test_CanSettle_ReturnsTradeNotFound() public {
        bytes32 tradeId = _createTradeId("missing-trade");

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.TRADE_NOT_FOUND));
    }

    function test_CanSettle_ReturnsWrongStatus() public {
        bytes32 tradeId = _createTradeId("wrong-status");
        _prepareReadyTrade(tradeId);

        settlement.settle(tradeId);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.WRONG_STATUS));
    }

    function test_CanSettle_ReturnsExpired() public {
        bytes32 tradeId = _createTradeId("expired-ready");
        _prepareReadyTrade(tradeId);

        vm.warp(block.timestamp + 86401);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.EXPIRED));
    }

    function test_CanSettle_ReturnsMissingBuyerDeposit() public {
        bytes32 tradeId = _createTradeId("missing-buyer");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.MISSING_BUYER_DEPOSIT));
    }

    function test_CanSettle_ReturnsMissingSellerDeposit() public {
        bytes32 tradeId = _createTradeId("missing-seller");

        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        usdc.mint(buyer, 1000 * 10**6);
        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.MISSING_SELLER_DEPOSIT));
    }

    function test_CanSettle_ReturnsBuyerNotAllowlisted() public {
        bytes32 tradeId = _createTradeId("buyer-removed");
        _prepareReadyTrade(tradeId);

        allowlist.removeFromAllowlist(buyer);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.BUYER_NOT_ALLOWLISTED));
    }

    function test_CanSettle_ReturnsSellerNotAllowlisted() public {
        bytes32 tradeId = _createTradeId("seller-removed");
        _prepareReadyTrade(tradeId);

        allowlist.removeFromAllowlist(seller);

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.SELLER_NOT_ALLOWLISTED));
    }

    function test_CanSettle_ReturnsInsufficientStablecoinEscrow() public {
        bytes32 tradeId = _createTradeId("missing-stablecoin-escrow");
        _prepareReadyTrade(tradeId);

        vm.mockCall(
            address(usdc),
            abi.encodeWithSelector(BALANCE_OF_SELECTOR, address(settlement)),
            abi.encode(uint256(0))
        );

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.INSUFFICIENT_STABLECOIN_ESCROW));
    }

    function test_CanSettle_ReturnsInsufficientAssetEscrow() public {
        bytes32 tradeId = _createTradeId("missing-asset-escrow");
        _prepareReadyTrade(tradeId);

        vm.mockCall(
            address(assetToken),
            abi.encodeWithSelector(BALANCE_OF_SELECTOR, address(settlement)),
            abi.encode(uint256(0))
        );

        (bool ok, DvPSettlement.SettlementCheck reason) = settlement.canSettle(tradeId);

        assertFalse(ok);
        assertEq(uint256(reason), uint256(DvPSettlement.SettlementCheck.INSUFFICIENT_ASSET_ESCROW));
    }

    /*//////////////////////////////////////////////////////////////
                    SETTLEMENT EXECUTION TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 22: Settlement Authorization
     * For any settlement call, only the admin should be able to execute it.
     */
    function testFuzz_SettlementAuthorization(address caller) public {
        vm.assume(caller != admin);

        bytes32 tradeId = _createTradeId("settlement-test");

        // Create and prepare trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        // Setup tokens and deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Verify trade is ready
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.READY_FOR_SETTLEMENT));

        // Attempt to call settle from unauthorized address
        vm.prank(caller);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAuthorized.selector, caller));
        settlement.settle(tradeId);

        // Verify trade status unchanged
        trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.READY_FOR_SETTLEMENT));
    }

    /**
     * @notice Property 23: Atomic Settlement
     * For any settlement execution, either both transfers succeed and trade status
     * becomes SETTLED, or the entire transaction reverts.
     */
    function testFuzz_AtomicSettlement(
        uint256 assetAmount,
        uint256 stablecoinAmount
    ) public {
        assetAmount = bound(assetAmount, 1, type(uint64).max);
        stablecoinAmount = bound(stablecoinAmount, 1, type(uint64).max);

        bytes32 tradeId = _createTradeId("atomic-test");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            assetAmount,
            address(usdc),
            stablecoinAmount,
            86400
        );

        // Setup tokens and deposits
        vm.prank(issuer);
        assetToken.mint(seller, assetAmount);
        usdc.mint(buyer, stablecoinAmount);

        vm.prank(buyer);
        usdc.approve(address(settlement), stablecoinAmount);
        vm.prank(seller);
        assetToken.approve(address(settlement), assetAmount);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Record balances before settlement
        uint256 buyerAssetBefore = assetToken.balanceOf(buyer);
        uint256 sellerUsdcBefore = usdc.balanceOf(seller);
        uint256 contractAssetBefore = assetToken.balanceOf(address(settlement));
        uint256 contractUsdcBefore = usdc.balanceOf(address(settlement));

        // Execute settlement as admin
        settlement.settle(tradeId);

        // Verify atomic settlement: both transfers succeeded
        assertEq(assetToken.balanceOf(buyer), buyerAssetBefore + assetAmount, "Buyer should receive asset tokens");
        assertEq(usdc.balanceOf(seller), sellerUsdcBefore + stablecoinAmount, "Seller should receive stablecoin");
        assertEq(assetToken.balanceOf(address(settlement)), contractAssetBefore - assetAmount, "Contract asset balance should decrease");
        assertEq(usdc.balanceOf(address(settlement)), contractUsdcBefore - stablecoinAmount, "Contract USDC balance should decrease");

        // Verify trade status updated to SETTLED
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.SETTLED), "Trade should be SETTLED");
    }

    /*//////////////////////////////////////////////////////////////
                    SETTLEMENT UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Settle_SuccessfulSettlement() public {
        bytes32 tradeId = _createTradeId("settlement1");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        // Setup tokens and deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Execute settlement
        settlement.settle(tradeId);

        // Verify final balances
        assertEq(assetToken.balanceOf(buyer), 1000);
        assertEq(usdc.balanceOf(seller), 1000 * 10**6);
        assertEq(assetToken.balanceOf(address(settlement)), 0);
        assertEq(usdc.balanceOf(address(settlement)), 0);

        // Verify trade status
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.SETTLED));
    }

    function test_Settle_EmitsSettledEvent() public {
        bytes32 tradeId = _createTradeId("settlement2");

        // Create and prepare trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Expect Settled event
        vm.expectEmit(true, true, true, true);
        emit DvPSettlement.Settled(tradeId, buyer, seller, block.timestamp);

        settlement.settle(tradeId);
    }

    function test_Settle_RevertsForUnauthorizedCaller() public {
        bytes32 tradeId = _createTradeId("settlement3");

        // Create and prepare trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Attempt settlement from unauthorized address
        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.NotAuthorized.selector, buyer));
        settlement.settle(tradeId);
    }

    function test_Settle_RevertsForNonExistentTrade() public {
        bytes32 tradeId = _createTradeId("nonexistent");

        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeNotFound.selector, tradeId));
        settlement.settle(tradeId);
    }

    function test_Settle_RevertsForWrongStatus() public {
        bytes32 tradeId = _createTradeId("settlement4");

        // Create trade but don't deposit
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.expectRevert(
            abi.encodeWithSelector(
                DvPSettlement.InvalidTradeStatus.selector,
                DvPSettlement.TradeStatus.PENDING,
                DvPSettlement.TradeStatus.READY_FOR_SETTLEMENT
            )
        );
        settlement.settle(tradeId);
    }

    function test_Settle_RevertsForExpiredTrade() public {
        bytes32 tradeId = _createTradeId("settlement5");

        // Create trade with short timeout
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600 // 1 hour
        );

        // Setup deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeExpired.selector, tradeId));
        settlement.settle(tradeId);
    }

    function test_Settle_AtomicityOnTransferFailure() public {
        bytes32 tradeId = _createTradeId("settlement6");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        // Setup: buyer deposits but seller doesn't have enough tokens
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);

        // Mint only partial amount to seller
        vm.prank(issuer);
        assetToken.mint(seller, 500); // Only half the required amount

        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);

        // This will fail because seller doesn't have enough tokens
        vm.prank(seller);
        vm.expectRevert(); // SafeERC20 will revert
        settlement.depositAssetToken(tradeId);

        // Verify trade is still in PENDING state (deposit failed)
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.PENDING));
    }

    /*//////////////////////////////////////////////////////////////
                    REFUND PROPERTY-BASED TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 25: Timeout-Gated Refund
     * For any trade, calling refund() should succeed if and only if
     * block.timestamp >= trade.expiresAt and trade.status is not SETTLED.
     */
    function testFuzz_TimeoutGatedRefund(
        uint256 timeoutSeconds,
        uint256 timeWarp
    ) public {
        timeoutSeconds = bound(timeoutSeconds, 3600, 604800); // 1 hour to 7 days
        timeWarp = bound(timeWarp, 0, 1000000); // Up to ~11.5 days

        bytes32 tradeId = _createTradeId("refund-timeout-test");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            timeoutSeconds
        );

        // Setup and make deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Get trade to check expiration
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);

        // Warp time
        vm.warp(block.timestamp + timeWarp);

        // Try to refund
        if (block.timestamp >= trade.expiresAt) {
            // Should succeed - trade is expired
            settlement.refund(tradeId);

            // Verify status is REFUNDED
            trade = settlement.getTrade(tradeId);
            assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED), "Trade should be REFUNDED");
        } else {
            // Should fail - trade not expired yet
            vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeNotExpired.selector, tradeId));
            settlement.refund(tradeId);
        }
    }

    /**
     * @notice Property 26: Conditional Refund Transfers
     * For any refund call, stablecoin should be returned to buyer if and only if
     * buyerDeposited=true, and asset tokens returned to seller if sellerDeposited=true.
     */
    function testFuzz_ConditionalRefundTransfers(
        bool buyerDeposits,
        bool sellerDeposits,
        uint256 assetAmount,
        uint256 stablecoinAmount
    ) public {
        assetAmount = bound(assetAmount, 1, type(uint64).max);
        stablecoinAmount = bound(stablecoinAmount, 1, type(uint64).max);

        bytes32 tradeId = _createTradeId("refund-conditional-test");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            assetAmount,
            address(usdc),
            stablecoinAmount,
            3600 // 1 hour
        );

        // Setup tokens
        vm.prank(issuer);
        assetToken.mint(seller, assetAmount);
        usdc.mint(buyer, stablecoinAmount);

        // Record initial balances
        uint256 buyerUsdcBefore = usdc.balanceOf(buyer);
        uint256 sellerAssetBefore = assetToken.balanceOf(seller);

        // Conditionally make deposits
        if (buyerDeposits) {
            vm.prank(buyer);
            usdc.approve(address(settlement), stablecoinAmount);
            vm.prank(buyer);
            settlement.depositStablecoin(tradeId);
        }

        if (sellerDeposits) {
            vm.prank(seller);
            assetToken.approve(address(settlement), assetAmount);
            vm.prank(seller);
            settlement.depositAssetToken(tradeId);
        }

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Execute refund
        settlement.refund(tradeId);

        // Verify conditional transfers
        if (buyerDeposits) {
            assertEq(usdc.balanceOf(buyer), buyerUsdcBefore, "Buyer should receive stablecoin back");
        } else {
            assertEq(usdc.balanceOf(buyer), buyerUsdcBefore, "Buyer balance should be unchanged");
        }

        if (sellerDeposits) {
            assertEq(assetToken.balanceOf(seller), sellerAssetBefore, "Seller should receive asset tokens back");
        } else {
            assertEq(assetToken.balanceOf(seller), sellerAssetBefore, "Seller balance should be unchanged");
        }

        // Verify trade status is REFUNDED
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED), "Trade should be REFUNDED");
    }

    /**
     * @notice Property 27: Refund Status Transition
     * For any successful refund call, the trade status should transition to REFUNDED.
     */
    function testFuzz_RefundStatusTransition(
        uint256 assetAmount,
        uint256 stablecoinAmount,
        uint256 timeoutSeconds
    ) public {
        assetAmount = bound(assetAmount, 1, type(uint64).max);
        stablecoinAmount = bound(stablecoinAmount, 1, type(uint64).max);
        timeoutSeconds = bound(timeoutSeconds, 3600, 604800);

        bytes32 tradeId = _createTradeId("refund-status-test");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            assetAmount,
            address(usdc),
            stablecoinAmount,
            timeoutSeconds
        );

        // Verify initial status is PENDING
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.PENDING), "Initial status should be PENDING");

        // Fast forward past expiration
        vm.warp(block.timestamp + timeoutSeconds + 1);

        // Execute refund
        settlement.refund(tradeId);

        // Verify status transitioned to REFUNDED
        trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED), "Status should transition to REFUNDED");
    }

    /*//////////////////////////////////////////////////////////////
                        REFUND UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Refund_WithBothDeposits() public {
        bytes32 tradeId = _createTradeId("refund1");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600 // 1 hour
        );

        // Setup tokens and deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Execute refund
        settlement.refund(tradeId);

        // Verify refunds
        assertEq(usdc.balanceOf(buyer), 1000 * 10**6, "Buyer should receive stablecoin back");
        assertEq(assetToken.balanceOf(seller), 1000, "Seller should receive asset tokens back");

        // Verify trade status
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED));
    }

    function test_Refund_WithOnlyBuyerDeposit() public {
        bytes32 tradeId = _createTradeId("refund2");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // Only buyer deposits
        usdc.mint(buyer, 1000 * 10**6);
        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Execute refund
        settlement.refund(tradeId);

        // Verify only buyer gets refund
        assertEq(usdc.balanceOf(buyer), 1000 * 10**6, "Buyer should receive stablecoin back");
        assertEq(assetToken.balanceOf(seller), 0, "Seller should have no tokens");

        // Verify trade status
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED));
    }

    function test_Refund_WithOnlySellerDeposit() public {
        bytes32 tradeId = _createTradeId("refund3");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // Only seller deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Execute refund
        settlement.refund(tradeId);

        // Verify only seller gets refund
        assertEq(usdc.balanceOf(buyer), 0, "Buyer should have no USDC");
        assertEq(assetToken.balanceOf(seller), 1000, "Seller should receive asset tokens back");

        // Verify trade status
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED));
    }

    function test_Refund_WithNoDeposits() public {
        bytes32 tradeId = _createTradeId("refund4");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // No deposits made

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Execute refund (should succeed even with no deposits)
        settlement.refund(tradeId);

        // Verify no transfers occurred
        assertEq(usdc.balanceOf(buyer), 0, "Buyer should have no USDC");
        assertEq(assetToken.balanceOf(seller), 0, "Seller should have no tokens");

        // Verify trade status
        DvPSettlement.Trade memory trade = settlement.getTrade(tradeId);
        assertEq(uint256(trade.status), uint256(DvPSettlement.TradeStatus.REFUNDED));
    }

    function test_Refund_RevertsBeforeTimeout() public {
        bytes32 tradeId = _createTradeId("refund5");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // Try to refund before timeout
        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeNotExpired.selector, tradeId));
        settlement.refund(tradeId);
    }

    function test_Refund_RevertsForSettledTrade() public {
        bytes32 tradeId = _createTradeId("refund6");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        // Setup and complete deposits
        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);

        // Settle the trade
        settlement.settle(tradeId);

        // Fast forward past expiration
        vm.warp(block.timestamp + 86401);

        // Try to refund settled trade
        vm.expectRevert(
            abi.encodeWithSelector(
                DvPSettlement.InvalidTradeStatus.selector,
                DvPSettlement.TradeStatus.SETTLED,
                DvPSettlement.TradeStatus.PENDING
            )
        );
        settlement.refund(tradeId);
    }

    function test_Refund_RevertsForAlreadyRefundedTrade() public {
        bytes32 tradeId = _createTradeId("refund7");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Execute refund
        settlement.refund(tradeId);

        // Try to refund again
        vm.expectRevert(
            abi.encodeWithSelector(
                DvPSettlement.InvalidTradeStatus.selector,
                DvPSettlement.TradeStatus.REFUNDED,
                DvPSettlement.TradeStatus.PENDING
            )
        );
        settlement.refund(tradeId);
    }

    function test_Refund_RevertsForNonExistentTrade() public {
        bytes32 tradeId = _createTradeId("nonexistent");

        vm.expectRevert(abi.encodeWithSelector(DvPSettlement.TradeNotFound.selector, tradeId));
        settlement.refund(tradeId);
    }

    function test_Refund_EmitsRefundedEvent() public {
        bytes32 tradeId = _createTradeId("refund8");

        // Create trade
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            3600
        );

        // Fast forward past expiration
        vm.warp(block.timestamp + 3601);

        // Expect Refunded event
        vm.expectEmit(true, false, false, true);
        emit DvPSettlement.Refunded(tradeId, block.timestamp);

        // Execute refund
        settlement.refund(tradeId);
    }

    /*//////////////////////////////////////////////////////////////
                        HELPER FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    function _createTradeId(string memory seed) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(seed));
    }

    function _prepareReadyTrade(bytes32 tradeId) internal {
        settlement.createTrade(
            tradeId,
            buyer,
            seller,
            address(assetToken),
            1000,
            address(usdc),
            1000 * 10**6,
            86400
        );

        vm.prank(issuer);
        assetToken.mint(seller, 1000);
        usdc.mint(buyer, 1000 * 10**6);

        vm.prank(buyer);
        usdc.approve(address(settlement), 1000 * 10**6);
        vm.prank(seller);
        assetToken.approve(address(settlement), 1000);

        vm.prank(buyer);
        settlement.depositStablecoin(tradeId);
        vm.prank(seller);
        settlement.depositAssetToken(tradeId);
    }
}
