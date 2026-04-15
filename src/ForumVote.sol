// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Ownable} from "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import {ISelfVerificationRoot} from "@selfxyz/contracts/contracts/interfaces/ISelfVerificationRoot.sol";
import {SelfVerificationRoot} from "@selfxyz/contracts/contracts/abstract/SelfVerificationRoot.sol";

/**
 * @title ForumVote V3
 * @notice Anonymous eligibility voting — powered by Self Protocol.
 *
 * PRIVACY MODEL:
 *   ✅ Voter identity is anonymous — ZK proof reveals nothing about who voted
 *   ✅ One-person-one-vote — enforced by scope-bound nullifier
 *   ✅ Nationality filter — verified on-chain via passport chip (unforgeable)
 *   ⚠️  Vote choice is PUBLIC on-chain — pseudonymous ballot, not secret ballot
 *
 * Nationality filtering:
 *   - Uses output.nationality from Self disclosure (requires nationality:true in QR)
 *   - Whitelist-based (allowedNationalities mapping) — no 40-country limit
 *   - Disabled if nationalityFilterEnabled = false (open to all)
 *   - Locked once election is open
 */
contract ForumVote is SelfVerificationRoot, Ownable {

    // ====================================================
    // Storage
    // ====================================================

    string public question;
    string[] public options;
    uint256 public deadline;
    bool public isOpen;
    uint256 public totalVotes;

    mapping(uint8 => uint256) public tally;
    mapping(uint256 => bool) public hasVoted;

    /// @notice attestationId => verificationConfigId
    mapping(bytes32 => bytes32) public verificationConfigs;

    /// @notice Single configId for all document types (static routing)
    bytes32 public verificationConfigId;

    /// @notice Nationality whitelist — keccak256(ISO3 code) => allowed
    mapping(bytes32 => bool) public allowedNationalities;

    /// @notice Whether nationality filter is active
    bool public nationalityFilterEnabled;

    // ====================================================
    // Errors
    // ====================================================

    error ElectionNotOpen();
    error ElectionAlreadyOpen();
    error ElectionAlreadyClosed();
    error DeadlinePassed();
    error DeadlineAlreadyPassed();
    error AlreadyVoted();
    error InvalidChoice(uint8 choice, uint8 maxChoice);
    error InvalidUserDefinedData();
    error ConfigChangeLocked();
    error ElectionHasVotes();
    error UnsupportedCredential();
    error ZeroConfigId();
    error NoCredentialConfigured();
    error NationalityNotAllowed(string nationality);

    // ====================================================
    // Events
    // ====================================================

    event VoteCast(uint8 indexed choice);
    event ElectionOpened();
    event ElectionClosed();
    event ConfigUpdated(bytes32 indexed attestationId, bytes32 configId);
    event NationalityUpdated(string code, bool allowed);
    event NationalityFilterSet(bool enabled);

    // ====================================================
    // Constructor
    // ====================================================

    /**
     * @param hubV2Address          Self Hub V2 address
     * @param scopeSeed             Unique election identifier (≤31 bytes)
     * @param _question             Election question
     * @param _options              Vote options (2-10)
     * @param _deadline             Unix timestamp when voting closes
     * @param _nationalityFilter    Enable nationality whitelist
     */
    constructor(
        address hubV2Address,
        string memory scopeSeed,
        string memory _question,
        string[] memory _options,
        uint256 _deadline,
        bool _nationalityFilter
    )
        SelfVerificationRoot(hubV2Address, scopeSeed)
        Ownable(msg.sender)
    {
        require(_options.length >= 2, "Need at least 2 options");
        require(_options.length <= 10, "Max 10 options");
        require(_deadline > block.timestamp, "Deadline must be in future");

        question = _question;
        options = _options;
        deadline = _deadline;
        nationalityFilterEnabled = _nationalityFilter;
    }

    // ====================================================
    // Admin — config (locked once open)
    // ====================================================

    /**
     * @notice Register a verificationConfigId for a document type.
     * @dev Passport   = bytes32(uint256(1))
     *      EU ID Card = bytes32(uint256(2))
     */
    function setConfigId(bytes32 attestationId, bytes32 configId)
        external onlyOwner
    {
        if (isOpen) revert ConfigChangeLocked();
        if (configId == bytes32(0)) revert ZeroConfigId();
        verificationConfigs[attestationId] = configId;
        verificationConfigId = configId; // also update static fallback
        emit ConfigUpdated(attestationId, configId);
    }

    /**
     * @notice Add or remove a nationality from the whitelist.
     * @param code ISO 3-letter country code (e.g. "FRA", "DEU", "USA")
     */
    function setAllowedNationality(string calldata code, bool allowed)
        external onlyOwner
    {
        if (isOpen) revert ConfigChangeLocked();
        allowedNationalities[keccak256(bytes(code))] = allowed;
        emit NationalityUpdated(code, allowed);
    }

    // ====================================================
    // Admin — election lifecycle
    // ====================================================

    function openElection() external onlyOwner {
        if (isOpen) revert ElectionAlreadyOpen();
        if (block.timestamp >= deadline) revert DeadlineAlreadyPassed();
        if (!_hasAtLeastOneConfig()) revert NoCredentialConfigured();
        isOpen = true;
        emit ElectionOpened();
    }

    function closeElection() external onlyOwner {
        if (!isOpen) revert ElectionAlreadyClosed();
        if (totalVotes > 0) revert ElectionHasVotes();
        isOpen = false;
        emit ElectionClosed();
    }

    // ====================================================
    // View
    // ====================================================

    function getTally() external view returns (uint256[] memory) {
        uint256[] memory results = new uint256[](options.length);
        for (uint8 i = 0; i < options.length; i++) {
            results[i] = tally[i];
        }
        return results;
    }

    function getOptions() external view returns (string[] memory) {
        return options;
    }

    function getScope() external view returns (uint256) {
        return _scope;
    }

    function isNationalityAllowed(string calldata code)
        external view returns (bool)
    {
        if (!nationalityFilterEnabled) return true;
        return allowedNationalities[keccak256(bytes(code))];
    }

    // ====================================================
    // SelfVerificationRoot overrides
    // ====================================================
/*
    function getConfigId(
        bytes32 schema,
        bytes32 attestationId,
        bytes memory issuerData
    ) public view override returns (bytes32) {
        bytes32 config = verificationConfigs[attestationId];
        if (config == bytes32(0)) revert UnsupportedCredential();
        return config;
    }
*/

    function getConfigId(
        bytes32,
        bytes32,
        bytes memory
    ) public view override returns (bytes32) {
        // Static config — returns same configId regardless of document type
        // Hub V2 attestationId format is not bytes32(uint256(1)) as documented
        // Nationality filtering is handled in customVerificationHook instead
        return verificationConfigId;
    }

    function customVerificationHook(
        ISelfVerificationRoot.GenericDiscloseOutputV2 memory output,
        bytes memory userData
    ) internal override {
        if (!isOpen) revert ElectionNotOpen();
        if (block.timestamp >= deadline) revert DeadlinePassed();
        if (hasVoted[output.nullifier]) revert AlreadyVoted();

        // Nationality filter
        if (nationalityFilterEnabled) {
            if (!allowedNationalities[keccak256(bytes(output.nationality))]) {
                revert NationalityNotAllowed(output.nationality);
            }
        }

        uint8 choice = _parseChoice(userData);
        if (choice >= options.length) {
            revert InvalidChoice(choice, uint8(options.length - 1));
        }

        hasVoted[output.nullifier] = true;
        tally[choice]++;
        totalVotes++;

        emit VoteCast(choice);
    }

    // ====================================================
    // Internal
    // ====================================================

    function _parseChoice(bytes memory data) internal pure returns (uint8) {
        if (data.length != 1) revert InvalidUserDefinedData();
        uint8 b = uint8(data[0]);
        // ASCII digit: "0"=0x30 ... "9"=0x39 (Self may send as string)
        if (b >= 0x30 && b <= 0x39) return b - 0x30;
        // Raw byte: 0x00 ... 0x09 (Self may send as raw byte)
        if (b <= 9) return b;
        revert InvalidUserDefinedData();
    }

    function _hasAtLeastOneConfig() internal view returns (bool) {
        for (uint256 i = 1; i <= 4; i++) {
            if (verificationConfigs[bytes32(i)] != bytes32(0)) return true;
        }
        return false;
    }
}
