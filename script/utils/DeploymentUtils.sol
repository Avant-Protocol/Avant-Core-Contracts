// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/**
 * solhint-disable private-vars-leading-underscore
 */

import "forge-std/Vm.sol";
import {StdUtils} from "forge-std/StdUtils.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract DeploymentUtils is StdUtils {

  error USER_NOT_OWNER();
  error USER_LACKS_ROLE();

  // Deployment checks //

  // Ensures that the given user is the owner of the specified contract
  function _utilsIsOwner(address user, address contractAddr) internal view {
    address owner = Ownable(contractAddr).owner();

    if (owner != user) revert USER_NOT_OWNER();
  }

  // Ensures that given user has a certain role
  function _utilsHasRole(bytes32 role, address user, address contractAddr) internal view {
    bool userHasRole = IAccessControl(contractAddr).hasRole(role, user);

    if (!userHasRole) revert USER_LACKS_ROLE();
  }
}
