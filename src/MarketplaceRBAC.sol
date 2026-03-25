// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title MarketplaceRBAC
 * @notice A contract that implements role-based access control (RBAC) for a simplified marketplace.
 */
contract MarketplaceRBAC is AccessControl {
    
    // ==========================================
    // TODO 1: Role constants (15–22 min)
    // Declare three public bytes32 constants: ADMIN_ROLE, SELLER_ROLE, and BUYER_ROLE.
    // Use the pattern: bytes32 public constant ROLE_NAME = keccak256("ROLE_NAME");
    // ==========================================
    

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

    // Events
    event ItemListed(uint256 indexed itemId, string name, uint256 price, address indexed seller);
    event FundsWithdrawn(address indexed seller, uint256 amount);
    event ItemPurchased(uint256 indexed itemId, address indexed buyer, address indexed seller, uint256 price);
    event SellerBanned(address indexed seller);

    constructor(address initialAdmin, address initialSeller, address initialBuyer) {
        // ==========================================
        // TODO 2: Constructor grants (22–30 min)
        // Use _grantRole() to assign the initial roles:
        // - DEFAULT_ADMIN_ROLE and ADMIN_ROLE to initialAdmin
        // - SELLER_ROLE to initialSeller
        // - BUYER_ROLE to initialBuyer
        // ==========================================
        
    }

    // ==========================================
    // TODO 3: onlyRole modifiers (30–45 min)
    // Replace `/* TODO 3: onlyRole(???) */` with the correct modifier for each function.
    // ==========================================

    function listItem(string calldata name, uint256 price) external /* TODO 3: onlyRole(???) */ returns (uint256 itemId) {
        require(price > 0, "MarketplaceRBAC: price must be greater than 0");

        itemId = _nextItemId++;
        items[itemId] = Item({id: itemId, name: name, seller: msg.sender, price: price, sold: false, active: true});

        emit ItemListed(itemId, name, price, msg.sender);
    }

    function withdrawFunds() external /* TODO 3: onlyRole(???) */ {
        uint256 amount = sellerBalances[msg.sender];
        require(amount > 0, "MarketplaceRBAC: no funds to withdraw");

        sellerBalances[msg.sender] = 0;
        (bool success,) = payable(msg.sender).call{value: amount}("");
        require(success, "MarketplaceRBAC: transfer failed");

        emit FundsWithdrawn(msg.sender, amount);
    }

    function buyItem(uint256 itemId) external payable /* TODO 3: onlyRole(???) */ {
        require(itemId < _nextItemId, "MarketplaceRBAC: invalid item id");
        Item storage item = items[itemId];
        require(item.active, "MarketplaceRBAC: item not active");
        require(!item.sold, "MarketplaceRBAC: item already sold");
        require(msg.value == item.price, "MarketplaceRBAC: incorrect price");

        item.sold = true;
        sellerBalances[item.seller] += msg.value;

        emit ItemPurchased(itemId, msg.sender, item.seller, item.price);
    }

    function banSeller(address seller) external /* TODO 3: onlyRole(???) */ {
        _revokeRole(SELLER_ROLE, seller); // Note: Assuming they define SELLER_ROLE above
        emit SellerBanned(seller);
    }

    // getters
    function getItem(uint256 itemId) external view returns (Item memory) {
        require(itemId < _nextItemId, "invalid item id");
        return items[itemId];
    }

    function totalItems() external view returns (uint256) {
        return _nextItemId;
    }
}

/*
 * ==========================================
 * TODO 4: The Limitation Exercise (45–50 min)
 * Think about these 4 questions. Write your intuition down for the lab report:
 * a) Can you express "each seller has their own personal price cap" using roles alone?
 * b) Can you express "this item can only be bought between Tuesday and Thursday"?
 * c) Can you express "sellers can only withdraw once per day"?
 * d) If you try to build these rules with RBAC, what happens to your codebase?
 * ==========================================
 */