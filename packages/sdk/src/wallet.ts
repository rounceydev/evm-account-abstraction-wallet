import {
  createPublicClient,
  encodeFunctionData,
  http,
  type Address,
  type Hex,
  type LocalAccount,
  type PublicClient
} from "viem";
import { accountAbi, entryPointAbi, factoryAbi } from "./abi.js";
import { BundlerClient } from "./bundler.js";
import {
  DEFAULT_CALL_GAS,
  DEFAULT_PAYMASTER_POSTOP_GAS,
  DEFAULT_PAYMASTER_VERIFICATION_GAS,
  DEFAULT_PRE_VERIFICATION_GAS,
  DEFAULT_VERIFICATION_GAS,
  EMPTY_BYTES,
  EMPTY_SIGNATURE
} from "./constants.js";
import { signPaymasterData } from "./paymaster.js";
import type { Call, UserOperation, WalletConfig } from "./types.js";
import { getUserOpHash, packUserOperation } from "./userOp.js";

export class SmartWallet {
  readonly publicClient: PublicClient;
  readonly bundler: BundlerClient;

  constructor(
    readonly config: WalletConfig,
    readonly owner: LocalAccount,
    readonly salt: bigint = 0n
  ) {
    this.publicClient = createPublicClient({ transport: http(config.rpcUrl) });
    this.bundler = new BundlerClient(config.bundlerUrl);
  }

  async getAddress(): Promise<Address> {
    return this.publicClient.readContract({
      address: this.config.factory,
      abi: factoryAbi,
      functionName: "getAddress",
      args: [this.owner.address, this.salt]
    });
  }

  async isDeployed(): Promise<boolean> {
    const address = await this.getAddress();
    const code = await this.publicClient.getCode({ address });
    return Boolean(code && code !== "0x");
  }

  async getNonce(): Promise<bigint> {
    const sender = await this.getAddress();
    return this.publicClient.readContract({
      address: this.config.entryPoint,
      abi: entryPointAbi,
      functionName: "getNonce",
      args: [sender, 0n]
    });
  }

  encodeExecute(call: Call): Hex {
    return encodeFunctionData({
      abi: accountAbi,
      functionName: "execute",
      args: [call.dest, call.value ?? 0n, call.data ?? EMPTY_BYTES]
    });
  }

  encodeExecuteBatch(calls: Call[]): Hex {
    return encodeFunctionData({
      abi: accountAbi,
      functionName: "executeBatch",
      args: [
        calls.map((call) => call.dest),
        calls.map((call) => call.value ?? 0n),
        calls.map((call) => call.data ?? EMPTY_BYTES)
      ]
    });
  }

  encodeFactoryInitCode(): Hex {
    const data = encodeFunctionData({
      abi: factoryAbi,
      functionName: "createAccount",
      args: [this.owner.address, this.salt]
    });
    return `${this.config.factory}${data.slice(2)}` as Hex;
  }

  async buildUserOperation(params: {
    callData: Hex;
    sponsored?: boolean;
    paymasterSigner?: LocalAccount;
    validForSeconds?: number;
  }): Promise<UserOperation> {
    const sender = await this.getAddress();
    const deployed = await this.isDeployed();
    const nonce = await this.getNonce();
    const fees = await this.publicClient.estimateFeesPerGas();

    const op: UserOperation = {
      sender,
      nonce,
      initCode: deployed ? EMPTY_BYTES : this.encodeFactoryInitCode(),
      callData: params.callData,
      callGasLimit: DEFAULT_CALL_GAS,
      verificationGasLimit: DEFAULT_VERIFICATION_GAS,
      preVerificationGas: DEFAULT_PRE_VERIFICATION_GAS,
      maxFeePerGas: fees.maxFeePerGas ?? 2_000_000_000n,
      maxPriorityFeePerGas: fees.maxPriorityFeePerGas ?? 1_000_000_000n,
      paymasterAndData: EMPTY_BYTES,
      signature: EMPTY_SIGNATURE
    };

    if (params.sponsored) {
      if (params.paymasterSigner && this.config.paymaster) {
        const validUntil = BigInt(Math.floor(Date.now() / 1000) + (params.validForSeconds ?? 600));
        op.paymasterAndData = await signPaymasterData({
          op: packUserOperation(op),
          paymaster: this.config.paymaster,
          chainId: this.config.chainId,
          signer: params.paymasterSigner,
          validUntil,
          verificationGasLimit: DEFAULT_PAYMASTER_VERIFICATION_GAS,
          postOpGasLimit: DEFAULT_PAYMASTER_POSTOP_GAS
        });
      } else {
        const sponsored = await this.bundler.sponsorUserOperation(op);
        op.paymasterAndData = sponsored.paymasterAndData;
      }
    }

    return op;
  }

  async signUserOperation(op: UserOperation): Promise<UserOperation> {
    const packed = packUserOperation(op);
    const userOpHash = getUserOpHash(packed, this.config.entryPoint, this.config.chainId);
    const signature = await this.owner.signMessage({ message: { raw: userOpHash } });
    return { ...op, signature };
  }

  async sendCall(call: Call, options?: { sponsored?: boolean; paymasterSigner?: LocalAccount }) {
    const unsigned = await this.buildUserOperation({
      callData: this.encodeExecute(call),
      sponsored: options?.sponsored,
      paymasterSigner: options?.paymasterSigner
    });
    const signed = await this.signUserOperation(unsigned);
    const userOpHash = await this.bundler.sendUserOperation(signed, this.config.entryPoint);
    return { userOpHash, sender: signed.sender };
  }

  async waitForReceipt(userOpHash: Hex, timeoutMs = 60_000) {
    const started = Date.now();
    while (Date.now() - started < timeoutMs) {
      const receipt = await this.bundler.getUserOperationReceipt(userOpHash);
      if (receipt) return receipt;
      await new Promise((resolve) => setTimeout(resolve, 1000));
    }
    throw new Error(`Timed out waiting for UserOperation ${userOpHash}`);
  }
}
