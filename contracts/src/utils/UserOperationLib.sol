// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PackedUserOperation, UserOperation} from "../interfaces/PackedUserOperation.sol";

library UserOperationLib {
    uint256 internal constant PAYMASTER_DATA_OFFSET = 52;
    uint256 internal constant PAYMASTER_VALIDATION_GAS_OFFSET = 20;
    uint256 internal constant PAYMASTER_POSTOP_GAS_OFFSET = 36;

    bytes32 internal constant PACKED_USEROP_TYPEHASH = keccak256(
        "PackedUserOperation(address sender,uint256 nonce,bytes initCode,bytes callData,bytes32 accountGasLimits,uint256 preVerificationGas,bytes32 gasFees,bytes paymasterAndData)"
    );

    function unpackUints(bytes32 packed) internal pure returns (uint256 high128, uint256 low128) {
        high128 = uint256(packed) >> 128;
        low128 = uint128(uint256(packed));
    }

    function packUints(uint256 high128, uint256 low128) internal pure returns (bytes32) {
        return bytes32((high128 << 128) | uint128(low128));
    }

    function unpackVerificationGasLimit(PackedUserOperation calldata userOp) internal pure returns (uint256) {
        return uint256(userOp.accountGasLimits) >> 128;
    }

    function unpackCallGasLimit(PackedUserOperation calldata userOp) internal pure returns (uint256) {
        return uint128(uint256(userOp.accountGasLimits));
    }

    function unpackMaxPriorityFeePerGas(PackedUserOperation calldata userOp) internal pure returns (uint256) {
        return uint256(userOp.gasFees) >> 128;
    }

    function unpackMaxFeePerGas(PackedUserOperation calldata userOp) internal pure returns (uint256) {
        return uint128(uint256(userOp.gasFees));
    }

    function unpackPaymaster(PackedUserOperation calldata userOp) internal pure returns (address) {
        bytes calldata data = userOp.paymasterAndData;
        if (data.length < PAYMASTER_DATA_OFFSET) {
            return address(0);
        }
        return address(bytes20(data[0:20]));
    }

    function unpackPaymasterVerificationGasLimit(PackedUserOperation calldata userOp)
        internal
        pure
        returns (uint256)
    {
        bytes calldata data = userOp.paymasterAndData;
        if (data.length < PAYMASTER_DATA_OFFSET) {
            return 0;
        }
        return uint128(bytes16(data[PAYMASTER_VALIDATION_GAS_OFFSET:PAYMASTER_POSTOP_GAS_OFFSET]));
    }

    function unpackPostOpGasLimit(PackedUserOperation calldata userOp) internal pure returns (uint256) {
        bytes calldata data = userOp.paymasterAndData;
        if (data.length < PAYMASTER_DATA_OFFSET) {
            return 0;
        }
        return uint128(bytes16(data[PAYMASTER_POSTOP_GAS_OFFSET:PAYMASTER_DATA_OFFSET]));
    }

    function gasPrice(PackedUserOperation calldata userOp) internal view returns (uint256) {
        unchecked {
            uint256 maxFeePerGas = unpackMaxFeePerGas(userOp);
            uint256 maxPriorityFeePerGas = unpackMaxPriorityFeePerGas(userOp);
            if (maxFeePerGas == maxPriorityFeePerGas) {
                return maxFeePerGas;
            }
            uint256 candidate = block.basefee + maxPriorityFeePerGas;
            return candidate < maxFeePerGas ? candidate : maxFeePerGas;
        }
    }

    function hash(PackedUserOperation calldata userOp) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                userOp.sender,
                userOp.nonce,
                keccak256(userOp.initCode),
                keccak256(userOp.callData),
                userOp.accountGasLimits,
                userOp.preVerificationGas,
                userOp.gasFees,
                keccak256(userOp.paymasterAndData)
            )
        );
    }

    function pack(UserOperation memory op) internal pure returns (PackedUserOperation memory packed) {
        packed.sender = op.sender;
        packed.nonce = op.nonce;
        packed.initCode = op.initCode;
        packed.callData = op.callData;
        packed.accountGasLimits = packUints(op.verificationGasLimit, op.callGasLimit);
        packed.preVerificationGas = op.preVerificationGas;
        packed.gasFees = packUints(op.maxPriorityFeePerGas, op.maxFeePerGas);
        packed.paymasterAndData = op.paymasterAndData;
        packed.signature = op.signature;
    }

    function unpack(PackedUserOperation calldata packed) internal pure returns (UserOperation memory op) {
        op.sender = packed.sender;
        op.nonce = packed.nonce;
        op.initCode = packed.initCode;
        op.callData = packed.callData;
        op.callGasLimit = unpackCallGasLimit(packed);
        op.verificationGasLimit = unpackVerificationGasLimit(packed);
        op.preVerificationGas = packed.preVerificationGas;
        op.maxFeePerGas = unpackMaxFeePerGas(packed);
        op.maxPriorityFeePerGas = unpackMaxPriorityFeePerGas(packed);
        op.paymasterAndData = packed.paymasterAndData;
        op.signature = packed.signature;
    }
}
