// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {MarketplaceABAC} from "../src/MarketplaceABAC.sol";
import {DeployABAC} from "../script/Deploy.s.sol";
import {PolicyEngine} from "../src/PolicyEngine.sol";

contract TestMarketPlaceABAC is Test {
    // actors
    address admin = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address seller = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;
    address buyer = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;

    address eve = makeAddr("eve"); // unauthorized user

    MarketplaceABAC public marketplace;
    DeployABAC public deployer;

    function setUp() public {
        deployer = new DeployABAC();
        marketplace = MarketplaceABAC(deployer.run());

        // fund buyer with 10 ether
        vm.deal(buyer, 10 ether);
        // fund eve with 10 ether
        vm.deal(eve, 10 ether);
    }

    // PolicyEngine: canList()

    function testCanList_VerifiedSeller() public view {
        (bool allowed, string memory reason) = marketplace.i_policyEngine().canList(seller, 1 ether);
        assertTrue(allowed, reason);
    }

    function testCanList_UnverifiedSellerBlocked() public view {
        (bool allowed, ) = marketplace.i_policyEngine().canList(eve, 1 ether);
        assertFalse(allowed);
    }

    function testCanList_PriceAboveSellerCap() public view {
        (bool allowed, ) = marketplace.i_policyEngine().canList(seller, 10 ether); // allice cap is 5 ether
        assertFalse(allowed);
    }

    function testCanList_PriceAboveGlobalCap() public view {
        (bool allowed, ) = marketplace.i_policyEngine().canList(seller, 100 ether); // global cap is 50 ether
        assertFalse(allowed);
    }

    function testCanList_ZeroPriceBlocked() public view {
        (bool allowed, ) = marketplace.i_policyEngine().canList(seller, 0); // price must be > 0
        assertFalse(allowed);
    }

    function testCanList_PausedPlatform() public {
        // First, pause the platform via the Policy Engine
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(admin);
        engine.setEnvAttrs(true, 50 ether, 1 days); // pause platform

        // Now attempt to list an item
        (bool allowed, string memory reason) = marketplace.i_policyEngine().canList(seller, 1 ether);
        assertFalse(allowed);
        assertEq(reason, "Policy: Platform is paused");
    }

    // PolicyEngine: canBuy()
    function _listItemForSale(uint256 price) internal returns (uint256 itemId) {
        vm.prank(seller);
        itemId = marketplace.listItem("Test Item", price);
        
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(admin);
        engine.setItemAttrs(itemId, block.timestamp, block.timestamp + 1 days, 0);   
    }

    function testCanBuy_WithinSaleWindow() public {
        uint256 itemId = _listItemForSale(1 ether);

        (bool allowed, string memory reason) = marketplace.i_policyEngine().canBuy(itemId, 100);
        assertTrue(allowed, reason);
    }

    function testCanBuy_BeforeSaleStartBlocked() public {
        uint256 itemId = _listItemForSale(1 ether);

        // Set sale to start in the future
        PolicyEngine engine = marketplace.i_policyEngine();
        
        vm.prank(admin);
        engine.setItemAttrs(itemId, block.timestamp + 1 days, block.timestamp + 2 days, 0); 

        (bool allowed, string memory reason) = marketplace.i_policyEngine().canBuy(itemId, 100);
        assertFalse(allowed);
        assertEq(reason, "Policy: sale has not started");
    }

    function testCanBuy_AfterSaleEndBlocked() public {
        uint256 itemId = _listItemForSale(1 ether);

        // Set sale to have already ended
        PolicyEngine engine = marketplace.i_policyEngine();
        
        vm.prank(admin);
        engine.setItemAttrs(itemId, block.timestamp , block.timestamp + 1 hours, 0); 

        // Fast-forward time by 2 hours
        vm.warp(block.timestamp + 2 hours);

        (bool allowed, string memory reason) = marketplace.i_policyEngine().canBuy(itemId, 100);
        assertFalse(allowed);
        assertEq(reason, "Policy: sale has ended");
    }

    function testCanBuy_InsufficientReputationBlocked() public {
        uint256 itemId = _listItemForSale(1 ether);

        // Set minimum reputation score to 50
        PolicyEngine engine = marketplace.i_policyEngine();
        
        vm.prank(admin);
        engine.setItemAttrs(itemId, block.timestamp, block.timestamp + 1 days, 90); // min rep 90

        (bool allowed, string memory reason) = marketplace.i_policyEngine().canBuy(itemId, 50); // buyer rep is 50
        assertFalse(allowed);
        assertEq(reason, "Policy: Buyer reputation too low");
    }

    // PolicyEngine: canWithdraw()

    function testCanWithdraw_noPreviousWithdraw() public view {
        (bool allowed, string memory reason) = marketplace.i_policyEngine().canWithdraw(seller);
        assertTrue(allowed, reason);
    }

    function testCanWithdraw_CooldownNotElapsed() public {
        // Record a withdrawal for the seller
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(address(marketplace)); // Marketplace contract has POLICY_ADMIN_ROLE
        engine.recordWithdrawal(seller);

        // Attempt to withdraw again immediately
        (bool allowed, string memory reason) = marketplace.i_policyEngine().canWithdraw(seller);
        assertFalse(allowed);
        assertEq(reason, "Policy: Withdrawal cooldown active");
    }

    function testCanWithdraw_CooldownElapsed() public {
        // Record a withdrawal for the seller
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(address(marketplace)); // Marketplace contract has POLICY_ADMIN_ROLE
        engine.recordWithdrawal(seller);

        // Fast-forward time by 2 hours (cooldown is 1 hour)
        vm.warp(block.timestamp + 2 hours);

        // Attempt to withdraw again
        (bool allowed, string memory reason) = marketplace.i_policyEngine().canWithdraw(seller);
        assertTrue(allowed, reason);
    }

    // MarketplaceABAC: end-to-end flows
    function testE2EVerifiedSellerCanListAndSell() public {
        // Seller lists an item
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test Item", 1 ether);

        // Admin sets item attributes to allow purchase
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(admin);
        engine.setItemAttrs(itemId, block.timestamp, block.timestamp + 1 days, 0); 

        // Buyer purchases the item
        vm.prank(buyer);
        marketplace.buyItem{value: 1 ether}(itemId);

        assertEq(marketplace.sellerBalances(seller), 1 ether);

        // Verify item is marked as sold
        MarketplaceABAC.Item memory item = marketplace.getItem(itemId);
        assertTrue(item.sold);
    }

    function testE2EWithdrawAfterCooldown() public {
        // Seller lists an item
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test Item", 1 ether);

        // Admin sets item attributes to allow purchase
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(admin);
        engine.setItemAttrs(itemId, block.timestamp, block.timestamp + 1 days, 0); 

        // Buyer purchases the item
        vm.prank(buyer);
        marketplace.buyItem{value: 1 ether}(itemId);

        // Withdraw immediately (no cooldown applies)
        uint256 beforeBalance = seller.balance;
        vm.prank(seller);
        marketplace.withdrawFunds();
        assertEq(seller.balance, beforeBalance + 1 ether);

        // Second withdrawal should be blocked by cooldown
        vm.prank(seller);
        uint256 itemId2 = marketplace.listItem("Test Item 2", 5 ether);
        vm.prank(admin);
        engine.setItemAttrs(itemId2, block.timestamp, block.timestamp + 1 days, 0); 
        vm.prank(buyer);
        marketplace.buyItem{value: 5 ether}(itemId2);

        vm.prank(seller);
        vm.expectRevert("Policy: Withdrawal cooldown active");
        marketplace.withdrawFunds();

        // Fast-forward time by 2 hours
        vm.warp(block.timestamp + 2 hours);
        vm.prank(seller);
        marketplace.withdrawFunds();
        assertEq(seller.balance, beforeBalance + 6 ether);
    }

    function testE2EUnverifiedSellerBlockedFromListing() public {
        // Eve is unverified and should be blocked from listing
        vm.prank(eve);
        vm.expectRevert();
        marketplace.listItem("Unauthorized Item", 1 ether);
    }

    // Dynamic attribute update 
    /**
     * @dev This test shows the core advantage of ABAC over RBAC:
     *      access decisions change dynamically when an attribute changes,
     *      without granting or revoking any role.
     */
    function testDynamicAttributeUpdate() public {
        // Charlie is blocked initially
        address charlie = makeAddr("charlie");
        vm.deal(charlie, 10 ether);
        vm.prank(admin);
        marketplace.addSeller(charlie); // charlie has SELLER_ROLE but is unverified

        (bool allowedBefore, ) = marketplace.i_policyEngine().canList(charlie, 1 ether);
        assertFalse(allowedBefore);

        // admin updates a single attribute
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(admin);
        engine.setSellerAttrs(charlie, 5 ether, 50, true); 

        // charlie can now list items without any role change
        (bool allowedAfter, string memory reason) = engine.canList(charlie, 1 ether);
        assertTrue(allowedAfter, reason);
    }

    function testDynamicAttributeUpdate_PausingPlatform() public {
        // Initially, seller can list items
        (bool allowedBefore, ) = marketplace.i_policyEngine().canList(seller, 1 ether);
        assertTrue(allowedBefore);

        // admin pauses the platform
        PolicyEngine engine = marketplace.i_policyEngine();
        vm.prank(admin);
        engine.setEnvAttrs(true, 50 ether, 1 days); // pause platform

        // Now the seller is blocked from listing, without any role changes
        (bool allowedAfter, string memory reason) = engine.canList(seller, 1 ether);
        assertFalse(allowedAfter);
        assertEq(reason, "Policy: Platform is paused");
    }
}