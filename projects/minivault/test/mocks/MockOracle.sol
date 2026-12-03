// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IPriceOracle} from "../../contracts/interfaces/IPriceOracle.sol";

// 仅用于测试：允许手动设置价格，包括用于测试的错误价格。
contract MockOracle is IPriceOracle {
    uint256 private price;

    constructor (uint256 initialPrice) {
        price = initialPrice;
    }

    function setPrice(uint256 newPrice) external {
        price = newPrice;
    }

    function getETHPrice() external view override returns (uint256) {
        return price;
    }
}