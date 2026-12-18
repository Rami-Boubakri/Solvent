# F-01 Walkthrough — Missing Access Control on Admin Functions

## What we built
1. `audit/findings/F-01-access-control.md` — the formal audit finding write-up matching every field required by Step 1 and Step 2 of the EcoLend assignment (location, category, severity, OWASP SC01:2025, attack scenario, observed state, PoC command, recommendation).
2. `test/exploits/F01_AccessControl.t.sol` — a Foundry exploit suite with 4 automated tests proving that an unprivileged attacker can exploit every unprotected admin function in `EcoLend_vulnerable.sol`.

## Why the vulnerability exists
In `EcoLend_vulnerable.sol`:
- Line 6 declares `address public proprietaire;` and line 32 sets `proprietaire = msg.sender;` inside `constructor()`.
- However, `proprietaire` is **never read or checked** anywhere in the contract. There is no `onlyOwner` modifier and no `require(msg.sender == proprietaire)`.
- As a result, all 6 admin functions (lines 167–194) are wide open to any caller on Ethereum.

## How the Foundry exploit test works
- **`setUp()`** runs automatically before each test so every test starts from a clean blockchain state:
  - `makeAddr("...")` creates deterministic test addresses (`owner`, `victim`, `attacker`, `fakeOracle`).
  - `vm.prank(owner)` makes the very next call come from `owner`, so `owner` deploys `EcoLend` and becomes `proprietaire`.
  - `vm.deal(victim, 10 ether)` gives `victim` 10 ETH, and `victim` calls `deposerGarantie{ value: 10 ether }()`.
- **`test_attackerCanDrainAllFunds()`**: `attacker` (who has 0 ETH and is not `owner`) calls `retirerFondsAdmin(10 ether)`. The contract sends all 10 ETH to `attacker`. Crucially, `retirerFondsAdmin` never updates `garantieDeposee[victim]` or `totalGarantie`, so the contract balance is `0` while accounting still claims `10 ether` — proving total insolvency.
- **`test_attackerCanTakeOwnership()`**: `attacker` calls `transfererPropriete(attacker)` and permanently replaces `owner` as `proprietaire`.
- **`test_attackerCanHijackOracle()`**: `attacker` calls `modifierOracle(fakeOracle)` and swaps the price feed to a malicious contract (the entry point for F-02).
- **`test_attackerCanTamperParameters()`**: using `vm.startPrank(attacker)` / `vm.stopPrank()` (which spoofs multiple consecutive calls), `attacker` sets `seuilLiquidation = 1`, `ratioEmpruntMax = 100`, and `tauxInteretAnnuel = 1000`.

## Key points for the oral defense
- **Why is this Critical?** Zero preconditions beyond any ETH sitting in the contract; one transaction drains 100% of funds.
- **Why `Ownable2Step` instead of plain `Ownable`?** Plain `Ownable` transfers ownership in one transaction, so a typo in the new address permanently bricks admin control. `Ownable2Step` requires the new owner to call `acceptOwnership()`.
- **Why is `onlyOwner` alone not enough for `retirerFondsAdmin`?** Even if restricted to `owner`, an admin function that can withdraw arbitrary ETH lets a compromised or malicious owner rug-pull user collateral. The secured contract must protect user collateral (`totalGarantie`) from admin withdrawal.