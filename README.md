# Factvote - Crowdsourced Fake News Voting System

A decentralized platform for combating misinformation through token-based community moderation and crowdsourced fact-checking.

## Overview

Factvote is a Clarity smart contract system that enables users to submit news articles for fact-checking and allows the community to vote on their authenticity using governance tokens. The platform implements a token-based moderation system where users can earn tokens for accurate fact-checking and lose tokens for spreading misinformation.

## Core Features

- **Article Submission**: Users can submit news articles and URLs for fact-checking
- **Token-Based Voting**: Community members vote using governance tokens on article authenticity
- **Reputation System**: Users gain/lose tokens based on voting accuracy and consensus
- **Moderation Incentives**: Reward accurate fact-checkers and penalize misinformation spreaders
- **Transparent Governance**: All voting and moderation decisions are recorded on-chain

## Smart Contracts

The system consists of two main smart contracts:

1. **Article Management Contract** (`article-manager.clar`)
   - Handles article submissions and metadata
   - Manages article lifecycle and status tracking
   - Implements voting periods and consensus mechanisms
   - Tracks article verification outcomes

2. **Token Governance Contract** (`token-governance.clar`)
   - Manages governance token distribution and rewards
   - Handles voting token allocation and penalties
   - Implements reputation scoring system
   - Manages moderator privileges and token staking

## Technology Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm

### Installation

1. Clone the repository
2. Install dependencies:
   ```bash
   npm install
   ```

### Development

1. Check contract syntax:
   ```bash
   clarinet check
   ```

2. Run tests:
   ```bash
   npm test
   ```

3. Deploy locally:
   ```bash
   clarinet integrate
   ```

## How It Works

### Article Verification Process

1. **Submission**: Users submit articles with metadata and source URLs
2. **Token Staking**: Submitters stake tokens to prevent spam
3. **Community Voting**: Token holders vote on article authenticity
4. **Consensus Building**: Votes are weighted by token holdings and reputation
5. **Outcome Resolution**: Articles are marked as verified, disputed, or false
6. **Reward Distribution**: Accurate voters receive token rewards

### Token Economics

- **Initial Distribution**: Users receive starter tokens for participation
- **Voting Rewards**: Earn tokens for voting with the majority consensus
- **Accuracy Bonuses**: Additional rewards for consistent accurate voting
- **Penalties**: Token reduction for spreading misinformation
- **Staking Requirements**: Minimum token requirements for article submission

## Project Structure

```
factvote/
├── contracts/               # Clarity smart contracts
│   ├── article-manager.clar
│   └── token-governance.clar
├── tests/                   # Contract tests
├── settings/                # Network configurations
├── Clarinet.toml           # Clarinet configuration
└── package.json            # Node.js dependencies
```

## Governance Model

The platform operates on a decentralized governance model where:

- Token holders participate in fact-checking decisions
- Reputation scores influence voting weight
- Community consensus determines article authenticity
- Moderators are selected based on token holdings and reputation
- All governance actions are transparent and auditable

## Anti-Spam Measures

- Token staking requirements for article submissions
- Reputation-based voting weight adjustments
- Rate limiting for submissions and votes
- Penalty mechanisms for bad actors
- Community-driven moderation tools

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## License

This project is open source and available under the MIT License.

## Support

For questions and support, please open an issue on the repository.
