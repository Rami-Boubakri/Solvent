// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// @title  MaliciousOracle
/// @notice Controllable mock price oracle used in audit PoCs to demonstrate F-02 (oracle manipulation).
/// @dev    Matches the `getLatestPrice() returns (uint256)` signature expected by EcoLend_vulnerable.sol.
contract MaliciousOracle {
    uint256 private _price;

    constructor(uint256 initialPrice) {
        _price = initialPrice;
    }

    function setPrice(uint256 newPrice) external {
        _price = newPrice;
    }

    function getLatestPrice() external view returns (uint256) {
        return _price;
    }
}
