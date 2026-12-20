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

    function setUp() public {
        // The secured contract requires a non-zero oracle address.
        ecoLend = new EcoLendSecurise(makeAddr("oracle"));

        vm.deal(lender, LENDER_LIQUIDITY);
        vm.prank(lender);
        ecoLend.deposerGarantie{ value: LENDER_LIQUIDITY }();

        vm.deal(borrower, BORROWER_COLLATERAL);
        vm.prank(borrower);
        ecoLend.deposerGarantie{ value: BORROWER_COLLATERAL }();

        // Create and repay an initial loan.
        vm.prank(borrower);
        ecoLend.emprunter(INITIAL_BORROW);

        vm.prank(borrower);
        ecoLend.rembourserEmprunt{ value: INITIAL_BORROW }();

        // Create the small debt used to test fractional interest.
        vm.prank(borrower);
        ecoLend.emprunter(SMALL_BORROW);
    }

    function test_fractionalInterestIsPreservedAcrossRepeatedCalculations() public {
        uint256 initialDebt = ecoLend.montantEmprunte(borrower);
        uint256 startTime = block.timestamp;

        // Trigger 1,000 interest calculations, one second apart.
        for (uint256 i = 1; i <= 1000; i++) {
            vm.warp(startTime + i);

            vm.prank(borrower);
            ecoLend.retirerGarantie(1);
        }

        uint256 finalDebt = ecoLend.montantEmprunte(borrower);
        uint256 actualInterest = finalDebt - initialDebt;

        // The accumulated fractional interest should produce at least 1 wei.
        assertGt(actualInterest, 0, "Fractional interest should accumulate instead of being lost");

        assertEq(ecoLend.totalEmprunte(), finalDebt, "Total protocol debt should match borrower debt");
    }
}
