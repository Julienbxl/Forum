// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {ForumVote} from "../src/ForumVote.sol";

contract Deploy is Script {
    address constant HUB_V2    = 0x16ECBA51e18a4a7e61fdC417f0d47AFEeDfbed74;

    // Config open — no age/country/OFAC restriction
    bytes32 constant CONFIG_OPEN = 0x7b6436b0c98f62380866d9432c2af0ee08ce16a171bda6951aecd95ee1307d61;

    bytes32 constant PASSPORT = bytes32(uint256(1));
    bytes32 constant EU_ID    = bytes32(uint256(2));

    // ~1 year from now: March 2027
    uint256 constant DEADLINE = 1783000000;

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(pk);
        _deployUSElection();
        _deployEUElection();
        vm.stopBroadcast();
    }

    function _deployUSElection() internal {
        string[] memory opts = new string[](3);
        opts[0] = "YES"; opts[1] = "NO"; opts[2] = "ABSTAIN";

        ForumVote vote = new ForumVote(
            HUB_V2,
            "forum-us-bases-eu",
            "Should the United States close its military bases in Europe?",
            opts,
            DEADLINE,
            true  // nationality filter ON — USA only
        );

        vote.setConfigId(PASSPORT, CONFIG_OPEN);
        vote.setConfigId(EU_ID,    CONFIG_OPEN);
        vote.setAllowedNationality("USA", true);
        vote.openElection();

        console.log("US Election deployed at:", address(vote));
    }

    function _deployEUElection() internal {
        string[] memory opts = new string[](3);
        opts[0] = "YES"; opts[1] = "NO"; opts[2] = "ABSTAIN";

        ForumVote vote = new ForumVote(
            HUB_V2,
            "forum-eu-bases-us",
            "Should Europe close US military bases on its soil?",
            opts,
            DEADLINE,
            true  // nationality filter ON — EU 27 only
        );

        vote.setConfigId(PASSPORT, CONFIG_OPEN);
        vote.setConfigId(EU_ID,    CONFIG_OPEN);

        string[27] memory eu = [
            "AUT","BEL","BGR","HRV","CYP","CZE","DNK","EST","FIN","FRA",
            "DEU","GRC","HUN","IRL","ITA","LVA","LTU","LUX","MLT","NLD",
            "POL","PRT","ROU","SVK","SVN","ESP","SWE"
        ];
        for (uint i = 0; i < 27; i++) {
            vote.setAllowedNationality(eu[i], true);
        }

        vote.openElection();

        console.log("EU Election deployed at:", address(vote));
    }
}
