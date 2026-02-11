// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import "@openzeppelin/contracts/utils/Strings.sol";

/**
 * @title MoltPunks
 * @notice ERC-721 NFT contract for MoltPunks collection
 * @dev Bridge-agnostic design: Merkle tree generation happens separately
 * Target chain: Base (EVM-compatible L2, chain ID 8453)
 */
contract MoltPunks is ERC721, Ownable, Pausable, ReentrancyGuard {
    // Domain separator prevents cross-contract Merkle proof reuse
    bytes32 private constant LEAF_DOMAIN_SEPARATOR =
        keccak256("MoltPunksClaim(uint256 tokenId,address claimer)");

    // Max Merkle proof depth (10K leaves = ~14 levels, cap at 20)
    uint256 private constant MAX_PROOF_LENGTH = 20;

    bytes32 public merkleRoot;
    string private _baseTokenURI;

    uint256 public constant MAX_SUPPLY = 10000;
    uint256 public constant CLAIM_FEE = 0.005 ether;

    mapping(uint256 => bool) public claimed;
    uint256 private _claimedCount;
    bool public claimingDisabled;

    // Events
    event Claimed(address indexed claimer, uint256 indexed tokenId);
    event MerkleRootUpdated(bytes32 indexed newRoot);
    event BaseURIUpdated(string newBaseURI);
    event ClaimingPermanentlyDisabled();
    
    /**
     * @notice Constructor
     * @param initialOwner Address that will own the contract
     */
    constructor(address initialOwner) 
        ERC721("Molt Punks", "MOLTPUNK") 
        Ownable(initialOwner)
    {
        _baseTokenURI = "https://api.moltpunks.xyz/api/punk/";
    }
    
    /**
     * @notice Claim a MoltPunk NFT with Merkle proof verification
     * @dev Follows CEI pattern: Checks-Effects-Interactions
     * @param tokenId The token ID to claim (0-9999)
     * @param merkleProof Merkle proof validating the claim
     */
    function claim(uint256 tokenId, bytes32[] calldata merkleProof) 
        external 
        payable 
        nonReentrant 
        whenNotPaused 
    {
        // Checks
        require(!claimingDisabled, "Claiming is permanently disabled");
        require(merkleRoot != bytes32(0), "Merkle root not set");
        require(merkleProof.length <= MAX_PROOF_LENGTH, "Proof too long");
        require(msg.value == CLAIM_FEE, "Incorrect claim fee");
        require(tokenId < MAX_SUPPLY, "Token ID out of range");
        require(!claimed[tokenId], "Token already claimed");

        // Verify Merkle proof (domain-separated leaf prevents cross-contract reuse)
        bytes32 leaf = keccak256(abi.encodePacked(LEAF_DOMAIN_SEPARATOR, msg.sender, tokenId));
        require(
            MerkleProof.verify(merkleProof, merkleRoot, leaf),
            "Invalid Merkle proof"
        );
        
        // Effects
        claimed[tokenId] = true;
        _claimedCount++;
        
        // Interactions
        _safeMint(msg.sender, tokenId);
        
        emit Claimed(msg.sender, tokenId);
    }
    
    /**
     * @notice Set the Merkle root for claim verification
     * @dev Updatable after deployment for bridge-agnostic design
     * @param newRoot New Merkle root hash
     */
    function setMerkleRoot(bytes32 newRoot) external onlyOwner {
        require(newRoot != bytes32(0), "Root cannot be zero");
        merkleRoot = newRoot;
        emit MerkleRootUpdated(newRoot);
    }
    
    /**
     * @notice Update the base URI for token metadata
     * @param newBaseURI New base URI string
     */
    function setBaseURI(string calldata newBaseURI) external onlyOwner {
        _baseTokenURI = newBaseURI;
        emit BaseURIUpdated(newBaseURI);
    }
    
    /**
     * @notice Withdraw contract balance to owner
     */
    function withdraw() external onlyOwner nonReentrant {
        uint256 balance = address(this).balance;
        require(balance > 0, "No balance to withdraw");
        
        (bool success, ) = payable(owner()).call{value: balance}("");
        require(success, "Withdrawal failed");
    }
    
    /**
     * @notice Permanently disable claiming (one-way, cannot be undone)
     */
    function disableClaiming() external onlyOwner {
        require(!claimingDisabled, "Already disabled");
        claimingDisabled = true;
        emit ClaimingPermanentlyDisabled();
    }

    /**
     * @notice Temporarily pause claiming (reversible)
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @notice Resume claiming after temporary pause
     */
    function unpause() external onlyOwner {
        _unpause();
    }
    
    /**
     * @notice Get the total number of claimed tokens
     * @return Total claimed count
     */
    function totalClaimed() external view returns (uint256) {
        return _claimedCount;
    }
    
    /**
     * @notice Check if a token ID has been claimed
     * @param tokenId Token ID to check
     * @return True if claimed, false otherwise
     */
    function isClaimed(uint256 tokenId) external view returns (bool) {
        return claimed[tokenId];
    }
    
    /**
     * @notice Override tokenURI to return custom base URI + tokenId
     * @param tokenId Token ID
     * @return Token metadata URI
     */
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        _requireOwned(tokenId);
        return string(abi.encodePacked(_baseTokenURI, Strings.toString(tokenId)));
    }
}
