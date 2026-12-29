import "dotenv/config";
import { createServer } from "node:http";
import {
  createPublicClient,
  createWalletClient,
  decodeEventLog,
  http,
  type Address,
  type Hex
} from "viem";
import { privateKeyToAccount } from "viem/accounts";
import {
  entryPointAbi,
  fromRpcUserOperation,
  getUserOpHash,
  packUserOperation,
  signPaymasterData,
  toRpcUserOperation,
  DEFAULT_PAYMASTER_POSTOP_GAS,
  DEFAULT_PAYMASTER_VERIFICATION_GAS,
  type UserOperation
} from "@aa-wallet/sdk";

const rpcUrl = process.env.RPC_URL ?? "http://127.0.0.1:8545";
const port = Number(process.env.BUNDLER_PORT ?? 4337);
const chainId = Number(process.env.CHAIN_ID ?? 31337);
const entryPoint = (process.env.ENTRY_POINT_ADDRESS ?? "") as Address;
const bundlerKey = (process.env.BUNDLER_PRIVATE_KEY ??
  "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80") as Hex;
const paymasterAddress = (process.env.PAYMASTER_ADDRESS ?? "") as Address;
const paymasterSignerKey = (process.env.PAYMASTER_SIGNER_PRIVATE_KEY ??
  "0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d") as Hex;
const paymasterSigner = privateKeyToAccount(paymasterSignerKey);

if (!entryPoint) {
  console.warn("ENTRY_POINT_ADDRESS is empty. Set it after deploying contracts.");
}

const account = privateKeyToAccount(bundlerKey);
const publicClient = createPublicClient({ transport: http(rpcUrl) });
const walletClient = createWalletClient({ account, transport: http(rpcUrl) });

type StoredOp = {
  userOperation: UserOperation;
  entryPoint: Address;
  transactionHash?: Hex;
  blockHash?: Hex;
  blockNumber?: Hex;
  receipt?: unknown;
};

const mempool = new Map<Hex, StoredOp>();

function json(res: import("node:http").ServerResponse, status: number, body: unknown) {
  res.writeHead(status, {
    "content-type": "application/json",
    "access-control-allow-origin": "*",
    "access-control-allow-headers": "content-type"
  });
  res.end(JSON.stringify(body));
}

async function readBody(req: import("node:http").IncomingMessage): Promise<string> {
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
  }
  return Buffer.concat(chunks).toString("utf8");
}

async function submit(op: UserOperation, targetEntryPoint: Address): Promise<Hex> {
  const packed = packUserOperation(op);
  const userOpHash = getUserOpHash(packed, targetEntryPoint, chainId);

  const hash = await walletClient.writeContract({
    address: targetEntryPoint,
    abi: entryPointAbi,
    functionName: "handleOps",
    args: [
      [
        {
          sender: packed.sender,
          nonce: packed.nonce,
          initCode: packed.initCode,
          callData: packed.callData,
          accountGasLimits: packed.accountGasLimits,
          preVerificationGas: packed.preVerificationGas,
          gasFees: packed.gasFees,
          paymasterAndData: packed.paymasterAndData,
          signature: packed.signature
        }
      ],
      (process.env.BUNDLER_BENEFICIARY as Address) || account.address
    ],
    chain: null,
    account
  });

  const receipt = await publicClient.waitForTransactionReceipt({ hash });
  let success = receipt.status === "success";
  let actualGasCost = 0n;
  let actualGasUsed = 0n;
  let nonce = op.nonce;

  for (const log of receipt.logs) {
    try {
      const decoded = decodeEventLog({
        abi: entryPointAbi,
        data: log.data,
        topics: log.topics
      });
      if (decoded.eventName === "UserOperationEvent") {
        success = decoded.args.success;
        actualGasCost = decoded.args.actualGasCost;
        actualGasUsed = decoded.args.actualGasUsed;
        nonce = decoded.args.nonce;
      }
    } catch {
      // Ignore unrelated logs.
    }
  }

  mempool.set(userOpHash, {
    userOperation: op,
    entryPoint: targetEntryPoint,
    transactionHash: hash,
    blockHash: receipt.blockHash,
    blockNumber: `0x${receipt.blockNumber.toString(16)}`,
    receipt: {
      userOpHash,
      sender: op.sender,
      nonce: nonce.toString(),
      success,
      actualGasCost: actualGasCost.toString(),
      actualGasUsed: actualGasUsed.toString(),
      receipt
    }
  });

  return userOpHash;
}

