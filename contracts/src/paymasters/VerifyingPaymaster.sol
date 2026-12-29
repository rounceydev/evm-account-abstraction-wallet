// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {BasePaymaster} from "../core/BasePaymaster.sol";
import {IEntryPoint} from "../interfaces/IEntryPoint.sol";
import {PackedUserOperation} from "../interfaces/PackedUserOperation.sol";
import {UserOperationLib} from "../utils/UserOperationLib.sol";
import {ECDSA} from "../utils/ECDSA.sol";
import {Helpers} from "../utils/Helpers.sol";

/**
 * Off-chain verifying paymaster for gasless UX.
 *
 * A trusted signer authorizes sponsorship by signing:
 *   keccak256(userOp fields excluding signature, validUntil, validAfter, chainId, paymaster)
 *
 * paymasterAndData:
 *   paymaster (20) || verificationGas (16) || postOpGas (16)
 *   || validUntil (6) || validAfter (6) || signature (65)
 */
contract VerifyingPaymaster is BasePaymaster {
    using UserOperationLib for PackedUserOperation;

    error InvalidPaymasterData();
    error InvalidSignatureLength();

    address public verifyingSigner;

    event VerifyingSignerChanged(address indexed previousSigner, address indexed newSigner);

    constructor(IEntryPoint _entryPoint, address _owner, address _verifyingSigner)
        BasePaymaster(_entryPoint, _owner)
    {
        if (_verifyingSigner == address(0)) {
            revert ZeroAddress();
        }
        verifyingSigner = _verifyingSigner;
    }

    function setVerifyingSigner(address newSigner) external onlyOwner {
        if (newSigner == address(0)) {
            revert ZeroAddress();
        }
        emit VerifyingSignerChanged(verifyingSigner, newSigner);
        verifyingSigner = newSigner;
    }

    function getHash(PackedUserOperation calldata userOp, uint48 validUntil, uint48 validAfter)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(
                userOp.sender,
                userOp.nonce,
                keccak256(userOp.initCode),
                keccak256(userOp.callData),
                userOp.accountGasLimits,
                userOp.preVerificationGas,
                userOp.gasFees,
                keccak256(userOp.paymasterAndData[:UserOperationLib.PAYMASTER_DATA_OFFSET]),
                block.chainid,
                address(this),
                validUntil,
                validAfter
            )
        );
    }

    function _validatePaymasterUserOp(PackedUserOperation calldata userOp, bytes32, uint256)
        internal
        view
        override
        returns (bytes memory context, uint256 validationData)
    {
        (uint48 validUntil, uint48 validAfter, bytes calldata signature) = _parsePaymasterAndData(userOp.paymasterAndData);
        bytes32 hash = ECDSA.toEthSignedMessageHash(getHash(userOp, validUntil, validAfter));
        (address recovered, bool ok) = ECDSA.tryRecover(hash, signature);
        bool sigFailed = !ok || recovered != verifyingSigner;
        validationData = Helpers.packValidationData(sigFailed, validUntil, validAfter);
        context = "";
    }

    function _parsePaymasterAndData(bytes calldata paymasterAndData)
        internal
        pure
        returns (uint48 validUntil, uint48 validAfter, bytes calldata signature)
    {
        if (paymasterAndData.length < UserOperationLib.PAYMASTER_DATA_OFFSET + 12) {
            revert InvalidPaymasterData();
        }
        validUntil = uint48(bytes6(paymasterAndData[52:58]));
        validAfter = uint48(bytes6(paymasterAndData[58:64]));
        signature = paymasterAndData[64:];
        if (signature.length != 65) {
            revert InvalidSignatureLength();
        }
    }
}
