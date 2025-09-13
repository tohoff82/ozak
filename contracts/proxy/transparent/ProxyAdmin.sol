// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (last updated v4.8.3) (proxy/transparent/ProxyAdmin.sol)

pragma solidity ^0.8.0;

import "./TransparentUpgradeableProxy.sol";
import "../../access/Ownable.sol";
import "../../utils/Address.sol";

/**
 * @dev This is an auxiliary contract meant to be assigned as the admin of a {TransparentUpgradeableProxy}. For an
 * explanation of why you would want to use this see the documentation for {TransparentUpgradeableProxy}.
 */
contract ProxyAdmin is Ownable {
    /**
     * @dev Emitted when a proxy admin change is proposed (for two-step admin changes)
     */
    event AdminChangeProposed(
        address indexed proxy,
        address indexed currentAdmin,
        address indexed newAdmin
    );

    /**
     * @dev Emitted when a proxy admin change is executed
     */
    event AdminChanged(
        address indexed proxy,
        address indexed previousAdmin,
        address indexed newAdmin
    );

    /**
     * @dev Emitted when a proxy upgrade is executed
     */
    event ProxyUpgraded(
        address indexed proxy,
        address indexed previousImplementation,
        address indexed newImplementation
    );

    /**
     * @dev Emitted when a proxy upgrade with call is executed
     */
    event ProxyUpgradedAndCalled(
        address indexed proxy,
        address indexed previousImplementation,
        address indexed newImplementation,
        bytes data
    );
    /**
     * @dev Returns the current implementation of `proxy`.
     *
     * Requirements:
     *
     * - This contract must be the admin of `proxy`.
     */
    function getProxyImplementation(ITransparentUpgradeableProxy proxy) public view virtual returns (address) {
        // We need to manually run the static call since the getter cannot be flagged as view
        // bytes4(keccak256("implementation()")) == 0x5c60da1b
        (bool success, bytes memory returndata) = address(proxy).staticcall(hex"5c60da1b");
        require(success);
        return abi.decode(returndata, (address));
    }

    /**
     * @dev Returns the current admin of `proxy`.
     *
     * Requirements:
     *
     * - This contract must be the admin of `proxy`.
     */
    function getProxyAdmin(ITransparentUpgradeableProxy proxy) public view virtual returns (address) {
        // We need to manually run the static call since the getter cannot be flagged as view
        // bytes4(keccak256("admin()")) == 0xf851a440
        (bool success, bytes memory returndata) = address(proxy).staticcall(hex"f851a440");
        require(success);
        return abi.decode(returndata, (address));
    }

    /**
     * @dev Changes the admin of `proxy` to `newAdmin`.
     *
     * Requirements:
     *
     * - This contract must be the current admin of `proxy`.
     * - `newAdmin` must not be the zero address.
     * - `newAdmin` must not be the current admin.
     */
    function changeProxyAdmin(ITransparentUpgradeableProxy proxy, address newAdmin) public virtual onlyOwner {
        require(newAdmin != address(0), "ProxyAdmin: new admin is the zero address");
        
        address currentAdmin = getProxyAdmin(proxy);
        require(newAdmin != currentAdmin, "ProxyAdmin: new admin is the same as current admin");
        
        emit AdminChangeProposed(address(proxy), currentAdmin, newAdmin);
        
        proxy.changeAdmin(newAdmin);
        
        emit AdminChanged(address(proxy), currentAdmin, newAdmin);
    }

    /**
     * @dev Upgrades `proxy` to `implementation`. See {TransparentUpgradeableProxy-upgradeTo}.
     *
     * Requirements:
     *
     * - This contract must be the admin of `proxy`.
     * - `implementation` must be a contract.
     * - `implementation` must not be the current implementation.
     */
    function upgrade(ITransparentUpgradeableProxy proxy, address implementation) public virtual onlyOwner {
        require(Address.isContract(implementation), "ProxyAdmin: implementation is not a contract");
        
        address currentImplementation = getProxyImplementation(proxy);
        require(implementation != currentImplementation, "ProxyAdmin: new implementation is the same as current");
        
        proxy.upgradeTo(implementation);
        
        emit ProxyUpgraded(address(proxy), currentImplementation, implementation);
    }

    /**
     * @dev Upgrades `proxy` to `implementation` and calls a function on the new implementation. See
     * {TransparentUpgradeableProxy-upgradeToAndCall}.
     *
     * Requirements:
     *
     * - This contract must be the admin of `proxy`.
     * - `implementation` must be a contract.
     * - `implementation` must not be the current implementation.
     */
    function upgradeAndCall(
        ITransparentUpgradeableProxy proxy,
        address implementation,
        bytes memory data
    ) public payable virtual onlyOwner {
        require(Address.isContract(implementation), "ProxyAdmin: implementation is not a contract");
        
        address currentImplementation = getProxyImplementation(proxy);
        require(implementation != currentImplementation, "ProxyAdmin: new implementation is the same as current");
        
        proxy.upgradeToAndCall{value: msg.value}(implementation, data);
        
        emit ProxyUpgradedAndCalled(address(proxy), currentImplementation, implementation, data);
    }

    /**
     * @dev Batch upgrade multiple proxies to their respective implementations
     * @param proxies Array of proxy contracts to upgrade
     * @param implementations Array of new implementation addresses (must match proxies length)
     */
    function batchUpgrade(
        ITransparentUpgradeableProxy[] memory proxies,
        address[] memory implementations
    ) public virtual onlyOwner {
        require(proxies.length == implementations.length, "ProxyAdmin: length mismatch");
        
        for (uint256 i = 0; i < proxies.length; i++) {
            upgrade(proxies[i], implementations[i]);
        }
    }

    /**
     * @dev Get multiple proxy details in a single call
     * @param proxies Array of proxy contracts to query
     * @return admins Array of admin addresses
     * @return implementations Array of implementation addresses
     */
    function getProxyDetails(ITransparentUpgradeableProxy[] memory proxies)
        public
        view
        returns (address[] memory admins, address[] memory implementations)
    {
        admins = new address[](proxies.length);
        implementations = new address[](proxies.length);
        
        for (uint256 i = 0; i < proxies.length; i++) {
            admins[i] = getProxyAdmin(proxies[i]);
            implementations[i] = getProxyImplementation(proxies[i]);
        }
    }
}