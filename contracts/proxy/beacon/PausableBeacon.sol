// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (proxy/beacon/PausableBeacon.sol)

pragma solidity ^0.8.0;

import "./UpgradeableBeacon.sol";
import "../../utils/Address.sol";

/**
 * @dev Extension of UpgradeableBeacon that adds pause functionality for emergency situations.
 * When paused, all proxy calls through this beacon will revert, providing a circuit breaker
 * mechanism for critical issues.
 */
contract PausableBeacon is UpgradeableBeacon {
    bool private _paused;
    address public emergencyAdmin;
    
    // Circuit breaker configuration
    uint256 public maxPauseDuration;
    uint256 public pausedAt;
    bool public autoPauseEnabled;
    
    // Rollback functionality
    address public previousImplementation;
    bool public rollbackAvailable;

    /**
     * @dev Emitted when the pause state changes
     */
    event PausedStateChanged(address indexed admin, bool paused, string reason);

    /**
     * @dev Emitted when emergency admin changes
     */
    event EmergencyAdminChanged(address indexed previousAdmin, address indexed newAdmin);

    /**
     * @dev Emitted when auto-pause is triggered
     */
    event AutoPauseTriggered(string reason);

    /**
     * @dev Emitted when a rollback is executed
     */
    event RollbackExecuted(address indexed previousImplementation, address indexed newImplementation);

    /**
     * @dev Emitted when max pause duration is reached and beacon is auto-unpaused
     */
    event AutoUnpauseExecuted(uint256 pauseDuration);

    modifier onlyOwnerOrEmergencyAdmin() {
        require(
            msg.sender == owner() || msg.sender == emergencyAdmin,
            "PausableBeacon: caller is not owner or emergency admin"
        );
        _;
    }

    modifier whenNotPaused() {
        require(!_paused, "PausableBeacon: beacon is paused");
        _;
    }

    modifier whenPaused() {
        require(_paused, "PausableBeacon: beacon is not paused");
        _;
    }

    /**
     * @dev Constructor
     * @param implementation_ Initial implementation address
     * @param emergencyAdmin_ Emergency admin address (can pause/unpause)
     * @param maxPauseDuration_ Maximum time beacon can remain paused (0 = unlimited)
     */
    constructor(
        address implementation_,
        address emergencyAdmin_,
        uint256 maxPauseDuration_
    ) UpgradeableBeacon(implementation_) {
        require(emergencyAdmin_ != address(0), "PausableBeacon: emergency admin is zero address");
        
        emergencyAdmin = emergencyAdmin_;
        maxPauseDuration = maxPauseDuration_;
        rollbackAvailable = false;
    }

    /**
     * @dev Override implementation() to check pause state and auto-unpause if needed
     */
    function implementation() public view virtual override returns (address) {
        // Check if auto-unpause should occur
        if (_paused && maxPauseDuration > 0 && block.timestamp >= pausedAt + maxPauseDuration) {
            revert("PausableBeacon: auto-unpause required");
        }
        
        if (_paused) {
            revert("PausableBeacon: beacon is paused");
        }
        
        return super.implementation();
    }

    /**
     * @dev Override upgradeTo to save previous implementation for rollback
     */
    function upgradeTo(address newImplementation) public virtual override onlyOwner whenNotPaused {
        require(Address.isContract(newImplementation), "PausableBeacon: implementation is not a contract");
        require(newImplementation != implementation(), "PausableBeacon: same implementation");
        
        // Save current implementation for potential rollback
        previousImplementation = implementation();
        rollbackAvailable = true;
        
        super.upgradeTo(newImplementation);
    }

    /**
     * @dev Returns true if the beacon is paused
     */
    function paused() public view returns (bool) {
        return _paused;
    }

    /**
     * @dev Pause the beacon (emergency function)
     * @param reason Reason for pausing
     */
    function pause(string memory reason) external onlyOwnerOrEmergencyAdmin whenNotPaused {
        _paused = true;
        pausedAt = block.timestamp;
        emit PausedStateChanged(msg.sender, true, reason);
    }

    /**
     * @dev Unpause the beacon
     * @param reason Reason for unpausing
     */
    function unpause(string memory reason) external onlyOwnerOrEmergencyAdmin whenPaused {
        _paused = false;
        pausedAt = 0;
        emit PausedStateChanged(msg.sender, false, reason);
    }

    /**
     * @dev Auto-unpause the beacon if max pause duration has been reached
     */
    function autoUnpause() external {
        require(_paused, "PausableBeacon: beacon is not paused");
        require(maxPauseDuration > 0, "PausableBeacon: auto-unpause not enabled");
        require(block.timestamp >= pausedAt + maxPauseDuration, "PausableBeacon: max pause duration not reached");
        
        uint256 pauseDuration = block.timestamp - pausedAt;
        _paused = false;
        pausedAt = 0;
        
        emit AutoUnpauseExecuted(pauseDuration);
        emit PausedStateChanged(address(this), false, "Auto-unpause due to max duration reached");
    }

    /**
     * @dev Emergency rollback to previous implementation
     */
    function emergencyRollback() external onlyOwnerOrEmergencyAdmin {
        require(rollbackAvailable, "PausableBeacon: no rollback available");
        require(previousImplementation != address(0), "PausableBeacon: no previous implementation");
        require(Address.isContract(previousImplementation), "PausableBeacon: previous implementation is not a contract");
        
        address currentImpl = implementation();
        
        // Perform rollback
        _setImplementation(previousImplementation);
        
        // Update rollback state
        rollbackAvailable = false;
        address temp = previousImplementation;
        previousImplementation = currentImpl;
        
        emit RollbackExecuted(currentImpl, temp);
        
        // Automatically unpause after rollback
        if (_paused) {
            _paused = false;
            pausedAt = 0;
            emit PausedStateChanged(msg.sender, false, "Auto-unpause after rollback");
        }
    }

    /**
     * @dev Pause and rollback in one transaction (for critical issues)
     * @param reason Reason for pause and rollback
     */
    function pauseAndRollback(string memory reason) external onlyOwnerOrEmergencyAdmin whenNotPaused {
        require(rollbackAvailable, "PausableBeacon: no rollback available");
        
        // First pause
        _paused = true;
        pausedAt = block.timestamp;
        emit PausedStateChanged(msg.sender, true, reason);
        
        // Then rollback
        emergencyRollback();
    }

    /**
     * @dev Set emergency admin
     * @param newEmergencyAdmin New emergency admin address
     */
    function setEmergencyAdmin(address newEmergencyAdmin) external onlyOwner {
        require(newEmergencyAdmin != address(0), "PausableBeacon: emergency admin is zero address");
        
        address previousAdmin = emergencyAdmin;
        emergencyAdmin = newEmergencyAdmin;
        
        emit EmergencyAdminChanged(previousAdmin, newEmergencyAdmin);
    }

    /**
     * @dev Configure max pause duration
     * @param newMaxPauseDuration New max pause duration (0 = unlimited)
     */
    function setMaxPauseDuration(uint256 newMaxPauseDuration) external onlyOwner {
        maxPauseDuration = newMaxPauseDuration;
    }

    /**
     * @dev Enable or disable auto-pause functionality
     * @param enabled Whether auto-pause should be enabled
     */
    function setAutoPauseEnabled(bool enabled) external onlyOwner {
        autoPauseEnabled = enabled;
    }

    /**
     * @dev Auto-pause trigger (can be called by external monitoring systems)
     * @param reason Reason for auto-pause
     */
    function triggerAutoPause(string memory reason) external {
        require(autoPauseEnabled, "PausableBeacon: auto-pause disabled");
        require(!_paused, "PausableBeacon: already paused");
        
        // Simple check - in production, this could be gated by a monitoring contract
        // or require specific caller authorization
        
        _paused = true;
        pausedAt = block.timestamp;
        
        emit AutoPauseTriggered(reason);
        emit PausedStateChanged(msg.sender, true, string(abi.encodePacked("Auto-pause: ", reason)));
    }

    /**
     * @dev Get pause details
     * @return isPaused Whether beacon is paused
     * @return pauseStart When pause started (0 if not paused)
     * @return pauseDuration How long paused (0 if not paused)
     * @return canAutoUnpause Whether auto-unpause is possible
     */
    function getPauseDetails() external view returns (
        bool isPaused,
        uint256 pauseStart,
        uint256 pauseDuration,
        bool canAutoUnpause
    ) {
        isPaused = _paused;
        pauseStart = pausedAt;
        pauseDuration = _paused ? block.timestamp - pausedAt : 0;
        canAutoUnpause = _paused && maxPauseDuration > 0 && block.timestamp >= pausedAt + maxPauseDuration;
    }

    /**
     * @dev Get rollback details
     * @return available Whether rollback is available
     * @return previousImpl Address of previous implementation
     */
    function getRollbackDetails() external view returns (bool available, address previousImpl) {
        available = rollbackAvailable;
        previousImpl = previousImplementation;
    }

    /**
     * @dev Check if beacon is operational (not paused and not requiring auto-unpause)
     * @return operational Whether beacon is operational
     */
    function isOperational() external view returns (bool operational) {
        if (_paused) {
            if (maxPauseDuration > 0 && block.timestamp >= pausedAt + maxPauseDuration) {
                return false; // Requires auto-unpause
            }
            return false; // Paused
        }
        return true; // Not paused
    }
}