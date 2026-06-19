// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "./ComplianceAllowlist.sol";

/**
 * @title TokenizedAsset
 * @notice ERC-20 token representing securities with transfer restrictions
 * @dev Only allowlisted addresses can mint, send, or receive tokens
 */
contract TokenizedAsset is ERC20, Ownable {
    ComplianceAllowlist public immutable allowlist;

    // Events
    event AllowlistUpdated(address indexed newAllowlist);

    // Errors
    error NotAllowlisted(address account);
    error ZeroAddress();

    /**
     * @notice Constructor initializes the token with name, symbol, and allowlist
     * @param name_ Token name (e.g., "ClearSettle Bond Token")
     * @param symbol_ Token symbol (e.g., "csBOND")
     * @param allowlist_ Address of the ComplianceAllowlist contract
     * @param initialOwner Address that will own the contract
     */
    constructor(
        string memory name_,
        string memory symbol_,
        address allowlist_,
        address initialOwner
    ) ERC20(name_, symbol_) Ownable(initialOwner) {
        if (allowlist_ == address(0)) {
            revert ZeroAddress();
        }
        if (initialOwner == address(0)) {
            revert ZeroAddress();
        }
        
        allowlist = ComplianceAllowlist(allowlist_);
    }

    /**
     * @notice Mint new tokens to an allowlisted address
     * @param to Address to mint tokens to
     * @param amount Amount of tokens to mint
     * @dev Only owner can mint
     * @dev Recipient must be on the allowlist
     */
    function mint(address to, uint256 amount) external onlyOwner {
        if (to == address(0)) {
            revert ZeroAddress();
        }
        if (!allowlist.isAllowlisted(to)) {
            revert NotAllowlisted(to);
        }
        
        _mint(to, amount);
    }

    /**
     * @notice Hook that is called before any token transfer
     * @param from Address sending tokens
     * @param to Address receiving tokens
     * @param amount Amount of tokens being transferred
     * @dev Overrides ERC20 _update to enforce allowlist restrictions
     * @dev Both sender and recipient must be allowlisted (except for minting/burning)
     */
    function _update(
        address from,
        address to,
        uint256 amount
    ) internal virtual override {
        // Allow minting (from == address(0))
        if (from != address(0)) {
            if (!allowlist.isAllowlisted(from)) {
                revert NotAllowlisted(from);
            }
        }
        
        // Allow burning (to == address(0))
        if (to != address(0)) {
            if (!allowlist.isAllowlisted(to)) {
                revert NotAllowlisted(to);
            }
        }
        
        super._update(from, to, amount);
    }
}
