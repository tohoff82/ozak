# Storage Layout Management

This directory contains tools and templates for managing storage layouts in upgradeable contracts.

## Files

- `storage-layout-checker.js` - Main validation tool
- `package.json` - Project configuration with storage layout settings
- `storage-layout-template.sol` - Template for proper storage layout patterns

## Usage

### Generate Storage Layout

```bash
node scripts/storage-layout-checker.js generate contracts/MyContract.sol
```

### Compare Layouts

```bash
node scripts/storage-layout-checker.js compare storage-layouts/MyContract-v1.json storage-layouts/MyContract-v2.json
```

### Validate All Contracts

```bash
node scripts/storage-layout-checker.js validate contracts/
```

## Storage Layout Best Practices

### 1. Use Storage Gaps

Always include storage gaps in upgradeable contracts:

```solidity
contract MyUpgradeableContract {
    uint256 public value1;
    address public owner;
    
    // Storage gap for future variables
    uint256[48] private __gap;
}
```

### 2. Append-Only Storage

Never remove or reorder existing storage variables:

```solidity
// ❌ BAD - Removing variable
contract BadUpgrade {
    // uint256 public removedVariable; // DON'T REMOVE!
    address public owner;
}

// ✅ GOOD - Appending new variable
contract GoodUpgrade {
    uint256 public value1;
    address public owner;
    uint256 public newValue; // New variable at the end
    uint256[47] private __gap; // Reduced gap size
}
```

### 3. Struct Modifications

Be careful when modifying structs:

```solidity
// ❌ BAD - Changing struct field
struct BadStruct {
    address user;      // Was uint256 before - BREAKS STORAGE!
    uint256 amount;
}

// ✅ GOOD - New struct version
struct GoodStruct {
    uint256 oldField;  // Keep existing fields
    uint256 amount;
    address newUser;   // Add new fields at the end
}
```

### 4. Use Namespaced Storage

For complex upgrades, consider namespaced storage:

```solidity
contract NamespacedStorage {
    struct AppStorage {
        uint256 value1;
        address owner;
        mapping(address => uint256) balances;
    }
    
    function _appStorage() internal pure returns (AppStorage storage $) {
        assembly {
            $.slot := keccak256("myapp.storage.AppStorage")
        }
    }
}
```

## Configuration

Add to your `package.json`:

```json
{
  "storageLayoutChecker": {
    "contractsDir": "./contracts",
    "layoutsDir": "./storage-layouts", 
    "ignoredContracts": ["Migrations", "TestContract"],
    "warnings": {
      "gapSizeThreshold": 10,
      "maxSlotNumber": 1000
    }
  }
}
```

## Integration with CI/CD

Add to your GitHub Actions workflow:

```yaml
- name: Check Storage Layout
  run: |
    node scripts/storage-layout-checker.js validate contracts/
    
- name: Compare with Previous Version  
  run: |
    # Download previous layouts from artifacts
    node scripts/storage-layout-checker.js compare previous-layouts/ storage-layouts/
```