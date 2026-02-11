// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/MoltPunks.sol";

contract DeployScript is Script {
    function run() external {
        // Get deployer private key from environment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        // Get owner address (defaults to deployer if not specified)
        address owner = vm.envOr("OWNER_ADDRESS", vm.addr(deployerPrivateKey));
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy MoltPunks contract
        MoltPunks moltpunks = new MoltPunks(owner);
        
        console.log("MoltPunks deployed to:", address(moltpunks));
        console.log("Owner:", owner);
        console.log("Max Supply:", moltpunks.MAX_SUPPLY());
        console.log("Claim Fee:", moltpunks.CLAIM_FEE());
        
        vm.stopBroadcast();
    }
}
