# F-01 Walkthrough — Missing Access Control on Admin Functions

## What we built
1. `audit/findings/F-01-access-control.md` — formal audit finding write-up matching every field required by Step 1 and Step 2 of the EcoLend assignment (location, category, severity, OWASP SC01:2025, attack scenario, observed state, PoC command, recommendation).
2. `test/exploits/F01_AccessControl.t.sol` — industry-standard Foundry exploit PoC (6 tests: 4 deterministic exploit proofs + 2 fuzz tests running 1,000 randomized callers each) with NatSpec headers, `console2` before/after telemetry, `vm.expectEmit` event checks, and explicit assertion messages.

## Why the vulnerability exists
In `EcoLend_vulnerable.sol`:
- Line 6 declares `address public proprietaire;` and line 32 sets `proprietaire = msg.sender;` inside `constructor()`.
- However, `proprietaire` is **never read or checked** anywhere in the contract. There is no `onlyOwner` modifier and no `require(msg.sender == proprietaire)`.
- As a result, all 6 admin functions (lines 167–194) are wide open to any caller on Ethereum.

## How the Foundry exploit test works
- **`setUp()`** runs before every test to create a clean state:
  - `makeAddr(...)` and `vm.label(...)` create readable, labeled addresses (`Owner`, `Victim`, `Attacker`, `MaliciousOracle`, `EcoLend_Vulnerable`) so traces are easy to read.
  - `vm.prank(owner)` deploys `EcoLend` as `owner`.
  - `vm.deal(victim, 10 ether)` funds `victim`, who deposits 10 ETH via `deposerGarantie()`.
- **`test_attackerCanDrainAllFunds()`**: logs `[BEFORE]` and `[AFTER]` balances via `console2.log`, proves `attacker` drains all 10 ETH with one `retirerFondsAdmin()` call, and proves the protocol becomes insolvent (`address(ecoLend).balance < totalGarantie`).
- **`test_attackerCanTakeOwnership()`**: proves `attacker` overwrites `proprietaire` via `transfererPropriete()`.
- **`test_attackerCanHijackOracle()`**: uses `vm.expectEmit` to verify `ParametreModifie("oraclePrix", ...)` is emitted while `attacker` replaces `oraclePrix`.
- **`test_attackerCanTamperParameters()`**: uses `vm.startPrank` / `vm.stopPrank` and `vm.expectEmit` to prove `attacker` can mutate `seuilLiquidation`, `ratioEmpruntMax`, and `tauxInteretAnnuel`.
- **`testFuzz_anyArbitraryAddressCanDrainFunds(address caller)`** & **`testFuzz_anyArbitraryAddressCanTakeOwnership(address caller)`**: Foundry's fuzzer runs each test 1,000 times (configured in `foundry.toml`) with random addresses to prove the bug is not tied to one hardcoded account — *any* non-owner on Ethereum can exploit it. The `vm.assume(...)` guards filter out `owner`, precompiles (`<= 0xff`), and contracts that cannot receive ETH via `.transfer()`.

## Key points for the oral defense
- **Why is this Critical?** Zero preconditions beyond ETH sitting in the contract; one transaction steals 100% of user collateral.
- **Why add fuzz tests to an access-control PoC?** Deterministic tests prove one attacker works; fuzz tests prove the absence of *any* whitelist or role check across 1,000 arbitrary callers.
- **Why `Ownable2Step` instead of plain `Ownable`?** Plain `Ownable` transfers ownership in one call, so a typo in the new address permanently bricks admin control. `Ownable2Step` requires the new owner to accept.
- **Why is `onlyOwner` alone not enough for `retirerFondsAdmin`?** Even if restricted to `owner`, an admin function that withdraws arbitrary ETH creates a rug-pull risk. The secured contract must protect user collateral (`totalGarantie`) from admin withdrawal.