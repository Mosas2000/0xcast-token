# 0xCast Token (OXC)

Governance and utility token for the 0xCast decentralized prediction markets platform on Bitcoin (via Stacks).

## Token Details

- **Name:** 0xCast Token
- **Symbol:** OXC
- **Total Supply:** 100,000,000 (100M)
- **Decimals:** 6
- **Standard:** SIP-010 (Stacks Fungible Token)

## Token Utility

### Governance
- Vote on market resolution disputes
- Vote on protocol parameter changes
- Vote on treasury allocation
- Propose new features and upgrades

### Utility
- **Fee Discounts:** Reduced trading fees when paying with OXC
- **Staking Rewards:** Stake OXC to earn platform revenue share
- **Liquidity Mining:** Earn OXC by providing liquidity to markets
- **Market Creation:** Stake OXC to create new prediction markets

## Token Distribution

| Allocation | Percentage | Amount | Vesting |
|------------|------------|--------|---------|
| Community & Ecosystem | 40% | 40,000,000 | 4-year linear |
| Team & Advisors | 20% | 20,000,000 | 2-year cliff, 4-year vest |
| Treasury | 20% | 20,000,000 | DAO controlled |
| Liquidity & Partnerships | 15% | 15,000,000 | As needed |
| Initial Distribution | 5% | 5,000,000 | Immediate |

## Contracts

| Contract | Description |
|----------|-------------|
| `oxc-token.clar` | Main SIP-010 token contract |
| `oxc-staking.clar` | Staking and rewards |
| `oxc-governance.clar` | Voting and proposals |
| `oxc-vesting.clar` | Token vesting schedules |
| `oxc-treasury.clar` | DAO treasury management |

## Development

```bash
# Install Clarinet
curl -L https://github.com/hirosystems/clarinet/releases/download/v2.4.0/clarinet-darwin-arm64.tar.gz | tar xz

# Run tests
clarinet test

# Check contracts
clarinet check
```

## Security

- All contracts are designed to be non-upgradeable for immutability
- Multi-sig required for treasury operations
- Time-locked governance proposals

## License

MIT
