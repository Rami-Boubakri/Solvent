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

    // F-07: historical interest-rate checkpoints.
    struct RateCheckpoint {
        uint256 timestamp;
        uint256 rate;
    }

    RateCheckpoint[] private rateCheckpoints;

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

        rateCheckpoints.push(RateCheckpoint({ timestamp: block.timestamp, rate: tauxInteretAnnuel }));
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

        // Clear fractional interest when the debt is fully repaid.
        if (remboursement >= dette) {
            uint256 excedent = remboursement - dette;
            remboursement = dette;

            montantEmprunte[msg.sender] = 0;
            totalEmprunte -= remboursement;
            interetRestant[msg.sender] = 0;

            if (excedent > 0) {
                _safeTransferETH(msg.sender, excedent);
            }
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

        // Clear fractional remainder if liquidation closes the debt.
        if (remboursement == dette) {
            interetRestant[utilisateur] = 0;
        }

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

    /// @notice Accrue interest using the rate applicable to each historical interval.
    /// @dev Interest compounds at each rate checkpoint and each accrual call.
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

        uint256 denominateur = 365 days * 100;
        uint256 reste = interetRestant[utilisateur];
        uint256 interetTotal;
        uint256 cursor = dernierCalcul;
        uint256 tauxCourant;

        // Find the rate that was active at the user's last accrual.
        for (uint256 i = 0; i < rateCheckpoints.length; i++) {
            RateCheckpoint memory checkpoint = rateCheckpoints[i];

            if (checkpoint.timestamp <= cursor) {
                tauxCourant = checkpoint.rate;
            } else {
                break;
            }
        }

        // Accrue interest separately across each rate-change interval.
        for (uint256 i = 0; i < rateCheckpoints.length; i++) {
            RateCheckpoint memory checkpoint = rateCheckpoints[i];

            if (checkpoint.timestamp <= cursor) continue;
            if (checkpoint.timestamp >= block.timestamp) break;

            uint256 duree = checkpoint.timestamp - cursor;

            (uint256 interet, uint256 nouveauReste) = _calculateInterest(dette, tauxCourant, duree, reste, denominateur);

            dette += interet;
            interetTotal += interet;
            reste = nouveauReste;

            cursor = checkpoint.timestamp;
            tauxCourant = checkpoint.rate;
        }

        // Accrue the final interval using the latest applicable rate.
        uint256 dureeFinale = block.timestamp - cursor;

        (uint256 interetFinal, uint256 resteFinal) =
            _calculateInterest(dette, tauxCourant, dureeFinale, reste, denominateur);

        interetTotal += interetFinal;
        reste = resteFinal;

        if (interetTotal > 0) {
            montantEmprunte[utilisateur] += interetTotal;
            totalEmprunte += interetTotal;
        }

        interetRestant[utilisateur] = reste;
        dernierInteretCalcule[utilisateur] = block.timestamp;
    }

    /// @notice Calculate interest and preserve its fractional remainder.
    function _calculateInterest(
        uint256 dette,
        uint256 taux,
        uint256 duree,
        uint256 restePrecedent,
        uint256 denominateur
    ) internal pure returns (uint256 interet, uint256 nouveauReste) {
        if (duree == 0 || taux == 0 || dette == 0) {
            return (0, restePrecedent);
        }

        uint256 multiplicateur = taux * duree;

        interet = Math.mulDiv(dette, multiplicateur, denominateur);

        uint256 reste = mulmod(dette, multiplicateur, denominateur);
        uint256 resteTotal = reste + restePrecedent;

        if (resteTotal >= denominateur) {
            interet += 1;
            resteTotal -= denominateur;
        }

        nouveauReste = resteTotal;
    }

    // =========================================================================
    // RAMI'S SECTION — Oracle (F-02, F-03), Admin & Bounds (F-01, F-06),
    //                  Safe ETH Handling (F-08)
    // =========================================================================

    /// @notice Reads the ETH/USD price from Chainlink with full freshness and round validation.
    /// @dev    Fixes F-02 (manipulable oracle) and guards against EOA/invalid feeds (F-03).
    function obtenirPrixETH() public view returns (uint256) {
        if (address(priceFeed).code.length == 0) {
            revert InvalidOraclePrice();
        }

        (uint80 roundId, int256 answer,, uint256 updatedAt, uint80 answeredInRound) = priceFeed.latestRoundData();

        if (answer <= 0) {
            revert InvalidOraclePrice();
        }
        if (updatedAt == 0 || block.timestamp < updatedAt || block.timestamp - updatedAt > MAX_ORACLE_STALENESS) {
            revert StaleOraclePrice();
        }
        if (answeredInRound < roundId) {
            revert IncompleteOracleRound();
        }

        return uint256(answer);
    }

    /// @notice Updates the liquidation threshold within safe bounds while keeping seuilLiquidation > ratioEmpruntMax.
    function modifierSeuilLiquidation(uint256 nouveauSeuil) external onlyOwner {
        if (
            nouveauSeuil < MIN_LIQUIDATION_THRESHOLD || nouveauSeuil > MAX_LIQUIDATION_THRESHOLD
                || nouveauSeuil <= ratioEmpruntMax
        ) {
            revert InvalidParameter("seuilLiquidation", nouveauSeuil);
        }

        seuilLiquidation = nouveauSeuil;
        emit ParametreModifie("seuilLiquidation", nouveauSeuil);
    }

    /// @notice Updates the max borrow ratio within safe bounds while keeping ratioEmpruntMax < seuilLiquidation.
    function modifierRatioEmprunt(uint256 nouveauRatio) external onlyOwner {
        if (nouveauRatio < MIN_BORROW_RATIO || nouveauRatio > MAX_BORROW_RATIO || nouveauRatio >= seuilLiquidation) {
            revert InvalidParameter("ratioEmpruntMax", nouveauRatio);
        }

        ratioEmpruntMax = nouveauRatio;
        emit ParametreModifie("ratioEmpruntMax", nouveauRatio);
    }

    /// @notice Update the annual interest rate without changing past accrual periods.
    function modifierTauxInteret(uint256 nouveauTaux) external onlyOwner {
        if (nouveauTaux > MAX_ANNUAL_INTEREST_RATE) {
            revert InvalidParameter("tauxInteretAnnuel", nouveauTaux);
        }

        _recordRateCheckpoint(nouveauTaux);
        tauxInteretAnnuel = nouveauTaux;

        emit ParametreModifie("tauxInteretAnnuel", nouveauTaux);
    }

    /// @dev Record the new rate and its effective timestamp.
    function _recordRateCheckpoint(uint256 nouveauTaux) internal {
        uint256 length = rateCheckpoints.length;

        if (length > 0 && rateCheckpoints[length - 1].timestamp == block.timestamp) {
            rateCheckpoints[length - 1].rate = nouveauTaux;
        } else {
            rateCheckpoints.push(RateCheckpoint({ timestamp: block.timestamp, rate: nouveauTaux }));
        }
    }

    /// @notice Updates the Chainlink price feed address (owner-only, non-zero contract required).
    function modifierOracle(address nouvelOracle) external onlyOwner {
        if (nouvelOracle == address(0)) {
            revert ZeroAddress();
        }
        if (nouvelOracle.code.length == 0) {
            revert InvalidOraclePrice();
        }

        oraclePrix = nouvelOracle;
        priceFeed = AggregatorV3Interface(nouvelOracle);
        emit ParametreModifie("oraclePrix", uint256(uint160(nouvelOracle)));
    }

    /// @notice Initiates a two-step ownership transfer (Ownable2Step); new owner must call acceptOwnership().
    function transfererPropriete(address nouveauProprietaire) external onlyOwner {
        if (nouveauProprietaire == address(0)) {
            revert ZeroAddress();
        }

        transferOwnership(nouveauProprietaire);
    }

    /// @notice Withdraws only protocol surplus ETH above total user collateral (cannot touch user deposits).
    function retirerFondsAdmin(uint256 montant) external onlyOwner nonReentrant {
        if (montant == 0) {
            revert ZeroAmount();
        }

        uint256 surplus = address(this).balance > totalGarantie ? address(this).balance - totalGarantie : 0;
        if (montant > surplus) {
            revert InsufficientLiquidity();
        }

        _safeTransferETH(owner(), montant);
    }

    /// @notice Emergency circuit breaker — pauses state-changing user actions.
    function pause() external onlyOwner {
        _pause();
    }

    /// @notice Resumes protocol operations after an emergency pause.
    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Sends ETH via low-level call instead of .transfer() so smart-contract wallets never run out of gas (F-08).
    function _safeTransferETH(address to, uint256 amount) internal {
        (bool ok,) = payable(to).call{ value: amount }("");
        if (!ok) {
            revert EthTransferFailed();
        }
    }

    /// @notice Rejects direct raw ETH transfers to prevent unaccounted balance drift and stranded user funds (F-08).
    receive() external payable {
        revert DirectEthNotAllowed();
    }
}
