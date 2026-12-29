// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {INonceManager} from "../interfaces/INonceManager.sol";

abstract contract NonceManager is INonceManager {
    error InvalidNonce();

    /// sender => nonce key => sequence
    mapping(address => mapping(uint192 => uint256)) public nonceSequenceNumber;

    function getNonce(address sender, uint192 key) public view override returns (uint256) {
        return (uint256(key) << 64) | nonceSequenceNumber[sender][key];
    }

    function incrementNonce(uint192 key) external override {
        nonceSequenceNumber[msg.sender][key]++;
    }

    function _validateAndIncrementNonce(address sender, uint256 nonce) internal {
        uint192 key = uint192(nonce >> 64);
        uint64 seq = uint64(nonce);
        uint256 current = nonceSequenceNumber[sender][key];
        if (seq != current) {
            revert InvalidNonce();
        }
        nonceSequenceNumber[sender][key] = current + 1;
    }
}
