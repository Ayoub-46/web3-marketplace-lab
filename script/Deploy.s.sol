// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {MarketplaceRBAC} from "../src/MarketplaceRBAC.sol";
import {PolicyEngine} from "../src/PolicyEngine.sol";
import {MarketplaceABAC} from "../src/MarketplaceABAC.sol";

/**
 * @title DeployRBAC
 * @notice Deployment script for the standalone RBAC Marketplace.
 * @dev Intended for local Anvil testing.
 */
contract DeployRBAC is Script {
    // Anvil prefunded accounts (0-2)
    address admin = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address seller = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;
    address buyer = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;

    function run() external returns (MarketplaceRBAC) {
        // @custom:info Execution Context: By passing `admin` into startBroadcast, we ensure the deployment 
        // transaction is sent from the Anvil account that actually holds the admin privileges. 
        // Note: For testnets/mainnet, you would load a private key from an .env file here instead.
        vm.startBroadcast(admin);

        // Deploy the MarketplaceRBAC contract with initial roles
        MarketplaceRBAC rbac = new MarketplaceRBAC(admin, seller, buyer);

        // Stop broadcasting transactions
        vm.stopBroadcast();
        return rbac;
    }
}

/**
 * @title DeployABAC
 * @notice Orchestration script for the Attribute-Based Access Control architecture.
 * @dev Deploys the PolicyEngine first, then the Marketplace, and wires their permissions together.
 */
contract DeployABAC is Script {
    // Anvil prefunded accounts (0-2)
    address admin = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address seller = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;
    address buyer = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;

    function run() external returns (MarketplaceABAC) {
        // Start broadcasting AS the admin account to ensure AccessControl checks pass below.
        vm.startBroadcast(admin);

        // 1. Deploy the PolicyEngine 
        // @custom:info The admin address becomes the DEFAULT_ADMIN_ROLE of this contract.
        PolicyEngine policyEngine = new PolicyEngine(admin);

        // 2. Deploy the MarketplaceABAC with the address of the deployed PolicyEngine
        // @custom:info Dependency Injection in action. The Marketplace now knows where to ask for rules.
        MarketplaceABAC abac = new MarketplaceABAC(admin, address(policyEngine));

        // 3. Wiring: marketplace needs POLICY_ADMIN_ROLE to call recordWithdrawal in the Policy Engine
        // @custom:info Orchestration: Because the Marketplace needs to update state on the PolicyEngine 
        // (like recording a withdrawal cooldown), we must grant the Marketplace contract itself 
        // the POLICY_ADMIN_ROLE. Contracts are first-class citizens and can hold roles just like users!
        policyEngine.grantRole(policyEngine.POLICY_ADMIN_ROLE(), address(abac));
        
        // 4.Add seller and buyer roles
        abac.addSeller(seller);
        abac.addBuyer(buyer);

        // 5. set seller attributes
        policyEngine.setSellerAttrs(
            seller,
            5 ether,    // maxListingPrice
            80,          // reputationScore
            true       // isVerified
        );

        // 6. Set environment defaults
        policyEngine.setEnvAttrs(
            false,      // platformPaused
            10 ether,   // globalMaxPrice
            1 hours     // withdrawCooldown
        );

        // Stop broadcasting transactions
        vm.stopBroadcast();
        return abac;
    }
}
