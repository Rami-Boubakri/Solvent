# Hardened Admin, Oracle & ETH Handling (`EcoLend_Securise.sol`) — Walkthrough

## What Was Built
This PR completes the remaining half of `src/secured/EcoLend_Securise.sol` — remediating **F-01, F-02, F-03, F-06, and F-08** — alongside `src/mocks/MockChainlinkAggregator.sol` and a 10-test verification suite (including two 1,000-run fuzz tests) in `test/secured/EcoLendSecurise_AdminOracleEth.t.sol`.

## Finding-by-Finding Remediation Summary
- **F-01 (Access Control):** Every admin setter (`modifierSeuilLiquidation`, `modifierRatioEmprunt`, `modifierTauxInteret`, `modifierOracle`, `transfererPropriete`, `retirerFondsAdmin`, `pause`/`unpause`) is protected by OpenZeppelin v5 `Ownable2Step` (`onlyOwner`). Ownership transfers require explicit `acceptOwnership()` from the new owner, and `retirerFondsAdmin()` is restricted to genuine protocol surplus (`address(this).balance - totalGarantie`) so user collateral can never be touched.
- **F-02 (Manipulable Oracle):** `obtenirPrixETH()` reads `AggregatorV3Interface.latestRoundData()` and rejects non-contract feeds, `answer <= 0`, stale timestamps (`> 1 hour`), and incomplete rounds (`answeredInRound < roundId`).
- **F-03 (Uninitialized Oracle):** Constructor rejects `address(0)` at deployment; `modifierOracle()` rejects both `address(0)` and EOAs (`code.length == 0`).
- **F-06 (Parameter Bounds):** Enforces `MIN_LIQUIDATION_THRESHOLD (50) <= seuilLiquidation <= MAX_LIQUIDATION_THRESHOLD (95)`, `MIN_BORROW_RATIO (10) <= ratioEmpruntMax <= MAX_BORROW_RATIO (80)`, `tauxInteretAnnuel <= MAX_ANNUAL_INTEREST_RATE (50)`, and the strict solvency invariant `ratioEmpruntMax < seuilLiquidation`.
- **F-08 (Unsafe ETH Handling):** `_safeTransferETH()` uses low-level `.call{ value: amount }("")` with `ReentrancyGuard` + Checks-Effects-Interactions, restoring full compatibility with Safe multisigs and EIP-4337 smart-contract wallets. `receive()` reverts with `DirectEthNotAllowed()` to prevent unaccounted ETH drift.

## Oral Defense Talking Points
- **Why restrict `retirerFondsAdmin()` to surplus only?** Even with `onlyOwner`, letting an admin drain user collateral creates a centralization rug-pull risk. Capping withdrawals to `address(this).balance - totalGarantie` guarantees depositors can always withdraw 100% of their principal.
- **Why check `answeredInRound < roundId` and `updatedAt` on Chainlink?** A Chainlink feed can stall during extreme congestion or return stale round data; checking all four conditions (`code.length > 0`, `answer > 0`, `updatedAt` within 1 hour, `answeredInRound >= roundId`) follows Chainlink's official production security checklist.