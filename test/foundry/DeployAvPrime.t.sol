// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import "../../script/DeployAvPrime.sol";
import "../../contracts/AvantCoin.sol";
import "../../contracts/AvantMintingV2.sol";
import "../../contracts/interfaces/IAvantMinting.sol";

contract MockUSDC6 is ERC20 {
  constructor() ERC20("USD Coin", "USDC") {}

  function decimals() public pure override returns (uint8) {
    return 6;
  }

  function mint(address to, uint256 amount) external {
    _mint(to, amount);
  }
}

contract DeployAvPrimeTest is Test {
  DeployAvPrime internal deployScript;
  DeployAvPrime.Contracts internal deployed;

  uint256 internal constant DEPLOYER_PK = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
  uint256 internal constant USER_PK = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;

  address internal deployer;
  address internal user;

  bytes32 internal constant MINTER_ROLE = keccak256("MINTER_ROLE");
  bytes32 internal constant REDEEMER_ROLE = keccak256("REDEEMER_ROLE");

  function setUp() public {
    vm.chainId(1);
    deployer = vm.addr(DEPLOYER_PK);
    user = vm.addr(USER_PK);
    vm.deal(deployer, 10 ether);

    // Place a 6-decimal mock USDC at Ethereum's canonical USDC address for offline simulation.
    MockUSDC6 mockImpl = new MockUSDC6();
    vm.etch(0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48, address(mockImpl).code);

    deployScript = new DeployAvPrime();
    vm.setEnv("PRIVATE_KEY", vm.toString(bytes32(DEPLOYER_PK)));
    deployed = deployScript.run();
  }

  function test_TokenMetadata() public {
    assertEq(deployed.avantcoin.name(), "avPRIME");
    assertEq(deployed.avantcoin.symbol(), "avPRIME");
    assertEq(deployed.avantcoin.decimals(), 18);
    assertTrue(deployed.avantcoin.minters(address(deployed.avantMinting)));
    assertEq(deployed.avantcoin.owner(), deployer);
  }

  function test_MintingWiringAndLimits() public {
    AvantMintingV2 minting = deployed.avantMinting;
    assertEq(address(minting.avantcoin()), address(deployed.avantcoin));
    assertEq(minting.maxMintPerBlock(), 3_000_000 ether);
    assertEq(minting.maxRedeemPerBlock(), 3_000_000 ether);
    assertEq(minting.owner(), deployer);
    assertTrue(minting.hasRole(minting.DEFAULT_ADMIN_ROLE(), deployer));
    assertTrue(minting.hasRole(MINTER_ROLE, deployScript.MINTER()));
    assertTrue(minting.hasRole(REDEEMER_ROLE, deployScript.REDEEMER()));
    assertEq(deployScript.CUSTODIAN(), 0xB2871E13D3C34421740b14C1AAc7bBf7EdBd934f);
    assertEq(deployScript.MINTER(), 0xAF6fd55A83B0F85b4f330E2B25512C2b669786D2);
    assertEq(deployScript.FORDEFI_ADMIN(), 0xd4d23209aaE8630bf386b7393763a5b7865e57cb);
  }

  function test_MintAndRedeemFlow() public {
    address usdc = deployScript.COLLATERAL();
    address custodian = deployScript.CUSTODIAN();
    address bot = deployScript.MINTER();

    uint256 usdcAmount = 1_000e6;
    uint256 avPrimeAmount = 1_000 ether;

    MockUSDC6(usdc).mint(user, usdcAmount);
    vm.prank(user);
    IERC20(usdc).approve(address(deployed.avantMinting), usdcAmount);

    IAvantMinting.Order memory mintOrder = IAvantMinting.Order({
      order_type: IAvantMinting.OrderType.MINT,
      expiry: block.timestamp + 1 hours,
      nonce: 1,
      benefactor: user,
      beneficiary: user,
      collateral_asset: usdc,
      collateral_amount: usdcAmount,
      avantcoin_amount: avPrimeAmount
    });

    address[] memory routeAddrs = new address[](1);
    routeAddrs[0] = custodian;
    uint256[] memory routeRatios = new uint256[](1);
    routeRatios[0] = 100_00;
    IAvantMinting.Route memory route = IAvantMinting.Route({addresses: routeAddrs, ratios: routeRatios});

    IAvantMinting.Signature memory mintSig = _signOrder(mintOrder, USER_PK);

    vm.prank(bot);
    deployed.avantMinting.mint(mintOrder, route, mintSig);

    assertEq(deployed.avantcoin.balanceOf(user), avPrimeAmount);
    assertEq(IERC20(usdc).balanceOf(custodian), usdcAmount);

    // Fund AvantMintingV2 with USDC from custodian and execute redeem
    vm.prank(custodian);
    IERC20(usdc).transfer(address(deployed.avantMinting), usdcAmount);

    vm.prank(user);
    deployed.avantcoin.approve(address(deployed.avantMinting), avPrimeAmount);

    IAvantMinting.Order memory redeemOrder = IAvantMinting.Order({
      order_type: IAvantMinting.OrderType.REDEEM,
      expiry: block.timestamp + 1 hours,
      nonce: 2,
      benefactor: user,
      beneficiary: user,
      collateral_asset: usdc,
      collateral_amount: usdcAmount,
      avantcoin_amount: avPrimeAmount
    });
    IAvantMinting.Signature memory redeemSig = _signOrder(redeemOrder, USER_PK);

    vm.prank(bot);
    deployed.avantMinting.redeem(redeemOrder, redeemSig);

    assertEq(deployed.avantcoin.balanceOf(user), 0);
    assertEq(IERC20(usdc).balanceOf(user), usdcAmount);
  }

  function test_RevertsAbove3MBlockCap() public {
    address usdc = deployScript.COLLATERAL();
    address custodian = deployScript.CUSTODIAN();
    address bot = deployScript.MINTER();

    uint256 overCapUsdc = 3_000_001e6;
    uint256 overCapAvPrime = 3_000_001 ether;

    MockUSDC6(usdc).mint(user, overCapUsdc);
    vm.prank(user);
    IERC20(usdc).approve(address(deployed.avantMinting), overCapUsdc);

    IAvantMinting.Order memory order = IAvantMinting.Order({
      order_type: IAvantMinting.OrderType.MINT,
      expiry: block.timestamp + 1 hours,
      nonce: 99,
      benefactor: user,
      beneficiary: user,
      collateral_asset: usdc,
      collateral_amount: overCapUsdc,
      avantcoin_amount: overCapAvPrime
    });

    address[] memory routeAddrs = new address[](1);
    routeAddrs[0] = custodian;
    uint256[] memory routeRatios = new uint256[](1);
    routeRatios[0] = 100_00;
    IAvantMinting.Route memory route = IAvantMinting.Route({addresses: routeAddrs, ratios: routeRatios});

    IAvantMinting.Signature memory sig = _signOrder(order, USER_PK);

    vm.prank(bot);
    vm.expectRevert(IAvantMinting.MaxMintPerBlockExceeded.selector);
    deployed.avantMinting.mint(order, route, sig);
  }

  function test_TwoStepAdminHandoffToFordefi() public {
    address fordefi = deployScript.FORDEFI_ADMIN();

    vm.startPrank(deployer);
    deployed.avantcoin.transferOwnership(fordefi);
    deployed.avantMinting.transferAdmin(fordefi);
    vm.stopPrank();

    vm.startPrank(fordefi);
    deployed.avantcoin.acceptOwnership();
    deployed.avantMinting.acceptAdmin();
    vm.stopPrank();

    assertEq(deployed.avantcoin.owner(), fordefi);
    assertEq(deployed.avantMinting.owner(), fordefi);
    assertTrue(deployed.avantMinting.hasRole(deployed.avantMinting.DEFAULT_ADMIN_ROLE(), fordefi));
    assertFalse(deployed.avantMinting.hasRole(deployed.avantMinting.DEFAULT_ADMIN_ROLE(), deployer));
  }

  function _signOrder(IAvantMinting.Order memory order, uint256 signerPk)
    internal
    view
    returns (IAvantMinting.Signature memory)
  {
    bytes32 digest = deployed.avantMinting.hashOrder(order);
    (uint8 v, bytes32 r, bytes32 s) = vm.sign(signerPk, digest);
    return IAvantMinting.Signature({
      signature_type: IAvantMinting.SignatureType.EIP712,
      signature_bytes: abi.encodePacked(r, s, v)
    });
  }
}
