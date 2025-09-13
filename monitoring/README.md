# Ozak Proxy Event Monitor

A comprehensive real-time event monitoring system for Ozak's upgradeable proxy infrastructure. This system provides automated detection, alerting, and incident response for critical security and operational events.

## Features

### 🔍 Real-time Event Monitoring
- **Proxy Upgrades**: Track all proxy implementation changes
- **Admin Changes**: Monitor administrative role modifications
- **Timelock Operations**: Watch governance actions and delays
- **Beacon Updates**: Monitor beacon proxy upgrades and staging
- **Emergency Events**: Detect pause/unpause operations
- **Ownership Changes**: Track ownership transfers

### 🚨 Multi-Channel Alerting
- **Console Logging**: Real-time console output with emoji indicators
- **Webhook Integration**: HTTP POST alerts to custom endpoints
- **Slack Integration**: Rich notifications to Slack channels
- **Email Alerts**: SMTP-based email notifications
- **Custom Handlers**: Extensible alert system

### 📊 Comprehensive Monitoring
- **Event Persistence**: JSON-L formatted event and alert logs
- **Metrics Collection**: Performance and uptime statistics
- **Historical Processing**: Backfill events from specific blocks
- **Incident Response**: Automated response triggers
- **Health Monitoring**: Self-monitoring and error reporting

## Quick Start

### Installation

```bash
# Clone the repository
git clone https://github.com/ozak/proxy-infrastructure
cd proxy-infrastructure/monitoring

# Install dependencies
npm install

# Copy and configure settings
cp monitoring-config.json.example monitoring-config.json
# Edit monitoring-config.json with your settings
```

### Configuration

1. **Update RPC URL**: Set your Ethereum node endpoint
2. **Configure Contracts**: Add your proxy contract addresses and ABIs
3. **Setup Notifications**: Enable desired alert channels
4. **Set Persistence**: Configure logging directory

### Running the Monitor

```bash
# Development environment
npm run start:dev

# Production environment
npm run start:prod

# With custom config file
npm start -- /path/to/custom-config.json

# Using environment variables
RPC_URL=https://mainnet.infura.io/v3/KEY \
SLACK_WEBHOOK_URL=https://hooks.slack.com/... \
npm start
```

## Configuration

### Contract Configuration

```json
{
  "contracts": {
    "proxyAdmin": {
      "address": "0x1234...",
      "abi": "./abis/ProxyAdmin.json",
      "startBlock": 18500000,
      "events": {
        "AdminChanged": {
          "alertLevel": "HIGH",
          "enabled": true
        }
      }
    }
  }
}
```

### Notification Channels

#### Slack Integration
```json
{
  "notifications": {
    "slack": {
      "enabled": true,
      "webhookUrl": "https://hooks.slack.com/services/...",
      "channel": "#security-alerts"
    }
  }
}
```

#### Webhook Integration
```json
{
  "notifications": {
    "webhook": {
      "enabled": true,
      "url": "https://your-api.com/alerts"
    }
  }
}
```

#### Email Integration
```json
{
  "notifications": {
    "email": {
      "enabled": true,
      "smtp": {
        "host": "smtp.gmail.com",
        "port": 587,
        "auth": {
          "user": "alerts@yourcompany.com",
          "pass": "app-password"
        }
      },
      "to": ["security@yourcompany.com"]
    }
  }
}
```

## Monitored Events

### Security Events (CRITICAL/HIGH)
- `AdminChanged`: Proxy admin modifications
- `OwnershipTransferred`: Contract ownership changes
- `RoleGranted/RoleRevoked`: Access control changes
- `Paused/Unpaused`: Emergency pause operations
- `Upgraded`: Proxy implementation upgrades

### Operational Events (MEDIUM)
- `CallScheduled`: Timelock proposal creation
- `UpgradeStaged`: Beacon upgrade staging
- `CanaryTestStarted`: Canary deployment initiation
- `ImplementationAllowlistUpdated`: Allowlist modifications

### Informational Events (LOW)
- `CallExecuted`: Timelock execution completion
- `Cancelled`: Timelock proposal cancellation

## Alert Levels

| Level | Description | Auto-Response | Notification |
|-------|-------------|---------------|--------------|
| **CRITICAL** | Security incidents requiring immediate attention | Optional | All channels |
| **HIGH** | Important operational changes | No | All channels |
| **MEDIUM** | Notable system changes | No | Webhook, Slack |
| **LOW** | Informational events | No | Console only |

## Incident Response

The monitor can trigger automated incident response procedures:

```json
{
  "incidentResponse": {
    "enabled": true,
    "actions": {
      "EMERGENCY_PAUSE": {
        "autoResponse": false,
        "escalationDelay": 300000,
        "notifyTeam": true
      }
    }
  }
}
```

