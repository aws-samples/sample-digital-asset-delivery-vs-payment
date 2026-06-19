// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/ComplianceAllowlist.sol";

contract ComplianceAllowlistTest is Test {
    ComplianceAllowlist public allowlist;
    address public admin;
    address public user1;
    address public user2;

    function setUp() public {
        admin = address(this);
        user1 = address(0x1);
        user2 = address(0x2);
        allowlist = new ComplianceAllowlist();
    }

    /*//////////////////////////////////////////////////////////////
                        PROPERTY-BASED TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Property 2: Allowlist Registration
     * @dev Feature: clearsettle, Property 2: Allowlist Registration
     * @dev Validates: Requirements 1.2, 1.5
     * 
     * For any approved participant, adding them to the Compliance_Allowlist 
     * should result in isAllowlisted(address) returning true, and should 
     * emit an AddressAllowlisted event.
     */
    function testFuzz_AllowlistRegistration(address participant) public {
        // Assume participant is not zero address (handled by contract)
        vm.assume(participant != address(0));
        
        // Expect the AddressAllowlisted event
        vm.expectEmit(true, false, false, true);
        emit ComplianceAllowlist.AddressAllowlisted(participant, block.timestamp);
        
        // Add participant to allowlist
        allowlist.addToAllowlist(participant);
        
        // Assert: isAllowlisted should return true
        assertTrue(allowlist.isAllowlisted(participant), "Participant should be allowlisted");
        
        // Assert: allowlisted mapping should be true
        assertTrue(allowlist.allowlisted(participant), "Allowlisted mapping should be true");
    }

    /**
     * @notice Property test: Removing from allowlist should make isAllowlisted return false
     */
    function testFuzz_AllowlistRemoval(address participant) public {
        vm.assume(participant != address(0));
        
        // First add the participant
        allowlist.addToAllowlist(participant);
        assertTrue(allowlist.isAllowlisted(participant));
        
        // Expect the AddressRemoved event
        vm.expectEmit(true, false, false, true);
        emit ComplianceAllowlist.AddressRemoved(participant, block.timestamp);
        
        // Remove participant from allowlist
        allowlist.removeFromAllowlist(participant);
        
        // Assert: isAllowlisted should return false
        assertFalse(allowlist.isAllowlisted(participant), "Participant should not be allowlisted");
        assertFalse(allowlist.allowlisted(participant), "Allowlisted mapping should be false");
    }

    /**
     * @notice Property test: Only admin can add to allowlist
     */
    function testFuzz_OnlyAdminCanAdd(address participant, address caller) public {
        vm.assume(participant != address(0));
        vm.assume(caller != admin);
        
        // Attempt to add from non-admin address should revert
        vm.prank(caller);
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAuthorized.selector, caller));
        allowlist.addToAllowlist(participant);
        
        // Participant should not be allowlisted
        assertFalse(allowlist.isAllowlisted(participant));
    }

    /**
     * @notice Property test: Only admin can remove from allowlist
     */
    function testFuzz_OnlyAdminCanRemove(address participant, address caller) public {
        vm.assume(participant != address(0));
        vm.assume(caller != admin);
        
        // First add the participant as admin
        allowlist.addToAllowlist(participant);
        
        // Attempt to remove from non-admin address should revert
        vm.prank(caller);
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAuthorized.selector, caller));
        allowlist.removeFromAllowlist(participant);
        
        // Participant should still be allowlisted
        assertTrue(allowlist.isAllowlisted(participant));
    }

    /*//////////////////////////////////////////////////////////////
                            UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Constructor() public {
        assertEq(allowlist.admin(), admin, "Admin should be deployer");
    }

    function test_AddToAllowlist() public {
        allowlist.addToAllowlist(user1);
        assertTrue(allowlist.isAllowlisted(user1));
    }

    function test_AddToAllowlist_EmitsEvent() public {
        vm.expectEmit(true, false, false, true);
        emit ComplianceAllowlist.AddressAllowlisted(user1, block.timestamp);
        allowlist.addToAllowlist(user1);
    }

    function test_AddToAllowlist_RevertsForZeroAddress() public {
        vm.expectRevert(ComplianceAllowlist.ZeroAddress.selector);
        allowlist.addToAllowlist(address(0));
    }

    function test_AddToAllowlist_RevertsForDuplicate() public {
        allowlist.addToAllowlist(user1);
        
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.AlreadyAllowlisted.selector, user1));
        allowlist.addToAllowlist(user1);
    }

    function test_AddToAllowlist_RevertsForNonAdmin() public {
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAuthorized.selector, user1));
        allowlist.addToAllowlist(user2);
    }

    function test_RemoveFromAllowlist() public {
        allowlist.addToAllowlist(user1);
        allowlist.removeFromAllowlist(user1);
        assertFalse(allowlist.isAllowlisted(user1));
    }

    function test_RemoveFromAllowlist_EmitsEvent() public {
        allowlist.addToAllowlist(user1);
        
        vm.expectEmit(true, false, false, true);
        emit ComplianceAllowlist.AddressRemoved(user1, block.timestamp);
        allowlist.removeFromAllowlist(user1);
    }

    function test_RemoveFromAllowlist_RevertsForNonAllowlisted() public {
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAllowlisted.selector, user1));
        allowlist.removeFromAllowlist(user1);
    }

    function test_RemoveFromAllowlist_RevertsForNonAdmin() public {
        allowlist.addToAllowlist(user1);
        
        vm.prank(user2);
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAuthorized.selector, user2));
        allowlist.removeFromAllowlist(user1);
    }

    function test_IsAllowlisted_ReturnsFalseForNonAllowlisted() public {
        assertFalse(allowlist.isAllowlisted(user1));
    }

    function test_TransferAdmin() public {
        address newAdmin = address(0x999);
        
        vm.expectEmit(true, true, false, true);
        emit ComplianceAllowlist.AdminTransferred(admin, newAdmin);
        allowlist.transferAdmin(newAdmin);
        
        assertEq(allowlist.admin(), newAdmin);
    }

    function test_TransferAdmin_RevertsForZeroAddress() public {
        vm.expectRevert(ComplianceAllowlist.ZeroAddress.selector);
        allowlist.transferAdmin(address(0));
    }

    function test_TransferAdmin_RevertsForNonAdmin() public {
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAuthorized.selector, user1));
        allowlist.transferAdmin(user2);
    }

    function test_NewAdminCanAddToAllowlist() public {
        address newAdmin = address(0x999);
        allowlist.transferAdmin(newAdmin);
        
        vm.prank(newAdmin);
        allowlist.addToAllowlist(user1);
        
        assertTrue(allowlist.isAllowlisted(user1));
    }

    function test_OldAdminCannotAddAfterTransfer() public {
        address newAdmin = address(0x999);
        allowlist.transferAdmin(newAdmin);
        
        vm.expectRevert(abi.encodeWithSelector(ComplianceAllowlist.NotAuthorized.selector, admin));
        allowlist.addToAllowlist(user1);
    }
}
