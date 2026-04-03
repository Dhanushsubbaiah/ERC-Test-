// SPDX-License-Identifier: MIT
pragma solidity 0.7.0;

import "./IERC20.sol";
import "./IMintableToken.sol";
import "./IDividends.sol";
import "./SafeMath.sol";

contract Token is IERC20, IMintableToken, IDividends {
  // ------------------------------------------ //
  // ----- BEGIN: DO NOT EDIT THIS SECTION ---- //
  // ------------------------------------------ //
  using SafeMath for uint256;
  uint256 public totalSupply;
  uint256 public decimals = 18;
  string public name = "Test token";
  string public symbol = "TEST";
  mapping (address => uint256) public balanceOf;
  // ------------------------------------------ //
  // ----- END: DO NOT EDIT THIS SECTION ------ //  
  // ------------------------------------------ //


  event Transfer(address indexed from, address indexed to, uint256 value);
  event Approval(address indexed owner, address indexed spender, uint256 value);

  mapping (address => mapping (address => uint256)) private _spendLimit;
  mapping(address => uint256) private _owedEth;

  address[] private _activeAccounts;
  mapping(address => uint256) private _holderSlot;

  // IERC20 

  function allowance(address owner, address spender) external view override returns (uint256) {
    return _spendLimit[owner][spender];
  }

  function transfer(address to, uint256 value) external override returns (bool) {
   require(to != address(0), "bad to");
    require(balanceOf[msg.sender] >= value, "balance low");

    balanceOf[msg.sender] = balanceOf[msg.sender].sub(value);
    balanceOf[to] = balanceOf[to].add(value);

    _pruneHolderOnZero(msg.sender);
    _trackFreshHolder(to);

    emit Transfer(msg.sender, to, value);
    return true;
  }

  function approve(address spender, uint256 value) external override returns (bool) {
     _spendLimit[msg.sender][spender] = value;

    emit Approval(msg.sender, spender, value);
    return true;
  }

  function transferFrom(address from, address to, uint256 value) external override returns (bool) {
     require(to != address(0), "bad to");
    require(balanceOf[from] >= value, "balance low");
    require(_spendLimit[from][msg.sender] >= value, "allowance low");

    _spendLimit[from][msg.sender] = _spendLimit[from][msg.sender].sub(value);

    balanceOf[from] = balanceOf[from].sub(value);
    balanceOf[to] = balanceOf[to].add(value);

    _pruneHolderOnZero(from);
    _trackFreshHolder(to);

    emit Approval(from, msg.sender, _spendLimit[from][msg.sender]);
    emit Transfer(from, to, value);
    return true;
  }

  // IMintableToken

  function mint() external payable override {
     require(msg.value > 0, "zero mint");

    balanceOf[msg.sender] = balanceOf[msg.sender].add(msg.value);
    totalSupply = totalSupply.add(msg.value);

    _trackFreshHolder(msg.sender);

    emit Transfer(address(0), msg.sender, msg.value);
  }

  function burn(address payable dest) external override {
    require(dest != address(0), "bad dest");

    uint256 amount = balanceOf[msg.sender];
    require(amount > 0, "nothing to burn");

    balanceOf[msg.sender] = 0;
    totalSupply = totalSupply.sub(amount);

    _detachHolder(msg.sender);

    emit Transfer(msg.sender, address(0), amount);

    (bool ok, ) = dest.call{value: amount}("");
    require(ok, "eth send failed");
  }

  // IDividends

  function getNumTokenHolders() external view override returns (uint256) {
    return _activeAccounts.length;
  }

  function getTokenHolder(uint256 index) external view override returns (address) {
    if (index == 0 || index > _activeAccounts.length) {
      return address(0);
    }

    return _activeAccounts[index.sub(1)];
  }

  function recordDividend() external payable override {
     require(msg.value > 0, "zero dividend");
    require(totalSupply > 0, "no supply");

    uint256 pool = msg.value;
    uint256 count = _activeAccounts.length;

    for (uint256 i = 0; i < count; i++) {
      address wallet = _activeAccounts[i];
      uint256 stake = balanceOf[wallet];

      if (stake > 0) {
        uint256 slice = pool.mul(stake).div(totalSupply);
        if (slice > 0) {
          _owedEth[wallet] = _owedEth[wallet].add(slice);
        }
      }
    }
  }

  function getWithdrawableDividend(address payee) external view override returns (uint256) {
    return _owedEth[payee];
  }

  function withdrawDividend(address payable dest) external override {
    require(dest != address(0), "bad dest");
    uint256 amount = _owedEth[msg.sender];
    require(amount > 0, "nothing to withdraw");

    _owedEth[msg.sender] = 0;

    (bool ok, ) = dest.call{value: amount}("");
    require(ok, "eth send failed");
  }
function _trackFreshHolder(address wallet) internal {
    if (balanceOf[wallet] > 0 && _holderSlot[wallet] == 0) {
      _activeAccounts.push(wallet);
      _holderSlot[wallet] = _activeAccounts.length;
    }
  }

  function _pruneHolderOnZero(address wallet) internal {
    if (balanceOf[wallet] == 0) {
      _detachHolder(wallet);
    }
  }

  function _detachHolder(address wallet) internal {
    uint256 slot = _holderSlot[wallet];
    if (slot == 0) {
      return;
    }

    uint256 idx = slot.sub(1);
    uint256 tail = _activeAccounts.length.sub(1);

    if (idx != tail) {
      address moved = _activeAccounts[tail];
      _activeAccounts[idx] = moved;
      _holderSlot[moved] = idx.add(1);
    }

    _activeAccounts.pop();
    _holderSlot[wallet] = 0;
  }
}