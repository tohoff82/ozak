// SPDX-License-Identifier: MIT
// OpenZeppelin Contracts (last updated v4.8.0) (utils/Address.sol)
// Enhanced for Ozak proxy infrastructure with additional validation utilities

pragma solidity ^0.8.1;

/**
 * @dev Collection of functions related to the address type
 * 
 * Enhanced version with additional utilities for proxy operations:
 * - Enhanced contract validation for proxy implementations
 * - Address format validation and utilities
 * - Proxy-specific validation functions
 * - ETH handling safety checks
 * 
 * @author OpenZeppelin Team (original), Ozak Team (enhancements)
 * @notice This library provides safe address operations for use in upgradeable contracts
 */
library Address {
    /**
     * @dev Returns true if `account` is a contract.
     *
     * [IMPORTANT]
     * ====
     * It is unsafe to assume that an address for which this function returns
     * false is an externally-owned account (EOA) and not a contract.
     *
     * Among others, `isContract` will return false for the following
     * types of addresses:
     *
     *  - an externally-owned account
     *  - a contract in construction
     *  - an address where a contract will be created
     *  - an address where a contract lived, but was destroyed
     * ====
     *
     * [IMPORTANT]
     * ====
     * You shouldn't rely on `isContract` to protect against flash loan attacks!
     *
     * Preventing calls from contracts is highly discouraged. It breaks composability, breaks support for smart wallets
     * like Gnosis Safe, and does not provide security since it can be circumvented by calling from a contract
     * constructor.
     * ====
     * 
     * @param account The address to check
     * @return bool True if the address contains contract code, false otherwise
     */
    function isContract(address account) internal view returns (bool) {
        // This method relies on extcodesize/address.code.length, which returns 0
        // for contracts in construction, since the code is only stored at the end
        // of the constructor execution.

        return account.code.length > 0;
    }

    /**
     * @dev Enhanced contract validation for proxy implementations
     * @param account The address to validate as a contract
     * @param errorMessage Custom error message if validation fails
     * @notice Reverts if the address is not a contract
     */
    function requireContract(address account, string memory errorMessage) internal view {
        require(isContract(account), errorMessage);
    }

    /**
     * @dev Validates that an address is not the zero address
     * @param account The address to validate
     * @param errorMessage Custom error message if validation fails
     * @notice Reverts if the address is the zero address
     */
    function requireNonZero(address account, string memory errorMessage) internal pure {
        require(account != address(0), errorMessage);
    }

    /**
     * @dev Comprehensive address validation for proxy operations
     * @param account The address to validate
     * @param mustBeContract Whether the address must be a contract
     * @param errorMessage Custom error message if validation fails
     * @notice Validates address is non-zero and optionally a contract
     */
    function validateAddress(
        address account,
        bool mustBeContract,
        string memory errorMessage
    ) internal view {
        requireNonZero(account, errorMessage);
        if (mustBeContract) {
            requireContract(account, errorMessage);
        }
    }

    /**
     * @dev Checks if two addresses are different
     * @param addr1 First address to compare
     * @param addr2 Second address to compare
     * @return bool True if addresses are different, false if same
     */
    function areAddressesDifferent(address addr1, address addr2) internal pure returns (bool) {
        return addr1 != addr2;
    }

    /**
     * @dev Validates that two addresses are different (useful for upgrade validations)
     * @param addr1 First address to compare
     * @param addr2 Second address to compare
     * @param errorMessage Custom error message if addresses are the same
     * @notice Reverts if addresses are the same
     */
    function requireDifferentAddresses(
        address addr1,
        address addr2,
        string memory errorMessage
    ) internal pure {
        require(areAddressesDifferent(addr1, addr2), errorMessage);
    }

    /**
     * @dev Replacement for Solidity's `transfer`: sends `amount` wei to
     * `recipient`, forwarding all available gas and reverting on errors.
     *
     * https://eips.ethereum.org/EIPS/eip-1884[EIP1884] increases the gas cost
     * of certain opcodes, possibly making contracts go over the 2300 gas limit
     * imposed by `transfer`, making them unable to receive funds via
     * `transfer`. {sendValue} removes this limitation.
     *
     * https://diligence.consensys.net/posts/2019/09/stop-using-soliditys-transfer-now/[Learn more].
     *
     * IMPORTANT: because control is transferred to `recipient`, care must be
     * taken to not create reentrancy vulnerabilities. Consider using
     * {ReentrancyGuard} or the
     * https://solidity.readthedocs.io/en/v0.5.11/security-considerations.html#use-the-checks-effects-interactions-pattern[checks-effects-interactions pattern].
     * 
     * @param recipient The address to receive the ETH
     * @param amount The amount of wei to send
     * @notice Enhanced with additional safety checks for proxy operations
     */
    function sendValue(address payable recipient, uint256 amount) internal {
        requireNonZero(recipient, "Address: cannot send to zero address");
        require(address(this).balance >= amount, "Address: insufficient balance");

        (bool success, ) = recipient.call{value: amount}("");
        require(success, "Address: unable to send value, recipient may have reverted");
    }

    /**
     * @dev Safe ETH transfer with enhanced validation
     * @param recipient The address to receive the ETH
     * @param amount The amount of wei to send
     * @param maxGas Maximum gas to use for the transfer
     * @notice Limits gas usage to prevent griefing attacks
     */
    function sendValueWithGasLimit(
        address payable recipient,
        uint256 amount,
        uint256 maxGas
    ) internal {
        requireNonZero(recipient, "Address: cannot send to zero address");
        require(address(this).balance >= amount, "Address: insufficient balance");
        require(maxGas >= 2300, "Address: gas limit too low");

        (bool success, ) = recipient.call{value: amount, gas: maxGas}("");
        require(success, "Address: unable to send value, recipient may have reverted");
    }

    /**
     * @dev Performs a Solidity function call using a low level `call`. A
     * plain `call` is an unsafe replacement for a function call: use this
     * function instead.
     *
     * If `target` reverts with a revert reason, it is bubbled up by this
     * function (like regular Solidity function calls).
     *
     * Returns the raw returned data. To convert to the expected return value,
     * use https://solidity.readthedocs.io/en/latest/units-and-global-variables.html?highlight=abi.decode#abi-encoding-and-decoding-functions[`abi.decode`].
     *
     * Requirements:
     *
     * - `target` must be a contract.
     * - calling `target` with `data` must not revert.
     *
     * _Available since v3.1._
     * 
     * @param target The contract address to call
     * @param data The call data to send
     * @return bytes The return data from the call
     */
    function functionCall(address target, bytes memory data) internal returns (bytes memory) {
        return functionCallWithValue(target, data, 0, "Address: low-level call failed");
    }

    /**
     * @dev Same as {xref-Address-functionCall-address-bytes-}[`functionCall`], but with
     * `errorMessage` as a fallback revert reason when `target` reverts.
     *
     * _Available since v3.1._
     * 
     * @param target The contract address to call
     * @param data The call data to send
     * @param errorMessage Custom error message for failures
     * @return bytes The return data from the call
     */
    function functionCall(
        address target,
        bytes memory data,
        string memory errorMessage
    ) internal returns (bytes memory) {
        return functionCallWithValue(target, data, 0, errorMessage);
    }

    /**
     * @dev Enhanced function call with gas limit
     * @param target The contract address to call
     * @param data The call data to send
     * @param gasLimit Maximum gas to use for the call
     * @param errorMessage Custom error message for failures
     * @return bytes The return data from the call
     * @notice Prevents excessive gas consumption in external calls
     */
    function functionCallWithGasLimit(
        address target,
        bytes memory data,
        uint256 gasLimit,
        string memory errorMessage
    ) internal returns (bytes memory) {
        requireContract(target, "Address: call to non-contract");
        
        (bool success, bytes memory returndata) = target.call{gas: gasLimit}(data);
        return verifyCallResultFromTarget(target, success, returndata, errorMessage);
    }

    /**
     * @dev Same as {xref-Address-functionCall-address-bytes-}[`functionCall`],
     * but also transferring `value` wei to `target`.
     *
     * Requirements:
     *
     * - the calling contract must have an ETH balance of at least `value`.
     * - the called Solidity function must be `payable`.
     *
     * _Available since v3.1._
     */
    function functionCallWithValue(
        address target,
        bytes memory data,
        uint256 value
    ) internal returns (bytes memory) {
        return functionCallWithValue(target, data, value, "Address: low-level call with value failed");
    }

    /**
     * @dev Same as {xref-Address-functionCallWithValue-address-bytes-uint256-}[`functionCallWithValue`], but
     * with `errorMessage` as a fallback revert reason when `target` reverts.
     *
     * _Available since v3.1._
     */
    function functionCallWithValue(
        address target,
        bytes memory data,
        uint256 value,
        string memory errorMessage
    ) internal returns (bytes memory) {
        require(address(this).balance >= value, "Address: insufficient balance for call");
        (bool success, bytes memory returndata) = target.call{value: value}(data);
        return verifyCallResultFromTarget(target, success, returndata, errorMessage);
    }

    /**
     * @dev Same as {xref-Address-functionCall-address-bytes-}[`functionCall`],
     * but performing a static call.
     *
     * _Available since v3.3._
     */
    function functionStaticCall(address target, bytes memory data) internal view returns (bytes memory) {
        return functionStaticCall(target, data, "Address: low-level static call failed");
    }

    /**
     * @dev Same as {xref-Address-functionCall-address-bytes-string-}[`functionCall`],
     * but performing a static call.
     *
     * _Available since v3.3._
     */
    function functionStaticCall(
        address target,
        bytes memory data,
        string memory errorMessage
    ) internal view returns (bytes memory) {
        (bool success, bytes memory returndata) = target.staticcall(data);
        return verifyCallResultFromTarget(target, success, returndata, errorMessage);
    }

    /**
     * @dev Same as {xref-Address-functionCall-address-bytes-}[`functionCall`],
     * but performing a delegate call.
     *
     * _Available since v3.4._
     */
    function functionDelegateCall(address target, bytes memory data) internal returns (bytes memory) {
        return functionDelegateCall(target, data, "Address: low-level delegate call failed");
    }

    /**
     * @dev Same as {xref-Address-functionCall-address-bytes-string-}[`functionCall`],
     * but performing a delegate call.
     *
     * _Available since v3.4._
     */
    function functionDelegateCall(
        address target,
        bytes memory data,
        string memory errorMessage
    ) internal returns (bytes memory) {
        (bool success, bytes memory returndata) = target.delegatecall(data);
        return verifyCallResultFromTarget(target, success, returndata, errorMessage);
    }

    /**
     * @dev Tool to verify that a low level call to smart-contract was successful, and revert (either by bubbling
     * the revert reason or using the provided one) in case of unsuccessful call or if target was not a contract.
     *
     * _Available since v4.8._
     */
    function verifyCallResultFromTarget(
        address target,
        bool success,
        bytes memory returndata,
        string memory errorMessage
    ) internal view returns (bytes memory) {
        if (success) {
            if (returndata.length == 0) {
                // only check isContract if the call was successful and the return data is empty
                // otherwise we already know that it was a contract
                require(isContract(target), "Address: call to non-contract");
            }
            return returndata;
        } else {
            _revert(returndata, errorMessage);
        }
    }

    /**
     * @dev Tool to verify that a low level call was successful, and revert if it wasn't, either by bubbling the
     * revert reason or using the provided one.
     *
     * _Available since v4.3._
     */
    function verifyCallResult(
        bool success,
        bytes memory returndata,
        string memory errorMessage
    ) internal pure returns (bytes memory) {
        if (success) {
            return returndata;
        } else {
            _revert(returndata, errorMessage);
        }
    }

    function _revert(bytes memory returndata, string memory errorMessage) private pure {
        // Look for revert reason and bubble it up if present
        if (returndata.length > 0) {
            // The easiest way to bubble the revert reason is using memory via assembly
            /// @solidity memory-safe-assembly
            assembly {
                let returndata_size := mload(returndata)
                revert(add(32, returndata), returndata_size)
            }
        } else {
            revert(errorMessage);
        }
    }

    // ============ ENHANCED UTILITIES FOR PROXY OPERATIONS ============

    /**
     * @dev Validates an address for use as a proxy implementation
     * @param implementation The implementation address to validate
     * @notice Ensures the address is a valid contract for proxy usage
     */
    function validateImplementation(address implementation) internal view {
        requireNonZero(implementation, "Address: implementation cannot be zero");
        requireContract(implementation, "Address: implementation must be a contract");
    }

    /**
     * @dev Validates an address for use as a proxy admin
     * @param admin The admin address to validate
     * @notice Admin can be either EOA or contract
     */
    function validateAdmin(address admin) internal pure {
        requireNonZero(admin, "Address: admin cannot be zero");
    }

    /**
     * @dev Validates a beacon address for beacon proxy operations
     * @param beacon The beacon address to validate
     * @notice Beacon must be a contract implementing the IBeacon interface
     */
    function validateBeacon(address beacon) internal view {
        requireNonZero(beacon, "Address: beacon cannot be zero");
        requireContract(beacon, "Address: beacon must be a contract");
    }

    /**
     * @dev Safe address comparison that handles zero addresses explicitly
     * @param addr1 First address to compare
     * @param addr2 Second address to compare
     * @return bool True if addresses are equal (including both zero)
     */
    function safeEquals(address addr1, address addr2) internal pure returns (bool) {
        return addr1 == addr2;
    }

    /**
     * @dev Batch validation for multiple addresses
     * @param addresses Array of addresses to validate
     * @param mustBeContracts Array indicating if each address must be a contract
     * @param errorMessage Custom error message for failures
     * @notice Arrays must have the same length
     */
    function validateAddressBatch(
        address[] memory addresses,
        bool[] memory mustBeContracts,
        string memory errorMessage
    ) internal view {
        require(
            addresses.length == mustBeContracts.length,
            "Address: mismatched array lengths"
        );

        for (uint256 i = 0; i < addresses.length; i++) {
            validateAddress(addresses[i], mustBeContracts[i], errorMessage);
        }
    }

    /**
     * @dev Checks if an address is likely an EOA (Externally Owned Account)
     * @param account The address to check
     * @return bool True if likely an EOA, false if definitely a contract
     * @notice This is a heuristic check and should not be used for security decisions
     */
    function isLikelyEOA(address account) internal view returns (bool) {
        return !isContract(account) && account != address(0);
    }

    /**
     * @dev Get the size of code at an address
     * @param account The address to check
     * @return uint256 The size of the code in bytes
     * @notice Useful for detailed contract analysis
     */
    function getCodeSize(address account) internal view returns (uint256) {
        return account.code.length;
    }

    /**
     * @dev Get the code hash of a contract
     * @param account The address to check
     * @return bytes32 The keccak256 hash of the contract code
     * @notice Returns zero hash for EOAs or non-existent addresses
     */
    function getCodeHash(address account) internal view returns (bytes32) {
        return account.codehash;
    }
}