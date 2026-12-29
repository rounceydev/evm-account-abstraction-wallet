// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library Exec {
    function call(address target, uint256 value, bytes memory data) internal returns (bool success, bytes memory result) {
        assembly {
            success := call(gas(), target, value, add(data, 32), mload(data), 0, 0)
            let size := returndatasize()
            result := mload(0x40)
            mstore(0x40, add(result, add(size, 32)))
            mstore(result, size)
            returndatacopy(add(result, 32), 0, size)
        }
    }

    function delegateCall(address target, bytes memory data) internal returns (bool success, bytes memory result) {
        assembly {
            success := delegatecall(gas(), target, add(data, 32), mload(data), 0, 0)
            let size := returndatasize()
            result := mload(0x40)
            mstore(0x40, add(result, add(size, 32)))
            mstore(result, size)
            returndatacopy(add(result, 32), 0, size)
        }
    }

    function getReturnData() internal pure returns (bytes memory result) {
        assembly {
            let size := returndatasize()
            result := mload(0x40)
            mstore(0x40, add(result, add(size, 32)))
            mstore(result, size)
            returndatacopy(add(result, 32), 0, size)
        }
    }

    function revertWith(bytes memory result) internal pure {
        assembly {
            revert(add(result, 32), mload(result))
        }
    }

    function callAndRevert(address target, uint256 value, bytes memory data) internal {
        (bool success, bytes memory result) = call(target, value, data);
        if (!success) {
            revertWith(result);
        }
    }
}
