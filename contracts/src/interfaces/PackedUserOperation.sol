// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * Packed UserOperation used by EntryPoint v0.7.
 *
 * accountGasLimits packs verificationGasLimit in the high 128 bits and callGasLimit in the low 128 bits.
 * gasFees packs maxPriorityFeePerGas in the high 128 bits and maxFeePerGas in the low 128 bits.
 *
 * paymasterAndData layout when a paymaster is used:
 *   paymaster address (20) || verificationGasLimit (16) || postOpGasLimit (16) || paymasterData
 */
struct PackedUserOperation {
    address sender;
    uint256 nonce;
    bytes initCode;
    bytes callData;
    bytes32 accountGasLimits;
    uint256 preVerificationGas;
    bytes32 gasFees;
    bytes paymasterAndData;
    bytes signature;
}

/**
 * Unpacked UserOperation used by JSON-RPC bundler APIs.
 */
struct UserOperation {
    address sender;
    uint256 nonce;
    bytes initCode;
    bytes callData;
    uint256 callGasLimit;
    uint256 verificationGasLimit;
    uint256 preVerificationGas;
    uint256 maxFeePerGas;
    uint256 maxPriorityFeePerGas;
    bytes paymasterAndData;
    bytes signature;
}
