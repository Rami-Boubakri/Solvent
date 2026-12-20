# EcoLend DeFi Protocol
# Security Audit and Hardening Report

**Project:** Solvent  
**Target:** EcoLend DeFi Lending Protocol  
**Audit Team:** Rayen and Rami  
**Language:** Solidity 0.8.20  
**Framework:** Foundry  
**Assessment Type:** Smart Contract Security Audit and Hardening  
**Report Status:** Final — Verification completed for the repository state identified below  
**Report Date:** December 2026  
**Repository:** `Rami-Boubakri/Solvent`

---

## Document Status

This report records the security assessment of the vulnerable EcoLend implementation and the hardening work verified on the project `main` branch at commit `003b924` (December 2026). The verification evidence includes local Foundry formatting, compilation, and full-suite results; a separate successful Chainlink mainnet-fork test run; GitHub Actions results; and review of the Slither and Solhint outputs. Results apply to this tested repository state and do not constitute a guarantee that the protocol is free of all vulnerabilities.

| Status | Meaning |
|---|---|
| Draft | Content is being prepared or reviewed. |
| Implemented | A remediation or test has been developed. |
| Pending review | A change is awaiting review or merge. |
| Validated | The relevant implementation and tests have been verified against the final repository state. |
| Not implemented | The corresponding activity has not yet been completed. |

---

# 1. Executive Summary

## 1.1 Assessment Overview

This report documents the security assessment and hardening of EcoLend, a decentralized finance (DeFi) lending protocol implemented in Solidity.

The assessment examines the vulnerable implementation, identifies security weaknesses, demonstrates their impact through reproducible Foundry proof-of-concept tests, and documents the proposed or implemented security improvements.

The main objective is to assess whether the protocol correctly protects user collateral, enforces borrowing constraints, calculates interest, validates oracle data, and maintains consistent accounting throughout lending and liquidation operations.

## 1.2 Audit Results

The assessment identified eight findings in the vulnerable implementation.

| Metric | Result |
|---|---:|
| Total findings | 8 |
| Critical | 4 |
| High | 1 |
| Medium | 1 |
| Low | 2 |
| Exploit PoC test files identified | 8 |
| Final remediation validation | Verified on tested main branch state |

### Severity Distribution

| Severity | Count | Distribution |
|---|---:|---:|
| Critical | 4 | 50% |
| High | 1 | 12.5% |
| Medium | 1 | 12.5% |
| Low | 2 | 25% |
| **Total** | **8** | **100%** |

## 1.3 Principal Security Observations

The identified weaknesses affect several important protocol security properties:

- **Access control:** Administrative operations must not be accessible to arbitrary callers.
- **Oracle security:** Price information must be validated before it is used in financial calculations.
- **Initialization:** Critical dependencies must be configured and validated before the protocol accepts operations that depend on them.
- **Accounting and units:** Collateral valuation, borrowing limits, and debt accounting must use consistent units and precision.
- **Liquidation:** Collateral seizure must be correctly linked to debt repayment and position accounting.
- **Parameter validation:** Administrative configuration must enforce valid ranges and protocol invariants.
- **Interest calculations:** Fractional precision and historical rate changes must be handled correctly.
- **ETH handling:** ETH transfers and direct receipts must not bypass the protocol's accounting model.

## 1.4 Overall Assessment

The vulnerable implementation contains weaknesses that primarily affect authorization, integrity of financial operations, availability of protocol functions, and protection of deposited collateral. Confidentiality is not identified as a primary impact of the findings documented in this report.

Exploit demonstrations and secured regression coverage are present for all eight findings. The shared attacker contract includes attack scenarios for F-04, F-05, and F-07, with corresponding resistance tests against the secured implementation. The full local Foundry run completed with 74 passed, 0 failed, and 2 skipped; the four implemented invariants each completed 256 runs. The two skipped tests in the ordinary run are the live Chainlink fork tests, which were executed separately and passed 3/3.

The secured implementation and regression suite were verified on the tested `main` branch state. Static-analysis outputs contain findings and warnings that are documented and triaged in Section 10; successful CI execution is not interpreted as proof of zero findings. The assessment remains limited by the assumptions and scope stated in Section 11.

---

# 2. Project Overview and Scope

## 2.1 Project Description

Solvent is a smart contract security audit and hardening project focused on EcoLend, a simplified DeFi lending protocol.

The protocol supports collateral deposits, borrowing, debt repayment, interest calculation, price-oracle integration, and liquidation.

The project follows a vulnerability-driven workflow:

1. Review the original implementation.
2. Identify and classify vulnerabilities.
3. Develop reproducible exploit demonstrations.
4. Implement security improvements.
5. Develop regression, fuzz, and invariant tests.
6. Review static-analysis and CI results.
7. Produce the final technical audit report.

## 2.2 In-Scope Components

