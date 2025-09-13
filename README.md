# OpenZeppelin Proxy Infrastructure

This repository contains OpenZeppelin-style proxy contracts organized in a standard directory structure.

## Directory Structure

```
contracts/
├── access/
│   └── Ownable.sol                     # Basic access control
├── interfaces/
│   ├── IERC1967.sol                    # ERC-1967 proxy events interface
│   └── draft-IERC1822.sol              # ERC-1822 UUPS interface
├── proxy/
│   ├── Proxy.sol                       # Base proxy contract
│   ├── beacon/
│   │   ├── BeaconProxy.sol             # Beacon-pattern proxy
│   │   ├── IBeacon.sol                 # Beacon interface
│   │   └── UpgradeableBeacon.sol       # Ownable beacon implementation
│   ├── ERC1967/
│   │   ├── ERC1967Proxy.sol            # ERC-1967 compliant proxy
│   │   └── ERC1967Upgrade.sol          # ERC-1967 upgrade utilities
│   └── transparent/
│       ├── ProxyAdmin.sol              # Admin contract for transparent proxies
│       └── TransparentUpgradeableProxy.sol  # Transparent proxy implementation
└── utils/
    ├── Address.sol                     # Address utility functions
    ├── Context.sol                     # Meta-transaction context
    └── StorageSlot.sol                 # Storage slot utilities
```

## Contract Overview

### Proxy Patterns

1. **Transparent Proxy**: `TransparentUpgradeableProxy.sol` + `ProxyAdmin.sol`
   - Admin functions are separated from implementation calls
   - Prevents function selector clashes
   - Managed via `ProxyAdmin` contract

2. **Beacon Proxy**: `BeaconProxy.sol` + `UpgradeableBeacon.sol`
   - Multiple proxies can share the same beacon
   - Upgrading the beacon updates all dependent proxies
   - Useful for factory patterns

3. **UUPS Proxy**: Supported via `ERC1967Upgrade.sol`
   - Upgrade logic is in the implementation contract
   - More gas-efficient than transparent proxy

## Security Considerations

⚠️ **Critical**: Refer to `AUDIT.md` for complete security analysis and recommendations.

Key points:
- Proxy admins have full upgrade authority
- Storage layout must be preserved across upgrades
- Initialization functions should be protected against re-invocation
- Use multisig wallets for admin roles in production

## Usage

These contracts follow OpenZeppelin v4.7-4.8 standards and can be compiled with Solidity ^0.8.0.

For production deployments, consider using the official `@openzeppelin/contracts` package instead of maintaining local copies.