// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PackedUserOperation} from "./PackedUserOperation.sol";

/**
 * Optional signature aggregator. This wallet ships without a production aggregator,
 * but the EntryPoint keeps the interface so aggregated flows can be added later.
 */
interface IAggregator {
    function validateSignatures(PackedUserOperation[] calldata userOps, bytes calldata signature) external view;

    function validateUserOpSignature(PackedUserOperation calldata userOp)
        external
        view
        returns (bytes memory sigForUserOp);

    function aggregateSignatures(PackedUserOperation[] calldata userOps) external view returns (bytes memory aggregatedSignature);
}
