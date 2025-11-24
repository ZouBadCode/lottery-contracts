// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@pythnetwork/entropy-sdk-solidity/IEntropyConsumer.sol";
import "@pythnetwork/entropy-sdk-solidity/IEntropyV2.sol";

interface IUserValueTracker {
    function getUserTotalValue(address user) external view returns (uint256);
}

contract LotteryManager is IEntropyConsumer {
    /*//////////////////////////////////////////////////////////////
                              CONFIG
    //////////////////////////////////////////////////////////////*/
    uint256 public constant POINT_UNIT = 1e17; // 0.1 SEI = 1e17 wei
    address public owner;

    IEntropyV2 public entropy;
    IUserValueTracker public tracker;

    constructor(address _tracker, address _entropy) {
        require(_tracker != address(0), "invalid tracker");
        require(_entropy != address(0), "invalid entropy");
        owner = msg.sender;
        tracker = IUserValueTracker(_tracker);
        entropy = IEntropyV2(_entropy);
    }

    modifier onlyOwner {
        require(msg.sender == owner, "not owner");
        _;
    }

    function setTracker(address _tracker) external onlyOwner {
        require(_tracker != address(0), "invalid");
        tracker = IUserValueTracker(_tracker);
    }

    function setEntropy(address _entropy) external onlyOwner {
        require(_entropy != address(0), "invalid");
        entropy = IEntropyV2(_entropy);
    }

    /*//////////////////////////////////////////////////////////////
                              STORAGE
    //////////////////////////////////////////////////////////////*/
    mapping(address => uint256) public usedDraws;

    struct PendingRequest {
        address user;
        uint256 drawIndex;
        uint256 timeStamp;
    }

    mapping(uint64 => PendingRequest) public requests;
    mapping(address => uint256) public nonce;           

    /*//////////////////////////////////////////////////////////////
                              EVENTS
    //////////////////////////////////////////////////////////////*/
    event DrawRequested(address indexed user, uint64 seq, uint256 drawIndex);
    event DrawResult(address indexed user, uint256 drawIndex, uint256 random);

    /*//////////////////////////////////////////////////////////////
                              VIEWS
    //////////////////////////////////////////////////////////////*/
    function totalDraws(address user) public view returns (uint256) {
        uint256 totalValue = tracker.getUserTotalValue(user);
        return totalValue / POINT_UNIT;
    }

    function availableDraws(address user) public view returns (uint256) {
        uint256 granted = totalDraws(user);
        uint256 consumed = usedDraws[user];
        return consumed >= granted ? 0 : granted - consumed;
    }

    /*//////////////////////////////////////////////////////////////
                              MAIN LOGIC
    //////////////////////////////////////////////////////////////*/

    /// @notice 發起抽獎請求（使用 Entropy）
    function draw() external payable returns (uint64) {
        require(availableDraws(msg.sender) > 0, "no draws left");

        uint256 fee = entropy.getFeeV2();
        require(msg.value >= fee, "not enough entropy fee");

        usedDraws[msg.sender] += 1;
        uint256 drawIndex = usedDraws[msg.sender];

        uint64 seq = entropy.requestV2{ value: fee }();

        requests[seq] = PendingRequest({
            user: msg.sender,
            drawIndex: drawIndex,
            timeStamp: block.timestamp
        });

        emit DrawRequested(msg.sender, seq, drawIndex);
        return seq;
    }

    /// @notice Entropy callback
    function entropyCallback(
        uint64 sequenceNumber,
        address /* provider */,
        bytes32 randomNumber
    ) internal override {
        PendingRequest memory req = requests[sequenceNumber];
        require(req.user != address(0), "invalid seq");

        uint256 random = uint256(randomNumber) % 1000;

        emit DrawResult(req.user, req.drawIndex, random);

        delete requests[sequenceNumber];
    }

    function getEntropy() internal view override returns (address) {
        return address(entropy);
    }

    /*//////////////////////////////////////////////////////////////
                       EXTENSION: 一次抽多次
    //////////////////////////////////////////////////////////////*/
    function drawMany(uint256 times) external payable returns (uint64[] memory seqList) {
        require(times > 0, "invalid");
        require(availableDraws(msg.sender) >= times, "not enough draws");

        uint256 fee = entropy.getFeeV2();
        require(msg.value >= fee * times, "not enough entropy fee");

        seqList = new uint64[](times);

        for (uint256 i = 0; i < times; i++) {
            usedDraws[msg.sender] += 1;
            uint256 drawIndex = usedDraws[msg.sender];

            uint64 seq = entropy.requestV2{ value: fee }();
            seqList[i] = seq;

            requests[seq] = PendingRequest({
                user: msg.sender,
                drawIndex: drawIndex,
                timeStamp: block.timestamp
            });

            emit DrawRequested(msg.sender, seq, drawIndex);
        }
    }
}
