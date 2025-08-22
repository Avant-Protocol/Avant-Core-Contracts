// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "forge-std/console.sol";
import "forge-std/Script.sol";

import "../contracts/mock/MockWETH9.sol";

contract MockTokenDeployment is Script {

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

    console.log("Deploying mock token...");
    MockWETH9 mockToken = new MockWETH9();
    console.log("Deployed mock token to %s", address(mockToken));

    vm.stopBroadcast();
  }
}
