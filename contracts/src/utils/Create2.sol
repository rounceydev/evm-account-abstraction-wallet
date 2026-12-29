// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library Create2 {
    error Create2Failed();
    error Create2EmptyBytecode();

    function deploy(uint256 amount, bytes32 salt, bytes memory bytecode) internal returns (address addr) {
        if (bytecode.length == 0) {
            revert Create2EmptyBytecode();
        }
        assembly {
            addr := create2(amount, add(bytecode, 32), mload(bytecode), salt)
        }
        if (addr == address(0)) {
            revert Create2Failed();
        }
    }

    function computeAddress(bytes32 salt, bytes32 bytecodeHash) internal view returns (address) {
        return computeAddress(salt, bytecodeHash, address(this));
    }

    function computeAddress(bytes32 salt, bytes32 bytecodeHash, address deployer) internal pure returns (address addr) {
        assembly {
            let ptr := mload(0x40)
            mstore(add(ptr, 0x40), bytecodeHash)
            mstore(add(ptr, 0x20), salt)
            mstore(ptr, deployer)
            let start := add(ptr, 0x0b)
            mstore8(start, 0xff)
            addr := keccak256(start, 85)
        }
    }
}
