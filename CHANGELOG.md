# Changelog

All notable changes to the **Solvent** (EcoLend Smart Contract Security Audit) repository are documented in this file.

## [1.0.0] - 2026-12-21

### Added
- **Audited Baseline (`src/vulnerable/EcoLend_vulnerable.sol`):** Original EcoLend target contract with minimal compilation fix (`AUDIT NOTE A-01`).
- **Audit Findings (`audit/findings/F-01` through `F-08`):** Structured reports and Foundry exploit proof-of-concept suites covering all 8 vulnerabilities (4 Critical, 1 High, 1 Medium, 2 Low).
- **Unified Attacker Contract (`src/attacks/EcoLend_Attaquant.sol`):** 10 reproducible attack entry points across F-01 through F-08 with corresponding exploit tests and secured-contract resistance tests.
- **Hardened Protocol (`src/secured/EcoLend_Securise.sol`):** Full remediation implementing `Ownable2Step`, `ReentrancyGuard`, `Pausable`, Chainlink `AggregatorV3Interface` validation (positive price, round completeness, 1-hour staleness), WAD (`1e18`) unit normalization, partial liquidation with mandatory repayment and 5% bonus, `RateCheckpoint` historical interest accrual with fractional remainder preservation, strict risk parameter bounds, surplus-only admin withdrawals, and safe `.call` ETH handling.
- **Testing & Verification:** 76 Foundry tests across 20 suites (74 offline passing + 3/3 live Ethereum Mainnet Chainlink fork tests), 1,000-run fuzzing, and 4 stateful invariants (256 runs x 50 depth = 51,200 calls, 0 reverts).
- **Formal Audit Report (`audit/report/FINAL-AUDIT-REPORT.md` & `.pdf`):** Final verified security report plus `scripts/generate_report.py` PDF build pipeline.
- **CI/CD & Documentation:** GitHub Actions workflow (Foundry `fmt`/`build`/`test`, Slither, Solhint), repository templates, `README.md`, `SECURITY.md`, and technical walkthrough docs in `docs/`.