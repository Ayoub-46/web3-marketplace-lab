// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract PolicyEngine is AccessControl {

    bytes32 public constant POLICY_ADMIN_ROLE = keccak256("POLICY_ADMIN_ROLE");

    // ==========================================
    // TODO 1: Attribute structs (50–58 min)
    // Fill in the two struct bodies below. 
    // Tip: Put both bool fields at the end of each struct to optimize gas (struct packing).
    // ==========================================
    
    struct SellerAttrs {
        // maxListingPrice (uint256)
        // reputationScore (uint256)
        // isVerified (bool)
        // exists (bool)
    }

    struct ItemAttrs {
        // saleStart (uint256)
        // saleEnd (uint256)
        // minRepScore (uint8)
        // exists (bool)
    }

    // EnvAttrs is pre-implemented for you.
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

    constructor(address admin) {
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(POLICY_ADMIN_ROLE, admin);
    }

    // ==========================================
    // TODO 2: canList() (58–65 min)
    // Use the early-return pattern: if (<rule fails>) return (false, "Policy: <reason>");
    // R1: check if platform is paused
    // R2: check if seller exists
    // R3: check if seller is verified
    // R4: check if price isn't zero
    // R5: check seller cap (price > maxListingPrice, if maxListingPrice > 0)
    // R6: check global cap (price > globalMaxPrice, if globalMaxPrice > 0)
    // ==========================================
    function canList(address seller, uint256 price) external view returns (bool, string memory) {
        
        return (true, ""); // Default return if all rules pass
    }

    // ==========================================
    // TODO 3: canBuy() (65–70 min)
    // R1: check if platform is paused
    // R2: check if item exists
    // R3: check sale period (currentTime < saleStart OR currentTime > saleEnd)
    // R4: check buyer reputation (buyerRepScore < minRepScore)
    // ==========================================
    function canBuy(uint256 itemId, uint256 buyerRepScore) external view returns (bool, string memory) {
        
        return (true, "");
    }

    // ==========================================
    // TODO 4: canWithdraw() (70–75 min)
    // R1: check if platform is paused
    // R2: check if seller exists
    // R3: check cooldown. Make sure to check that lastTime != 0 before applying the cooldown!
    // ==========================================
    function canWithdraw(address seller) external view returns (bool, string memory) {
        
        return (true, "");
    }


    // --- Attribute Setters (Pre-implemented) ---

    function setSellerAttrs(address seller, uint256 maxListingPrice, uint256 reputationScore, bool isVerified) external onlyRole(POLICY_ADMIN_ROLE) {
        sellerAttributes[seller] = SellerAttrs({
            isVerified: isVerified,
            maxListingPrice: maxListingPrice,
            reputationScore: reputationScore,
            exists: true
        });
        emit SellerAttributesSet(seller);
    }

    function setItemAttrs(uint256 itemId, uint256 saleStart, uint256 saleEnd, uint8 minRepScore) external onlyRole(POLICY_ADMIN_ROLE) {
        require(saleStart < saleEnd, "PolicyEngine: invalid sale period");
        itemAttributes[itemId] = ItemAttrs({
            exists: true,
            saleStart: saleStart,
            saleEnd: saleEnd,
            minRepScore: minRepScore
        });
        emit ItemAtttributesSet(itemId);
    }

    function setEnvAttrs(bool platformPaused, uint256 globalMaxPrice, uint256 withdrawCooldown) external onlyRole(POLICY_ADMIN_ROLE) {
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