| Component | Repository location | Purpose |
|---|---|---|
| Vulnerable implementation | `src/vulnerable/EcoLend_vulnerable.sol` | Baseline implementation used for vulnerability analysis |
| Secured implementation | `src/secured/EcoLend_Securise.sol` | Hardened protocol implementation |
| Attack contract | `src/attacks/EcoLend_Attaquant.sol` | Demonstrates selected attack scenarios |
| Shared interface | `src/interfaces/IEcoLend.sol` | Defines shared protocol operations |
| Exploit tests | `test/exploits/` | Demonstrates identified vulnerabilities |
| Secured regression tests | `test/secured/` | Tests security improvements |
| Invariant tests | `test/invariant/` | Evaluates protocol-wide properties |
| Audit findings | `audit/findings/` | Documents individual vulnerabilities |

## 2.3 Protocol Features

The assessed protocol includes:

- Collateral deposits and withdrawals.
- Borrowing against deposited collateral.
- Debt repayment.
- Interest accrual.
- External price-oracle integration.
- Liquidation of unhealthy borrowing positions.
- Administrative configuration of protocol parameters.

The protocol's security depends on preserving correct relationships between collateral, outstanding debt, oracle prices, interest, and available ETH.

## 2.4 Out-of-Scope Components

The following are outside the scope of this assessment:

- Deployment to Ethereum mainnet or another production network.
- Production monitoring and operational procedures.
- Internal security of third-party OpenZeppelin and Chainlink dependencies.
- External infrastructure not included in the repository.
- A guarantee that the protocol is free from all vulnerabilities.

---

# 3. Protocol Architecture

## 3.1 Main Components

The repository separates the vulnerable implementation, secured implementation, attack demonstrations, and shared interface.

The architecture includes:

- **Vulnerable contract:** The original implementation against which findings are identified.
- **Attack contract:** A collection of attack scenarios used to demonstrate selected weaknesses.
- **Secured contract:** The implementation containing the security improvements.
- **Shared interface:** The common protocol interface.
- **Test suite:** Foundry tests covering exploit demonstrations, regression behavior, and protocol invariants.

## 3.2 Security Design Objectives

The secured implementation should preserve the intended lending functionality while enforcing the following properties:

| Security objective | Expected behavior |
|---|---|
| Authorization | Restricted operations are callable only by authorized accounts. |
| Oracle validation | Invalid, stale, incomplete, or unsuitable price data is rejected. |
| Safe initialization | Required external dependencies are configured and validated. |
| Collateral safety | Borrowing and withdrawals respect the configured collateral constraints. |
| Correct liquidation | Debt repayment and collateral seizure remain consistent. |
| Parameter integrity | Configuration changes respect defined bounds and invariants. |
| Interest accuracy | Interest calculations preserve precision and historical rate semantics. |
| ETH accounting | ETH transfers and receipts preserve consistent accounting. |

## 3.3 Security Dependencies

The secured implementation uses OpenZeppelin and Chainlink components.

The project architecture references OpenZeppelin ownership and security utilities, including ownership transfer, reentrancy protection, and pause functionality, together with Chainlink's `AggregatorV3Interface`.

Third-party dependency internals are not independently audited in this assessment.

---

# 4. Audit Methodology

The assessment follows a structured vulnerability analysis and remediation process.

## 4.1 Manual Code Review

Review the contract's:

- External and public functions.
- State variables and accounting mappings.
- Administrative functions and authorization checks.
- Oracle interactions.
- Arithmetic and unit conversions.
- ETH transfers and external calls.
- Liquidation and interest logic.

## 4.2 Vulnerability Identification

Potential weaknesses are assessed according to:

- Root cause.
- Required preconditions.
- Attacker capabilities.
- Exploitability.
- Financial and operational impact.
- Affected protocol properties.

## 4.3 Proof-of-Concept Development

Foundry tests are used to demonstrate whether the identified vulnerabilities can be reproduced.

Each exploit test should document:

- The initial protocol state.
- The relevant attacker or user actions.
- The vulnerable function or calculation.
- The resulting protocol state.
- The expected security failure.

## 4.4 Remediation

Security improvements are implemented in the secured contract while preserving the protocol's intended functionality.

Remediation should address the underlying cause rather than merely preventing the specific test scenario.

## 4.5 Regression and Invariant Testing

Regression tests verify that identified vulnerabilities are no longer reproducible in the secured implementation.

Invariant tests evaluate broader protocol properties across sequences of actions.

## 4.6 Static Analysis and CI

Slither and Solhint are included in the repository's CI workflow as supplementary review tools.

Their findings must be reviewed and classified. A successful workflow execution alone does not establish that the contract is secure.

---

# 5. Severity Classification

The following severity levels are used in this report.

| Severity | General classification |
|---|---|
| Critical | A weakness with potentially severe consequences, such as substantial loss of funds or compromise of essential protocol functionality. |
| High | A weakness with significant security or availability impact under realistic conditions. |
| Medium | A weakness with meaningful but more limited impact or exploitability. |
| Low | A weakness with limited impact, restricted exploitability, or correctness implications under particular conditions. |
| Informational | An observation or recommendation without a direct demonstrated security impact. |

