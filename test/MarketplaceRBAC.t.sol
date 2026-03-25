// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {MarketplaceRBAC} from "../src/MarketplaceRBAC.sol";
import {DeployRBAC} from "../script/Deploy.s.sol";
import {Test} from "forge-std/Test.sol";

contract TestMarketPlaceRBAC is Test {
    // actors
    address admin = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address seller = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;
    address buyer = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;

    address eve = makeAddr("eve"); // unauthorized user

    MarketplaceRBAC public marketplace;
    DeployRBAC public deployer;

    function setUp() public {
        deployer = new DeployRBAC();
        marketplace = MarketplaceRBAC(deployer.run());

        // fund buyer with 10 ether
        vm.deal(buyer, 10 ether);
        // fund eve with 10 ether
        vm.deal(eve, 10 ether);
    }

    // Role Assignment Tests
    function testAdminHasAdminRole() public view {
        assertTrue(marketplace.hasRole(marketplace.ADMIN_ROLE(), admin));
    }

    function testSellerHasSellerRole() public view {
        assertTrue(marketplace.hasRole(marketplace.SELLER_ROLE(), seller));
    }

    function testBuyerHasBuyerRole() public view {
        assertTrue(marketplace.hasRole(marketplace.BUYER_ROLE(), buyer));
    }

    function testEveHasNoRoles() public view {
        assertFalse(marketplace.hasRole(marketplace.ADMIN_ROLE(), eve));
        assertFalse(marketplace.hasRole(marketplace.SELLER_ROLE(), eve));
        assertFalse(marketplace.hasRole(marketplace.BUYER_ROLE(), eve));
    }

    // test listItem()
    function testSellerCanListItem() public {
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test Item", 1 ether);

        MarketplaceRBAC.Item memory item = marketplace.getItem(itemId);
        assertEq(item.seller, seller);
        assertEq(item.name, "Test Item");
        assertEq(item.price, 1 ether);
        assertFalse(item.sold);
        assertTrue(item.active);
    }

    function testListItemRevertsForNonSeller() public {
        vm.prank(eve);
        vm.expectRevert();
        marketplace.listItem("Test Item", 1 ether);
    }

    function testListItemRevertsForBuyer() public {
        vm.prank(buyer);
        vm.expectRevert();
        marketplace.listItem("Test Item", 1 ether);
    }

    function testListItemRevertsOnZeroPrice() public {
        vm.prank(seller);
        vm.expectRevert("MarketplaceRBAC: price must be greater than 0");
        marketplace.listItem("Test Item", 0);
    }

    // test buyItem()

    function testBuyerCanBuyItem() public {
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test Item", 1 ether);

        vm.prank(buyer);
        marketplace.buyItem{value: 1 ether}(itemId);

        MarketplaceRBAC.Item memory item = marketplace.getItem(itemId);
        assertTrue(item.sold);
    }

    function testBuyItemRevertsForNonBuyer() public {
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test Item", 1 ether);

        vm.prank(eve);
        vm.expectRevert();
        marketplace.buyItem{value: 1 ether}(itemId);
    }

    function testBuyItemRevertsOnWrongPrice() public {
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test item", 1 ether);

        vm.prank(buyer);
        vm.expectRevert();
        marketplace.buyItem{value: 0.5 ether}(itemId);
    }

    function testBuyItemRevertsOnAlreadySoldItem() public {
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test item", 1 ether);

        vm.prank(buyer);
        marketplace.buyItem{value: 1 ether}(itemId);

        vm.prank(buyer);
        vm.expectRevert();
        marketplace.buyItem{value: 1 ether}(itemId);
    }

    // test withdrawFunds()
    function testSellerCanWithdrawAfterSale() public {
        vm.prank(seller);
        uint256 itemId = marketplace.listItem("Test item", 1 ether);

        vm.prank(buyer);
        marketplace.buyItem{value: 1 ether}(itemId);

        uint256 sellerBalanceBefore = seller.balance;

        vm.prank(seller);
        marketplace.withdrawFunds();

        uint256 sellerBalanceAfter = seller.balance;
        assertEq(sellerBalanceAfter, sellerBalanceBefore + 1 ether);
        assert(marketplace.sellerBalances(seller) == 0);
    }

    function testWithdrawFundsRevertsForNonSeller() public {
        vm.prank(eve);
        vm.expectRevert();
        marketplace.withdrawFunds();
    }

    // test banSeller()
    function testAdminCanBanSeller() public {
        vm.prank(admin);
        marketplace.banSeller(seller);

        assertFalse(marketplace.hasRole(marketplace.SELLER_ROLE(), seller));
    }

    function testBanSellerRevertsForNonAdmin() public {
        vm.prank(eve);
        vm.expectRevert();
        marketplace.banSeller(seller);
    }

    function testBannedSellerCannotListItems() public {
        vm.prank(admin);
        marketplace.banSeller(seller);

        vm.prank(seller);
        vm.expectRevert();
        marketplace.listItem("Test item", 1 ether);
    }

    // test admin's role delegation capabilities
    function testAdminCanGrantSellerRoleToNewAccount() public {
        address newSeller = makeAddr("newSeller");

        bytes32 sellerRole = marketplace.SELLER_ROLE();
        vm.prank(admin);
        marketplace.grantRole(sellerRole, newSeller);

        assertTrue(marketplace.hasRole(marketplace.SELLER_ROLE(), newSeller));
    }
}
