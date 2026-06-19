// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/MockUSDC.sol";

contract MockUSDCTest is Test {
    MockUSDC public usdc;
    
    address public user1;
    address public user2;

    function setUp() public {
        user1 = address(0x1);
        user2 = address(0x2);
        
        usdc = new MockUSDC();
    }

    /*//////////////////////////////////////////////////////////////
                            UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Constructor() public {
        assertEq(usdc.name(), "Mock USDC");
        assertEq(usdc.symbol(), "USDC");
        assertEq(usdc.decimals(), 6);
        assertEq(usdc.totalSupply(), 0);
    }

    function test_Decimals() public {
        assertEq(usdc.decimals(), 6, "Should have 6 decimals like real USDC");
    }

    function test_Mint_SucceedsForAnyAddress() public {
        usdc.mint(user1, 1000 * 10**6); // 1000 USDC
        
        assertEq(usdc.balanceOf(user1), 1000 * 10**6);
        assertEq(usdc.totalSupply(), 1000 * 10**6);
    }

    function test_Mint_AnyoneCanMint() public {
        // user1 mints to themselves
        vm.prank(user1);
        usdc.mint(user1, 500 * 10**6);
        
        // user2 mints to themselves
        vm.prank(user2);
        usdc.mint(user2, 300 * 10**6);
        
        assertEq(usdc.balanceOf(user1), 500 * 10**6);
        assertEq(usdc.balanceOf(user2), 300 * 10**6);
        assertEq(usdc.totalSupply(), 800 * 10**6);
    }

    function test_Mint_EmitsTransferEvent() public {
        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(address(0), user1, 1000 * 10**6);
        
        usdc.mint(user1, 1000 * 10**6);
    }

    function test_Transfer_Works() public {
        usdc.mint(user1, 1000 * 10**6);
        
        vm.prank(user1);
        usdc.transfer(user2, 500 * 10**6);
        
        assertEq(usdc.balanceOf(user1), 500 * 10**6);
        assertEq(usdc.balanceOf(user2), 500 * 10**6);
    }

    function test_Approve_Works() public {
        usdc.mint(user1, 1000 * 10**6);
        
        vm.prank(user1);
        usdc.approve(user2, 500 * 10**6);
        
        assertEq(usdc.allowance(user1, user2), 500 * 10**6);
    }

    function test_TransferFrom_WorksWithApproval() public {
        usdc.mint(user1, 1000 * 10**6);
        
        vm.prank(user1);
        usdc.approve(user2, 500 * 10**6);
        
        vm.prank(user2);
        usdc.transferFrom(user1, user2, 500 * 10**6);
        
        assertEq(usdc.balanceOf(user1), 500 * 10**6);
        assertEq(usdc.balanceOf(user2), 500 * 10**6);
    }

    function test_ERC20_StandardFunctions() public {
        usdc.mint(user1, 1000 * 10**6);
        
        // Test balanceOf
        assertEq(usdc.balanceOf(user1), 1000 * 10**6);
        
        // Test totalSupply
        assertEq(usdc.totalSupply(), 1000 * 10**6);
        
        // Test name
        assertEq(usdc.name(), "Mock USDC");
        
        // Test symbol
        assertEq(usdc.symbol(), "USDC");
    }

    function test_MultipleMints_IncreaseSupply() public {
        usdc.mint(user1, 1000 * 10**6);
        usdc.mint(user2, 2000 * 10**6);
        
        assertEq(usdc.totalSupply(), 3000 * 10**6);
        assertEq(usdc.balanceOf(user1), 1000 * 10**6);
        assertEq(usdc.balanceOf(user2), 2000 * 10**6);
    }

    function test_MintToZeroAddress_Reverts() public {
        vm.expectRevert();
        usdc.mint(address(0), 1000 * 10**6);
    }

    /*//////////////////////////////////////////////////////////////
                        PROPERTY-BASED TESTS
    //////////////////////////////////////////////////////////////*/

    function testFuzz_Mint(address to, uint256 amount) public {
        vm.assume(to != address(0));
        amount = bound(amount, 0, type(uint128).max);
        
        usdc.mint(to, amount);
        
        assertEq(usdc.balanceOf(to), amount);
        assertEq(usdc.totalSupply(), amount);
    }

    function testFuzz_Transfer(address from, address to, uint256 mintAmount, uint256 transferAmount) public {
        vm.assume(from != address(0) && to != address(0));
        vm.assume(from != to);
        mintAmount = bound(mintAmount, 1, type(uint128).max);
        transferAmount = bound(transferAmount, 1, mintAmount);
        
        usdc.mint(from, mintAmount);
        
        vm.prank(from);
        usdc.transfer(to, transferAmount);
        
        assertEq(usdc.balanceOf(from), mintAmount - transferAmount);
        assertEq(usdc.balanceOf(to), transferAmount);
    }

    function testFuzz_ApproveAndTransferFrom(
        address owner,
        address spender,
        address recipient,
        uint256 amount
    ) public {
        vm.assume(owner != address(0) && spender != address(0) && recipient != address(0));
        vm.assume(owner != spender && owner != recipient);
        amount = bound(amount, 1, type(uint128).max);
        
        usdc.mint(owner, amount);
        
        vm.prank(owner);
        usdc.approve(spender, amount);
        
        vm.prank(spender);
        usdc.transferFrom(owner, recipient, amount);
        
        assertEq(usdc.balanceOf(owner), 0);
        assertEq(usdc.balanceOf(recipient), amount);
    }

    function testFuzz_Decimals_AlwaysSix(uint256) public {
        assertEq(usdc.decimals(), 6);
    }
}