async function handleRpc(method: string, params: unknown[]): Promise<unknown> {
  switch (method) {
    case "eth_chainId":
      return `0x${chainId.toString(16)}`;
    case "eth_supportedEntryPoints":
      return entryPoint ? [entryPoint] : [];
    case "eth_sendUserOperation": {
      const op = fromRpcUserOperation(params[0] as Record<string, string>);
      const target = ((params[1] as Address) || entryPoint) as Address;
      if (!target) throw new Error("EntryPoint address is required");
      return submit(op, target);
    }
    case "eth_estimateUserOperationGas": {
      return {
        preVerificationGas: "0xea60",
        verificationGasLimit: "0x7a120",
        callGasLimit: "0x493e0",
        paymasterVerificationGasLimit: "0x30d40",
        paymasterPostOpGasLimit: "0x186a0"
      };
    }
    case "eth_getUserOperationByHash": {
      const stored = mempool.get(params[0] as Hex);
      if (!stored || !stored.transactionHash) return null;
      return {
        userOperation: toRpcUserOperation(stored.userOperation),
        entryPoint: stored.entryPoint,
        transactionHash: stored.transactionHash,
        blockHash: stored.blockHash,
        blockNumber: stored.blockNumber
      };
    }
    case "eth_getUserOperationReceipt": {
      const stored = mempool.get(params[0] as Hex);
      return stored?.receipt ?? null;
    }
    case "pm_sponsorUserOperation": {
      if (!paymasterAddress) throw new Error("PAYMASTER_ADDRESS is not configured");
      const op = fromRpcUserOperation(params[0] as Record<string, string>);
      const validUntil = BigInt(Math.floor(Date.now() / 1000) + 600);
      const paymasterAndData = await signPaymasterData({
        op: packUserOperation(op),
        paymaster: paymasterAddress,
        chainId,
        signer: paymasterSigner,
        validUntil,
        verificationGasLimit: DEFAULT_PAYMASTER_VERIFICATION_GAS,
        postOpGasLimit: DEFAULT_PAYMASTER_POSTOP_GAS
      });
      return { paymaster: paymasterAddress, paymasterAndData, validUntil: validUntil.toString() };
    }
    default:
      throw new Error(`Unsupported method ${method}`);
  }
}

const server = createServer(async (req, res) => {
  if (req.method === "OPTIONS") {
    json(res, 204, {});
    return;
  }
  if (req.method === "GET") {
    json(res, 200, {
      name: "aa-wallet-bundler",
      entryPoint,
      chainId,
      beneficiary: account.address
    });
    return;
  }
  if (req.method !== "POST") {
    json(res, 405, { error: "method not allowed" });
    return;
  }

  try {
    const payload = JSON.parse(await readBody(req)) as {
      id: number;
      method: string;
      params?: unknown[];
    };
    const result = await handleRpc(payload.method, payload.params ?? []);
    json(res, 200, { jsonrpc: "2.0", id: payload.id, result });
  } catch (error) {
    const message = error instanceof Error ? error.message : "bundler error";
    json(res, 200, {
      jsonrpc: "2.0",
      id: null,
      error: { code: -32000, message }
    });
  }
});

server.listen(port, () => {
  console.log(`ERC-4337 bundler listening on http://127.0.0.1:${port}`);
  console.log(`RPC ${rpcUrl} | EntryPoint ${entryPoint || "(unset)"} | sender ${account.address}`);
});
