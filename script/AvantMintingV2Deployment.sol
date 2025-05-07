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

contract AvantMintingV2Deployment is Script, DeploymentUtils {

  uint256 public constant MAX_AVUSD_MINT_PER_BLOCK = 1_000_000 ether;
  uint256 public constant MAX_AVUSD_REDEEM_PER_BLOCK = 100_000 ether;

  address public constant AVUSD       = 0x24dE8771bC5DdB3362Db529Fc3358F2df3A0E346; // avUSD
  address public constant COLLATERAL  = 0xB97EF9Ef8734C71904D8002F8b6Bc66Dd9c48a6E; // USDC
  address public constant CUSTODIAN   = 0x3BbCb84fCDE71063D8C396e6C54F5dC3D19EE0EC; // avUSD - Mint Deposit Vault
  address public constant MINTER      = 0x7A8B07Ea80E613efa89e6473b54bA5a2778C5da8; // Avant Auto Minter
  address public constant REDEEMER    = 0xD5456b9AB991768601bEdF1159C51009D43C698D; // Avant Bot Vault

  function run() public virtual {
    uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
    deployment(deployerPrivateKey);
  }

  function deployment(uint256 deployerPrivateKey) public {
    address deployerAddress = vm.addr(deployerPrivateKey);
    uint256 deployerBalance = deployerAddress.balance;
    console.log("Deployer -> %s", deployerAddress);
    console.log("Balance -> %s", deployerBalance);

    vm.startBroadcast(deployerPrivateKey);

    address[] memory assets = new address[](1);
    assets[0] = COLLATERAL;

    address[] memory custodians = new address[](1);
    custodians[0] = address(CUSTODIAN);

    console.log("Deploying AvantMintingV2...");
    
    AvantMintingV2 avantMinting = new AvantMintingV2(
      IAvantCoin(AVUSD),
      assets,
      custodians,
      deployerAddress,
      MAX_AVUSD_MINT_PER_BLOCK,
      MAX_AVUSD_REDEEM_PER_BLOCK
    );
    console.log("Deployed AvantMintingV2 to %s", address(avantMinting));

    _utilsIsOwner(deployerAddress, address(avantMinting));
    _utilsHasRole(avantMinting.DEFAULT_ADMIN_ROLE(), deployerAddress, address(avantMinting));

    bytes32 MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 REDEEMER_ROLE = keccak256("REDEEMER_ROLE");

    avantMinting.grantRole(MINTER_ROLE, MINTER);
    avantMinting.grantRole(REDEEMER_ROLE, REDEEMER);

    vm.stopBroadcast();
  }
}