Severity classifications should be interpreted in the context of the protocol's intended behavior, assumptions, and exploit conditions.

---

# 6. Findings Summary

Eight findings were identified in the vulnerable implementation.

| ID | Finding | Severity | Current documented status |
|---|---|---|---|
| F-01 | Missing Access Control | Critical | Implemented; regression suite passed |
| F-02 | Manipulable and Unvalidated Price Oracle | Critical | Implemented; regression suite passed |
| F-03 | Uninitialized Price Oracle | High | Implemented; regression suite passed |
| F-04 | Unit Mismatch | Critical | Implemented; exploit and resistance tests passed |
| F-05 | Broken Liquidation | Critical | Implemented; exploit and resistance tests passed |
| F-06 | Missing Parameter Bounds | Medium | Implemented; regression suite passed |
| F-07 | Interest Precision | Low | Implemented; precision and historical-rate tests passed; issue #14 closed |
| F-08 | Unsafe ETH Handling | Low | Implemented; regression suite passed |

These statuses reflect the tested repository state at commit `003b924`. The complete local Foundry suite and CI results are summarized in Section 9. Tool findings and assessment limitations remain documented in Sections 10 and 11.

---

# 7. Detailed Findings

## 7.1 F-01 — Missing Access Control on Administrative Functions

**Severity:** Critical  
**Category:** Access Control  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F01_AccessControl.t.sol`

### Description

The vulnerable implementation does not adequately restrict administrative operations.

Functions that modify protocol configuration, replace the oracle, or perform privileged operations can be exposed to unauthorized callers when proper authorization checks are absent.

### Root Cause

Administrative functionality is not consistently protected by an ownership or role-based authorization mechanism.

### Security Impact

An unauthorized account may gain control over important protocol configuration or perform privileged actions.

Depending on the affected function, this can result in protocol manipulation, denial of service, or loss of user funds.

### Recommendation

- Introduce an established access-control mechanism.
- Protect administrative operations with appropriate authorization modifiers.
- Restrict ownership transfer and administrative withdrawals.
- Ensure administrative operations cannot violate user-fund accounting invariants.

### Remediation and Validation

**Status:** Implemented and regression-tested on the verified main branch state.

The secured implementation restricts administrative operations, and the corresponding authorization regression coverage passed as part of the complete local Foundry suite on commit `003b924`.

---

## 7.2 F-02 — Manipulable and Unvalidated Price Oracle

**Severity:** Critical  
**Category:** Oracle Security  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F02_ManipulableOracle.t.sol`

### Description

The vulnerable implementation relies on an external price source without sufficient validation of the returned price data.

The implementation does not adequately validate important oracle properties such as positive prices, data freshness, round completeness, and decimal normalization.

Oracle replacement is also unrestricted in the vulnerable implementation.

### Root Cause

Financial operations depend on external price information without a sufficiently strict validation layer and authorization model.

### Security Impact

Incorrect or manipulated prices can affect collateral valuation, borrowing limits, and liquidation decisions.

This may enable undercollateralized borrowing, unfair liquidations, or denial of service when invalid price data is supplied.

### Recommendation

- Use a trusted oracle interface such as Chainlink's `AggregatorV3Interface`.
- Validate that returned prices are positive.
- Validate timestamps and price freshness.
- Validate round completeness where applicable.
- Normalize oracle decimals before using values in financial calculations.
- Restrict oracle replacement to authorized accounts.
- Reject invalid oracle responses instead of continuing with unsafe values.

### Remediation and Validation

**Status:** Implemented and regression-tested on the verified main branch state.

The secured implementation uses Chainlink `AggregatorV3Interface` and validates positive price data, freshness, and round completeness. Oracle and fork-related regression coverage passed in the recorded local test runs.

---

## 7.3 F-03 — Price Oracle Initialized to `address(0)`

**Severity:** High  
**Category:** Initialization and Availability  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F03_UninitializedOracle.t.sol`

### Description

The vulnerable implementation initializes its oracle address to `address(0)`.

Operations that depend on the oracle can consequently fail when attempting to obtain or decode price information.

The protocol may accept collateral deposits even though subsequent price-dependent operations cannot work correctly.

### Root Cause

A required external dependency is not properly initialized and validated before protocol operations rely on it.

### Security Impact

Users may be unable to perform important protocol operations involving collateral valuation, borrowing, or withdrawals.

This can create an availability problem and may leave user funds inaccessible while oracle-dependent functionality is unavailable.

### Recommendation

- Require an initial oracle address during construction.
- Reject the zero address.
- Validate that the supplied address contains contract code.
- Validate the initial oracle response.
- Ensure that the protocol cannot enter an operational state with an invalid required dependency.

### Remediation and Validation

**Status:** Implemented and regression-tested on the verified main branch state.

The secured constructor requires an initial oracle address and rejects the zero address. Initialization/dependency regression coverage passed as part of the complete local Foundry suite.

---

## 7.4 F-04 — Unit Mismatch

**Severity:** Critical  
**Category:** Arithmetic and Unit Normalization  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F04_UnitMismatch.t.sol`  
**Secured regression test:** `test/secured/F04_UnitMismatch_Secured.t.sol`

