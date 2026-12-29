// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {SimpleAccount} from "./SimpleAccount.sol";
import {IEntryPoint} from "../interfaces/IEntryPoint.sol";
import {ERC1967Proxy} from "../utils/ERC1967Proxy.sol";
import {Create2} from "../utils/Create2.sol";

/**
 * CREATE2 factory for counterfactual SimpleAccount addresses.
 * The wallet address is known before deployment, so apps can receive funds first.
 */
contract SimpleAccountFactory {
    SimpleAccount public immutable accountImplementation;

    event AccountCreated(address indexed account, address indexed owner, uint256 salt);

    constructor(IEntryPoint entryPoint) {
        accountImplementation = new SimpleAccount(entryPoint);
    }

    function createAccount(address owner, uint256 salt) public returns (SimpleAccount account) {
        address addr = getAddress(owner, salt);
        if (addr.code.length > 0) {
            return SimpleAccount(payable(addr));
        }
        ERC1967Proxy proxy = new ERC1967Proxy{salt: _salt(owner, salt)}(
            address(accountImplementation),
            abi.encodeCall(SimpleAccount.initialize, (owner))
        );
        account = SimpleAccount(payable(address(proxy)));
        emit AccountCreated(address(account), owner, salt);
    }

    function getAddress(address owner, uint256 salt) public view returns (address) {
        bytes memory bytecode = abi.encodePacked(
            type(ERC1967Proxy).creationCode,
            abi.encode(address(accountImplementation), abi.encodeCall(SimpleAccount.initialize, (owner)))
        );
        return Create2.computeAddress(_salt(owner, salt), keccak256(bytecode));
    }

    function _salt(address owner, uint256 salt) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(owner, salt));
    }

    function accountImplementationAddress() external view returns (address) {
        return address(accountImplementation);
    }
}
