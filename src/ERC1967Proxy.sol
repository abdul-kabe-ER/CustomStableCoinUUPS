// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title ERC1967Proxy
/// @author Kabeer - Saylani Blockchain Bootcamp
/// @notice UUPS ke liye ERC1967 proxy, khud likha hua (OpenZeppelin nahi).
/// @dev Implementation address ERC1967 slot par store hota hai taake implementation ki
///      storage se takrao na ho. Saari calls delegatecall se implementation ko jati hain,
///      lekin storage aur balance proxy ka hi rehta hai - yahi upgrade ki bunyad hai.
contract ERC1967Proxy {
    error ERC1967Proxy__InvalidImplementation();
    error ERC1967Proxy__DelegateCallFailed();

    event Upgraded(address indexed implementation);

    // keccak256("eip1967.proxy.implementation") - 1
    bytes32 internal constant IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    /// @param _implementation Pehli implementation (V1) ka address
    /// @param data Initialize call ka encoded data, khali ho to koi call nahi
    constructor(address _implementation, bytes memory data) {
        if (_implementation == address(0)) revert ERC1967Proxy__InvalidImplementation();
        _setImplementation(_implementation);
        if (data.length > 0) {
            (bool success, bytes memory returndata) = _implementation.delegatecall(data);
            if (!success) {
                // Asal revert reason aage bhej do
                assembly {
                    revert(add(returndata, 0x20), mload(returndata))
                }
            }
        }
    }

    function _setImplementation(address newImplementation) internal {
        assembly {
            sstore(IMPLEMENTATION_SLOT, newImplementation)
        }
        emit Upgraded(newImplementation);
    }

    /// @notice Current implementation ka address (ERC1967 slot se).
    function implementation() external view returns (address impl) {
        assembly {
            impl := sload(IMPLEMENTATION_SLOT)
        }
    }

    fallback() external payable {
        address impl;
        assembly {
            impl := sload(IMPLEMENTATION_SLOT)
        }
        assembly {
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    receive() external payable {}
}
