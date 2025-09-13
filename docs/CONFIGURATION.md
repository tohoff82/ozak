# Ozak Project Configuration Guide

This document provides comprehensive guidance for configuring the Ozak proxy infrastructure project.

## Table of Contents

1. [Environment Setup](#environment-setup)
2. [Network Configuration](#network-configuration)
3. [Deployment Configuration](#deployment-configuration)
4. [Monitoring Setup](#monitoring-setup)
5. [Security Configuration](#security-configuration)
6. [CI/CD Pipeline Setup](#cicd-pipeline-setup)
7. [Troubleshooting](#troubleshooting)

## Environment Setup

### Prerequisites

Before configuring the project, ensure you have:

- Node.js v18 or higher
- npm or yarn package manager
- Git for version control
- Access to Ethereum networks (Infura, Alchemy, or custom RPC)

### Initial Configuration

1. **Clone and Install**
   ```bash
   git clone <repository-url>
   cd ozak
   npm install
   ```

2. **Environment Variables**
   ```bash
   cp .env.example .env
   # Edit .env with your actual values
   ```

3. **Compile Contracts**
   ```bash
   npm run compile
   ```

## Network Configuration

### Supported Networks

- **Mainnet**: Production Ethereum network
- **Goerli**: Ethereum testnet for staging
- **Localhost**: Local development with Hardhat

### RPC Configuration

#### Using Infura
```env
MAINNET_RPC_URL=https://mainnet.infura.io/v3/YOUR_PROJECT_ID
GOERLI_RPC_URL=https://goerli.infura.io/v3/YOUR_PROJECT_ID
INFURA_API_KEY=YOUR_PROJECT_ID
```

#### Using Alchemy
```env
MAINNET_RPC_URL=https://eth-mainnet.alchemyapi.io/v2/YOUR_API_KEY
GOERLI_RPC_URL=https://eth-goerli.alchemyapi.io/v2/YOUR_API_KEY
ALCHEMY_API_KEY=YOUR_API_KEY
```

#### Custom RPC
```env
MAINNET_RPC_URL=https://your-custom-rpc.com
GOERLI_RPC_URL=https://your-testnet-rpc.com
```

### Private Key Management

⚠️ **Security Warning**: Never commit private keys to version control

#### Development (Local)
```env
LOCALHOST_PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

#### Staging (Goerli)
```env
STAGING_PRIVATE_KEY=0x...your-testnet-private-key
```

#### Production (Mainnet)
```env
PRODUCTION_PRIVATE_KEY=0x...your-mainnet-private-key
```

## Deployment Configuration

### Network-Specific Settings

Each network has its own configuration file in `deployment-configs/`:

#### Mainnet Configuration (`deployment-configs/mainnet.json`)
```json
{
  "network": "mainnet",
  "gasPrice": "30",
  "gasLimit": "8000000",
  "confirmations": 2,
  "timeout": 300000,
  "timelock": {
    "delay": 86400,
    "admin": "0x...",
    "proposer": "0x...",
    "executor": "0x..."
  }
}
```

#### Goerli Configuration (`deployment-configs/goerli.json`)
```json
{
  "network": "goerli",
  "gasPrice": "10",
  "gasLimit": "8000000",
  "confirmations": 1,
  "timeout": 180000,
  "timelock": {
    "delay": 3600,
    "admin": "0x...",
    "proposer": "0x...",
    "executor": "0x..."
  }
}
```

### Timelock Configuration

The timelock controller requires specific role assignments:

```env
# Timelock delay (in seconds)
MAINNET_TIMELOCK_DELAY=86400    # 24 hours
GOERLI_TIMELOCK_DELAY=3600      # 1 hour

# Role addresses
TIMELOCK_ADMIN=0x...     # Can grant/revoke roles
TIMELOCK_PROPOSER=0x...  # Can propose operations
TIMELOCK_EXECUTOR=0x...  # Can execute operations
```

### Deployment Commands

```bash
# Local deployment
npm run deploy:localhost

# Testnet deployment
npm run deploy:goerli

# Mainnet deployment
npm run deploy:mainnet

# Verify contracts
npm run verify:goerli
npm run verify:mainnet
```

## Monitoring Setup

### Configuration

Set up monitoring in your `.env`:

```env
# Monitoring RPC (can be same as deployment)
MONITORING_RPC_URL=https://mainnet.infura.io/v3/YOUR_PROJECT_ID

# Monitoring settings
MONITORING_FROM_BLOCK=latest
MONITORING_BLOCK_RANGE=1000
MONITORING_INTERVAL=30000

# Enable monitoring features
ENABLE_MONITORING=true
ENABLE_SECURITY_ALERTS=true
ENABLE_UPGRADE_NOTIFICATIONS=true
```

### Notification Setup

#### Slack Notifications
1. Create a Slack app at https://api.slack.com/apps
2. Enable Incoming Webhooks
3. Create webhooks for channels:
   ```env
   SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR/WEBHOOK
   SECURITY_SLACK_WEBHOOK_URL=https://hooks.slack.com/services/SECURITY/WEBHOOK
   ```

#### Email Notifications
```env
EMAIL_HOST=smtp.gmail.com
EMAIL_PORT=587
EMAIL_USER=your-email@example.com
EMAIL_PASSWORD=your-app-password
EMAIL_TO=alerts@yourcompany.com
```

### Monitoring Commands

```bash
# Start monitoring
cd monitoring
npm run start

# Monitor specific events
npm run monitor:events
npm run monitor:upgrades
npm run monitor:security

# Generate reports
npm run generate:weekly-report
```

## Security Configuration

### Etherscan Verification

```env
ETHERSCAN_API_KEY=YOUR_ETHERSCAN_API_KEY
```

Get your API key from:
1. Sign up at https://etherscan.io/
2. Go to API Keys section
3. Create new API key

### Security Tools

#### Snyk Integration
```env
SNYK_TOKEN=YOUR_SNYK_TOKEN
```

#### GitHub Integration
```env
GITHUB_TOKEN=YOUR_GITHUB_TOKEN
```

### Security Commands

```bash
# Run security tests
npm run test:security

# Check for vulnerabilities
npm audit
npm run security:scan

# Validate storage layouts
npm run validate:storage
```

## CI/CD Pipeline Setup

### GitHub Secrets

Configure the following secrets in your GitHub repository:

#### Network Access
- `INFURA_API_KEY`: Your Infura project ID
- `ETHERSCAN_API_KEY`: Etherscan API key for verification

#### Private Keys
- `STAGING_PRIVATE_KEY`: Goerli testnet private key
- `PRODUCTION_PRIVATE_KEY`: Mainnet private key

#### Notifications
- `SLACK_WEBHOOK_URL`: General notifications
- `SECURITY_SLACK_WEBHOOK_URL`: Security alerts

#### Security Tools
- `SNYK_TOKEN`: Snyk vulnerability scanning
- `CODECOV_TOKEN`: Code coverage reporting

### Workflow Configuration

The project includes three main workflows:

1. **CI/CD Pipeline** (`.github/workflows/ci-cd.yml`)
   - Runs on push/PR to main/develop
   - Includes testing, deployment, monitoring

2. **Security Audit** (`.github/workflows/security.yml`)
   - Weekly security scans
   - Multiple security tools integration

3. **Monitoring** (`.github/workflows/monitoring.yml`)
   - Continuous contract monitoring
   - Automated health checks

### Deployment Environments

#### Staging
- Triggers on push to `develop` branch
- Deploys to Goerli testnet
- Runs full test suite

#### Production
- Triggers on release publication
- Deploys to Mainnet
- Requires manual approval

## Troubleshooting

### Common Issues

#### 1. RPC Connection Errors
```
Error: could not detect network
```
**Solution**: Check your RPC URL and API key
```bash
# Test RPC connection
curl -X POST -H "Content-Type: application/json" \
  --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
  $MAINNET_RPC_URL
```

#### 2. Private Key Issues
```
Error: invalid private key
```
**Solution**: Ensure private key format is correct
- Must start with `0x`
- Must be 64 characters (32 bytes) in hex
- Use `ethers.Wallet.createRandom()` to generate test keys

#### 3. Gas Price Too Low
```
Error: replacement transaction underpriced
```
**Solution**: Increase gas price in network config
```json
{
  "gasPrice": "50",  // Increase from 30
  "gasLimit": "8000000"
}
```

#### 4. Timelock Delay Too Short
```
Error: TimelockController: insufficient delay
```
**Solution**: Ensure timelock delay meets network requirements
- Mainnet: Minimum 24 hours (86400 seconds)
- Testnet: Minimum 1 hour (3600 seconds)

#### 5. Contract Verification Fails
```
Error: contract verification failed
```
**Solution**: Check Etherscan API key and constructor arguments
```bash
# Manually verify
npx hardhat verify --network mainnet CONTRACT_ADDRESS "constructor" "args"
```

### Debug Mode

Enable debug logging:
```env
DEBUG_DEPLOYMENT=true
DEBUG_MONITORING=true
VERBOSE_LOGGING=true
```

### Support

For additional support:
1. Check the [README.md](README.md) for basic usage
2. Review [AUDIT.md](AUDIT.md) for security considerations
3. Examine test files for usage examples
4. Contact the development team

### Best Practices

1. **Never commit sensitive data**
   - Use `.env` files for secrets
   - Add `.env` to `.gitignore`
   - Use GitHub secrets for CI/CD

2. **Test before deploying**
   - Run full test suite
   - Deploy to testnet first
   - Verify contracts after deployment

3. **Monitor deployments**
   - Set up proper notifications
   - Monitor contract events
   - Regular health checks

4. **Security first**
   - Regular security audits
   - Use timelock for upgrades
   - Multiple approval processes

5. **Documentation**
   - Keep configs updated
   - Document any customizations
   - Maintain deployment logs