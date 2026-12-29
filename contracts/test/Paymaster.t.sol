// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {UserOpHelper} from "./UserOpHelper.sol";
import {EntryPoint} from "../src/core/EntryPoint.sol";
import {SimpleAccountFactory} from "../src/accounts/SimpleAccountFactory.sol";
import {VerifyingPaymaster} from "../src/paymasters/VerifyingPaymaster.sol";
import {PackedUserOperation} from "../src/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "../src/interfaces/IEntryPoint.sol";
import {TestCounter} from "../src/mocks/TestCounter.sol";
import {ECDSA} from "../src/utils/ECDSA.sol";
import {UserOperationLib} from "../src/utils/UserOperationLib.sol";

contract PaymasterTest is UserOpHelper {
    EntryPoint internal entryPoint;
    SimpleAccountFactory internal factory;
    VerifyingPaymaster internal paymaster;
    TestCounter internal counter;

    uint256 internal ownerKey = 0xA11CE;
    uint256 internal signerKey = 0x51A9E;
    address internal owner;
    address internal signer;
    address internal beneficiary = address(0xBEEF);

    function setUp() public {
        owner = vm.addr(ownerKey);
        signer = vm.addr(signerKey);
        entryPoint = new EntryPoint();
        factory = new SimpleAccountFactory(IEntryPoint(address(entryPoint)));
        paymaster = new VerifyingPaymaster(IEntryPoint(address(entryPoint)), address(this), signer);
        counter = new TestCounter();
        vm.deal(address(this), 50 ether);
        paymaster.deposit{value: 20 ether}();
        vm.fee(1 gwei);
    }

    function test_paymasterSponsorsOpForAccountWithZeroEth() public {
        address sender = factory.getAddress(owner, 0);
        assertEq(sender.balance, 0);

        PackedUserOperation memory op = defaultOp(sender);
        op.initCode = initCodeFor(factory, owner, 0);
        op.callData = executeCallData(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        op.paymasterAndData = _signedPaymasterData(op, uint48(block.timestamp + 1 hours), 0);
        op = signUserOp(entryPoint, op, ownerKey);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;

        uint256 paymasterDepositBefore = entryPoint.balanceOf(address(paymaster));
        entryPoint.handleOps(ops, payable(beneficiary));

        assertEq(counter.counters(sender), 1);
        assertEq(sender.balance, 0);
        assertLt(entryPoint.balanceOf(address(paymaster)), paymasterDepositBefore);
    }

    function test_expiredPaymasterSignatureIsRejected() public {
        address sender = factory.getAddress(owner, 1);
        PackedUserOperation memory op = defaultOp(sender);
        op.initCode = initCodeFor(factory, owner, 1);
        op.callData = executeCallData(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        op.paymasterAndData = _signedPaymasterData(op, uint48(block.timestamp - 1), 0);
        op = signUserOp(entryPoint, op, ownerKey);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        vm.expectRevert();
        entryPoint.handleOps(ops, payable(beneficiary));
    }

    function test_wrongPaymasterSignerIsRejected() public {
        address sender = factory.getAddress(owner, 2);
        PackedUserOperation memory op = defaultOp(sender);
        op.initCode = initCodeFor(factory, owner, 2);
        op.callData = executeCallData(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        op.paymasterAndData = _signedPaymasterDataWithKey(op, uint48(block.timestamp + 1 hours), 0, 0xBAD);
        op = signUserOp(entryPoint, op, ownerKey);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        vm.expectRevert();
        entryPoint.handleOps(ops, payable(beneficiary));
    }

    function _signedPaymasterData(PackedUserOperation memory op, uint48 validUntil, uint48 validAfter)
        internal
        view
        returns (bytes memory)
    {
        return _signedPaymasterDataWithKey(op, validUntil, validAfter, signerKey);
    }

    function _signedPaymasterDataWithKey(
        PackedUserOperation memory op,
        uint48 validUntil,
        uint48 validAfter,
        uint256 key
    ) internal view returns (bytes memory) {
        bytes memory prefix = abi.encodePacked(
            address(paymaster),
            bytes16(uint128(200_000)),
            bytes16(uint128(100_000))
        );
        op.paymasterAndData = prefix;
        bytes32 hash = paymaster.getHash(op, validUntil, validAfter);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, ECDSA.toEthSignedMessageHash(hash));
        return abi.encodePacked(prefix, bytes6(validUntil), bytes6(validAfter), r, s, v);
    }
}
