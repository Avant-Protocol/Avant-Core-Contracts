// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "forge-std/console.sol";
import "forge-std/Script.sol";

import "./utils/DeploymentUtils.sol";
import "../contracts/AvantCoin.sol";
import "../contracts/AvantMintingV2.sol";
import "../contracts/interfaces/IAvantCoin.sol";
import "../contracts/interfaces/IAvantMinting.sol";

/// @title DeployAvPrime
/// @notice Phase 1 Ethereum Mainnet Core deployment for avPRIME:
///           1. AvantCoin ("avPRIME" / "avPRIME", 18 decimals, ERC20Burnable + ERC20Permit)
///           2. AvantMintingV2 (USDC collateral, avPRIME MDV custodian, 3M per-block caps)
///
///         Intentionally skips StakedAvantCoinV2 (savPRIME) — savPRIME + InstantRedeemer
///         will deploy in Phase 2 after audit and point directly at this deployed avPRIME address.
///
/// Usage:
///   forge script script/DeployAvPrime.sol \
///     --slow --broadcast --chain-id 1 \
///     --etherscan-api-key $ETHERSCAN_API_KEY --verify \
///     --build-info --build-info-path deployment \
///     --rpc-url $RPC_URL
contract DeployAvPrime is Script, DeploymentUtils {
  struct Contracts {
    AvantCoin avantcoin;
    AvantMintingV2 avantMinting;
  }

  uint256 public constant ETHEREUM_CHAIN_ID = 1;

  uint256 public constant MAX_AVASSET_MINT_PER_BLOCK = 3_000_000 ether;
  uint256 public constant MAX_AVASSET_REDEEM_PER_BLOCK = 3_000_000 ether;

  address public constant COLLATERAL    = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48; // USDC on Ethereum
  address public constant CUSTODIAN     = 0xB2871E13D3C34421740b14C1AAc7bBf7EdBd934f; // avPRIME - Mint Deposit Vault
  address public constant MINTER        = 0xAF6fd55A83B0F85b4f330E2B25512C2b669786D2; // Avant Bot (Ethereum)
  address public constant REDEEMER      = 0xAF6fd55A83B0F85b4f330E2B25512C2b669786D2; // Avant Bot (Ethereum)
  address public constant FORDEFI_ADMIN = 0xd4d23209aaE8630bf386b7393763a5b7865e57cb; // Fordefi Admin (all chains)

  function run() public virtual returns (Contracts memory contracts) {
    require(block.chainid == ETHEREUM_CHAIN_ID, "wrong chain: expected Ethereum mainnet (1)");
    uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
    contracts = deployment(deployerPrivateKey);
  }

  function deployment(uint256 deployerPrivateKey) public returns (Contracts memory contracts) {
    address deployerAddress = vm.addr(deployerPrivateKey);
    uint256 deployerBalance = deployerAddress.balance;
    console.log("Deployer -> %s", deployerAddress);
    console.log("Balance  -> %s", deployerBalance);

    vm.startBroadcast(deployerPrivateKey);

    console.log("Deploying AvantCoin (avPRIME)...");
    contracts.avantcoin = new AvantCoin(deployerAddress);
    console.log("Deployed avPRIME to %s", address(contracts.avantcoin));

    _utilsIsOwner(deployerAddress, address(contracts.avantcoin));

    IAvantCoin iAvantcoin = IAvantCoin(address(contracts.avantcoin));

    address[] memory assets = new address[](1);
    assets[0] = COLLATERAL;

    address[] memory custodians = new address[](1);
    custodians[0] = CUSTODIAN;

    console.log("Deploying AvantMintingV2 (avPRIME)...");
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

    console.log("");
    console.log("=== POST-DEPLOYMENT CHECKLIST (avPRIME CORE) ===");
    console.log("1. [DEPLOYER -> FORDEFI] Transfer ownership on avPRIME (Ownable2Step):");
    console.log("   Target: %s", address(contracts.avantcoin));
    console.log("   Call:   transferOwnership(%s)", FORDEFI_ADMIN);
    console.log("   Then from Fordefi: acceptOwnership()");
    console.log("");
    console.log("2. [DEPLOYER -> FORDEFI] Transfer admin on AvantMintingV2 (SingleAdminAccessControl):");
    console.log("   Target: %s", address(contracts.avantMinting));
    console.log("   Call:   transferAdmin(%s)", FORDEFI_ADMIN);
    console.log("   Then from Fordefi: acceptAdmin()");
    console.log("");
    console.log("3. [MAX DEPLOY] Export AVPRIME_ADDRESS=%s and run DeployNewProductV2 (avPRIME-ethereum)", address(contracts.avantcoin));
    console.log("4. [GIT] Tag this commit: git tag -a deploy/avprime-eth -m \"avPRIME Ethereum mainnet deployment\"");
  }
}
