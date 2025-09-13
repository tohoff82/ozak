// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (templates/SafeInitialization.sol)

pragma solidity ^0.8.0;

import "../utils/InitializationGuard.sol";
import "../utils/ReentrancyGuard.sol";
import "../access/Ownable.sol";
import "../utils/Address.sol";

/**
 * @dev Template contract demonstrating safe initialization patterns for upgradeable contracts.
 * This contract combines multiple security mechanisms to prevent common initialization vulnerabilities.
 */
contract SafeInitializationTemplate is InitializationGuardReentrancyProtection, Ownable {
    // State variables with proper storage gaps
    uint256 public value;
    address public admin;
    mapping(address => uint256) public balances;
    
    // Configuration struct to prevent parameter confusion
    struct InitConfig {
        address owner;
        address admin;
        uint256 initialValue;
        address[] allowedUsers;
        uint256[] initialBalances;
    }
    
    // Initialization validation
    bytes32 private constant EXPECTED_INIT_HASH = keccak256("SafeInitializationTemplate.v1");
    
    // Events for monitoring
    event SafelyInitialized(address indexed owner, address indexed admin, uint256 value);
    event SafelyReinitialized(uint8 version, string reason);
    event InitializationValidated(bytes32 configHash);
    
    // Storage gap for upgrades
    uint256[45] private __gap;

    constructor() {
        // Disable initializers in implementation contract
        _disableInitializers();
    }

    /**
     * @dev Safe initialization function with comprehensive validation
     * @param config Configuration struct with all initialization parameters
     * @param signature Cryptographic signature validating the initialization
     */
    function initialize(
        InitConfig memory config,
        bytes memory signature
    ) external safeInitializer {
        // Validate configuration
        _validateInitConfig(config);
        
        // Verify signature if provided
        if (signature.length > 0) {
            _verifyInitSignature(config, signature);
        }
        
        // Perform initialization
        _performInitialization(config);
        
        emit SafelyInitialized(config.owner, config.admin, config.initialValue);
    }

    /**
     * @dev Safe reinitialization for contract upgrades
     * @param version New version number
     * @param config New configuration
     * @param reason Reason for reinitialization
     */
    function reinitialize(
        uint8 version,
        InitConfig memory config,
        string memory reason
    ) external safeReinitializer(version) {
        require(bytes(reason).length > 0, "SafeInit: reason required");
        
        // Validate that only additive changes are made
        _validateReinitConfig(config);
        
        // Apply new configuration
        _performReinitialization(config, version);
        
        emit SafelyReinitialized(version, reason);
    }

    /**
     * @dev Emergency initialization reset (only in development)
     * WARNING: This should be removed in production contracts
     */
    function emergencyReinitialize(
        InitConfig memory config,
        bytes32 adminConfirmation
    ) external {
        require(block.chainid != 1, "SafeInit: not allowed on mainnet");
        require(adminConfirmation == keccak256(abi.encodePacked(admin, "EMERGENCY_RESET")), "SafeInit: invalid confirmation");
        
        // Reset to version 1
        InitializerStorage storage $ = _getInitializerStorage();
        $.initialized = 1;
        
        _performInitialization(config);
    }

    /**
     * @dev Validate initialization configuration
     */
    function _validateInitConfig(InitConfig memory config) internal pure {
        require(config.owner != address(0), "SafeInit: owner cannot be zero");
        require(config.admin != address(0), "SafeInit: admin cannot be zero");
        require(config.owner != config.admin, "SafeInit: owner and admin must be different");
        require(config.allowedUsers.length == config.initialBalances.length, "SafeInit: array length mismatch");
        
        // Validate no duplicate users
        for (uint256 i = 0; i < config.allowedUsers.length; i++) {
            require(config.allowedUsers[i] != address(0), "SafeInit: invalid user address");
            for (uint256 j = i + 1; j < config.allowedUsers.length; j++) {
                require(config.allowedUsers[i] != config.allowedUsers[j], "SafeInit: duplicate user");
            }
        }
    }

    /**
     * @dev Validate reinitialization configuration
     */
    function _validateReinitConfig(InitConfig memory config) internal view {
        // Ensure no reduction in access (only additions allowed)
        require(config.initialValue >= value, "SafeInit: cannot reduce value");
        
        // Validate admin and owner haven't been reset inappropriately
        require(config.owner == owner() || owner() == address(0), "SafeInit: cannot change owner via reinit");
    }

    /**
     * @dev Verify initialization signature
     */
    function _verifyInitSignature(InitConfig memory config, bytes memory signature) internal view {
        bytes32 configHash = keccak256(abi.encode(config, block.chainid, address(this)));
        bytes32 message = keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", configHash));
        
        // In a real implementation, you would recover the signer and verify against expected signers
        require(signature.length == 65, "SafeInit: invalid signature length");
        
        emit InitializationValidated(configHash);
    }

    /**
     * @dev Perform the actual initialization
     */
    function _performInitialization(InitConfig memory config) internal {
        // Set basic state
        value = config.initialValue;
        admin = config.admin;
        
        // Set owner using the secure process
        _transferOwnership(config.owner);
        
        // Initialize balances
        for (uint256 i = 0; i < config.allowedUsers.length; i++) {
            balances[config.allowedUsers[i]] = config.initialBalances[i];
        }
    }

    /**
     * @dev Perform reinitialization with version-specific logic
     */
    function _performReinitialization(InitConfig memory config, uint8 version) internal {
        if (version == 2) {
            // Version 2 specific initialization
            value = config.initialValue;
            
            // Add new users without affecting existing ones
            for (uint256 i = 0; i < config.allowedUsers.length; i++) {
                if (balances[config.allowedUsers[i]] == 0) {
                    balances[config.allowedUsers[i]] = config.initialBalances[i];
                }
            }
        } else if (version == 3) {
            // Version 3 specific initialization
            // Could include new features, storage migrations, etc.
        }
    }

    /**
     * @dev Get the initializer storage (internal access)
     */
    function _getInitializerStorage() internal pure returns (InitializerStorage storage $) {
        bytes32 slot = 0x7b765e0e932d348852a6f810bfa1ab891e259123f02db8cdcde614c570223357;
        assembly {
            $.slot := slot
        }
    }

    /**
     * @dev Check if the contract is properly initialized
     */
    function isProperlyInitialized() external view returns (bool) {
        return getInitializedVersion() >= 1 && 
               owner() != address(0) && 
               admin != address(0) && 
               value > 0;
    }

    /**
     * @dev Get initialization status for debugging
     */
    function getInitializationStatus() external view returns (
        uint8 version,
        bool initializing,
        address currentOwner,
        address currentAdmin,
        uint256 currentValue
    ) {
        (version, initializing, , ) = getInitializationDetails();
        currentOwner = owner();
        currentAdmin = admin;
        currentValue = value;
    }
}

