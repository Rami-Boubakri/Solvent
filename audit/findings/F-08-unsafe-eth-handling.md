# [F-08] Unsafe `.transfer()` ETH Payouts and Unaccounted `receive()`

| Field | Value |
|---|---|
| **Fault No.** | F-08 |
| **Severity** | Low |
| **Category** | Fund Management / Denial of Service |
| **OWASP Reference** | SC10:2025 — Denial of Service (DoS) Attacks |
| **Location** | `src/vulnerable/EcoLend_vulnerable.sol`, contract `EcoLend` — `retirerGarantie()` (L58), `emprunter()` (L86), `liquiderPosition()` (L159), `retirerFondsAdmin()` (L193), `receive()` (L196) |
| **Related Issue** | #8 |

## Description
`EcoLend` has two ETH-handling flaws:

1. **Hardcoded 2,300-gas `.transfer()` payouts (L58, L86, L159, L193):** Every ETH payout uses `payable(msg.sender).transfer(...)`, which forwards a fixed 2,300-gas stipend. Since EIP-1884 (Istanbul) and EIP-2929 (Berlin), even a single storage read/write or proxy delegation in a recipient's `receive()` function exceeds 2,300 gas. Smart-contract wallets (Gnosis Safe multisigs, EIP-4337 smart accounts, DeFi vaults) can deposit ETH via `deposerGarantie()` but cannot receive ETH back.
2. **Unaccounted `receive()` fallback (L196):** `receive() external payable {}` silently accepts direct ETH transfers without crediting `garantieDeposee[msg.sender]`, updating `totalGarantie`, or emitting `DepotGarantie`. Any ETH sent directly to the contract address causes `address(this).balance` to diverge from `totalGarantie` and permanently strands the sender's funds (unless swept by the admin).

## Impact
- **Permanent collateral lock for smart-contract wallets:** A multisig or smart account that deposits ETH via `deposerGarantie()` cannot withdraw it via `retirerGarantie()`, cannot borrow via `emprunter()`, and cannot receive liquidation payouts via `liquiderPosition()`.
- **Stranded user funds & accounting drift:** Direct ETH transfers to `EcoLend` succeed silently instead of reverting, leaving `garantieDeposee[sender] == 0` so the sender can never withdraw their ETH.

## Attack Scenario
- **Objective:** Demonstrate that (1) a smart-contract wallet's collateral is permanently trapped by `.transfer()`'s 2,300-gas limit, and (2) direct ETH sent to `receive()` is silently stranded and creates accounting drift.
- **Preconditions:** `EcoLend` is deployed with a working oracle and a smart-contract wallet whose `receive()` writes a storage counter (typical of multisig / smart accounts).
- **Steps:**
  1. Smart-contract wallet deposits `5 ETH` via `deposerGarantie()` → succeeds.
  2. Wallet calls `retirerGarantie(1 ether)` → reverts out-of-gas inside `.transfer()`.
  3. Wallet calls `emprunter(1 ether)` and `liquiderPosition(borrower)` → both revert out-of-gas inside `.transfer()`.
  4. User sends `3 ETH` directly to `address(ecoLend)` → `receive()` accepts it, `totalGarantie` does not change, and `retirerGarantie(3 ether)` reverts with arithmetic underflow (`0x11`).
- **Observed behavior on vulnerable contract:**
  - `SmartContractWallet`'s `5 ETH` deposit succeeds, but every ETH payout function reverts.
  - Direct ETH transfers silently increase `address(ecoLend).balance` above `totalGarantie`, permanently stranding the sender's ETH.

## Proof of Concept
Run the Foundry exploit test:

    forge test --match-path test/exploits/F08_UnsafeEthHandling.t.sol -vv

## Recommendation
1. Replace all `payable(...).transfer(amount)` calls with low-level `(bool ok, ) = payable(recipient).call{ value: amount }(""); require(ok, "ETH transfer failed");` protected by Checks-Effects-Interactions (CEI) and OpenZeppelin's `ReentrancyGuard` (`nonReentrant`).
2. Either remove `receive()` / make it revert (`revert("Use deposerGarantie()")`) so accidental direct ETH transfers fail safely, or route `receive()` into the internal deposit accounting logic.