### Description

The vulnerable implementation combines collateral amounts and oracle prices without consistently normalizing their units.

Token amounts and oracle prices may use different decimal conventions. Performing calculations without accounting for those differences can produce an incorrect collateral valuation.

### Root Cause

The calculation does not consistently account for the decimal scales of the underlying asset and oracle price.

### Security Impact

Collateral can be overvalued or undervalued.

If collateral is overvalued, the protocol may permit borrowing beyond the intended collateralization limit, exposing the protocol to bad debt.

### Recommendation

- Define the units used by every financial calculation.
- Normalize oracle prices and asset amounts consistently.
- Apply explicit decimal scaling.
- Use safe arithmetic and well-defined rounding behavior.
- Add regression tests using realistic decimal combinations.

### Remediation and Validation

**Status:** Implemented; exploit and secured resistance tests passed in the verified test suite.

The secured regression test is:

`test/secured/F04_UnitMismatch_Secured.t.sol`

The full local Foundry suite passed on the verified main branch state: 74 passed, 0 failed, 2 skipped. The shared attacker-contract exploit and resistance scenarios for this finding also passed.

---

## 7.5 F-05 — Broken Liquidation

**Severity:** Critical  
**Category:** Business Logic and Liquidation  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F05_BrokenLiquidation.t.sol`  
**Secured regression test:** `test/secured/F05_BrokenLiquidation_Secured.t.sol`

### Description

The vulnerable liquidation mechanism can transfer collateral to a liquidator without correctly requiring the corresponding debt repayment and updating borrower and protocol accounting.

### Root Cause

The liquidation flow does not correctly link collateral seizure, debt repayment, and state updates.

### Security Impact

A liquidator may obtain collateral without providing the corresponding repayment.

This can reduce protocol assets, create accounting inconsistencies, and leave borrower positions in an incorrect state.

### Recommendation

- Verify that a position satisfies the liquidation conditions.
- Require the corresponding repayment.
- Calculate the collateral seizure amount correctly.
- Update borrower debt and collateral balances consistently.
- Update global accounting.
- Protect external interactions with appropriate checks-effects-interactions ordering and reentrancy protection.

### Remediation and Validation

**Status:** Implemented; exploit and secured resistance tests passed in the verified test suite.

The secured regression test is:

`test/secured/F05_BrokenLiquidation_Secured.t.sol`

The full local Foundry suite passed on the verified main branch state: 74 passed, 0 failed, 2 skipped. The shared attacker-contract exploit and resistance scenarios for this finding also passed.

---

## 7.6 F-06 — Missing Bounds and Invariant Checks on Protocol Parameters

**Severity:** Medium  
**Category:** Input Validation and Business Logic  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F06_ParameterBounds.t.sol`

### Description

The vulnerable implementation accepts protocol parameter values without sufficiently enforcing valid ranges and relationships between configuration variables.

Relevant parameters include borrowing ratios, liquidation thresholds, and annual interest rates.

### Root Cause

Configuration changes are not consistently validated against explicit limits and protocol-wide invariants.

### Security Impact

Invalid configuration may cause incorrect borrowing limits, inappropriate liquidation behavior, withdrawal restrictions, or arithmetic failures.

### Recommendation

- Define explicit parameter bounds.
- Validate every administrative parameter update.
- Enforce relationships between parameters.
- Prevent configuration changes that invalidate protocol safety assumptions.
- Consider delayed execution for sensitive administrative changes.

### Remediation and Validation

**Status:** Implemented and regression-tested on the verified main branch state.

Parameter validation and boundary regression coverage passed as part of the complete local Foundry suite on the verified main branch state.

---

## 7.7 F-07 — Interest Precision

