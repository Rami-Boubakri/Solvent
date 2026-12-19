// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// @title  IEcoLend
/// @notice Shared interface matching EcoLend's external ABI so EcoLendAttaquant can run
///         identical attacks against EcoLend (vulnerable) in Step 2 and EcoLendSecurise in Step 4.
interface IEcoLend {
    // State getters
    function proprietaire() external view returns (address);
    function oraclePrix() external view returns (address);
    function seuilLiquidation() external view returns (uint256);
    function ratioEmpruntMax() external view returns (uint256);
    function tauxInteretAnnuel() external view returns (uint256);
    function garantieDeposee(address utilisateur) external view returns (uint256);
    function montantEmprunte(address utilisateur) external view returns (uint256);
    function dernierInteretCalcule(address utilisateur) external view returns (uint256);
    function totalGarantie() external view returns (uint256);
    function totalEmprunte() external view returns (uint256);

    // Core lending functions
    function deposerGarantie() external payable;
    function retirerGarantie(uint256 montant) external;
    function emprunter(uint256 montant) external;
    function rembourserEmprunt() external payable;
    function liquiderPosition(address utilisateur) external payable;

    // View helpers
    function obtenirPrixETH() external view returns (uint256);
    function obtenirValeurGarantie(address utilisateur) external view returns (uint256);
    function obtenirValeurEmpruntee(address utilisateur) external view returns (uint256);

    // Admin functions
    function modifierSeuilLiquidation(uint256 nouveauSeuil) external;
    function modifierRatioEmprunt(uint256 nouveauRatio) external;
    function modifierTauxInteret(uint256 nouveauTaux) external;
    function modifierOracle(address nouvelOracle) external;
    function transfererPropriete(address nouveauProprietaire) external;
    function retirerFondsAdmin(uint256 montant) external;
}
