// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (utils/ReentrancyGuard.sol)

pragma solidity ^0.8.0;

/**
 * @dev Contract module that helps prevent reentrant calls to a function.
 *
 * Inheriting from `ReentrancyGuard` will make the {nonReentrant} modifier
 * available, which can be applied to functions to make sure there are no nested
 * (reentrant) calls to them.
 *
 * Note that because there is a single `nonReentrant` guard, functions marked as
 * `nonReentrant` may not call one another. This can be worked around by making
 * those functions `private`, and then adding `external` `nonReentrant` entry
 * points to them.
 *
 * TIP: If you would like to learn more about reentrancy and alternative ways
 * to protect against it, check out our blog post
 * https://blog.openzeppelin.com/reentrancy-after-istanbul/[Reentrancy After Istanbul].
 */
abstract contract ReentrancyGuard {
    // Booleans are more expensive than uint256 or any type that takes up a full
    // word because each write operation emits an extra SLOAD to first read the
    // slot's contents, replace the bits taken up by the boolean, and then write
    // back. This is the compiler's defense against contract upgrades and
    // pointer aliasing, and it cannot be disabled.

    // The values being non-zero value makes deployment a bit more expensive,
    // but in exchange the refund on every call to nonReentrant will be lower in
    // amount. Since refunds are capped to a percentage of the total
    // transaction's gas, it is best to keep them low in cases like this one, to
    // increase the likelihood of the full refund coming into effect.
    uint256 private constant NOT_ENTERED = 1;
    uint256 private constant ENTERED = 2;

    uint256 private _status;

    /**
     * @dev Unauthorized reentrant call.
     */
    error ReentrancyGuardReentrantCall();

    constructor() {
        _status = NOT_ENTERED;
    }

    /**
     * @dev Prevents a contract from calling itself, directly or indirectly.
     * Calling a `nonReentrant` function from another `nonReentrant`
     * function is not supported. It is possible to prevent this from happening
     * by making the `nonReentrant` function external, and making it call a
     * `private` function that does the actual work.
     */
    modifier nonReentrant() {
        _nonReentrantBefore();
        _;
        _nonReentrantAfter();
    }

    function _nonReentrantBefore() private {
        // On the first call to nonReentrant, _status will be NOT_ENTERED
        if (_status == ENTERED) {
            revert ReentrancyGuardReentrantCall();
        }

        // Any calls to nonReentrant after this point will fail
        _status = ENTERED;
    }

    function _nonReentrantAfter() private {
        // By storing the original value once again, a refund is triggered (see
        // https://eips.ethereum.org/EIPS/eip-2200)
        _status = NOT_ENTERED;
    }

    /**
     * @dev Returns true if the reentrancy guard is currently set to "entered", which indicates there is a
     * `nonReentrant` function in the call stack.
     */
    function _reentrancyGuardEntered() internal view returns (bool) {
        return _status == ENTERED;
    }
}

/**
 * @dev Extension of ReentrancyGuard that supports upgradeable contracts.
 * This version uses storage slots to avoid storage layout issues in upgradeable contracts.
 */
abstract contract ReentrancyGuardUpgradeable {
    // Storage slot for reentrancy status
    // This is keccak256("openzeppelin.storage.ReentrancyGuard") - 1
    bytes32 private constant REENTRANCY_GUARD_STORAGE_SLOT = 
        0x9b779b17422d0df92223018b32b4d1fa46e071723d6817e2486d003becc55f00;

    uint256 private constant NOT_ENTERED = 1;
    uint256 private constant ENTERED = 2;

    /**
     * @dev Unauthorized reentrant call.
     */
    error ReentrancyGuardReentrantCall();

    /**
     * @dev Emitted when reentrancy protection is initialized
     */
    event ReentrancyGuardInitialized();

    /**
     * @dev Initializes the reentrancy guard
     */
    function __ReentrancyGuard_init() internal {
        __ReentrancyGuard_init_unchained();
    }

    function __ReentrancyGuard_init_unchained() internal {
        _setReentrancyGuardStatus(NOT_ENTERED);
        emit ReentrancyGuardInitialized();
    }

    /**
     * @dev Prevents a contract from calling itself, directly or indirectly.
     */
    modifier nonReentrant() {
        _nonReentrantBefore();
        _;
        _nonReentrantAfter();
    }

    function _nonReentrantBefore() private {
        uint256 status = _getReentrancyGuardStatus();
        if (status == ENTERED) {
            revert ReentrancyGuardReentrantCall();
        }
        _setReentrancyGuardStatus(ENTERED);
    }

    function _nonReentrantAfter() private {
        _setReentrancyGuardStatus(NOT_ENTERED);
    }

    /**
     * @dev Returns true if the reentrancy guard is currently set to "entered"
     */
    function _reentrancyGuardEntered() internal view returns (bool) {
        return _getReentrancyGuardStatus() == ENTERED;
    }

    /**
     * @dev Get the current reentrancy guard status
     */
    function _getReentrancyGuardStatus() private view returns (uint256 status) {
        bytes32 slot = REENTRANCY_GUARD_STORAGE_SLOT;
        assembly {
            status := sload(slot)
        }
    }

    /**
     * @dev Set the reentrancy guard status
     */
    function _setReentrancyGuardStatus(uint256 status) private {
        bytes32 slot = REENTRANCY_GUARD_STORAGE_SLOT;
        assembly {
            sstore(slot, status)
        }
    }
}

/**
 * @dev Extension that provides specific protection for upgrade operations
 */
