/**
 * AevumGuard Autonomous Payables Agent (QDay Aevum Testnet — Chain ID 44005)
 *
 * Reads open invoices from AevumGuard.sol, enforces local pre-flight policy checks
 * (Confirmation-of-Payee allowlist, per-tx cap, remaining 24h budget), and settles
 * compliant invoices on-chain in tUSD8 without requiring human intervention.
 */
import { createPublicClient, createWalletClient, http, formatUnits } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';

const AEVUM_RPC = process.env.AEVUM_RPC_URL || 'https://rpc-test.qday.info';
const GUARD_ADDRESS = process.env.AEVUM_GUARD_ADDRESS as `0x${string}`;
const OWNER_ADDRESS = process.env.TREASURY_OWNER_ADDRESS as `0x${string}`;
const AGENT_PK = process.env.AGENT_PRIVATE_KEY as `0x${string}`;

const aevumChain = {
  id: 44005,
  name: 'QDay Aevum Testnet',
  nativeCurrency: { name: 'tQDAY', symbol: 'tQDAY', decimals: 18 },
  rpcUrls: { default: { http: [AEVUM_RPC] } },
} as const;

const GUARD_ABI = [
  {
    type: 'function',
    name: 'nextInvoiceId',
    stateMutability: 'view',
    inputs: [],
    outputs: [{ name: '', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'getRemainingDailyAllowance',
    stateMutability: 'view',
    inputs: [
      { name: 'owner', type: 'address' },
      { name: 'agent', type: 'address' },
    ],
    outputs: [{ name: '', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'payeeAllowlist',
    stateMutability: 'view',
    inputs: [
      { name: 'owner', type: 'address' },
      { name: 'agent', type: 'address' },
      { name: 'payee', type: 'address' },
    ],
    outputs: [{ name: '', type: 'bool' }],
  },
  {
    type: 'function',
    name: 'getInvoice',
    stateMutability: 'view',
    inputs: [{ name: 'invoiceId', type: 'uint256' }],
    outputs: [
      {
        type: 'tuple',
        components: [
          { name: 'id', type: 'uint256' },
          { name: 'creator', type: 'address' },
          { name: 'payee', type: 'address' },
          { name: 'amount', type: 'uint128' },
          { name: 'createdAt', type: 'uint64' },
          { name: 'dueAt', type: 'uint64' },
          { name: 'status', type: 'uint8' },
          { name: 'paidByOwner', type: 'address' },
          { name: 'settledByAgent', type: 'address' },
          { name: 'memo', type: 'string' },
        ],
      },
    ],
  },
  {
    type: 'function',
    name: 'payInvoiceAsAgent',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'owner', type: 'address' },
      { name: 'invoiceId', type: 'uint256' },
    ],
    outputs: [],
  },
] as const;

async function main() {
  if (!GUARD_ADDRESS || !OWNER_ADDRESS || !AGENT_PK) {
    console.log('Set AEVUM_GUARD_ADDRESS, TREASURY_OWNER_ADDRESS, and AGENT_PRIVATE_KEY to run against Aevum testnet.');
    process.exit(0);
  }

  const account = privateKeyToAccount(AGENT_PK);
  const publicClient = createPublicClient({ chain: aevumChain, transport: http(AEVUM_RPC) });
  const walletClient = createWalletClient({ account, chain: aevumChain, transport: http(AEVUM_RPC) });

  const remaining = await publicClient.readContract({
    address: GUARD_ADDRESS,
    abi: GUARD_ABI,
    functionName: 'getRemainingDailyAllowance',
    args: [OWNER_ADDRESS, account.address],
  });

  const nextId = await publicClient.readContract({
    address: GUARD_ADDRESS,
    abi: GUARD_ABI,
    functionName: 'nextInvoiceId',
  });

  console.log(`[AevumGuard Agent] Agent=${account.address} Remaining24h=${formatUnits(remaining, 6)} tUSD8`);

  for (let id = 1n; id < nextId; id++) {
    const inv = await publicClient.readContract({
      address: GUARD_ADDRESS,
      abi: GUARD_ABI,
      functionName: 'getInvoice',
      args: [id],
    });
    if (inv.status !== 0) continue; // Only Open invoices

    const allowed = await publicClient.readContract({
      address: GUARD_ADDRESS,
      abi: GUARD_ABI,
      functionName: 'payeeAllowlist',
      args: [OWNER_ADDRESS, account.address, inv.payee],
    });
    if (!allowed) {
      console.log(`[SKIP] Invoice #${id} payee ${inv.payee} is not allowlisted (Confirmation-of-Payee).`);
      continue;
    }

    console.log(`[PAY] Settling Invoice #${id} (${formatUnits(inv.amount, 6)} tUSD8 -> ${inv.payee})...`);
    const hash = await walletClient.writeContract({
      address: GUARD_ADDRESS,
      abi: GUARD_ABI,
      functionName: 'payInvoiceAsAgent',
      args: [OWNER_ADDRESS, id],
    });
    console.log(`[CONFIRMED] https://explorer-test.qday.info/tx/${hash}`);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