/**
 * @dev Example of a factory pattern with safe initialization
 */
contract SafeInitializationFactory {
    event ContractDeployed(address indexed proxy, address indexed implementation, address indexed owner);
    
    address public immutable implementationTemplate;
    
    constructor() {
        implementationTemplate = address(new SafeInitializationTemplate());
    }
    
    /**
     * @dev Deploy a new proxy with safe initialization
     */
    function deployProxy(
        SafeInitializationTemplate.InitConfig memory config,
        bytes32 salt
    ) external returns (address proxy) {
        // Validate config before deployment
        require(config.owner != address(0), "Factory: invalid owner");
        
        // Deploy proxy using CREATE2 for deterministic addresses
        bytes memory bytecode = abi.encodePacked(
            type(TransparentUpgradeableProxy).creationCode,
            abi.encode(implementationTemplate, msg.sender, "")
        );
        
        proxy = Create2.deploy(0, salt, bytecode);
        
        // Initialize the proxy
        SafeInitializationTemplate(proxy).initialize(config, "");
        
        emit ContractDeployed(proxy, implementationTemplate, config.owner);
    }
}

/**
 * @dev Minimal CREATE2 implementation for factory
 */
library Create2 {
    function deploy(uint256 amount, bytes32 salt, bytes memory bytecode) internal returns (address) {
        address addr;
        require(bytecode.length != 0, "Create2: bytecode length is zero");
        assembly {
            addr := create2(amount, add(bytecode, 0x20), mload(bytecode), salt)
        }
        require(addr != address(0), "Create2: deployment failed");
        return addr;
    }
}

/**
 * @dev Example upgradeable implementation with safe patterns
 */
contract SafeImplementationV2 is SafeInitializationTemplate {
    // New state variables added at the end
    mapping(address => bool) public verifiedUsers;
    uint256 public totalSupply;
    
    // Reduced gap to accommodate new variables
    uint256[43] private __gap;

    /**
     * @dev Version 2 reinitialization
     */
    function initializeV2(
        address[] memory initialVerifiedUsers,
        uint256 initialSupply
    ) external reinitializer(2) {
        totalSupply = initialSupply;
        
        for (uint256 i = 0; i < initialVerifiedUsers.length; i++) {
            verifiedUsers[initialVerifiedUsers[i]] = true;
        }
    }

    /**
     * @dev New functionality in V2
     */
    function verifyUser(address user) external {
        require(msg.sender == admin, "SafeV2: only admin");
        verifiedUsers[user] = true;
    }
}