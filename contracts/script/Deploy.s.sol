// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {EntryPoint} from "../src/core/EntryPoint.sol";
import {SimpleAccountFactory} from "../src/accounts/SimpleAccountFactory.sol";
import {VerifyingPaymaster} from "../src/paymasters/VerifyingPaymaster.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";
import {IEntryPoint} from "../src/interfaces/IEntryPoint.sol";

contract Deploy is Script {
    function run() external {
        uint256 deployerKey = vm.envOr("DEPLOYER_PRIVATE_KEY", uint256(0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80));
        address deployer = vm.addr(deployerKey);
        // Anvil account #1 by default, matching PAYMASTER_SIGNER_PRIVATE_KEY in .env.example
        address paymasterSigner = vm.envOr("PAYMASTER_SIGNER_ADDRESS", address(0x70997970C51812dc3A010C7d01b50e0d17dc79C8));

        vm.startBroadcast(deployerKey);

        EntryPoint entryPoint = new EntryPoint();
        SimpleAccountFactory factory = new SimpleAccountFactory(IEntryPoint(address(entryPoint)));
        VerifyingPaymaster paymaster = new VerifyingPaymaster(IEntryPoint(address(entryPoint)), deployer, paymasterSigner);
        MockERC20 token = new MockERC20("Demo USD", "dUSD", 18);

        paymaster.deposit{value: 10 ether}();
        token.mint(deployer, 1_000_000 ether);

        vm.stopBroadcast();

        console.log("ENTRY_POINT_ADDRESS", address(entryPoint));
        console.log("ACCOUNT_FACTORY_ADDRESS", address(factory));
        console.log("PAYMASTER_ADDRESS", address(paymaster));
        console.log("DEMO_TOKEN_ADDRESS", address(token));
        console.log("ACCOUNT_IMPLEMENTATION", factory.accountImplementationAddress());

        string memory json = string.concat(
            "{\n",
            '  "chainId": ', vm.toString(block.chainid), ",\n",
            '  "entryPoint": "', vm.toString(address(entryPoint)), '",\n',
            '  "factory": "', vm.toString(address(factory)), '",\n',
            '  "paymaster": "', vm.toString(address(paymaster)), '",\n',
            '  "token": "', vm.toString(address(token)), '",\n',
            '  "implementation": "', vm.toString(factory.accountImplementationAddress()), '"\n',
            "}\n"
        );
        vm.writeFile("../deployments/local.json", json);
    }
}
