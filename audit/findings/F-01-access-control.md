# [F-01] Missing Access Control on Administrative Functions

| Field | Value |
|---|---|
| **Fault No.** | F-01 |
| **Severity** | Critical |
| **Category** | Access Control |
| **OWASP Reference** | SC01:2025 — Access Control Vulnerabilities |
| **Location** | `src/vulnerable/EcoLend_vulnerable.sol`, contract `EcoLend` — `proprietaire` (L6), `constructor()` (L31–L35), `modifierSeuilLiquidation()` (L167–L170), `modifierRatioEmprunt()` (L172–L175), `modifierTauxInteret()` (L177–L180), `modifierOracle()` (L182–L185), `transfererPropriete()` (L187–L189), `retirerFondsAdmin()` (L192–L194) |
| **Related Issue** | #4 |

## Description
In `EcoLend`, the constructor stores the deployer address in `proprietaire` (L32), but the contract never defines an `onlyOwner` modifier or checks `msg.sender == proprietaire` anywhere. All six administrative functions are `external` with zero authorization checks:

- `modifierSeuilLiquidation(uint)` (L167–L170)
- `modifierRatioEmprunt(uint)` (L172–L175)
- `modifierTauxInteret(uint)` (L177–L180)
- `modifierOracle(address)` (L182–L185)
- `transfererPropriete(address)` (L187–L189)
- `retirerFondsAdmin(uint)` (L192–L194)

Any arbitrary external address can invoke every privileged operation in the protocol.

## Impact
- **Total loss of protocol funds:** Any attacker can call `retirerFondsAdmin(address(ecoLend).balance)` and steal 100% of all ETH held in the contract (including all user collateral) in a single transaction, leaving the protocol permanently insolvent.
- **Complete protocol takeover:** Any attacker can call `transfererPropriete(attacker)` to permanently seize ownership.
- **Oracle hijacking:** Any attacker can call `modifierOracle(maliciousOracle)` to inject an attacker-controlled price feed (enabling F-02).
- **Risk parameter sabotage:** Any attacker can overwrite `seuilLiquidation`, `ratioEmpruntMax`, and `tauxInteretAnnuel` to force mass liquidations, freeze withdrawals, or inflate borrower debt.

## Attack Scenario
- **Objective:** Drain all deposited collateral ETH and hijack protocol administration.
- **Preconditions:** At least one user (`victim`) has deposited ETH via `deposerGarantie()` (e.g., `10 ether`).
- **Steps:**
  1. `victim` deposits `10 ether` via `deposerGarantie()`. Contract ETH balance and `totalGarantie` become `10 ether`.
  2. Unprivileged `attacker` calls `retirerFondsAdmin(10 ether)`.
  3. `attacker` calls `transfererPropriete(attacker)`, `modifierOracle(fakeOracle)`, and the three parameter setters.
- **Observed behavior on vulnerable contract:**
  - Every transaction succeeds with no revert.
  - After `retirerFondsAdmin(10 ether)`: `address(ecoLend).balance` drops to `0`, `attacker.balance` increases by `10 ether`, while `garantieDeposee[victim]` and `totalGarantie` still read `10 ether`. The protocol is insolvent and `victim` can no longer withdraw.
  - `proprietaire`, `oraclePrix`, `seuilLiquidation`, `ratioEmpruntMax`, and `tauxInteretAnnuel` all change to attacker-chosen values, emitting `ParametreModifie` events.

## Proof of Concept
Run the Foundry exploit test:

    forge test --match-path test/exploits/F01_AccessControl.t.sol -vvvv

## Recommendation
1. Inherit OpenZeppelin's `Ownable2Step` (two-step ownership transfer prevents accidental transfer to a wrong or zero address) and protect all administrative functions with `onlyOwner`.
2. Remove `retirerFondsAdmin` or strictly restrict it so an administrator can never withdraw user collateral (`garantieDeposee` / `totalGarantie`), only excess protocol reserves if any exist.