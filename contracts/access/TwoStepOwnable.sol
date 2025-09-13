// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (access/TwoStepOwnable.sol)

pragma solidity ^0.8.0;

import "./Ownable.sol";

/**
 * @dev Extension of {Ownable} that adds a two-step ownership transfer mechanism.
 * This prevents accidental ownership transfers by requiring the new owner to accept
 * the ownership transfer explicitly.
 * 
 * This contract also includes:
 * - Emergency recovery mechanisms
 * - Ownership transfer timeouts
 * - Guardian-based recovery system
 * - Ownership history tracking
 */
contract TwoStepOwnable is Ownable {
    address private _pendingOwner;
    uint256 private _transferTimeout;
    uint256 private _transferInitiatedAt;
    
    // Recovery system
    address public guardian;
    address private _pendingGuardian;
    uint256 public recoveryDelay;
    uint256 private _recoveryInitiatedAt;
    address private _recoveryNewOwner;
    
    // Ownership history
    struct OwnershipChange {
        address from;
        address to;
        uint256 timestamp;
        string reason;
    }
    
    OwnershipChange[] public ownershipHistory;
    uint256 public constant MAX_HISTORY_LENGTH = 10;
    
    /**
     * @dev The caller account is not authorized to perform an operation.
     */
    error OwnableUnauthorizedAccount(address account);

    /**
     * @dev The owner is not a valid owner account (0 address or pending owner).
     */
    error OwnableInvalidOwner(address owner);

    /**
     * @dev The pending owner is not a valid pending owner account (0 address).
     */
    error OwnableInvalidPendingOwner(address pendingOwner);

    /**
     * @dev Transfer timeout has expired.
     */
    error OwnershipTransferTimeout();

    /**
     * @dev Recovery period not elapsed.
     */
    error RecoveryPeriodNotElapsed();

    /**
     * @dev Emitted when ownership transfer is started.
     */
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner, uint256 timeout);

    /**
     * @dev Emitted when ownership transfer is cancelled.
     */
    event OwnershipTransferCancelled(address indexed previousOwner, address indexed cancelledOwner);

    /**
     * @dev Emitted when guardian is changed.
     */
    event GuardianChanged(address indexed previousGuardian, address indexed newGuardian);

    /**
     * @dev Emitted when recovery is initiated.
     */
    event RecoveryInitiated(address indexed guardian, address indexed newOwner, uint256 executeTime);

    /**
     * @dev Emitted when recovery is executed.
     */
    event RecoveryExecuted(address indexed guardian, address indexed previousOwner, address indexed newOwner);

    /**
     * @dev Emitted when recovery is cancelled.
     */
    event RecoveryCancelled(address indexed guardian);

    modifier onlyGuardian() {
        require(msg.sender == guardian, "TwoStepOwnable: caller is not the guardian");
        _;
    }

    modifier onlyOwnerOrGuardian() {
        require(
            msg.sender == owner() || msg.sender == guardian,
            "TwoStepOwnable: caller is not the owner or guardian"
        );
        _;
    }

    /**
     * @dev Constructor
     * @param _guardian Guardian address (can initiate recovery)
     * @param _recoveryDelay Delay before recovery can be executed (e.g., 7 days)
     * @param _transferTimeout Default timeout for ownership transfers (e.g., 3 days)
     */
    constructor(address _guardian, uint256 _recoveryDelay, uint256 _transferTimeout) {
        guardian = _guardian;
        recoveryDelay = _recoveryDelay;
        _transferTimeout = _transferTimeout;
        
        // Record initial ownership
        _recordOwnershipChange(address(0), msg.sender, "Initial ownership");
    }

    /**
     * @dev Returns the address of the pending owner.
     */
    function pendingOwner() public view virtual returns (address) {
        return _pendingOwner;
    }

    /**
     * @dev Returns details about the current ownership transfer.
     */
    function getTransferDetails() public view returns (
        address pending,
        uint256 initiatedAt,
        uint256 timeout,
        uint256 expiresAt,
        bool expired
    ) {
        pending = _pendingOwner;
        initiatedAt = _transferInitiatedAt;
        timeout = _transferTimeout;
        expiresAt = _transferInitiatedAt + _transferTimeout;
        expired = _transferInitiatedAt > 0 && block.timestamp > expiresAt;
    }

    /**
     * @dev Starts the ownership transfer to a new account.
     * Replaces the original {transferOwnership} from {Ownable}.
     * @param newOwner The address to transfer ownership to
     * @param timeoutOverride Custom timeout for this transfer (0 to use default)
     */
    function transferOwnership(address newOwner, uint256 timeoutOverride) public virtual onlyOwner {
        if (newOwner == address(0)) {
            revert OwnableInvalidOwner(address(0));
        }
        
        // Cancel any existing transfer
        if (_pendingOwner != address(0)) {
            emit OwnershipTransferCancelled(owner(), _pendingOwner);
        }
        
        uint256 timeout = timeoutOverride > 0 ? timeoutOverride : _transferTimeout;
        
        _pendingOwner = newOwner;
        _transferInitiatedAt = block.timestamp;
        _transferTimeout = timeout;
        
        emit OwnershipTransferStarted(owner(), newOwner, timeout);
    }

    /**
     * @dev Starts the ownership transfer with default timeout.
     */
    function transferOwnership(address newOwner) public virtual override {
        transferOwnership(newOwner, 0);
    }

    /**
     * @dev The new owner accepts the ownership transfer.
     */
    function acceptOwnership() public virtual {
        address sender = msg.sender;
        if (pendingOwner() != sender) {
            revert OwnableUnauthorizedAccount(sender);
        }
        
        // Check if transfer has timed out
        if (block.timestamp > _transferInitiatedAt + _transferTimeout) {
            revert OwnershipTransferTimeout();
        }
        
        address previousOwner = owner();
        _transferOwnership(sender);
        
        // Clear pending state
        _pendingOwner = address(0);
        _transferInitiatedAt = 0;
        
        // Record ownership change
        _recordOwnershipChange(previousOwner, sender, "Two-step transfer completed");
    }

    /**
     * @dev Cancels the ownership transfer.
     * Can be called by current owner or if transfer has timed out.
     */
    function cancelOwnershipTransfer() public virtual {
        require(_pendingOwner != address(0), "TwoStepOwnable: no pending transfer");
        
        bool isOwner = msg.sender == owner();
        bool isExpired = block.timestamp > _transferInitiatedAt + _transferTimeout;
        bool isPendingOwner = msg.sender == _pendingOwner;
        
        require(
            isOwner || isExpired || isPendingOwner,
            "TwoStepOwnable: unauthorized to cancel"
        );
        
        address cancelledOwner = _pendingOwner;
        _pendingOwner = address(0);
        _transferInitiatedAt = 0;
        
        emit OwnershipTransferCancelled(owner(), cancelledOwner);
    }

    /**
     * @dev Emergency renounce ownership with confirmation.
     * @param confirmation Must be the current owner address to confirm
     */
    function renounceOwnership(address confirmation) public virtual onlyOwner {
        require(confirmation == owner(), "TwoStepOwnable: invalid confirmation");
        
        address previousOwner = owner();
        super.renounceOwnership();
        
        // Clear any pending transfers
        if (_pendingOwner != address(0)) {
            emit OwnershipTransferCancelled(previousOwner, _pendingOwner);
            _pendingOwner = address(0);
            _transferInitiatedAt = 0;
        }
        
        _recordOwnershipChange(previousOwner, address(0), "Ownership renounced");
    }

    /**
     * @dev Set or change the guardian address.
     * @param newGuardian New guardian address
     */
    function setGuardian(address newGuardian) external onlyOwner {
        address previousGuardian = guardian;
        guardian = newGuardian;
        emit GuardianChanged(previousGuardian, newGuardian);
    }

    /**
     * @dev Set the recovery delay period.
     * @param newDelay New delay in seconds
     */
    function setRecoveryDelay(uint256 newDelay) external onlyOwner {
        require(newDelay >= 1 days, "TwoStepOwnable: recovery delay too short");
        require(newDelay <= 30 days, "TwoStepOwnable: recovery delay too long");
        recoveryDelay = newDelay;
    }

    /**
     * @dev Initiate ownership recovery (can be called by guardian).
     * @param newOwner New owner address
     */
    function initiateRecovery(address newOwner) external onlyGuardian {
        require(newOwner != address(0), "TwoStepOwnable: invalid new owner");
        require(newOwner != owner(), "TwoStepOwnable: new owner is current owner");
        
        _recoveryInitiatedAt = block.timestamp;
        _recoveryNewOwner = newOwner;
        
        emit RecoveryInitiated(guardian, newOwner, block.timestamp + recoveryDelay);
    }

    /**
     * @dev Execute the recovery after the delay period.
     */
    function executeRecovery() external onlyGuardian {
        require(_recoveryInitiatedAt > 0, "TwoStepOwnable: no recovery initiated");
        require(
            block.timestamp >= _recoveryInitiatedAt + recoveryDelay,
            "TwoStepOwnable: recovery delay not elapsed"
        );
        
        address previousOwner = owner();
        address newOwner = _recoveryNewOwner;
        
        // Transfer ownership
        _transferOwnership(newOwner);
        
        // Clear recovery state
        _recoveryInitiatedAt = 0;
        _recoveryNewOwner = address(0);
        
        // Clear any pending transfers
        if (_pendingOwner != address(0)) {
            emit OwnershipTransferCancelled(previousOwner, _pendingOwner);
            _pendingOwner = address(0);
            _transferInitiatedAt = 0;
        }
        
        // Record ownership change
        _recordOwnershipChange(previousOwner, newOwner, "Guardian recovery executed");
        
        emit RecoveryExecuted(guardian, previousOwner, newOwner);
    }

    /**
     * @dev Cancel an ongoing recovery.
     */
    function cancelRecovery() external onlyOwnerOrGuardian {
        require(_recoveryInitiatedAt > 0, "TwoStepOwnable: no recovery to cancel");
        
        _recoveryInitiatedAt = 0;
        _recoveryNewOwner = address(0);
        
        emit RecoveryCancelled(guardian);
    }

    /**
     * @dev Get recovery details.
     */
    function getRecoveryDetails() external view returns (
        address newOwner,
        uint256 initiatedAt,
        uint256 executeTime,
        bool canExecute
    ) {
        newOwner = _recoveryNewOwner;
        initiatedAt = _recoveryInitiatedAt;
        executeTime = _recoveryInitiatedAt + recoveryDelay;
        canExecute = _recoveryInitiatedAt > 0 && block.timestamp >= executeTime;
    }

    /**
     * @dev Get ownership history.
     */
    function getOwnershipHistory() external view returns (OwnershipChange[] memory) {
        return ownershipHistory;
    }

    /**
     * @dev Get the latest ownership change.
     */
    function getLatestOwnershipChange() external view returns (OwnershipChange memory) {
        require(ownershipHistory.length > 0, "TwoStepOwnable: no ownership history");
        return ownershipHistory[ownershipHistory.length - 1];
    }

    /**
     * @dev Record an ownership change in history.
     */
    function _recordOwnershipChange(address from, address to, string memory reason) internal {
        // Add new record
        ownershipHistory.push(OwnershipChange({
            from: from,
            to: to,
            timestamp: block.timestamp,
            reason: reason
        }));
        
        // Keep only the last MAX_HISTORY_LENGTH records
        if (ownershipHistory.length > MAX_HISTORY_LENGTH) {
            // Shift array left by removing the first element
            for (uint256 i = 0; i < ownershipHistory.length - 1; i++) {
                ownershipHistory[i] = ownershipHistory[i + 1];
            }
            ownershipHistory.pop();
        }
    }

    /**
     * @dev Check if the contract is in a recoverable state.
     */
    function isRecoverable() external view returns (bool) {
        return guardian != address(0) && owner() != address(0);
    }

    /**
     * @dev Get contract status.
     */
    function getContractStatus() external view returns (
        address currentOwner,
        address pendingOwnerAddr,
        address guardianAddr,
        bool hasActivePendingTransfer,
        bool hasActiveRecovery,
        bool isRecoverableState
    ) {
        currentOwner = owner();
        pendingOwnerAddr = _pendingOwner;
        guardianAddr = guardian;
        hasActivePendingTransfer = _pendingOwner != address(0) && 
                                  block.timestamp <= _transferInitiatedAt + _transferTimeout;
        hasActiveRecovery = _recoveryInitiatedAt > 0;
        isRecoverableState = guardian != address(0) && currentOwner != address(0);
    }
}

