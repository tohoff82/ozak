// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (governance/ProxyTimelock.sol)

pragma solidity ^0.8.0;

import "./TimelockController.sol";

/**
 * @dev Specialized TimelockController for proxy upgrades with enhanced security features.
 * This contract is designed specifically for managing proxy contract upgrades with
 * additional safety mechanisms.
 */
contract ProxyTimelock is TimelockController {
    /**
     * @dev Emitted when an upgrade operation is proposed
     */
    event UpgradeProposed(
        bytes32 indexed operationId,
        address indexed proxy,
        address indexed implementation,
        uint256 executeTime
    );

    /**
     * @dev Emitted when an upgrade operation is executed
     */
    event UpgradeExecuted(
        bytes32 indexed operationId,
        address indexed proxy,
        address indexed implementation
    );

    /**
     * @dev Emitted when an upgrade operation is cancelled
     */
    event UpgradeCancelled(
        bytes32 indexed operationId,
        address indexed proxy,
        address indexed implementation
    );

    /**
     * @dev Constructor that sets up the timelock with proxy-specific parameters
     * @param minDelay Minimum delay for operations (recommended: 2+ days for production)
     * @param proposers Array of addresses that can propose operations
     * @param executors Array of addresses that can execute operations
     * @param admin Optional admin address (should be renounced after setup)
     */
    constructor(
        uint256 minDelay,
        address[] memory proposers,
        address[] memory executors,
        address admin
    ) TimelockController(minDelay, proposers, executors, admin) {}

    /**
     * @dev Schedule a proxy upgrade operation with enhanced logging
     * @param target The proxy contract to upgrade
     * @param data The upgrade call data
     * @param predecessor Optional predecessor operation
     * @param salt Random salt for operation uniqueness
     * @param delay Delay before execution (must be >= minDelay)
     */
    function scheduleUpgrade(
        address target,
        bytes calldata data,
        bytes32 predecessor,
        bytes32 salt,
        uint256 delay
    ) external onlyRole(PROPOSER_ROLE) returns (bytes32 operationId) {
        operationId = hashOperation(target, 0, data, predecessor, salt);
        
        // Extract implementation address from upgrade call data for logging
        address implementation = _extractImplementationFromCallData(data);
        
        // Schedule the operation
        schedule(target, 0, data, predecessor, salt, delay);
        
        // Emit specialized upgrade event
        emit UpgradeProposed(operationId, target, implementation, block.timestamp + delay);
        
        return operationId;
    }

    /**
     * @dev Execute a proxy upgrade operation with enhanced logging
     * @param target The proxy contract to upgrade
     * @param data The upgrade call data
     * @param predecessor Optional predecessor operation
     * @param salt Random salt for operation uniqueness
     */
    function executeUpgrade(
        address target,
        bytes calldata data,
        bytes32 predecessor,
        bytes32 salt
    ) external onlyRole(EXECUTOR_ROLE) {
        bytes32 operationId = hashOperation(target, 0, data, predecessor, salt);
        
        // Extract implementation address from upgrade call data for logging
        address implementation = _extractImplementationFromCallData(data);
        
        // Execute the operation
        execute(target, 0, data, predecessor, salt);
        
        // Emit specialized upgrade event
        emit UpgradeExecuted(operationId, target, implementation);
    }

    /**
     * @dev Cancel a proxy upgrade operation with enhanced logging
     * @param operationId The operation ID to cancel
     * @param proxy The proxy contract address (for logging)
     * @param implementation The implementation address (for logging)
     */
    function cancelUpgrade(
        bytes32 operationId,
        address proxy,
        address implementation
    ) external onlyRole(CANCELLER_ROLE) {
        // Cancel the operation
        cancel(operationId);
        
        // Emit specialized upgrade event
        emit UpgradeCancelled(operationId, proxy, implementation);
    }

    /**
     * @dev Extract implementation address from upgrade call data
     * @param data The call data to extract from
     * @return implementation The implementation address
     */
    function _extractImplementationFromCallData(bytes calldata data) internal pure returns (address implementation) {
        // Check if this is an upgrade call (upgrade(address) or upgradeToAndCall(address,bytes))
        bytes4 selector = bytes4(data[:4]);
        
        if (selector == bytes4(keccak256("upgrade(address)")) || 
            selector == bytes4(keccak256("upgradeToAndCall(address,bytes)"))) {
            // Extract address from the first parameter
            implementation = abi.decode(data[4:36], (address));
        } else {
            // For other operations, return zero address
            implementation = address(0);
        }
    }

    /**
     * @dev Get operation details for monitoring
     * @param operationId The operation ID
     * @return target The target contract
     * @return ready Whether the operation is ready to execute
     * @return executeTime When the operation can be executed
     */
    function getOperationDetails(bytes32 operationId) 
        external 
        view 
        returns (
            bool ready,
            uint256 executeTime
        ) 
    {
        uint256 timestamp = getTimestamp(operationId);
        ready = isOperationReady(operationId);
        executeTime = timestamp;
    }
}