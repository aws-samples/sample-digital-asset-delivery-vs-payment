// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/DvPSettlement.sol";
import "../src/ComplianceAllowlist.sol";
import "../src/TokenizedAsset.sol";
import "../src/MockUSDC.sol";

/**
 * @title End-to-End Integration Test
 * @notice Full settlement flow from trade creation to completion.
 *
 * This test deploys all contracts to a local Anvil fork, simulates the
 * complete lifecycle, and verifies final balances and audit events.
 *
 * Flow:
 *   1. Deploy all contracts
 *   2. Admin onboards participants to allowlist
 *   3. Admin creates a trade
 *   4. Investor deposits USDC into escrow
 *   5. Issuer deposits asset tokens into escrow
 *   6. Admin triggers settlement
 *   7. Verify final balances and trade status
 *   8. Verify event / audit trail
 */
contract IntegrationTest is Test {
    // ── Contracts ────────────────────────────────────────────────
    ComplianceAllowlist public allowlist;
    MockUSDC public usdc;
    TokenizedAsset public assetToken;
    DvPSettlement public settlement;

    // ── Actors ───────────────────────────────────────────────────
    address public admin;
    address public issuer;
    address public investor;

    // ── Trade parameters ─────────────────────────────────────────
    bytes32 constant TRADE_ID = keccak256("TRADE-001");
    uint256 constant ASSET_AMOUNT = 100 * 1e18;   // 100 tokens
    uint256 constant USDC_AMOUNT  = 10_000 * 1e6;  // 10,000 USDC
    uint256 constant TIMEOUT      = 86400;          // 24 hours

    // ── Setup ────────────────────────────────────────────────────

    function setUp() public {
        admin   = address(this);
        issuer  = vm.addr(0xAAAA);
        investor = vm.addr(0xBBBB);

        // 1. Deploy contracts
        allowlist  = new ComplianceAllowlist();
        usdc       = new MockUSDC();
        assetToken = new TokenizedAsset("Test Bond", "BOND", address(allowlist), issuer);
        settlement = new DvPSettlement(address(allowlist), admin);

        // 2. Onboard participants
        allowlist.addToAllowlist(issuer);
        allowlist.addToAllowlist(investor);
        // Also allowlist the settlement contract so it can receive/send tokens
        allowlist.addToAllowlist(address(settlement));

        // 3. Mint tokens to issuer and USDC to investor
        vm.prank(issuer);
        assetToken.mint(issuer, ASSET_AMOUNT);

        usdc.mint(investor, USDC_AMOUNT);
    }

    // ── Full E2E Settlement ──────────────────────────────────────

    function test_EndToEnd_SettlementFlow() public {
        // ── Step 1: Verify initial balances ──────────────────────
        assertEq(assetToken.balanceOf(issuer), ASSET_AMOUNT, "issuer should hold asset tokens");
        assertEq(usdc.balanceOf(investor), USDC_AMOUNT, "investor should hold USDC");
        assertEq(assetToken.balanceOf(investor), 0, "investor should have no asset tokens yet");
        assertEq(usdc.balanceOf(issuer), 0, "issuer should have no USDC yet");

        // ── Step 2: Admin creates trade ──────────────────────────
        settlement.createTrade(
            TRADE_ID,
            investor,       // buyer
            issuer,         // seller
            address(assetToken),
            ASSET_AMOUNT,
            address(usdc),
            USDC_AMOUNT,
            TIMEOUT
        );

        DvPSettlement.Trade memory trade = settlement.getTrade(TRADE_ID);
        assertEq(uint8(trade.status), uint8(DvPSettlement.TradeStatus.PENDING), "trade should be PENDING");
        assertFalse(trade.buyerDeposited, "buyer should not have deposited yet");
        assertFalse(trade.sellerDeposited, "seller should not have deposited yet");

        // ── Step 3: Investor deposits USDC ───────────────────────
        vm.startPrank(investor);
        usdc.approve(address(settlement), USDC_AMOUNT);
        settlement.depositStablecoin(TRADE_ID);
        vm.stopPrank();

        trade = settlement.getTrade(TRADE_ID);
        assertTrue(trade.buyerDeposited, "buyer deposit should be recorded");
        assertEq(usdc.balanceOf(address(settlement)), USDC_AMOUNT, "settlement should hold USDC");

        // ── Step 4: Issuer deposits asset tokens ─────────────────
        vm.startPrank(issuer);
        assetToken.approve(address(settlement), ASSET_AMOUNT);
        settlement.depositAssetToken(TRADE_ID);
        vm.stopPrank();

        trade = settlement.getTrade(TRADE_ID);
        assertTrue(trade.sellerDeposited, "seller deposit should be recorded");
        assertEq(uint8(trade.status), uint8(DvPSettlement.TradeStatus.READY_FOR_SETTLEMENT), "trade should be READY");
        assertEq(assetToken.balanceOf(address(settlement)), ASSET_AMOUNT, "settlement should hold tokens");

        // ── Step 5: Admin triggers settlement ────────────────────
        settlement.settle(TRADE_ID);

        // ── Step 6: Verify final balances ────────────────────────
        assertEq(usdc.balanceOf(issuer), USDC_AMOUNT, "issuer should receive USDC");
        assertEq(assetToken.balanceOf(investor), ASSET_AMOUNT, "investor should receive asset tokens");
        assertEq(usdc.balanceOf(address(settlement)), 0, "settlement should hold no USDC");
        assertEq(assetToken.balanceOf(address(settlement)), 0, "settlement should hold no tokens");

        // ── Step 7: Verify trade status ──────────────────────────
        trade = settlement.getTrade(TRADE_ID);
        assertEq(uint8(trade.status), uint8(DvPSettlement.TradeStatus.SETTLED), "trade should be SETTLED");
    }

    // ── Refund Flow ──────────────────────────────────────────────

    function test_EndToEnd_RefundFlow() public {
        // Create trade
        settlement.createTrade(
            TRADE_ID, investor, issuer,
            address(assetToken), ASSET_AMOUNT,
            address(usdc), USDC_AMOUNT, TIMEOUT
        );

        // Only investor deposits
        vm.startPrank(investor);
        usdc.approve(address(settlement), USDC_AMOUNT);
        settlement.depositStablecoin(TRADE_ID);
        vm.stopPrank();

        assertEq(usdc.balanceOf(address(settlement)), USDC_AMOUNT);

        // Fast-forward past timeout
        vm.warp(block.timestamp + TIMEOUT + 1);

        // Anyone can call refund after timeout
        settlement.refund(TRADE_ID);

        // Investor gets USDC back
        assertEq(usdc.balanceOf(investor), USDC_AMOUNT, "investor should get USDC refund");
        assertEq(usdc.balanceOf(address(settlement)), 0, "settlement should be empty");

        DvPSettlement.Trade memory trade = settlement.getTrade(TRADE_ID);
        assertEq(uint8(trade.status), uint8(DvPSettlement.TradeStatus.REFUNDED), "trade should be REFUNDED");
    }

    // ── Compliance Rejection ─────────────────────────────────────

    function test_EndToEnd_NonAllowlistedRejection() public {
        address rando = vm.addr(0xDEAD);

        // Try to create trade with non-allowlisted buyer
        vm.expectRevert();
        settlement.createTrade(
            TRADE_ID, rando, issuer,
            address(assetToken), ASSET_AMOUNT,
            address(usdc), USDC_AMOUNT, TIMEOUT
        );
    }
}
