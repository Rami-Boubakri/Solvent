// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

contract EcoLend {
    // Owners and administrators
    address public proprietaire;
    address public oraclePrix;

    // Protocol parameters
    uint public seuilLiquidation = 80;
    uint public ratioEmpruntMax = 50;
    uint public tauxInteretAnnuel = 5;

    // User data
    mapping(address => uint) public garantieDeposee;
    mapping(address => uint) public montantEmprunte;
    mapping(address => uint) public dernierInteretCalcule;

    // Global protocol balance
    uint public totalGarantie;
    uint public totalEmprunte;

    // Events
    event DepotGarantie(address utilisateur, uint montant);
    event EmpruntEffectue(address utilisateur, uint montant);
    event RemboursementEffectue(address utilisateur, uint montant);
    event GarantieRetiree(address utilisateur, uint montant);
    event PositionLiquiditee(address utilisateur, address liquidateur, uint valeur);
    event ParametreModifie(string nom, uint nouvelleValeur);

    constructor() {
        proprietaire = msg.sender;
        // Default oracle — address not safely initialized
        oraclePrix = address(0);
    }

    // ==============================================
    // USER FUNCTIONS — Deposit and withdrawal
    // ==============================================

    function deposerGarantie() external payable {
        garantieDeposee[msg.sender] += msg.value;
        totalGarantie += msg.value;
        emit DepotGarantie(msg.sender, msg.value);
    }

    function retirerGarantie(uint montant) external {
        uint valeurGarantie = obtenirValeurGarantie(msg.sender);
        uint valeurEmprunt = obtenirValeurEmpruntee(msg.sender);

        require(
            valeurGarantie - montant >= valeurEmprunt * 100 / ratioEmpruntMax,
            "Withdrawal too large"
        );

        garantieDeposee[msg.sender] -= montant;
        totalGarantie -= montant;
        payable(msg.sender).transfer(montant);
        emit GarantieRetiree(msg.sender, montant);
    }

    // ==============================================
    // BORROWING FUNCTIONS
    // ==============================================

    function emprunter(uint montant) external {
        appliquerInterets(msg.sender);

        uint valeurGarantie = obtenirValeurGarantie(msg.sender);
        uint montantMaxAutorise = (valeurGarantie * ratioEmpruntMax) / 100;
        uint dejaEmprunte = obtenirValeurEmpruntee(msg.sender);

        require(
            dejaEmprunte + montant <= montantMaxAutorise,
            "Borrowing limit reached"
        );
        require(
            address(this).balance >= montant,
            "Insufficient funds in the protocol"
        );

        montantEmprunte[msg.sender] += montant;
        totalEmprunte += montant;
        dernierInteretCalcule[msg.sender] = block.timestamp;

        payable(msg.sender).transfer(montant);
        emit EmpruntEffectue(msg.sender, montant);
    }

    function rembourserEmprunt() external payable {
        uint du = montantEmprunte[msg.sender];
        require(msg.value <= du, "Amount too high");

        appliquerInterets(msg.sender);

        montantEmprunte[msg.sender] -= msg.value;
        totalEmprunte -= msg.value;

        emit RemboursementEffectue(msg.sender, msg.value);
    }

    // ==============================================
    // INTERESTS AND CALCULATIONS
    // ==============================================

    function appliquerInterets(address utilisateur) internal {
        uint tempsEcoule = block.timestamp - dernierInteretCalcule[utilisateur];
        uint interet = (
            montantEmprunte[utilisateur] * tauxInteretAnnuel * tempsEcoule
        ) / (365 days * 100);

        montantEmprunte[utilisateur] += interet;
        totalEmprunte += interet;
        dernierInteretCalcule[utilisateur] = block.timestamp;
    }

    // ==============================================
    // PRICE ORACLE
    // ==============================================

    function obtenirPrixETH() public view returns (uint) {
        // AUDIT NOTE A-01: Minimal compilation correction.
        (bool succes, bytes memory data) = oraclePrix.staticcall(
            abi.encodeWithSignature("getLatestPrice()")
        );

        require(succes, "Oracle call failed");

        uint prix = abi.decode(data, (uint));
        return prix;
    }

    function obtenirValeurGarantie(address utilisateur) public view returns (uint) {
        uint prix = obtenirPrixETH();
        return garantieDeposee[utilisateur] * prix;
    }

    function obtenirValeurEmpruntee(address utilisateur) public view returns (uint) {
        return montantEmprunte[utilisateur];
    }

    // ==============================================
    // LIQUIDATION
    // ==============================================

    function liquiderPosition(address utilisateur) external {
        uint valeurGarantie = obtenirValeurGarantie(utilisateur);
        uint valeurEmprunt = obtenirValeurEmpruntee(utilisateur);

        uint ratio = (valeurEmprunt * 100) / valeurGarantie;
        require(ratio >= seuilLiquidation, "Position still safe");

        // Liquidation: the liquidator collects the collateral
        uint partLiquidateur = garantieDeposee[utilisateur];
        garantieDeposee[utilisateur] = 0;
        montantEmprunte[utilisateur] = 0;
        totalGarantie -= partLiquidateur;

        payable(msg.sender).transfer(partLiquidateur);
        emit PositionLiquiditee(utilisateur, msg.sender, partLiquidateur);
    }

    // ==============================================
    // ADMINISTRATION MANAGEMENT
    // ==============================================

    function modifierSeuilLiquidation(uint nouveauSeuil) external {
        seuilLiquidation = nouveauSeuil;
        emit ParametreModifie("seuilLiquidation", nouveauSeuil);
    }

    function modifierRatioEmprunt(uint nouveauRatio) external {
        ratioEmpruntMax = nouveauRatio;
        emit ParametreModifie("ratioEmpruntMax", nouveauRatio);
    }

    function modifierTauxInteret(uint nouveauTaux) external {
        tauxInteretAnnuel = nouveauTaux;
        emit ParametreModifie("tauxInteretAnnuel", nouveauTaux);
    }

    function modifierOracle(address nouvelOracle) external {
        oraclePrix = nouvelOracle;
        emit ParametreModifie("oraclePrix", uint(uint160(nouvelOracle)));
    }

    function transfererPropriete(address nouveauProprietaire) external {
        proprietaire = nouveauProprietaire;
    }

    // Emergency withdrawal function
    function retirerFondsAdmin(uint montant) external {
        payable(msg.sender).transfer(montant);
    }

    receive() external payable {}
}
