// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { Ownable2Step } from "@openzeppelin/contracts/access/Ownable2Step.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";
import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";
import { AggregatorV3Interface } from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

/// @title EcoLendSecurise — Hardened EcoLend Lending Protocol
/// @notice Preserves EcoLend business features while remediating F-01 through F-08.
/// @dev Ownership split:
///      Rami: Constructor, Oracle, Admin, Bounds, Safe ETH and receive().
///      Rayen: Deposit, Withdraw, Borrow, Repay, Interest and Liquidation.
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

    // Rayen: 5% liquidation incentive.
    uint256 public constant LIQUIDATION_BONUS = 5;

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

    // Rayen: fractional interest remainder, in numerator units.
    mapping(address => uint256) public interetRestant;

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
    // CONSTRUCTOR — RAMI
    // =========================================================================

    constructor(address initialOracle) Ownable(msg.sender) {
        if (initialOracle == address(0)) revert ZeroAddress();

        oraclePrix = initialOracle;
        priceFeed = AggregatorV3Interface(initialOracle);
    }

    function proprietaire() external view returns (address) {
        return owner();
    }

    // =========================================================================
    // RAYEN'S SECTION — F-04, F-05, F-07
    // =========================================================================

    /// @notice Deposit ETH as collateral.
    function deposerGarantie() external payable whenNotPaused {
        if (msg.value == 0) revert ZeroAmount();

        garantieDeposee[msg.sender] += msg.value;
        totalGarantie += msg.value;

        if (dernierInteretCalcule[msg.sender] == 0) {
            dernierInteretCalcule[msg.sender] = block.timestamp;
        }

        emit DepotGarantie(msg.sender, msg.value);
    }

    /// @notice Withdraw collateral while maintaining the borrowing limit.
    function retirerGarantie(uint256 montant) external nonReentrant whenNotPaused {
        if (montant == 0) revert ZeroAmount();

        _appliquerInterets(msg.sender);

        uint256 garantie = garantieDeposee[msg.sender];

        if (montant > garantie) {
            revert WithdrawalTooLarge();
        }

        uint256 garantieRestante = garantie - montant;
        uint256 dette = montantEmprunte[msg.sender];

        // F-04: collateral and debt are both denominated in wei.
        uint256 detteMaximale = Math.mulDiv(garantieRestante, ratioEmpruntMax, 100);

        if (dette > detteMaximale) {
            revert WithdrawalTooLarge();
        }

        garantieDeposee[msg.sender] = garantieRestante;
        totalGarantie -= montant;

        _safeTransferETH(msg.sender, montant);

        emit GarantieRetiree(msg.sender, montant);
    }

    /// @notice Borrow ETH against deposited ETH collateral.
    function emprunter(uint256 montant) external nonReentrant whenNotPaused {
        if (montant == 0) revert ZeroAmount();

        _appliquerInterets(msg.sender);

        uint256 garantie = garantieDeposee[msg.sender];
        uint256 dette = montantEmprunte[msg.sender];

        // F-04: both amounts use the same unit (wei).
        uint256 limiteEmprunt = Math.mulDiv(garantie, ratioEmpruntMax, 100);

        if (dette > limiteEmprunt || montant > limiteEmprunt - dette) {
            revert BorrowingLimitExceeded();
        }

        if (address(this).balance < montant) {
            revert InsufficientLiquidity();
        }

        montantEmprunte[msg.sender] = dette + montant;
        totalEmprunte += montant;

        if (dernierInteretCalcule[msg.sender] == 0) {
            dernierInteretCalcule[msg.sender] = block.timestamp;
        }

        _safeTransferETH(msg.sender, montant);

        emit EmpruntEffectue(msg.sender, montant);
    }

    /// @notice Repay outstanding debt, refunding any excess ETH.
    function rembourserEmprunt() external payable nonReentrant whenNotPaused {
        if (msg.value == 0) revert ZeroAmount();

        _appliquerInterets(msg.sender);

        uint256 dette = montantEmprunte[msg.sender];

        if (dette == 0) {
            revert InsufficientRepayment();
        }

        uint256 remboursement = msg.value;

        if (remboursement > dette) {
            uint256 excedent = remboursement - dette;
            remboursement = dette;

            montantEmprunte[msg.sender] = 0;
            totalEmprunte -= remboursement;

            _safeTransferETH(msg.sender, excedent);
        } else {
            montantEmprunte[msg.sender] = dette - remboursement;
            totalEmprunte -= remboursement;
        }

        emit RemboursementEffectue(msg.sender, remboursement);
    }

    /// @notice Liquidate an unhealthy position against an ETH repayment.
    function liquiderPosition(address utilisateur) external payable nonReentrant whenNotPaused {
        if (utilisateur == address(0)) revert ZeroAddress();
        if (utilisateur == msg.sender) revert InvalidParameter("liquidator", 0);
        if (msg.value == 0) revert ZeroAmount();

        _appliquerInterets(utilisateur);

        uint256 garantie = garantieDeposee[utilisateur];
        uint256 dette = montantEmprunte[utilisateur];

        if (garantie == 0 || dette == 0) {
            revert PositionStillSafe();
        }

        // F-04: compare ETH collateral and ETH debt directly.
        uint256 ratioDette = Math.mulDiv(dette, 100, garantie);

        if (ratioDette < seuilLiquidation) {
            revert PositionStillSafe();
        }

        // F-05: the liquidator must repay part or all of the debt.
        if (msg.value > dette) {
            revert InsufficientRepayment();
        }

        uint256 remboursement = msg.value;

        // The liquidator receives a 5% bonus on the repaid amount.
        uint256 garantieSaisie = Math.mulDiv(remboursement, 100 + LIQUIDATION_BONUS, 100);

        if (garantieSaisie > garantie) {
            revert WithdrawalTooLarge();
        }

        // Checks-Effects-Interactions: update accounting before ETH transfer.
        montantEmprunte[utilisateur] = dette - remboursement;
        totalEmprunte -= remboursement;

        garantieDeposee[utilisateur] = garantie - garantieSaisie;
        totalGarantie -= garantieSaisie;

        _safeTransferETH(msg.sender, garantieSaisie);

        emit PositionLiquiditee(utilisateur, msg.sender, garantieSaisie);
    }

    /// @notice Return collateral in wei.
    function obtenirValeurGarantie(address utilisateur) public view returns (uint256) {
        return garantieDeposee[utilisateur];
    }

    /// @notice Return debt in wei.
    function obtenirValeurEmpruntee(address utilisateur) public view returns (uint256) {
        return montantEmprunte[utilisateur];
    }

    /// @notice Accrue interest while preserving fractional remainders.
    function _appliquerInterets(address utilisateur) internal {
        uint256 dernierCalcul = dernierInteretCalcule[utilisateur];

        if (dernierCalcul == 0) {
            dernierInteretCalcule[utilisateur] = block.timestamp;
            return;
        }

        uint256 tempsEcoule = block.timestamp - dernierCalcul;

        if (tempsEcoule == 0) return;

        uint256 dette = montantEmprunte[utilisateur];

        if (dette == 0) {
            dernierInteretCalcule[utilisateur] = block.timestamp;
            interetRestant[utilisateur] = 0;
            return;
        }

        // Annual interest = debt * annual rate * elapsed time
        //                    / (365 days * 100).
        uint256 denominateur = 365 days * 100;
        uint256 multiplicateur = tauxInteretAnnuel * tempsEcoule;

        uint256 interet = Math.mulDiv(dette, multiplicateur, denominateur);

        uint256 reste = mulmod(dette, multiplicateur, denominateur);

        // Carry forward fractions from previous calculations.
        uint256 resteTotal = reste + interetRestant[utilisateur];

        if (resteTotal >= denominateur) {
            interet += 1;
            resteTotal -= denominateur;
        }

        interetRestant[utilisateur] = resteTotal;

        if (interet > 0) {
            montantEmprunte[utilisateur] += interet;
            totalEmprunte += interet;
        }

        dernierInteretCalcule[utilisateur] = block.timestamp;
    }

    // =========================================================================
    // RAMI'S SECTION — UNCHANGED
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
