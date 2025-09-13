// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "../access/Ownable.sol";
import "../utils/Address.sol";

/**
 * @title ETHManagement
 * @dev Template contract for safe ETH handling in upgradeable proxy contracts
 * 
 * This template provides a comprehensive foundation for managing ETH in proxy contracts
 * with the following security features:
 * - Withdrawal pattern to prevent push-based transfer issues
 * - Reentrancy protection using checks-effects-interactions
 * - Access control for administrative functions
 * - Emergency pause and recovery mechanisms
 * - Gas limit management for safe transfers
 * - Comprehensive event logging
 * - Storage layout preservation for upgradeability
 * 
 * @author Ozak Team
 * @notice This is a template - customize according to your specific requirements
 */
contract ETHManagement is Ownable {
    using Address for address payable;

    // ============ EVENTS ============

    event Deposit(address indexed user, uint256 amount, uint256 timestamp);
    event WithdrawalRequested(address indexed user, uint256 amount, uint256 timestamp);
    event WithdrawalCompleted(address indexed user, uint256 amount, uint256 timestamp);
    event EmergencyWithdrawal(address indexed recipient, uint256 amount, address indexed admin);
    event PauseStatusChanged(bool paused, address indexed admin);
    event GasLimitUpdated(uint256 oldLimit, uint256 newLimit, address indexed admin);
    event EmergencyRecipientUpdated(address indexed oldRecipient, address indexed newRecipient);

    // ============ STATE VARIABLES ============

    /// @dev Mapping of user addresses to their ETH balances
    mapping(address => uint256) private _balances;
    
    /// @dev Mapping of user addresses to pending withdrawal amounts
    mapping(address => uint256) private _pendingWithdrawals;
    
    /// @dev Total ETH balance managed by this contract
    uint256 private _totalBalance;
    
    /// @dev Total pending withdrawals
    uint256 private _totalPendingWithdrawals;
    
    /// @dev Contract pause state
    bool private _paused;
    
    /// @dev Gas limit for ETH transfers
    uint256 private _gasLimit;
    
    /// @dev Emergency recipient for contract drainage
    address private _emergencyRecipient;
    
    /// @dev Minimum withdrawal amount
    uint256 private _minWithdrawalAmount;
    
    /// @dev Maximum withdrawal amount per transaction
    uint256 private _maxWithdrawalAmount;
    
    /// @dev Withdrawal fee basis points (1 basis point = 0.01%)
    uint256 private _withdrawalFeeBps;
    
    /// @dev Fee recipient address
    address private _feeRecipient;

    // ============ CONSTANTS ============

    uint256 public constant MAX_BPS = 10000; // 100.00%
    uint256 public constant DEFAULT_GAS_LIMIT = 2300;
    uint256 public constant MAX_GAS_LIMIT = 100000;

    // ============ MODIFIERS ============

    /**
     * @dev Modifier to check if contract is not paused
     */
    modifier whenNotPaused() {
        require(!_paused, "ETHManagement: contract is paused");
        _;
    }

    /**
     * @dev Modifier to check if contract is paused
     */
    modifier whenPaused() {
        require(_paused, "ETHManagement: contract is not paused");
        _;
    }

    /**
     * @dev Reentrancy guard
     */
    uint256 private _reentrancyStatus = 1;
    modifier nonReentrant() {
        require(_reentrancyStatus == 1, "ETHManagement: reentrant call");
        _reentrancyStatus = 2;
        _;
        _reentrancyStatus = 1;
    }

    // ============ CONSTRUCTOR ============

    /**
     * @dev Initialize the ETH management contract
     * @param emergencyRecipient Address for emergency fund recovery
     * @param feeRecipient Address to receive withdrawal fees
     */
    constructor(address emergencyRecipient, address feeRecipient) {
        require(emergencyRecipient != address(0), "ETHManagement: zero emergency recipient");
        require(feeRecipient != address(0), "ETHManagement: zero fee recipient");
        
        _emergencyRecipient = emergencyRecipient;
        _feeRecipient = feeRecipient;
        _gasLimit = DEFAULT_GAS_LIMIT;
        _minWithdrawalAmount = 0.001 ether; // 0.001 ETH minimum
        _maxWithdrawalAmount = 100 ether;   // 100 ETH maximum
        _withdrawalFeeBps = 50;             // 0.5% withdrawal fee
        _paused = false;
    }

    // ============ RECEIVE FUNCTION ============

    /**
     * @dev Receive function to accept ETH deposits
     */
    receive() external payable whenNotPaused {
        _handleDeposit(msg.sender, msg.value);
    }

    /**
     * @dev Fallback function to accept ETH deposits with data
     */
    fallback() external payable whenNotPaused {
        _handleDeposit(msg.sender, msg.value);
    }

    // ============ PUBLIC FUNCTIONS ============

    /**
     * @dev Deposit ETH to the contract
     * @notice ETH sent with this transaction will be credited to sender's balance
     */
    function deposit() external payable whenNotPaused {
        require(msg.value > 0, "ETHManagement: must send ETH");
        _handleDeposit(msg.sender, msg.value);
    }

    /**
     * @dev Request withdrawal of user's ETH balance
     * @param amount Amount to withdraw (0 means withdraw all)
     */
    function requestWithdrawal(uint256 amount) external whenNotPaused nonReentrant {
        address user = msg.sender;
        uint256 userBalance = _balances[user];
        
        require(userBalance > 0, "ETHManagement: no balance to withdraw");
        
        // If amount is 0, withdraw all
        if (amount == 0) {
            amount = userBalance;
        }
        
        require(amount <= userBalance, "ETHManagement: insufficient balance");
        require(amount >= _minWithdrawalAmount, "ETHManagement: amount below minimum");
        require(amount <= _maxWithdrawalAmount, "ETHManagement: amount above maximum");
        
        // Calculate fee
        uint256 fee = (amount * _withdrawalFeeBps) / MAX_BPS;
        uint256 netAmount = amount - fee;
        
        // Update balances (effects before interactions)
        _balances[user] -= amount;
        _totalBalance -= amount;
        _pendingWithdrawals[user] += netAmount;
        _totalPendingWithdrawals += netAmount;
        
        // Transfer fee to fee recipient if applicable
        if (fee > 0 && _feeRecipient != address(0)) {
            _pendingWithdrawals[_feeRecipient] += fee;
            _totalPendingWithdrawals += fee;
        }
        
        emit WithdrawalRequested(user, amount, block.timestamp);
    }

    /**
     * @dev Execute pending withdrawal
     * @notice Transfers pending withdrawal amount to caller
     */
    function withdraw() external whenNotPaused nonReentrant {
        address user = msg.sender;
        uint256 amount = _pendingWithdrawals[user];
        
        require(amount > 0, "ETHManagement: no pending withdrawal");
        require(address(this).balance >= amount, "ETHManagement: insufficient contract balance");
        
        // Update state before external call (effects before interactions)
        _pendingWithdrawals[user] = 0;
        _totalPendingWithdrawals -= amount;
        
        // Execute transfer with gas limit
        _safeTransfer(payable(user), amount);
        
        emit WithdrawalCompleted(user, amount, block.timestamp);
    }

    /**
     * @dev Batch withdraw for multiple users (admin only)
     * @param users Array of user addresses
     * @param amounts Array of amounts to withdraw
     */
    function batchWithdraw(address[] calldata users, uint256[] calldata amounts) 
        external 
        onlyOwner 
        whenNotPaused 
        nonReentrant 
    {
        require(users.length == amounts.length, "ETHManagement: mismatched arrays");
        require(users.length <= 50, "ETHManagement: too many users");
        
        uint256 totalAmount = 0;
        
        // Calculate total and validate
        for (uint256 i = 0; i < users.length; i++) {
            require(amounts[i] <= _pendingWithdrawals[users[i]], "ETHManagement: insufficient pending balance");
            totalAmount += amounts[i];
        }
        
        require(address(this).balance >= totalAmount, "ETHManagement: insufficient contract balance");
        
        // Execute transfers
        for (uint256 i = 0; i < users.length; i++) {
            if (amounts[i] > 0) {
                _pendingWithdrawals[users[i]] -= amounts[i];
                _totalPendingWithdrawals -= amounts[i];
                _safeTransfer(payable(users[i]), amounts[i]);
                emit WithdrawalCompleted(users[i], amounts[i], block.timestamp);
            }
        }
    }

    // ============ ADMIN FUNCTIONS ============

    /**
     * @dev Pause contract operations
     */
    function pause() external onlyOwner {
        _paused = true;
        emit PauseStatusChanged(true, msg.sender);
    }

    /**
     * @dev Unpause contract operations
     */
    function unpause() external onlyOwner {
        _paused = false;
        emit PauseStatusChanged(false, msg.sender);
    }

    /**
     * @dev Emergency withdrawal of all contract funds
     * @param recipient Address to receive the funds
     */
    function emergencyWithdraw(address payable recipient) external onlyOwner {
        require(recipient != address(0), "ETHManagement: zero recipient");
        
        uint256 balance = address(this).balance;
        require(balance > 0, "ETHManagement: no balance to withdraw");
        
        _safeTransfer(recipient, balance);
        
        // Reset all balances to zero
        _totalBalance = 0;
        _totalPendingWithdrawals = 0;
        
        emit EmergencyWithdrawal(recipient, balance, msg.sender);
    }

    /**
     * @dev Set gas limit for ETH transfers
     * @param newGasLimit New gas limit value
     */
    function setGasLimit(uint256 newGasLimit) external onlyOwner {
        require(newGasLimit >= DEFAULT_GAS_LIMIT, "ETHManagement: gas limit too low");
        require(newGasLimit <= MAX_GAS_LIMIT, "ETHManagement: gas limit too high");
        
        uint256 oldGasLimit = _gasLimit;
        _gasLimit = newGasLimit;
        
        emit GasLimitUpdated(oldGasLimit, newGasLimit, msg.sender);
    }

    /**
     * @dev Set emergency recipient address
     * @param newRecipient New emergency recipient address
     */
    function setEmergencyRecipient(address newRecipient) external onlyOwner {
        require(newRecipient != address(0), "ETHManagement: zero recipient");
        
        address oldRecipient = _emergencyRecipient;
        _emergencyRecipient = newRecipient;
        
        emit EmergencyRecipientUpdated(oldRecipient, newRecipient);
    }

    /**
     * @dev Set withdrawal parameters
     * @param minAmount Minimum withdrawal amount
     * @param maxAmount Maximum withdrawal amount
     * @param feeBps Fee in basis points
     */
    function setWithdrawalParameters(
        uint256 minAmount,
        uint256 maxAmount,
        uint256 feeBps
    ) external onlyOwner {
        require(minAmount <= maxAmount, "ETHManagement: invalid amount range");
        require(feeBps <= 1000, "ETHManagement: fee too high"); // Max 10%
        
        _minWithdrawalAmount = minAmount;
        _maxWithdrawalAmount = maxAmount;
        _withdrawalFeeBps = feeBps;
    }

    /**
     * @dev Set fee recipient address
     * @param newFeeRecipient New fee recipient address
     */
    function setFeeRecipient(address newFeeRecipient) external onlyOwner {
        require(newFeeRecipient != address(0), "ETHManagement: zero recipient");
        _feeRecipient = newFeeRecipient;
    }

    // ============ VIEW FUNCTIONS ============

    /**
     * @dev Get user's ETH balance
     * @param user User address
     * @return uint256 User's balance
     */
    function balanceOf(address user) external view returns (uint256) {
        return _balances[user];
    }

    /**
     * @dev Get user's pending withdrawal amount
     * @param user User address
     * @return uint256 Pending withdrawal amount
     */
    function pendingWithdrawalOf(address user) external view returns (uint256) {
        return _pendingWithdrawals[user];
    }

    /**
     * @dev Get total managed ETH balance
     * @return uint256 Total balance
     */
    function totalBalance() external view returns (uint256) {
        return _totalBalance;
    }

    /**
     * @dev Get total pending withdrawals
     * @return uint256 Total pending withdrawals
     */
    function totalPendingWithdrawals() external view returns (uint256) {
        return _totalPendingWithdrawals;
    }

    /**
     * @dev Get contract pause status
     * @return bool True if paused, false otherwise
     */
    function paused() external view returns (bool) {
        return _paused;
    }

    /**
     * @dev Get current gas limit for transfers
     * @return uint256 Current gas limit
     */
    function gasLimit() external view returns (uint256) {
        return _gasLimit;
    }

    /**
     * @dev Get emergency recipient address
     * @return address Emergency recipient
     */
    function emergencyRecipient() external view returns (address) {
        return _emergencyRecipient;
    }

    /**
     * @dev Get withdrawal parameters
     * @return minAmount Minimum withdrawal amount
     * @return maxAmount Maximum withdrawal amount
     * @return feeBps Fee in basis points
     */
    function getWithdrawalParameters() external view returns (
        uint256 minAmount,
        uint256 maxAmount,
        uint256 feeBps
    ) {
        return (_minWithdrawalAmount, _maxWithdrawalAmount, _withdrawalFeeBps);
    }

    /**
     * @dev Get fee recipient address
     * @return address Fee recipient
     */
    function feeRecipient() external view returns (address) {
        return _feeRecipient;
    }

    /**
     * @dev Get contract's actual ETH balance
     * @return uint256 Contract's ETH balance
     */
    function contractBalance() external view returns (uint256) {
        return address(this).balance;
    }

    // ============ INTERNAL FUNCTIONS ============

    /**
     * @dev Internal function to handle ETH deposits
     * @param user User making the deposit
     * @param amount Amount being deposited
     */
    function _handleDeposit(address user, uint256 amount) internal {
        require(amount > 0, "ETHManagement: zero deposit amount");
        require(user != address(0), "ETHManagement: zero user address");
        
        _balances[user] += amount;
        _totalBalance += amount;
        
        emit Deposit(user, amount, block.timestamp);
    }

    /**
     * @dev Safe ETH transfer with gas limit
     * @param recipient Address to receive ETH
     * @param amount Amount to transfer
     */
    function _safeTransfer(address payable recipient, uint256 amount) internal {
        require(recipient != address(0), "ETHManagement: zero recipient");
        require(amount > 0, "ETHManagement: zero amount");
        
        (bool success, ) = recipient.call{value: amount, gas: _gasLimit}("");
        require(success, "ETHManagement: transfer failed");
    }

    // ============ STORAGE GAPS ============

    /**
     * @dev Storage gap for future upgrades
     * Reserves storage slots for additional state variables in future versions
     */
    uint256[40] private __gap;
}

