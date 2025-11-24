//newcheck.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract DailyCheckIn {
    mapping(address => uint256) public lastCheckInDay;
    mapping(address => uint256) public totalCheckIns;

    event CheckedIn(address indexed user, uint256 day, uint256 totalCheckIns);

    function _currentDay() internal view returns (uint256) {
        return block.timestamp / 1 days;
    }

    function checkIn() external {
        uint256 today = _currentDay();
        uint256 lastDay = lastCheckInDay[msg.sender];
        require(today > lastDay, "Already checked in today");

        lastCheckInDay[msg.sender] = today;
        unchecked {
            totalCheckIns[msg.sender] += 1;
        }

        emit CheckedIn(msg.sender, today, totalCheckIns[msg.sender]);
    }

    function getUserTotal(address user) external view returns (uint256) {
        return totalCheckIns[user];
    }

    function hasCheckedInToday(address user) external view returns (bool) {
        return lastCheckInDay[user] == _currentDay();
    }
}
