// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {PolicyEngine} from "./PolicyEngine.sol";

contract MarketplaceABAC is AccessControl {

    bytes32 public constant ADMIN_ROLE  = keccak256("ADMIN_ROLE");
    bytes32 public constant SELLER_ROLE = keccak256("SELLER_ROLE");
    bytes32 public constant BUYER_ROLE  = keccak256("BUYER_ROLE");

    // ==========================================
    // TODO 1.1: PolicyEngine reference (75–79 min)
    // Declare a public immutable variable of type PolicyEngine named `i_policyEngine`.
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

    event ItemListed(uint256 indexed itemId, string name, uint256 price, address indexed seller);
    event FundsWithdrawn(address indexed seller, uint256 amount);
    event ItemPurchased(uint256 indexed itemId, address indexed buyer, address indexed seller, uint256 price);
    event SellerBanned(address indexed seller);

    constructor(address admin, address policyEngine_) {
        // ==========================================
        // TODO 1.2: PolicyEngine Initialization
        // 1. Cast `policyEngine_` to PolicyEngine and assign it to `i_policyEngine`.
        // 2. Grant DEFAULT_ADMIN_ROLE and ADMIN_ROLE to the `admin` address using `_grantRole`.
        // ==========================================
        
    }

    function listItem(string calldata name, uint256 price) external returns (uint256 itemId) {
        // ==========================================
        // TODO 2a: Policy Guard
        // Call i_policyEngine.canList(msg.sender, price);
        // require that allowed is true, returning the reason string if false.
        // ==========================================
        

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

    function withdrawFunds() external {
        // ==========================================
        // TODO 2b: Policy Guard
        // Call i_policyEngine.canWithdraw(msg.sender);
        // require that allowed is true, returning the reason string if false.
        // ==========================================
        

        uint256 amount = sellerBalances[msg.sender];
        require(amount > 0, "MarketplaceABAC: no funds to withdraw");

        sellerBalances[msg.sender] = 0; 
        (bool success, ) = payable(msg.sender).call{value: amount}(""); 
        require(success, "MarketplaceABAC: withdrawal failed");

        // ==========================================
        // TODO 2c: Update the Policy Engine
        // Call i_policyEngine.recordWithdrawal(msg.sender) to reset the cooldown clock.
        // ==========================================
        
        
        emit FundsWithdrawn(msg.sender, amount);
    }

    function buyItem(uint256 itemId) external payable {
        require(itemId < _nextItemId, "MarketplaceABAC: invalid item id");

        // ==========================================
        // TODO 2d: Policy Guard
        // Call i_policyEngine.canBuy(itemId, 0);  // Hardcoded 0 rep for the lab
        // require that allowed is true, returning the reason string if false.
        // ==========================================
        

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