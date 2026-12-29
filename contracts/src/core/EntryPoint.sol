// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IEntryPoint} from "../interfaces/IEntryPoint.sol";
import {IAccount} from "../interfaces/IAccount.sol";
import {IPaymaster} from "../interfaces/IPaymaster.sol";
import {PackedUserOperation} from "../interfaces/PackedUserOperation.sol";
import {StakeManager} from "./StakeManager.sol";
import {NonceManager} from "./NonceManager.sol";
import {SenderCreator} from "./SenderCreator.sol";
import {UserOperationLib} from "../utils/UserOperationLib.sol";
import {Helpers} from "../utils/Helpers.sol";

/**
 * ERC-4337 EntryPoint (v0.7 packed UserOperations).
 *
 * Bundlers submit UserOperations here. The EntryPoint:
 *  1. deploys the sender account when initCode is present
 *  2. validates the account (and optional paymaster)
 *  3. executes callData
 *  4. settles gas from the account deposit or paymaster deposit
 */
contract EntryPoint is IEntryPoint, StakeManager, NonceManager {
    using UserOperationLib for PackedUserOperation;

    SenderCreator public immutable senderCreator;

    uint256 private constant INNER_GAS_OVERHEAD = 10_000;
    uint256 private constant SIG_VALIDATION_FAILED = 1;
    uint256 private constant PAYMASTER_DATA_OFFSET = 52;

    struct UserOpInfo {
        bytes32 userOpHash;
        uint256 prefund;
        uint256 preOpGas;
        address payer;
        address paymaster;
        bytes context;
        uint48 validAfter;
        uint48 validUntil;
    }

    error AggregatorUnsupported();

    constructor() {
        senderCreator = new SenderCreator();
    }

    function getPackedUserOpTypeHash() external pure override returns (bytes32) {
        return UserOperationLib.PACKED_USEROP_TYPEHASH;
    }

    function getUserOpHash(PackedUserOperation calldata userOp) public view override returns (bytes32) {
        return keccak256(abi.encode(userOp.hash(), address(this), block.chainid));
    }

    function getSenderAddress(bytes calldata initCode) external override {
        address sender = senderCreator.createSender(initCode);
        revert SenderAddressResult(sender);
    }

    function delegateAndRevert(address target, bytes calldata data) external override {
        (bool success, bytes memory returndata) = target.delegatecall(data);
        assembly {
            switch success
            case 0 { revert(add(returndata, 32), mload(returndata)) }
            default { return(add(returndata, 32), mload(returndata)) }
        }
    }

    function handleOps(PackedUserOperation[] calldata ops, address payable beneficiary) external override {
        uint256 opslen = ops.length;
        UserOpInfo[] memory opInfos = new UserOpInfo[](opslen);

        unchecked {
            for (uint256 i = 0; i < opslen; i++) {
                _validatePrepayment(i, ops[i], opInfos[i]);
            }

            uint256 collected = 0;
            emit BeforeExecution();

            for (uint256 i = 0; i < opslen; i++) {
                collected += _executeUserOp(i, ops[i], opInfos[i]);
            }

            _compensate(beneficiary, collected);
        }
    }

    function handleAggregatedOps(UserOpsPerAggregator[] calldata, address payable) external pure override {
        revert AggregatorUnsupported();
    }

    function _validatePrepayment(uint256 opIndex, PackedUserOperation calldata userOp, UserOpInfo memory opInfo)
        internal
    {
        uint256 preGas = gasleft();
        opInfo.userOpHash = getUserOpHash(userOp);
        opInfo.preOpGas = preGas;

        _createSenderIfNeeded(opIndex, userOp);
        _consumeNonce(opIndex, userOp.sender, userOp.nonce);

        uint256 verificationGasLimit = userOp.unpackVerificationGasLimit();
        uint256 callGasLimit = userOp.unpackCallGasLimit();
        uint256 paymasterVerificationGasLimit = userOp.unpackPaymasterVerificationGasLimit();
        uint256 postOpGasLimit = userOp.unpackPostOpGasLimit();
        uint256 maxFeePerGas = userOp.unpackMaxFeePerGas();

        if (verificationGasLimit < 20_000) {
            revert FailedOp(opIndex, "AA23 verification gas too low");
        }
        if (maxFeePerGas < userOp.unpackMaxPriorityFeePerGas()) {
            revert FailedOp(opIndex, "AA34 fee too low");
        }

        address paymaster = userOp.unpackPaymaster();
        opInfo.paymaster = paymaster;

        if (userOp.paymasterAndData.length != 0 && userOp.paymasterAndData.length < PAYMASTER_DATA_OFFSET) {
            revert FailedOp(opIndex, "AA93 invalid paymasterAndData");
        }

        uint256 requiredGas = verificationGasLimit + callGasLimit + paymasterVerificationGasLimit + postOpGasLimit
            + userOp.preVerificationGas;
        uint256 requiredPrefund = requiredGas * maxFeePerGas;
        opInfo.prefund = requiredPrefund;

        uint256 missingAccountFunds = 0;
        address payer;
        if (paymaster == address(0)) {
            payer = userOp.sender;
            uint256 bal = deposits[payer].deposit;
            if (requiredPrefund > bal) {
                missingAccountFunds = requiredPrefund - bal;
            }
        } else {
            payer = paymaster;
            if (deposits[paymaster].deposit < requiredPrefund) {
                revert FailedOp(opIndex, "AA31 paymaster deposit too low");
            }
        }
        opInfo.payer = payer;

        uint256 validationData = _callValidateUserOp(opIndex, userOp, opInfo.userOpHash, missingAccountFunds, verificationGasLimit);

        uint256 paymasterValidationData = 0;
        if (paymaster != address(0)) {
            (opInfo.context, paymasterValidationData) = _callValidatePaymaster(
                opIndex, userOp, opInfo.userOpHash, requiredPrefund, paymaster, paymasterVerificationGasLimit
            );
        }

        (address aggregator, uint48 validAfter, uint48 validUntil) =
            Helpers.intersectValidationData(validationData, paymasterValidationData);

        if (aggregator == address(uint160(SIG_VALIDATION_FAILED))) {
            revert FailedOp(opIndex, "AA24 signature error");
        }
        if (aggregator != address(0)) {
            revert FailedOp(opIndex, "AA24 unsupported aggregator");
        }
        if (validAfter > block.timestamp) {
            revert FailedOp(opIndex, "AA22 expired or not due");
        }
        if (validUntil != 0 && validUntil < block.timestamp) {
            revert FailedOp(opIndex, "AA22 expired or not due");
        }

        opInfo.validAfter = validAfter;
        opInfo.validUntil = validUntil;

        if (paymaster == address(0) && deposits[userOp.sender].deposit < requiredPrefund) {
            revert FailedOp(opIndex, "AA21 didn't pay prefund");
        }

        _decrementDeposit(payer, requiredPrefund);

        // Keep unused preGas so later accounting includes validation cost.
        preGas;
    }

    function _consumeNonce(uint256 opIndex, address sender, uint256 nonce) internal {
        uint192 key = uint192(nonce >> 64);
        uint64 seq = uint64(nonce);
        uint256 current = nonceSequenceNumber[sender][key];
        if (seq != current) {
            revert FailedOp(opIndex, "AA25 invalid account nonce");
        }
        nonceSequenceNumber[sender][key] = current + 1;
    }

    function _createSenderIfNeeded(uint256 opIndex, PackedUserOperation calldata userOp) internal {
        if (userOp.initCode.length != 0) {
            if (userOp.sender.code.length != 0) {
                revert FailedOp(opIndex, "AA10 sender already constructed");
            }
            address factory = address(bytes20(userOp.initCode[0:20]));
            try senderCreator.createSender(userOp.initCode) returns (address created) {
                if (userOp.sender.code.length == 0) {
                    revert FailedOp(opIndex, "AA15 initCode must create sender");
                }
                emit AccountDeployed(getUserOpHash(userOp), userOp.sender, factory, userOp.unpackPaymaster());
                created;
            } catch (bytes memory reason) {
                revert FailedOpWithRevert(opIndex, "AA13 initCode failed or OOG", reason);
            }
        } else if (userOp.sender.code.length == 0) {
            revert FailedOp(opIndex, "AA20 account not deployed");
        }
    }

    function _callValidateUserOp(
        uint256 opIndex,
        PackedUserOperation calldata userOp,
        bytes32 userOpHash,
        uint256 missingAccountFunds,
        uint256 verificationGasLimit
    ) internal returns (uint256 validationData) {
        try IAccount(userOp.sender).validateUserOp{gas: verificationGasLimit}(userOp, userOpHash, missingAccountFunds)
        returns (uint256 data) {
            validationData = data;
        } catch (bytes memory reason) {
            revert FailedOpWithRevert(opIndex, "AA23 reverted", reason);
        }
    }

    function _callValidatePaymaster(
        uint256 opIndex,
        PackedUserOperation calldata userOp,
        bytes32 userOpHash,
        uint256 requiredPrefund,
        address paymaster,
        uint256 paymasterVerificationGasLimit
    ) internal returns (bytes memory context, uint256 validationData) {
        if (paymaster.code.length == 0) {
            revert FailedOp(opIndex, "AA30 paymaster not deployed");
        }
        try IPaymaster(paymaster).validatePaymasterUserOp{gas: paymasterVerificationGasLimit}(
            userOp, userOpHash, requiredPrefund
        ) returns (bytes memory ctx, uint256 data) {
            context = ctx;
            validationData = data;
        } catch (bytes memory reason) {
            revert FailedOpWithRevert(opIndex, "AA33 reverted", reason);
        }
    }

    function _executeUserOp(uint256 opIndex, PackedUserOperation calldata userOp, UserOpInfo memory opInfo)
        internal
        returns (uint256 collected)
    {
        uint256 preGas = gasleft();
        uint256 callGasLimit = userOp.unpackCallGasLimit();
        uint256 gasPrice = userOp.gasPrice();

        bool success;
        bytes memory result;
        if (userOp.callData.length > 0) {
            (success, result) = userOp.sender.call{gas: callGasLimit}(userOp.callData);
        } else {
            success = true;
        }

        IPaymaster.PostOpMode mode = success ? IPaymaster.PostOpMode.opSucceeded : IPaymaster.PostOpMode.opReverted;
        if (!success) {
            emit UserOperationRevertReason(opInfo.userOpHash, userOp.sender, userOp.nonce, result);
        }

        if (opInfo.paymaster != address(0) && (opInfo.context.length > 0 || userOp.unpackPostOpGasLimit() > 0)) {
            uint256 actualGasBeforePost = opInfo.preOpGas - gasleft() + userOp.preVerificationGas;
            uint256 actualGasCostBeforePost = actualGasBeforePost * gasPrice;
            try IPaymaster(opInfo.paymaster).postOp{gas: userOp.unpackPostOpGasLimit()}(
                mode, opInfo.context, actualGasCostBeforePost, gasPrice
            ) {} catch (bytes memory reason) {
                revert FailedOpWithRevert(opIndex, "AA50 postOp reverted", reason);
            }
        }

        uint256 actualGas = opInfo.preOpGas - gasleft() + userOp.preVerificationGas + INNER_GAS_OVERHEAD;
        uint256 actualGasCost = actualGas * gasPrice;
        if (actualGasCost > opInfo.prefund) {
            actualGasCost = opInfo.prefund;
        }

        uint256 refund = opInfo.prefund - actualGasCost;
        if (refund > 0) {
            _incrementDeposit(opInfo.payer, refund);
        }

        emit UserOperationEvent(
            opInfo.userOpHash, userOp.sender, opInfo.paymaster, userOp.nonce, success, actualGasCost, actualGas
        );

        preGas;
        return actualGasCost;
    }

    function _compensate(address payable beneficiary, uint256 amount) internal {
        if (amount == 0) {
            return;
        }
        address payable recipient = beneficiary == address(0) ? payable(msg.sender) : beneficiary;
        (bool success,) = recipient.call{value: amount}("");
        require(success, "compensation failed");
    }

    function depositTo(address account) public payable override {
        StakeManager.depositTo(account);
    }

    receive() external payable override {
        depositTo(msg.sender);
    }
}
