# F-02 Walkthrough — Manipulable and Unvalidated Price Oracle

## What we built
1. `src/mocks/MaliciousOracle.sol` — a reusable mock oracle exposing `getLatestPrice()` and `setPrice()` so our PoCs (and later `EcoLend_Attaquant.sol`) can simulate price inflation, price crashes, and zero-price failures.
2. `audit/findings/F-02-manipulable-oracle.md` — the formal F-02 audit sheet (OWASP SC02:2025, exact line numbers, 3 attack vectors, observed state, and Chainlink remediation).
3. `test/exploits/F02_ManipulableOracle.t.sol` — 4 Foundry PoC tests (3 deterministic + 1 fuzz test over 1,000 randomized inflated prices) with NatSpec headers, `console2` telemetry, `vm.expectEmit`, and `stdError.divisionError` verification.

## Why the vulnerability exists
In `EcoLend_vulnerable.sol`:
- `obtenirPrixETH()` (L121–L131) makes a raw low-level `staticcall` to `oraclePrix` for `getLatestPrice()` and decodes the result straight into a `uint`.
- There are **zero validation checks** on the returned price: no `prix > 0`, no freshness/staleness timestamp check, no round-completeness check, and no decimals normalization.
- Combined with F-01 (`modifierOracle()` at L182–L185 has no access control), anyone can swap `oraclePrix` for a contract they own and feed EcoLend any price they want.

## How the 4 Foundry tests work
- **`test_oraclePriceInflationDrainsProtocol()`**: An honest LP deposits `20 ETH`. The attacker deploys `MaliciousOracle(1_000_000)`, calls `modifierOracle()`, deposits just `0.01 ETH`, and calls `emprunter(20 ether)`. Because `0.01 ETH * 1_000_000 * 50% = 5,000 ETH >= 20 ETH`, the contract hands over all `20 ETH` of LP funds (net profit `19.99 ETH`).
- **`test_oraclePriceCrashForcesUnfairLiquidation()`**: A victim deposits `2 ETH` and borrows `2 ETH` while the benign oracle reports `2000`. We first verify with `vm.expectRevert("Position still safe")` that the position cannot be liquidated. The attacker then swaps in a `MaliciousOracle(1)`, pushing the victim's ratio to `(2 ETH * 100) / (2 ETH * 1) = 100% >= 80%`, and seizes the victim's `2 ETH` via `liquiderPosition()`.
- **`test_oracleReturningZeroBricksProtocol()`**: The attacker sets the oracle price to `0`. `obtenirPrixETH()` returns `0` without reverting, which causes `liquiderPosition()` to crash with Solidity panic `0x12` (`stdError.divisionError`) when dividing by `valeurGarantie == 0`.
- **`testFuzz_anyInflatedPriceAllowsFullProtocolDrain(uint256 manipulatedPrice)`**: Uses `bound(manipulatedPrice, 4000, 1e18)` across 1,000 fuzz runs to prove that *any* inflated price above 4,000 drains the entire `20 ETH` pool using `0.01 ETH` collateral.

## Key points for the oral defense
- **How does F-02 differ from F-01?** Even if F-01 (access control) is fixed, `obtenirPrixETH()` is still broken: a compromised, misconfigured, or stale oracle returning `0` or an old price is accepted blindly with no `AggregatorV3Interface` checks.
- **Why Chainlink `AggregatorV3Interface`?** Calling `latestRoundData()` gives `(roundId, answer, startedAt, updatedAt, answeredInRound)` so the secured contract can enforce `answer > 0`, `updatedAt > 0`, `block.timestamp - updatedAt <= MAX_STALENESS`, and `answeredInRound >= roundId`, plus read `decimals()` for unit normalization.
- **Bonus link to our later work:** We will also write a Chainlink mainnet-fork test (`test/fork/`) showing `EcoLend_Securise.sol` reading the live ETH/USD Chainlink feed.