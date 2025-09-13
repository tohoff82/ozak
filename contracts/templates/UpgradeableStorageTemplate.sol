// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (templates/UpgradeableStorageTemplate.sol)

pragma solidity ^0.8.0;

import "../utils/InitializationGuard.sol";
import "../access/Ownable.sol";

/**
 * @dev Template contract demonstrating proper storage layout patterns for upgradeable contracts.
 * This template shows best practices for:
 * - Storage variable ordering
 * - Storage gaps usage
 * - Struct modifications
 * - Namespaced storage patterns
 * - Safe initialization
 */
contract UpgradeableStorageTemplate is Ownable, InitializationGuard {
    // =========================================================================
    // STORAGE LAYOUT V1
    // =========================================================================
    
    // Basic state variables (pack efficiently)
    bool public paused;           // 1 byte
    uint8 public version;         // 1 byte  
    uint16 public maxUsers;       // 2 bytes
    uint32 public createdAt;      // 4 bytes
    // Total: 8 bytes in slot 0 (24 bytes remaining)
    
    uint64 public totalSupply;    // 8 bytes in slot 0 (16 bytes remaining)
    uint64 public reservedSlot0;  // 8 bytes in slot 0 (8 bytes remaining)
    uint64 public reservedSlot0b; // 8 bytes in slot 0 (slot 0 now full)
    
    // Full-slot variables
    uint256 public totalValue;    // Slot 1
    address public treasury;      // Slot 2 (20 bytes, 12 bytes remaining)
    
    // =========================================================================
    // MAPPINGS (these don't consume sequential slots)
    // =========================================================================
    
    mapping(address => uint256) public balances;
    mapping(address => bool) public authorized;
    mapping(uint256 => UserInfo) public users;
    
    // =========================================================================
    // STRUCTS (stored in mappings or arrays)
    // =========================================================================
    
    /**
     * @dev User information struct
     * When modifying this struct in upgrades:
     * - NEVER change existing fields
     * - ALWAYS append new fields at the end
     * - Update struct version if needed
     */
    struct UserInfo {
        uint256 balance;      // Slot 0 of struct
        uint32 joinedAt;      // Slot 1 (4 bytes)
        uint32 lastActive;    // Slot 1 (4 bytes, 8 bytes total)
        uint64 points;        // Slot 1 (8 bytes, 16 bytes total) 
        uint64 reserved1;     // Slot 1 (8 bytes, 24 bytes total)
        uint64 reserved2;     // Slot 1 (8 bytes, 32 bytes total - slot full)
        bool active;          // Slot 2 (1 byte)
        uint8 level;          // Slot 2 (1 byte)
        uint16 flags;         // Slot 2 (2 bytes, 4 bytes total)
        // Room for more fields in slot 2 (28 bytes remaining)
    }
    
    /**
     * @dev Configuration struct using namespaced storage pattern
     */
    struct ConfigStorage {
        uint256 maxSupply;
        uint256 mintPrice;
        address beneficiary;
        bool mintEnabled;
        mapping(address => bool) operators;
    }
    
    /**
     * @dev Get config storage using deterministic slot
     * This pattern avoids storage slot conflicts in upgrades
     */
    function _configStorage() internal pure returns (ConfigStorage storage $) {
        assembly {
            $.slot := keccak256("UpgradeableStorageTemplate.ConfigStorage")
        }
    }
    
    // =========================================================================
    // ARRAYS (consume sequential slots when items are added)
    // =========================================================================
    
    address[] public operators;   // Dynamic array - slot for length + items
    uint256[] public milestones;  // Dynamic array - slot for length + items
    
    // =========================================================================
    // STORAGE GAPS
    // =========================================================================
    
    /**
     * @dev Storage gap for future variables
     * 
     * IMPORTANT: When adding new storage variables in upgrades:
     * 1. Add them BEFORE this gap
     * 2. Reduce the gap size by the number of slots used
     * 3. Never remove the gap entirely
     * 
     * Current usage: ~10 slots
     * Gap size: 40 slots
     * Total reserved: 50 slots
     */
    uint256[40] private __gap;
    
    // =========================================================================
    // EVENTS
    // =========================================================================
    
    event UserRegistered(address indexed user, uint256 indexed userId);
    event ConfigUpdated(string key, bytes value);
    event StorageUpgraded(uint8 fromVersion, uint8 toVersion);
    
    // =========================================================================
    // INITIALIZATION
    // =========================================================================
    
    /**
     * @dev Initialize the contract (replaces constructor for upgradeable contracts)
     */
    function initialize(
        address _owner,
        uint256 _maxSupply,
        address _treasury
    ) external initializer {
        require(_owner != address(0), "Invalid owner");
        require(_treasury != address(0), "Invalid treasury");
        
        // Initialize Ownable
        _transferOwnership(_owner);
        
        // Initialize state
        version = 1;
        maxUsers = 10000;
        createdAt = uint32(block.timestamp);
        treasury = _treasury;
        
        // Initialize config storage
        ConfigStorage storage config = _configStorage();
        config.maxSupply = _maxSupply;
        config.mintEnabled = false;
        config.beneficiary = _treasury;
    }
    
    /**
     * @dev Reinitialize for version 2 (example)
     */
    function initializeV2(
        uint256 _newMaxSupply
    ) external reinitializer(2) {
        version = 2;
        
        ConfigStorage storage config = _configStorage();
        config.maxSupply = _newMaxSupply;
        
        emit StorageUpgraded(1, 2);
    }
    
    // =========================================================================
    // UPGRADE UTILITIES
    // =========================================================================
    
    /**
     * @dev Get current storage layout hash for verification
     * This can be used to verify storage layout hasn't changed unexpectedly
     */
    function getStorageLayoutHash() external pure returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "UpgradeableStorageTemplate.v1",
                "paused:bool",
                "version:uint8", 
                "maxUsers:uint16",
                "createdAt:uint32",
                "totalSupply:uint64",
                "totalValue:uint256",
                "treasury:address"
            )
        );
    }
    
    /**
     * @dev Validate storage integrity after upgrade
     */
    function validateStorageIntegrity() external view returns (bool) {
        // Check that critical values are still valid
        require(version > 0, "Invalid version");
        require(treasury != address(0), "Invalid treasury");
        require(createdAt > 0, "Invalid creation time");
        
        // Check config storage
        ConfigStorage storage config = _configStorage();
        require(config.maxSupply > 0, "Invalid max supply");
        
        return true;
    }
    
    // =========================================================================
    // EXAMPLE FUNCTIONS
    // =========================================================================
    
    /**
     * @dev Register a new user (demonstrates struct usage)
     */
    function registerUser(address user) external onlyOwner {
        require(user != address(0), "Invalid user");
        require(!users[uint256(uint160(user))].active, "User already registered");
        
        uint256 userId = uint256(uint160(user));
        users[userId] = UserInfo({
            balance: 0,
            joinedAt: uint32(block.timestamp),
            lastActive: uint32(block.timestamp),
            points: 0,
            reserved1: 0,
            reserved2: 0,
            active: true,
            level: 1,
            flags: 0
        });
        
        emit UserRegistered(user, userId);
    }
    
    /**
     * @dev Update configuration (demonstrates namespaced storage)
     */
    function updateConfig(
        uint256 _maxSupply,
        uint256 _mintPrice,
        bool _mintEnabled
    ) external onlyOwner {
        ConfigStorage storage config = _configStorage();
        config.maxSupply = _maxSupply;
        config.mintPrice = _mintPrice;
        config.mintEnabled = _mintEnabled;
        
        emit ConfigUpdated("maxSupply", abi.encode(_maxSupply));
        emit ConfigUpdated("mintPrice", abi.encode(_mintPrice));
        emit ConfigUpdated("mintEnabled", abi.encode(_mintEnabled));
    }
    
    /**
     * @dev Get configuration values
     */
    function getConfig() external view returns (
        uint256 maxSupply,
        uint256 mintPrice,
        address beneficiary,
        bool mintEnabled
    ) {
        ConfigStorage storage config = _configStorage();
        return (
            config.maxSupply,
            config.mintPrice,
            config.beneficiary,
            config.mintEnabled
        );
    }
}

