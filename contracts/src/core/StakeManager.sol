// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IStakeManager} from "../interfaces/IStakeManager.sol";

abstract contract StakeManager is IStakeManager {
    error StakeManagerInvalidUnstakeDelay();
    error StakeManagerStakeNotUnlocked();
    error StakeManagerNoStake();
    error StakeManagerWithdrawFailed();
    error StakeManagerInsufficientDeposit();

    mapping(address => DepositInfo) public deposits;

    receive() external payable virtual {
        depositTo(msg.sender);
    }

    function getDepositInfo(address account) public view override returns (DepositInfo memory info) {
        return deposits[account];
    }

    function balanceOf(address account) public view override returns (uint256) {
        return deposits[account].deposit;
    }

    function depositTo(address account) public payable override {
        DepositInfo storage info = deposits[account];
        uint256 newAmount = info.deposit + msg.value;
        info.deposit = newAmount;
        emit Deposited(account, newAmount);
    }

    function addStake(uint32 unstakeDelaySec) external payable override {
        if (unstakeDelaySec == 0) {
            revert StakeManagerInvalidUnstakeDelay();
        }
        DepositInfo storage info = deposits[msg.sender];
        if (info.unstakeDelaySec != 0 && info.unstakeDelaySec != unstakeDelaySec) {
            revert StakeManagerInvalidUnstakeDelay();
        }
        uint256 stake = info.stake + msg.value;
        if (stake == 0) {
            revert StakeManagerNoStake();
        }
        info.stake = uint112(stake);
        info.staked = true;
        info.unstakeDelaySec = unstakeDelaySec;
        info.withdrawTime = 0;
        emit StakeLocked(msg.sender, stake, unstakeDelaySec);
    }

    function unlockStake() external override {
        DepositInfo storage info = deposits[msg.sender];
        if (info.unstakeDelaySec == 0 || !info.staked) {
            revert StakeManagerNoStake();
        }
        uint48 withdrawTime = uint48(block.timestamp) + info.unstakeDelaySec;
        info.withdrawTime = withdrawTime;
        info.staked = false;
        emit StakeUnlocked(msg.sender, withdrawTime);
    }

    function withdrawStake(address payable withdrawAddress) external override {
        DepositInfo storage info = deposits[msg.sender];
        uint256 stake = info.stake;
        if (stake == 0) {
            revert StakeManagerNoStake();
        }
        if (info.withdrawTime == 0 || info.withdrawTime > block.timestamp) {
            revert StakeManagerStakeNotUnlocked();
        }
        info.stake = 0;
        info.unstakeDelaySec = 0;
        info.withdrawTime = 0;
        info.staked = false;
        (bool success,) = withdrawAddress.call{value: stake}("");
        if (!success) {
            revert StakeManagerWithdrawFailed();
        }
        emit StakeWithdrawn(msg.sender, withdrawAddress, stake);
    }

    function withdrawTo(address payable withdrawAddress, uint256 withdrawAmount) public override {
        DepositInfo storage info = deposits[msg.sender];
        if (withdrawAmount > info.deposit) {
            revert StakeManagerInsufficientDeposit();
        }
        unchecked {
            info.deposit -= withdrawAmount;
        }
        (bool success,) = withdrawAddress.call{value: withdrawAmount}("");
        if (!success) {
            revert StakeManagerWithdrawFailed();
        }
        emit Withdrawn(msg.sender, withdrawAddress, withdrawAmount);
    }

    function _incrementDeposit(address account, uint256 amount) internal {
        if (amount == 0) {
            return;
        }
        DepositInfo storage info = deposits[account];
        uint256 newAmount = info.deposit + amount;
        info.deposit = newAmount;
        emit Deposited(account, newAmount);
    }

    function _decrementDeposit(address account, uint256 amount) internal {
        if (amount == 0) {
            return;
        }
        DepositInfo storage info = deposits[account];
        if (amount > info.deposit) {
            revert StakeManagerInsufficientDeposit();
        }
        unchecked {
            info.deposit -= amount;
        }
    }
}
