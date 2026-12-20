// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { EcoLendSecurise } from "../../src/secured/EcoLend_Securise.sol";

/// @title  Chainlink Mainnet-Fork Verification Test
/// @notice Verifies EcoLendSecurise.obtenirPrixETH() against the real Ethereum Mainnet
///         Chainlink ETH/USD AggregatorV3Interface feed (0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419).
/// @dev    Skips live fork tests automatically when MAINNET_RPC_URL is not set (so CI stays green).
///         Run live with:
///         MAINNET_RPC_URL=https://ethereum-rpc.publicnode.com forge test --match-path test/fork/ChainlinkOracleFork.t.sol -vv
contract ChainlinkOracleForkTest is Test {
    /// @notice Official Chainlink ETH/USD Price Feed on Ethereum Mainnet (8 decimals).
    address internal constant CHAINLINK_ETH_USD_MAINNET = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    function test_chainlinkMainnetFeedConstantIsNonZero() public pure {
        assertTrue(CHAINLINK_ETH_USD_MAINNET != address(0), "mainnet feed address configured");
    }

    function testFork_readsLiveMainnetChainlinkEthUsdPrice() public {
        string memory rpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpcUrl).length == 0) {
            vm.skip(true);
            return;
        }

        vm.createSelectFork(rpcUrl);

        EcoLendSecurise ecoLend = new EcoLendSecurise(CHAINLINK_ETH_USD_MAINNET);
        uint256 price = ecoLend.obtenirPrixETH();

        console2.log("=== [Mainnet Fork] Live Chainlink ETH/USD Feed ===");
        console2.log("Block number:      ", block.number);
        console2.log("ETH/USD (8 dec):   ", price);
        console2.log("ETH/USD (whole $): ", price / 1e8);

        assertGt(price, 100e8, "ETH/USD price above $100 sanity floor");
        assertLt(price, 100_000e8, "ETH/USD price below $100,000 sanity ceiling");
    }

    function testFork_rejectsStaleMainnetChainlinkPriceAfterTimeWarp() public {
        string memory rpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpcUrl).length == 0) {
            vm.skip(true);
            return;
        }

        vm.createSelectFork(rpcUrl);

        EcoLendSecurise ecoLend = new EcoLendSecurise(CHAINLINK_ETH_USD_MAINNET);
        uint256 freshPrice = ecoLend.obtenirPrixETH();
        assertGt(freshPrice, 0, "fresh mainnet price read succeeded");

        // Warp past MAX_ORACLE_STALENESS (1 hour) without any new Chainlink heartbeat
        vm.warp(block.timestamp + ecoLend.MAX_ORACLE_STALENESS() + 1);

        vm.expectRevert(EcoLendSecurise.StaleOraclePrice.selector);
        ecoLend.obtenirPrixETH();
    }
}
