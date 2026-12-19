// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";

contract F05MockOracle {
    function getLatestPrice() external pure returns (uint256) {
        return 2000 * 1e8;
    }
}

contract F05BrokenLiquidationSecuredTest is Test {
    EcoLendSecurise internal ecoLend;

    address internal lender = makeAddr("lender");
    address internal borrower = makeAddr("borrower");
    address internal liquidator = makeAddr("liquidator");

    uint256 internal constant LENDER_LIQUIDITY = 20 ether;
    uint256 internal constant BORROWER_COLLATERAL = 1 ether;
    uint256 internal constant BORROW_AMOUNT = 0.5 ether;
    uint256 internal constant LIQUIDATION_PAYMENT = 0.1 ether;

    function setUp() public {
        F05MockOracle oracle = new F05MockOracle();
        ecoLend = new EcoLendSecurise(address(oracle));

        vm.deal(lender, LENDER_LIQUIDITY);
        vm.prank(lender);
        ecoLend.deposerGarantie{ value: LENDER_LIQUIDITY }();

        vm.deal(borrower, BORROWER_COLLATERAL);
        vm.prank(borrower);
        ecoLend.deposerGarantie{ value: BORROWER_COLLATERAL }();

        vm.prank(borrower);
        ecoLend.emprunter(BORROW_AMOUNT);

        vm.deal(liquidator, 2 ether);
    }

    function test_liquidatorCannotLiquidateWithoutRepayment() public {
        vm.prank(liquidator);
        vm.expectRevert(EcoLendSecurise.ZeroAmount.selector);
        ecoLend.liquiderPosition(borrower);

        assertEq(ecoLend.garantieDeposee(borrower), BORROWER_COLLATERAL);
        assertEq(ecoLend.montantEmprunte(borrower), BORROW_AMOUNT);
    }

    function test_healthyPositionCannotBeLiquidated() public {
        vm.prank(liquidator);
        vm.expectRevert(EcoLendSecurise.PositionStillSafe.selector);
        ecoLend.liquiderPosition{ value: LIQUIDATION_PAYMENT }(borrower);

        assertEq(ecoLend.garantieDeposee(borrower), BORROWER_COLLATERAL);
        assertEq(ecoLend.montantEmprunte(borrower), BORROW_AMOUNT);
    }

    function test_partialLiquidationRequiresRepaymentAndUpdatesAccounting() public {
        uint256 elapsed = 12 * 365 days;

        // Accrue enough interest to make the position liquidatable.
        vm.warp(block.timestamp + elapsed);

        uint256 liquidatorBalanceBefore = liquidator.balance;
        uint256 collateralBefore = ecoLend.garantieDeposee(borrower);

        // Calculate the interest accrued before the liquidation repayment.
        uint256 expectedInterest = (BORROW_AMOUNT * ecoLend.tauxInteretAnnuel() * elapsed) / (365 days * 100);

        uint256 expectedDebtAfter = BORROW_AMOUNT + expectedInterest - LIQUIDATION_PAYMENT;

        vm.prank(liquidator);
        ecoLend.liquiderPosition{ value: LIQUIDATION_PAYMENT }(borrower);

        uint256 collateralSeized = (LIQUIDATION_PAYMENT * (100 + ecoLend.LIQUIDATION_BONUS())) / 100;

        // Liquidator pays 0.1 ETH and receives 0.105 ETH collateral.
        assertEq(
            liquidator.balance,
            liquidatorBalanceBefore - LIQUIDATION_PAYMENT + collateralSeized,
            "liquidator balance should reflect repayment and collateral received"
        );

        assertEq(
            ecoLend.garantieDeposee(borrower),
            collateralBefore - collateralSeized,
            "borrower collateral should decrease by seized amount"
        );

        assertEq(
            ecoLend.totalGarantie(),
            LENDER_LIQUIDITY + collateralBefore - collateralSeized,
            "total collateral accounting should be updated"
        );

        assertEq(
            ecoLend.montantEmprunte(borrower),
            expectedDebtAfter,
            "borrower debt should include accrued interest minus repayment"
        );

        assertEq(ecoLend.totalEmprunte(), expectedDebtAfter, "total protocol debt should match borrower debt");
    }
}

