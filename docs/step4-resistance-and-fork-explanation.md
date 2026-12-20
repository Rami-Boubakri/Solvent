# Step 4 Resistance Testing & Chainlink Mainnet-Fork Verification — Walkthrough

## What Was Built
1. **`test/secured/EcoLendAttaquant_Resistance.t.sol`** (7 tests): Reuses the exact same `EcoLendAttaquant` contract from Step 2 against `EcoLendSecurise`, proving that every single attack for **F-01, F-02, F-03, F-06, and F-08** now reverts with its exact custom error and leaves all protocol state untouched.
2. **`test/fork/ChainlinkOracleFork.t.sol`** (3 tests): Connects `EcoLendSecurise` to the real Ethereum Mainnet Chainlink ETH/USD price feed (`0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419`), verifies live `obtenirPrixETH()` reads, and proves `StaleOraclePrice` triggers when the feed ages past `MAX_ORACLE_STALENESS` (1 hour).

## Before vs. After Resistance Matrix (Step 2 vs. Step 4)
| Finding | Attack Entry Point | Step 2 (`EcoLend_vulnerable`) | Step 4 (`EcoLend_Securise`) |
|---|---|---|---|
| F-01 | `attackF01_takeOwnership()` | Succeeded — attacker became `proprietaire` | Reverted (`OwnableUnauthorizedAccount`) |
| F-01 | `attackF01_drainAdminFunds()` | Succeeded — drained 100% of protocol ETH | Reverted (`OwnableUnauthorizedAccount`) |
| F-01 | `attackF01_hijackOracle()` | Succeeded — replaced oracle | Reverted (`OwnableUnauthorizedAccount`) |
| F-02 | `attackF02_inflateOracleAndDrain()` | Succeeded — drained 10 ETH with 0.01 ETH | Reverted (`OwnableUnauthorizedAccount`) |
| F-03 | `attackF03_frontRunOracleInit()` | Succeeded — front-ran `address(0)` oracle | Reverted (`OwnableUnauthorizedAccount`) + atomic constructor init |
| F-06 | `attackF06_setInvalidParameters()` | Succeeded — set `0 / 10000 / 1000000` | Reverted (`OwnableUnauthorizedAccount`) + strict bounds |
| F-08 | `attackF08_sendDirectEth()` | Succeeded — 2 ETH unaccounted drift | Reverted (`DirectEthNotAllowed` via `DirectEthFailed`) |

## How to Run the Live Mainnet-Fork Demo (Oral Defense)
Run `MAINNET_RPC_URL=https://ethereum-rpc.publicnode.com forge test --match-path test/fork/ChainlinkOracleFork.t.sol -vv` in Git Bash.

When `MAINNET_RPC_URL` is unset (such as in GitHub Actions CI), the fork tests call `vm.skip(true)` automatically so CI never breaks on external RPC rate limits.