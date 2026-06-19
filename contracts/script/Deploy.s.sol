// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/ComplianceAllowlist.sol";
import "../src/MockUSDC.sol";
import "../src/TokenizedAsset.sol";
import "../src/DvPSettlement.sol";

/**
 * @title Deploy
 * @notice Deployment script for ClearSettle smart contracts to Sepolia testnet
 * @dev Run with: forge script script/Deploy.s.sol:Deploy --rpc-url $SEPOLIA_RPC_URL --broadcast --verify
 */
contract Deploy is Script {
    // Deployment addresses will be stored here
    ComplianceAllowlist public allowlist;
    MockUSDC public usdc;
    TokenizedAsset public tokenizedAsset;
    DvPSettlement public dvpSettlement;

    function run() external {
        // Load environment variables
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Start broadcasting transactions
        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy ComplianceAllowlist (no dependencies)
        console.log("Deploying ComplianceAllowlist...");
        allowlist = new ComplianceAllowlist();
        console.log("ComplianceAllowlist deployed at:", address(allowlist));

        // 2. Deploy MockUSDC (no dependencies)
        console.log("Deploying MockUSDC...");
        usdc = new MockUSDC();
        console.log("MockUSDC deployed at:", address(usdc));

        // 3. Deploy TokenizedAsset (depends on ComplianceAllowlist, deployer is owner)
        console.log("Deploying TokenizedAsset...");
        tokenizedAsset = new TokenizedAsset(
            "Tokenized Bond",
            "TBOND",
            address(allowlist),
            deployer
        );
        console.log("TokenizedAsset deployed at:", address(tokenizedAsset));

        // 4. Deploy DvPSettlement (depends on ComplianceAllowlist, deployer is admin)
        console.log("Deploying DvPSettlement...");
        dvpSettlement = new DvPSettlement(
            address(allowlist),
            deployer
        );
        console.log("DvPSettlement deployed at:", address(dvpSettlement));

        // Allowlist the DvPSettlement contract so tokens can be transferred into escrow
        allowlist.addToAllowlist(address(dvpSettlement));
        console.log("DvPSettlement added to allowlist");

        vm.stopBroadcast();

        // Log all deployed addresses
        console.log("\n=== Deployment Summary ===");
        console.log("ComplianceAllowlist:", address(allowlist));
        console.log("MockUSDC:", address(usdc));
        console.log("TokenizedAsset:", address(tokenizedAsset));
        console.log("DvPSettlement:", address(dvpSettlement));
        console.log("========================\n");

        // Save deployment addresses to JSON file
        saveDeploymentAddresses();
    }

    /**
     * @notice Saves deployment addresses to deployments.json in workspace root
     * @dev Uses vm.writeJson to create a JSON file with all contract addresses
     */
    function saveDeploymentAddresses() internal {
        string memory json = "deployments";

        vm.serializeAddress(json, "ComplianceAllowlist", address(allowlist));
        vm.serializeAddress(json, "MockUSDC", address(usdc));
        vm.serializeAddress(json, "TokenizedAsset", address(tokenizedAsset));
        string memory finalJson = vm.serializeAddress(json, "DvPSettlement", address(dvpSettlement));

        // Write to workspace root (one level up from contracts/)
        vm.writeJson(finalJson, "deployments.json");
        console.log("Deployment addresses saved to deployments.json");
    }
}
