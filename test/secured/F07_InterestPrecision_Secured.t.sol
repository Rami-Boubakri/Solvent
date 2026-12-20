// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";

contract F07InterestPrecisionSecuredTest is Test {
    EcoLendSecurise internal ecoLend;

    address internal lender = makeAddr("lender");
    address internal borrower = makeAddr("borrower");

    uint256 internal constant LENDER_LIQUIDITY = 20 ether;
    uint256 internal constant BORROWER_COLLATERAL = 2 ether;
    uint256 internal constant INITIAL_BORROW = 1 ether;
    uint256 internal constant SMALL_BORROW = 1_000_000;

    uint256 internal constant INTEREST_DENOMINATOR = 365 days * 100;

    function setUp() public {
        ecoLend = new EcoLendSecurise(makeAddr("oracle"));

        vm.deal(lender, LENDER_LIQUIDITY);
        vm.prank(lender);
        ecoLend.deposerGarantie{ value: LENDER_LIQUIDITY }();

        vm.deal(borrower, BORROWER_COLLATERAL);
        vm.prank(borrower);
        ecoLend.deposerGarantie{ value: BORROWER_COLLATERAL }();

        vm.prank(borrower);
        ecoLend.emprunter(INITIAL_BORROW);

        vm.prank(borrower);
        ecoLend.rembourserEmprunt{ value: INITIAL_BORROW }();

        vm.prank(borrower);
        ecoLend.emprunter(SMALL_BORROW);
    }

    function test_fractionalInterestIsPreservedAcrossRepeatedCalculations() public {
        uint256 initialDebt = ecoLend.montantEmprunte(borrower);
        uint256 startTime = block.timestamp;

        for (uint256 i = 1; i <= 1000; i++) {
            vm.warp(startTime + i);

            vm.prank(borrower);
            ecoLend.retirerGarantie(1);
        }

        uint256 finalDebt = ecoLend.montantEmprunte(borrower);
        uint256 actualInterest = finalDebt - initialDebt;

        assertGt(actualInterest, 0, "Fractional interest should accumulate instead of being lost");

        assertEq(ecoLend.totalEmprunte(), finalDebt, "Total protocol debt should match borrower debt");
    }

    function test_interestRateChangeOnlyAppliesToFutureTime() public {
        uint256 initialDebt = ecoLend.montantEmprunte(borrower);

        uint256 firstPeriod = 30 days;
        uint256 secondPeriod = 30 days;

        uint256 startTime = block.timestamp;

        vm.warp(startTime + firstPeriod);

        ecoLend.modifierTauxInteret(10);

        vm.warp(startTime + firstPeriod + secondPeriod);

        vm.prank(borrower);
        ecoLend.retirerGarantie(1);

        uint256 actualDebt = ecoLend.montantEmprunte(borrower);
        uint256 actualInterest = actualDebt - initialDebt;

        uint256 firstNumerator = initialDebt * 5 * firstPeriod;
        uint256 firstInterest = firstNumerator / INTEREST_DENOMINATOR;
        uint256 firstRemainder = firstNumerator % INTEREST_DENOMINATOR;

        uint256 debtAfterFirstPeriod = initialDebt + firstInterest;

        uint256 secondNumerator = debtAfterFirstPeriod * 10 * secondPeriod;
        uint256 secondInterest = secondNumerator / INTEREST_DENOMINATOR;
        uint256 secondRemainder = secondNumerator % INTEREST_DENOMINATOR;

        uint256 combinedRemainder = firstRemainder + secondRemainder;

        if (combinedRemainder >= INTEREST_DENOMINATOR) {
            secondInterest += 1;
        }

        uint256 expectedInterest = firstInterest + secondInterest;

        assertEq(actualInterest, expectedInterest, "Interest must compound using the rate active during each period");

        assertEq(ecoLend.totalEmprunte(), actualDebt, "Total protocol debt should match borrower debt");
    }

    function test_fullRepaymentClearsFractionalInterestRemainder() public {
        vm.warp(block.timestamp + 1);

        vm.prank(borrower);
        ecoLend.retirerGarantie(1);

        uint256 remainderBeforeRepayment = ecoLend.interetRestant(borrower);

        assertGt(remainderBeforeRepayment, 0, "Test setup must generate a fractional remainder");

        uint256 debt = ecoLend.montantEmprunte(borrower);

        vm.deal(borrower, debt);

        vm.prank(borrower);
        ecoLend.rembourserEmprunt{ value: debt }();

        assertEq(ecoLend.montantEmprunte(borrower), 0, "Debt should be fully repaid");

        assertEq(ecoLend.interetRestant(borrower), 0, "Full repayment must clear fractional interest remainder");

        assertEq(ecoLend.totalEmprunte(), 0, "Total protocol debt should be zero");
    }
}
