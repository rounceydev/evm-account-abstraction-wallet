import type { Hex } from "viem";

export const EMPTY_BYTES: Hex = "0x";
export const EMPTY_SIGNATURE: Hex =
  "0xfffffffffffffffffffffffffffffff0000000000000000000000000000000007aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa1c";

export const DEFAULT_VERIFICATION_GAS = 500_000n;
export const DEFAULT_CALL_GAS = 300_000n;
export const DEFAULT_PRE_VERIFICATION_GAS = 60_000n;
export const DEFAULT_PAYMASTER_VERIFICATION_GAS = 200_000n;
export const DEFAULT_PAYMASTER_POSTOP_GAS = 100_000n;

export const PAYMASTER_DATA_OFFSET = 52;
