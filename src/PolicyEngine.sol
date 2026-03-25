// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title PolicyEngine
 * @notice A standalone contract that defines and enforces platform policies using Attribute-Based Access Control (ABAC).
 * @dev Manages attributes for sellers, items, and global environment settings. Acts as an oracle for the main marketplace contract to determine if actions are permitted.
 * @custom:info Architecture - ABAC vs RBAC: While the previous contract used Role-Based Access Control (RBAC - "Are you a seller?"), 
 * this contract uses Attribute-Based Access Control (ABAC - "Are you a verified seller with a reputation > 50 trying to list under the global cap?"). 
 * Moving complex ABAC logic into a separate Policy Engine allows the protocol to upgrade its compliance rules without migrating the main marketplace's state or liquidity.
 */
contract PolicyEngine is AccessControl {

    bytes32 public constant POLICY_ADMIN_ROLE = keccak256("POLICY_ADMIN_ROLE");

    // Attribute structs
    /**
     * @dev Attributes defining a seller's privileges and limits.
     * @custom:info Gas Optimization - Struct Packing: Solidity stores data in 256-bit (32-byte) slots. 
     * `uint256` takes a full slot. `bool` takes 1 byte. 
     * Because `isVerified` and `exists` are declared sequentially at the end, the compiler packs them into a single storage slot alongside the preceding variables if they fit, saving gas during deployment and state updates.
     */
    struct SellerAttrs {
        uint256 maxListingPrice;
        uint256 reputationScore;
        bool isVerified;
        bool exists;
    }

    struct ItemAttrs {
        uint256 saleStart;
        uint256 saleEnd;
        uint8 minRepScore;
        bool exists;
    }

    struct EnvAttrs {
        bool platformPaused;
        uint256 globalMaxPrice;
        uint256 withdrawCooldown;
    }

    mapping(address => SellerAttrs) public sellerAttributes;
    mapping(uint256 => ItemAttrs) public itemAttributes;
    EnvAttrs public envAttributes;

    mapping(address => uint256) public lastWithdrawal;

    event SellerAttributesSet(address indexed seller);
    event ItemAtttributesSet(uint256 indexed itemId);
    event EnvAttributesSet();

    /**
     * @notice Initializes the Policy Engine and assigns the admin roles.
     * @param admin The address that will manage platform policies.
     */
    constructor(address admin) {
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(POLICY_ADMIN_ROLE, admin);
    }

    // policy check functions

    /**
     * @notice Evaluates if a specific seller is permitted to list an item at a specific price.
     * @dev Implements the "Guard Clause" pattern to fail early.
     * @custom:info Design Pattern - Returning vs. Reverting: Notice this function returns `(bool, string)` instead of using `require()`. 
     * This is a powerful pattern. If this contract used `require()`, a failure would hard-revert the transaction. 
     * By returning a boolean and a reason, the calling contract (the Marketplace) can decide how to handle the failure—perhaps emitting a custom `FailedListing` event or gracefully mapping the string to a cheaper Custom Error (`revert CustomError(reason)`).
     * * @param seller The address attempting to list the item.
     * @param price The requested listing price.
     * @return allowed Boolean indicating if the action is permitted.
     * @return reason String detailing why the action was rejected (empty if permitted).
     */
    function canList(address seller, uint256 price)
        external
        view
        returns (bool, string memory)
    {
        // R1: check if platform is paused
        if (envAttributes.platformPaused) 
            return (false, "Policy: Platform is paused");
        
        // R2: check if seller exists
        if (!sellerAttributes[seller].exists) 
            return (false, "Policy: Seller not registered");
        
        // R3: check if seller is verified
        if (!sellerAttributes[seller].isVerified)
            return (false, "Policy: Seller not verified");
        
        // R4: check if price isn't zero
        if (price == 0)
            return (false, "Policy: Price cannot be zero");

        // R5: check seller cap
        if (sellerAttributes[seller].maxListingPrice > 0 &&
                price > sellerAttributes[seller].maxListingPrice)
            return (false, "Policy: Price exceeds seller cap");
        
        // R6: check global cap
        if (envAttributes.globalMaxPrice > 0 && price > envAttributes.globalMaxPrice)
            return (false, "Policy: Price exceeds global cap");
        
        return (true, "");
    }

    /**
     * @notice Evaluates if a buyer has the required reputation and timing to purchase an item.
     * @custom:info Security - Block Timestamp manipulation: This function relies on `block.timestamp`. 
     * Students should know that miners/validators have slight control over the exact timestamp of a block (usually within a ~15-second window). 
     * For long-running sales (days/weeks), this variance is harmless. However, it should not be used as a source of randomness or for hyper-precise micro-auctions.
     * * @param itemId The ID of the item being targeted.
     * @param buyerRepScore The current reputation score of the buyer.
     * @return allowed Boolean indicating if the action is permitted.
     * @return reason String detailing why the action was rejected.
     */
    function canBuy(uint256 itemId, uint256 buyerRepScore)
        external
        view
        returns (bool, string memory)
    {
        // R1: check if platform is paused
        if (envAttributes.platformPaused) 
            return (false, "Policy: Platform is paused");
        
        // R2: check if item exists
        if (!itemAttributes[itemId].exists) 
            return (false, "Policy: Item not found");
        
        // R3: check sale period
        uint256 currentTime = block.timestamp;
        if (currentTime < itemAttributes[itemId].saleStart)
            return (false, "Policy: sale has not started");
        if (currentTime > itemAttributes[itemId].saleEnd)
            return (false, "Policy: sale has ended");
        
        // R4: check buyer reputation
        if (buyerRepScore < itemAttributes[itemId].minRepScore)
            return (false, "Policy: Buyer reputation too low");
        
        return (true, "");
    }

    /**
     * @notice Evaluates if a seller is permitted to withdraw funds based on global cooldowns.
     * @param seller The address attempting to withdraw.
     * @return allowed Boolean indicating if the action is permitted.
     * @return reason String detailing why the action was rejected.
     */
    function canWithdraw(address seller) external view returns (bool, string memory) {
        // R1: check if platform is paused
        if (envAttributes.platformPaused) 
            return (false, "Policy: Platform is paused");
        
        // R2: check if seller exists
        if (!sellerAttributes[seller].exists) 
            return (false, "Policy: Seller not registered");
        
        // R3: check cooldown
        uint256 lastTime = lastWithdrawal[seller];
        if (lastTime!= 0 && block.timestamp < lastTime + envAttributes.withdrawCooldown)
            return (false, "Policy: Withdrawal cooldown active");
        
        return (true, "");
    }

    // setters for attributes

    /**
     * @notice Registers or updates a seller's compliance attributes.
     * @dev Only callable by the POLICY_ADMIN_ROLE. Overwrites existing attributes.
     */
    function setSellerAttrs(
        address seller,
        uint256 maxListingPrice,
        uint256 reputationScore,
        bool isVerified
    ) external onlyRole(POLICY_ADMIN_ROLE) {
        sellerAttributes[seller] = SellerAttrs({
            isVerified: isVerified,
            maxListingPrice: maxListingPrice,
            reputationScore: reputationScore,
            exists: true
        });
        emit SellerAttributesSet(seller);
    }

    /**
     * @notice Registers or updates an item's compliance and timing attributes.
     * @dev Enforces that the start time is strictly before the end time.
     */
    function setItemAttrs(
        uint256 itemId,
        uint256 saleStart,
        uint256 saleEnd,
        uint8 minRepScore
    ) external onlyRole(POLICY_ADMIN_ROLE) {
        require(saleStart < saleEnd, "PolicyEngine: invalid sale period");
        itemAttributes[itemId] = ItemAttrs({
            exists: true,
            saleStart: saleStart,
            saleEnd: saleEnd,
            minRepScore: minRepScore
        });
        emit ItemAtttributesSet(itemId);
    }

    /**
     * @notice Updates the global environment policies.
     * @dev Modifies the platform's paused state, price caps, and cooldowns simultaneously.
     */
    function setEnvAttrs(
        bool platformPaused,
        uint256 globalMaxPrice,
        uint256 withdrawCooldown
    ) external onlyRole(POLICY_ADMIN_ROLE) {
        envAttributes = EnvAttrs({
            platformPaused: platformPaused,
            globalMaxPrice: globalMaxPrice,
            withdrawCooldown: withdrawCooldown
        });
        emit EnvAttributesSet();
    }
   
    function recordWithdrawal(address seller) external onlyRole(POLICY_ADMIN_ROLE) {
        lastWithdrawal[seller] = block.timestamp;
    }
}