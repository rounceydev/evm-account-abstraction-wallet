import {
  concat,
  encodeAbiParameters,
  keccak256,
  type Address,
  type Hex,
  type LocalAccount
} from "viem";
import type { PackedUserOperation } from "./types.js";
import { encodePaymasterPrefix, encodeUint48 } from "./userOp.js";
import { PAYMASTER_DATA_OFFSET } from "./constants.js";

export function hashPaymasterRequest(
  op: PackedUserOperation,
  paymaster: Address,
  chainId: number,
  validUntil: bigint,
  validAfter: bigint
): Hex {
  const prefix = op.paymasterAndData.slice(0, 2 + PAYMASTER_DATA_OFFSET * 2) as Hex;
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
        { type: "bytes32" },
        { type: "uint256" },
        { type: "address" },
        { type: "uint48" },
        { type: "uint48" }
      ],
      [
        op.sender,
        op.nonce,
        keccak256(op.initCode),
        keccak256(op.callData),
        op.accountGasLimits,
        op.preVerificationGas,
        op.gasFees,
        keccak256(prefix),
        BigInt(chainId),
        paymaster,
        Number(validUntil),
        Number(validAfter)
      ]
    )
  );
}

export async function signPaymasterData(params: {
  op: PackedUserOperation;
  paymaster: Address;
  chainId: number;
  signer: LocalAccount;
  validUntil: bigint;
  validAfter?: bigint;
  verificationGasLimit: bigint;
  postOpGasLimit: bigint;
}): Promise<Hex> {
  const validAfter = params.validAfter ?? 0n;
  const prefix = encodePaymasterPrefix(
    params.paymaster,
    params.verificationGasLimit,
    params.postOpGasLimit
  );
  const opForHash: PackedUserOperation = { ...params.op, paymasterAndData: prefix };
  const hash = hashPaymasterRequest(
    opForHash,
    params.paymaster,
    params.chainId,
    params.validUntil,
    validAfter
  );
  const signature = await params.signer.signMessage({ message: { raw: hash } });
  return concat([prefix, encodeUint48(params.validUntil), encodeUint48(validAfter), signature]);
}
