// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * Minimal ERC-1967 proxy. The implementation address lives in the standard slot:
 * bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1)
 */
contract ERC1967Proxy {
    error ERC1967InvalidImplementation(address implementation);
    error ERC1967InitializationFailed();

    bytes32 private constant IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    constructor(address implementation, bytes memory data) payable {
        if (implementation.code.length == 0) {
            revert ERC1967InvalidImplementation(implementation);
        }
        assembly {
            sstore(IMPLEMENTATION_SLOT, implementation)
        }
        if (data.length > 0) {
            (bool success, bytes memory returndata) = implementation.delegatecall(data);
            if (!success) {
                if (returndata.length > 0) {
                    assembly {
                        revert(add(returndata, 32), mload(returndata))
                    }
                }
                revert ERC1967InitializationFailed();
            }
        }
    }

    fallback() external payable {
        _delegate();
    }

    receive() external payable {
        _delegate();
    }

    function _delegate() private {
        assembly {
            let implementation := sload(IMPLEMENTATION_SLOT)
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), implementation, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }
}
