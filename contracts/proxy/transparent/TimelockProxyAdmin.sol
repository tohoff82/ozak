// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (custom) (proxy/transparent/TimelockProxyAdmin.sol)

pragma solidity ^0.8.0;

import "./ProxyAdmin.sol";
import "./TransparentUpgradeableProxy.sol";
import "../../governance/TimelockController.sol";
import "../../utils/Address.sol";

/**
 * @dev Enhanced ProxyAdmin that integrates with TimelockController for secure upgrades.
 * This contract adds implementation allowlisting, upgrade proposals, and timelock integration
 * to provide additional security layers for proxy upgrades.
 */
contract TimelockProxyAdmin is ProxyAdmin {
    TimelockController public immutable timelock;
    
    // Implementation allowlist for additional security
    mapping(address => bool) public implementationAllowlist;
    
    // Upgrade proposals tracking
    mapping(bytes32 => UpgradeProposal) public upgradeProposals;
    
    struct UpgradeProposal {
        address proxy;
        address implementation;
        bytes data;
        uint256 proposedAt;
        bool executed;
        bool cancelled;
    }

    /**
     * @dev Emitted when an upgrade is proposed through the timelock
     */
    event UpgradeProposed(
        bytes32 indexed proposalId,
        address indexed proxy,
        address indexed implementation,
        bytes data,
        uint256 executeTime
    );

    /**
     * @dev Emitted when an implementation is added to or removed from the allowlist
     */
    event ImplementationAllowlisted(address indexed implementation, bool allowed);

    /**
     * @dev Emitted when an upgrade proposal is cancelled
     */
    event UpgradeProposalCancelled(bytes32 indexed proposalId);

    /**
     * @dev Emitted when an emergency upgrade is executed (bypassing timelock)
     */
    event EmergencyUpgradeExecuted(address indexed proxy, address indexed implementation);

    modifier onlyTimelock() {
        require(msg.sender == address(timelock), "TimelockProxyAdmin: caller is not timelock");
        _;
    }

    modifier onlyTimelockOrOwner() {
        require(
            msg.sender == address(timelock) || msg.sender == owner(),
            "TimelockProxyAdmin: caller is not timelock or owner"
        );
        _;
    }

    /**
     * @dev Constructor
     * @param _timelock The timelock controller contract
     */
    constructor(TimelockController _timelock) {
        require(address(_timelock) != address(0), "TimelockProxyAdmin: timelock is zero address");
        timelock = _timelock;
    }

    /**
     * @dev Propose an upgrade through the timelock system
     * @param proxy The proxy contract to upgrade
     * @param implementation The new implementation address
     * @param data Optional data for upgradeToAndCall
     * @param salt Salt for operation uniqueness
     * @param delay Delay before execution (must be >= timelock.getMinDelay())
     */
    function proposeUpgrade(
        ITransparentUpgradeableProxy proxy,
        address implementation,
        bytes memory data,
        bytes32 salt,
        uint256 delay
    ) external onlyOwner returns (bytes32 proposalId) {
        require(implementationAllowlist[implementation], "TimelockProxyAdmin: implementation not allowlisted");
        require(Address.isContract(implementation), "TimelockProxyAdmin: implementation is not a contract");

        // Prepare the upgrade call data
        bytes memory upgradeData;
        if (data.length == 0) {
            upgradeData = abi.encodeWithSelector(this.upgrade.selector, proxy, implementation);
        } else {
            upgradeData = abi.encodeWithSelector(this.upgradeAndCall.selector, proxy, implementation, data);
        }

        // Schedule the operation with the timelock
        proposalId = timelock.hashOperation(
            address(this),
            0,
            upgradeData,
            bytes32(0), // No predecessor
            salt
        );

        timelock.schedule(
            address(this),
            0,
            upgradeData,
            bytes32(0), // No predecessor
            salt,
            delay
        );

        // Store the proposal details
        upgradeProposals[proposalId] = UpgradeProposal({
            proxy: address(proxy),
            implementation: implementation,
            data: data,
            proposedAt: block.timestamp,
            executed: false,
            cancelled: false
        });

        emit UpgradeProposed(proposalId, address(proxy), implementation, data, block.timestamp + delay);
        return proposalId;
    }

    /**
     * @dev Execute a scheduled upgrade through the timelock
     * @param proxy The proxy contract to upgrade
     * @param implementation The new implementation address
     * @param data Optional data for upgradeToAndCall
     * @param salt Salt used in the original proposal
     */
    function executeScheduledUpgrade(
        ITransparentUpgradeableProxy proxy,
        address implementation,
        bytes memory data,
        bytes32 salt
    ) external {
        // Prepare the upgrade call data
        bytes memory upgradeData;
        if (data.length == 0) {
            upgradeData = abi.encodeWithSelector(this.upgrade.selector, proxy, implementation);
        } else {
            upgradeData = abi.encodeWithSelector(this.upgradeAndCall.selector, proxy, implementation, data);
        }

        // Execute through timelock
        timelock.execute(
            address(this),
            0,
            upgradeData,
            bytes32(0), // No predecessor
            salt
        );

        // Mark proposal as executed
        bytes32 proposalId = timelock.hashOperation(address(this), 0, upgradeData, bytes32(0), salt);
        upgradeProposals[proposalId].executed = true;
    }

    /**
     * @dev Cancel a scheduled upgrade
     * @param proposalId The proposal ID to cancel
     */
    function cancelScheduledUpgrade(bytes32 proposalId) external onlyOwner {
        require(!upgradeProposals[proposalId].executed, "TimelockProxyAdmin: proposal already executed");
        
        timelock.cancel(proposalId);
        upgradeProposals[proposalId].cancelled = true;
        
        emit UpgradeProposalCancelled(proposalId);
    }

    /**
     * @dev Emergency upgrade function that bypasses timelock (use with extreme caution)
     * @param proxy The proxy contract to upgrade
     * @param implementation The new implementation address
     */
    function emergencyUpgrade(
        ITransparentUpgradeableProxy proxy,
        address implementation
    ) external onlyOwner {
        require(implementationAllowlist[implementation], "TimelockProxyAdmin: implementation not allowlisted");
        require(Address.isContract(implementation), "TimelockProxyAdmin: implementation is not a contract");
        
        // Perform immediate upgrade
        super.upgrade(proxy, implementation);
        
        emit EmergencyUpgradeExecuted(address(proxy), implementation);
    }

    /**
     * @dev Add or remove an implementation from the allowlist
     * @param implementation The implementation address
     * @param allowed Whether to allow or disallow this implementation
     */
    function setImplementationAllowlist(address implementation, bool allowed) external onlyOwner {
        implementationAllowlist[implementation] = allowed;
        emit ImplementationAllowlisted(implementation, allowed);
    }

    /**
     * @dev Batch update implementation allowlist
     * @param implementations Array of implementation addresses
     * @param allowed Array of allowed flags (must match implementations length)
     */
    function batchSetImplementationAllowlist(
        address[] memory implementations,
        bool[] memory allowed
    ) external onlyOwner {
        require(implementations.length == allowed.length, "TimelockProxyAdmin: length mismatch");
        
        for (uint256 i = 0; i < implementations.length; i++) {
            implementationAllowlist[implementations[i]] = allowed[i];
            emit ImplementationAllowlisted(implementations[i], allowed[i]);
        }
    }

    /**
     * @dev Override upgrade function to require timelock for non-emergency upgrades
     */
    function upgrade(ITransparentUpgradeableProxy proxy, address implementation) 
        public 
        virtual 
        override 
        onlyTimelockOrOwner 
    {
        require(implementationAllowlist[implementation], "TimelockProxyAdmin: implementation not allowlisted");
        super.upgrade(proxy, implementation);
    }

    /**
     * @dev Override upgradeAndCall function to require timelock for non-emergency upgrades
     */
    function upgradeAndCall(
        ITransparentUpgradeableProxy proxy,
        address implementation,
        bytes memory data
    ) public payable virtual override onlyTimelockOrOwner {
        require(implementationAllowlist[implementation], "TimelockProxyAdmin: implementation not allowlisted");
        super.upgradeAndCall(proxy, implementation, data);
    }

    /**
     * @dev Get proposal details
     * @param proposalId The proposal ID
     * @return proposal The proposal struct
     */
    function getProposal(bytes32 proposalId) external view returns (UpgradeProposal memory proposal) {
        return upgradeProposals[proposalId];
    }

    /**
     * @dev Check if an implementation is allowlisted
     * @param implementation The implementation address to check
     * @return allowed Whether the implementation is allowlisted
     */
    function isImplementationAllowed(address implementation) external view returns (bool allowed) {
        return implementationAllowlist[implementation];
    }

    /**
     * @dev Get timelock operation status
     * @param proposalId The proposal ID
     * @return ready Whether the operation is ready to execute
     * @return done Whether the operation has been executed
     */
    function getProposalState(bytes32 proposalId) external view returns (bool ready, bool done) {
        ready = timelock.isOperationReady(proposalId);
        done = timelock.isOperationDone(proposalId);
    }
}