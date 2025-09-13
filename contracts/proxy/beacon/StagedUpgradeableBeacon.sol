// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (proxy/beacon/StagedUpgradeableBeacon.sol)

pragma solidity ^0.8.0;

import "./UpgradeableBeacon.sol";
import "../../utils/Address.sol";

/**
 * @dev Enhanced beacon that supports staged upgrades with canary deployments and rollback capabilities.
 * This contract mitigates the "blast radius" risk by allowing gradual rollout of upgrades.
 */
contract StagedUpgradeableBeacon is UpgradeableBeacon {
    // Upgrade staging state
    address public pendingImplementation;
    uint256 public upgradeDelay;
    uint256 public upgradeTimestamp;
    bool public upgradeExecuted;
    
    // Canary proxy management
    address[] public canaryProxies;
    mapping(address => bool) public isCanaryProxy;
    uint256 public canaryTestDuration;
    uint256 public canaryStartTime;
    bool public canaryTestPassed;
    
    // Rollback functionality
    address public previousImplementation;
    bool public rollbackEnabled;
    
    // Emergency controls
    bool public paused;
    address public emergencyAdmin;

    /**
     * @dev Emitted when an upgrade is staged
     */
    event UpgradeStaged(
        address indexed newImplementation,
        uint256 executeTime,
        uint256 canaryDuration
    );

    /**
     * @dev Emitted when a canary test starts
     */
    event CanaryTestStarted(
        address indexed implementation,
        address[] canaryProxies,
        uint256 testDuration
    );

    /**
     * @dev Emitted when a canary test completes
     */
    event CanaryTestCompleted(
        address indexed implementation,
        bool passed,
        string reason
    );

    /**
     * @dev Emitted when an upgrade is executed
     */
    event UpgradeExecuted(
        address indexed previousImplementation,
        address indexed newImplementation
    );

    /**
     * @dev Emitted when an upgrade is cancelled
     */
    event UpgradeCancelled(
        address indexed cancelledImplementation,
        string reason
    );

    /**
     * @dev Emitted when a rollback is executed
     */
    event RollbackExecuted(
        address indexed currentImplementation,
        address indexed rolledBackTo
    );

    /**
     * @dev Emitted when the beacon is paused or unpaused
     */
    event PausedStateChanged(bool paused);

    modifier onlyOwnerOrEmergencyAdmin() {
        require(
            msg.sender == owner() || msg.sender == emergencyAdmin,
            "StagedUpgradeableBeacon: caller is not owner or emergency admin"
        );
        _;
    }

    modifier whenNotPaused() {
        require(!paused, "StagedUpgradeableBeacon: beacon is paused");
        _;
    }

    modifier whenPaused() {
        require(paused, "StagedUpgradeableBeacon: beacon is not paused");
        _;
    }

    /**
     * @dev Constructor
     * @param implementation_ Initial implementation address
     * @param upgradeDelay_ Default delay for upgrades (e.g., 24 hours)
     * @param canaryTestDuration_ Default canary test duration (e.g., 2 hours)
     * @param emergencyAdmin_ Emergency admin address (can pause/unpause)
     */
    constructor(
        address implementation_,
        uint256 upgradeDelay_,
        uint256 canaryTestDuration_,
        address emergencyAdmin_
    ) UpgradeableBeacon(implementation_) {
        require(upgradeDelay_ >= 1 hours, "StagedUpgradeableBeacon: upgrade delay too short");
        require(canaryTestDuration_ >= 30 minutes, "StagedUpgradeableBeacon: canary test duration too short");
        require(emergencyAdmin_ != address(0), "StagedUpgradeableBeacon: emergency admin is zero address");
        
        upgradeDelay = upgradeDelay_;
        canaryTestDuration = canaryTestDuration_;
        emergencyAdmin = emergencyAdmin_;
        rollbackEnabled = true;
    }

    /**
     * @dev Override implementation() to support paused state
     */
    function implementation() public view virtual override returns (address) {
        if (paused) {
            revert("StagedUpgradeableBeacon: beacon is paused");
        }
        return super.implementation();
    }

    /**
     * @dev Stage an upgrade with canary testing
     * @param newImplementation New implementation address
     * @param customDelay Custom delay override (0 to use default)
     * @param customCanaryDuration Custom canary duration override (0 to use default)
     */
    function stageUpgrade(
        address newImplementation,
        uint256 customDelay,
        uint256 customCanaryDuration
    ) external onlyOwner whenNotPaused {
        require(pendingImplementation == address(0), "StagedUpgradeableBeacon: upgrade already staged");
        require(Address.isContract(newImplementation), "StagedUpgradeableBeacon: implementation is not a contract");
        require(newImplementation != implementation(), "StagedUpgradeableBeacon: same implementation");

        uint256 delay = customDelay > 0 ? customDelay : upgradeDelay;
        uint256 canaryDuration = customCanaryDuration > 0 ? customCanaryDuration : canaryTestDuration;
        
        require(delay >= 1 hours, "StagedUpgradeableBeacon: delay too short");
        require(canaryDuration >= 30 minutes, "StagedUpgradeableBeacon: canary duration too short");

        pendingImplementation = newImplementation;
        upgradeTimestamp = block.timestamp + delay;
        upgradeExecuted = false;
        canaryTestPassed = false;

        emit UpgradeStaged(newImplementation, upgradeTimestamp, canaryDuration);
    }

    /**
     * @dev Start canary testing phase
     */
    function startCanaryTest() external onlyOwner whenNotPaused {
        require(pendingImplementation != address(0), "StagedUpgradeableBeacon: no pending upgrade");
        require(canaryProxies.length > 0, "StagedUpgradeableBeacon: no canary proxies configured");
        require(canaryStartTime == 0, "StagedUpgradeableBeacon: canary test already started");

        canaryStartTime = block.timestamp;
        
        emit CanaryTestStarted(pendingImplementation, canaryProxies, canaryTestDuration);
    }

    /**
     * @dev Complete canary testing (can be called by owner or emergency admin)
     * @param passed Whether the canary test passed
     * @param reason Reason for the test result
     */
    function completeCanaryTest(bool passed, string memory reason) external onlyOwnerOrEmergencyAdmin {
        require(canaryStartTime > 0, "StagedUpgradeableBeacon: canary test not started");
        require(
            block.timestamp >= canaryStartTime + canaryTestDuration || msg.sender == emergencyAdmin,
            "StagedUpgradeableBeacon: canary test duration not met"
        );

        canaryTestPassed = passed;
        
        emit CanaryTestCompleted(pendingImplementation, passed, reason);

        if (!passed) {
            // Cancel the upgrade if canary test failed
            _cancelUpgrade("Canary test failed");
        }
    }

    /**
     * @dev Execute the staged upgrade
     */
    function executeUpgrade() external onlyOwner whenNotPaused {
        require(pendingImplementation != address(0), "StagedUpgradeableBeacon: no pending upgrade");
        require(block.timestamp >= upgradeTimestamp, "StagedUpgradeableBeacon: upgrade not ready");
        require(canaryTestPassed || canaryProxies.length == 0, "StagedUpgradeableBeacon: canary test not passed");
        require(!upgradeExecuted, "StagedUpgradeableBeacon: upgrade already executed");

        address oldImplementation = implementation();
        
        // Store previous implementation for rollback
        if (rollbackEnabled) {
            previousImplementation = oldImplementation;
        }

        // Execute the upgrade
        _setImplementation(pendingImplementation);
        upgradeExecuted = true;

        emit UpgradeExecuted(oldImplementation, pendingImplementation);

        // Reset staging state
        _resetUpgradeState();
    }

    /**
     * @dev Cancel a staged upgrade
     * @param reason Reason for cancellation
     */
    function cancelUpgrade(string memory reason) external onlyOwnerOrEmergencyAdmin {
        require(pendingImplementation != address(0), "StagedUpgradeableBeacon: no pending upgrade");
        _cancelUpgrade(reason);
    }

    /**
     * @dev Rollback to previous implementation
     */
    function rollback() external onlyOwnerOrEmergencyAdmin {
        require(rollbackEnabled, "StagedUpgradeableBeacon: rollback disabled");
        require(previousImplementation != address(0), "StagedUpgradeableBeacon: no previous implementation");
        require(previousImplementation != implementation(), "StagedUpgradeableBeacon: already at previous implementation");

        address currentImplementation = implementation();
        _setImplementation(previousImplementation);

        emit RollbackExecuted(currentImplementation, previousImplementation);
    }

    /**
     * @dev Add canary proxies for testing
     * @param proxies Array of proxy addresses to add as canaries
     */
    function addCanaryProxies(address[] memory proxies) external onlyOwner {
        for (uint256 i = 0; i < proxies.length; i++) {
            address proxy = proxies[i];
            require(proxy != address(0), "StagedUpgradeableBeacon: proxy is zero address");
            require(!isCanaryProxy[proxy], "StagedUpgradeableBeacon: proxy already added");
            
            canaryProxies.push(proxy);
            isCanaryProxy[proxy] = true;
        }
    }

    /**
     * @dev Remove canary proxies
     * @param proxies Array of proxy addresses to remove
     */
    function removeCanaryProxies(address[] memory proxies) external onlyOwner {
        for (uint256 i = 0; i < proxies.length; i++) {
            address proxy = proxies[i];
            require(isCanaryProxy[proxy], "StagedUpgradeableBeacon: proxy not found");
            
            isCanaryProxy[proxy] = false;
            
            // Remove from array
            for (uint256 j = 0; j < canaryProxies.length; j++) {
                if (canaryProxies[j] == proxy) {
                    canaryProxies[j] = canaryProxies[canaryProxies.length - 1];
                    canaryProxies.pop();
                    break;
                }
            }
        }
    }

    /**
     * @dev Pause the beacon (emergency function)
     */
    function pause() external onlyOwnerOrEmergencyAdmin {
        paused = true;
        emit PausedStateChanged(true);
    }

    /**
     * @dev Unpause the beacon
     */
    function unpause() external onlyOwner {
        paused = false;
        emit PausedStateChanged(false);
    }

    /**
     * @dev Set emergency admin
     * @param newEmergencyAdmin New emergency admin address
     */
    function setEmergencyAdmin(address newEmergencyAdmin) external onlyOwner {
        require(newEmergencyAdmin != address(0), "StagedUpgradeableBeacon: emergency admin is zero address");
        emergencyAdmin = newEmergencyAdmin;
    }

    /**
     * @dev Configure upgrade parameters
     * @param newUpgradeDelay New default upgrade delay
     * @param newCanaryTestDuration New default canary test duration
     */
    function configureUpgradeParameters(
        uint256 newUpgradeDelay,
        uint256 newCanaryTestDuration
    ) external onlyOwner {
        require(newUpgradeDelay >= 1 hours, "StagedUpgradeableBeacon: upgrade delay too short");
        require(newCanaryTestDuration >= 30 minutes, "StagedUpgradeableBeacon: canary test duration too short");
        
        upgradeDelay = newUpgradeDelay;
        canaryTestDuration = newCanaryTestDuration;
    }

    /**
     * @dev Enable or disable rollback functionality
     * @param enabled Whether rollback should be enabled
     */
    function setRollbackEnabled(bool enabled) external onlyOwner {
        rollbackEnabled = enabled;
    }

    /**
     * @dev Get canary proxies
     * @return Array of canary proxy addresses
     */
    function getCanaryProxies() external view returns (address[] memory) {
        return canaryProxies;
    }

    /**
     * @dev Get upgrade status
     * @return Details about current upgrade state
     */
    function getUpgradeStatus() external view returns (
        address pending,
        uint256 executeTime,
        bool executed,
        bool canaryPassed,
        uint256 canaryStart,
        uint256 canaryDuration
    ) {
        return (
            pendingImplementation,
            upgradeTimestamp,
            upgradeExecuted,
            canaryTestPassed,
            canaryStartTime,
            canaryTestDuration
        );
    }

    /**
     * @dev Internal function to cancel upgrade
     */
    function _cancelUpgrade(string memory reason) internal {
        address cancelled = pendingImplementation;
        _resetUpgradeState();
        emit UpgradeCancelled(cancelled, reason);
    }

    /**
     * @dev Internal function to reset upgrade state
     */
    function _resetUpgradeState() internal {
        pendingImplementation = address(0);
        upgradeTimestamp = 0;
        upgradeExecuted = false;
        canaryTestPassed = false;
        canaryStartTime = 0;
    }
}