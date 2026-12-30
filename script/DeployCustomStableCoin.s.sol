// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC1967Proxy} from "../src/ERC1967Proxy.sol";
import {CustomStableCoinV1} from "../src/CustomStableCoinV1.sol";
import {CustomStableCoinV2} from "../src/CustomStableCoinV2.sol";

interface Vm {
    function startBroadcast() external;
    function stopBroadcast() external;
    function envAddress(string calldata) external returns (address);
}

/// @title DeployCustomStableCoin
/// @notice V1 implementation + ERC1967 proxy deploy karta hai, initialize proxy ke through hota hai.
///         V2 implementation bhi deploy kar deta hai taake baad mein upgradeToAndCall se upgrade ho sake.
/// @dev Chalana: forge script script/DeployCustomStableCoin.s.sol --rpc-url <RPC> --broadcast --private-key <KEY>
///      Owner deployer hoga (msg.sender broadcast mein). Asal use mein OWNER env se bhi le sakte ho.
contract DeployCustomStableCoin {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function run() external returns (ERC1967Proxy proxy, CustomStableCoinV1 implementationV1, CustomStableCoinV2 implementationV2) {
        vm.startBroadcast();
        implementationV1 = new CustomStableCoinV1();
        bytes memory initData = abi.encodeWithSelector(
            CustomStableCoinV1.initialize.selector, "Custom Stable Coin", "CSC", msg.sender
        );
        proxy = new ERC1967Proxy(address(implementationV1), initData);
        implementationV2 = new CustomStableCoinV2();
        vm.stopBroadcast();
        return (proxy, implementationV1, implementationV2);
    }

    /// @notice Upgrade ki misal: proxy par V1 interface se upgradeToAndCall call karo.
    /// @dev Yeh sirf reference hai, run() mein khud nahi chalta.
    function upgradeExample(address proxyAddress, address implementationV2Address, uint256 mintCap) external {
        bytes memory data = abi.encodeWithSelector(CustomStableCoinV2.initializeV2.selector, mintCap);
        CustomStableCoinV1(proxyAddress).upgradeToAndCall(implementationV2Address, data);
    }
}
