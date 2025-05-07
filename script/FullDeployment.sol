// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "forge-std/console.sol";
import "forge-std/Script.sol";
import {StdUtils} from "forge-std/StdUtils.sol";

import "./utils/DeploymentUtils.sol";
import "../contracts/AvantCoin.sol";
import "../contracts/AvantMintingV2.sol";
import "../contracts/StakedAvantCoinV2.sol";
import "../contracts/interfaces/IAvantCoin.sol";
import "../contracts/interfaces/IAvantMinting.sol";
import "../contracts/mock/MockToken.sol";

contract FullDeployment is Script, DeploymentUtils {

  struct Contracts {
    // MockToken mockToken;
    AvantCoin avantcoin;
    StakedAvantCoinV2 stakedAvantcoin;
    AvantMintingV2 avantMinting;
  }

  uint256 public constant MAX_AVBTC_MINT_PER_BLOCK = 10 ether;
  uint256 public constant MAX_AVBTC_REDEEM_PER_BLOCK = 10 ether;

  address public constant CUSTODIAN   = 0x87e1dD7cc15c81af70BBED82ebE89Ecdd68d53F2; // avBTC - Mint Deposit Vault
  address public constant MINTER      = 0x7A8B07Ea80E613efa89e6473b54bA5a2778C5da8; // Avant Auto Minter
  address public constant COLLATERAL  = 0x152b9d0FdC40C096757F570A51E494bd4b943E50; // BTC.b
  address public constant REDEEMER    = 0xD5456b9AB991768601bEdF1159C51009D43C698D; // Avant Bot Vault
  address public constant REWARDER    = 0xCcD5DF8b17DD97Bf1e8CeAEB36C1294D03715Aa3; // Reward Distributor Vault

  function run() public virtual {
    uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
    deployment(deployerPrivateKey);
  }

  function deployment(uint256 deployerPrivateKey) public {
    address deployerAddress = vm.addr(deployerPrivateKey);
    uint256 deployerBalance = deployerAddress.balance;
    console.log("Deployer -> %s", deployerAddress);
    console.log("Balance -> %s", deployerBalance);

    Contracts memory contracts;

    vm.startBroadcast(deployerPrivateKey);

    console.log("Deploying Avantcoin...");
    contracts.avantcoin = new AvantCoin(deployerAddress);
    console.log("Deployed Avantcoin to %s", address(contracts.avantcoin));

    _utilsIsOwner(deployerAddress, address(contracts.avantcoin));

    console.log("Deploying StakedAvantcoin...");
    contracts.stakedAvantcoin = new StakedAvantCoinV2(contracts.avantcoin, REWARDER, deployerAddress);
    console.log("Deployed StakedAvantcoin to %s", address(contracts.stakedAvantcoin));
    contracts.stakedAvantcoin.setCooldownDuration(7 days);

    _utilsIsOwner(deployerAddress, address(contracts.stakedAvantcoin));
    _utilsHasRole(contracts.stakedAvantcoin.DEFAULT_ADMIN_ROLE(), deployerAddress, address(contracts.stakedAvantcoin));

    IAvantCoin iAvantcoin = IAvantCoin(address(contracts.avantcoin));

    // console.log("Deploying MockToken...");
    // contracts.mockToken = new MockToken("mock BTC.b", "mock BTC.b", 18, deployerAddress);
    // console.log("Deployed MockToken to %s", address(contracts.mockToken));

    address[] memory assets = new address[](1);
    assets[0] = COLLATERAL;

    address[] memory custodians = new address[](1);
    custodians[0] = address(CUSTODIAN);

    console.log("Deploying AvantMintingV2...");
    contracts.avantMinting = new AvantMintingV2(
      iAvantcoin,
      assets,
      custodians,
      deployerAddress,
      MAX_AVBTC_MINT_PER_BLOCK,
      MAX_AVBTC_REDEEM_PER_BLOCK
    );
    console.log("Deployed AvantMintingV2 to %s", address(contracts.avantMinting));

    contracts.avantcoin.setMinter(address(contracts.avantMinting), true);

    _utilsIsOwner(deployerAddress, address(contracts.avantMinting));
    _utilsHasRole(contracts.avantMinting.DEFAULT_ADMIN_ROLE(), deployerAddress, address(contracts.avantMinting));

    bytes32 MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 REDEEMER_ROLE = keccak256("REDEEMER_ROLE");

    contracts.avantMinting.grantRole(MINTER_ROLE, MINTER);
    contracts.avantMinting.grantRole(REDEEMER_ROLE, REDEEMER);

    vm.stopBroadcast();
  }
}