/**
 * @title ETHManagementUpgradeable
 * @dev Upgradeable version of ETHManagement using initialization pattern
 */
abstract contract ETHManagementUpgradeable {
    using Address for address payable;

    // ============ STORAGE LAYOUT ============
    // Note: Keep this layout consistent for upgrades

    mapping(address => uint256) private _balances;
    mapping(address => uint256) private _pendingWithdrawals;
    uint256 private _totalBalance;
    uint256 private _totalPendingWithdrawals;
    bool private _paused;
    uint256 private _gasLimit;
    address private _emergencyRecipient;
    uint256 private _minWithdrawalAmount;
    uint256 private _maxWithdrawalAmount;
    uint256 private _withdrawalFeeBps;
    address private _feeRecipient;
    uint256 private _reentrancyStatus;
    bool private _ethInitialized;

    // Events (same as above)
    event Deposit(address indexed user, uint256 amount, uint256 timestamp);
    event WithdrawalRequested(address indexed user, uint256 amount, uint256 timestamp);
    event WithdrawalCompleted(address indexed user, uint256 amount, uint256 timestamp);
    event EmergencyWithdrawal(address indexed recipient, uint256 amount, address indexed admin);

    // ============ INITIALIZER ============

    /**
     * @dev Initialize ETH management functionality
     * @param emergencyRecipient Address for emergency fund recovery
     * @param feeRecipient Address to receive withdrawal fees
     */
    function __ETHManagement_init(address emergencyRecipient, address feeRecipient) internal {
        require(!_ethInitialized, "ETHManagement: already initialized");
        require(emergencyRecipient != address(0), "ETHManagement: zero emergency recipient");
        require(feeRecipient != address(0), "ETHManagement: zero fee recipient");
        
        _emergencyRecipient = emergencyRecipient;
        _feeRecipient = feeRecipient;
        _gasLimit = 2300;
        _minWithdrawalAmount = 0.001 ether;
        _maxWithdrawalAmount = 100 ether;
        _withdrawalFeeBps = 50;
        _paused = false;
        _reentrancyStatus = 1;
        _ethInitialized = true;
    }

    // ============ STORAGE GAP ============

    uint256[35] private __ethManagementGap;
}