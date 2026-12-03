// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IPriceOracle {
    // 1 ETH 的美元价格，使用 18 位小数精度。
    function getETHPrice() external view returns (uint256);
}