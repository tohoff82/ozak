# Ozak API Reference

This document provides comprehensive API documentation for the Ozak proxy infrastructure contracts.

## Table of Contents

1. [TimelockController](#timelockcontroller)
2. [ProxyTimelock](#proxytimelock)
3. [TimelockProxyAdmin](#timelockproxyadmin)
4. [StagedUpgradeableBeacon](#stagedupgradeablebeacon)
5. [PausableBeacon](#pausablebeacon)
6. [InitializationGuard](#initializationguard)
7. [TwoStepOwnable](#twostepownable)
8. [ReentrancyGuard](#reentrancyguard)
9. [Enhanced ERC1967Upgrade](#enhanced-erc1967upgrade)
10. [Events](#events)
11. [Errors](#errors)

## TimelockController

Enhanced timelock controller with comprehensive governance and security features.

### Constructor

```solidity
constructor(
    uint256 minDelay,
    address[] memory proposers,
    address[] memory executors,
    address admin
)
```

**Parameters:**
- `minDelay`: Minimum delay for operations (in seconds)
- `proposers`: Array of addresses that can propose operations
- `executors`: Array of addresses that can execute operations
- `admin`: Address that can grant/revoke roles

### Functions

#### scheduleUpgrade
```solidity
function scheduleUpgrade(
    address target,
    bytes calldata data,
    bytes32 predecessor,
    bytes32 salt,
    uint256 delay
) external onlyRole(PROPOSER_ROLE)
```

Schedule a proxy upgrade operation.

**Parameters:**
- `target`: Target contract address
- `data`: Encoded function call data
- `predecessor`: Hash of predecessor operation (0x0 if none)
- `salt`: Salt for operation uniqueness
- `delay`: Delay before execution

**Emits:** `UpgradeScheduled(bytes32 indexed id, address indexed target, uint256 delay)`

#### executeUpgrade
```solidity
function executeUpgrade(
    address target,
    bytes calldata data,
    bytes32 predecessor,
    bytes32 salt
) external onlyRole(EXECUTOR_ROLE)
```

Execute a scheduled upgrade operation.

**Requirements:**
- Operation must be scheduled and ready
- Delay period must have passed

#### emergencyCancel
```solidity
function emergencyCancel(bytes32 id) external onlyRole(EMERGENCY_ROLE)
```

Cancel a scheduled operation in emergency situations.

**Parameters:**
- `id`: Operation ID to cancel

#### updateDelay
```solidity
function updateDelay(uint256 newDelay) external onlyRole(TIMELOCK_ADMIN_ROLE)
```

Update the minimum delay for operations.

**Requirements:**
- New delay must be >= 1 hour
- Only callable by timelock admin

### View Functions

#### isOperationPending
```solidity
function isOperationPending(bytes32 id) external view returns (bool)
```

Check if an operation is pending execution.

#### isOperationReady
```solidity
function isOperationReady(bytes32 id) external view returns (bool)
```

Check if an operation is ready for execution.

#### getTimestamp
```solidity
function getTimestamp(bytes32 id) external view returns (uint256)
```

Get the execution timestamp for an operation.

## ProxyTimelock

Specialized timelock for proxy operations with additional security features.

### Constructor

```solidity
constructor(
    uint256 minDelay,
    address[] memory proposers,
    address[] memory executors,
    address admin,
    address proxyAdmin
)
```

**Parameters:**
- `minDelay`: Minimum delay for operations
- `proposers`: Addresses that can propose operations
- `executors`: Addresses that can execute operations  
- `admin`: Timelock admin address
- `proxyAdmin`: Associated proxy admin address

### Functions

#### scheduleProxyUpgrade
```solidity
function scheduleProxyUpgrade(
    address proxy,
    address implementation,
    bytes32 salt
) external onlyRole(PROPOSER_ROLE)
```

Schedule a proxy upgrade with automatic validation.

**Parameters:**
- `proxy`: Proxy contract address
- `implementation`: New implementation address
- `salt`: Salt for operation uniqueness

#### scheduleBeaconUpgrade
```solidity
function scheduleBeaconUpgrade(
    address beacon,
    address implementation,
    bytes32 salt
) external onlyRole(PROPOSER_ROLE)
```

Schedule a beacon upgrade operation.

#### executeProxyUpgrade
```solidity
function executeProxyUpgrade(
    address proxy,
    address implementation,
    bytes32 salt
) external onlyRole(EXECUTOR_ROLE)
```

Execute a scheduled proxy upgrade.

## TimelockProxyAdmin

Enhanced proxy admin with timelock integration and allowlisting.

### Constructor

```solidity
constructor(address timelock)
```

**Parameters:**
- `timelock`: Address of the timelock controller

### Functions

#### upgrade
```solidity
function upgrade(
    ITransparentUpgradeableProxy proxy,
    address implementation
) external onlyTimelock
```

Upgrade a proxy to a new implementation.

**Requirements:**
- Only callable by timelock
- Implementation must be allowlisted
- Must pass validation checks

#### upgradeAndCall
```solidity
function upgradeAndCall(
    ITransparentUpgradeableProxy proxy,
    address implementation,
    bytes memory data
) external payable onlyTimelock
```

Upgrade proxy and call a function on the new implementation.

#### addToAllowlist
```solidity
function addToAllowlist(address implementation) external onlyTimelock
```

Add an implementation to the allowlist.

**Parameters:**
- `implementation`: Implementation address to allowlist

#### removeFromAllowlist
```solidity
function removeFromAllowlist(address implementation) external onlyTimelock
```

Remove an implementation from the allowlist.

#### validateImplementation
```solidity
function validateImplementation(address implementation) external view returns (bool)
```

Validate an implementation against security checks.

## StagedUpgradeableBeacon

Beacon with staged deployment capabilities for canary testing.

### Constructor

```solidity
constructor(address implementation_, address owner_)
```

**Parameters:**
- `implementation_`: Initial implementation address
- `owner_`: Owner address with upgrade permissions

### Functions

#### proposeUpgrade
```solidity
function proposeUpgrade(address newImplementation) external onlyOwner
```

Propose a new implementation for staged deployment.

**Parameters:**
- `newImplementation`: Address of new implementation

#### activateCanary
```solidity
function activateCanary(uint256 percentage) external onlyOwner
```

Activate canary deployment for a percentage of users.

**Parameters:**
- `percentage`: Percentage of users to receive new implementation (0-100)

#### promoteToProduction
```solidity
function promoteToProduction() external onlyOwner
```

Promote canary implementation to full production.

#### rollbackCanary
```solidity
function rollbackCanary() external onlyOwner
```

Rollback canary deployment to stable implementation.

### View Functions

#### implementation
```solidity
function implementation() external view returns (address)
```

Get current implementation address for caller.

#### getImplementationForUser
```solidity
function getImplementationForUser(address user) external view returns (address)
```

Get implementation address for a specific user.

#### isCanaryActive
```solidity
function isCanaryActive() external view returns (bool)
```

Check if canary deployment is active.

## PausableBeacon

Beacon with emergency pause functionality.

### Constructor

```solidity
constructor(address implementation_, address owner_)
```

### Functions

#### pause
```solidity
function pause() external onlyRole(PAUSER_ROLE)
```

Pause the beacon, reverting all implementation calls.

#### unpause
```solidity
function unpause() external onlyRole(PAUSER_ROLE)
```

Unpause the beacon, restoring normal operation.

#### emergencyUpgrade
```solidity
function emergencyUpgrade(address newImplementation) external onlyRole(EMERGENCY_ROLE)
```

Perform emergency upgrade bypassing normal delays.

### View Functions

#### paused
```solidity
function paused() external view returns (bool)
```

Check if beacon is currently paused.

## InitializationGuard

Robust protection against initialization issues.

### Modifiers

#### initializer
```solidity
modifier initializer()
```

Ensures function can only be called once during initialization.

#### reinitializer
```solidity
modifier reinitializer(uint8 version)
```

Allows reinitialization with version control.

#### onlyInitializing
```solidity
modifier onlyInitializing()
```

Only allows calls during initialization phase.

### Functions

#### disableInitializers
```solidity
function disableInitializers() internal
```

Permanently disable initialization for the contract.

### View Functions

#### getInitializedVersion
```solidity
function getInitializedVersion() external view returns (uint8)
```

Get the current initialization version.

## TwoStepOwnable

Enhanced ownership with two-step transfer process.

### Functions

#### transferOwnership
```solidity
function transferOwnership(address newOwner) external onlyOwner
```

Initiate ownership transfer to new address.

#### acceptOwnership
```solidity
function acceptOwnership() external
```

Accept pending ownership transfer.

#### cancelOwnershipTransfer
```solidity
function cancelOwnershipTransfer() external onlyOwner
```

Cancel pending ownership transfer.

### View Functions

#### pendingOwner
```solidity
function pendingOwner() external view returns (address)
```

Get the pending owner address.

## ReentrancyGuard

Comprehensive reentrancy protection.

### Modifiers

#### nonReentrant
```solidity
modifier nonReentrant()
```

Prevents reentrancy attacks on decorated functions.

#### nonReentrantView
```solidity
modifier nonReentrantView()
```

Reentrancy protection for view functions.

### View Functions

#### getReentrancyStatus
```solidity
function getReentrancyStatus() external view returns (uint256)
```

Get current reentrancy guard status.

## Enhanced ERC1967Upgrade

Enhanced upgrade functionality with additional security.

### Functions

#### _upgradeToAndCall
```solidity
function _upgradeToAndCall(
    address newImplementation,
    bytes memory data,
    bool forceCall
) internal nonReentrant
```

Internal upgrade function with reentrancy protection.

#### _validateImplementation
```solidity
function _validateImplementation(address implementation) internal view
```

Validate implementation before upgrade.

### View Functions

#### getImplementation
```solidity
function getImplementation() external view returns (address)
```

Get current implementation address.

#### getAdmin
```solidity
function getAdmin() external view returns (address)
```

Get current admin address.

#### getBeacon
```solidity
function getBeacon() external view returns (address)
```

Get current beacon address.

## Events

### TimelockController Events

```solidity
event UpgradeScheduled(bytes32 indexed id, address indexed target, uint256 delay);
event UpgradeExecuted(bytes32 indexed id, address indexed target);
event UpgradeCancelled(bytes32 indexed id, address indexed target);
event DelayUpdated(uint256 oldDelay, uint256 newDelay);
event EmergencyActionExecuted(address indexed executor, string reason);
```

### ProxyAdmin Events

```solidity
event ImplementationAllowlisted(address indexed implementation);
event ImplementationRemoved(address indexed implementation);
event ValidationConfigUpdated(bool storageCheck, bool initializerCheck);
event ProxyUpgraded(address indexed proxy, address indexed implementation);
```

### Beacon Events

```solidity
event CanaryActivated(address indexed implementation, uint256 percentage);
event CanaryPromoted(address indexed implementation);
event CanaryRolledBack(address indexed oldImplementation);
event BeaconPaused(address indexed admin);
event BeaconUnpaused(address indexed admin);
```

### Ownership Events

```solidity
event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
event OwnershipTransferCancelled(address indexed previousOwner, address indexed newOwner);
```

## Errors

### Common Errors

```solidity
error Unauthorized(address caller);
error InvalidImplementation(address implementation);
error InitializationFailed(string reason);
error UpgradeBlocked(string reason);
error TimelockNotReady(uint256 currentTime, uint256 requiredTime);
error ReentrancyDetected();
error PausedOperation();
error InvalidPercentage(uint256 percentage);
```

### Usage Examples

#### Basic Deployment

```javascript
// Deploy timelock controller
const timelock = await TimelockController.deploy(
  86400, // 24 hour delay
  [proposer.address],
  [executor.address],
  admin.address
);

// Deploy proxy admin with timelock
const proxyAdmin = await TimelockProxyAdmin.deploy(timelock.address);

// Deploy implementation
const implementation = await MyContract.deploy();

// Deploy proxy
const proxy = await TransparentUpgradeableProxy.deploy(
  implementation.address,
  proxyAdmin.address,
  "0x" // no initialization data
);
```

#### Scheduled Upgrade

```javascript
// Schedule upgrade
const upgradeData = proxyAdmin.interface.encodeFunctionData("upgrade", [
  proxy.address,
  newImplementation.address
]);

await timelock.schedule(
  proxyAdmin.address,
  0,
  upgradeData,
  "0x0000000000000000000000000000000000000000000000000000000000000000",
  "0x0000000000000000000000000000000000000000000000000000000000000001",
  86400 // delay
);

// Execute after delay
await timelock.execute(
  proxyAdmin.address,
  0,
  upgradeData,
  "0x0000000000000000000000000000000000000000000000000000000000000000",
  "0x0000000000000000000000000000000000000000000000000000000000000001"
);
```

#### Canary Deployment

```javascript
// Propose new implementation
await beacon.proposeUpgrade(newImplementation.address);

// Activate canary for 10% of users
await beacon.activateCanary(10);

// Monitor and promote if successful
await beacon.promoteToProduction();
```

## Security Considerations

1. **Always use timelock for production upgrades**
2. **Validate implementations before allowlisting**
3. **Monitor canary deployments carefully**
4. **Use emergency functions sparingly**
5. **Implement proper access controls**
6. **Test upgrades on testnets first**

For more detailed examples and advanced usage patterns, see the test files in the `/test` directory.