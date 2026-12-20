
// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";
import { EcoLendAttaquant } from "../../src/attacks/EcoLend_Attaquant.sol";

contract F05AttackerResistanceMockOracle {
    function getLatestPrice() external pure returns (uint256) {
        return 2000 * 1e8;
    }
}

/// @title F-05 Shared Attacker Resistance Test
/// @notice Proves the secured protocol blocks zero-repayment liquidation through the shared attacker.
contract F05AttackerResistanceTest is Test {
    EcoLendSecurise internal ecoLend;
    EcoLendAttaquant internal attaquant;

    address internal lender = makeAddr("lender");
    address internal borrower = makeAddr("borrower");
    address internal liquidator = makeAddr("liquidator");

    uint256 internal constant LENDER_LIQUIDITY = 20 ether;
    uint256 internal constant BORROWER_COLLATERAL = 1 ether;
    uint256 internal constant BORROW_AMOUNT = 0.5 ether;

    function setUp() public {
        F05AttackerResistanceMockOracle oracle =
            new F05AttackerResistanceMockOracle();

        ecoLend = new EcoLendSecurise(address(oracle));

        vm.deal(lender, LENDER_LIQUIDITY);
        vm.prank(lender);
        ecoLend.deposerGarantie{ value: LENDER_LIQUIDITY }();

        vm.deal(borrower, BORROWER_COLLATERAL);
        vm.prank(borrower);
        ecoLend.deposerGarantie{ value: BORROWER_COLLATERAL }();

        vm.prank(borrower);
        ecoLend.emprunter(BORROW_AMOUNT);

        vm.deal(liquidator, 1 ether);

        vm.prank(liquidator);
        attaquant = new EcoLendAttaquant(address(ecoLend));
    }

    function test_sharedAttackerCannotLiquidateWithoutRepayment() public {
        uint256 liquidatorBalanceBefore = liquidator.balance;
        uint256 protocolBalanceBefore = address(ecoLend).balance;
        uint256 collateralBefore = ecoLend.garantieDeposee(borrower);
        uint256 debtBefore = ecoLend.montantEmprunte(borrower);
        uint256 totalDebtBefore = ecoLend.totalEmprunte();
        uint256 totalCollateralBefore = ecoLend.totalGarantie();

        console2.log("=== [F-05] Secured Shared Attacker Resistance ===");
        console2.log("[BEFORE] Borrower collateral:", collateralBefore);
        console2.log("[BEFORE] Borrower debt:", debtBefore);
        console2.log("[BEFORE] Liquidator balance:", liquidatorBalanceBefore);

        // The attack attempts liquidation without providing repayment ETH.
        vm.prank(liquidator);
        vm.expectRevert(EcoLendSecurise.ZeroAmount.selector);
        attaquant.attackF05_freeLiquidation(borrower);

        console2.log("[AFTER] Borrower collateral:", ecoLend.garantieDeposee(borrower));
        console2.log("[AFTER] Borrower debt:", ecoLend.montantEmprunte(borrower));
        console2.log("[AFTER] Liquidator balance:", liquidator.balance);

        assertEq(
            ecoLend.garantieDeposee(borrower),
            collateralBefore,
            "borrower collateral must remain unchanged"
        );

        assertEq(
            ecoLend.montantEmprunte(borrower),
            debtBefore,
            "borrower debt must remain unchanged"
        );

        assertEq(
            ecoLend.totalEmprunte(),
            totalDebtBefore,
            "protocol total debt must remain unchanged"
        );

        assertEq(
            ecoLend.totalGarantie(),
            totalCollateralBefore,
            "protocol total collateral must remain unchanged"
        );

        assertEq(
            liquidator.balance,
            liquidatorBalanceBefore,
            "liquidator must not receive collateral"
        );

        assertEq(
            address(ecoLend).balance,
            protocolBalanceBefore,
            "protocol ETH balance must remain unchanged"
        );
    }
}
