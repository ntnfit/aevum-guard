# AevumGuard — Scoped AI Agent Treasury & Gasless tUSD8 Invoice Clearinghouse

Built for **Aevum Builder Challenge #1 (QDay Aevum Testnet, Chain ID `44005`)**.

**AevumGuard** lets humans fund a non-custodial `tUSD8` treasury vault (standard ERC-20 or **gasless EIP-3009 `transferWithAuthorization`**) and delegate strictly scoped, revocable payment authority to autonomous AI payables agents.

## Problem Solved

AI agents are increasingly tasked with paying cloud bills, API vendors, and contractor invoices — but handing an autonomous agent a raw private key exposes the entire treasury to **prompt injection, runaway loops, or compromised keys**.

**AevumGuard** enforces hard financial guardrails **at the Solidity smart-contract layer on QDay Aevum**:

1. **Per-Transaction Spend Cap (`maxPerTx`)** — blocks oversized invoices atomically on-chain.
2. **Rolling 24-Hour Budget (`dailyLimit`)** — caps cumulative agent spend per day with automatic window rollover.
3. **Confirmation-of-Payee Allowlist (`payeeAllowlist`)** — neutralizes prompt-injection attacks trying to redirect `tUSD8` to attacker addresses.
4. **Session Expiration (`expiresAt`)** — time-bounds every delegated agent key.
5. **1-Click Instant Kill-Switch (`revokeAgent`)** — immediately halts an agent without moving treasury funds.
6. **Gasless EIP-3009 Vault Funding (`depositWithAuthorization`)** — relayers can fund a human owner's vault using signed `tUSD8` authorizations with zero gas paid by the owner.

## Architecture

```text
Human Owner ──(approve / EIP-3009 signed auth)──▶ AevumGuard.sol (QDay Aevum 44005)
     │                                                  │
     ├── grantAgentPolicy(maxPerTx, dailyLimit,         ├── holds escrowed tUSD8
     │     expiresAt, requireAllowlist)                 │   (0x456569838f1d43009A91ebA4263147Afd7233483)
     ├── setPayeeAllowed(agent, vendor, true)           │
     └── revokeAgent(agent) [instant kill-switch]       ▼
                                              payInvoiceAsAgent(owner, invoiceId)
AI Payables Agent ──────────────────────────────────────┘
     │   (checks: active, !expired, allowlisted, <=maxPerTx, <=dailyRemaining)
     └──▶ Instant tUSD8 settlement to verified vendor + on-chain InvoicePaid audit log
```

## QDay Aevum Testnet Configuration

| Parameter | Value |
| --- | --- |
| Network | QDay Aevum Testnet |
| Chain ID | `44005` (`0xabe5`) |
| RPC URL | `https://rpc-test.qday.info` |
| Explorer | `https://explorer-test.qday.info` |
| EVM Version | `shanghai` |
| `tUSD8` Token | `0x456569838f1d43009A91ebA4263147Afd7233483` (6 decimals, EIP-3009) |

## Repository Structure

- `contracts/src/AevumGuard.sol` — core Solidity `0.8.24` (Shanghai EVM) treasury, agent policy engine, and invoice clearinghouse.
- `contracts/src/ITUSD8.sol` — minimal ERC-20 + EIP-3009 `transferWithAuthorization` interface.
- `contracts/test/AevumGuard.t.sol` — 6 deterministic Foundry unit tests (standard deposit, EIP-3009 gasless deposit, prompt-injection allowlist block, per-tx cap + rolling 24h reset, instant kill-switch + expiration, direct pay & withdraw).
- `contracts/test/AevumGuardFork.t.sol` — live fork test against QDay Aevum Testnet (`https://rpc-test.qday.info`) and the real `tUSD8` contract.
- `contracts/script/DeployAevumGuard.s.sol` — Foundry deployment script targeting Aevum `tUSD8`.
- `agent/payables-agent.ts` — autonomous TypeScript (`viem`) payables agent.
- `web/` — React + Vite + Tailwind + `viem` interactive dashboard & guardrail simulator.

## Quickstart & Verification

### 1. Run Foundry Unit & Live Aevum Fork Tests

```bash
cd contracts
forge test -vv
```

All **7/7 tests pass** (6 unit tests + 1 live Aevum Chain `44005` fork test against real `tUSD8`).

### 2. Deploy to QDay Aevum Testnet

```bash
cd contracts
forge script script/DeployAevumGuard.s.sol:DeployAevumGuard \
  --rpc-url https://rpc-test.qday.info \
  --broadcast \
  --private-key "$DEPLOYER_PRIVATE_KEY"
```

### 3. Run the Web Dashboard Locally

```bash
cd web
npm install
npm run dev
```

## License

MIT
