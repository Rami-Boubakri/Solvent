// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";

contract F04MockOracle {
    function getLatestPrice() external pure returns (uint256) {
        return 2000 * 1e8;
    }
}

contract F04UnitMismatchSecuredTest is Test {
    EcoLendSecurise internal ecoLend;

    address internal lender = makeAddr("lender");
    address internal borrower = makeAddr("borrower");

    uint256 internal constant LENDER_LIQUIDITY = 20 ether;
    uint256 internal constant BORROWER_COLLATERAL = 1 ether;
    uint256 internal constant VALID_BORROW = 0.5 ether;
    uint256 internal constant EXCESSIVE_BORROW = 10 ether;

    function setUp() public {
        F04MockOracle oracle = new F04MockOracle();
        ecoLend = new EcoLendSecurise(address(oracle));

        vm.deal(lender, LENDER_LIQUIDITY);
        vm.prank(lender);
        ecoLend.deposerGarantie{ value: LENDER_LIQUIDITY }();

        vm.deal(borrower, BORROWER_COLLATERAL);
        vm.prank(borrower);
        ecoLend.deposerGarantie{ value: BORROWER_COLLATERAL }();
    }

    function test_borrowerCannotBorrowMoreThanCollateralSupports() public {
        vm.prank(borrower);
        vm.expectRevert(EcoLendSecurise.BorrowingLimitExceeded.selector);
        ecoLend.emprunter(EXCESSIVE_BORROW);

        assertEq(ecoLend.montantEmprunte(borrower), 0);
        assertEq(ecoLend.garantieDeposee(borrower), BORROWER_COLLATERAL);
    }

    function test_borrowerCanBorrowWithinCollateralLimit() public {
        vm.prank(borrower);
        ecoLend.emprunter(VALID_BORROW);

        assertEq(ecoLend.montantEmprunte(borrower), VALID_BORROW);
        assertEq(ecoLend.totalEmprunte(), VALID_BORROW);
    }

    function test_borrowingOneWeiAboveLimitReverts() public {
        vm.prank(borrower);
        vm.expectRevert(EcoLendSecurise.BorrowingLimitExceeded.selector);
        ecoLend.emprunter(VALID_BORROW + 1);

        assertEq(ecoLend.montantEmprunte(borrower), 0);
    }
}
