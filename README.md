# Solvent — EcoLend Smart Contract Security Audit

[![CI](https://github.com/Rami-Boubakri/Solvent/actions/workflows/ci.yml/badge.svg)](https://github.com/Rami-Boubakri/Solvent/actions/workflows/ci.yml)
[![Solidity](https://img.shields.io/badge/Solidity-0.8.20-363636?logo=solidity)](https://docs.soliditylang.org/)
[![Foundry](https://img.shields.io/badge/Built%20with-Foundry-FFDB1C.svg)](https://book.getfoundry.sh/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**Solvent** is a full-lifecycle smart contract security audit, exploit proof-of-concept suite, and hardened protocol rewrite of **EcoLend**, a DeFi ETH-collateralized lending protocol.

The engagement covers manual code review, static analysis (Slither & Solhint), Foundry exploit PoCs, fuzzing, stateful invariant testing, live Ethereum Mainnet Chainlink oracle fork verification, and a formal audit report ([Markdown](audit/report/FINAL-AUDIT-REPORT.md) | [PDF](audit/report/FINAL-AUDIT-REPORT.pdf)).

---

## Audit Findings Summary

| ID | Severity | Title | Affected Component | Report | Exploit PoC | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **F-01** | **Critical** | Missing Access Control on Admin Functions | `modifierParametres`, `modifierTauxInteret`, `retirerFondsAdmin` | [F-01](audit/findings/F-01-access-control.md) | [`F01_AccessControl.t.sol`](test/exploits/F01_AccessControl.t.sol) | Fixed in `EcoLend_Securise` |
| **F-02** | **Critical** | Manipulable Price Oracle & Unchecked External Call | `obtenirPrixETH` | [F-02](audit/findings/F-02-manipulable-oracle.md) | [`F02_ManipulableOracle.t.sol`](test/exploits/F02_ManipulableOracle.t.sol) | Fixed in `EcoLend_Securise` |
| **F-03** | **High** | Uninitialized & Unvalidated Oracle Address | `constructor`, `obtenirPrixETH` | [F-03](audit/findings/F-03-uninitialized-oracle.md) | [`F03_UninitializedOracle.t.sol`](test/exploits/F03_UninitializedOracle.t.sol) | Fixed in `EcoLend_Securise` |
| **F-04** | **Critical** | Collateral / Debt Unit Mismatch (Wei vs. ETH) | `emprunter`, `obtenirValeurGarantie` | [F-04](audit/findings/F-04-unit-mismatch.md) | [`F04_UnitMismatch.t.sol`](test/exploits/F04_UnitMismatch.t.sol) | Fixed in `EcoLend_Securise` |
| **F-05** | **Critical** | Broken Liquidation Accounting & Zero-Debt Seizure | `liquiderPosition` | [F-05](audit/findings/F-05-broken-liquidation.md) | [`F05_BrokenLiquidation.t.sol`](test/exploits/F05_BrokenLiquidation.t.sol) | Fixed in `EcoLend_Securise` |
| **F-06** | **Medium** | Missing Parameter Bounds & Inverted Risk Thresholds | `modifierParametres`, `modifierTauxInteret` | [F-06](audit/findings/F-06-parameter-bounds.md) | [`F06_ParameterBounds.t.sol`](test/exploits/F06_ParameterBounds.t.sol) | Fixed in `EcoLend_Securise` |
| **F-07** | **Low** | Interest Precision Loss & Retroactive Rate Drift | `appliquerInterets`, `modifierTauxInteret` | [F-07](audit/findings/F-07-interest-precision.md) | [`F07_InterestPrecision.t.sol`](test/exploits/F07_InterestPrecision.t.sol) | Fixed in `EcoLend_Securise` |
| **F-08** | **Low** | Unsafe ETH Transfers (`transfer()`) & Unaccounted ETH | `retirerGarantie`, `emprunter`, `liquiderPosition`, `retirerFondsAdmin`, `receive` | [F-08](audit/findings/F-08-unsafe-eth-handling.md) | [`F08_UnsafeEthHandling.t.sol`](test/exploits/F08_UnsafeEthHandling.t.sol) | Fixed in `EcoLend_Securise` |

---

## Core Deliverables

| Deliverable | Path | Description |
| :--- | :--- | :--- |
| **Vulnerable Contract** | [`src/vulnerable/EcoLend_vulnerable.sol`](src/vulnerable/EcoLend_vulnerable.sol) | Original audited target contract (with minimal compilation note `A-01`). |
| **Exploit Contract** | [`src/attacks/EcoLend_Attaquant.sol`](src/attacks/EcoLend_Attaquant.sol) | Unified attacker contract demonstrating live exploits against `EcoLend_vulnerable` and verified resistance against `EcoLend_Securise`. |
| **Hardened Contract** | [`src/secured/EcoLend_Securise.sol`](src/secured/EcoLend_Securise.sol) | Remediated protocol implementing `Ownable2Step`, `ReentrancyGuard`, Chainlink `AggregatorV3Interface` validation, WAD (`1e18`) unit accounting, `RateCheckpoint` historical interest accrual, strict risk parameter bounds, surplus-only admin withdrawals, and safe `.call` ETH transfers. |
| **Formal Audit Report** | [`audit/report/FINAL-AUDIT-REPORT.md`](audit/report/FINAL-AUDIT-REPORT.md) / [`.pdf`](audit/report/FINAL-AUDIT-REPORT.pdf) | Comprehensive security assessment, PoC evidence, remediation matrix, and verification results. |

---

## Repository Structure

```text
Solvent/
├── src/
│   ├── vulnerable/       # EcoLend_vulnerable.sol (audited target)
│   ├── attacks/          # EcoLend_Attaquant.sol (unified exploit contract)
│   ├── secured/          # EcoLend_Securise.sol (hardened implementation)
│   ├── interfaces/       # IEcoLend.sol shared interface
│   └── mocks/            # MaliciousOracle.sol & MockChainlinkAggregator.sol
├── test/
│   ├── exploits/         # Per-finding PoCs (F-01..F-08) & EcoLendAttaquant suite
│   ├── secured/          # Remediation unit, fuzz, and attack-resistance tests
│   ├── invariant/        # Stateful invariant suite (256 runs x 50 depth)
│   └── fork/             # Live Ethereum Mainnet Chainlink ETH/USD fork tests
├── audit/
│   ├── findings/         # Individual structured finding write-ups (F-01..F-08)
│   └── report/           # FINAL-AUDIT-REPORT.md & FINAL-AUDIT-REPORT.pdf
├── docs/                 # Architecture notes & step-by-step technical walkthroughs
├── scripts/              # generate_report.py (Markdown -> PDF report generator)
└── .github/workflows/    # CI pipeline (Foundry fmt/build/test, Slither, Solhint)
```

---

## Quick Start

### Prerequisites
- [Foundry](https://book.getfoundry.sh/getting-started/installation) (`forge`, `cast`, `anvil`)
- Git (with submodules enabled)
- Python 3.11+ (optional, for Slither and PDF report generation)

### 1. Clone & Build

```bash
git clone --recursive https://github.com/Rami-Boubakri/Solvent.git
cd Solvent
forge build --sizes
```

### 2. Run the Test Suite

```bash
# Run all unit, exploit, secured, fuzz (1,000 runs), and invariant tests
forge test -vvv

# Check formatting
forge fmt --check

# Run only the stateful invariant suite (256 runs x 50 calls = 12,800 calls per invariant)
forge test --match-path test/invariant/EcoLendInvariant.t.sol -vvv
```

### 3. Run Live Ethereum Mainnet Chainlink Fork Tests

`test/fork/ChainlinkOracleFork.t.sol` validates `EcoLend_Securise` against the live Chainlink Mainnet ETH/USD feed (`0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419`). It skips automatically when `MAINNET_RPC_URL` is unset so offline and CI runs stay green.

```bash
MAINNET_RPC_URL="https://ethereum-rpc.publicnode.com" \
  forge test --match-path test/fork/ChainlinkOracleFork.t.sol -vvv
```

### 4. Static Analysis & Report Generation

```bash
# Run Slither static analysis
slither . --config-file slither.config.json

# Regenerate audit/report/FINAL-AUDIT-REPORT.pdf from Markdown
pip install markdown reportlab
python scripts/generate_report.py
```

---

## Continuous Integration

Every push and pull request targeting `main` runs three automated checks defined in [`.github/workflows/ci.yml`](.github/workflows/ci.yml):
1. **Foundry:** `forge fmt --check`, `forge build --sizes`, and `forge test -vvv` (including 1,000-run fuzzing and 256-run invariant suites).
2. **Slither:** Static vulnerability detection using [`slither.config.json`](slither.config.json).
3. **Solhint:** Solidity linting and style enforcement via [`.solhint.json`](.solhint.json).

---

## Audit Team

- **Rami Boubakri** ([@Rami-Boubakri](https://github.com/Rami-Boubakri)) — F-01, F-02, F-03, F-06, F-08, Chainlink Mainnet fork testing, CI/CD & repository engineering
- **Rayen Houass** ([@RayenHaouas](https://github.com/RayenHaouas)) — F-04, F-05, F-07, stateful invariant suite, formal audit report & PDF pipeline

Conducted as part of the Blockchain & Smart Contract Security engineering module at **TEK-UP University of Digital Sciences**.

---

## Security & License

- Responsible disclosure and security policy: [`SECURITY.md`](SECURITY.md)
- Contributing guidelines: [`CONTRIBUTING.md`](CONTRIBUTING.md)
- Licensed under the [MIT License](LICENSE)