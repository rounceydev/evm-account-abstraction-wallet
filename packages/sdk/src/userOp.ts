import {
  concat,
  encodeAbiParameters,
  keccak256,
  pad,
  toHex,
  type Address,
  type Hex
} from "viem";
import type { PackedUserOperation, UserOperation } from "./types.js";
import { EMPTY_BYTES } from "./constants.js";

export function packUint128Pair(high: bigint, low: bigint): Hex {
  const packed = (high << 128n) | (low & ((1n << 128n) - 1n));
  return pad(toHex(packed), { size: 32 });
}

export function unpackUint128Pair(value: Hex): { high: bigint; low: bigint } {
  const packed = BigInt(value);
  return {
    high: packed >> 128n,
    low: packed & ((1n << 128n) - 1n)
  };
}

export function packUserOperation(op: UserOperation): PackedUserOperation {
  return {
    sender: op.sender,
    nonce: op.nonce,
    initCode: op.initCode,
    callData: op.callData,
    accountGasLimits: packUint128Pair(op.verificationGasLimit, op.callGasLimit),
    preVerificationGas: op.preVerificationGas,
    gasFees: packUint128Pair(op.maxPriorityFeePerGas, op.maxFeePerGas),
    paymasterAndData: op.paymasterAndData,
    signature: op.signature
  };
}

export function unpackUserOperation(op: PackedUserOperation): UserOperation {
  const gasLimits = unpackUint128Pair(op.accountGasLimits);
  const fees = unpackUint128Pair(op.gasFees);
  return {
    sender: op.sender,
    nonce: op.nonce,
    initCode: op.initCode,
    callData: op.callData,
    verificationGasLimit: gasLimits.high,
    callGasLimit: gasLimits.low,
    preVerificationGas: op.preVerificationGas,
    maxPriorityFeePerGas: fees.high,
    maxFeePerGas: fees.low,
    paymasterAndData: op.paymasterAndData,
    signature: op.signature
  };
}

export function hashPackedUserOperation(op: PackedUserOperation): Hex {
  return keccak256(
    encodeAbiParameters(
      [
        { type: "address" },
        { type: "uint256" },
        { type: "bytes32" },
        { type: "bytes32" },
        { type: "bytes32" },
        { type: "uint256" },
        { type: "bytes32" },
        { type: "bytes32" }
      ],
      [
        op.sender,
        op.nonce,
        keccak256(op.initCode),
        keccak256(op.callData),
        op.accountGasLimits,
        op.preVerificationGas,
        op.gasFees,
        keccak256(op.paymasterAndData)
      ]
    )
  );
}

export function getUserOpHash(op: PackedUserOperation, entryPoint: Address, chainId: number): Hex {
  return keccak256(
    encodeAbiParameters(
      [{ type: "bytes32" }, { type: "address" }, { type: "uint256" }],
      [hashPackedUserOperation(op), entryPoint, BigInt(chainId)]
    )
  );
}

export function encodePaymasterPrefix(
  paymaster: Address,
  verificationGasLimit: bigint,
  postOpGasLimit: bigint
): Hex {
  return concat([
    paymaster,
    pad(toHex(verificationGasLimit), { size: 16 }),
    pad(toHex(postOpGasLimit), { size: 16 })
  ]);
}

export function encodeUint48(value: bigint): Hex {
  return pad(toHex(value), { size: 6 });
}

export function emptyUserOperation(sender: Address): UserOperation {
  return {
    sender,
    nonce: 0n,
    initCode: EMPTY_BYTES,
    callData: EMPTY_BYTES,
    callGasLimit: 0n,
    verificationGasLimit: 0n,
    preVerificationGas: 0n,
    maxFeePerGas: 0n,
    maxPriorityFeePerGas: 0n,
    paymasterAndData: EMPTY_BYTES,
    signature: EMPTY_BYTES
  };
}

export function toRpcUserOperation(op: UserOperation) {
  return {
    sender: op.sender,
    nonce: toHex(op.nonce),
    initCode: op.initCode,
    callData: op.callData,
    callGasLimit: toHex(op.callGasLimit),
    verificationGasLimit: toHex(op.verificationGasLimit),
    preVerificationGas: toHex(op.preVerificationGas),
    maxFeePerGas: toHex(op.maxFeePerGas),
    maxPriorityFeePerGas: toHex(op.maxPriorityFeePerGas),
    paymasterAndData: op.paymasterAndData,
    signature: op.signature
  };
}

export function fromRpcUserOperation(op: Record<string, string>): UserOperation {
  return {
    sender: op.sender as Address,
    nonce: BigInt(op.nonce),
    initCode: op.initCode as Hex,
    callData: op.callData as Hex,
    callGasLimit: BigInt(op.callGasLimit),
    verificationGasLimit: BigInt(op.verificationGasLimit),
    preVerificationGas: BigInt(op.preVerificationGas),
    maxFeePerGas: BigInt(op.maxFeePerGas),
    maxPriorityFeePerGas: BigInt(op.maxPriorityFeePerGas),
    paymasterAndData: (op.paymasterAndData ?? "0x") as Hex,
    signature: (op.signature ?? "0x") as Hex
  };
}
