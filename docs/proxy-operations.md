# Proxy Operations Manual

## Overview

This manual provides operational procedures for managing upgradeable proxy contracts in the Ozak ecosystem. All operations follow security best practices including timelock governance, staged upgrades, and multi-signature requirements.

## Table of Contents

1. [Proxy Architecture](#proxy-architecture)
2. [Upgrade Procedures](#upgrade-procedures)
3. [Emergency Operations](#emergency-operations)
4. [Monitoring and Alerts](#monitoring-and-alerts)
5. [Troubleshooting](#troubleshooting)
6. [Security Checklists](#security-checklists)

## Proxy Architecture

### Contract Hierarchy

```
ProxyAdmin (Enhanced)
├── TimelockProxyAdmin (Governance Layer)
├── TransparentUpgradeableProxy (User Layer)
└── UpgradeableBeacon / StagedUpgradeableBeacon (Beacon Pattern)
```

### Key Components

1. **TimelockController**: Governance timelock for upgrade proposals
2. **TimelockProxyAdmin**: Enhanced proxy admin with allowlisting
3. **StagedUpgradeableBeacon**: Canary deployment system
4. **PausableBeacon**: Emergency pause functionality
5. **ReentrancyGuard**: Upgrade operation protection

## Upgrade Procedures

### 1. Standard Proxy Upgrade

#### Prerequisites
- New implementation contract deployed and verified
- Implementation added to allowlist
- Timelock proposal created with minimum delay

#### Step-by-Step Process

```solidity
// 1. Add implementation to allowlist (ADMIN role)
timeLockProxyAdmin.addToImplementationAllowlist(newImplementation);

// 2. Create upgrade proposal (PROPOSER role)
bytes memory data = abi.encodeWithSelector(
    ITransparentUpgradeableProxy.upgradeTo.selector,
    newImplementation
);

timeLockController.schedule(
    address(proxy),           // target
    0,                       // value
    data,                    // data
    bytes32(0),              // predecessor
    salt,                    // salt
    minDelay                 // delay
);

// 3. Wait for timelock delay

// 4. Execute upgrade (EXECUTOR role)
timeLockController.execute(
    address(proxy),
    0,
    data,
    bytes32(0),
    salt
);
```

#### Verification Steps
1. Check implementation address: `proxy.implementation()`
2. Verify storage integrity using storage-layout-checker
3. Test critical functions
4. Monitor events and logs

### 2. Beacon Upgrade with Canary Testing

#### Process Overview
```solidity
// 1. Stage the upgrade
stagedBeacon.stageUpgrade(newImplementation, "v2.1.0");

// 2. Start canary testing with subset of proxies
address[] memory canaryProxies = [proxy1, proxy2];
stagedBeacon.startCanaryTest(canaryProxies, 24 hours);

// 3. Monitor canary performance
// - Check error rates
// - Verify functionality
// - Monitor gas consumption

// 4a. If successful - execute full upgrade
stagedBeacon.executeUpgrade();

// 4b. If issues detected - rollback
stagedBeacon.rollback("Performance issues detected");
```

### 3. Emergency Procedures

#### Immediate Pause
```solidity
// Pause all beacon proxies immediately
pausableBeacon.emergencyPause("Security incident detected");
```

#### Emergency Upgrade (Bypass Timelock)
Only available with EMERGENCY_ROLE and requires multiple signatures.

```solidity
// Create emergency proposal
timeLockController.emergencyExecute(
    target,
    value,
    data,
    "Critical security fix"
);
```

## Monitoring and Alerts

### Key Events to Monitor

1. **Upgrade Events**
   - `Upgraded(address indexed implementation)`
   - `AdminChanged(address previousAdmin, address newAdmin)`
   - `BeaconUpgraded(address indexed beacon)`

2. **Governance Events**
   - `CallScheduled(bytes32 indexed id, uint256 indexed index, address target, uint256 value, bytes data, bytes32 predecessor, uint256 delay)`
   - `CallExecuted(bytes32 indexed id, uint256 indexed index, address target, uint256 value, bytes data)`
   - `Cancelled(bytes32 indexed id)`

3. **Security Events**
   - `Paused()`
   - `Unpaused()`
   - `RoleGranted(bytes32 indexed role, address indexed account, address indexed sender)`
   - `RoleRevoked(bytes32 indexed role, address indexed account, address indexed sender)`

### Monitoring Script Example

```javascript
// monitoring/event-monitor.js
const { ethers } = require('ethers');

class ProxyMonitor {
    constructor(provider, contracts) {
        this.provider = provider;
        this.contracts = contracts;
        this.alertThresholds = {
            failedUpgrades: 1,
            unauthorizedAccess: 1,
            emergencyPauses: 1
        };
    }

    async startMonitoring() {
        // Monitor upgrade events
        this.contracts.proxyAdmin.on('Upgraded', (implementation, event) => {
            this.handleUpgradeEvent(implementation, event);
        });

        // Monitor security events
        this.contracts.beacon.on('Paused', (event) => {
            this.handleEmergencyPause(event);
        });

        // Monitor timelock events
        this.contracts.timelock.on('CallExecuted', (id, index, target, value, data, event) => {
            this.handleTimelockExecution(id, target, event);
        });
    }

    handleUpgradeEvent(implementation, event) {
        console.log(`🔄 Upgrade detected: ${implementation}`);
        this.validateUpgrade(implementation);
    }

    handleEmergencyPause(event) {
        console.log(`🚨 EMERGENCY PAUSE ACTIVATED`);
        this.sendAlert('CRITICAL', 'Emergency pause activated', event);
    }

    async validateUpgrade(implementation) {
        try {
            // Verify implementation is in allowlist
            const isAllowed = await this.contracts.proxyAdmin.isImplementationAllowed(implementation);
            if (!isAllowed) {
                this.sendAlert('HIGH', 'Unauthorized implementation detected', { implementation });
            }

            // Check storage layout
            await this.runStorageValidation(implementation);
        } catch (error) {
            this.sendAlert('HIGH', 'Upgrade validation failed', { error: error.message });
        }
    }
}
```

## Troubleshooting

### Common Issues

#### 1. Upgrade Failure: "Implementation not in allowlist"

**Symptoms**: Upgrade transaction reverts with allowlist error

**Solution**:
```solidity
// Add implementation to allowlist first
timeLockProxyAdmin.addToImplementationAllowlist(implementation);
```

#### 2. Storage Collision Detected

**Symptoms**: Storage layout checker reports conflicts

**Solution**:
1. Review storage layout changes
2. Use storage gaps appropriately
3. Consider data migration if necessary

**Example Storage Gap Usage**:
```solidity
contract UpgradeableContract {
    uint256 public value1;
    uint256 public value2;
    
    // Reserve storage slots for future variables
    uint256[48] private __gap; // 50 - 2 used slots
}
```

#### 3. Timelock Delay Too Short

**Symptoms**: Cannot execute scheduled operation

**Solution**:
```solidity
// Check minimum delay
uint256 minDelay = timeLockController.getMinDelay();
// Ensure your scheduled delay >= minDelay
```

#### 4. Reentrancy Error During Upgrade

**Symptoms**: Upgrade fails with reentrancy protection error

**Solution**:
- Ensure no nested upgrade calls
- Check for external calls in implementation constructor
- Verify initializer patterns

### Emergency Response Procedures

#### Security Incident Response

1. **Immediate Actions**:
   ```solidity
   // Pause all operations
   pausableBeacon.emergencyPause("Security incident");
   
   // Revoke suspicious roles
   timeLockController.revokeRole(PROPOSER_ROLE, suspiciousAccount);
   ```

2. **Investigation Phase**:
   - Review recent transactions
   - Check event logs
   - Validate current implementation integrity

3. **Recovery Actions**:
   - Deploy patched implementation
   - Execute emergency upgrade if needed
   - Resume operations gradually

#### Failed Upgrade Recovery

1. **Rollback Beacon Upgrade**:
   ```solidity
   stagedBeacon.rollback("Failed upgrade - reverting to stable version");
   ```

2. **Proxy-specific Rollback**:
   ```solidity
   // Schedule rollback to previous implementation
   timeLockController.schedule(
       address(proxy),
       0,
       abi.encodeWithSelector(
           ITransparentUpgradeableProxy.upgradeTo.selector,
           previousImplementation
       ),
       bytes32(0),
       salt,
       0 // Use minimum delay for emergency rollback
   );
   ```

## Security Checklists

### Pre-Upgrade Checklist

- [ ] Implementation contract audited and tested
- [ ] Storage layout validated (no collisions)
- [ ] Implementation added to allowlist
- [ ] Timelock proposal created with appropriate delay
- [ ] Multi-signature approvals obtained
- [ ] Canary testing plan prepared (for beacon upgrades)
- [ ] Rollback plan documented
- [ ] Monitoring alerts configured

### During Upgrade Checklist

- [ ] Monitor transaction execution
- [ ] Verify events emitted correctly
- [ ] Check implementation address updated
- [ ] Run smoke tests on critical functions
- [ ] Monitor gas costs and performance
- [ ] Check for any error logs or reverts

### Post-Upgrade Checklist

- [ ] Full functionality testing completed
- [ ] Storage integrity verified
- [ ] Performance metrics within acceptable range
- [ ] Documentation updated
- [ ] Team notified of successful upgrade
- [ ] Monitoring alerts updated for new version
- [ ] Previous implementation deprecated (if applicable)

### Monthly Security Review

- [ ] Review all upgrade activities
- [ ] Audit role assignments and permissions
- [ ] Validate allowlist entries
- [ ] Check timelock configurations
- [ ] Review emergency response procedures
- [ ] Update security documentation
- [ ] Conduct upgrade simulation exercises

## Tools and Scripts

### Storage Layout Validation
```bash
# Run storage layout checker
node tools/storage-layout-checker.js \
  --old-implementation 0x1234... \
  --new-implementation 0x5678... \
  --proxy 0xabcd...
```

### Upgrade Simulation
```bash
# Simulate upgrade in fork environment
npx hardhat run scripts/simulate-upgrade.js \
  --implementation 0x1234... \
  --proxy 0x5678...
```

### Event Monitoring
```bash
# Start event monitoring
node monitoring/event-monitor.js \
  --network mainnet \
  --config monitoring/config.json
```

## Contact Information

- **Security Team**: security@ozak.dev
- **Development Team**: dev@ozak.dev
- **Emergency Contact**: +1-XXX-XXX-XXXX

## Version History

- v1.0.0 - Initial operational procedures
- v1.1.0 - Added canary testing procedures
- v1.2.0 - Enhanced emergency response protocols

---

*This document should be reviewed and updated quarterly or after any significant system changes.*