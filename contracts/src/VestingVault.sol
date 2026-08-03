// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {VaultToken} from "./VaultToken.sol";

contract VestingVault is AccessControl, ReentrancyGuard {
    bytes32 public constant VESTING_ADMIN_ROLE = keccak256("VESTING_ADMIN_ROLE");

    struct VestingSchedule {
        uint256 totalAmount;
        uint256 released;
        uint64 start;
        uint64 cliffDuration;
        uint64 vestingDuration;
        bool revocable;
        bool revoked;
    }

    VaultToken public immutable vaultToken;

    mapping(address => VestingSchedule) public schedules;

    event VestingScheduleCreated(
        address indexed beneficiary,
        uint256 totalAmount,
        uint64 start,
        uint64 cliffDuration,
        uint64 vestingDuration,
        bool revocable
    );

    event TokensReleased(address indexed beneficiary, uint256 amount);
    event VestingRevoked(address indexed beneficiary, uint256 unvestedAmount);

    error ScheduleAlreadyExists();
    error NoScheduleFound();
    error ScheduleNotRevocable();
    error ScheduleAlreadyRevoked();
    error NothingToRelease();
    error InvalidDuration();

    constructor(address _vaultToken, address admin) {
        vaultToken = VaultToken(_vaultToken);
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(VESTING_ADMIN_ROLE, admin);
    }

    function createSchedule(
        address beneficiary,
        uint256 totalAmount,
        uint64 start,
        uint64 cliffDuration,
        uint64 vestingDuration,
        bool revocable
    ) external onlyRole(VESTING_ADMIN_ROLE) {
        if (schedules[beneficiary].totalAmount != 0) revert ScheduleAlreadyExists();
        if (vestingDuration == 0 || cliffDuration > vestingDuration) revert InvalidDuration();

        schedules[beneficiary] = VestingSchedule({
            totalAmount: totalAmount,
            released: 0,
            start: start,
            cliffDuration: cliffDuration,
            vestingDuration: vestingDuration,
            revocable: revocable,
            revoked: false
        });

        emit VestingScheduleCreated(
            beneficiary,
            totalAmount,
            start,
            cliffDuration,
            vestingDuration,
            revocable
        );
    }

    function release() external nonReentrant {
        uint256 releasable = releasableAmount(msg.sender);
        if (releasable == 0) revert NothingToRelease();

        schedules[msg.sender].released += releasable;

        vaultToken.mint(msg.sender, releasable);

        emit TokensReleased(msg.sender, releasable);
    }

    function revoke(address beneficiary) external onlyRole(VESTING_ADMIN_ROLE) {
        VestingSchedule storage schedule = schedules[beneficiary];

        if (schedule.totalAmount == 0) revert NoScheduleFound();
        if (!schedule.revocable) revert ScheduleNotRevocable();
        if (schedule.revoked) revert ScheduleAlreadyRevoked();

        uint256 vested = vestedAmount(beneficiary);
        uint256 unvested = schedule.totalAmount - vested;

        schedule.revoked = true;
        schedule.totalAmount = vested;

        emit VestingRevoked(beneficiary, unvested);
    }

    function vestedAmount(address beneficiary) public view returns (uint256) {
        VestingSchedule memory schedule = schedules[beneficiary];
        if (schedule.totalAmount == 0) return 0;

        uint256 cliffEnd = schedule.start + schedule.cliffDuration;
        if (block.timestamp < cliffEnd) return 0;

        uint256 vestingEnd = schedule.start + schedule.vestingDuration;
        if (block.timestamp >= vestingEnd) return schedule.totalAmount;

        uint256 elapsed = block.timestamp - schedule.start;
        return (schedule.totalAmount * elapsed) / schedule.vestingDuration;
    }

    function releasableAmount(address beneficiary) public view returns (uint256) {
        return vestedAmount(beneficiary) - schedules[beneficiary].released;
    }
}

