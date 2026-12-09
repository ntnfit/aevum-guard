import { defineChain } from 'viem';

export const aevumTestnet = defineChain({
  id: 44005,
  name: 'QDay Aevum Testnet',
  nativeCurrency: {
    name: 'tQDAY',
    symbol: 'tQDAY',
    decimals: 18,
  },
  rpcUrls: {
    default: {
      http: ['https://rpc-test.qday.info'],
    },
  },
  blockExplorers: {
    default: {
      name: 'Aevum Explorer',
      url: 'https://explorer-test.qday.info',
    },
  },
  testnet: true,
});

export const AEVUM_TUSD8_ADDRESS = '0x456569838f1d43009A91ebA4263147Afd7233483' as const;
export const AEVUM_EXPLORER_URL = 'https://explorer-test.qday.info';

// Updated automatically once deployed on Aevum testnet
export const AEVUM_GUARD_ADDRESS = (
  import.meta.env.VITE_AEVUM_GUARD_ADDRESS || ''
) as `0x${string}` | '';

export const TUSD8_ABI = [
  {
    type: 'function',
    name: 'symbol',
    stateMutability: 'view',
    inputs: [],
    outputs: [{ name: '', type: 'string' }],
  },
  {
    type: 'function',
    name: 'decimals',
    stateMutability: 'view',
    inputs: [],
    outputs: [{ name: '', type: 'uint8' }],
  },
  {
    type: 'function',
    name: 'balanceOf',
    stateMutability: 'view',
    inputs: [{ name: 'account', type: 'address' }],
    outputs: [{ name: '', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'approve',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'spender', type: 'address' },
      { name: 'value', type: 'uint256' },
    ],
    outputs: [{ name: '', type: 'bool' }],
  },
] as const;

export const AEVUM_GUARD_ABI = [
  {
    type: 'function',
    name: 'vaultBalance',
    stateMutability: 'view',
    inputs: [{ name: 'owner', type: 'address' }],
    outputs: [{ name: '', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'totalVolumeSettled',
    stateMutability: 'view',
    inputs: [],
    outputs: [{ name: '', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'totalInvoicesPaid',
    stateMutability: 'view',
    inputs: [],
    outputs: [{ name: '', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'deposit',
    stateMutability: 'nonpayable',
    inputs: [{ name: 'amount', type: 'uint256' }],
    outputs: [],
  },
  {
    type: 'function',
    name: 'withdraw',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'to', type: 'address' },
      { name: 'amount', type: 'uint256' },
    ],
    outputs: [],
  },
  {
    type: 'function',
    name: 'grantAgentPolicy',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'agent', type: 'address' },
      { name: 'maxPerTx', type: 'uint128' },
      { name: 'dailyLimit', type: 'uint128' },
      { name: 'expiresAt', type: 'uint64' },
      { name: 'requireAllowlist', type: 'bool' },
      { name: 'label', type: 'string' },
    ],
    outputs: [],
  },
  {
    type: 'function',
    name: 'revokeAgent',
    stateMutability: 'nonpayable',
    inputs: [{ name: 'agent', type: 'address' }],
    outputs: [],
  },
  {
    type: 'function',
    name: 'setPayeeAllowed',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'agent', type: 'address' },
      { name: 'payee', type: 'address' },
      { name: 'allowed', type: 'bool' },
    ],
    outputs: [],
  },
  {
    type: 'function',
    name: 'createInvoice',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'payee', type: 'address' },
      { name: 'amount', type: 'uint128' },
      { name: 'dueAt', type: 'uint64' },
      { name: 'memo', type: 'string' },
    ],
    outputs: [{ name: 'invoiceId', type: 'uint256' }],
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
