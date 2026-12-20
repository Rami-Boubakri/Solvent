// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";
import { MockChainlinkAggregator } from "../../src/mocks/MockChainlinkAggregator.sol";

/// @notice Realistic smart-contract wallet (multisig / EIP-4337) whose receive() writes storage
///         and emits an event (>2,300 gas), verifying F-08 remediation via low-level .call.
contract SecuredSmartContractWallet {
    uint256 public receivedCount;

    event EthReceived(address indexed from, uint256 amount);

    function deposit(EcoLendSecurise target) external payable {
        target.deposerGarantie{ value: msg.value }();
    }

    function withdraw(EcoLendSecurise target, uint256 amount) external {
        target.retirerGarantie(amount);
    }

    function borrow(EcoLendSecurise target, uint256 amount) external {
        target.emprunter(amount);
    }

    receive() external payable {
        receivedCount += 1;
        emit EthReceived(msg.sender, msg.value);
    }
}

/// @title  Secured Verification Suite — F-01, F-02, F-03, F-06, F-08
/// @notice Verifies that EcoLendSecurise blocks all access-control, oracle, initialization,
///         parameter-bounds, and unsafe ETH handling attacks while preserving full protocol utility.
contract EcoLendSecuriseAdminOracleEthTest is Test {
    EcoLendSecurise internal ecoLend;
    MockChainlinkAggregator internal feed;

    address internal owner = makeAddr("owner");
    address internal newOwner = makeAddr("newOwner");
    address internal attacker = makeAddr("attacker");
    address internal user = makeAddr("user");

    int256 internal constant INITIAL_ETH_PRICE = 2000e8;

    function setUp() public {
        vm.label(owner, "Owner");
        vm.label(newOwner, "NewOwner");
        vm.label(attacker, "Attacker");
        vm.label(user, "User");

        vm.warp(1_700_000_000);

        vm.startPrank(owner);
        feed = new MockChainlinkAggregator(8, INITIAL_ETH_PRICE);
        ecoLend = new EcoLendSecurise(address(feed));
        vm.stopPrank();

        vm.label(address(feed), "MockChainlinkFeed");
        vm.label(address(ecoLend), "EcoLendSecurise");

        vm.deal(user, 20 ether);
        vm.prank(user);
        ecoLend.deposerGarantie{ value: 10 ether }();
    }

    // =========================================================================
    // F-01 — Access Control & Ownable2Step
    // =========================================================================

    function test_F01_nonOwnerBlockedFromAllAdminFunctions() public {
        vm.startPrank(attacker);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.modifierSeuilLiquidation(85);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.modifierRatioEmprunt(60);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.modifierTauxInteret(10);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.modifierOracle(address(feed));

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.transfererPropriete(attacker);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.retirerFondsAdmin(1 ether);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        ecoLend.pause();

        vm.stopPrank();

        assertEq(ecoLend.proprietaire(), owner, "owner unchanged after unauthorized calls");
    }

    function test_F01_twoStepOwnershipTransferRequiresAcceptance() public {
        vm.prank(owner);
        ecoLend.transfererPropriete(newOwner);

        assertEq(ecoLend.proprietaire(), owner, "owner remains until newOwner accepts");
        assertEq(ecoLend.pendingOwner(), newOwner, "pendingOwner set");

        vm.prank(newOwner);
        ecoLend.acceptOwnership();

        assertEq(ecoLend.proprietaire(), newOwner, "ownership transferred after acceptOwnership()");
    }

    function test_F01_adminCannotWithdrawUserCollateralOnlySurplus() public {
        // With 10 ETH of user collateral and 0 surplus, even owner cannot drain user deposits
        vm.prank(owner);
        vm.expectRevert(EcoLendSecurise.InsufficientLiquidity.selector);
        ecoLend.retirerFondsAdmin(1 wei);

        // User borrows 4 ETH, waits 1 year at 5% -> accrues 0.2 ETH interest, repays 4.2 ETH
        vm.prank(user);
        ecoLend.emprunter(4 ether);

        vm.warp(block.timestamp + 365 days);

        vm.prank(user);
        ecoLend.rembourserEmprunt{ value: 4.2 ether }();

        uint256 expectedSurplus = address(ecoLend).balance - ecoLend.totalGarantie();
        assertGt(expectedSurplus, 0, "interest repayment created protocol surplus");

        uint256 ownerBefore = owner.balance;
        vm.prank(owner);
        ecoLend.retirerFondsAdmin(expectedSurplus);

        assertEq(owner.balance, ownerBefore + expectedSurplus, "owner withdrew exact surplus");
        assertEq(address(ecoLend).balance, ecoLend.totalGarantie(), "user collateral remains 100% backed");
    }

    function testFuzz_F01_arbitraryNonOwnerCannotCallAdminFunctions(address caller) public {
        vm.assume(caller != owner && caller != address(0));

        vm.startPrank(caller);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, caller));
        ecoLend.transfererPropriete(caller);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, caller));
        ecoLend.retirerFondsAdmin(1 ether);
        vm.stopPrank();
    }

    // =========================================================================
    // F-02 & F-03 — Chainlink Oracle Validation & Safe Initialization
    // =========================================================================

    function test_F03_constructorRevertsOnZeroOracleAddress() public {
        vm.expectRevert(EcoLendSecurise.ZeroAddress.selector);
        new EcoLendSecurise(address(0));
    }

    function test_F03_modifierOracleRejectsZeroAndEOA() public {
        vm.startPrank(owner);

        vm.expectRevert(EcoLendSecurise.ZeroAddress.selector);
        ecoLend.modifierOracle(address(0));

        vm.expectRevert(EcoLendSecurise.InvalidOraclePrice.selector);
        ecoLend.modifierOracle(makeAddr("eoaAddress"));

        MockChainlinkAggregator newFeed = new MockChainlinkAggregator(8, 2500e8);
        ecoLend.modifierOracle(address(newFeed));
        vm.stopPrank();

        assertEq(ecoLend.oraclePrix(), address(newFeed), "oracle updated to valid contract");
        assertEq(ecoLend.obtenirPrixETH(), 2500e8, "reads fresh price from new feed");
    }

    function test_F02_oracleRejectsZeroNegativeStaleAndIncompleteRounds() public {
        assertEq(ecoLend.obtenirPrixETH(), uint256(INITIAL_ETH_PRICE), "valid price returns cleanly");

        // Zero price
        feed.setPrice(0);
        vm.expectRevert(EcoLendSecurise.InvalidOraclePrice.selector);
        ecoLend.obtenirPrixETH();

        // Negative price
        feed.setPrice(-100);
        vm.expectRevert(EcoLendSecurise.InvalidOraclePrice.selector);
        ecoLend.obtenirPrixETH();

        // Stale price (> MAX_ORACLE_STALENESS = 1 hour)
        feed.setPrice(INITIAL_ETH_PRICE);
        vm.warp(block.timestamp + 1 hours + 1);
        vm.expectRevert(EcoLendSecurise.StaleOraclePrice.selector);
        ecoLend.obtenirPrixETH();

        // Incomplete round (answeredInRound < roundId)
        feed.setRoundData(5, INITIAL_ETH_PRICE, block.timestamp, block.timestamp, 4);
        vm.expectRevert(EcoLendSecurise.IncompleteOracleRound.selector);
        ecoLend.obtenirPrixETH();
    }

    // =========================================================================
    // F-06 — Parameter Bounds & Solvency Invariant
    // =========================================================================

    function test_F06_rejectsOutOfBoundsAndInvertedParameters() public {
        vm.startPrank(owner);

        // Liquidation threshold out of bounds or <= ratioEmpruntMax (50)
        vm.expectRevert(abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "seuilLiquidation", 49));
        ecoLend.modifierSeuilLiquidation(49);

        vm.expectRevert(abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "seuilLiquidation", 50));
        ecoLend.modifierSeuilLiquidation(50);

        vm.expectRevert(abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "seuilLiquidation", 96));
        ecoLend.modifierSeuilLiquidation(96);

        // Borrow ratio out of bounds or >= seuilLiquidation (80)
        vm.expectRevert(abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "ratioEmpruntMax", 9));
        ecoLend.modifierRatioEmprunt(9);

        vm.expectRevert(abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "ratioEmpruntMax", 80));
        ecoLend.modifierRatioEmprunt(80);

        vm.expectRevert(abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "ratioEmpruntMax", 81));
        ecoLend.modifierRatioEmprunt(81);

        // Valid updates succeed
        ecoLend.modifierSeuilLiquidation(85);
        ecoLend.modifierRatioEmprunt(60);
        vm.stopPrank();

        assertEq(ecoLend.seuilLiquidation(), 85, "valid liquidation threshold applied");
        assertEq(ecoLend.ratioEmpruntMax(), 60, "valid borrow ratio applied");
    }

    function testFuzz_F06_invariantRatioAlwaysStrictlyBelowLiquidation(uint256 newSeuil, uint256 newRatio) public {
        newSeuil = bound(newSeuil, 0, 200);
        newRatio = bound(newRatio, 0, 200);

        vm.startPrank(owner);
        if (
            newSeuil >= ecoLend.MIN_LIQUIDATION_THRESHOLD() && newSeuil <= ecoLend.MAX_LIQUIDATION_THRESHOLD()
                && newSeuil > ecoLend.ratioEmpruntMax()
        ) {
            ecoLend.modifierSeuilLiquidation(newSeuil);
        } else {
            vm.expectRevert(
                abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "seuilLiquidation", newSeuil)
            );
            ecoLend.modifierSeuilLiquidation(newSeuil);
        }

        if (
            newRatio >= ecoLend.MIN_BORROW_RATIO() && newRatio <= ecoLend.MAX_BORROW_RATIO()
                && newRatio < ecoLend.seuilLiquidation()
        ) {
            ecoLend.modifierRatioEmprunt(newRatio);
        } else {
            vm.expectRevert(
                abi.encodeWithSelector(EcoLendSecurise.InvalidParameter.selector, "ratioEmpruntMax", newRatio)
            );
            ecoLend.modifierRatioEmprunt(newRatio);
        }
        vm.stopPrank();

        assertLt(ecoLend.ratioEmpruntMax(), ecoLend.seuilLiquidation(), "solvency invariant always holds");
    }

    // =========================================================================
    // F-08 — Safe ETH Payouts & Direct ETH Rejection
    // =========================================================================

    function test_F08_smartContractWalletCanDepositBorrowAndWithdraw() public {
        SecuredSmartContractWallet wallet = new SecuredSmartContractWallet();
        wallet.deposit{ value: 5 ether }(ecoLend);

        console2.log("=== [F-08 Secured] Smart-Contract Wallet Full Lifecycle ===");
        wallet.borrow(ecoLend, 1 ether);
        assertEq(address(wallet).balance, 1 ether, "wallet received borrowed ETH via .call");
        assertEq(wallet.receivedCount(), 1, "wallet receive() executed with >2,300 gas");

        wallet.withdraw(ecoLend, 1 ether);
        assertEq(address(wallet).balance, 2 ether, "wallet withdrew collateral ETH via .call");
        assertEq(wallet.receivedCount(), 2, "wallet receive() executed cleanly on withdrawal");
    }

    function test_F08_directEthTransferReverts() public {
        vm.deal(attacker, 1 ether);
        vm.prank(attacker);
        (bool ok, bytes memory ret) = address(ecoLend).call{ value: 1 ether }("");

        assertFalse(ok, "direct ETH transfer must revert");
        assertEq(bytes4(ret), EcoLendSecurise.DirectEthNotAllowed.selector, "reverts with DirectEthNotAllowed");
        assertEq(address(ecoLend).balance, ecoLend.totalGarantie(), "zero accounting drift");
    }
}
