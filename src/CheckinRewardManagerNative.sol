// CheckInRewardManagerNative.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice 讀取既有 DailyCheckIn 用的介面
/// @dev 你的 DailyCheckIn 需要有 getUserTotal(address) view returns (uint256)
///      如果沒有，但有 public totalCheckIns(user)，可以改成對應函式。
interface IDailyCheckIn {
    function getUserTotal(address user) external view returns (uint256);
}

/// @title Check-In Reward Manager (Native SEI Rewards)
/// @notice
///  - 不負責簽到，只負責發獎勵。
///  - 根據 DailyCheckIn 的累積簽到次數，在 1 / 2 / 3 / 5 天時給一次性 SEI 獎勵。
///  - 獎勵資金需事先由 owner 轉入本合約。
contract CheckInRewardManagerNative {
    /*//////////////////////////////////////////////////////////////
                                OWNERSHIP
    //////////////////////////////////////////////////////////////*/

    address public owner;

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    constructor(address _dailyCheckIn) {
        require(_dailyCheckIn != address(0), "invalid checkin");
        owner = msg.sender;
        dailyCheckIn = IDailyCheckIn(_dailyCheckIn);

        // 固定支援的里程碑：1, 2, 3, 5 天（累積簽到次數）
        milestones.push(1);
        milestones.push(2);
        milestones.push(3);
        milestones.push(5);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "zero");
        owner = newOwner;
    }

    /*//////////////////////////////////////////////////////////////
                           LINK TO CHECK-IN
    //////////////////////////////////////////////////////////////*/

    IDailyCheckIn public dailyCheckIn;

    /// @notice 如果未來換新的 DailyCheckIn 合約，可以更新來源
    function setDailyCheckIn(address _dailyCheckIn) external onlyOwner {
        require(_dailyCheckIn != address(0), "invalid");
        dailyCheckIn = IDailyCheckIn(_dailyCheckIn);
    }

    /*//////////////////////////////////////////////////////////////
                         MILESTONES & REWARDS
    //////////////////////////////////////////////////////////////*/

    // 固定里程碑列表：1 / 2 / 3 / 5
    uint256[] public milestones;

    /// @notice 單一里程碑的 SEI 獎勵設定
    struct MilestoneReward {
        uint256 amount;   // 發放的 SEI 數量（wei 單位）
        bool enabled;     // 是否啟用
    }

    // milestone => reward config
    mapping(uint256 => MilestoneReward) public rewardConfigs;

    // user => milestone => 是否已領過
    mapping(address => mapping(uint256 => bool)) public claimed;

    event MilestoneRewardConfigured(
        uint256 indexed milestone,
        uint256 amount,
        bool enabled
    );

    event MilestoneClaimed(
        address indexed user,
        uint256 indexed milestone,
        uint256 amount
    );

    /// @notice 回傳支援的所有里程碑（[1,2,3,5]）
    function getMilestones() external view returns (uint256[] memory) {
        return milestones;
    }

    /// @notice 設定某個里程碑的 SEI 獎勵
    /// @dev amount 單位是 wei，1 SEI = 1e18 wei
    function setMilestoneReward(
        uint256 milestone,
        uint256 amount,
        bool enabled
    ) external onlyOwner {
        require(_isSupportedMilestone(milestone), "milestone not supported");

        rewardConfigs[milestone] = MilestoneReward({
            amount: amount,
            enabled: enabled
        });

        emit MilestoneRewardConfigured(milestone, amount, enabled);
    }

    function _isSupportedMilestone(uint256 m) internal view returns (bool) {
        for (uint256 i = 0; i < milestones.length; i++) {
            if (milestones[i] == m) return true;
        }
        return false;
    }

    /*//////////////////////////////////////////////////////////////
                              CLAIM LOGIC
    //////////////////////////////////////////////////////////////*/

    /// @notice 領取指定里程碑的 SEI 獎勵（例如 milestone = 3）
    function claim(uint256 milestone) external {
        require(_isSupportedMilestone(milestone), "not supported");

        MilestoneReward memory cfg = rewardConfigs[milestone];
        require(cfg.enabled, "reward disabled");
        require(cfg.amount > 0, "reward not set");
        require(!claimed[msg.sender][milestone], "already claimed");

        uint256 total = dailyCheckIn.getUserTotal(msg.sender);
        require(total >= milestone, "not enough check-ins");

        // 標記已領，防止重入 & 重複
        claimed[msg.sender][milestone] = true;

        // 從本合約餘額發 SEI
        require(address(this).balance >= cfg.amount, "insufficient reward balance");

        (bool ok, ) = msg.sender.call{value: cfg.amount}("");
        require(ok, "transfer failed");

        emit MilestoneClaimed(msg.sender, milestone, cfg.amount);
    }

    /// @notice 一次領取所有已符合條件但尚未領取的獎勵
    function claimAll() external {
        uint256 total = dailyCheckIn.getUserTotal(msg.sender);
        require(total > 0, "no check-ins");

        bool any;
        for (uint256 i = 0; i < milestones.length; i++) {
            uint256 m = milestones[i];
            MilestoneReward memory cfg = rewardConfigs[m];

            if (!cfg.enabled || cfg.amount == 0) continue;
            if (claimed[msg.sender][m]) continue;
            if (total < m) continue;

            // 標記已領
            claimed[msg.sender][m] = true;
            any = true;

            require(address(this).balance >= cfg.amount, "insufficient reward balance");

            (bool ok, ) = msg.sender.call{value: cfg.amount}("");
            require(ok, "transfer failed");

            emit MilestoneClaimed(msg.sender, m, cfg.amount);
        }

        require(any, "no claimable rewards");
    }

    /*//////////////////////////////////////////////////////////////
                          FUND MANAGEMENT
    //////////////////////////////////////////////////////////////*/

    /// @notice Owner 提領多餘 SEI（避免配置錯誤卡死資金）
    function withdrawNative(address to, uint256 amount) external onlyOwner {
        require(to != address(0), "zero");
        (bool ok, ) = to.call{value: amount}("");
        require(ok, "withdraw failed");
    }

    /// @notice 接收 SEI 作為獎勵池
    receive() external payable {}
}