**Severity:** Low  
**Category:** Arithmetic and Precision  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F07_InterestPrecision.t.sol`  
**Secured regression test:** `test/secured/F07_InterestPrecision_Secured.t.sol`

### Description

The vulnerable implementation loses fractional interest through integer division.

It also applies the currently configured interest rate to an elapsed period without correctly preserving the historical rate applicable to each interval.

### Root Cause

The interest calculation does not sufficiently preserve fractional remainders and historical interest-rate changes.

### Security Impact

Repeated interest calculations may lose accumulated fractional amounts.

A change to the configured interest rate may also produce an incorrect debt calculation if the new rate is applied retroactively to time during which the previous rate was active.

### Recommendation

- Preserve fractional interest during repeated calculations.
- Use safe full-precision arithmetic.
- Maintain historical rate checkpoints.
- Apply each rate only to its corresponding time interval.
- Define how fractional remainders behave after full repayment and liquidation.

### Remediation and Validation

**Status:** Implemented and tested. The precision/remainder and historical rate-checkpoint changes are merged; project issue #14 is closed.

The secured regression test is:

`test/secured/F07_InterestPrecision_Secured.t.sol`

The rate-change implementation is merged and issue #14 is closed. The secured tests cover fractional remainder preservation, clearing the remainder after full repayment, and applying a changed rate only to future time.

---

## 7.8 F-08 — Unsafe `.transfer()` ETH Payouts and Unaccounted `receive()`

**Severity:** Low  
**Category:** Fund Management and Availability  
**Affected implementation:** `src/vulnerable/EcoLend_vulnerable.sol`  
**Exploit test:** `test/exploits/F08_UnsafeEthHandling.t.sol`

### Description

The vulnerable implementation uses Solidity's `.transfer()` for ETH payouts and accepts direct ETH transfers through a `receive()` function without integrating them into the protocol's normal deposit accounting.

### Root Cause

ETH transfer behavior and protocol accounting are not consistently designed around contract-wallet compatibility and tracked deposits.

### Security Impact

Contract wallets that require more than the gas stipend provided by `.transfer()` may be unable to receive payouts.

Direct ETH transfers may also cause discrepancies between the contract's ETH balance and its internal accounting.

### Recommendation

- Use a safe low-level ETH call and check its success.
- Apply checks-effects-interactions ordering.
- Use reentrancy protection where appropriate.
- Reject unaccounted direct transfers or explicitly account for them.
- Ensure that ETH balance and internal liabilities remain consistent.

### Remediation and Validation

**Status:** Implemented and regression-tested on the verified main branch state.

The secured implementation uses a checked low-level ETH transfer helper and reentrancy protection for relevant external operations. ETH-handling and accounting regression coverage passed as part of the complete local Foundry suite.

---

# 8. Remediation and Hardening

## 8.1 Remediation Overview

The remediation strategy aims to address the underlying cause of each finding while preserving the protocol's intended lending behavior.

| Finding | Original weakness | Expected remediation | Documented status |
|---|---|---|---|
| F-01 | Missing authorization | Restrict administrative functions with access control | Implemented; regression suite passed |
| F-02 | Unvalidated oracle | Validate price data and restrict oracle changes | Implemented; regression suite passed |
| F-03 | Zero-address oracle initialization | Validate required dependencies during initialization | Implemented; regression suite passed |
| F-04 | Inconsistent units | Normalize asset and oracle units | Implemented; exploit/resistance tests passed |
| F-05 | Incorrect liquidation accounting | Link repayment, collateral seizure, and state updates | Implemented; exploit/resistance tests passed |
| F-06 | Missing parameter constraints | Enforce bounds and configuration invariants | Implemented; regression suite passed |
| F-07 | Lost precision and retroactive rate changes | Preserve remainders and apply historical rate intervals | Implemented; tests passed; issue #14 closed |
| F-08 | Unsafe ETH handling | Use safe ETH transfers and consistent accounting | Implemented; regression suite passed |

## 8.2 Remediation Verification Requirements

For each finding, final verification should include:

1. The relevant secured implementation.
2. A regression test demonstrating the corrected behavior.
3. Successful execution of the relevant Foundry test.
4. Confirmation that the relevant change is present in the final target branch.
5. Review of any related CI or static-analysis results.

## 8.3 Preserving Protocol Functionality

Security improvements must not unintentionally remove required lending features.

The secured implementation should preserve the intended operations, including deposits, withdrawals, borrowing, repayment, interest calculation, and liquidation, while enforcing the corresponding security constraints.

## 8.4 Final Remediation Evidence

All eight findings were remediated in `src/secured/EcoLend_Securise.sol`. The table below summarizes the corresponding regression evidence.

| Finding | Regression evidence | Verification status |
|---|---|---|
| F-01 | Secured authorization regression coverage included in the full test suite | Passed in full local suite |
| F-02 | Secured oracle-validation regression coverage included in the full test suite | Passed in full local suite |
| F-03 | Secured initialization/dependency regression coverage included in the full test suite | Passed in full local suite |
| F-04 | F-04 exploit and shared-attacker resistance tests | Passed |
| F-05 | F-05 exploit and shared-attacker resistance tests | Passed |
| F-06 | Secured parameter-bound regression coverage included in the full test suite | Passed in full local suite |
| F-07 | Precision/remainder and historical-rate secured tests; shared attacker resistance test | Passed |
| F-08 | Secured ETH-handling regression coverage included in the full test suite | Passed in full local suite |

---

# 9. Testing and Validation

## 9.1 Test Environment

The repository uses Foundry for Solidity compilation and automated testing.

| Configuration | Value |
|---|---|
| Framework | Foundry |
| Solidity version | 0.8.20 |
| Optimizer | Enabled |
| Optimizer runs | 200 |
| Configured fuzz runs | 1,000 |
| Configured invariant runs | 256 |
| Configured invariant depth | 50 |

These values represent the repository configuration, not a claim that every test category has been executed with those exact settings in the final repository state.

## 9.2 Exploit Tests

Eight exploit test files are present under `test/exploits/`.

| Finding | Exploit test |
|---|---|
| F-01 | `test/exploits/F01_AccessControl.t.sol` |
| F-02 | `test/exploits/F02_ManipulableOracle.t.sol` |
| F-03 | `test/exploits/F03_UninitializedOracle.t.sol` |
| F-04 | `test/exploits/F04_UnitMismatch.t.sol` |
| F-05 | `test/exploits/F05_BrokenLiquidation.t.sol` |
| F-06 | `test/exploits/F06_ParameterBounds.t.sol` |
| F-07 | `test/exploits/F07_InterestPrecision.t.sol` |
| F-08 | `test/exploits/F08_UnsafeEthHandling.t.sol` |

These tests demonstrate weaknesses in the vulnerable baseline. Passing exploit tests against that baseline is evidence that the PoCs execute as expected; it does not demonstrate that the vulnerable implementation is secure.

## 9.3 Secured Regression Tests

Dedicated secured regression test files are present for the detailed F-04, F-05, and F-07 cases below. The complete test suite also includes secured regression coverage for F-01, F-02, F-03, F-06, and F-08:

| Finding | Test file |
|---|---|
| F-04 | `test/secured/F04_UnitMismatch_Secured.t.sol` |
| F-05 | `test/secured/F05_BrokenLiquidation_Secured.t.sol` |
| F-07 | `test/secured/F07_InterestPrecision_Secured.t.sol` |

The shared attack contract `src/attacks/EcoLend_Attaquant.sol` also contains the F-04, F-05, and F-07 attack entry points. Dedicated tests exercise those attack paths against the vulnerable implementation and verify that the secured implementation rejects the corresponding attempts. The F-07 shared-attacker test demonstrates fractional interest loss after repeated zero-value repayment/accrual calls on the vulnerable contract; the secured resistance test verifies that the zero-value call is rejected and relevant state remains unchanged.

The complete local test suite passed on the verified main branch state.

## 9.4 Invariant Testing

The repository includes:

`test/invariant/EcoLendInvariant.t.sol`

The project uses invariant testing to evaluate protocol-wide accounting and borrowing properties over sequences of actions.

The core security objectives include:

- Protocol ETH holdings must cover accounted obligations under the defined accounting model.
- A position must not borrow beyond its permitted collateralization limit.
- Protocol operations must preserve the consistency of internal accounting.

The invariant suite was executed with four invariants, 256 runs per invariant, and zero reverts. The handler actions, assumptions, and constraints are defined in `test/invariant/EcoLendInvariant.t.sol`; the reported result is specific to the tested configuration and commit.

## 9.5 Fork Testing

The repository includes `test/fork/ChainlinkOracleFork.t.sol`. The three fork tests were executed separately with `MAINNET_RPC_URL` set to the public Ethereum RPC endpoint. All three passed: live ETH/USD feed read, stale-price rejection after a time warp, and nonzero feed-constant check. The reported feed value was read at the fork block used by that run; it is not presented as a current market quote.

The fork suite was configured and executed successfully for this verification. The ordinary full-suite run skips the two live fork-dependent tests when `MAINNET_RPC_URL` is not set; those tests were then run explicitly and passed.

## 9.6 Final Test Results

**Status:** Formatting, build, full local tests, invariants, and the separate Chainlink fork suite passed on the verified main branch state.

The following results were recorded for the verified local run on commit `003b924` in December 2026. The fork tests were run separately with the required RPC environment variable.

| Validation | Command | Final result |
|---|---|---|
| Formatting | `forge fmt --check` | Passed |
| Compilation | `forge build --sizes` | Passed |
| Complete test suite | `forge test -vv` | 74 passed, 0 failed, 2 skipped; 20 suites |
| Exploit tests | Included in complete test suite | Passed as part of full suite |
| Secured regression tests | Included in complete test suite | Passed as part of full suite |
| Invariant tests | `forge test --match-path 'test/invariant/*.t.sol' -vvv` | 4 invariants passed; 256 runs each; 0 reverts |

The verified local run was performed on commit `003b924` in December 2026. It completed 20 suites with 74 passed, 0 failed, and 2 skipped. The invariant suite completed four invariants with 256 runs each and no reverts. The two skipped tests in the ordinary run are the live Chainlink fork tests; the separate fork run completed 3 passed, 0 failed, 0 skipped. A GitHub Actions run for the same reported project workflow was also green; its Foundry summary showed 71 passed, 0 failed, and 2 skipped. The different totals are recorded separately because they are from distinct execution contexts and must not be combined.

---

# 10. Static Analysis and Continuous Integration

## 10.1 CI Workflow

The repository defines its GitHub Actions workflow in:

`.github/workflows/ci.yml`

The inspected workflow includes three jobs.

| Job | Tool | Main purpose |
|---|---|---|
| Foundry | Foundry | Formatting, compilation, and automated tests |
| Static analysis | Slither | Solidity static analysis |
| Security lint | Solhint | Solidity linting |

The workflow is configured to run on pushes and pull requests targeting `main`, as well as manual workflow dispatches.

## 10.2 Foundry Checks

The Foundry job runs:

```bash
forge fmt --check
forge build --sizes
forge test -vvv
```

These steps check formatting, compilation, contract sizes, and automated test execution.

## 10.3 Slither

The Slither job generates Markdown and SARIF reports.

The inspected workflow uses:

```bash
slither . --config-file slither.config.json --fail-none --checklist
```

The `--fail-none` option means that detected findings do not automatically fail the job.

Consequently, a successful job must not be interpreted as proof that Slither detected no issues.

## 10.4 Solhint

The Solhint job generates a text report.

The inspected workflow uses a command that ends with:

```bash
|| true
```

This makes lint findings non-blocking for the workflow.

Solhint output must therefore be reviewed separately.

## 10.5 Static Analysis Review

| Tool | Report | Review status |
|---|---|---|
| Slither | Markdown and SARIF output | Job succeeded; 57 detector results reported and triaged below |
| Solhint | Text output | Job succeeded; 333 warnings, 0 errors |
| Foundry | Build and test logs | CI job succeeded; local verification also passed |

The review distinguishes successful tool execution from the findings each tool reports. Findings are assessed in context and classified as reviewed, accepted, mitigated, or requiring further investigation; a green CI job does not imply a zero-finding scan.

### Recorded static-analysis output and triage

- **Slither:** 17 contracts analyzed with 101 detectors; 57 detector results were reported. The workflow uses `--fail-none`, so findings do not fail the job. The reported categories include arbitrary ETH sends, strict equality comparisons, uninitialized-local warnings, an unused Chainlink tuple return, missing zero checks in the vulnerable baseline, timestamp usage, low-level calls, missing inheritance, naming conventions, reentrancy patterns in the vulnerable baseline, unindexed event addresses, and array-length caching suggestions.
- **Solhint:** 333 warnings and 0 errors. The warnings include documentation/NatSpec, naming, gas/style recommendations, function length, explicit typing, and import-path recommendations. The CI command ends with `|| true`, so warnings are non-blocking.
- Several Slither observations are expected or require contextual interpretation: findings on `EcoLend_vulnerable.sol` relate to the intentionally vulnerable baseline; low-level calls in the attacker and secured ETH-transfer helper are deliberate patterns requiring manual review; timestamp use is required by interest accrual and oracle freshness logic; strict equality checks are used for exact zero/state conditions.
- Slither's `uninitialized-local` report for the interest accumulator and current rate was reviewed against the secured interest-accrual flow: the accumulator intentionally starts at zero, and the rate is obtained from the constructor-created initial checkpoint before a user's first accrual interval. This was treated as a contextual false positive for the tested state.
- The `unused-return` report concerns the unused `startedAt` value returned by Chainlink `latestRoundData()`; the implementation validates the answer, update timestamp, round ID, and `answeredInRound`.
- These triage notes do not mean every detector result is universally harmless. Re-review them if the relevant code changes. No claim is made that Slither reported zero findings.

## 10.6 CI Evidence

The inspected GitHub Actions run completed successfully for all three jobs (Foundry, Slither, and Solhint) on the `main` branch at commit `003b924`. The Foundry job summary recorded 71 passed, 0 failed, and 2 skipped for that CI execution. The local run recorded separately in Section 9.6 recorded 74 passed, 0 failed, and 2 skipped. The separate Chainlink fork run passed all 3 tests. These figures are retained as separate run results rather than combined.

The CI run also emitted Node.js dependency deprecation notices from GitHub Actions tooling. These are workflow-maintenance notices, not Solidity compilation or test failures.

---

# 11. Limitations and Assumptions

The following limitations apply to this assessment:

- The review is limited to the repository version and components included in the defined scope.
- Third-party dependency internals are not independently audited.
- Mainnet deployment and production operation are not assessed.
- Static-analysis tools may produce false positives and false negatives.
- Passing tests demonstrate behavior under tested scenarios, not the absence of all vulnerabilities.
- Fuzz and invariant results depend on their configuration, handlers, assumptions, and execution coverage.
- Chainlink fork tests were executed successfully in a separate run; the ordinary suite skips the live tests when the RPC environment variable is absent.
- Final remediation claims depend on the final merged source code and corresponding validation evidence.

---

# 12. Conclusion and Recommendations

## 12.1 Conclusion

The assessment identified eight security findings in the vulnerable EcoLend implementation.

The findings cover access control, oracle security, initialization, arithmetic and unit normalization, liquidation logic, parameter validation, interest precision, and ETH handling.

Exploit PoC tests are present for all eight findings. Secured regression coverage is present across all eight findings, including shared attacker-contract resistance tests for F-04, F-05, and F-07. The repository also includes an invariant test suite.

The secured implementation was tested on the verified main branch state. The local Foundry suite completed with 74 passed, 0 failed, and 2 skipped; the separate Chainlink fork suite completed with 3 passed, 0 failed, and 0 skipped. GitHub Actions jobs completed successfully. Slither and Solhint did report findings and warnings, which are not treated as zero-result scans and are summarized below.

**Final security conclusion:** The eight identified findings have corresponding remediation and regression coverage in the tested repository state, and the recorded validation runs passed. This conclusion is limited to the scope, assumptions, test scenarios, and static-analysis triage documented in this report; it is not a guarantee of absence of vulnerabilities and is not an independent third-party certification.

## 12.2 Recommendations

Before considering the project complete:

1. Preserve the verified source state and retain the regression evidence for all eight findings.
2. Retain the merged remediation history and keep the project branch protected and reviewed.
3. Re-run the complete Foundry suite after any subsequent code changes.
4. Re-run invariant tests after changes to protocol accounting or handlers.
5. Continue triaging Slither and Solhint findings; address security-relevant findings and document accepted style or design warnings.
6. Re-run the Chainlink fork tests with a reliable RPC endpoint when oracle integration changes.
7. Preserve the verified commit hash and CI artifacts with the final deliverables.
8. Keep the remediation matrix synchronized with any future code changes.
9. Review the final report and presentation for consistency before submission.
10. Obtain an independent review before any production deployment or handling of real user funds.

---

# 13. Appendices

## Appendix A — Relevant Repository Structure

```text
Solvent/
├── .github/
│   └── workflows/
│       └── ci.yml
├── audit/
│   ├── findings/
│   │   ├── F-01-access-control.md
│   │   ├── F-02-manipulable-oracle.md
│   │   ├── F-03-uninitialized-oracle.md
│   │   ├── F-04-unit-mismatch.md
│   │   ├── F-05-broken-liquidation.md
│   │   ├── F-06-parameter-bounds.md
│   │   ├── F-07-interest-precision.md
│   │   └── F-08-unsafe-eth-handling.md
│   └── report/
│       ├── FINAL-AUDIT-REPORT.md
│       └── FINAL-AUDIT-REPORT.pdf
├── docs/
├── scripts/
│   └── generate_report.py
├── src/
│   ├── attacks/
│   ├── interfaces/
│   ├── secured/
│   └── vulnerable/
└── test/
    ├── exploits/
    ├── fork/
    ├── fuzz/
    ├── invariant/
    └── secured/
