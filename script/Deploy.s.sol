// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {MarketplaceRBAC} from "../src/MarketplaceRBAC.sol";

contract DeployRBAC is Script {
    // Anvil prefunded accounts (0-2)
    address admin = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address seller = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;
    address buyer = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;

    function run() external returns (MarketplaceRBAC) {
        // Start broadcasting transactions
        vm.startBroadcast();

        // Deploy the MarketplaceRBAC contract with initial roles
        MarketplaceRBAC rbac = new MarketplaceRBAC(admin, seller, buyer);

        // Stop broadcasting transactions
        vm.stopBroadcast();
        return rbac;
    }
}
