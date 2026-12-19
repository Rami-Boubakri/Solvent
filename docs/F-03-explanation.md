# F-03 Walkthrough — Oracle Initialized to `address(0)`

## What we built
1. `audit/findings/F-03-uninitialized-oracle.md` — formal audit sheet for F-03 (High, OWASP SC10:2025, exact EVM `staticcall` mechanics, impact, attack scenario, recommendation).
2. `test/exploits/F03_UninitializedOracle.t.sol` — 5 Foundry tests (4 deterministic + 1 fuzz test across 1,000 deposit amounts) with NatSpec headers, `console2` telemetry, and explicit revert checks.

## Why the vulnerability exists (important EVM detail)
In `EcoLend_vulnerable.sol`:
- Line 34 sets `oraclePrix = address(0);` inside `constructor()`.
- A common misconception is that calling `address(0)` fails immediately with `"Oracle call failed"`. **In the EVM, that is false:** a low-level `staticcall` (or `call`) to any address with no deployed bytecode (`code.length == 0`) returns `succes = true` and `data = ""` (0 bytes).
- Because `succes` is `true`, `require(succes, "Oracle call failed")` (L127) passes silently. Then `abi.decode(data, (uint))` (L129) tries to read 32 bytes from an empty buffer and reverts with empty revert data (`bytes("")`).
- Meanwhile, `deposerGarantie()` (L41–L45) never calls the oracle, so users can deposit ETH into a broken contract and immediately find their funds trapped.

## How the 5 Foundry tests work
- **`test_oracleIsZeroAfterDeploymentAndStaticcallReturnsEmptyData()`**: inspects `oraclePrix()`, runs a raw `staticcall` to `address(0)` to prove `rawSuccess == true` and `rawData.length == 0`, and asserts `obtenirPrixETH()` reverts with empty bytes (`bytes("")`).
- **`test_depositedCollateralIsTrapped()`**: victim deposits `5 ETH` via `deposerGarantie()` (succeeds), then calls `retirerGarantie(1 ether)` (reverts), proving all `5 ETH` are locked.
- **`test_coreProtocolFunctionsAreBricked()`**: proves `obtenirValeurGarantie`, `emprunter`, and `liquiderPosition` all revert on a fresh deployment.
- **`test_attackerFrontRunsOracleInitialization()`**: proves that leaving initialization to a second post-deployment transaction creates a front-running window where an attacker calls `modifierOracle()` before the owner does (chaining F-03 + F-01).
- **`testFuzz_anyDepositAmountGetsTrappedOnFreshDeployment(uint256 depositAmount)`**: runs 1,000 random deposit amounts (`1 wei` to `100 ETH`) to prove every deposit succeeds and every withdrawal reverts.

## Key points for the oral defense
- **Why does `require(succes, "Oracle call failed")` NOT trigger?** Because EVM low-level calls to codeless addresses (`address(0)`, EOAs) always return `success = true` with empty return data. That's why Solidity high-level interface calls (`AggregatorV3Interface(oracle).latestRoundData()`) automatically emit an `extcodesize > 0` check, whereas raw `staticcall` does not.
- **How do we fix it in `EcoLend_Securise.sol`?** Accept `address initialOracle` in the constructor, reject `address(0)` and `initialOracle.code.length == 0`, and perform a live sanity check on `latestRoundData()` at deployment so the contract can never be deployed in a broken state.