// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PackedUserOperation} from "./PackedUserOperation.sol";

interface IAccount {
    /**
     * Validate a UserOperation signature and pay the missing prefund to the EntryPoint.
     * @return validationData packed as (authorizer, validUntil, validAfter).
     *         authorizer = 0 means success, 1 means signature failure.
     */
    function validateUserOp(
        PackedUserOperation calldata userOp,
        bytes32 userOpHash,
        uint256 missingAccountFunds
    ) external returns (uint256 validationData);
}
