// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { Ownable2Step } from "@openzeppelin/contracts/access/Ownable2Step.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";
import { AggregatorV3Interface } from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

/// @title  EcoLendSecurise — Hardened EcoLend Lending Protocol (Step 3)
/// @notice Preserves all EcoLend business features while remediating F-01 through F-08.
/// @dev    Ownership split to avoid merge conflicts:
///         - Rami:  Constructor & Oracle (F-02, F-03), Admin & Bounds (F-01, F-06), Safe ETH & receive() (F-08, last)
///         - Rayen: Deposit/Withdraw/Borrow/Repay/Interest (F-04, F-07) and Liquidation (F-05)
contract EcoLendSecurise is Ownable2Step, ReentrancyGuard, Pausable {
    // =========================================================================
    // CONSTANTS & BOUNDS
    // =========================================================================

    uint256 public constant MIN_LIQUIDATION_THRESHOLD = 50;
    uint256 public constant MAX_LIQUIDATION_THRESHOLD = 95;
    uint256 public constant MIN_BORROW_RATIO = 10;
    uint256 public constant MAX_BORROW_RATIO = 80;
    uint256 public constant MAX_ANNUAL_INTEREST_RATE = 50;
    uint256 public constant MAX_ORACLE_STALENESS = 1 hours;

    // =========================================================================
    // STATE VARIABLES
    // =========================================================================

    AggregatorV3Interface public priceFeed;
    address public oraclePrix;

    uint256 public seuilLiquidation = 80;
    uint256 public ratioEmpruntMax = 50;
    uint256 public tauxInteretAnnuel = 5;

    mapping(address => uint256) public garantieDeposee;
    mapping(address => uint256) public montantEmprunte;
    mapping(address => uint256) public dernierInteretCalcule;

    uint256 public totalGarantie;
    uint256 public totalEmprunte;

    // =========================================================================
    // EVENTS
    // =========================================================================

    event DepotGarantie(address indexed utilisateur, uint256 montant);
    event EmpruntEffectue(address indexed utilisateur, uint256 montant);
    event RemboursementEffectue(address indexed utilisateur, uint256 montant);
    event GarantieRetiree(address indexed utilisateur, uint256 montant);
    event PositionLiquiditee(address indexed utilisateur, address indexed liquidateur, uint256 valeur);
    event ParametreModifie(string nom, uint256 nouvelleValeur);

    // =========================================================================
    // CUSTOM ERRORS
    // =========================================================================

    error NotImplemented();
    error ZeroAddress();
    error ZeroAmount();
    error InvalidParameter(string name, uint256 value);
    error InvalidOraclePrice();
    error StaleOraclePrice();
    error IncompleteOracleRound();
    error DirectEthNotAllowed();
    error EthTransferFailed();
    error InsufficientLiquidity();
    error BorrowingLimitExceeded();
    error WithdrawalTooLarge();
    error PositionStillSafe();
    error InsufficientRepayment();

    // =========================================================================
    // CONSTRUCTOR — [Rami: F-03]
    // =========================================================================

    /// @notice Initializes ownership via Ownable2Step and requires a non-zero oracle address at deployment.
    constructor(address initialOracle) Ownable(msg.sender) {
        if (initialOracle == address(0)) revert ZeroAddress();
        oraclePrix = initialOracle;
        priceFeed = AggregatorV3Interface(initialOracle);
    }

    /// @notice Backwards-compatible alias for EcoLend's `proprietaire()` getter.
    function proprietaire() external view returns (address) {
        return owner();
    }

    // =========================================================================
    // RAYEN'S SECTION — Deposit, Withdraw, Borrow, Repay, Interest, Liquidation
    //                   (F-04, F-05, F-07)
    // =========================================================================

    function deposerGarantie() external payable whenNotPaused {
        // TODO [Rayen]: implement hardened deposerGarantie (zero check + accounting)
        revert NotImplemented();
    }

    function retirerGarantie(
        uint256 /* montant */
    )
        external
        nonReentrant
        whenNotPaused
    {
        // TODO [Rayen]: implement hardened retirerGarantie (F-04 unit fix + CEI + _safeTransferETH)
        revert NotImplemented();
    }

    function emprunter(
        uint256 /* montant */
    )
        external
        nonReentrant
        whenNotPaused
    {
        // TODO [Rayen]: implement hardened emprunter (F-04 unit fix + F-07 interest + CEI + _safeTransferETH)
        revert NotImplemented();
    }

    function rembourserEmprunt() external payable nonReentrant whenNotPaused {
        // TODO [Rayen]: implement hardened rembourserEmprunt (F-07 interest before check + overpayment refund)
        revert NotImplemented();
    }

    function liquiderPosition(
        address /* utilisateur */
    )
        external
        payable
        nonReentrant
        whenNotPaused
    {
        // TODO [Rayen]: implement hardened liquiderPosition (F-05 require debt repayment + liquidation bonus)
        revert NotImplemented();
    }

    function obtenirValeurGarantie(
        address /* utilisateur */
    )
        public
        view
        returns (uint256)
    {
        // TODO [Rayen]: implement unit-consistent collateral valuation (F-04)
        revert NotImplemented();
    }

    function obtenirValeurEmpruntee(
        address /* utilisateur */
    )
        public
        view
        returns (uint256)
    {
        // TODO [Rayen]: implement unit-consistent debt valuation (F-04)
        revert NotImplemented();
    }

    function _appliquerInterets(
        address /* utilisateur */
    )
        internal
    {
        // TODO [Rayen]: implement high-precision interest accrual (F-07)
        revert NotImplemented();
    }

    // =========================================================================
    // RAMI'S SECTION — Oracle (F-02, F-03), Admin & Bounds (F-01, F-06),
    //                  Safe ETH Handling (F-08, finalized last)
    // =========================================================================

    function obtenirPrixETH() public view returns (uint256) {
        // TODO [Rami]: implement Chainlink AggregatorV3Interface read + staleness/round/price checks (F-02)
        revert NotImplemented();
    }

    function modifierSeuilLiquidation(
        uint256 /* nouveauSeuil */
    )
        external
        onlyOwner
    {
        // TODO [Rami]: implement F-01 onlyOwner + F-06 bounds & invariant (nouveauSeuil > ratioEmpruntMax)
        revert NotImplemented();
    }

    function modifierRatioEmprunt(
        uint256 /* nouveauRatio */
    )
        external
        onlyOwner
    {
        // TODO [Rami]: implement F-01 onlyOwner + F-06 bounds & invariant (nouveauRatio < seuilLiquidation)
        revert NotImplemented();
    }

    function modifierTauxInteret(
        uint256 /* nouveauTaux */
    )
        external
        onlyOwner
    {
        // TODO [Rami]: implement F-01 onlyOwner + F-06 bounds (<= MAX_ANNUAL_INTEREST_RATE)
        revert NotImplemented();
    }

    function modifierOracle(
        address /* nouvelOracle */
    )
        external
        onlyOwner
    {
        // TODO [Rami]: implement F-01 onlyOwner + F-03 zero-address & contract check
        revert NotImplemented();
    }

    function transfererPropriete(
        address /* nouveauProprietaire */
    )
        external
        onlyOwner
    {
        // TODO [Rami]: implement F-01 Ownable2Step transferOwnership + zero-address check
        revert NotImplemented();
    }

    function retirerFondsAdmin(
        uint256 /* montant */
    )
        external
        onlyOwner
        nonReentrant
    {
        // TODO [Rami]: implement F-01 onlyOwner + surplus-only check (cannot touch user collateral)
        revert NotImplemented();
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function _safeTransferETH(address to, uint256 amount) internal {
        // TODO [Rami]: finalize in F-08 PR (low-level .call{value: amount}("") + EthTransferFailed check)
        (bool ok,) = payable(to).call{ value: amount }("");
        if (!ok) revert EthTransferFailed();
    }

    receive() external payable {
        // TODO [Rami]: finalize in F-08 PR — reject unaccounted direct ETH transfers
        revert DirectEthNotAllowed();
    }
}