/**
 * @dev Extension that adds multi-signature requirements for critical operations
 */
contract MultiSigTwoStepOwnable is TwoStepOwnable {
    struct Proposal {
        address target;
        bytes4 selector;
        bytes data;
        uint256 confirmations;
        uint256 createdAt;
        bool executed;
        mapping(address => bool) confirmed;
    }
    
    mapping(bytes32 => Proposal) public proposals;
    address[] public signers;
    mapping(address => bool) public isSigner;
    uint256 public requiredConfirmations;
    uint256 public proposalTimeout;
    
    event ProposalCreated(bytes32 indexed proposalId, address indexed proposer);
    event ProposalConfirmed(bytes32 indexed proposalId, address indexed signer);
    event ProposalExecuted(bytes32 indexed proposalId);
    
    modifier onlySigners() {
        require(isSigner[msg.sender], "MultiSigTwoStepOwnable: not a signer");
        _;
    }
    
    constructor(
        address[] memory _signers,
        uint256 _requiredConfirmations,
        uint256 _proposalTimeout,
        address _guardian,
        uint256 _recoveryDelay,
        uint256 _transferTimeout
    ) TwoStepOwnable(_guardian, _recoveryDelay, _transferTimeout) {
        require(_signers.length >= _requiredConfirmations, "Invalid signer setup");
        require(_requiredConfirmations > 0, "Required confirmations must be > 0");
        
        for (uint256 i = 0; i < _signers.length; i++) {
            address signer = _signers[i];
            require(signer != address(0), "Invalid signer");
            require(!isSigner[signer], "Duplicate signer");
            
            signers.push(signer);
            isSigner[signer] = true;
        }
        
        requiredConfirmations = _requiredConfirmations;
        proposalTimeout = _proposalTimeout;
    }
    
    /**
     * @dev Create a proposal for a critical operation
     */
    function createProposal(
        address target,
        bytes4 selector,
        bytes calldata data
    ) external onlySigners returns (bytes32 proposalId) {
        proposalId = keccak256(abi.encodePacked(target, selector, data, block.timestamp, msg.sender));
        
        Proposal storage proposal = proposals[proposalId];
        proposal.target = target;
        proposal.selector = selector;
        proposal.data = data;
        proposal.createdAt = block.timestamp;
        
        // Auto-confirm by proposer
        proposal.confirmed[msg.sender] = true;
        proposal.confirmations = 1;
        
        emit ProposalCreated(proposalId, msg.sender);
        emit ProposalConfirmed(proposalId, msg.sender);
    }
    
    /**
     * @dev Confirm a proposal
     */
    function confirmProposal(bytes32 proposalId) external onlySigners {
        Proposal storage proposal = proposals[proposalId];
        require(proposal.createdAt > 0, "Proposal does not exist");
        require(!proposal.executed, "Proposal already executed");
        require(!proposal.confirmed[msg.sender], "Already confirmed");
        require(block.timestamp <= proposal.createdAt + proposalTimeout, "Proposal expired");
        
        proposal.confirmed[msg.sender] = true;
        proposal.confirmations++;
        
        emit ProposalConfirmed(proposalId, msg.sender);
    }
    
    /**
     * @dev Execute a confirmed proposal
     */
    function executeProposal(bytes32 proposalId) external onlySigners {
        Proposal storage proposal = proposals[proposalId];
        require(proposal.createdAt > 0, "Proposal does not exist");
        require(!proposal.executed, "Proposal already executed");
        require(proposal.confirmations >= requiredConfirmations, "Insufficient confirmations");
        require(block.timestamp <= proposal.createdAt + proposalTimeout, "Proposal expired");
        
        proposal.executed = true;
        
        // Execute the proposal
        (bool success,) = proposal.target.call(
            abi.encodePacked(proposal.selector, proposal.data)
        );
        require(success, "Proposal execution failed");
        
        emit ProposalExecuted(proposalId);
    }
}