## API Integration

### Webhook Payload Example

```json
{
  "level": "HIGH",
  "type": "PROXY_UPGRADED",
  "message": "Proxy upgraded to 0x1234...",
  "data": {
    "contractAddress": "0x5678...",
    "blockNumber": 18500123,
    "transactionHash": "0xabcd...",
    "args": ["0x1234..."]
  },
  "timestamp": 1699123456789,
  "source": "Ozak Proxy Monitor",
  "environment": "production"
}
```

### Slack Message Format

The monitor sends rich Slack messages with:
- Color-coded severity levels
- Transaction and block information
- Direct links to blockchain explorers
- Structured field layout

## Monitoring Dashboard

### Console Output
```
🚀 Starting event monitoring...
✅ Connected to proxyAdmin at 0x1234...
🔊 Listening for proxyAdmin.AdminChanged events
📡 Event received: proxyAdmin.AdminChanged at block 18500123
🟠 HIGH ALERT: Proxy admin changed from 0x5678... to 0x9abc...
📊 Metrics - Events: 1, Alerts: 1, Uptime: 3600s
```

### Metrics Tracking
- Events processed count
- Alerts sent count
- System uptime
- Error tracking
- Performance statistics

## Deployment

### Production Deployment

```bash
# Using PM2 for process management
npm install -g pm2

# Start monitor with PM2
pm2 start start-monitor.js --name "ozak-proxy-monitor" \
  --env production \
  --log ./logs/monitor.log \
  --error ./logs/error.log

# Setup auto-restart
pm2 startup
pm2 save
```

### Docker Deployment

```dockerfile
FROM node:18-alpine

WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production

COPY . .
RUN chmod +x start-monitor.js

USER node
CMD ["npm", "run", "start:prod"]
```

### Kubernetes Deployment

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ozak-proxy-monitor
spec:
  replicas: 1
  selector:
    matchLabels:
      app: ozak-proxy-monitor
  template:
    metadata:
      labels:
        app: ozak-proxy-monitor
    spec:
      containers:
      - name: monitor
        image: ozak/proxy-monitor:latest
        env:
        - name: RPC_URL
          valueFrom:
            secretKeyRef:
              name: monitor-secrets
              key: rpc-url
        - name: SLACK_WEBHOOK_URL
          valueFrom:
            secretKeyRef:
              name: monitor-secrets
              key: slack-webhook
        volumeMounts:
        - name: logs
          mountPath: /app/logs
        - name: config
          mountPath: /app/monitoring-config.json
          subPath: monitoring-config.json
      volumes:
      - name: logs
        persistentVolumeClaim:
          claimName: monitor-logs
      - name: config
        configMap:
          name: monitor-config
```

## Troubleshooting

### Common Issues

#### Connection Problems
```bash
# Test RPC connection
curl -X POST -H "Content-Type: application/json" \
  --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
  YOUR_RPC_URL
```

#### Missing Events
- Check contract addresses and ABIs
- Verify start block numbers
- Ensure RPC node is synced
- Check event filter configuration

#### Alert Issues
- Test webhook endpoints manually
- Verify Slack webhook URL format
- Check SMTP configuration
- Review error logs

### Debug Mode

```bash
DEBUG=* npm start
```

### Log Analysis

```bash
# View recent alerts
tail -f monitoring/logs/alerts.jsonl | jq '.'

# Count events by type
cat monitoring/logs/events.jsonl | jq -r '.key' | sort | uniq -c

# Filter high-severity alerts
cat monitoring/logs/alerts.jsonl | jq 'select(.level == "HIGH" or .level == "CRITICAL")'
```

## Security Considerations

### Network Security
- Use HTTPS for all webhook endpoints
- Implement webhook signature verification
- Restrict RPC access to monitoring system
- Use VPN or private networks in production

### Configuration Security
- Store sensitive data in environment variables
- Use secrets management systems
- Rotate API keys regularly
- Limit webhook endpoint access

### Monitoring Security
- Monitor the monitor (health checks)
- Set up alerts for monitoring failures
- Implement redundant monitoring systems
- Regular security audits

## Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

### Development Setup

```bash
# Install development dependencies
npm install

# Run tests
npm test

# Lint code
npm run lint

# Validate configuration
npm run validate-config
```

## License

MIT License - see [LICENSE](../LICENSE) file for details.

## Support

- 📧 Email: support@ozak.dev
- 💬 Discord: [Ozak Community](https://discord.gg/ozak)
- 🐛 Issues: [GitHub Issues](https://github.com/ozak/proxy-infrastructure/issues)
- 📖 Docs: [Documentation](https://docs.ozak.dev)

---

*Built with ❤️ by the Ozak Team*