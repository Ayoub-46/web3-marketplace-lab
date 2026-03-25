// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {PolicyEngine} from "./PolicyEngine.sol";

/**
 * @title MarketplaceABAC
 * @notice The core marketplace contract utilizing Attribute-Based Access Control via an external Policy Engine.
 * @dev Integrates with `PolicyEngine` to validate actions before altering state or transferring funds.
 * @custom:info Architecture - Dependency Injection: By passing the Policy Engine address in the constructor rather than hardcoding it, 
 * we decouple the two systems. If we ever need to deploy a `MarketplaceV2`, we can simply point it to the existing `PolicyEngine` address.
 */
contract MarketplaceABAC is AccessControl {

    bytes32 public constant ADMIN_ROLE  = keccak256("ADMIN_ROLE");
    bytes32 public constant SELLER_ROLE = keccak256("SELLER_ROLE");
    bytes32 public constant BUYER_ROLE  = keccak256("BUYER_ROLE");

    /**
     * @custom:info Gas Optimization - Immutable Variables: The `immutable` keyword means `i_policyEngine` is set exactly once during deployment. 
     * Instead of storing this address in a standard storage slot (which costs gas to read via `SLOAD` every time we use it), 
     * the compiler embeds the address directly into the contract's deployed bytecode. This saves significant gas on every transaction.
     * The `i_` prefix is a common naming convention to denote immutable variables.
     */
    PolicyEngine public immutable i_policyEngine;

    struct Item {
        uint256 id;
        string name;
        uint256 price;
        address seller;
        bool sold;
        bool active;
    }

    mapping(uint256 => Item) public items;
    mapping(address => uint256) public sellerBalances;
    uint256 private _nextItemId;

    event ItemListed(uint256 indexed itemId, string name, uint256 price, address indexed seller);
    event FundsWithdrawn(address indexed seller, uint256 amount);
    event ItemPurchased(uint256 indexed itemId, address indexed buyer, address indexed seller, uint256 price);
    event SellerBanned(address indexed seller);

    /**
     * @notice Initializes the marketplace and links the external Policy Engine.
     * @param admin The address granted default and admin roles.
     * @param policyEngine_ The address of the deployed PolicyEngine contract.
     */
    constructor(address admin, address policyEngine_) {
        i_policyEngine = PolicyEngine(policyEngine_);
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(ADMIN_ROLE, admin);
    }

    // Seller functions

    /**
     * @notice Lists an item for sale, provided the Policy Engine permits it.
     * @dev Notice the absence of the `onlyRole(SELLER_ROLE)` modifier. Authorization is completely deferred to `i_policyEngine.canList`.
     * @param name The name of the item.
     * @param price The listing price.
     * @return itemId The ID of the newly created item.
     */
    function listItem(string calldata name, uint256 price)
        external
        returns (uint256 itemId)
    {
        (bool allowed, string memory reason) = i_policyEngine.canList(msg.sender, price);
        require(allowed, reason);

        itemId = _nextItemId++;

        items[itemId] = Item({
            id:     itemId,
            seller: msg.sender,
            name:   name,
            price:  price,
            sold:   false,
            active: true
        });

        emit ItemListed(itemId, name, price, msg.sender);
    }

    /**
     * @notice Withdraws seller funds, subject to Policy Engine cooldowns.
     * @dev Implements CEI pattern.
     * @custom:info Critical Thinking Exercise for Students: In the PolicyEngine contract, `canWithdraw` checks a `lastWithdrawalTime` mapping to enforce a cooldown. 
     * However, look closely at this function: we never tell the PolicyEngine that a withdrawal just happened! 
     * Because the state is split across two contracts, this Marketplace contract needs a way to update the PolicyEngine's `lastWithdrawalTime`, 
     * otherwise the cooldown logic will never trigger. This is a classic distributed state bug.
     */
    function withdrawFunds() external {
        (bool allowed, string memory reason) = i_policyEngine.canWithdraw(msg.sender);
        require(allowed, reason);

        uint256 amount = sellerBalances[msg.sender];
        require(amount > 0, "MarketplaceABAC: no funds to withdraw");

        // Checks-Effects-Interactions pattern
        sellerBalances[msg.sender] = 0; // Effects
        (bool success, ) = payable(msg.sender).call{value: amount}(""); // Interactions
        require(success, "MarketplaceABAC: withdrawal failed");

        i_policyEngine.recordWithdrawal(msg.sender); // Update the Policy Engine about this withdrawal
        
        emit FundsWithdrawn(msg.sender, amount);
    }

    // Buyer functions

    /**
     * @notice Purchases an item, subject to Policy Engine rules.
     * @param itemId The ID of the item to purchase.
     */
    function buyItem(uint256 itemId) external payable {
        require(itemId < _nextItemId, "MarketplaceABAC: invalid item id");

        (bool allowed, string memory reason) = i_policyEngine.canBuy(itemId, 0);
        require(allowed, reason);

        require(!items[itemId].sold, "MarketplaceABAC: item already sold");
        require(items[itemId].active, "MarketplaceABAC: item not active");
        require(msg.value == items[itemId].price, "MarketplaceABAC: incorrect price");

        address seller = items[itemId].seller;
        items[itemId].sold = true;
        sellerBalances[seller] += msg.value;
        emit ItemPurchased(itemId, msg.sender, seller, msg.value);
    }

    // Admin functions
    function banSeller(address seller) external onlyRole(ADMIN_ROLE) {
        _revokeRole(SELLER_ROLE, seller);
        emit SellerBanned(seller);
    }

    function addSeller(address seller) external onlyRole(ADMIN_ROLE) {
        _grantRole(SELLER_ROLE, seller);
    }

    function addBuyer(address buyer) external onlyRole(ADMIN_ROLE) {
        _grantRole(BUYER_ROLE, buyer);
    }


    // getters

    function getItem(uint256 itemId) external view returns (Item memory) {
        require(itemId < _nextItemId, "MarketplaceABAC: item does not exist");
        return items[itemId];
    }

    function totalItems() external view returns (uint256) {
        return _nextItemId;
    }
}