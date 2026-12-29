// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {PackedUserOperation} from "../src/interfaces/PackedUserOperation.sol";
import {UserOperationLib} from "../src/utils/UserOperationLib.sol";
import {EntryPoint} from "../src/core/EntryPoint.sol";
import {SimpleAccountFactory} from "../src/accounts/SimpleAccountFactory.sol";
import {SimpleAccount} from "../src/accounts/SimpleAccount.sol";
import {ECDSA} from "../src/utils/ECDSA.sol";

abstract contract UserOpHelper is Test {
    function packAccountGasLimits(uint256 verificationGasLimit, uint256 callGasLimit)
        internal
        pure
        returns (bytes32)
    {
        return UserOperationLib.packUints(verificationGasLimit, callGasLimit);
    }

    function packGasFees(uint256 maxPriorityFeePerGas, uint256 maxFeePerGas) internal pure returns (bytes32) {
        return UserOperationLib.packUints(maxPriorityFeePerGas, maxFeePerGas);
    }

    function signUserOp(EntryPoint entryPoint, PackedUserOperation memory op, uint256 privateKey)
        internal
        view
        returns (PackedUserOperation memory)
    {
        bytes32 userOpHash = entryPoint.getUserOpHash(op);
        bytes32 digest = ECDSA.toEthSignedMessageHash(userOpHash);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        op.signature = abi.encodePacked(r, s, v);
        return op;
    }

    function defaultOp(address sender) internal pure returns (PackedUserOperation memory op) {
        op.sender = sender;
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = UserOperationLib.packUints(500_000, 300_000);
        op.preVerificationGas = 50_000;
        op.gasFees = UserOperationLib.packUints(1 gwei, 2 gwei);
        op.paymasterAndData = "";
        op.signature = "";
    }

    function initCodeFor(SimpleAccountFactory factory, address owner, uint256 salt)
        internal
        pure
        returns (bytes memory)
    {
        return abi.encodePacked(address(factory), abi.encodeCall(SimpleAccountFactory.createAccount, (owner, salt)));
    }

    function executeCallData(address dest, uint256 value, bytes memory data) internal pure returns (bytes memory) {
        return abi.encodeCall(SimpleAccount.execute, (dest, value, data));
    }
}
