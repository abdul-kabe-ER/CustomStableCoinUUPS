// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CustomStableCoinV1} from "./CustomStableCoinV1.sol";

/// @title CustomStableCoinV2
/// @author Kabeer - Saylani Blockchain Bootcamp
/// @notice UUPS upgradeable stablecoin V2: V1 ke upar naye features - pause aur mint cap.
/// @dev Storage layout: V1 ke saare variables waisay ke waisay (inheritance se), naye variables
///      (paused, mintCap) akhir mein add hue hain. Isi wajah se upgrade par balances, owner,
///      totalSupply sab preserve rehte hain. initializeV2 sirf ek dafa, upgrade ke saath chalta hai.
contract CustomStableCoinV2 is CustomStableCoinV1 {
    error CustomStableCoinV2__Paused();
    error CustomStableCoinV2__MintCapExceeded();
    error CustomStableCoinV2__InvalidCap();

    event Paused(address indexed account);
    event Unpaused(address indexed account);
    event MintCapUpdated(uint256 newCap);

    // ---- V2 naye storage variables (V1 layout ke BAAD) ----
    bool public paused;
    uint256 public mintCap; // 0 = koi cap nahi

    /// @notice Upgrade ke saath ek dafa chalne wali migration.
    /// @param _mintCap Nayi total supply cap, 0 matlab unlimited
    function initializeV2(uint256 _mintCap) external {
        if (_initializedVersion != 1) revert CustomStableCoin__AlreadyInitialized();
        _initializedVersion = 2;
        mintCap = _mintCap;
        paused = false;
        emit Initialized(2);
        emit MintCapUpdated(_mintCap);
    }

    function version() public pure override returns (uint256) {
        return 2;
    }

    //////////////////////////////
    // Naye features: Pause + Cap
    //////////////////////////////

    function pause() external onlyOwner {
        paused = true;
        emit Paused(msg.sender);
    }

    function unpause() external onlyOwner {
        paused = false;
        emit Unpaused(msg.sender);
    }

    function setMintCap(uint256 newCap) external onlyOwner {
        if (newCap != 0 && newCap < totalSupply) revert CustomStableCoinV2__InvalidCap();
        mintCap = newCap;
        emit MintCapUpdated(newCap);
    }

    modifier whenNotPaused() {
        if (paused) revert CustomStableCoinV2__Paused();
        _;
    }

    /// @notice V2 mint: pause aur cap dono check hote hain.
    function mint(address to, uint256 amount) external override onlyMinter whenNotPaused {
        if (mintCap != 0 && totalSupply + amount > mintCap) {
            revert CustomStableCoinV2__MintCapExceeded();
        }
        _mint(to, amount);
    }

    function burn(uint256 amount) external override whenNotPaused {
        _burn(msg.sender, amount);
    }

    function transfer(address to, uint256 amount) external override whenNotPaused returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount)
        external
        override
        whenNotPaused
        returns (bool)
    {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert CustomStableCoin__InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }
}