```

*This is a relevant high-level structure, not an exhaustive listing of every repository file.*

## Appendix B — Useful Development Commands

### Formatting

```bash
forge fmt
forge fmt --check
```

### Compilation

```bash
forge build
forge build --sizes
```

### Complete test suite

```bash
forge test -vvv
```

### Exploit tests

```bash
forge test --match-path 'test/exploits/*.t.sol' -vvv
```

### Secured regression tests

```bash
forge test --match-path 'test/secured/*.t.sol' -vvv
```

### Invariant tests

```bash
forge test --match-path 'test/invariant/*.t.sol' -vvv
```

### PDF generation

```bash
python scripts/generate_report.py
```

## Appendix C — Important Project Files

| File | Purpose |
|---|---|
| `foundry.toml` | Foundry configuration |
| `.github/workflows/ci.yml` | Continuous integration workflow |
| `slither.config.json` | Slither configuration |
| `src/vulnerable/EcoLend_vulnerable.sol` | Vulnerable baseline |
| `src/secured/EcoLend_Securise.sol` | Secured implementation |
| `src/attacks/EcoLend_Attaquant.sol` | Attack demonstrations |
| `src/interfaces/IEcoLend.sol` | Shared interface |
| `test/invariant/EcoLendInvariant.t.sol` | Invariant tests |
| `scripts/generate_report.py` | Markdown-to-PDF generator |
| `audit/report/FINAL-AUDIT-REPORT.md` | Audit report source |
| `audit/report/FINAL-AUDIT-REPORT.pdf` | Generated audit report |

## Appendix D — Individual Finding Documents

- `audit/findings/F-01-access-control.md`
- `audit/findings/F-02-manipulable-oracle.md`
- `audit/findings/F-03-uninitialized-oracle.md`
- `audit/findings/F-04-unit-mismatch.md`
- `audit/findings/F-05-broken-liquidation.md`
- `audit/findings/F-06-parameter-bounds.md`
- `audit/findings/F-07-interest-precision.md`
- `audit/findings/F-08-unsafe-eth-handling.md`

---

**End of Final Report — Solvent EcoLend Security Audit Report**