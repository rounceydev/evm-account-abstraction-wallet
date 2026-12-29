import type { Address, Hex } from "viem";
import type { UserOperation, UserOperationReceipt } from "./types.js";
import { fromRpcUserOperation, toRpcUserOperation } from "./userOp.js";

type JsonRpcSuccess<T> = { jsonrpc: "2.0"; id: number; result: T };
type JsonRpcFailure = { jsonrpc: "2.0"; id: number; error: { code: number; message: string; data?: unknown } };

export class BundlerClient {
  constructor(private readonly url: string) {}

  async sendUserOperation(op: UserOperation, entryPoint: Address): Promise<Hex> {
    return this.request<Hex>("eth_sendUserOperation", [toRpcUserOperation(op), entryPoint]);
  }

  async estimateUserOperationGas(op: UserOperation, entryPoint: Address) {
    return this.request<{
      preVerificationGas: Hex;
      verificationGasLimit: Hex;
      callGasLimit: Hex;
      paymasterVerificationGasLimit?: Hex;
      paymasterPostOpGasLimit?: Hex;
    }>("eth_estimateUserOperationGas", [toRpcUserOperation(op), entryPoint]);
  }

  async getUserOperationByHash(hash: Hex) {
    const result = await this.request<{
      userOperation: Record<string, string>;
      entryPoint: Address;
      transactionHash: Hex;
      blockHash: Hex;
      blockNumber: Hex;
    } | null>("eth_getUserOperationByHash", [hash]);
    if (!result) return null;
    return {
      ...result,
      userOperation: fromRpcUserOperation(result.userOperation)
    };
  }

  async getUserOperationReceipt(hash: Hex): Promise<UserOperationReceipt | null> {
    return this.request<UserOperationReceipt | null>("eth_getUserOperationReceipt", [hash]);
  }

  async supportedEntryPoints(): Promise<Address[]> {
    return this.request<Address[]>("eth_supportedEntryPoints", []);
  }

  async sponsorUserOperation(op: UserOperation): Promise<{ paymaster: Address; paymasterAndData: Hex }> {
    return this.request("pm_sponsorUserOperation", [toRpcUserOperation(op)]);
  }

  async chainId(): Promise<number> {
    const value = await this.request<Hex>("eth_chainId", []);
    return Number(BigInt(value));
  }

  private async request<T>(method: string, params: unknown[]): Promise<T> {
    const response = await fetch(this.url, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ jsonrpc: "2.0", id: Date.now(), method, params })
    });
    const payload = (await response.json()) as JsonRpcSuccess<T> | JsonRpcFailure;
    if ("error" in payload) {
      throw new Error(payload.error.message);
    }
    return payload.result;
  }
}
