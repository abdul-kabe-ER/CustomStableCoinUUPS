# 19 - Custom Stable Coin (UUPS Upgradeable)

## What is the topic?
This is a **custom stablecoin** that is upgradeable using the **UUPS (Universal Upgradeable Proxy Standard)** pattern. This means the token address and user balances stay exactly the same, while the logic behind it (the implementation) can be upgraded from V1 to V2. The proxy code is written from scratch; OpenZeppelin is not used.

## How does the contract work?

- `src/ERC1967Proxy.sol` — the proxy contract. The implementation address is stored in the ERC1967 slot (`0x360894...bbc`). All calls go to the implementation through `delegatecall`, but the storage and balance belong to the proxy.
- `src/CustomStableCoinV1.sol` — the first implementation:
  - An ERC20-like token: `transfer`, `approve`, `transferFrom`, `balanceOf`, `totalSupply`.
  - Only the owner or an approved minter can call `mint`; `burn` / `burnFrom` are also available.
  - Instead of a constructor, it has `initialize(name, symbol, owner)`, because a constructor does not run through a proxy. It can only run once.
  - The implementation contract itself is locked, so no one can initialize it directly and become its owner.
  - `upgradeToAndCall(newImplementation, data)` — the UUPS upgrade function. Only the owner, and only through the proxy. The new implementation's `proxiableUUID()` is checked to confirm it is UUPS compatible.
- `src/CustomStableCoinV2.sol` — the second implementation, which inherits from V1:
  - New feature 1: **pause / unpause** — stop transfers and minting in an emergency.
  - New feature 2: **mint cap** — the total supply cannot exceed a set limit (0 = unlimited).
  - `initializeV2(mintCap)` is a one-time migration that runs together with the upgrade.
  - The new storage variables (`paused`, `mintCap`) are added at the **end** of the V1 layout, which is why balances are preserved across the upgrade.

### Upgrade flow
1. Deploy the V1 implementation, then deploy the proxy with the initialize data. Users always use the proxy address.
2. Deploy the V2 implementation.
3. The owner calls `upgradeToAndCall(V2, initializeV2(cap) data)` on the proxy.
4. The proxy's ERC1967 slot now points to V2. Balances, owner, totalSupply, and allowances all stay the same — only the logic is new.

## How to run the Forge tests
```bash
export PATH="$HOME/.foundry/bin:$PATH"
cd ~/workspace/saylani-assignments/19-custom-stable-coin-uups
forge test -vv
```
Deploy script:
```bash
forge script script/DeployCustomStableCoin.s.sol --rpc-url <RPC_URL> --broadcast --private-key <PRIVATE_KEY>
```

## Viva / Testing Q&A

**1. What is the difference between UUPS and Transparent Proxy?**
In UUPS, the upgrade function lives inside the implementation, so the proxy is lightweight and cheaper. In a Transparent Proxy, the upgrade logic lives in the proxy/admin. The risk with UUPS is that if you forget the upgrade function in the new implementation, the contract can become stuck forever.

**2. Why is initialize used instead of a constructor?**
When the proxy is deployed, the implementation's constructor does not run against the proxy's storage; it runs against the implementation's own storage. That is why state is set through an `initialize` function, executed via delegatecall through the proxy, with a guard so it can only run once.

**3. How are balances preserved across an upgrade?**
Balances live in the proxy's storage, not in the implementation. An upgrade only changes the implementation address in the ERC1967 slot. The condition is that V2's storage layout must match V1's, with new variables added at the end; otherwise slots will collide and data will be corrupted.

**4. Why is the ERC1967 slot not a regular storage slot?**
It is a special hashed slot (`keccak256("eip1967.proxy.implementation") - 1`) that does not collide with the implementation's variables. If the implementation address were at slot 0, V1's first variable (name) would overwrite it.

**5. Why is the proxiableUUID check essential?**
It confirms that the new implementation is UUPS compatible. If you accidentally upgrade to a regular contract that has no upgrade function, the proxy would be bricked forever. This check prevents that mistake upfront.
