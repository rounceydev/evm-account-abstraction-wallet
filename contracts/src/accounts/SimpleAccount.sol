// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {BaseAccount} from "../core/BaseAccount.sol";
import {IEntryPoint} from "../interfaces/IEntryPoint.sol";
import {PackedUserOperation} from "../interfaces/PackedUserOperation.sol";
import {IERC1271} from "../interfaces/IERC1271.sol";
import {TokenCallbackHandler} from "./TokenCallbackHandler.sol";
import {ECDSA} from "../utils/ECDSA.sol";
import {Initializable} from "../utils/Initializable.sol";
import {UUPSUpgradeable} from "../utils/UUPSUpgradeable.sol";

/**
 * Single-owner ERC-4337 smart account.
 * The owner is an EOA that signs UserOperations. Execution can be sponsored by a paymaster.
 */
contract SimpleAccount is BaseAccount, TokenCallbackHandler, IERC1271, Initializable, UUPSUpgradeable {
    error InvalidOwner();
    error OnlyOwner();
    error ArrayLengthMismatch();

    address public owner;
    IEntryPoint private immutable _entryPoint;

    event SimpleAccountInitialized(IEntryPoint indexed entryPoint, address indexed owner);
    event OwnerChanged(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert OnlyOwner();
        }
        _;
    }

    constructor(IEntryPoint anEntryPoint) {
        _entryPoint = anEntryPoint;
        _disableInitializers();
    }

    function initialize(address anOwner) public virtual initializer {
        _initialize(anOwner);
    }

    function _initialize(address anOwner) internal virtual {
        if (anOwner == address(0)) {
            revert InvalidOwner();
        }
        owner = anOwner;
        emit SimpleAccountInitialized(_entryPoint, anOwner);
    }

    function entryPoint() public view virtual override returns (IEntryPoint) {
        return _entryPoint;
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) {
            revert InvalidOwner();
        }
        emit OwnerChanged(owner, newOwner);
        owner = newOwner;
    }

    function execute(address dest, uint256 value, bytes calldata func) external {
        _requireFromEntryPointOrOwner();
        _call(dest, value, func);
    }

    function executeBatch(address[] calldata dest, uint256[] calldata value, bytes[] calldata func) external {
        _requireFromEntryPointOrOwner();
        if (dest.length != func.length || (value.length != 0 && value.length != dest.length)) {
            revert ArrayLengthMismatch();
        }
        if (value.length == 0) {
            for (uint256 i = 0; i < dest.length; i++) {
                _call(dest[i], 0, func[i]);
            }
        } else {
            for (uint256 i = 0; i < dest.length; i++) {
                _call(dest[i], value[i], func[i]);
            }
        }
    }

    function getNonce() public view virtual returns (uint256) {
        return entryPoint().getNonce(address(this), 0);
    }

    function addDeposit() public payable {
        entryPoint().depositTo{value: msg.value}(address(this));
    }

    function withdrawDepositTo(address payable withdrawAddress, uint256 amount) public onlyOwner {
        entryPoint().withdrawTo(withdrawAddress, amount);
    }

    function getDeposit() public view returns (uint256) {
        return entryPoint().balanceOf(address(this));
    }

    function isValidSignature(bytes32 hash, bytes calldata signature) external view override returns (bytes4) {
        (address recovered, bool ok) = ECDSA.tryRecover(ECDSA.toEthSignedMessageHash(hash), signature);
        if (ok && recovered == owner) {
            return IERC1271.isValidSignature.selector;
        }
        (recovered, ok) = ECDSA.tryRecover(hash, signature);
        if (ok && recovered == owner) {
            return IERC1271.isValidSignature.selector;
        }
        return 0xffffffff;
    }

    function _requireFromEntryPointOrOwner() internal view override {
        if (msg.sender != address(entryPoint()) && msg.sender != owner) {
            revert NotFromEntryPointOrOwner();
        }
    }

    function _validateSignature(PackedUserOperation calldata userOp, bytes32 userOpHash)
        internal
        view
        override
        returns (uint256 validationData)
    {
        (address recovered, bool ok) = ECDSA.tryRecover(ECDSA.toEthSignedMessageHash(userOpHash), userOp.signature);
        if (!ok || recovered != owner) {
            return SIG_VALIDATION_FAILED;
        }
        return 0;
    }

    function _authorizeUpgrade(address) internal view override onlyOwner {}

    receive() external payable {}
}
