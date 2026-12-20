
// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";
import { EcoLendAttaquant } from "../../src/attacks/EcoLend_Attaquant.sol";

contract F07ResistanceMockOracle {
    function getLatestPrice() external pure returns (uint256) {
        return 2000 * 1e8;
    }
}

contract F07AttackerResistanceTest is Test {
    EcoLendSecurise internal ecoLend;
    EcoLendAttaquant internal attaquant;

    address internal lender = makeAddr("lender");
    address internal attacker = makeAddr("attacker");

    uint256 internal constant LENDER_LIQUIDITY = 20 ether;
    uint256 internal constant INITIAL_COLLATERAL = 2_000_000;

    function setUp() public {
        F07ResistanceMockOracle oracle = new F07ResistanceMockOracle();
        ecoLend = new EcoLendSecurise(address(oracle));

        vm.deal(lender, LENDER_LIQUIDITY);
        vm.prank(lender);
        ecoLend.deposerGarantie{ value: LENDER_LIQUIDITY }();

        vm.deal(attacker, 1 ether);

        vm.prank(attacker);
        attaquant = new EcoLendAttaquant(address(ecoLend));

        vm.prank(attacker);
        attaquant.attackF07_interestAccrualDrift{ value: INITIAL_COLLATERAL }();
    }

    function test_securedContractRejectsZeroValueInterestAccrualAttack() public {
        uint256 collateralBefore = ecoLend.garantieDeposee(address(attaquant));
        uint256 debtBefore = ecoLend.montantEmprunte(address(attaquant));
        uint256 totalDebtBefore = ecoLend.totalEmprunte();
        uint256 totalCollateralBefore = ecoLend.totalGarantie();
        uint256 protocolBalanceBefore = address(ecoLend).balance;
        uint256 attackerBalanceBefore = attacker.balance;

        vm.warp(block.timestamp + 1000);

        vm.prank(attacker);
        vm.expectRevert(EcoLendSecurise.ZeroAmount.selector);
        attaquant.attackF07_interestAccrualDrift();

        assertEq(ecoLend.garantieDeposee(address(attaquant)), collateralBefore);
        assertEq(ecoLend.montantEmprunte(address(attaquant)), debtBefore);
        assertEq(ecoLend.totalEmprunte(), totalDebtBefore);
        assertEq(ecoLend.totalGarantie(), totalCollateralBefore);
        assertEq(address(ecoLend).balance, protocolBalanceBefore);
        assertEq(attacker.balance, attackerBalanceBefore);
    }
}
