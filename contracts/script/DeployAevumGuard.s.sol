// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {AevumGuard} from "../src/AevumGuard.sol";

contract DeployAevumGuard is Script {
    // Official QDay Aevum Testnet (Chain ID 44005) tUSD8 address
    address public constant AEVUM_TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external returns (AevumGuard guard) {
        address tokenAddr = vm.envOr("TUSD8_ADDRESS", AEVUM_TUSD8);
        vm.startBroadcast();
        guard = new AevumGuard(tokenAddr);
        vm.stopBroadcast();

        console2.log("AevumGuard deployed at:", address(guard));
        console2.log("Configured tUSD8 token:", tokenAddr);
    }
}
