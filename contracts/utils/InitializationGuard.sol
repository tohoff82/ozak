// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (utils/InitializationGuard.sol)

pragma solidity ^0.8.0;

import "./Address.sol";

/**
 * @dev Robust initialization protection utility that prevents re-initialization
 * and reentrancy during upgrade and initialization processes.
 * 
 * This contract provides enhanced security for upgradeable proxy patterns by:
 * - Preventing multiple initializations
 * - Supporting versioned re-initializers for upgrades
 * - Protecting against reentrancy during initialization
 * - Providing safe initialization state management
 */
abstract contract InitializationGuard {
    /**
     * @dev Storage struct for initialization state
     */
    struct InitializerStorage {
        uint8 initialized;     // Version of initialization completed
        bool initializing;     // Whether currently in initialization
        uint256 initBlock;     // Block number when initialization started
        address initCaller;    // Address that started initialization
    }

    /**
     * @dev Storage slot for initializer state
     * This is keccak256("openzeppelin.upgrades.InitializerStorage") - 1
     */
    bytes32 private constant INITIALIZER_STORAGE_SLOT = 
        0x7b765e0e932d348852a6f810bfa1ab891e259123f02db8cdcde614c570223357;

    /**
     * @dev Emitted when initialization starts
     */
    event InitializationStarted(uint8 version, address caller);

    /**
     * @dev Emitted when initialization completes
     */
    event InitializationCompleted(uint8 version, address caller);

    /**
     * @dev Emitted when initialization is disabled
     */
    event InitializationDisabled();

    /**
     * @dev Error thrown when contract is already initialized
     */
    error AlreadyInitialized(uint8 currentVersion, uint8 requestedVersion);

    /**
     * @dev Error thrown when trying to initialize during initialization
     */
    error InitializationInProgress(address caller, uint256 startBlock);

    /**
     * @dev Error thrown when reentrancy is detected
     */
    error InitializationReentrancyDetected(address caller, address currentCaller);

    /**
     * @dev Error thrown when initialization version is invalid
     */
    error InvalidInitializationVersion(uint8 requestedVersion, uint8 currentVersion);

    /**
     * @dev Modifier that defines a protected initializer function
     * Can only be called once per contract
     */
    modifier initializer() {
        InitializerStorage storage $ = _getInitializerStorage();
        
        bool isTopLevelCall = !$.initializing;
        uint8 currentVersion = $.initialized;
        
        // Check if already initialized
        if (currentVersion >= 1) {
            revert AlreadyInitialized(currentVersion, 1);
        }
        
        // Check for reentrancy
        if ($.initializing && $.initCaller != msg.sender) {
            revert InitializationReentrancyDetected(msg.sender, $.initCaller);
        }
        
        // For contracts in construction, allow initialization
        bool isConstructor = !Address.isContract(address(this));
        
        if (!isConstructor && !isTopLevelCall) {
            revert InitializationInProgress($.initCaller, $.initBlock);
        }
        
        $.initialized = 1;
        if (isTopLevelCall) {
            $.initializing = true;
            $.initBlock = block.number;
            $.initCaller = msg.sender;
            emit InitializationStarted(1, msg.sender);
        }
        
        _;
        
        if (isTopLevelCall) {
            $.initializing = false;
            $.initBlock = 0;
            $.initCaller = address(0);
            emit InitializationCompleted(1, msg.sender);
        }
    }

    /**
     * @dev Modifier that defines a protected re-initializer function
     * Can be called to migrate storage during upgrades
     * @param version The version to initialize to
     */
    modifier reinitializer(uint8 version) {
        InitializerStorage storage $ = _getInitializerStorage();
        
        uint8 currentVersion = $.initialized;
        
        // Version must be higher than current
        if (version <= currentVersion) {
            revert InvalidInitializationVersion(version, currentVersion);
        }
        
        // Cannot reinitialize during initialization
        if ($.initializing) {
            revert InitializationInProgress($.initCaller, $.initBlock);
        }
        
        // Version cannot be too high (prevent mistakes)
        if (version > currentVersion + 10) {
            revert InvalidInitializationVersion(version, currentVersion);
        }
        
        $.initialized = version;
        $.initializing = true;
        $.initBlock = block.number;
        $.initCaller = msg.sender;
        
        emit InitializationStarted(version, msg.sender);
        
        _;
        
        $.initializing = false;
        $.initBlock = 0;
        $.initCaller = address(0);
        
        emit InitializationCompleted(version, msg.sender);
    }

    /**
     * @dev Modifier that prevents initialization after construction
     * Use in constructors to prevent initialization of the implementation
     */
    modifier disableInitializers() {
        InitializerStorage storage $ = _getInitializerStorage();
        
        if ($.initializing) {
            revert InitializationInProgress($.initCaller, $.initBlock);
        }
        
        if ($.initialized != type(uint8).max) {
            $.initialized = type(uint8).max;
            emit InitializationDisabled();
        }
        
        _;
    }

    /**
     * @dev Modifier to protect functions from being called during initialization
     */
    modifier notDuringInitialization() {
        InitializerStorage storage $ = _getInitializerStorage();
        
        if ($.initializing) {
            revert InitializationInProgress($.initCaller, $.initBlock);
        }
        
        _;
    }

    /**
     * @dev Returns the initialization storage struct
     */
    function _getInitializerStorage() private pure returns (InitializerStorage storage $) {
        assembly {
            $.slot := INITIALIZER_STORAGE_SLOT
        }
    }

    /**
     * @dev Disable initializers - prevents any future initialization
     * Should be called in implementation constructors
     */
    function _disableInitializers() internal {
        InitializerStorage storage $ = _getInitializerStorage();
        
        if ($.initializing) {
            revert InitializationInProgress($.initCaller, $.initBlock);
        }
        
        if ($.initialized != type(uint8).max) {
            $.initialized = type(uint8).max;
            emit InitializationDisabled();
        }
    }

    /**
     * @dev Get the current initialization version
     * @return version Current initialization version
     */
    function getInitializedVersion() public view returns (uint8 version) {
        InitializerStorage storage $ = _getInitializerStorage();
        return $.initialized;
    }

    /**
     * @dev Check if contract is currently being initialized
     * @return initializing Whether initialization is in progress
     */
    function isInitializing() public view returns (bool initializing) {
        InitializerStorage storage $ = _getInitializerStorage();
        return $.initializing;
    }

    /**
     * @dev Get initialization details
     * @return version Current version
     * @return initializing Whether currently initializing
     * @return initBlock Block when initialization started (0 if not initializing)
     * @return initCaller Address that started initialization (zero if not initializing)
     */
    function getInitializationDetails() public view returns (
        uint8 version,
        bool initializing,
        uint256 initBlock,
        address initCaller
    ) {
        InitializerStorage storage $ = _getInitializerStorage();
        return ($.initialized, $.initializing, $.initBlock, $.initCaller);
    }

    /**
     * @dev Check if a specific version has been initialized
     * @param version Version to check
     * @return initialized Whether the version has been initialized
     */
    function isVersionInitialized(uint8 version) public view returns (bool initialized) {
        InitializerStorage storage $ = _getInitializerStorage();
        return $.initialized >= version;
    }
}

