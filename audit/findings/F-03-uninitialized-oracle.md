# [F-03] Price Oracle Initialized to `address(0)` (Post-Deployment DoS & Trapped Funds)

| Field | Value |
|---|---|
| **Fault No.** | F-03 |
| **Severity** | High |
| **Category** | Initialization / Denial of Service |
| **OWASP Reference** | SC10:2025 — Denial of Service (DoS) Attacks |
| **Location** | `src/vulnerable/EcoLend_vulnerable.sol`, contract `EcoLend` — `constructor()` (L31–L35, specifically `oraclePrix = address(0)` at L34), `obtenirPrixETH()` (L121–L131) |
| **Related Issue** | #6 |

## Description
In `EcoLend`, the constructor hardcodes `oraclePrix = address(0)` (L34) instead of accepting and validating a price feed address at deployment time.

In the EVM, a low-level `staticcall` to an address with no deployed bytecode (including `address(0)`) **succeeds** and returns `(true, "")` (zero bytes). Consequently, inside `obtenirPrixETH()` (L121–L131):
1. `oraclePrix.staticcall(abi.encodeWithSignature("getLatestPrice()"))` returns `succes = true` and `data.length == 0`.
2. `require(succes, "Oracle call failed")` (L127) **does not catch the error**.
3. `abi.decode(data, (uint))` (L129) attempts to decode 32 bytes from an empty buffer and reverts with empty revert data.

Meanwhile, `deposerGarantie()` (L41–L45) does not call the oracle, so users can deposit ETH into a freshly deployed contract even though every price-dependent function is broken.

## Impact
- **Trapped user collateral (DoS):** Any ETH deposited via `deposerGarantie()` immediately after deployment cannot be withdrawn via `retirerGarantie()`, because `retirerGarantie()` calls `obtenirValeurGarantie()` → `obtenirPrixETH()` and reverts.
- **Unusable core protocol:** `emprunter()`, `retirerGarantie()`, `liquiderPosition()`, `obtenirValeurGarantie()`, and `obtenirPrixETH()` all revert until a valid oracle is configured.
- **Initialization front-running (chains with F-01):** Because the oracle is not set atomically in the constructor, an attacker watching the mempool can front-run the owner's post-deployment `modifierOracle()` transaction and seize control of pricing first.

## Attack Scenario
- **Objective:** Demonstrate that a freshly deployed `EcoLend` traps user deposits and bricks all core operations, and that its uninitialized state allows an attacker to front-run oracle setup.
- **Preconditions:** `EcoLend` has just been deployed via `new EcoLend()`.
- **Steps:**
  1. Inspect `ecoLend.oraclePrix()` → returns `address(0)`.
  2. Victim deposits `5 ETH` via `deposerGarantie()` → succeeds; `garantieDeposee[victim] == 5 ETH`.
  3. Victim attempts `retirerGarantie(1 ether)` → reverts inside `abi.decode` with no reason string.
  4. Victim attempts `emprunter(1 ether)` and liquidator attempts `liquiderPosition(victim)` → both revert.
  5. Attacker front-runs the owner and calls `modifierOracle(attackerOracle)` before the owner configures a real feed.
- **Observed behavior on vulnerable contract:**
  - `deposerGarantie()` accepts ETH, increasing `address(ecoLend).balance` and `totalGarantie`.
  - Every call that touches `obtenirPrixETH()` reverts silently inside `abi.decode` (never reaching `"Oracle call failed"`).
  - User funds remain locked until `oraclePrix` is replaced.

## Proof of Concept
Run the Foundry exploit test:

    forge test --match-path test/exploits/F03_UninitializedOracle.t.sol -vv

## Recommendation
1. Pass the initial oracle address as a constructor parameter: `constructor(address initialOracle)`.
2. Enforce non-zero and contract-code checks in both the constructor and `modifierOracle()`:
   - `require(initialOracle != address(0), "Invalid oracle address");`
   - `require(initialOracle.code.length > 0, "Oracle has no code");`
3. Verify the oracle responds cleanly to `latestRoundData()` with a positive, fresh price before accepting it.