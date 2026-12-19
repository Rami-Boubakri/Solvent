// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";

contract EcoLendInvariantHandler is Test {
    EcoLendSecurise public immutable ecoLend;

    constructor(EcoLendSecurise _ecoLend) payable {
        ecoLend = _ecoLend;

        // Deposit initial collateral.
        ecoLend.deposerGarantie{ value: msg.value }();
    }

    // Accept ETH returned by the protocol.
    receive() external payable { }

    function deposit(uint96 rawAmount) external {
        uint256 amount = bound(uint256(rawAmount), 1, 1 ether);

        if (address(this).balance < amount) {
            return;
        }

        ecoLend.deposerGarantie{ value: amount }();
    }

    function borrow(uint96 rawAmount) external {
        uint256 collateral = ecoLend.garantieDeposee(address(this));
        uint256 debt = ecoLend.montantEmprunte(address(this));
        uint256 ratio = ecoLend.ratioEmpruntMax();

        uint256 maxDebt = (collateral * ratio) / 100;

        if (maxDebt <= debt) {
            return;
        }

        uint256 capacity = maxDebt - debt;
        uint256 liquidity = address(ecoLend).balance;
        uint256 maxAmount = capacity < liquidity ? capacity : liquidity;

        if (maxAmount == 0) {
            return;
        }

        uint256 amount = bound(uint256(rawAmount), 1, maxAmount);

        ecoLend.emprunter(amount);
    }

    function repay(uint96 rawAmount) external {
        uint256 debt = ecoLend.montantEmprunte(address(this));
        uint256 availableBalance = address(this).balance;

        uint256 maxAmount = debt < availableBalance ? debt : availableBalance;

        if (maxAmount == 0) {
            return;
        }

        uint256 amount = bound(uint256(rawAmount), 1, maxAmount);

        ecoLend.rembourserEmprunt{ value: amount }();
    }

    function withdraw(uint96 rawAmount) external {
        uint256 collateral = ecoLend.garantieDeposee(address(this));
        uint256 debt = ecoLend.montantEmprunte(address(this));
        uint256 ratio = ecoLend.ratioEmpruntMax();

        if (collateral == 0 || ratio == 0) {
            return;
        }

        uint256 requiredCollateral;

        if (debt > 0) {
            requiredCollateral = (debt * 100 + ratio - 1) / ratio;
        }

        if (collateral <= requiredCollateral) {
            return;
        }

        uint256 maxWithdraw = collateral - requiredCollateral;
        uint256 amount = bound(uint256(rawAmount), 1, maxWithdraw);

        ecoLend.retirerGarantie(amount);
    }
}

contract EcoLendInvariantTest is StdInvariant, Test {
    EcoLendSecurise public ecoLend;
    EcoLendInvariantHandler public handler;

    function setUp() public {
        ecoLend = new EcoLendSecurise(makeAddr("oracle"));

        vm.deal(address(this), 1000 ether);

        // Deploy handler with 100 ETH initial collateral.
        handler = new EcoLendInvariantHandler{ value: 100 ether }(ecoLend);

        // Fuzz only the handler actions.
        targetContract(address(handler));
    }

    function invariant_totalCollateralMatchesTrackedUser() public view {
        assertEq(
            ecoLend.totalGarantie(),
            ecoLend.garantieDeposee(address(handler)),
            "Total collateral does not match user collateral"
        );
    }

    function invariant_totalDebtMatchesTrackedUser() public view {
        assertEq(
            ecoLend.totalEmprunte(), ecoLend.montantEmprunte(address(handler)), "Total debt does not match user debt"
        );
    }

    function invariant_debtDoesNotExceedBorrowingLimit() public view {
        uint256 collateral = ecoLend.garantieDeposee(address(handler));
        uint256 debt = ecoLend.montantEmprunte(address(handler));

        uint256 maxDebt = (collateral * ecoLend.ratioEmpruntMax()) / 100;

        assertLe(debt, maxDebt, "Debt exceeds the maximum borrowing ratio");
    }

    function invariant_protocolAccountingRemainsSolvent() public view {
        uint256 protocolBalance = address(ecoLend).balance;
        uint256 totalDebt = ecoLend.totalEmprunte();
        uint256 totalCollateral = ecoLend.totalGarantie();

        assertGe(protocolBalance + totalDebt, totalCollateral, "Protocol accounting is below recorded collateral");
    }
}
