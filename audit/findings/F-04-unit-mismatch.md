# [F-04] Unit Mismatch in Collateral Valuation

| Field | Value |
|---|---|
| **Fault No.** | F-04 |
| **Severity** | Critical |
| **Category** | Arithmetic / Logic Errors |
| **OWASP Reference** | SC03:2025 — Logic Errors |
| **Location** | `src/vulnerable/EcoLend_vulnerable.sol`, contract `EcoLend` — `retirerGarantie()` (L47–L60), `emprunter()` (L66–L88), `obtenirValeurGarantie()` (L133–L136) |
| **Related Issue** | #12 |

## Description

The contract calculates collateral value in `obtenirValeurGarantie()` by multiplying the deposited collateral amount, denominated in wei, by the raw ETH oracle price. The oracle price includes its own decimal precision (8 decimals in the PoC), but the contract does not normalize it or convert the result into a consistent denomination.

In `emprunter()`, this inflated collateral value is multiplied by the maximum loan-to-value ratio and directly compared with the borrower's outstanding debt, which is tracked in wei. This comparison mixes incompatible units and produces an excessively large borrowing limit.

The same inconsistent valuation is used by `retirerGarantie()` when validating collateral withdrawals.

## Impact

- **Excessive borrowing:** A borrower can obtain a loan significantly larger than the value of the deposited collateral should support.
- **Protocol insolvency risk:** If borrowers cannot repay these undercollateralized loans, the protocol may lose liquidity and become unable to honor user withdrawals.
- **Incorrect withdrawal validation:** The mixed-unit calculation can also cause collateral withdrawal checks to accept or reject amounts incorrectly.

## Attack Scenario

- **Objective:** Borrow substantially more ETH than the deposited collateral should support.
- **Preconditions:** The protocol has sufficient ETH liquidity, and the oracle returns a valid ETH price.
- **Steps:**
  1. A separate account deposits `20 ether` through `deposerGarantie()` to ensure sufficient ETH liquidity in the contract. This deposit is also recorded as that account's collateral.
  2. The borrower deposits `1 ether` as collateral.
  3. The mock oracle returns `2000 * 10^8`, representing an ETH price of $2,000 with 8 decimals.
  4. The borrower calls `emprunter(10 ether)`.
- **Observed behavior on vulnerable contract:**
  - `obtenirValeurGarantie()` returns `2 * 10^29` because the raw oracle price is multiplied directly by the collateral amount in wei.
  - The calculated maximum borrowing amount becomes `10^29` in the contract's arithmetic.
  - The contract accepts the `10 ether` loan even though the borrower deposited only `1 ether` and the configured maximum borrowing ratio is 50%.

## Proof of Concept

Run the Foundry exploit test:

    forge test --match-path test/exploits/F04_UnitMismatch.t.sol -vvvv

**Observed result:** The test passes. The borrower deposits `1 ether` and successfully borrows `10 ether`. The trace confirms that the vulnerable contract accepts the loan.

## Recommendation

1. Read and validate the oracle's decimal precision instead of using the raw answer directly.
2. Normalize the oracle price and collateral valuation to a consistent denomination before calculating the borrowing limit.
3. Ensure that collateral value, outstanding debt, and requested loan amounts are expressed in compatible units before comparisons.
4. Apply the same normalized valuation logic in both `emprunter()` and `retirerGarantie()`.
5. Add tests covering different oracle decimal configurations and collateral/debt values.
