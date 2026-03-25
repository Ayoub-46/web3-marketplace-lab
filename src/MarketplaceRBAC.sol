// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract MarketplaceRBAC is AccessControl {
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    bytes32 public constant SELLER_ROLE = keccak256("SELLER_ROLE");
    bytes32 public constant BUYER_ROLE = keccak256("BUYER_ROLE");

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

    // Constructor
    constructor(address initialAdmin, address initialSeller, address initialBuyer) {
        _grantRole(DEFAULT_ADMIN_ROLE, initialAdmin);
        _grantRole(ADMIN_ROLE, initialAdmin);
        _grantRole(SELLER_ROLE, initialSeller);
        _grantRole(BUYER_ROLE, initialBuyer);
    }

    // Seller functions

    function listItem(string calldata name, uint256 price) external onlyRole(SELLER_ROLE) returns (uint256 itemId) {
        require(price > 0, "MarketplaceRBAC: price must be greater than 0");

        itemId = _nextItemId++;
        items[itemId] = Item({id: itemId, name: name, seller: msg.sender, price: price, sold: false, active: true});

        emit ItemListed(itemId, name, price, msg.sender);
    }

    function withdrawFunds() external onlyRole(SELLER_ROLE) {
        uint256 amount = sellerBalances[msg.sender];
        require(amount > 0, "MarketplaceRBAC: no funds to withdraw");

        sellerBalances[msg.sender] = 0;
        (bool success,) = payable(msg.sender).call{value: amount}("");
        require(success, "MarketplaceRBAC: transfer failed");

        emit FundsWithdrawn(msg.sender, amount);
    }

    // Buyer functions
    function buyItem(uint256 itemId) external payable onlyRole(BUYER_ROLE) {
        require(itemId < _nextItemId, "MarketplaceRBAC: invalid item id");
        Item storage item = items[itemId];
        require(item.active, "MarketplaceRBAC: item not active");
        require(!item.sold, "MarketplaceRBAC: item already sold");
        require(msg.value == item.price, "MarketplaceRBAC: incorrect price");

        item.sold = true;
        sellerBalances[item.seller] += msg.value;

        emit ItemPurchased(itemId, msg.sender, item.seller, item.price);
    }

    // Admin functions
    function banSeller(address seller) external onlyRole(ADMIN_ROLE) {
        _revokeRole(SELLER_ROLE, seller);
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
