# ETH Handling Guide for Proxy Contracts

## Overview

This guide provides best practices and templates for safe ETH handling in upgradeable proxy contracts. Proper ETH management is crucial for preventing fund loss, reentrancy attacks, and unexpected behavior during upgrades.

## Table of Contents

1. [ETH Handling Risks](#eth-handling-risks)
2. [Best Practices](#best-practices)
3. [Common Patterns](#common-patterns)
4. [Implementation Templates](#implementation-templates)
5. [Testing Guidelines](#testing-guidelines)
6. [Security Considerations](#security-considerations)

## ETH Handling Risks

### 1. Fund Loss During Upgrades

**Risk**: ETH stored in implementation contracts can be lost during upgrades.

**Mitigation**: Always store ETH in proxy storage, never in implementation contracts.

```solidity
// ❌ WRONG - ETH stored in implementation
contract BadImplementation {
    function deposit() external payable {
        // ETH stored in implementation contract - will be lost on upgrade!
    }
}

// ✅ CORRECT - ETH stored in proxy via storage slots
contract GoodImplementation {
    // Storage gap for ETH balance tracking
    mapping(address => uint256) private _balances;
    
    function deposit() external payable {
        _balances[msg.sender] += msg.value;
        // ETH is stored in proxy, safe during upgrades
    }
}
```

### 2. Reentrancy Attacks

**Risk**: External calls during ETH transfers can lead to reentrancy.

**Mitigation**: Use checks-effects-interactions pattern and reentrancy guards.

### 3. Failed Transfers

**Risk**: ETH transfers can fail due to gas limits or recipient contract logic.

**Mitigation**: Use withdrawal patterns and proper error handling.

### 4. Gas Limit Issues

**Risk**: `transfer()` and `send()` have fixed gas limits that may not be sufficient.

**Mitigation**: Use `call()` with proper error handling and gas limit management.

## Best Practices

### 1. Use Withdrawal Pattern

Instead of pushing ETH to recipients, let them pull their funds:

```solidity
contract WithdrawalPattern {
    mapping(address => uint256) private _pendingWithdrawals;
    
    function setPendingWithdrawal(address recipient, uint256 amount) internal {
        _pendingWithdrawals[recipient] += amount;
    }
    
    function withdraw() external {
        uint256 amount = _pendingWithdrawals[msg.sender];
        require(amount > 0, "No funds to withdraw");
        
        _pendingWithdrawals[msg.sender] = 0; // Effects before interactions
        
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Transfer failed");
    }
}
```

### 2. Implement Proper Access Controls

```solidity
contract AccessControlledETH {
    using Address for address payable;
    
    modifier onlyAuthorized() {
        require(hasRole(WITHDRAWER_ROLE, msg.sender), "Unauthorized");
        _;
    }
    
    function emergencyWithdraw(address payable recipient, uint256 amount) 
        external 
        onlyAuthorized 
    {
        recipient.sendValue(amount);
    }
}
```

### 3. Add ETH Tracking Events

```solidity
contract ETHTracking {
    event ETHReceived(address indexed sender, uint256 amount);
    event ETHWithdrawn(address indexed recipient, uint256 amount);
    event ETHTransfer(address indexed from, address indexed to, uint256 amount);
    
    function _trackETHReceived() internal {
        emit ETHReceived(msg.sender, msg.value);
    }
    
    function _trackETHWithdrawal(address recipient, uint256 amount) internal {
        emit ETHWithdrawn(recipient, amount);
    }
}
```

### 4. Implement Pause Mechanisms

```solidity
contract PausableETH {
    bool private _paused;
    
    modifier whenNotPaused() {
        require(!_paused, "Contract is paused");
        _;
    }
    
    function withdraw() external whenNotPaused {
        // Withdrawal logic
    }
}
```

## Common Patterns

### 1. Simple ETH Storage

```solidity
contract SimpleETHStorage {
    mapping(address => uint256) private _balances;
    uint256 private _totalSupply;
    
    function deposit() external payable {
        require(msg.value > 0, "Must send ETH");
        
        _balances[msg.sender] += msg.value;
        _totalSupply += msg.value;
        
        emit Deposit(msg.sender, msg.value);
    }
    
    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }
    
    function totalBalance() external view returns (uint256) {
        return _totalSupply;
    }
}
```

### 2. ETH with Interest/Rewards

```solidity
contract ETHWithRewards {
    struct UserInfo {
        uint256 amount;
        uint256 rewardDebt;
        uint256 lastUpdateTime;
    }
    
    mapping(address => UserInfo) private _users;
    uint256 private _accRewardPerShare;
    uint256 private _lastRewardTime;
    
    function stake() external payable {
        updateRewards();
        
        UserInfo storage user = _users[msg.sender];
        
        if (user.amount > 0) {
            uint256 pending = (user.amount * _accRewardPerShare) / 1e12 - user.rewardDebt;
            if (pending > 0) {
                _safeETHTransfer(msg.sender, pending);
            }
        }
        
        user.amount += msg.value;
        user.rewardDebt = (user.amount * _accRewardPerShare) / 1e12;
        user.lastUpdateTime = block.timestamp;
    }
}
```

### 3. Multi-Signature ETH Management

```solidity
contract MultiSigETH {
    struct Transaction {
        address payable to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 confirmations;
    }
    
    mapping(uint256 => Transaction) private _transactions;
    mapping(uint256 => mapping(address => bool)) private _confirmations;
    
    address[] private _owners;
    uint256 private _required;
    uint256 private _transactionCount;
    
    function submitTransaction(address payable to, uint256 value, bytes memory data)
        external
        onlyOwner
        returns (uint256)
    {
        uint256 transactionId = _transactionCount++;
        _transactions[transactionId] = Transaction({
            to: to,
            value: value,
            data: data,
            executed: false,
            confirmations: 0
        });
        
        emit TransactionSubmitted(transactionId, to, value, data);
        return transactionId;
    }
}
```

## Implementation Templates

### Template Contract Structure

See `contracts/templates/ETHManagement.sol` for the complete implementation template.

### Key Features

1. **Safe ETH Storage**: Uses proxy storage for fund safety
2. **Withdrawal Pattern**: Prevents push-based transfer issues
3. **Reentrancy Protection**: Guards against reentrancy attacks
4. **Access Control**: Role-based permissions
5. **Emergency Controls**: Pause and emergency withdrawal
6. **Event Logging**: Comprehensive event tracking
7. **Gas Management**: Configurable gas limits
8. **Upgrade Safety**: Storage layout preservation

## Testing Guidelines

### 1. Unit Tests

```javascript
describe("ETH Handling", function() {
    it("should store ETH in proxy storage", async function() {
        await contract.deposit({ value: ethers.utils.parseEther("1") });
        expect(await contract.balanceOf(user.address)).to.equal(
            ethers.utils.parseEther("1")
        );
    });
    
    it("should handle failed transfers gracefully", async function() {
        // Test with contract that rejects ETH
        await expect(
            contract.withdraw(rejectingContract.address, amount)
        ).to.be.revertedWith("Transfer failed");
    });
    
    it("should prevent reentrancy attacks", async function() {
        // Test with reentrancy attack contract
        await expect(
            maliciousContract.attack()
        ).to.be.revertedWith("ReentrancyGuard: reentrant call");
    });
});
```

### 2. Integration Tests

```javascript
describe("Upgrade Compatibility", function() {
    it("should preserve ETH balances after upgrade", async function() {
        // Deposit ETH
        await proxy.deposit({ value: ethers.utils.parseEther("10") });
        
        // Upgrade contract
        await proxyAdmin.upgrade(proxy.address, newImplementation.address);
        
        // Verify balance preserved
        expect(await proxy.balanceOf(user.address)).to.equal(
            ethers.utils.parseEther("10")
        );
    });
});
```

### 3. Security Tests

```javascript
describe("Security", function() {
    it("should prevent unauthorized withdrawals", async function() {
        await expect(
            contract.connect(attacker).emergencyWithdraw(attacker.address, amount)
        ).to.be.revertedWith("Unauthorized");
    });
    
    it("should handle gas limit attacks", async function() {
        // Test with gas-consuming fallback function
        const gasLimit = 100000;
        await expect(
            contract.withdrawWithGasLimit(gasEaterContract.address, amount, gasLimit)
        ).to.not.be.reverted;
    });
});
```

## Security Considerations

### 1. Storage Layout Safety

When adding ETH handling to existing contracts:

```solidity
contract UpgradeableETHHandler {
    // Existing storage variables
    mapping(address => uint256) private _existingData;
    
    // New ETH handling storage (use gaps)
    mapping(address => uint256) private _ethBalances;
    uint256 private _totalETHBalance;
    
    // Reserve storage slots for future ETH features
    uint256[48] private __ethStorageGap;
}
```

### 2. Initialization Safety

```solidity
contract InitializableETHHandler {
    bool private _ethInitialized;
    
    function initializeETHHandling() external initializer {
        require(!_ethInitialized, "Already initialized");
        _ethInitialized = true;
        
        // Initialize ETH handling state
        _totalETHBalance = 0;
    }
}
```

### 3. Emergency Procedures

```solidity
contract EmergencyETHHandler {
    address private _emergencyRecipient;
    bool private _emergencyMode;
    
    function setEmergencyMode(bool enabled) external onlyOwner {
        _emergencyMode = enabled;
        emit EmergencyModeChanged(enabled);
    }
    
    function emergencyDrain() external onlyOwner {
        require(_emergencyMode, "Not in emergency mode");
        require(_emergencyRecipient != address(0), "No emergency recipient");
        
        uint256 balance = address(this).balance;
        (bool success, ) = _emergencyRecipient.call{value: balance}("");
        require(success, "Emergency drain failed");
        
        emit EmergencyDrain(_emergencyRecipient, balance);
    }
}
```

### 4. Audit Checklist

Before deploying ETH handling contracts:

- [ ] ETH stored in proxy storage, not implementation
- [ ] Withdrawal pattern implemented correctly
- [ ] Reentrancy protection in place
- [ ] Access controls properly configured
- [ ] Emergency procedures tested
- [ ] Gas limits configured appropriately
- [ ] Events emitted for all ETH movements
- [ ] Storage layout changes validated
- [ ] Integration tests passing
- [ ] Security audit completed

## Common Pitfalls

### 1. Storing ETH in Implementation

```solidity
// ❌ WRONG
contract BadImplementation {
    uint256 public balance; // This will be lost on upgrade!
    
    receive() external payable {
        balance += msg.value; // Stored in implementation
    }
}
```

### 2. Using transfer() or send()

```solidity
// ❌ WRONG - Fixed gas limit
payable(recipient).transfer(amount);

// ✅ CORRECT - Flexible gas limit
(bool success, ) = recipient.call{value: amount}("");
require(success, "Transfer failed");
```

### 3. Missing Reentrancy Protection

```solidity
// ❌ WRONG - Vulnerable to reentrancy
function withdraw() external {
    uint256 amount = balances[msg.sender];
    (bool success, ) = msg.sender.call{value: amount}(""); // External call first
    balances[msg.sender] = 0; // State change after external call
}

// ✅ CORRECT - Reentrancy protected
function withdraw() external nonReentrant {
    uint256 amount = balances[msg.sender];
    balances[msg.sender] = 0; // State change first
    (bool success, ) = msg.sender.call{value: amount}(""); // External call last
    require(success, "Transfer failed");
}
```

## Resources

- [Ethereum Smart Contract Security Best Practices](https://consensys.github.io/smart-contract-best-practices/)
- [OpenZeppelin Security Guidelines](https://docs.openzeppelin.com/contracts/4.x/api/security)
- [SWC Registry - Smart Contract Weakness Classification](https://swcregistry.io/)

---

*This guide should be reviewed and updated regularly as new security patterns emerge.*