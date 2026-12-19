# F-08 Walkthrough — Unsafe `.transfer()` ETH Payouts and Unaccounted `receive()`

## What we built
1. `audit/findings/F-08-unsafe-eth-handling.md` — formal audit sheet for F-08 (Low, OWASP SC10:2025, exact line numbers for all 4 `.transfer()` call sites and `receive()`, impact, attack scenario, and CEI + `.call` remediation).
2. `test/exploits/F08_UnsafeEthHandling.t.sol` — 4 Foundry tests (3 deterministic + 1 fuzz test across 1,000 random ETH amounts) using a realistic `SmartContractWallet` helper whose `receive()` updates storage and emits an event.

## Why both bugs happen
1. **Why `.transfer()` breaks smart-contract wallets:** Solidity's `payable(addr).transfer(amount)` hardcodes a **2,300-gas** stipend. That was once enough for simple logging, but since EIP-1884 / EIP-2929, a single cold storage write (`SSTORE`, 20,000 gas) or proxy `DELEGATECALL` in a multisig (like Gnosis Safe) or EIP-4337 smart account runs out of gas and reverts. Because `deposerGarantie()` doesn't use `.transfer()`, the wallet can deposit ETH easily — and then can never get it back.
2. **Why `receive() external payable {}` is dangerous:** An empty `receive()` accepts plain ETH transfers without updating `garantieDeposee[msg.sender]` or `totalGarantie`. The ETH sits in `address(this).balance`, creates accounting drift (`address(this).balance > totalGarantie`), and cannot be withdrawn by the sender (calling `retirerGarantie()` underflows `0 - amount` with Solidity panic `0x11`).

## How the 4 Foundry tests work
- **`SmartContractWallet`**: helper contract inside the test file whose `receive()` increments `receivedCount` (`SSTORE`) and emits `EthReceived` — realistic behavior for a multisig or smart account.
- **`test_smartContractWalletCannotWithdrawCollateral()`**: `SmartContractWallet` deposits `5 ETH` (succeeds), then calls `retirerGarantie(1 ether)` → reverts out-of-gas inside `.transfer()`, locking all `5 ETH`.
- **`test_smartContractWalletCannotBorrowOrLiquidate()`**: proves `.transfer()` also breaks `emprunter()` and `liquiderPosition()` whenever the caller is a smart-contract wallet.
- **`test_directEthViaReceiveIsUnaccountedAndStranded()`**: sends `3 ETH` directly via `.call{ value: 3 ether }("")`, proves `receive()` silently accepts it with `garantieDeposee[sender] == 0` and `drift == 3 ETH`, and proves `retirerGarantie(3 ether)` reverts with `stdError.arithmeticError`.
- **`testFuzz_directEthTransfersAlwaysCreateAccountingDrift(uint256 amount)`**: runs 1,000 random ETH amounts (`1 wei` to `100 ETH`) to prove every direct transfer creates an exact unaccounted drift.

## Key points for the oral defense
- **If we replace `.transfer()` with `.call{ value: amount }("")`, doesn't that open reentrancy?** YES — and that is the exact follow-up question professors love! `.transfer()` only accidentally prevented reentrancy via its 2,300-gas cap. When switching to `.call`, you **must** combine two defenses: (1) strict **Checks-Effects-Interactions (CEI)** (update all state variables *before* the external `.call`), and (2) OpenZeppelin's **`ReentrancyGuard` (`nonReentrant`)**.
- **What should `receive()` do in `EcoLend_Securise.sol`?** Explicitly revert (`revert("Use deposerGarantie()")`) so nobody can accidentally strand ETH by sending a raw transfer to the contract address.