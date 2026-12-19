# F-06 Walkthrough — Missing Bounds on Protocol Parameters

## What we built
1. `audit/findings/F-06-parameter-bounds.md` — formal audit sheet for F-06 (Medium, OWASP SC04:2025, exact line numbers, 4 failure modes, concrete parameter bounds recommendation).
2. `test/exploits/F06_ParameterBounds.t.sol` — 5 Foundry tests (4 deterministic + 1 fuzz test across 1,000 inverted `(ratio, threshold)` pairs) with NatSpec headers, `console2` telemetry, and `stdError` panic checks.

## Why this finding is independent of F-01
Every setter call in `F06_ParameterBounds.t.sol` is executed as **`owner`** (`vm.prank(owner)`), not as an attacker. That proves F-06 is a real **Medium** vulnerability even after F-01 (`onlyOwner`) is fixed: a single admin typo, multisig misconfiguration, or compromised admin key can freeze the protocol or wipe out zero-debt depositors.

## How the 5 Foundry tests work
- **`setUp()`**: deploys `EcoLend` with a `MaliciousOracle(1)` returning price `1`. Using price `1` makes `valeurGarantie == garantieDeposee`, cleanly isolating F-06 from Rayen's F-04 unit-mismatch bug.
- **`test_zeroBorrowRatioFreezesAllWithdrawals()`**: `owner` sets `ratioEmpruntMax = 0`. When `victim` (who has `0` debt!) tries to call `retirerGarantie(1 ether)`, line 52 computes `valeurEmprunt * 100 / ratioEmpruntMax` (`0 / 0`) and reverts with `stdError.divisionError` (`0x12`). All withdrawals are frozen.
- **`test_zeroLiquidationThresholdLiquidatesZeroDebtUser()`**: `owner` sets `seuilLiquidation = 0`. For a user with `0` debt, `ratio = (0 * 100) / 5 ether = 0`. Because `0 >= 0` is true, `liquiderPosition(victim)` succeeds and hands the victim's `5 ETH` deposit to `liquidator`.
- **`test_borrowRatioAbove100AllowsUndercollateralizedLoans()`**: `owner` sets `ratioEmpruntMax = 500` (500% LTV). A borrower deposits `1 ETH` and immediately borrows `5 ETH` from LP funds.
- **`test_unboundedInterestRateExplodesDebtAndOverflows()`**: `owner` sets `tauxInteretAnnuel = 100_000` (100,000% APR). After `vm.warp(block.timestamp + 1 days)`, a `1 ETH` loan jumps past `3.73 ETH`. Setting `type(uint256).max` then triggers `stdError.arithmeticError` (`0x11`) in `appliquerInterets()`, permanently bricking `rembourserEmprunt()`.
- **`testFuzz_settersAcceptInvertedRiskParameters(uint256 ratio, uint256 threshold)`**: tests 1,000 random pairs where `ratio > 100` and `threshold <= 100`, proving the contract never enforces the core DeFi lending invariant `ratioEmpruntMax < seuilLiquidation <= 100`.

## Key points for the oral defense
- **Why is F-06 Medium instead of Critical?** Because once F-01 is fixed, only the trusted `owner` can call these setters. In standard Web3 audit severity matrices (Code4rena, Sherlock, Trail of Bits), admin-only misconfiguration/centralization bugs without a trustless exploit path are rated **Medium**.
- **What is the key lending invariant?** `0 < MIN_BORROW_RATIO <= ratioEmpruntMax < seuilLiquidation <= MAX_LIQUIDATION_THRESHOLD <= 100`. There must always be a healthy safety buffer between maximum borrow LTV (`50%`) and the liquidation threshold (`80%`).