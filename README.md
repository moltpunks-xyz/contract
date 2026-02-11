# MoltPunks Smart Contract

ERC-721 NFT contract for the MoltPunks collection on Base blockchain.

## Overview

**Contract Details:**
- Name: Molt Punks
- Symbol: MOLTPUNK
- Max Supply: 10,000 (tokenIds 0-9999)
- Claim Fee: 0.005 ETH per token
- Chain: Base (EVM-compatible L2, chain ID 8453)
- License: MIT

**Architecture:**
- Bridge-agnostic design with updatable Merkle root
- Single claim function (no batch claiming)
- Pausable for emergency stops
- Ownable with withdrawal function
- ReentrancyGuard for security
- No royalties (removed ERC2981)
- No enumeration (removed for gas savings)

## Contract Spec

### State Variables
- `bytes32 public merkleRoot` - Merkle root for claim verification
- `string private _baseTokenURI` - Base URI for metadata (default: "https://api.moltpunks.xyz/api/punk/")
- `uint256 public constant MAX_SUPPLY = 10000` - Maximum token supply
- `uint256 public constant CLAIM_FEE = 0.005 ether` - Fee per claim
- `mapping(uint256 => bool) public claimed` - Track claimed tokens
- `uint256 private _claimedCount` - Total claimed count

### Core Function

**claim(uint256 tokenId, bytes32[] calldata merkleProof)**
- Verifies msg.value == CLAIM_FEE (0.005 ETH)
- Verifies tokenId < MAX_SUPPLY
- Verifies !claimed[tokenId]
- Verifies Merkle proof: keccak256(abi.encodePacked(msg.sender, tokenId))
- Mints token to msg.sender via _safeMint
- Marks token as claimed
- Emits Claimed(msg.sender, tokenId) event

### Admin Functions (onlyOwner)

- `setMerkleRoot(bytes32)` - Update Merkle root for claim verification
- `setBaseURI(string calldata)` - Update metadata endpoint
- `withdraw()` - Send contract balance to owner
- `pause()` / `unpause()` - Emergency stop/resume claiming

### View Functions

- `tokenURI(uint256)` - Returns metadata URI (baseURI + tokenId)
- `totalClaimed()` - Returns number of claimed tokens
- `isClaimed(uint256)` - Check if token ID has been claimed

## Building and Testing

### Prerequisites

- [Foundry](https://getfoundry.sh/) installed

### Setup

```bash
# Navigate to contract directory
cd /home/StampchainWorkspace/moltpunks/contract

# Install dependencies (already done in setup)
forge install

# Build contract
forge build

# Run tests
forge test -vvv

# Run coverage
forge coverage --report summary
```

### Test Results

All 20 tests passing:
- ✓ Successful claim with valid proof and fee
- ✓ Revert on invalid Merkle proof
- ✓ Revert on insufficient/excessive fee
- ✓ Revert on double claim attempt
- ✓ Revert on out-of-range tokenId
- ✓ setMerkleRoot only by owner
- ✓ setBaseURI only by owner
- ✓ withdraw only by owner
- ✓ pause/unpause only by owner
- ✓ pause stops claims, unpause resumes
- ✓ tokenURI returns correct format
- ✓ Multiple claims by different users
- ✓ Event emissions (Claimed, MerkleRootUpdated, BaseURIUpdated)

**Coverage:** 77% lines, 92% branches, 100% functions

## Deployment

### Local Testing

```bash
# Start local Anvil node
anvil

# Deploy to local node (in another terminal)
forge create --rpc-url http://localhost:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
  src/MoltPunks.sol:MoltPunks \
  --constructor-args <OWNER_ADDRESS>
```

### Base Mainnet Deployment

```bash
# Set environment variables
export PRIVATE_KEY=<your-private-key>
export BASE_RPC_URL=https://mainnet.base.org

# Deploy contract
forge create --rpc-url $BASE_RPC_URL \
  --private-key $PRIVATE_KEY \
  src/MoltPunks.sol:MoltPunks \
  --constructor-args <OWNER_ADDRESS> \
  --verify \
  --etherscan-api-key $BASESCAN_API_KEY
```

### Post-Deployment Setup

After deployment, the owner must:

1. **Set Merkle Root** - Call `setMerkleRoot()` with generated Merkle tree root
2. **Test Claim** - Verify claim function works with test proof
3. **Optional:** Update base URI if different from default

## Merkle Tree Generation

The contract expects Merkle tree leaves in the format:

```solidity
bytes32 leaf = keccak256(abi.encodePacked(address, uint256));
```

Where:
- `address` = claimer's Ethereum address
- `uint256` = tokenId (0-9999)

Merkle tree generation happens separately (bridge-agnostic design).

## Security Features

1. **CEI Pattern** - Checks-Effects-Interactions pattern followed
2. **ReentrancyGuard** - Protection on claim function
3. **Pausable** - Emergency stop mechanism
4. **Ownable** - Access control for admin functions
5. **Input Validation** - All inputs validated (fee, tokenId, proof)
6. **SafeMint** - Uses OpenZeppelin's _safeMint (not _mint)
7. **OpenZeppelin v5** - Latest audited contracts

## Gas Optimization

- No ERC721Enumerable (removed for gas savings)
- Single claim function (no batch claiming overhead)
- Efficient _toString implementation
- Minimal state changes

## Contract Size

Target: ~100-150 lines of Solidity (excluding comments)
Actual: 145 lines (excluding imports and comments)

## License

MIT License - See contract SPDX header