/**
 * @dev Extension that provides reentrancy protection during initialization
 */
abstract contract InitializationGuardReentrancyProtection is InitializationGuard {
    /**
     * @dev Reentrancy protection state
     */
    uint256 private constant NOT_ENTERED = 1;
    uint256 private constant ENTERED = 2;

    /**
     * @dev Storage slot for reentrancy state
     */
    bytes32 private constant REENTRANCY_STORAGE_SLOT = 
        keccak256("openzeppelin.upgrades.ReentrancyStorage");

    /**
     * @dev Error thrown when reentrancy is detected
     */
    error ReentrancyDuringInitialization();

    /**
     * @dev Modifier that prevents reentrancy during initialization
     */
    modifier nonReentrantInitializer() {
        bytes32 slot = REENTRANCY_STORAGE_SLOT;
        uint256 status;
        
        assembly {
            status := sload(slot)
        }
        
        if (status == ENTERED) {
            revert ReentrancyDuringInitialization();
        }
        
        assembly {
            sstore(slot, ENTERED)
        }
        
        _;
        
        assembly {
            sstore(slot, NOT_ENTERED)
        }
    }

    /**
     * @dev Combined initializer with reentrancy protection
     */
    modifier safeInitializer() {
        initializer();
        nonReentrantInitializer();
        _;
    }

    /**
     * @dev Combined reinitializer with reentrancy protection
     */
    modifier safeReinitializer(uint8 version) {
        reinitializer(version);
        nonReentrantInitializer();
        _;
    }
}

/**
 * @dev Utility contract for safe initialization patterns
 */
abstract contract SafeInitializationPatterns is InitializationGuardReentrancyProtection {
    /**
     * @dev Safe initialization that validates caller and parameters
     * @param expectedCaller Expected caller address (use address(0) to skip check)
     * @param data Initialization data to validate
     */
    modifier validatedInitializer(address expectedCaller, bytes memory data) {
        if (expectedCaller != address(0) && msg.sender != expectedCaller) {
            revert("SafeInitialization: unauthorized caller");
        }
        
        if (data.length == 0) {
            revert("SafeInitialization: empty initialization data");
        }
        
        _;
    }

    /**
     * @dev Example safe initialization function
     * @param owner Initial owner address
     * @param data Additional initialization data
     */
    function __SafeInitialization_init(
        address owner,
        bytes memory data
    ) internal safeInitializer validatedInitializer(address(0), data) {
        require(owner != address(0), "SafeInitialization: owner is zero address");
        // Implementation-specific initialization would go here
    }

    /**
     * @dev Example safe reinitializer function
     * @param version Version to reinitialize to
     * @param data Reinitialization data
     */
    function __SafeInitialization_reinit(
        uint8 version,
        bytes memory data
    ) internal safeReinitializer(version) validatedInitializer(address(0), data) {
        // Implementation-specific reinitialization would go here
    }
}