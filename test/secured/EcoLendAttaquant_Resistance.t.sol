
// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";
import { EcoLendAttaquant } from "../../src/attacks/EcoLend_Attaquant.sol";
import { MaliciousOracle } from "../../src/mocks/MaliciousOracle.sol";
import { MockChainlinkAggregator } from "../../src/mocks/MockChainlinkAggregator.sol";

/// @title  Step 4 — Resistance Testing (EcoLendAttaquant vs. EcoLendSecurise)
/// @notice Reuses the exact same EcoLendAttaquant contract from Step 2 against EcoLendSecurise
///         and proves every attack (F-01, F-02, F-03, F-04, F-06, F-08) is blocked with zero state corruption.
contract EcoLendAttaquantResistanceTest is Test {
    EcoLendSecurise internal ecoLend;
    MockChainlinkAggregator internal feed;
    EcoLendAttaquant internal attaquant;
    MaliciousOracle internal maliciousOracle;

    address internal owner = makeAddr("owner");
    address internal victim = makeAddr("victim");
    address internal attacker = makeAddr("attacker");

    uint256 internal constant VICTIM_DEPOSIT = 10 ether;
    int256 internal constant INITIAL_ETH_PRICE = 2000e8;

    function setUp() public {
        vm.label(owner, "Owner");
        vm.label(victim, "Victim");
        vm.label(attacker, "Attacker");

        vm.warp(1_700_000_000);

        vm.startPrank(owner);
        feed = new MockChainlinkAggregator(8, INITIAL_ETH_PRICE);
        ecoLend = new EcoLendSecurise(address(feed));
        vm.stopPrank();

        vm.startPrank(attacker);
        attaquant = new EcoLendAttaquant(address(ecoLend));
        maliciousOracle = new MaliciousOracle(10_000_000);
        vm.stopPrank();

        vm.label(address(ecoLend), "EcoLendSecurise");
        vm.label(address(feed), "MockChainlinkFeed");
        vm.label(address(attaquant), "EcoLendAttaquant");
        vm.label(address(maliciousOracle), "MaliciousOracle");

        vm.deal(victim, VICTIM_DEPOSIT);
        vm.prank(victim);
        ecoLend.deposerGarantie{ value: VICTIM_DEPOSIT }();
    }

    function test_resistance_F01_takeOwnershipBlocked() public {
        console2.log("=== [Step 4 / F-01] Ownership Takeover Blocked ===");

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(attaquant)));
        attaquant.attackF01_takeOwnership();

        assertEq(ecoLend.proprietaire(), owner, "owner unchanged");
        assertEq(ecoLend.pendingOwner(), address(0), "no pending owner set");
    }

    function test_resistance_F01_drainAdminFundsBlocked() public {
        console2.log("=== [Step 4 / F-01] Emergency Admin Drain Blocked ===");

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(attaquant)));
        attaquant.attackF01_drainAdminFunds(VICTIM_DEPOSIT);

        assertEq(address(ecoLend).balance, VICTIM_DEPOSIT, "protocol ETH intact");
        assertEq(attacker.balance, 0, "attacker stole 0 ETH");
    }

    function test_resistance_F01_hijackOracleBlocked() public {
        console2.log("=== [Step 4 / F-01] Unauthorized Oracle Swap Blocked ===");

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(attaquant)));
        attaquant.attackF01_hijackOracle(address(maliciousOracle));

        assertEq(ecoLend.oraclePrix(), address(feed), "legitimate Chainlink feed preserved");
    }

    function test_resistance_F02_inflateOracleAndDrainBlocked() public {
        console2.log("=== [Step 4 / F-02] Oracle Inflation Drain Blocked ===");
        vm.deal(attacker, 0.01 ether);

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(attaquant)));
        attaquant.attackF02_inflateOracleAndDrain{ value: 0.01 ether }(
            address(maliciousOracle), 10_000_000, VICTIM_DEPOSIT
        );

        assertEq(address(ecoLend).balance, VICTIM_DEPOSIT, "victim liquidity untouched");
        assertEq(ecoLend.oraclePrix(), address(feed), "oracle untouched");
        assertEq(ecoLend.obtenirPrixETH(), uint256(INITIAL_ETH_PRICE), "ETH price untouched");
    }

    function test_resistance_F03_frontRunOracleInitBlocked() public {
        console2.log("=== [Step 4 / F-03] Oracle Init Front-Run Blocked ===");

        assertTrue(ecoLend.oraclePrix() != address(0), "oracle initialized atomically in constructor");

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(attaquant)));
        attaquant.attackF03_frontRunOracleInit(address(maliciousOracle));

        assertEq(ecoLend.oraclePrix(), address(feed), "oracle remains initial Chainlink feed");
    }

    function test_resistance_F04_overborrowUnitMismatchBlocked() public {
        console2.log("=== [Step 4 / F-04] Unit Mismatch Over-Borrow Blocked ===");

        uint256 attackerCollateral = 1 ether;
        uint256 excessiveBorrow = 10 ether;

        vm.deal(attacker, attackerCollateral);

        vm.prank(attacker);
        vm.expectRevert(EcoLendSecurise.BorrowingLimitExceeded.selector);
        attaquant.attackF04_overborrowUnitMismatch{ value: attackerCollateral }(excessiveBorrow);

        assertEq(ecoLend.garantieDeposee(address(attaquant)), 0, "attacker collateral deposit rolled back");
        assertEq(ecoLend.montantEmprunte(address(attaquant)), 0, "attacker debt remains zero");
        assertEq(ecoLend.totalEmprunte(), 0, "protocol total debt unchanged");
        assertEq(ecoLend.totalGarantie(), VICTIM_DEPOSIT, "victim collateral accounting unchanged");
        assertEq(address(ecoLend).balance, VICTIM_DEPOSIT, "victim funds remain in protocol");
    }

    function test_resistance_F06_setInvalidParametersBlocked() public {
        console2.log("=== [Step 4 / F-06] Parameter Tampering Blocked ===");

        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(attaquant)));
        attaquant.attackF06_setInvalidParameters(0, 10_000, 1_000_000);

        assertEq(ecoLend.seuilLiquidation(), 80, "seuilLiquidation unchanged");
        assertEq(ecoLend.ratioEmpruntMax(), 50, "ratioEmpruntMax unchanged");
        assertEq(ecoLend.tauxInteretAnnuel(), 5, "tauxInteretAnnuel unchanged");
    }

    function test_resistance_F08_directEthTransferBlocked() public {
        console2.log("=== [Step 4 / F-08] Direct ETH Accounting Drift Blocked ===");
        vm.deal(attacker, 2 ether);

        vm.prank(attacker);
        vm.expectRevert(EcoLendAttaquant.DirectEthFailed.selector);
        attaquant.attackF08_sendDirectEth{ value: 2 ether }();

        assertEq(address(ecoLend).balance, VICTIM_DEPOSIT, "no stray ETH accepted");
        assertEq(address(ecoLend).balance, ecoLend.totalGarantie(), "exact 1:1 accounting preserved");
    }
}
