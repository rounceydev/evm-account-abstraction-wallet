// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface ISenderCreator {
    function createSender(bytes calldata initCode) external returns (address sender);
}
