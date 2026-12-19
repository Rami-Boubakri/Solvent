# Shared Contract Skeletons — Architecture & Ownership Split

## Why We Built This Skeleton First
Before writing the full exploit contract (`EcoLend_Attaquant.sol`) and hardened protocol (`EcoLend_Securise.sol`), we lock down their shared interfaces, state variables, custom errors, and section boundaries in one PR. This guarantees:
1. **Zero merge conflicts** when Rami and Rayen implement their assigned findings in parallel.
2. **ABI compatibility between Step 2 and Step 4**: because `EcoLendAttaquant` targets `IEcoLend`, the exact same attack contract runs against `EcoLend_vulnerable.sol` (Step 2) and `EcoLend_Securise.sol` (Step 4 resistance testing) without rewriting attack logic.
3. **CI stays green from day one**: all three contracts compile cleanly with `solc 0.8.20`, pass `forge fmt --check`, and satisfy Solhint rules.

## File Overview
- `src/interfaces/IEcoLend.sol`: Shared ABI covering all getters, core user flows, view helpers, and admin functions.
- `src/attacks/EcoLend_Attaquant.sol`: One attack entry point per finding (`attackF01_*` through `attackF08_*`), gated by `onlyAttacker`.
- `src/secured/EcoLend_Securise.sol`: Hardened EcoLend inheriting OpenZeppelin v5 `Ownable2Step`, `ReentrancyGuard`, and `Pausable`, plus Chainlink `AggregatorV3Interface`.

## Parallel Ownership Split
| Area | Owner | Findings |
|---|---|---|
| Constructor & Oracle (`constructor`, `obtenirPrixETH`, `modifierOracle`) | Rami | F-02, F-03 |
| Admin Access Control & Parameter Bounds (`modifier*`, `transfererPropriete`, `retirerFondsAdmin`, `pause`/`unpause`) | Rami | F-01, F-06 |
| Safe ETH Handling (`_safeTransferETH`, `receive()`) — finalized last | Rami | F-08 |
| Core User Flows (`deposerGarantie`, `retirerGarantie`, `emprunter`, `rembourserEmprunt`, `_appliquerInterets`, `obtenirValeur*`) | Rayen | F-04, F-07 |
| Liquidation Engine (`liquiderPosition`) | Rayen | F-05 |

## Oral Defense Talking Points
- **Why `Ownable2Step` instead of `Ownable`?** Single-step ownership transfer risks bricking admin control forever if a typo address is passed; two-step requires the new owner to explicitly call `acceptOwnership()`.
- **Why `IEcoLend` with `proprietaire()` alias?** The assignment requires preserving all original EcoLend features and reusing the same attack contract in Step 4. Exposing `proprietaire() -> owner()` keeps 100% ABI parity while using battle-tested OpenZeppelin storage under the hood.
- **Why custom errors instead of string `require` messages?** Lower deployment and runtime gas, structured revert selectors for Foundry `vm.expectRevert(EcoLendSecurise.ZeroAddress.selector)` assertions, and cleaner resistance test documentation.