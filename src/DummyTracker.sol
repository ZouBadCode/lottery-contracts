// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice same as LotteryManager interface
interface IUserValueTracker {
    function getUserTotalValue(address user) external view returns (uint256);
}

/// @title DummyTracker
/// @notice 測試用：給使用者高互動金額、多抽獎次數
/// @dev 勿用於 production
contract DummyTracker is IUserValueTracker {
    uint256 public constant FAKE_VALUE = 1e22;

    function getUserTotalValue(address /* user */) external pure override returns (uint256) {
        return FAKE_VALUE;
    }
}