/**
 * @dev Example of how to properly upgrade the storage template
 */
contract UpgradeableStorageTemplateV2 is UpgradeableStorageTemplate {
    // =========================================================================
    // NEW STORAGE VARIABLES (V2)
    // =========================================================================
    
    // These would be added BEFORE the __gap in the parent contract
    // and the gap size would be reduced accordingly
    
    /**
     * @dev New variables added in V2
     * These consume slots from the storage gap
     */
    uint256 public newFeature1;      // Consumes 1 slot from gap
    address public newFeature2;      // Consumes 1 slot from gap  
    mapping(address => uint256) public newMapping; // Doesn't consume sequential slots
    
    // The parent contract's __gap would need to be reduced from [40] to [38]
    // to account for the 2 new storage variables
    
    /**
     * @dev New struct for V2 features
     */
    struct NewFeatureData {
        uint256 value;
        bool enabled;
        uint32 timestamp;
    }
    
    mapping(address => NewFeatureData) public newFeatureMapping;
    
    // =========================================================================
    // V2 INITIALIZATION
    // =========================================================================
    
    /**
     * @dev Initialize V2 features
     */
    function initializeV2Features() external reinitializer(3) {
        // Initialize new features
        newFeature1 = 1000;
        newFeature2 = msg.sender;
        
        emit StorageUpgraded(2, 3);
    }
    
    // =========================================================================
    // V2 FUNCTIONS
    // =========================================================================
    
    function useNewFeature(uint256 value) external {
        newFeature1 = value;
        newFeatureMapping[msg.sender] = NewFeatureData({
            value: value,
            enabled: true,
            timestamp: uint32(block.timestamp)
        });
    }
}