# [F-06] Missing Bounds and Invariant Checks on Protocol Parameters

| Field | Value |
|---|---|
| **Fault No.** | F-06 |
| **Severity** | Medium |
| **Category** | Input Validation / Business Logic |
| **OWASP Reference** | SC04:2025 — Lack of Input Validation |
| **Location** | `src/vulnerable/EcoLend_vulnerable.sol`, contract `EcoLend` — `modifierSeuilLiquidation()` (L167–L170), `modifierRatioEmprunt()` (L172–L175), `modifierTauxInteret()` (L177–L180), `retirerGarantie()` (L51–L54) |
| **Related Issue** | #7 |

## Description
The three risk-parameter setters in `EcoLend` accept any `uint256` value from `0` to `type(uint256).max` with no lower bounds, upper bounds, or cross-parameter invariants:

- `modifierSeuilLiquidation(uint nouveauSeuil)` (L167–L170): allows `0` or values `> 100`.
- `modifierRatioEmprunt(uint nouveauRatio)` (L172–L175): allows `0` or values `> 100`, and never enforces `ratioEmpruntMax < seuilLiquidation`.
- `modifierTauxInteret(uint nouveauTaux)` (L177–L180): allows extreme APR values up to `type(uint256).max`.

Even assuming F-01 (missing access control) is fixed, an administrator typo, governance mistake, or compromised admin key can instantly break protocol solvency or permanently freeze user funds.

## Impact
- **Withdrawal freeze (DoS) via `ratioEmpruntMax = 0`:** In `retirerGarantie()` (L52), `valeurEmprunt * 100 / ratioEmpruntMax` divides by zero and panics (`0x12`), locking collateral even for users with zero debt.
- **Theft of zero-debt collateral via `seuilLiquidation = 0`:** In `liquiderPosition()` (L150–L151), a user with `0` debt has `ratio == 0`, which satisfies `0 >= 0` (`seuilLiquidation`), allowing anyone to liquidate and steal deposits from users who never borrowed.
- **Undercollateralized borrowing via `ratioEmpruntMax > 100`:** Setting `ratioEmpruntMax = 500` lets a borrower withdraw 5x their collateral value, draining pool liquidity.
- **Debt explosion & arithmetic overflow DoS via unbounded `tauxInteretAnnuel`:** Extreme interest rates multiply borrower debt within hours, and `type(uint256).max` triggers a Solidity 0.8 overflow panic (`0x11`) in `appliquerInterets()`, permanently bricking `emprunter()` and `rembourserEmprunt()`.

## Attack Scenario
- **Objective:** Demonstrate that valid `owner` parameter updates with out-of-range values freeze withdrawals, liquidate zero-debt depositors, allow undercollateralized loans, and overflow interest math.
- **Preconditions:** `EcoLend` is deployed with a working oracle returning price `1` (isolating F-06 from F-04's unit mismatch) and holds user deposits.
- **Steps:**
  1. Owner sets `ratioEmpruntMax = 0` → victim with `5 ETH` collateral and `0` debt calls `retirerGarantie(1 ether)` → reverts with division-by-zero panic (`0x12`).
  2. Owner sets `seuilLiquidation = 0` → liquidator calls `liquiderPosition(victim)` on a zero-debt depositor → succeeds and steals `5 ETH`.
  3. Owner sets `ratioEmpruntMax = 500` → borrower deposits `1 ETH` and calls `emprunter(5 ether)` → succeeds.
  4. Owner sets `tauxInteretAnnuel = 100_000` (100,000% APR) → after 1 day, `1 ETH` debt accrues `~2.74 ETH` interest; setting `type(uint256).max` causes `rembourserEmprunt()` to panic with overflow (`0x11`).
- **Observed behavior on vulnerable contract:**
  - All out-of-bounds parameter updates succeed and emit `ParametreModifie`.
  - Every downstream failure (DoS, zero-debt liquidation, 500% LTV borrow, interest overflow) reproduces deterministically.

## Proof of Concept
Run the Foundry exploit test:

    forge test --match-path test/exploits/F06_ParameterBounds.t.sol -vv

## Recommendation
1. Define explicit protocol constants and enforce them in every setter:
   - `MIN_BORROW_RATIO = 10`, `MAX_BORROW_RATIO = 80` (and strictly `ratioEmpruntMax < seuilLiquidation`)
   - `MIN_LIQUIDATION_THRESHOLD = 50`, `MAX_LIQUIDATION_THRESHOLD = 95` (and strictly `seuilLiquidation > ratioEmpruntMax`)
   - `MAX_INTEREST_RATE = 50` (50% APR cap)
2. Consider placing admin parameter changes behind a timelock so users can exit before risk parameters change.