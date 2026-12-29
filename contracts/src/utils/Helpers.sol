// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

library Helpers {
    uint256 internal constant SIG_VALIDATION_FAILED = 1;

    function packValidationData(address aggregator, uint48 validUntil, uint48 validAfter)
        internal
        pure
        returns (uint256)
    {
        return uint160(aggregator) | (uint256(validUntil) << 160) | (uint256(validAfter) << 208);
    }

    function packValidationData(bool sigFailed, uint48 validUntil, uint48 validAfter)
        internal
        pure
        returns (uint256)
    {
        return (sigFailed ? SIG_VALIDATION_FAILED : 0) | (uint256(validUntil) << 160) | (uint256(validAfter) << 208);
    }

    function parseValidationData(uint256 validationData)
        internal
        pure
        returns (address aggregator, uint48 validUntil, uint48 validAfter)
    {
        aggregator = address(uint160(validationData));
        validUntil = uint48(validationData >> 160);
        validAfter = uint48(validationData >> 208);
        if (validUntil == 0) {
            validUntil = type(uint48).max;
        }
    }

    function intersectValidationData(uint256 accountValidationData, uint256 paymasterValidationData)
        internal
        pure
        returns (address aggregator, uint48 validAfter, uint48 validUntil)
    {
        (address aggregatorA, uint48 untilA, uint48 afterA) = parseValidationData(accountValidationData);
        (address aggregatorP, uint48 untilP, uint48 afterP) = parseValidationData(paymasterValidationData);

        if (aggregatorA == address(1) || aggregatorP == address(1)) {
            aggregator = address(1);
        } else {
            aggregator = aggregatorA;
        }
        validAfter = afterA > afterP ? afterA : afterP;
        validUntil = untilA < untilP ? untilA : untilP;
    }

    function min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }
}
