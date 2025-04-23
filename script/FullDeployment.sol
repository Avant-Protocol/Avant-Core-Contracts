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
    MockToken mockToken;
    AvantCoin avantcoin;
    StakedAvantCoinV2 stakedAvantcoin;
    AvantMintingV2 avantMinting;
  }

  uint256 public constant MAX_AVUSD_MINT_PER_BLOCK = 100_000e18;
  uint256 public constant MAX_AVUSD_REDEEM_PER_BLOCK = 100_000e18;
  address public constant CUSTODIAN = 0x19596e1D6cd97916514B5DBaA4730781eFE49975;
  address public constant MINTER = 0xE183B9cB073B83c74DDff041748E162cac1b8e1a;
  address public constant REDEEMER = 0x19596e1D6cd97916514B5DBaA4730781eFE49975;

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
    contracts.stakedAvantcoin = new StakedAvantCoinV2(contracts.avantcoin, deployerAddress, deployerAddress);
    console.log("Deployed StakedAvantcoin to %s", address(contracts.stakedAvantcoin));

    _utilsIsOwner(deployerAddress, address(contracts.stakedAvantcoin));
    _utilsHasRole(contracts.stakedAvantcoin.DEFAULT_ADMIN_ROLE(), deployerAddress, address(contracts.stakedAvantcoin));

    IAvantCoin iAvantcoin = IAvantCoin(address(contracts.avantcoin));

    console.log("Deploying MockToken...");
    contracts.mockToken = new MockToken("mock BTC.b", "mock BTC.b", 18, deployerAddress);
    console.log("Deployed MockToken to %s", address(contracts.mockToken));

    address[] memory assets = new address[](1);
    assets[0] = address(contracts.mockToken);

    address[] memory custodians = new address[](1);
    custodians[0] = address(CUSTODIAN);

    console.log("Deploying AvantMintingV2...");
    contracts.avantMinting = new AvantMintingV2(
      iAvantcoin,
      assets,
      custodians,
      deployerAddress,
      MAX_AVUSD_MINT_PER_BLOCK,
      MAX_AVUSD_REDEEM_PER_BLOCK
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
