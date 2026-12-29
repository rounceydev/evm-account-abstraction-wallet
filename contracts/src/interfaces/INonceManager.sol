// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface INonceManager {
    /**
     * Return the next nonce for a sender and 192-bit nonce key.
     * The upper 192 bits of a UserOperation nonce are the key; the lower 64 bits are the sequence.
     */
    function getNonce(address sender, uint192 key) external view returns (uint256 nonce);

    function incrementNonce(uint192 key) external;
}
