// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title MarketplaceRBAC
 * @notice A contract that implements role-based access control (RBAC) for a simplified marketplace.
 * @dev Inherits from OpenZeppelin's AccessControl. Defines roles for admins, sellers, and buyers. 
 * Allows listing items, buying items, withdrawing funds, and banning sellers.
 */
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
    /**
     * @notice Initializes the contract and assigns the foundational roles.
     * @dev Sets up the initial RBAC state upon deployment.
     * @custom:info Why use `_grantRole` instead of `grantRole`? 
     * `grantRole` is an external/public function that enforces access control (it checks if the `msg.sender` has the `DEFAULT_ADMIN_ROLE`). 
     * During the constructor execution, the contract is still being deployed and roles are not yet established. 
     * `_grantRole` is an internal function that directly updates the contract's state, bypassing the authorization checks. 
     * It is best practice to use `_grantRole` in constructors to set up the initial system state safely and with lower gas costs.
     * * @param initialAdmin The address granted DEFAULT_ADMIN_ROLE and ADMIN_ROLE.
     * @param initialSeller The address granted the initial SELLER_ROLE.
     * @param initialBuyer The address granted the initial BUYER_ROLE.
     */
    constructor(address initialAdmin, address initialSeller, address initialBuyer) {
        _grantRole(DEFAULT_ADMIN_ROLE, initialAdmin);
        _grantRole(ADMIN_ROLE, initialAdmin);
        _grantRole(SELLER_ROLE, initialSeller);
        _grantRole(BUYER_ROLE, initialBuyer);
    }

    // Seller functions

    /**
     * @notice Allows an account with the SELLER_ROLE to list a new item on the marketplace.
     * @dev Creates a new Item struct and stores it in the `items` mapping.
     * @param name The descriptive name of the item.
     * @param price The cost of the item in wei.
     * @return itemId The unique identifier assigned to the newly listed item.
     */
    function listItem(string calldata name, uint256 price) external onlyRole(SELLER_ROLE) returns (uint256 itemId) {
        require(price > 0, "MarketplaceRBAC: price must be greater than 0");

        // @custom:info The postfix increment `_nextItemId++` returns the current value, then increments state.
        itemId = _nextItemId++;
        items[itemId] = Item({id: itemId, name: name, seller: msg.sender, price: price, sold: false, active: true});

        emit ItemListed(itemId, name, price, msg.sender);
    }

    /**
     * @notice Allows a seller to withdraw their accumulated funds from sales.
     * @dev Implements the Checks-Effects-Interactions (CEI) pattern to prevent reentrancy attacks.
     * @custom:info CEI Pattern Breakdown:
     * 1. Checks: `require(amount > 0...)` verifies the condition.
     * 2. Effects: `sellerBalances[msg.sender] = 0;` updates the state BEFORE sending ether.
     * 3. Interactions: `payable(msg.sender).call...` transfers the ether to the external address.
     * If the order of 2 and 3 were swapped, a malicious contract could re-enter this function and drain funds.
     */
    function withdrawFunds() external onlyRole(SELLER_ROLE) {
        uint256 amount = sellerBalances[msg.sender];
        require(amount > 0, "MarketplaceRBAC: no funds to withdraw");

        sellerBalances[msg.sender] = 0;
        (bool success,) = payable(msg.sender).call{value: amount}("");
        require(success, "MarketplaceRBAC: transfer failed");

        emit FundsWithdrawn(msg.sender, amount);
    }

    // Buyer functions

    /**
     * @notice Allows an account with the BUYER_ROLE to purchase an active item.
     * @dev Updates the item state to sold and credits the seller's internal balance.
     * @custom:info Notice the use of `Item storage item`. Using `storage` creates a reference pointer to the item in the blockchain's storage. 
     * When we execute `item.sold = true;`, it directly updates the mapping state. If we used `memory` instead, 
     * we would only be updating a temporary copy, and the item would remain unsold on-chain.
     * * @param itemId The unique identifier of the item to purchase.
     */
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

    /**
     * @notice Allows an account with the ADMIN_ROLE to revoke a seller's privileges.
     * @dev Removes the SELLER_ROLE from the target address.
     * @custom:info Similar to the constructor, OpenZeppelin provides both `revokeRole` (which checks if the caller is the admin of that role) 
     * and `_revokeRole` (internal, no checks). Because this function is already protected by the `onlyRole(ADMIN_ROLE)` modifier, 
     * we can safely use the internal `_revokeRole` to execute the state change and save slight gas overhead.
     * * @param seller The address of the seller to be banned.
     */
    function banSeller(address seller) external onlyRole(ADMIN_ROLE) {
        _revokeRole(SELLER_ROLE, seller);
        emit SellerBanned(seller);
    }

    // getters

    /**
     * @notice Retrieves the full details of a specific item.
     * @param itemId The ID of the item to retrieve.
     * @return A memory struct containing the Item data.
     */
    function getItem(uint256 itemId) external view returns (Item memory) {
        require(itemId < _nextItemId, "invalid item id");
        return items[itemId];
    }

    /**
     * @notice Returns the total number of items listed (including sold/inactive).
     * @return The current value of _nextItemId.
     */
    function totalItems() external view returns (uint256) {
        return _nextItemId;
    }
}
