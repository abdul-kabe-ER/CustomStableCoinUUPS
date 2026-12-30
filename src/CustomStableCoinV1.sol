// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IERC1822Proxiable {
    function proxiableUUID() external view returns (bytes32);
}

/// @title CustomStableCoinV1
/// @author Kabeer - Saylani Blockchain Bootcamp
/// @notice UUPS upgradeable stablecoin V1: ERC20 jaisa token, owner/minter mint-burn kar sakta hai.
/// @dev UUPS pattern: upgrade ka function proxy mein nahi, implementation mein hota hai.
///      - Constructor ki jagah initialize() hai, kyunke proxy ke through constructor nahi chalta.
///      - Implementation contract khud initialize nahi ho sakta (constructor mein lock hai).
///      - Storage layout V2 mein bilkul waisa hi rakha gaya hai, naye variables akhir mein add hue hain.
///      Koi external dependency (OpenZeppelin) nahi hai.
contract CustomStableCoinV1 is IERC1822Proxiable {
    error CustomStableCoin__NotOwner();
    error CustomStableCoin__NotMinter();
    error CustomStableCoin__ZeroAddress();
    error CustomStableCoin__ZeroAmount();
    error CustomStableCoin__InsufficientBalance();
    error CustomStableCoin__InsufficientAllowance();
    error CustomStableCoin__AlreadyInitialized();
    error CustomStableCoin__InvalidImplementation();
    error CustomStableCoin__OnlyProxy();

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event MinterUpdated(address indexed minter, bool allowed);
    event Upgraded(address indexed implementation);
    event Initialized(uint256 version);

    // keccak256("eip1967.proxy.implementation") - 1
    bytes32 internal constant IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    /// @dev Apna asal address, delegatecall check ke liye. Immutable hai, storage slot nahi leta.
    address internal immutable _self;

    // ---- Storage layout (V2 mein is order ko bilkul nahi badalna) ----
    string public name;
    string public symbol;
    uint8 public decimals;
    uint256 public totalSupply;
    address public owner;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => bool) public isMinter;
    uint256 internal _initializedVersion;
    // ---- V1 storage yahan khatam, V2 naye variables is ke baad add karega ----

    /// @dev Implementation ko lock kar do taake koi isay seedha initialize karke owner na ban jaye.
    ///      Proxy ki storage alag hai, wahan _initializedVersion 0 hi rahega.
    constructor() {
        _self = address(this);
        _initializedVersion = type(uint256).max;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) revert CustomStableCoin__NotOwner();
        _;
    }

    modifier onlyMinter() {
        if (msg.sender != owner && !isMinter[msg.sender]) revert CustomStableCoin__NotMinter();
        _;
    }

    /// @notice Proxy deploy karte waqt ek dafa chalta hai, constructor ka kaam karta hai.
    function initialize(string memory _name, string memory _symbol, address _owner) external {
        if (_initializedVersion != 0) revert CustomStableCoin__AlreadyInitialized();
        if (_owner == address(0)) revert CustomStableCoin__ZeroAddress();
        _initializedVersion = 1;
        name = _name;
        symbol = _symbol;
        decimals = 18;
        owner = _owner;
        emit Initialized(1);
        emit OwnershipTransferred(address(0), _owner);
    }

    function version() public pure virtual returns (uint256) {
        return 1;
    }

    function initializedVersion() external view returns (uint256) {
        return _initializedVersion;
    }

    //////////////////////////////
    // Mint / Burn
    //////////////////////////////

    /// @notice Owner ya approved minter naya stablecoin mint kar sakta hai.
    function mint(address to, uint256 amount) external virtual onlyMinter {
        _mint(to, amount);
    }

    function _mint(address to, uint256 amount) internal {
        if (to == address(0)) revert CustomStableCoin__ZeroAddress();
        if (amount == 0) revert CustomStableCoin__ZeroAmount();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    /// @notice Apne tokens burn karo.
    function burn(uint256 amount) external virtual {
        _burn(msg.sender, amount);
    }

    /// @notice Owner/minter kisi ke tokens allowance ke saath burn kar sakta hai (redeem jaisa flow).
    function burnFrom(address from, uint256 amount) external virtual onlyMinter {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert CustomStableCoin__InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        _burn(from, amount);
    }

    function _burn(address from, uint256 amount) internal {
        if (amount == 0) revert CustomStableCoin__ZeroAmount();
        if (balanceOf[from] < amount) revert CustomStableCoin__InsufficientBalance();
        balanceOf[from] -= amount;
        totalSupply -= amount;
        emit Transfer(from, address(0), amount);
    }

    //////////////////////////////
    // ERC20
    //////////////////////////////

    function transfer(address to, uint256 amount) external virtual returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert CustomStableCoin__ZeroAddress();
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external virtual returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert CustomStableCoin__InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal virtual {
        if (to == address(0)) revert CustomStableCoin__ZeroAddress();
        if (balanceOf[from] < amount) revert CustomStableCoin__InsufficientBalance();
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }

    //////////////////////////////
    // Admin
    //////////////////////////////

    function setMinter(address minter, bool allowed) external onlyOwner {
        if (minter == address(0)) revert CustomStableCoin__ZeroAddress();
        isMinter[minter] = allowed;
        emit MinterUpdated(minter, allowed);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert CustomStableCoin__ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    //////////////////////////////
    // UUPS Upgrade
    //////////////////////////////

    /// @notice ERC1822: batata hai ke yeh contract UUPS proxiable hai aur slot konsa hai.
    /// @dev Sirf seedha implementation par call ho sakta hai, proxy ke through nahi,
    ///      taake proxy khud implementation na ban jaye.
    function proxiableUUID() external view returns (bytes32) {
        if (address(this) != _self) revert CustomStableCoin__OnlyProxy();
        return IMPLEMENTATION_SLOT;
    }

    /// @notice Nayi implementation par upgrade karo, optionally migration function bhi chalao.
    /// @dev Sirf owner, aur sirf proxy ke through (delegatecall) chal sakta hai.
    /// @param newImplementation V2 contract ka address
    /// @param data Migration call, masalan initializeV2(...) ka encoded data, ya khali
    function upgradeToAndCall(address newImplementation, bytes memory data) external payable onlyOwner {
        // Sirf proxy ke through (delegatecall): address(this) proxy hoga, _self nahi.
        if (address(this) == _self) revert CustomStableCoin__OnlyProxy();
        if (newImplementation == address(0)) revert CustomStableCoin__InvalidImplementation();

        // Nayi implementation UUPS compatible hai ya nahi, check karo
        try IERC1822Proxiable(newImplementation).proxiableUUID() returns (bytes32 uuid) {
            if (uuid != IMPLEMENTATION_SLOT) revert CustomStableCoin__InvalidImplementation();
        } catch {
            revert CustomStableCoin__InvalidImplementation();
        }

        assembly {
            sstore(IMPLEMENTATION_SLOT, newImplementation)
        }
        emit Upgraded(newImplementation);

        if (data.length > 0) {
            (bool success, bytes memory returndata) = newImplementation.delegatecall(data);
            if (!success) {
                assembly {
                    revert(add(returndata, 0x20), mload(returndata))
                }
            }
        }
    }
}
