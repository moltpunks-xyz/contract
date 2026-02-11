// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/MoltPunks.sol";
import "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";

contract MoltPunksTest is Test {
    MoltPunks public moltpunks;
    address public owner;
    address public user1;
    address public user2;

    // Test Merkle tree data (5 leaves for testing)
    // Generated for addresses user1-user2 with tokenIds 0-4
    bytes32 public merkleRoot;

    // Receive function to accept Ether from withdraw
    receive() external payable {}
    
    // Merkle proofs for test cases
    bytes32[] public proof0; // user1, tokenId 0
    bytes32[] public proof1; // user1, tokenId 1
    bytes32[] public proof2; // user2, tokenId 2
    
    uint256 constant CLAIM_FEE = 0.005 ether;
    uint256 constant MAX_SUPPLY = 10000;

    // Must match LEAF_DOMAIN_SEPARATOR in MoltPunks.sol
    bytes32 constant DOMAIN = keccak256("MoltPunksClaim(uint256 tokenId,address claimer)");

    function setUp() public {
        owner = address(this);
        user1 = address(0x1);
        user2 = address(0x2);

        // Deploy contract
        moltpunks = new MoltPunks(owner);

        // Generate test Merkle tree with domain-separated leaves
        // Tree structure:
        //       root
        //      /    \
        //    h01    h23
        //   /  \   /  \
        //  l0  l1 l2  l3

        bytes32 leaf0 = keccak256(abi.encodePacked(DOMAIN, user1, uint256(0)));
        bytes32 leaf1 = keccak256(abi.encodePacked(DOMAIN, user1, uint256(1)));
        bytes32 leaf2 = keccak256(abi.encodePacked(DOMAIN, user2, uint256(2)));
        bytes32 leaf3 = keccak256(abi.encodePacked(DOMAIN, user2, uint256(3)));
        
        bytes32 hash01 = _hashPair(leaf0, leaf1);
        bytes32 hash23 = _hashPair(leaf2, leaf3);
        merkleRoot = _hashPair(hash01, hash23);
        
        // Set merkle root
        moltpunks.setMerkleRoot(merkleRoot);
        
        // Build proofs
        // Proof for leaf0: [leaf1, hash23]
        proof0.push(leaf1);
        proof0.push(hash23);
        
        // Proof for leaf1: [leaf0, hash23]
        proof1.push(leaf0);
        proof1.push(hash23);
        
        // Proof for leaf2: [leaf3, hash01]
        proof2.push(leaf3);
        proof2.push(hash01);
        
        // Fund test users
        vm.deal(user1, 10 ether);
        vm.deal(user2, 10 ether);
    }
    
    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a < b ? keccak256(abi.encodePacked(a, b)) : keccak256(abi.encodePacked(b, a));
    }
    
    function testSuccessfulClaim() public {
        vm.startPrank(user1);
        
        uint256 balanceBefore = user1.balance;
        
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        // Verify ownership
        assertEq(moltpunks.ownerOf(0), user1);
        assertEq(moltpunks.balanceOf(user1), 1);
        
        // Verify claimed status
        assertTrue(moltpunks.isClaimed(0));
        assertEq(moltpunks.totalClaimed(), 1);
        
        // Verify fee was paid
        assertEq(user1.balance, balanceBefore - CLAIM_FEE);
        assertEq(address(moltpunks).balance, CLAIM_FEE);
        
        vm.stopPrank();
    }
    
    function testRevertInvalidProof() public {
        vm.startPrank(user1);
        
        // Try to claim with wrong proof
        bytes32[] memory wrongProof = new bytes32[](2);
        wrongProof[0] = bytes32(uint256(1));
        wrongProof[1] = bytes32(uint256(2));
        
        vm.expectRevert("Invalid Merkle proof");
        moltpunks.claim{value: CLAIM_FEE}(0, wrongProof);
        
        vm.stopPrank();
    }
    
    function testRevertInsufficientFee() public {
        vm.startPrank(user1);
        
        vm.expectRevert("Incorrect claim fee");
        moltpunks.claim{value: 0.001 ether}(0, proof0);
        
        vm.expectRevert("Incorrect claim fee");
        moltpunks.claim{value: 0.01 ether}(0, proof0);
        
        vm.stopPrank();
    }
    
    function testRevertDoubleClaim() public {
        vm.startPrank(user1);
        
        // First claim succeeds
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        // Second claim fails
        vm.expectRevert("Token already claimed");
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        vm.stopPrank();
    }
    
    function testRevertOutOfRangeTokenId() public {
        vm.startPrank(user1);
        
        bytes32[] memory emptyProof = new bytes32[](0);
        
        vm.expectRevert("Token ID out of range");
        moltpunks.claim{value: CLAIM_FEE}(MAX_SUPPLY, emptyProof);
        
        vm.expectRevert("Token ID out of range");
        moltpunks.claim{value: CLAIM_FEE}(MAX_SUPPLY + 1000, emptyProof);
        
        vm.stopPrank();
    }
    
    function testSetMerkleRootOnlyOwner() public {
        bytes32 newRoot = bytes32(uint256(12345));
        
        // Owner can set
        moltpunks.setMerkleRoot(newRoot);
        assertEq(moltpunks.merkleRoot(), newRoot);
        
        // Non-owner cannot set
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        moltpunks.setMerkleRoot(bytes32(uint256(67890)));
        vm.stopPrank();
    }
    
    function testWithdrawOnlyOwner() public {
        // Claim some tokens to add balance
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        vm.prank(user2);
        moltpunks.claim{value: CLAIM_FEE}(2, proof2);
        
        uint256 contractBalance = address(moltpunks).balance;
        assertEq(contractBalance, CLAIM_FEE * 2);
        
        // Owner can withdraw
        uint256 ownerBalanceBefore = owner.balance;
        moltpunks.withdraw();
        assertEq(owner.balance, ownerBalanceBefore + contractBalance);
        assertEq(address(moltpunks).balance, 0);
        
        // Non-owner cannot withdraw
        vm.deal(address(moltpunks), 1 ether);
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        moltpunks.withdraw();
        vm.stopPrank();
    }
    
    function testWithdrawRevertsWithZeroBalance() public {
        assertEq(address(moltpunks).balance, 0);
        
        vm.expectRevert("No balance to withdraw");
        moltpunks.withdraw();
    }
    
    function testPauseStopsClaims() public {
        // Pause contract
        moltpunks.pause();
        
        // Claims should fail
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Pausable.EnforcedPause.selector));
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        vm.stopPrank();
        
        // Unpause
        moltpunks.unpause();
        
        // Claims should work again
        vm.startPrank(user1);
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        assertEq(moltpunks.ownerOf(0), user1);
        vm.stopPrank();
    }
    
    function testPauseOnlyOwner() public {
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        moltpunks.pause();
        vm.stopPrank();
        
        // Owner can pause
        moltpunks.pause();
        assertTrue(moltpunks.paused());
    }
    
    function testUnpauseOnlyOwner() public {
        moltpunks.pause();
        
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        moltpunks.unpause();
        vm.stopPrank();
        
        // Owner can unpause
        moltpunks.unpause();
        assertFalse(moltpunks.paused());
    }
    
    function testTokenURI() public {
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        string memory uri = moltpunks.tokenURI(0);
        assertEq(uri, "https://api.moltpunks.xyz/api/punk/0");
    }
    
    function testSetBaseURI() public {
        string memory newBaseURI = "https://new-api.example.com/punk/";
        
        moltpunks.setBaseURI(newBaseURI);
        
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        string memory uri = moltpunks.tokenURI(0);
        assertEq(uri, "https://new-api.example.com/punk/0");
    }
    
    function testSetBaseURIOnlyOwner() public {
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        moltpunks.setBaseURI("https://hacker.com/");
        vm.stopPrank();
    }
    
    function testTokenURIRevertsForNonexistentToken() public {
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721NonexistentToken.selector, 0));
        moltpunks.tokenURI(0);
    }
    
    function testMultipleClaims() public {
        // User1 claims token 0
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        
        // User1 claims token 1
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(1, proof1);
        
        // User2 claims token 2
        vm.prank(user2);
        moltpunks.claim{value: CLAIM_FEE}(2, proof2);
        
        assertEq(moltpunks.balanceOf(user1), 2);
        assertEq(moltpunks.balanceOf(user2), 1);
        assertEq(moltpunks.totalClaimed(), 3);
        assertEq(address(moltpunks).balance, CLAIM_FEE * 3);
    }
    
    function testConstants() public {
        assertEq(moltpunks.MAX_SUPPLY(), 10000);
        assertEq(moltpunks.CLAIM_FEE(), 0.005 ether);
        assertEq(moltpunks.name(), "Molt Punks");
        assertEq(moltpunks.symbol(), "MOLTPUNK");
    }
    
    function testClaimedEvent() public {
        vm.expectEmit(true, true, false, true);
        emit MoltPunks.Claimed(user1, 0);
        
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
    }
    
    function testMerkleRootUpdatedEvent() public {
        bytes32 newRoot = bytes32(uint256(12345));
        
        vm.expectEmit(true, false, false, true);
        emit MoltPunks.MerkleRootUpdated(newRoot);
        
        moltpunks.setMerkleRoot(newRoot);
    }
    
    function testBaseURIUpdatedEvent() public {
        string memory newBaseURI = "https://new-api.example.com/punk/";

        vm.expectEmit(false, false, false, true);
        emit MoltPunks.BaseURIUpdated(newBaseURI);

        moltpunks.setBaseURI(newBaseURI);
    }

    function testRevertClaimWithUnsetMerkleRoot() public {
        // Deploy fresh contract with no merkle root set
        MoltPunks freshContract = new MoltPunks(owner);

        vm.startPrank(user1);
        vm.expectRevert("Merkle root not set");
        freshContract.claim{value: CLAIM_FEE}(0, new bytes32[](0));
        vm.stopPrank();
    }

    function testDisableClaimingPermanently() public {
        moltpunks.disableClaiming();
        assertTrue(moltpunks.claimingDisabled());

        // Claims now fail permanently
        vm.startPrank(user1);
        vm.expectRevert("Claiming is permanently disabled");
        moltpunks.claim{value: CLAIM_FEE}(0, proof0);
        vm.stopPrank();
    }

    function testDisableClaimingOnlyOwner() public {
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        moltpunks.disableClaiming();
        vm.stopPrank();
    }

    function testDisableClaimingCannotCallTwice() public {
        moltpunks.disableClaiming();

        vm.expectRevert("Already disabled");
        moltpunks.disableClaiming();
    }

    function testRevertProofTooLong() public {
        bytes32[] memory longProof = new bytes32[](21);
        for (uint256 i = 0; i < 21; i++) {
            longProof[i] = bytes32(i);
        }

        vm.startPrank(user1);
        vm.expectRevert("Proof too long");
        moltpunks.claim{value: CLAIM_FEE}(0, longProof);
        vm.stopPrank();
    }

    function testRevertSetMerkleRootToZero() public {
        vm.expectRevert("Root cannot be zero");
        moltpunks.setMerkleRoot(bytes32(0));
    }

    function testClaimMaxTokenId() public {
        // Test claiming tokenId 9999 (MAX_SUPPLY - 1)
        bytes32 leaf9999 = keccak256(abi.encodePacked(DOMAIN, user1, uint256(9999)));
        bytes32 singleRoot = leaf9999;
        moltpunks.setMerkleRoot(singleRoot);

        bytes32[] memory emptyProof = new bytes32[](0);
        vm.prank(user1);
        moltpunks.claim{value: CLAIM_FEE}(9999, emptyProof);

        assertEq(moltpunks.ownerOf(9999), user1);
        assertTrue(moltpunks.isClaimed(9999));
    }
}