abstract contract UpgradeReentrancyGuard is ReentrancyGuardUpgradeable {
    // Storage slot for upgrade-specific reentrancy status
    bytes32 private constant UPGRADE_REENTRANCY_STORAGE_SLOT = 
        keccak256("openzeppelin.storage.UpgradeReentrancyGuard");

    /**
     * @dev Emitted when an upgrade operation starts
     */
    event UpgradeOperationStarted(address indexed caller, bytes4 indexed selector);

    /**
     * @dev Emitted when an upgrade operation completes
     */
    event UpgradeOperationCompleted(address indexed caller, bytes4 indexed selector);

    /**
     * @dev Error thrown when trying to perform upgrade during another upgrade
     */
    error UpgradeInProgress();

    /**
     * @dev Error thrown when external calls are made during upgrade
     */
    error ExternalCallDuringUpgrade();

    /**
     * @dev Modifier that prevents reentrancy during upgrade operations
     */
    modifier nonReentrantUpgrade() {
        _upgradeReentrancyBefore();
        _;
        _upgradeReentrancyAfter();
    }

    /**
     * @dev Modifier that prevents external calls during upgrade
     */
    modifier noExternalCallsDuringUpgrade() {
        if (_isUpgradeInProgress()) {
            revert ExternalCallDuringUpgrade();
        }
        _;
    }

    function _upgradeReentrancyBefore() private {
        if (_isUpgradeInProgress()) {
            revert UpgradeInProgress();
        }
        
        _setUpgradeInProgress(true);
        emit UpgradeOperationStarted(msg.sender, msg.sig);
    }

    function _upgradeReentrancyAfter() private {
        _setUpgradeInProgress(false);
        emit UpgradeOperationCompleted(msg.sender, msg.sig);
    }

    /**
     * @dev Check if an upgrade is currently in progress
     */
    function _isUpgradeInProgress() internal view returns (bool inProgress) {
        bytes32 slot = UPGRADE_REENTRANCY_STORAGE_SLOT;
        assembly {
            inProgress := sload(slot)
        }
    }

    /**
     * @dev Set upgrade in progress status
     */
    function _setUpgradeInProgress(bool inProgress) private {
        bytes32 slot = UPGRADE_REENTRANCY_STORAGE_SLOT;
        assembly {
            sstore(slot, inProgress)
        }
    }

    /**
     * @dev Get upgrade status for external monitoring
     */
    function isUpgradeInProgress() external view returns (bool) {
        return _isUpgradeInProgress();
    }
}

/**
 * @dev Extension that provides gas-efficient reentrancy protection for specific function selectors
 */
abstract contract SelectorBasedReentrancyGuard {
    // Mapping from function selector to reentrancy status
    mapping(bytes4 => uint256) private _selectorStatus;
    
    uint256 private constant NOT_ENTERED = 1;
    uint256 private constant ENTERED = 2;

    /**
     * @dev Unauthorized reentrant call for specific selector.
     */
    error SelectorReentrancyGuardReentrantCall(bytes4 selector);

    /**
     * @dev Prevents reentrancy for a specific function selector
     */
    modifier nonReentrantSelector(bytes4 selector) {
        if (_selectorStatus[selector] == ENTERED) {
            revert SelectorReentrancyGuardReentrantCall(selector);
        }

        _selectorStatus[selector] = ENTERED;
        _;
        _selectorStatus[selector] = NOT_ENTERED;
    }

    /**
     * @dev Prevents reentrancy for the current function
     */
    modifier nonReentrantFunction() {
        bytes4 selector = msg.sig;
        if (_selectorStatus[selector] == ENTERED) {
            revert SelectorReentrancyGuardReentrantCall(selector);
        }

        _selectorStatus[selector] = ENTERED;
        _;
        _selectorStatus[selector] = NOT_ENTERED;
    }

    /**
     * @dev Check if a specific selector is currently being executed
     */
    function _isSelectorEntered(bytes4 selector) internal view returns (bool) {
        return _selectorStatus[selector] == ENTERED;
    }

    /**
     * @dev Get the status of multiple selectors
     */
    function getSelectorStatuses(bytes4[] memory selectors) external view returns (bool[] memory statuses) {
        statuses = new bool[](selectors.length);
        for (uint256 i = 0; i < selectors.length; i++) {
            statuses[i] = _isSelectorEntered(selectors[i]);
        }
    }
}

/**
 * @dev Comprehensive reentrancy guard that combines all protection mechanisms
 */
abstract contract ComprehensiveReentrancyGuard is 
    ReentrancyGuardUpgradeable, 
    UpgradeReentrancyGuard, 
    SelectorBasedReentrancyGuard 
{
    /**
     * @dev Initialize all reentrancy protection mechanisms
     */
    function __ComprehensiveReentrancyGuard_init() internal {
        __ReentrancyGuard_init_unchained();
    }

    /**
     * @dev Combined modifier for maximum protection during upgrades
     */
    modifier fullyProtected() {
        nonReentrant();
        nonReentrantUpgrade();
        nonReentrantFunction();
        _;
    }

    /**
     * @dev Get comprehensive reentrancy status
     */
    function getReentrancyStatus() external view returns (
        bool generalReentrancy,
        bool upgradeInProgress,
        bool currentFunctionEntered
    ) {
        generalReentrancy = _reentrancyGuardEntered();
        upgradeInProgress = _isUpgradeInProgress();
        currentFunctionEntered = _isSelectorEntered(msg.sig);
    }
}