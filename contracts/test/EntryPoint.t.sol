// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {EntryPoint} from "../src/core/EntryPoint.sol";
import {UserOperationLib} from "../src/utils/UserOperationLib.sol";
import {PackedUserOperation} from "../src/interfaces/PackedUserOperation.sol";

contract EntryPointTest is Test {
    EntryPoint internal entryPoint;

    function setUp() public {
        entryPoint = new EntryPoint();
        vm.deal(address(this), 10 ether);
    }

    function test_depositAndWithdraw() public {
        entryPoint.depositTo{value: 1 ether}(address(this));
        assertEq(entryPoint.balanceOf(address(this)), 1 ether);

        uint256 beforeBal = address(this).balance;
        entryPoint.withdrawTo(payable(address(this)), 0.4 ether);
        assertEq(entryPoint.balanceOf(address(this)), 0.6 ether);
        assertEq(address(this).balance, beforeBal + 0.4 ether);
    }

    function test_stakeLifecycle() public {
        entryPoint.addStake{value: 1 ether}(2);
        assertTrue(entryPoint.getDepositInfo(address(this)).staked);

        entryPoint.unlockStake();
        vm.expectRevert();
        entryPoint.withdrawStake(payable(address(this)));

        vm.warp(block.timestamp + 3);
        entryPoint.withdrawStake(payable(address(this)));
        assertEq(entryPoint.getDepositInfo(address(this)).stake, 0);
    }

    function test_userOpHashDependsOnChainAndEntryPoint() public {
        PackedUserOperation memory op;
        op.sender = address(0x1234);
        op.accountGasLimits = UserOperationLib.packUints(100_000, 100_000);
        op.gasFees = UserOperationLib.packUints(1, 1);
        bytes32 hashA = entryPoint.getUserOpHash(op);
        vm.chainId(1);
        bytes32 hashB = entryPoint.getUserOpHash(op);
        assertNotEq(hashA, hashB);
    }

    function test_getNonceStartsAtZero() public view {
        assertEq(entryPoint.getNonce(address(0x1234), 0), 0);
    }

    receive() external payable {}
}
