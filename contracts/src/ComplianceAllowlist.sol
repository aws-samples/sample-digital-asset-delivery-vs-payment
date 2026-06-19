// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/**
 * @title ComplianceAllowlist
 * @notice Maintains on-chain registry of KYC/KYB verified wallet addresses
 * @dev Only admin can add or remove addresses from the allowlist
 */
contract ComplianceAllowlist {
    // State variables
    mapping(address => bool) public allowlisted;
    address public admin;

    // Events
    event AddressAllowlisted(address indexed participant, uint256 timestamp);
    event AddressRemoved(address indexed participant, uint256 timestamp);
    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);

    // Errors
    error NotAuthorized(address caller);
    error ZeroAddress();
    error AlreadyAllowlisted(address participant);
    error NotAllowlisted(address participant);

    // Modifiers
    modifier onlyAdmin() {
        if (msg.sender != admin) {
            revert NotAuthorized(msg.sender);
        }
        _;
    }

    /**
     * @notice Constructor sets the deployer as initial admin
     */
    constructor() {
        admin = msg.sender;
        emit AdminTransferred(address(0), msg.sender);
    }

    /**
     * @notice Add an address to the allowlist
     * @param participant Address to add to allowlist
     * @dev Only admin can call this function
     * @dev Emits AddressAllowlisted event
     */
    function addToAllowlist(address participant) external onlyAdmin {
        if (participant == address(0)) {
            revert ZeroAddress();
        }
        if (allowlisted[participant]) {
            revert AlreadyAllowlisted(participant);
        }

        allowlisted[participant] = true;
        emit AddressAllowlisted(participant, block.timestamp);
    }

    /**
     * @notice Remove an address from the allowlist
     * @param participant Address to remove from allowlist
     * @dev Only admin can call this function
     * @dev Emits AddressRemoved event
     */
    function removeFromAllowlist(address participant) external onlyAdmin {
        if (!allowlisted[participant]) {
            revert NotAllowlisted(participant);
        }

        allowlisted[participant] = false;
        emit AddressRemoved(participant, block.timestamp);
    }

    /**
     * @notice Check if an address is allowlisted
     * @param participant Address to check
     * @return bool True if address is allowlisted, false otherwise
     */
    function isAllowlisted(address participant) external view returns (bool) {
        return allowlisted[participant];
    }

    /**
     * @notice Transfer admin role to a new address
     * @param newAdmin Address of the new admin
     * @dev Only current admin can call this function
     */
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) {
            revert ZeroAddress();
        }

        address previousAdmin = admin;
        admin = newAdmin;
        emit AdminTransferred(previousAdmin, newAdmin);
    }
}
