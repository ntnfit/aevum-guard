// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AevumGuard} from "../src/AevumGuard.sol";
import {ITUSD8} from "../src/ITUSD8.sol";

/// @notice Fork test against REAL QDay Aevum Testnet (Chain ID 44005) and real tUSD8 contract.
contract AevumGuardForkTest is Test {
    address internal constant REAL_TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    ITUSD8 internal tusd8;
    AevumGuard internal guard;

    address internal owner = makeAddr("aevum-owner");
    address internal agent = makeAddr("aevum-agent");
    address internal vendor = makeAddr("aevum-vendor");

    function setUp() public {
        vm.createSelectFork("https://rpc-test.qday.info");
        tusd8 = ITUSD8(REAL_TUSD8);
        guard = new AevumGuard(REAL_TUSD8);
        deal(REAL_TUSD8, owner, 500_000_000); // 500 tUSD8 (6 decimals) on local fork
    }

    function testFork_RealTUSD8MetadataAndAgentFlow() public {
        assertEq(block.chainid, 44005);
        assertEq(tusd8.decimals(), 6);
        assertEq(tusd8.symbol(), "tUSD8");

        vm.startPrank(owner);
        tusd8.approve(address(guard), 100_000_000);
        guard.deposit(100_000_000);
        guard.grantAgentPolicy(agent, 25_000_000, 50_000_000, uint64(block.timestamp + 3 days), true, "Aevum Agent");
        guard.setPayeeAllowed(agent, vendor, true);
        vm.stopPrank();

        uint256 invId = guard.createInvoice(vendor, 15_000_000, 0, "INV-AEVUM-01");

        vm.prank(agent);
        guard.payInvoiceAsAgent(owner, invId);

        assertEq(tusd8.balanceOf(vendor), 15_000_000);
        assertEq(guard.vaultBalance(owner), 85_000_000);
    }
}
