// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {UserOpHelper} from "./UserOpHelper.sol";
import {EntryPoint} from "../src/core/EntryPoint.sol";
import {SimpleAccount} from "../src/accounts/SimpleAccount.sol";
import {SimpleAccountFactory} from "../src/accounts/SimpleAccountFactory.sol";
import {PackedUserOperation} from "../src/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "../src/interfaces/IEntryPoint.sol";
import {TestCounter} from "../src/mocks/TestCounter.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";
import {IERC1271} from "../src/interfaces/IERC1271.sol";
import {ECDSA} from "../src/utils/ECDSA.sol";

contract SimpleAccountTest is UserOpHelper {
    EntryPoint internal entryPoint;
    SimpleAccountFactory internal factory;
    TestCounter internal counter;
    MockERC20 internal token;

    uint256 internal ownerKey = 0xA11CE;
    address internal owner;
    address internal beneficiary = address(0xBEEF);
    uint256 internal salt = 0;

    function setUp() public {
        owner = vm.addr(ownerKey);
        entryPoint = new EntryPoint();
        factory = new SimpleAccountFactory(IEntryPoint(address(entryPoint)));
        counter = new TestCounter();
        token = new MockERC20("Demo USD", "dUSD", 18);
        vm.deal(owner, 100 ether);
        vm.deal(address(this), 100 ether);
        vm.fee(1 gwei);
    }

    function test_counterfactualAddressMatchesDeployedAccount() public {
        address predicted = factory.getAddress(owner, salt);
        SimpleAccount account = factory.createAccount(owner, salt);
        assertEq(address(account), predicted);
        assertEq(account.owner(), owner);
        assertEq(address(account.entryPoint()), address(entryPoint));
    }

    function test_createAccountIsIdempotent() public {
        SimpleAccount first = factory.createAccount(owner, salt);
        SimpleAccount second = factory.createAccount(owner, salt);
        assertEq(address(first), address(second));
    }

    function test_ownerCanExecuteDirectly() public {
        SimpleAccount account = factory.createAccount(owner, salt);
        vm.prank(owner);
        account.execute(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        assertEq(counter.counters(address(account)), 1);
    }

    function test_strangerCannotExecute() public {
        SimpleAccount account = factory.createAccount(owner, salt);
        vm.prank(address(0xBAD));
        vm.expectRevert(SimpleAccount.NotFromEntryPointOrOwner.selector);
        account.execute(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
    }

    function test_handleOpsDeploysAccountAndExecutes() public {
        address sender = factory.getAddress(owner, salt);
        vm.deal(sender, 5 ether);

        PackedUserOperation memory op = defaultOp(sender);
        op.initCode = initCodeFor(factory, owner, salt);
        op.callData = executeCallData(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        op = signUserOp(entryPoint, op, ownerKey);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;

        uint256 beneficiaryBefore = beneficiary.balance;
        entryPoint.handleOps(ops, payable(beneficiary));

        assertGt(sender.code.length, 0);
        assertEq(counter.counters(sender), 1);
        assertEq(entryPoint.getNonce(sender, 0), 1);
        assertGt(beneficiary.balance, beneficiaryBefore);
    }

    function test_sponsoredTransferDoesNotRequireSenderEth() public {
        // Covered more completely in Paymaster.t.sol; this asserts the account can hold tokens.
        SimpleAccount account = factory.createAccount(owner, salt);
        token.mint(address(account), 100 ether);
        vm.prank(owner);
        account.execute(address(token), 0, abi.encodeCall(MockERC20.transfer, (owner, 40 ether)));
        assertEq(token.balanceOf(owner), 40 ether);
        assertEq(token.balanceOf(address(account)), 60 ether);
    }

    function test_erc1271SignatureFromOwner() public {
        SimpleAccount account = factory.createAccount(owner, salt);
        bytes32 hash = keccak256("hello wallet");
        bytes32 digest = ECDSA.toEthSignedMessageHash(hash);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);
        assertEq(account.isValidSignature(hash, signature), IERC1271.isValidSignature.selector);
    }

    function test_invalidSignatureIsRejectedByEntryPoint() public {
        SimpleAccount account = factory.createAccount(owner, salt);
        vm.deal(address(account), 5 ether);

        PackedUserOperation memory op = defaultOp(address(account));
        op.callData = executeCallData(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        op = signUserOp(entryPoint, op, 0xB0B);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;

        vm.expectRevert();
        entryPoint.handleOps(ops, payable(beneficiary));
        assertEq(counter.counters(address(account)), 0);
    }

    function test_batchExecute() public {
        SimpleAccount account = factory.createAccount(owner, salt);
        address[] memory dest = new address[](2);
        dest[0] = address(counter);
        dest[1] = address(counter);
        uint256[] memory value = new uint256[](2);
        bytes[] memory func = new bytes[](2);
        func[0] = abi.encodeCall(TestCounter.count, ());
        func[1] = abi.encodeCall(TestCounter.count, ());

        vm.prank(owner);
        account.executeBatch(dest, value, func);
        assertEq(counter.counters(address(account)), 2);
    }

    function test_replayedNonceReverts() public {
        address sender = factory.getAddress(owner, salt);
        vm.deal(sender, 5 ether);

        PackedUserOperation memory op = defaultOp(sender);
        op.initCode = initCodeFor(factory, owner, salt);
        op.callData = executeCallData(address(counter), 0, abi.encodeCall(TestCounter.count, ()));
        op = signUserOp(entryPoint, op, ownerKey);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        entryPoint.handleOps(ops, payable(beneficiary));

        vm.expectRevert();
        entryPoint.handleOps(ops, payable(beneficiary));
    }
}
