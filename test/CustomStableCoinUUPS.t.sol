// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC1967Proxy} from "../src/ERC1967Proxy.sol";
import {CustomStableCoinV1} from "../src/CustomStableCoinV1.sol";
import {CustomStableCoinV2} from "../src/CustomStableCoinV2.sol";

interface Vm {
    function prank(address) external;
    function startPrank(address) external;
    function stopPrank() external;
    function deal(address, uint256) external;
    function expectRevert(bytes4) external;
    function expectRevert(bytes calldata) external;
    function warp(uint256) external;
    function sign(uint256, bytes32) external returns (uint8, bytes32, bytes32);
    function addr(uint256) external returns (address);
}

/// @notice UUPS stablecoin tests - bina forge-std ke. Upgrade par state preservation lazmi test hai.
contract CustomStableCoinUUPSTest {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    CustomStableCoinV1 internal implementationV1;
    ERC1967Proxy internal proxy;
    CustomStableCoinV1 internal token; // proxy ko V1 interface se dekho

    address internal OWNER = address(0x0B055);
    address internal USER = address(0xA11CE);
    address internal MINTER = address(0x1117E2);
    address internal STRANGER = address(0x57A9);

    function setUp() public {
        implementationV1 = new CustomStableCoinV1();
        bytes memory initData =
            abi.encodeWithSelector(CustomStableCoinV1.initialize.selector, "Custom Stable Coin", "CSC", OWNER);
        proxy = new ERC1967Proxy(address(implementationV1), initData);
        token = CustomStableCoinV1(address(proxy));
    }

    function assertEq(uint256 a, uint256 b, string memory m) internal pure {
        require(a == b, m);
    }

    function assertEqAddr(address a, address b, string memory m) internal pure {
        require(a == b, m);
    }

    function assertTrue(bool c, string memory m) internal pure {
        require(c, m);
    }

    function _upgradeToV2(uint256 mintCap) internal returns (CustomStableCoinV2) {
        CustomStableCoinV2 implementationV2 = new CustomStableCoinV2();
        bytes memory data = abi.encodeWithSelector(CustomStableCoinV2.initializeV2.selector, mintCap);
        vm.prank(OWNER);
        token.upgradeToAndCall(address(implementationV2), data);
        return CustomStableCoinV2(address(proxy));
    }

    // ---------- V1 basics ----------
    function testInitializeSetsState() public view {
        require(keccak256(bytes(token.name())) == keccak256(bytes("Custom Stable Coin")), "name ghalat");
        require(keccak256(bytes(token.symbol())) == keccak256(bytes("CSC")), "symbol ghalat");
        assertEqAddr(token.owner(), OWNER, "owner ghalat");
        assertEq(token.version(), 1, "version 1 hona chahiye");
        assertEq(token.initializedVersion(), 1, "initialized version 1");
        assertEqAddr(proxy.implementation(), address(implementationV1), "proxy impl V1");
    }

    function testCannotInitializeTwice() public {
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__AlreadyInitialized.selector);
        token.initialize("Hack", "HCK", STRANGER);
    }

    function testImplementationCannotBeInitializedDirectly() public {
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__AlreadyInitialized.selector);
        implementationV1.initialize("Hack", "HCK", STRANGER);
    }

    function testOwnerCanMintAndUserCanTransferBurn() public {
        vm.prank(OWNER);
        token.mint(USER, 1000e18);
        assertEq(token.balanceOf(USER), 1000e18, "mint balance");
        assertEq(token.totalSupply(), 1000e18, "supply");

        vm.startPrank(USER);
        token.transfer(STRANGER, 250e18);
        token.burn(100e18);
        vm.stopPrank();
        assertEq(token.balanceOf(USER), 650e18, "user balance transfer+burn ke baad");
        assertEq(token.balanceOf(STRANGER), 250e18, "stranger balance");
        assertEq(token.totalSupply(), 900e18, "supply burn ke baad");
    }

    function testStrangerCannotMint() public {
        vm.prank(STRANGER);
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__NotMinter.selector);
        token.mint(STRANGER, 100e18);
    }

    function testMinterRoleCanMintThenRevoked() public {
        vm.prank(OWNER);
        token.setMinter(MINTER, true);
        vm.prank(MINTER);
        token.mint(USER, 500e18);
        assertEq(token.balanceOf(USER), 500e18, "minter ne mint kiya");

        vm.prank(OWNER);
        token.setMinter(MINTER, false);
        vm.prank(MINTER);
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__NotMinter.selector);
        token.mint(USER, 1e18);
    }

    function testTransferFromWithAllowance() public {
        vm.prank(OWNER);
        token.mint(USER, 300e18);
        vm.prank(USER);
        token.approve(STRANGER, 120e18);
        vm.prank(STRANGER);
        token.transferFrom(USER, STRANGER, 120e18);
        assertEq(token.balanceOf(STRANGER), 120e18, "allowance se transfer");
        assertEq(token.allowance(USER, STRANGER), 0, "allowance khatam");
    }

    // ---------- Upgrade ----------
    function testUpgradePreservesBalancesAndState() public {
        // V1 mein state banao
        vm.startPrank(OWNER);
        token.setMinter(MINTER, true);
        token.mint(USER, 1000e18);
        token.mint(STRANGER, 777e18);
        vm.stopPrank();
        vm.prank(USER);
        token.approve(STRANGER, 55e18);

        address proxyBefore = address(proxy);
        CustomStableCoinV2 tokenV2 = _upgradeToV2(10_000e18);

        // Proxy address wahi, implementation badal gayi, version 2
        assertEqAddr(address(tokenV2), proxyBefore, "proxy address wahi rehna chahiye");
        assertTrue(proxy.implementation() != address(implementationV1), "implementation badalni chahiye");
        assertEq(tokenV2.version(), 2, "version 2");
        assertEq(tokenV2.initializedVersion(), 2, "initialized version 2");

        // Saara purana state preserve
        assertEq(tokenV2.balanceOf(USER), 1000e18, "USER balance preserve");
        assertEq(tokenV2.balanceOf(STRANGER), 777e18, "STRANGER balance preserve");
        assertEq(tokenV2.totalSupply(), 1777e18, "totalSupply preserve");
        assertEqAddr(tokenV2.owner(), OWNER, "owner preserve");
        assertTrue(tokenV2.isMinter(MINTER), "minter role preserve");
        assertEq(tokenV2.allowance(USER, STRANGER), 55e18, "allowance preserve");
        require(keccak256(bytes(tokenV2.name())) == keccak256(bytes("Custom Stable Coin")), "name preserve");
        assertEq(tokenV2.mintCap(), 10_000e18, "naya mintCap set");
        assertTrue(!tokenV2.paused(), "paused false se shuru");
    }

    function testOnlyOwnerCanUpgrade() public {
        CustomStableCoinV2 implementationV2 = new CustomStableCoinV2();
        vm.prank(STRANGER);
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__NotOwner.selector);
        token.upgradeToAndCall(address(implementationV2), "");
    }

    function testUpgradeToNonUUPSContractReverts() public {
        // Ek aam contract jo proxiableUUID nahi deta
        NonUUPS bad = new NonUUPS();
        vm.prank(OWNER);
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__InvalidImplementation.selector);
        token.upgradeToAndCall(address(bad), "");
    }

    function testInitializeV2CannotRunTwice() public {
        CustomStableCoinV2 tokenV2 = _upgradeToV2(0);
        vm.expectRevert(CustomStableCoinV1.CustomStableCoin__AlreadyInitialized.selector);
        tokenV2.initializeV2(123e18);
    }

    // ---------- V2 features ----------
    function testV2PauseBlocksTransferAndMint() public {
        vm.prank(OWNER);
        token.mint(USER, 1000e18);
        CustomStableCoinV2 tokenV2 = _upgradeToV2(0);

        vm.prank(OWNER);
        tokenV2.pause();
        assertTrue(tokenV2.paused(), "paused hona chahiye");

        vm.prank(USER);
        vm.expectRevert(CustomStableCoinV2.CustomStableCoinV2__Paused.selector);
        tokenV2.transfer(STRANGER, 1e18);

        vm.prank(OWNER);
        vm.expectRevert(CustomStableCoinV2.CustomStableCoinV2__Paused.selector);
        tokenV2.mint(USER, 1e18);

        vm.prank(OWNER);
        tokenV2.unpause();
        vm.prank(USER);
        tokenV2.transfer(STRANGER, 100e18);
        assertEq(tokenV2.balanceOf(STRANGER), 100e18, "unpause ke baad transfer chala");
    }

    function testV2MintCapEnforced() public {
        vm.prank(OWNER);
        token.mint(USER, 900e18);
        CustomStableCoinV2 tokenV2 = _upgradeToV2(1000e18);

        vm.prank(OWNER);
        tokenV2.mint(USER, 100e18); // bilkul cap tak, theek hai
        assertEq(tokenV2.totalSupply(), 1000e18, "cap tak mint");

        vm.prank(OWNER);
        vm.expectRevert(CustomStableCoinV2.CustomStableCoinV2__MintCapExceeded.selector);
        tokenV2.mint(USER, 1e18);

        // Burn karne se cap mein jagah banti hai
        vm.prank(USER);
        tokenV2.burn(50e18);
        vm.prank(OWNER);
        tokenV2.mint(USER, 50e18);
        assertEq(tokenV2.totalSupply(), 1000e18, "burn ke baad dobara mint");
    }

    function testV2StillMintsAndBurnsNormally() public {
        CustomStableCoinV2 tokenV2 = _upgradeToV2(0); // cap 0 = unlimited
        vm.prank(OWNER);
        tokenV2.mint(USER, 5000e18);
        vm.prank(USER);
        tokenV2.burn(2000e18);
        assertEq(tokenV2.balanceOf(USER), 3000e18, "V2 mint/burn normal");
    }
}

/// @dev UUPS compatible nahi hai, upgrade reject hona chahiye.
contract NonUUPS {
    function hello() external pure returns (string memory) {
        return "hello";
    }
}
