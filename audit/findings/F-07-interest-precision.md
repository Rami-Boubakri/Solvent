# [F-07] Interest Precision Loss and Incorrect Rate Application

| Field | Value |
|---|---|
| ID | F-07 |
| Title | Interest Precision Loss and Incorrect Rate Application |
| Severity | Low |
| Category | Arithmetic / Logic Errors |
| OWASP Classification | SC03:2025 – Logic Errors |
| Status | Confirmed |
| Affected Contract | `src/vulnerable/EcoLend_vulnerable.sol` |
| Affected Functions | `appliquerInterets()`, `modifierTauxInteret()` |
| GitHub Issue | #14 |

## Description

The contract contains two interest-accounting weaknesses.

### 1. Integer Division and Precision Loss

In `appliquerInterets()`, interest is calculated using Solidity integer arithmetic:

```solidity
uint interet = (
    montantEmprunte[utilisateur] * tauxInteretAnnuel * tempsEcoule
) / (365 days * 100);
```

Solidity truncates fractional results when performing integer division. Consequently, small interest amounts can be rounded down to zero.

When interest is calculated repeatedly over short periods, each calculation may discard its fractional remainder instead of preserving it for future calculations. This can result in systematically under-calculated interest.

### 2. Incorrect Interest Rate Application

The `modifierTauxInteret()` function updates the global annual interest rate without first settling the interest accumulated under the previous rate.

As a result, when `appliquerInterets()` is called later, it uses the newly configured rate for the entire elapsed period, including the time before the rate change.

This causes incorrect interest accounting whenever the annual rate changes.

## Impact

- Small interest amounts may be permanently lost through integer division truncation.
- Repeated short-period calculations can produce less interest than a single calculation over the same total period.
- Borrowers may be charged using a new interest rate for time during which the previous rate was active.
- The protocol's debt accounting may become inaccurate.

## Proof of Concept

The vulnerability is demonstrated in:

`test/exploits/F07_InterestPrecision.t.sol`

Two Foundry tests reproduce the issues:

1. `test_interestPrecisionIsLostAcrossRepeatedCalculations()`
   - Creates a small outstanding debt.
   - Performs repeated interest calculations over short intervals.
   - Demonstrates that the individual calculations round down to zero even though the aggregate expected interest is non-zero.

2. `test_newInterestRateIsAppliedToEntirePreviousPeriod()`
   - Advances time while the original interest rate is active.
   - Changes the annual rate.
   - Triggers interest calculation.
   - Demonstrates that the new rate is applied to the entire elapsed period.

Both tests pass against the vulnerable contract.

## Recommendations

- Use fixed-point arithmetic with sufficient precision to preserve fractional interest.
- Accumulate fractional interest remainders instead of discarding them during each calculation.
- Settle accrued interest using the previous rate before updating the annual interest rate.
- Consider maintaining rate checkpoints or per-user accounting timestamps to ensure that each period is calculated using the correct rate.

## References

- Vulnerable implementation: `src/vulnerable/EcoLend_vulnerable.sol`
- Proof of Concept: `test/exploits/F07_InterestPrecision.t.sol`
- GitHub Issue: #14

## Validation

The following Foundry tests passed against the vulnerable implementation:

- `test_interestPrecisionIsLostAcrossRepeatedCalculations()`
- `test_newInterestRateIsAppliedToEntirePreviousPeriod()`

Focused test result: **2 passed, 0 failed**.

Full project test result: **28 passed, 0 failed**.

The vulnerability is confirmed in the vulnerable implementation. The secured implementation and corresponding resistance tests remain to be completed.
