// SPDX-License-Identifier: MIT
pragma solidity >=0.8.0;

import {Vm} from "./Vm.sol";

/// @dev Minimal Foundry test base so the suite compiles without installing forge-std.
abstract contract Test {
    Vm public constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function assertTrue(bool value) internal pure {
        require(value, "assertTrue failed");
    }

    function assertFalse(bool value) internal pure {
        require(!value, "assertFalse failed");
    }

    function assertEq(uint256 left, uint256 right) internal pure {
        require(left == right, "assertEq(uint256) failed");
    }

    function assertEq(int256 left, int256 right) internal pure {
        require(left == right, "assertEq(int256) failed");
    }

    function assertEq(address left, address right) internal pure {
        require(left == right, "assertEq(address) failed");
    }

    function assertEq(bytes32 left, bytes32 right) internal pure {
        require(left == right, "assertEq(bytes32) failed");
    }

    function assertEq(bool left, bool right) internal pure {
        require(left == right, "assertEq(bool) failed");
    }

    function assertEq(bytes memory left, bytes memory right) internal pure {
        require(keccak256(left) == keccak256(right), "assertEq(bytes) failed");
    }

    function assertEq(string memory left, string memory right) internal pure {
        require(keccak256(bytes(left)) == keccak256(bytes(right)), "assertEq(string) failed");
    }

    function assertNotEq(address left, address right) internal pure {
        require(left != right, "assertNotEq(address) failed");
    }

    function assertNotEq(bytes32 left, bytes32 right) internal pure {
        require(left != right, "assertNotEq(bytes32) failed");
    }

    function assertGt(uint256 left, uint256 right) internal pure {
        require(left > right, "assertGt failed");
    }

    function assertGe(uint256 left, uint256 right) internal pure {
        require(left >= right, "assertGe failed");
    }

    function assertLt(uint256 left, uint256 right) internal pure {
        require(left < right, "assertLt failed");
    }

    function assertLe(uint256 left, uint256 right) internal pure {
        require(left <= right, "assertLe failed");
    }

    function fail() internal pure {
        revert("fail()");
    }

    function fail(string memory reason) internal pure {
        revert(reason);
    }
}
