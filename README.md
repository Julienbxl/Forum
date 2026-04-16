# Forum — Anonymous ZK Voting

> One person. One vote. No wallet. No gas. No server.

Forum is an on-chain voting protocol powered by [Self Protocol](https://self.xyz). It combines **ZK proof of humanity** with **on-chain transparency** — voter identity is anonymous, vote choices are public and verifiable by anyone.

## 🗳️ Live Elections — Celo Sepolia Testnet

### 🇺🇸 Election 1 — US Passport Holders Only
**"Should the United States close its military bases in Europe?"**

| | |
|---|---|
| Contract | [`0xe6BB57D3a1B7b144ec55456018Db80b92Dc74Af2`](https://celo-sepolia.blockscout.com/address/0xe6BB57D3a1B7b144ec55456018Db80b92Dc74Af2) |
| Eligible | US passport holders |
| Options | YES / NO / ABSTAIN |

### 🇪🇺 Election 2 — EU Passport Holders Only
**"Should Europe close US military bases on its soil?"**

| | |
|---|---|
| Contract | [`0x25fc69718A4aa87271db5e0AD679aAffb9f3BBE6`](https://celo-sepolia.blockscout.com/address/0x25fc69718A4aa87271db5e0AD679aAffb9f3BBE6) |
| Eligible | EU 27 passport holders |
| Options | YES / NO / ABSTAIN |

👉 **[Vote here](https://julienbxl.github.io/Forum/)**

## Privacy Model

| Property | Guarantee |
|---|---|
| Voter identity | **Private** — ZK proof reveals nothing |
| One-person-one-vote | **Enforced by cryptography** — scope-bound nullifier |
| Nationality filter | **Verified on-chain** — passport chip, unforgeable |
| Vote choice | **Public on-chain** — pseudonymous, not secret ballot |

> "Your identity is hidden. Your vote is public. Nobody can link the two."

## How to Vote

1. Install the **[Self app](https://self.xyz)** (iOS / Android)
2. Scan your passport NFC chip once to verify your identity
3. Open the [voting page](https://julienbxl.github.io/forum), scan a QR code or tap a link
4. Press and hold to verify → done

**No wallet. No gas. No data shared.**

## Architecture

```
Self App (mobile)
    ↓ ZK proof generated locally (~2s)
Self Relayer (wss://websocket.self.xyz)
    ↓ submits tx on-chain — gasless for user
IdentityVerificationHubV2 (Celo, deployed by Self)
    ↓ verifies Groth16 BN254 proof
ForumVote.sol
    ↓ checks nullifier (anti-double-vote)
    ↓ checks nationality whitelist
    ↓ tally[choice]++
```

## Smart Contract

`ForumVote.sol` — one contract per election.

Key features:
- Inherits `SelfVerificationRoot` from `@selfxyz/contracts`
- Nationality whitelist — unlimited countries, on-chain verified
- Anti-double-vote via scope-bound nullifier
- Config locked once first vote is cast (`ElectionHasVotes`)
- `_parseChoice` accepts both ASCII and raw byte encoding

```solidity
setConfigId(attestationId, configId)      // register document type
setAllowedNationality(code, bool)          // whitelist a country
openElection()                             // open voting
getTally()                                 // read results on-chain
```

## Build & Deploy

```bash
# Install Foundry
curl -L https://foundry.paradigm.xyz | bash && foundryup

# Clone & install dependencies
git clone https://github.com/julienbxl/forum
cd forum
forge install OpenZeppelin/openzeppelin-contracts selfxyz/self

# Configure remappings in foundry.toml
# Build
forge build

# Deploy to Celo Sepolia
export PRIVATE_KEY=0x...
forge script script/Deploy.s.sol \
  --rpc-url https://celo-sepolia.g.alchemy.com/v2/YOUR_KEY \
  --broadcast \
  -vvv
```

## Provable Anonymity Matters

- **Verified identity** — your passport chip proves you are who you say you are, cryptographically
- **Anonymous choice** — your vote is on-chain, but nobody can link it to you

> *"The most important questions in a society should be answered by its people — provably, anonymously, and without permission."*

Long-term vision: a fully decentralized stack — Arweave for permanent censorship-resistant storage, Tor for anonymous access, and distributed ZK compute nodes — where every node simultaneously serves the network, stores the history, and proves the math.

## Tech Stack

- **Identity**: [Self Protocol](https://self.xyz) — NFC passport scan, Groth16 BN254 ZK proof
- **Blockchain**: [Celo](https://celo.org) — L2 Ethereum, ~$0.001/tx
- **Contracts**: Solidity 0.8.28, Foundry
- **Frontend**: Vanilla HTML/JS, ethers.js, QRCode.js

---

*PoC — unaudited contracts. Do not use in production.*
