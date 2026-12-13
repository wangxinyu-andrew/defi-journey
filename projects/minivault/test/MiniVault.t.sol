// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "../lib/forge-std/src/Test.sol";
import {MiniVault} from "../contracts/MiniVault.sol";
import {MiniStablecoin} from "../contracts/MiniStablecoin.sol";
import {MockOracle} from "./mocks/MockOracle.sol";

contract MiniVaultTest is Test {
    MiniVault internal vault;
    MiniStablecoin internal stablecoin;
    address internal alice = address(0xA11CE);
    MockOracle internal oracle;

    function setUp() public {
        oracle = new MockOracle(3000e18);
        vault = new MiniVault(oracle);

        stablecoin = vault.stablecoin();
        vm.deal(alice, 10 ether);
    }

    function testDepositRecordsCollateral() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);

        vm.prank(alice);
        vault.deposit{value: 2 ether}();

        assertEq(vault.collateralETH(alice), 3 ether);
        assertEq(address(vault).balance, 3 ether);
        assertEq(alice.balance, 7 ether);
    }

    function testBorrowMintsStablecoinAndRecordsDebt() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        vm.prank(alice);
        vault.borrow(2000e18);

        assertEq(vault.debt(alice), 2000e18);
        assertEq(stablecoin.balanceOf(alice), 2000e18);
        assertEq(stablecoin.totalSupply(), 2000e18);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
    }

    function testBorrowRevertsWhenUnderCollateralized() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        vm.expectRevert(bytes("Not enough collateral"));
        vm.prank(alice);
        vault.borrow(2001e18);

        assertEq(vault.debt(alice), 0);
        assertEq(stablecoin.balanceOf(alice), 0);
        assertEq(stablecoin.totalSupply(), 0);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
    }

    function testWithdrawRevertsWhenPositionWouldBecomeUnhealthy() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        vm.prank(alice);
        vault.borrow(2000e18);

        vm.expectRevert(bytes("Position would be unhealthy"));
        vm.prank(alice);
        vault.withdraw(0.1 ether);

        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
        assertEq(alice.balance, 9 ether);
        assertEq(vault.debt(alice), 2000e18);
        assertEq(stablecoin.balanceOf(alice), 2000e18);
        assertEq(stablecoin.totalSupply(), 2000e18);
    }

    function testPriceDropMakesPositionUnhealthy() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        vm.prank(alice);
        vault.borrow(2000e18);

        assertEq(vault.collateralRatio(alice), 150e18);

        oracle.setPrice(2000e18);

        assertEq(vault.collateralRatio(alice), 100e18);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(vault.debt(alice), 2000e18);
        assertEq(stablecoin.balanceOf(alice), 2000e18);
    }

    function testBorrowRevertsWhenOracleReturnsZero() public {
        vm.prank(alice);
        vault.deposit{value: 1 ether}();

        oracle.setPrice(0);

        vm.expectRevert(bytes("Invalid ETH Price"));
        vm.prank(alice);
        vault.borrow(100e18);

        assertEq(vault.debt(alice), 0);
        assertEq(stablecoin.balanceOf(alice), 0);
        assertEq(stablecoin.totalSupply(), 0);
        assertEq(vault.collateralETH(alice), 1 ether);
    }

    function testBorrowAccumulatesDebt() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();
        vault.borrow(1000e18);
        vault.borrow(500e18);
        vm.stopPrank();

        assertEq(vault.debt(alice), 1500e18);
        assertEq(stablecoin.balanceOf(alice), 1500e18);
        assertEq(stablecoin.totalSupply(), 1500e18);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
    }

    function testRepayRevertsWithoutApproval() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();
        vault.borrow(1000e18);
        vm.stopPrank();

        assertEq(stablecoin.allowance(alice, address(vault)), 0);

        vm.expectRevert(bytes("Insufficient allowance"));
        vm.prank(alice);
        vault.repay(1000e18);

        assertEq(vault.debt(alice), 1000e18);
        assertEq(stablecoin.balanceOf(alice), 1000e18);
        assertEq(stablecoin.totalSupply(), 1000e18);
        assertEq(stablecoin.allowance(alice, address(vault)), 0);
        assertEq(stablecoin.balanceOf(address(vault)), 0);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
    }

    function testRepayAfterApproval() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();
        vault.borrow(1000e18);
        stablecoin.approve(address(vault), 1000e18);
        vm.stopPrank();

        assertEq(vault.debt(alice), 1000e18);
        assertEq(stablecoin.balanceOf(alice), 1000e18);
        assertEq(stablecoin.totalSupply(), 1000e18);
        assertEq(stablecoin.allowance(alice, address(vault)), 1000e18);

        vm.prank(alice);
        vault.repay(400e18);

        assertEq(vault.debt(alice), 600e18);
        assertEq(stablecoin.balanceOf(alice), 600e18);
        assertEq(stablecoin.totalSupply(), 600e18);
        assertEq(stablecoin.allowance(alice, address(vault)), 600e18);
        assertEq(stablecoin.balanceOf(address(vault)), 0);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);

        vm.prank(alice);
        vault.repay(600e18);

        assertEq(vault.debt(alice), 0);
        assertEq(stablecoin.balanceOf(alice), 0);
        assertEq(stablecoin.totalSupply(), 0);
        assertEq(stablecoin.allowance(alice, address(vault)), 0);
        assertEq(stablecoin.balanceOf(address(vault)), 0);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
    }

    function testRepayRevertsWhenAmountExceedsDebt() public {
        vm.startPrank(alice);
        vault.deposit{value: 1 ether}();
        vault.borrow(1000e18);
        vm.stopPrank();

        vm.expectRevert(bytes("Too much repay"));
        vm.prank(alice);
        vault.repay(1100e18);

        assertEq(vault.debt(alice), 1000e18);
        assertEq(stablecoin.balanceOf(alice), 1000e18);
        assertEq(stablecoin.totalSupply(), 1000e18);
        assertEq(stablecoin.allowance(alice, address(vault)), 0);
        assertEq(stablecoin.balanceOf(address(vault)), 0);
        assertEq(vault.collateralETH(alice), 1 ether);
        assertEq(address(vault).balance, 1 ether);
    }
}
