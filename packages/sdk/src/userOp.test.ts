import { describe, expect, it } from "vitest";
import { getUserOpHash, packUint128Pair, packUserOperation, unpackUserOperation } from "./userOp.js";
import type { UserOperation } from "./types.js";

const sample: UserOperation = {
  sender: "0x1111111111111111111111111111111111111111",
  nonce: 1n,
  initCode: "0x",
  callData: "0x1234",
  callGasLimit: 300000n,
  verificationGasLimit: 500000n,
  preVerificationGas: 60000n,
  maxFeePerGas: 2000000000n,
  maxPriorityFeePerGas: 1000000000n,
  paymasterAndData: "0x",
  signature: "0x"
};

describe("userOp packing", () => {
  it("round-trips packed gas fields", () => {
    const packed = packUserOperation(sample);
    expect(unpackUserOperation(packed)).toEqual(sample);
  });

  it("packs uint128 pairs into bytes32", () => {
    const packed = packUint128Pair(2n, 3n);
    expect(packed).toHaveLength(66);
  });

  it("changes userOpHash when chain id changes", () => {
    const packed = packUserOperation(sample);
    const entryPoint = "0x0000000071727De22E5E9d8BAf0edAc6f37da032";
    const a = getUserOpHash(packed, entryPoint, 1);
    const b = getUserOpHash(packed, entryPoint, 31337);
    expect(a).not.toEqual(b);
  });
});
