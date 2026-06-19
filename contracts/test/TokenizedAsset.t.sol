// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/TokenizedAsset.sol";
import "../src/ComplianceAllowlist.sol";

contract TokenizedAssetTest is Test {
    TokenizedAsset public token;
    ComplianceAllowlist public allowlist;
    
    address public owner;
    address public user1;
    address public user2;
    address public user3;

    function setUp() public {
        owner = address(this);
        user1 = address(0x1);
        user2 = address(0x2);
        user3 = address(0x3);
        
        // Deploy allowlist
        allowlist = new ComplianceAllowlist();
        
        // Deploy token
        token = new TokenizedAsset(
            "ClearSettle Bond Token",
            "csBOND",
            address(allowlist),
            owner
        );
    }

    /*//////////////////////////////////////////////////////////////
                        PROPERTY-BASED TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 5: Allowlist-Gated Minting
     * @dev Feature: clearsettle, Property 5: Allowlist-Gated Minting
     * @dev Validates: Requirements 2.1
     * 
     * For any address attempting to mint tokens, the Tokenized_Asset contract 
     * should succeed if and only if the address is on the Compliance_Allowlist.
     */
    function testFuzz_AllowlistGatedMinting(address recipient, uint256 amount) public {
        // Bound amount to reasonable range
        amount = bound(amount, 1, type(uint128).max);
        vm.assume(recipient != address(0));
        
        // Case 1: Recipient is NOT on allowlist - should revert
        vm.expectRevert(abi.encodeWithSelector(TokenizedAsset.NotAllowlisted.selector, recipient));
        token.mint(recipient, amount);
        
        // Case 2: Add recipient to allowlist - should succeed
        allowlist.addToAllowlist(recipient);
        token.mint(recipient, amount);
        
        // Assert: Recipient should have the minted tokens
        assertEq(token.balanceOf(recipient), amount, "Recipient should have minted tokens");
        assertEq(token.totalSupply(), amount, "Total supply should equal minted amount");
    }

    /**
     * @notice Property 6: Allowlist-Gated Transfers
     * @dev Feature: clearsettle, Property 6: Allowlist-Gated Transfers
     * @dev Validates: Requirements 2.2
     * 
     * For any token transfer, the Tokenized_Asset contract should succeed 
     * if and only if both sender and recipient are on the Compliance_Allowlist.
     */
    function testFuzz_AllowlistGatedTransfers(
        address sender,
        address recipient,
        uint256 mintAmount,
        uint256 transferAmount
    ) public {
        // Setup assumptions
        vm.assume(sender != address(0) && recipient != address(0));
        vm.assume(sender != recipient);
        mintAmount = bound(mintAmount, 1, type(uint128).max);
        transferAmount = bound(transferAmount, 1, mintAmount);
        
        // Add sender to allowlist and mint tokens
        allowlist.addToAllowlist(sender);
        token.mint(sender, mintAmount);
        
        // Case 1: Recipient NOT on allowlist - transfer should revert
        vm.prank(sender);
        vm.expectRevert(abi.encodeWithSelector(TokenizedAsset.NotAllowlisted.selector, recipient));
        token.transfer(recipient, transferAmount);
        
        // Case 2: Add recipient to allowlist - transfer should succeed
        allowlist.addToAllowlist(recipient);
        
        vm.prank(sender);
        token.transfer(recipient, transferAmount);
        
        // Assert: Balances should be updated correctly
        assertEq(token.balanceOf(recipient), transferAmount, "Recipient should have transferred tokens");
        assertEq(token.balanceOf(sender), mintAmount - transferAmount, "Sender balance should decrease");
    }

    /**
     * @notice Property 7: Token Balance Consistency
     * @dev Feature: clearsettle, Property 7: Token Balance Consistency
     * @dev Validates: Requirements 2.4
     * 
     * For any sequence of mints and transfers, querying balanceOf for an address 
     * should return the sum of tokens minted to that address plus tokens received 
     * minus tokens sent.
     */
    function testFuzz_TokenBalanceConsistency(
        address addr1,
        address addr2,
        uint256 mint1,
        uint256 mint2,
        uint256 transfer1
    ) public {
        // Setup
        vm.assume(addr1 != address(0) && addr2 != address(0));
        vm.assume(addr1 != addr2);
        mint1 = bound(mint1, 1, type(uint64).max);
        mint2 = bound(mint2, 1, type(uint64).max);
        transfer1 = bound(transfer1, 1, mint1);
        
        // Add both to allowlist
        allowlist.addToAllowlist(addr1);
        allowlist.addToAllowlist(addr2);
        
        // Mint to addr1
        token.mint(addr1, mint1);
        assertEq(token.balanceOf(addr1), mint1);
        
        // Mint to addr2
        token.mint(addr2, mint2);
        assertEq(token.balanceOf(addr2), mint2);
        
        // Transfer from addr1 to addr2
        vm.prank(addr1);
        token.transfer(addr2, transfer1);
        
        // Assert: Balance consistency
        assertEq(
            token.balanceOf(addr1),
            mint1 - transfer1,
            "addr1 balance should be mint - transfer"
        );
        assertEq(
            token.balanceOf(addr2),
            mint2 + transfer1,
            "addr2 balance should be mint + received"
        );
        assertEq(
            token.totalSupply(),
            mint1 + mint2,
            "Total supply should equal sum of mints"
        );
    }

    /**
     * @notice Property test: Removing from allowlist prevents transfers
     */
    function testFuzz_RemovalPreventsTransfers(address user, uint256 amount) public {
        vm.assume(user != address(0));
        amount = bound(amount, 1, type(uint128).max);
        
        // Add to allowlist and mint
        allowlist.addToAllowlist(user);
        token.mint(user, amount);
        
        // Remove from allowlist
        allowlist.removeFromAllowlist(user);
        
        // Attempt to transfer should revert
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(TokenizedAsset.NotAllowlisted.selector, user));
        token.transfer(address(0x999), 1);
    }

    /*//////////////////////////////////////////////////////////////
                            UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Constructor() public {
        assertEq(token.name(), "ClearSettle Bond Token");
        assertEq(token.symbol(), "csBOND");
        assertEq(address(token.allowlist()), address(allowlist));
        assertEq(token.owner(), owner);
    }

    function test_Constructor_RevertsForZeroAllowlist() public {
        vm.expectRevert(TokenizedAsset.ZeroAddress.selector);
        new TokenizedAsset("Test", "TST", address(0), owner);
    }

    function test_Constructor_RevertsForZeroOwner() public {
        // OpenZeppelin v5 Ownable validates before our custom check runs
        vm.expectRevert(abi.encodeWithSelector(bytes4(keccak256("OwnableInvalidOwner(address)")), address(0)));
        new TokenizedAsset("Test", "TST", address(allowlist), address(0));
    }

    function test_Mint_SucceedsForAllowlistedAddress() public {
        allowlist.addToAllowlist(user1);
        token.mint(user1, 1000);
        
        assertEq(token.balanceOf(user1), 1000);
        assertEq(token.totalSupply(), 1000);
    }

    function test_Mint_RevertsForNonAllowlistedAddress() public {
        vm.expectRevert(abi.encodeWithSelector(TokenizedAsset.NotAllowlisted.selector, user1));
        token.mint(user1, 1000);
    }

    function test_Mint_RevertsForZeroAddress() public {
        vm.expectRevert(TokenizedAsset.ZeroAddress.selector);
        token.mint(address(0), 1000);
    }

    function test_Mint_RevertsForNonOwner() public {
        allowlist.addToAllowlist(user1);
        
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        token.mint(user1, 1000);
    }

    function test_Mint_EmitsTransferEvent() public {
        allowlist.addToAllowlist(user1);
        
        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(address(0), user1, 1000);
        token.mint(user1, 1000);
    }

    function test_Transfer_SucceedsForAllowlistedAddresses() public {
        allowlist.addToAllowlist(user1);
        allowlist.addToAllowlist(user2);
        
        token.mint(user1, 1000);
        
        vm.prank(user1);
        token.transfer(user2, 500);
        
        assertEq(token.balanceOf(user1), 500);
        assertEq(token.balanceOf(user2), 500);
    }

    function test_Transfer_RevertsForNonAllowlistedSender() public {
        allowlist.addToAllowlist(user1);
        allowlist.addToAllowlist(user2);
        
        token.mint(user1, 1000);
        
        // Remove sender from allowlist
        allowlist.removeFromAllowlist(user1);
        
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(TokenizedAsset.NotAllowlisted.selector, user1));
        token.transfer(user2, 500);
    }

    function test_Transfer_RevertsForNonAllowlistedRecipient() public {
        allowlist.addToAllowlist(user1);
        token.mint(user1, 1000);
        
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(TokenizedAsset.NotAllowlisted.selector, user2));
        token.transfer(user2, 500);
    }

    function test_Transfer_EmitsTransferEvent() public {
        allowlist.addToAllowlist(user1);
        allowlist.addToAllowlist(user2);
        token.mint(user1, 1000);
        
        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(user1, user2, 500);
        
        vm.prank(user1);
        token.transfer(user2, 500);
    }

    function test_TransferFrom_SucceedsWithApproval() public {
        allowlist.addToAllowlist(user1);
        allowlist.addToAllowlist(user2);
        allowlist.addToAllowlist(user3);
        
        token.mint(user1, 1000);
        
        // user1 approves user3 to spend tokens
        vm.prank(user1);
        token.approve(user3, 500);
        
        // user3 transfers from user1 to user2
        vm.prank(user3);
        token.transferFrom(user1, user2, 500);
        
        assertEq(token.balanceOf(user1), 500);
        assertEq(token.balanceOf(user2), 500);
    }

    function test_Approve_Works() public {
        allowlist.addToAllowlist(user1);
        token.mint(user1, 1000);
        
        vm.prank(user1);
        token.approve(user2, 500);
        
        assertEq(token.allowance(user1, user2), 500);
    }

    function test_ERC20_StandardFunctions() public {
        allowlist.addToAllowlist(user1);
        token.mint(user1, 1000);
        
        // Test balanceOf
        assertEq(token.balanceOf(user1), 1000);
        
        // Test totalSupply
        assertEq(token.totalSupply(), 1000);
        
        // Test decimals
        assertEq(token.decimals(), 18);
    }

    function test_MultipleMintsIncreaseSupply() public {
        allowlist.addToAllowlist(user1);
        allowlist.addToAllowlist(user2);
        
        token.mint(user1, 1000);
        token.mint(user2, 2000);
        
        assertEq(token.totalSupply(), 3000);
        assertEq(token.balanceOf(user1), 1000);
        assertEq(token.balanceOf(user2), 2000);
    }
}
