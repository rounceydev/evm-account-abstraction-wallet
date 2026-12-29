// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract TestCounter {
    mapping(address => uint256) public counters;
    uint256 public total;

    event Counted(address indexed sender, uint256 value);

    function count() external {
        counters[msg.sender] += 1;
        total += 1;
        emit Counted(msg.sender, counters[msg.sender]);
    }

    function justemit() external {
        emit Counted(msg.sender, counters[msg.sender]);
    }

    function gasWaster(uint256 iterations) external {
        uint256 x;
        for (uint256 i = 0; i < iterations; i++) {
            x += i;
        }
        counters[msg.sender] = x;
    }

    function revertWithMessage() external pure {
        revert("counter: forced revert");
    }
}
