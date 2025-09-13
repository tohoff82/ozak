# GitHub Secrets Setup Guide

This guide explains how to configure GitHub secrets for the Ozak project's CI/CD pipeline.

## Overview

The Ozak project uses GitHub secrets to securely store sensitive information like private keys, API keys, and webhook URLs. These secrets are required for automated deployment and monitoring.

## Required Secrets

### Core Deployment Secrets

#### `INFURA_API_KEY`
- **Purpose**: RPC access to Ethereum networks
- **How to get**: 
  1. Sign up at [Infura.io](https://infura.io/)
  2. Create a new project
  3. Copy the Project ID
- **Format**: Your Infura Project ID (e.g., `abc123def456...`)

#### `ETHERSCAN_API_KEY`
- **Purpose**: Contract verification on Etherscan
- **How to get**:
  1. Sign up at [Etherscan.io](https://etherscan.io/)
  2. Go to API Keys section
  3. Create a new API key
- **Format**: Your Etherscan API key (e.g., `ABC123DEF456...`)

### Staging Environment

#### `STAGING_PRIVATE_KEY`
- **Purpose**: Deploy contracts to Goerli testnet
- **How to get**: Export private key from MetaMask or other wallet
- **Format**: Hex string starting with `0x` (e.g., `0x1234567890abcdef...`)
- **⚠️ Security**: Use a dedicated testnet-only wallet

### Production Environment

#### `PRODUCTION_PRIVATE_KEY`
- **Purpose**: Deploy contracts to Ethereum mainnet
- **How to get**: Export private key from secure wallet
- **Format**: Hex string starting with `0x`
- **🚨 CRITICAL SECURITY**: 
  - Use hardware wallet or secure key management
  - Never use the same key for testnet and mainnet
  - Consider using a multisig wallet

### Optional Monitoring & Notifications

#### `MONITORING_RPC_URL`
- **Purpose**: Separate RPC endpoint for monitoring
- **How to get**: Can be same as deployment RPC or separate endpoint
- **Format**: Full RPC URL (e.g., `https://mainnet.infura.io/v3/YOUR_PROJECT_ID`)

#### `MAINNET_RPC_URL`
- **Purpose**: Custom mainnet RPC (if not using Infura)
- **Format**: Full RPC URL

#### `SLACK_WEBHOOK_URL`
- **Purpose**: General deployment notifications
- **How to get**:
  1. Create Slack app at [api.slack.com/apps](https://api.slack.com/apps)
  2. Enable Incoming Webhooks
  3. Create webhook for your channel
- **Format**: Full webhook URL (e.g., `https://hooks.slack.com/services/...`)

#### `SECURITY_SLACK_WEBHOOK_URL`
- **Purpose**: Security alerts (recommended separate channel)
- **How to get**: Same as above, but create for security channel
- **Format**: Full webhook URL

#### `SNYK_TOKEN`
- **Purpose**: Vulnerability scanning with Snyk
- **How to get**:
  1. Sign up at [Snyk.io](https://snyk.io/)
  2. Go to Settings > API Token
  3. Generate new token
- **Format**: Snyk API token

## How to Configure Secrets

### Step 1: Access Repository Settings
1. Go to your GitHub repository
2. Click **Settings** tab
3. In left sidebar, click **Secrets and variables** > **Actions**

### Step 2: Add Secrets
1. Click **New repository secret**
2. Enter the secret name exactly as shown above
3. Paste the secret value
4. Click **Add secret**

### Step 3: Verify Configuration
After adding secrets, the deployment workflows will automatically use them. You can verify by:
1. Creating a pull request (triggers simulation)
2. Merging to `develop` branch (triggers staging deployment if secrets configured)
3. Creating a release (triggers production deployment if secrets configured)

## Security Best Practices

### Private Key Security
- **Never** commit private keys to version control
- Use dedicated wallets for each environment
- For production, consider:
  - Hardware wallets (Ledger, Trezor)
  - Multisig wallets
  - Professional key management services

### API Key Security
- Regularly rotate API keys
- Monitor usage for unusual activity
- Use separate API keys for different purposes when possible

### Access Control
- Limit repository access to trusted team members
- Use environment protection rules for production
- Enable 2FA on all accounts

### Monitoring
- Set up alerts for secret usage
- Monitor deployment logs for suspicious activity
- Regularly audit access permissions

## Environment Protection (Recommended)

GitHub allows you to add additional protection to environments:

### For Staging Environment
1. Go to Settings > Environments
2. Create "staging" environment
3. Add deployment protection rules (optional)

### For Production Environment
1. Create "production" environment
2. **Enable required reviewers** (highly recommended)
3. Set deployment branch restrictions to `main` only
4. Add wait timer (e.g., 5 minutes to cancel accidental deployments)

## Minimal Setup for Testing

If you just want to test the CI/CD pipeline without actual deployments:

1. **Required for basic functionality**:
   - No secrets needed - the pipeline will run tests and simulations

2. **For staging deployment testing**:
   - `STAGING_PRIVATE_KEY` (testnet wallet)
   - `INFURA_API_KEY` (free Infura account)

3. **For full functionality**:
   - Add `ETHERSCAN_API_KEY` for contract verification
   - Add `SLACK_WEBHOOK_URL` for notifications

## Troubleshooting

### "Context access might be invalid" errors
- This error appears when secrets are referenced but not configured
- The workflows are designed to skip steps gracefully when secrets are missing
- Configure the required secrets to enable full functionality

### Deployment failures
- Check that private keys are correctly formatted (start with `0x`)
- Ensure the wallet has sufficient ETH for gas fees
- Verify RPC endpoints are accessible

### Verification failures
- Ensure `ETHERSCAN_API_KEY` is configured
- Check that the API key has sufficient rate limits
- Verify the contract was deployed successfully first

### Notification issues
- Test Slack webhooks manually before configuring
- Ensure webhook URLs are complete and correct
- Check Slack app permissions

## Getting Help

- Review the full configuration guide: `docs/CONFIGURATION.md`
- Check workflow logs for specific error messages
- Ensure all prerequisites are met before deployment
- Test with staging environment before production

## Security Checklist

Before configuring production secrets:

- [ ] Created dedicated wallets for each environment
- [ ] Enabled 2FA on all service accounts
- [ ] Set up environment protection rules
- [ ] Configured required reviewers for production
- [ ] Tested deployment process on staging
- [ ] Verified monitoring and alerting
- [ ] Documented recovery procedures
- [ ] Established key rotation schedule