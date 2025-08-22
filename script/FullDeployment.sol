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

contract FullDeployment is Script, DeploymentUtils {

  struct Contracts {
    AvantCoin avantcoin;
    StakedAvantCoinV2 stakedAvantcoin;
    AvantMintingV2 avantMinting;
  }

  uint256 public constant MAX_AVASSET_MINT_PER_BLOCK = 250 ether;
  uint256 public constant MAX_AVASSET_REDEEM_PER_BLOCK = 250 ether;

  address public constant COLLATERAL  = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; // wETH on Ethereum
  address public constant CUSTODIAN   = 0xd0f02713D9905D4F08512F3305Eee1CAC47D6ac9; // avETH - Mint Deposit Vault
  address public constant MINTER      = 0xAF6fd55A83B0F85b4f330E2B25512C2b669786D2; // Bot
  address public constant REDEEMER    = 0xAF6fd55A83B0F85b4f330E2B25512C2b669786D2; // Bot
  address public constant REWARDER    = 0xDB87E930065bC4c9cC4273672A64bF8E2761F1d8; // Reward Distributor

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
      MAX_AVASSET_MINT_PER_BLOCK,
      MAX_AVASSET_REDEEM_PER_BLOCK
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
