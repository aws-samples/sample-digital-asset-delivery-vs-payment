// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/**
 * @title MockUSDC
 * @notice Test stablecoin for settlement (mimics USDC interface)
 * @dev Public mint function for testnet convenience
 * @dev Uses 6 decimals to match real USDC
 */
contract MockUSDC is ERC20 {
    /**
     * @notice Constructor initializes the token with USDC-like properties
     */
    constructor() ERC20("Mock USDC", "USDC") {}

    /**
     * @notice Returns 6 decimals to match real USDC
     * @return uint8 Number of decimals (6)
     */
    function decimals() public pure override returns (uint8) {
        return 6;
    }

    /**
     * @notice Mint tokens to any address (public for testnet convenience)
     * @param to Address to mint tokens to
     * @param amount Amount of tokens to mint (in 6 decimal format)
     * @dev Anyone can mint on testnet for easy testing
     */
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
