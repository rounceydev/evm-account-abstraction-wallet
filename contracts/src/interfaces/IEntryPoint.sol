// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PackedUserOperation} from "./PackedUserOperation.sol";
import {IStakeManager} from "./IStakeManager.sol";
import {INonceManager} from "./INonceManager.sol";
import {IAccount} from "./IAccount.sol";
import {IPaymaster} from "./IPaymaster.sol";

interface IEntryPoint is IStakeManager, INonceManager {
    error FailedOp(uint256 opIndex, string reason);
    error FailedOpWithRevert(uint256 opIndex, string reason, bytes inner);
    error SignatureValidationFailed(address aggregator);
    error SenderAddressResult(address sender);
    error ExecutionResult(
        uint256 preOpGas,
        uint256 paid,
        uint48 validAfter,
        uint48 validUntil,
        bool targetSuccess,
        bytes targetResult
    );

    event UserOperationEvent(
        bytes32 indexed userOpHash,
        address indexed sender,
        address indexed paymaster,
        uint256 nonce,
        bool success,
        uint256 actualGasCost,
        uint256 actualGasUsed
    );
    event UserOperationRevertReason(
        bytes32 indexed userOpHash,
        address indexed sender,
        uint256 nonce,
        bytes revertReason
    );
    event AccountDeployed(
        bytes32 indexed userOpHash,
        address indexed sender,
        address factory,
        address paymaster
    );
    event BeforeExecution();
    event SignatureAggregatorChanged(address indexed aggregator);

    struct UserOpsPerAggregator {
        PackedUserOperation[] userOps;
        address aggregator;
        bytes signature;
    }

    function handleOps(PackedUserOperation[] calldata ops, address payable beneficiary) external;

    function handleAggregatedOps(UserOpsPerAggregator[] calldata opsPerAggregator, address payable beneficiary)
        external;

    function getUserOpHash(PackedUserOperation calldata userOp) external view returns (bytes32);

    function getSenderAddress(bytes calldata initCode) external;

    function delegateAndRevert(address target, bytes calldata data) external;

    function getPackedUserOpTypeHash() external pure returns (bytes32);
}
