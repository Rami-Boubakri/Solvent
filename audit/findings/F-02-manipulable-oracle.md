# [F-02] Manipulable and Unvalidated Price Oracle

| Field | Value |
|---|---|
| **Fault No.** | F-02 |
| **Severity** | Critical |
| **Category** | Manipulable Oracle |
| **OWASP Reference** | SC02:2025 — Price Oracle Manipulation |
| **Location** | `src/vulnerable/EcoLend_vulnerable.sol`, contract `EcoLend` — `obtenirPrixETH()` (L121–L131), `obtenirValeurGarantie()` (L133–L136), `modifierOracle()` (L182–L185) |
| **Related Issue** | #5 |

## Description
`EcoLend` relies on a single external contract (`oraclePrix`) queried via a raw low-level `staticcall` to `getLatestPrice()` inside `obtenirPrixETH()` (L121–L131). Note that the original assignment code did not even compile because `staticcall` returns `(bool, bytes memory)` rather than `(bool, uint)` (documented as `AUDIT NOTE A-01`).

The price retrieval mechanism has multiple critical flaws:
1. **No price validation:** `obtenirPrixETH()` blindly trusts the decoded `uint` without checking `prix > 0`, staleness (`updatedAt`), round completeness (`answeredInRound >= roundId`), or price bounds.
2. **Single mutable price source:** There is no Chainlink `AggregatorV3Interface` integration, no decimals normalization, and no fallback or circuit breaker.
3. **Unrestricted replacement (chains with F-01):** `modifierOracle(address)` (L182–L185) lets any external caller point `oraclePrix` to an attacker-controlled contract at any time, and accepts any address without validating that it implements a genuine price feed.

## Impact
- **Full protocol drain via price inflation:** An attacker deposits a negligible amount of collateral (e.g., `0.01 ETH`), points `oraclePrix` to a malicious oracle returning an inflated price, and borrows 100% of the ETH liquidity held in the contract via `emprunter()`.
- **Unfair mass liquidations via price crash:** An attacker crashes the reported price to a tiny value (e.g., `1`), pushing healthy borrowers' debt-to-collateral ratios above `seuilLiquidation` (`80%`), and calls `liquiderPosition()` to seize their collateral.
- **Denial of Service via zero price:** Returning `0` passes `obtenirPrixETH()` without reverting and triggers a division-by-zero panic (`0x12`) in `liquiderPosition()` while breaking collateral valuation everywhere.

## Attack Scenario
- **Objective:** Drain protocol liquidity by inflating the oracle price, and unfairly liquidate a healthy borrower by crashing the price.
- **Preconditions:**
  - Scenario A (Drain): Protocol holds `20 ETH` in liquidity from honest depositors; attacker has `0.01 ETH`.
  - Scenario B (Forced Liquidation): Victim deposited `2 ETH` and borrowed `2 ETH` while the oracle reports a normal price (`2000`, ratio `0%` < `80%`).
- **Steps:**
  1. Deploy `MaliciousOracle` implementing `getLatestPrice()`.
  2. Call `modifierOracle(address(maliciousOracle))` to hijack the price feed.
  3. **Drain:** Set price to `1_000_000`, deposit `0.01 ETH`, and call `emprunter(20 ether)` to steal all `20 ETH`.
  4. **Forced liquidation:** Set price to `1` so victim's ratio jumps from `0%` to `100%` (`>= 80%`), then call `liquiderPosition(victim)` to seize victim's `2 ETH`.
  5. **Zero-price DoS:** Set price to `0`; `obtenirPrixETH()` returns `0` and `liquiderPosition()` panics with division by zero.
- **Observed behavior on vulnerable contract:**
  - All attacks succeed without reverting (except the zero-price division-by-zero panic in `liquiderPosition`).
  - In Scenario A, contract ETH balance drops from `20.01 ETH` to `0.01 ETH` while attacker nets `20 ETH` profit.
  - In Scenario B, a previously safe position (`"Position still safe"` at price `2000`) is immediately liquidated at price `1`, transferring `2 ETH` to the attacker.

## Proof of Concept
Run the Foundry exploit test:

    forge test --match-path test/exploits/F02_ManipulableOracle.t.sol -vv

## Recommendation
1. Integrate Chainlink's `AggregatorV3Interface` (`latestRoundData()`) instead of a raw `staticcall` to `getLatestPrice()`.
2. Enforce strict oracle sanity checks: `answer > 0`, `updatedAt > 0`, `block.timestamp - updatedAt <= MAX_STALENESS`, and `answeredInRound >= roundId`.
3. Normalize price decimals using `decimals()` so collateral valuation is unit-consistent.
4. Set a verified, non-zero oracle in the constructor and restrict `modifierOracle()` to `onlyOwner` (ideally behind a timelock) with a `code.length > 0` check.