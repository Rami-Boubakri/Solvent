# `EcoLend_Attaquant.sol` (Rami's Attacks: F-01, F-02, F-03, F-06, F-08) — Walkthrough

## What Was Built
Implements all 7 of Rami's attack entry points in `src/attacks/EcoLend_Attaquant.sol` against the shared `IEcoLend` interface, plus an 8-test end-to-end verification suite in `test/exploits/EcoLendAttaquant_Exploits.t.sol` proving every attack succeeds on `EcoLend_vulnerable.sol`.

## Attack Functions Implemented
1. `attackF01_takeOwnership()` — Calls unprotected `transfererPropriete(ATTACKER)` to steal admin ownership.
2. `attackF01_drainAdminFunds(amount)` — Calls unprotected `retirerFondsAdmin(amount)` and forwards stolen ETH to `ATTACKER`.
3. `attackF01_hijackOracle(maliciousOracle)` — Calls unprotected `modifierOracle()` to swap in an attacker-controlled price feed.
4. `attackF02_inflateOracleAndDrain(maliciousOracle, fakePrice, borrowAmount)` — Atomically hijacks the oracle, sets an inflated ETH price, deposits dust collateral (`0.01 ETH`), borrows the entire protocol liquidity, and forwards profits to `ATTACKER`.
5. `attackF03_frontRunOracleInit(maliciousOracle)` — Exploits the uninitialized `oraclePrix == address(0)` deployment window to set the oracle before the legitimate owner can.
6. `attackF06_setInvalidParameters(newSeuil, newRatio, newTaux)` — Sets inverted/unbounded risk parameters (`0`, `10_000`, `1_000_000`) to break protocol solvency and DoS withdrawals.
7. `attackF08_sendDirectEth()` — Sends raw ETH to `receive()` to create unaccounted balance drift (`address(target).balance > totalGarantie`).

## Oral Defense Talking Points
- **Why does `EcoLendAttaquant` target `IEcoLend` instead of `EcoLend` directly?** Because Step 4 of the assignment requires running the *exact same* attack contract against `EcoLend_Securise.sol`. Targeting `IEcoLend` guarantees a fair apples-to-apples comparison between Step 2 (attacks succeed) and Step 4 (every attack reverts).
- **Why gate every attack with `onlyAttacker`?** Prevents front-running of the exploit contract itself on-chain, following standard real-world PoC hygiene.