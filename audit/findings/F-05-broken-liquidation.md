
# F-05 — Broken Liquidation Logic

| Field | Value |
|---|---|
| ID | F-05 |
| Severity | Critical |
| Category | Logic Errors |
| OWASP Classification | SC03:2025 — Logic Errors |
| Affected Function | `liquiderPosition(address utilisateur)` |
| Affected Lines | 146–160 |
| GitHub Issue | #13 |

## Description

The liquidation function transfers the borrower's entire deposited collateral to the liquidator without requiring the liquidator to repay any portion of the outstanding debt.

During liquidation, the contract sets the borrower's collateral balance and debt balance to zero. However, it does not decrease the global `totalEmprunte` accounting variable.

As a result, the protocol's individual debt records and global debt accounting become inconsistent.

## Vulnerable Code

In `src/vulnerable/EcoLend_vulnerable.sol`:

- Line 150: Calculates the liquidation ratio.
- Line 151: Checks whether the position has reached the liquidation threshold.
- Lines 153–154: Assigns the borrower's entire collateral to the liquidator.
- Line 155: Sets the borrower's collateral balance to zero.
- Line 156: Sets the borrower's debt balance to zero.
- Line 157: Decreases `totalGarantie`, but does not update `totalEmprunte`.
- Line 159: Transfers the entire collateral amount to the liquidator.

## Impact

- A liquidator can obtain all of a borrower's collateral without repaying the outstanding debt.
- The borrower's debt is erased from their individual account.
- `totalEmprunte` remains unchanged, resulting in inconsistent protocol accounting.
- The protocol can suffer financial losses and inaccurate debt tracking.

## Proof of Concept

Test file: `test/exploits/F05_BrokenLiquidation.t.sol`

Test function: `test_liquidatorTakesFullCollateralWithoutRepayingDebt()`

### Attack Scenario

1. A lender deposits 20 ETH to provide protocol liquidity.
2. A borrower deposits 1 ETH as collateral.
3. The mock oracle initially returns a price of 2.
4. The borrower successfully borrows 1 ETH.
5. The mock oracle price is reduced to 1, making the liquidation ratio reach 100%, above the configured 80% threshold.
6. A liquidator calls `liquiderPosition(borrower)` without sending ETH.
7. The contract transfers the borrower's entire 1 ETH collateral to the liquidator and clears the borrower's recorded debt.

### Observed Results

| Measurement | Before liquidation | After liquidation |
|---|---:|---:|
| Liquidation ratio | 100% | — |
| Borrower's debt | 1 ETH | 0 ETH |
| Protocol total debt (`totalEmprunte`) | 1 ETH | 1 ETH |
| Liquidator balance | 0 ETH | 1 ETH |

The liquidator receives 1 ETH without repaying the 1 ETH debt.

### Test Execution

Focused test:

```bash
forge test --match-path test/exploits/F05_BrokenLiquidation.t.sol -vvvv
```

Result: `1 passed; 0 failed`

Full test suite:

```bash
forge test
```

Result: `7 passed; 0 failed`

## Recommendations

- Require the liquidator to repay the appropriate debt amount.
- Calculate the collateral transferred based on the debt repaid and a clearly defined liquidation incentive.
- Update the borrower's debt and the global `totalEmprunte` accounting consistently.
- Validate the liquidation calculation against zero collateral and other invalid states.
- Add tests covering partial liquidation, full liquidation, repayment, collateral seizure, and global accounting consistency.
