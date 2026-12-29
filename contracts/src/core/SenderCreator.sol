// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ISenderCreator} from "../interfaces/ISenderCreator.sol";

/**
 * Dedicated CREATE helper so account deployment does not change EntryPoint nonce.
 * initCode layout: factory address (20 bytes) || factory calldata.
 */
contract SenderCreator is ISenderCreator {
    error SenderCreatorCallFailed();
    error SenderCreatorInitCodeTooShort();

    function createSender(bytes calldata initCode) external returns (address sender) {
        if (initCode.length < 20) {
            revert SenderCreatorInitCodeTooShort();
        }
        address factory = address(bytes20(initCode[0:20]));
        bytes calldata data = initCode[20:];
        (bool success, bytes memory result) = factory.call(data);
        if (!success) {
            if (result.length > 0) {
                assembly {
                    revert(add(result, 32), mload(result))
                }
            }
            revert SenderCreatorCallFailed();
        }
        if (result.length >= 32) {
            sender = abi.decode(result, (address));
        }
        if (sender == address(0)) {
            // Factory may not return the address; caller still checks sender code.
            sender = address(0);
        }
    }
}
