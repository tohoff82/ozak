import { ethers } from 'ethers';
import { appendFileSync, existsSync, readFileSync, writeFileSync } from 'fs';
import { join } from 'path';

/**
 * Comprehensive Event Monitoring System for Ozak Proxy Infrastructure
 * 
 * This system monitors critical events across the proxy ecosystem and provides
 * real-time alerts for security incidents, operational issues, and system changes.
 * 
 * Features:
 * - Real-time event monitoring for multiple contract types
 * - Configurable alert thresholds and notification channels
 * - Historical event logging and analysis
 * - Automated incident response triggers
 * - Performance metrics tracking
 * - Integration with external monitoring services
 * 
 * @author Ozak Team
 */

class ProxyEventMonitor {
    constructor(config) {
        this.config = config;
        this.provider = new ethers.providers.JsonRpcProvider(config.rpcUrl);
        this.contracts = new Map();
        this.eventFilters = new Map();
        this.alertHistory = [];
        this.metrics = {
            eventsProcessed: 0,
            alertsSent: 0,
            uptime: Date.now(),
            lastError: null
        };
        
        this.initializeContracts();
        this.setupEventFilters();
        this.loadAlertHistory();
    }

    // ============ INITIALIZATION ============

    /**
     * Initialize contract instances from configuration
     */
    initializeContracts() {
        console.log('🔧 Initializing contract connections...');
        
        for (const [name, contractConfig] of Object.entries(this.config.contracts)) {
            try {
                const contract = new ethers.Contract(
                    contractConfig.address,
                    contractConfig.abi,
                    this.provider
                );
                
                this.contracts.set(name, {
                    contract,
                    config: contractConfig,
                    lastBlock: contractConfig.startBlock || 0
                });
                
                console.log(`✅ Connected to ${name} at ${contractConfig.address}`);
            } catch (error) {
                console.error(`❌ Failed to connect to ${name}:`, error.message);
            }
        }
    }

    /**
     * Setup event filters for all monitored contracts
     */
    setupEventFilters() {
        console.log('🔍 Setting up event filters...');
        
        // Proxy Admin Events
        this.addEventFilter('proxyAdmin', 'AdminChanged', this.handleAdminChanged.bind(this));
        this.addEventFilter('proxyAdmin', 'ImplementationAllowlistUpdated', this.handleAllowlistUpdated.bind(this));
        
        // Timelock Controller Events
        this.addEventFilter('timeLockController', 'CallScheduled', this.handleCallScheduled.bind(this));
        this.addEventFilter('timeLockController', 'CallExecuted', this.handleCallExecuted.bind(this));
        this.addEventFilter('timeLockController', 'Cancelled', this.handleCallCancelled.bind(this));
        this.addEventFilter('timeLockController', 'RoleGranted', this.handleRoleGranted.bind(this));
        this.addEventFilter('timeLockController', 'RoleRevoked', this.handleRoleRevoked.bind(this));
        
        // Proxy Events
        this.addEventFilter('transparentProxy', 'Upgraded', this.handleProxyUpgraded.bind(this));
        this.addEventFilter('transparentProxy', 'AdminChanged', this.handleProxyAdminChanged.bind(this));
        
        // Beacon Events
        this.addEventFilter('upgradeableBeacon', 'Upgraded', this.handleBeaconUpgraded.bind(this));
        this.addEventFilter('stagedBeacon', 'UpgradeStaged', this.handleUpgradeStaged.bind(this));
        this.addEventFilter('stagedBeacon', 'CanaryTestStarted', this.handleCanaryTestStarted.bind(this));
        this.addEventFilter('stagedBeacon', 'UpgradeExecuted', this.handleUpgradeExecuted.bind(this));
        this.addEventFilter('stagedBeacon', 'UpgradeRolledBack', this.handleUpgradeRolledBack.bind(this));
        
        // Pausable Beacon Events
        this.addEventFilter('pausableBeacon', 'Paused', this.handleEmergencyPause.bind(this));
        this.addEventFilter('pausableBeacon', 'Unpaused', this.handleEmergencyUnpause.bind(this));
        
        // Ownership Events
        this.addEventFilter('twoStepOwnable', 'OwnershipTransferStarted', this.handleOwnershipTransferStarted.bind(this));
        this.addEventFilter('twoStepOwnable', 'OwnershipTransferred', this.handleOwnershipTransferred.bind(this));
        
        console.log(`✅ Setup ${this.eventFilters.size} event filters`);
    }

    /**
     * Add event filter for a specific contract and event
     */
    addEventFilter(contractName, eventName, handler) {
        const contractData = this.contracts.get(contractName);
        if (!contractData) {
            console.warn(`⚠️  Contract ${contractName} not found for event ${eventName}`);
            return;
        }

        const key = `${contractName}.${eventName}`;
        this.eventFilters.set(key, {
            contract: contractData.contract,
            eventName,
            handler,
            config: contractData.config.events?.[eventName] || {}
        });
    }

    // ============ MONITORING CORE ============

    /**
     * Start monitoring all configured events
     */
    async startMonitoring() {
        console.log('🚀 Starting event monitoring...');
        
        try {
            // Setup listeners for real-time events
            this.setupRealtimeListeners();
            
            // Process historical events if configured
            if (this.config.processHistorical) {
                await this.processHistoricalEvents();
            }
            
            // Start metrics collection
            this.startMetricsCollection();
            
            console.log('✅ Event monitoring started successfully');
            
            // Setup graceful shutdown
            process.on('SIGINT', () => this.shutdown());
            process.on('SIGTERM', () => this.shutdown());
            
        } catch (error) {
            console.error('❌ Failed to start monitoring:', error);
            throw error;
        }
    }

    /**
     * Setup real-time event listeners
     */
    setupRealtimeListeners() {
        for (const [key, filter] of this.eventFilters) {
            const { contract, eventName, handler } = filter;
            
            contract.on(eventName, (...args) => {
                try {
                    const event = args[args.length - 1]; // Last argument is the event object
                    this.processEvent(key, event, args.slice(0, -1), handler);
                } catch (error) {
                    console.error(`❌ Error processing event ${key}:`, error);
                    this.metrics.lastError = error.message;
                }
            });
            
            console.log(`🔊 Listening for ${key} events`);
        }
    }

    /**
     * Process historical events from configured start blocks
     */
    async processHistoricalEvents() {
        console.log('📚 Processing historical events...');
        
        const currentBlock = await this.provider.getBlockNumber();
        
        for (const [contractName, contractData] of this.contracts) {
            const startBlock = contractData.lastBlock;
            if (startBlock >= currentBlock) continue;
            
            console.log(`📖 Processing ${contractName} events from block ${startBlock} to ${currentBlock}`);
            
            try {
                const events = await contractData.contract.queryFilter(
                    contractData.contract.filters,
                    startBlock,
                    currentBlock
                );
                
                for (const event of events) {
                    const key = `${contractName}.${event.event}`;
                    const filter = this.eventFilters.get(key);
                    
                    if (filter) {
                        this.processEvent(key, event, event.args, filter.handler, true);
                    }
                }
                
                // Update last processed block
                contractData.lastBlock = currentBlock;
                
            } catch (error) {
                console.error(`❌ Error processing historical events for ${contractName}:`, error);
            }
        }
    }

    /**
     * Process a single event
     */
    async processEvent(eventKey, event, args, handler, isHistorical = false) {
        this.metrics.eventsProcessed++;
        
        const eventData = {
            key: eventKey,
            contractAddress: event.address,
            blockNumber: event.blockNumber,
            transactionHash: event.transactionHash,
            timestamp: isHistorical ? null : Date.now(),
            args: args,
            isHistorical
        };

        // Log event
        if (!isHistorical) {
            console.log(`📡 Event received: ${eventKey} at block ${event.blockNumber}`);
        }

        // Save to database/file if configured
        this.saveEvent(eventData);

        // Call specific handler
        try {
            await handler(eventData);
        } catch (error) {
            console.error(`❌ Error in event handler for ${eventKey}:`, error);
        }
    }

    // ============ EVENT HANDLERS ============

    /**
     * Handle proxy admin changes
     */
    async handleAdminChanged(eventData) {
        const [previousAdmin, newAdmin] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'ADMIN_CHANGE',
            message: `Proxy admin changed from ${previousAdmin} to ${newAdmin}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle implementation allowlist updates
     */
    async handleAllowlistUpdated(eventData) {
        const [implementation, allowed] = eventData.args;
        
        const alert = {
            level: 'MEDIUM',
            type: 'ALLOWLIST_UPDATE',
            message: `Implementation ${implementation} ${allowed ? 'added to' : 'removed from'} allowlist`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle timelock call scheduling
     */
    async handleCallScheduled(eventData) {
        const [id, index, target, value, data, predecessor, delay] = eventData.args;
        
        const alert = {
            level: 'MEDIUM',
            type: 'TIMELOCK_SCHEDULED',
            message: `Timelock call scheduled: ${target} with delay ${delay}`,
            data: { ...eventData, callId: id, target, value: value.toString(), delay: delay.toString() },
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle timelock call execution
     */
    async handleCallExecuted(eventData) {
        const [id, index, target, value, data] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'TIMELOCK_EXECUTED',
            message: `Timelock call executed: ${target}`,
            data: { ...eventData, callId: id, target, value: value.toString() },
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle timelock call cancellation
     */
    async handleCallCancelled(eventData) {
        const [id] = eventData.args;
        
        const alert = {
            level: 'MEDIUM',
            type: 'TIMELOCK_CANCELLED',
            message: `Timelock call cancelled: ${id}`,
            data: { ...eventData, callId: id },
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle role grants
     */
    async handleRoleGranted(eventData) {
        const [role, account, sender] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'ROLE_GRANTED',
            message: `Role ${role} granted to ${account} by ${sender}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle role revocations
     */
    async handleRoleRevoked(eventData) {
        const [role, account, sender] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'ROLE_REVOKED',
            message: `Role ${role} revoked from ${account} by ${sender}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle proxy upgrades
     */
    async handleProxyUpgraded(eventData) {
        const [implementation] = eventData.args;
        
        // Check if implementation is in allowlist
        const isAllowed = await this.checkImplementationAllowlist(implementation);
        
        const alert = {
            level: isAllowed ? 'HIGH' : 'CRITICAL',
            type: 'PROXY_UPGRADED',
            message: `Proxy upgraded to ${implementation}${!isAllowed ? ' (NOT IN ALLOWLIST)' : ''}`,
            data: { ...eventData, implementation, isAllowed },
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle proxy admin changes
     */
    async handleProxyAdminChanged(eventData) {
        const [previousAdmin, newAdmin] = eventData.args;
        
        const alert = {
            level: 'CRITICAL',
            type: 'PROXY_ADMIN_CHANGED',
            message: `Proxy admin changed from ${previousAdmin} to ${newAdmin}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle beacon upgrades
     */
    async handleBeaconUpgraded(eventData) {
        const [implementation] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'BEACON_UPGRADED',
            message: `Beacon upgraded to ${implementation}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle staged upgrades
     */
    async handleUpgradeStaged(eventData) {
        const [implementation, version] = eventData.args;
        
        const alert = {
            level: 'MEDIUM',
            type: 'UPGRADE_STAGED',
            message: `Upgrade staged: ${implementation} (${version})`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle canary test starts
     */
    async handleCanaryTestStarted(eventData) {
        const [implementation, duration] = eventData.args;
        
        const alert = {
            level: 'MEDIUM',
            type: 'CANARY_TEST_STARTED',
            message: `Canary test started for ${implementation}, duration: ${duration}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle upgrade executions
     */
    async handleUpgradeExecuted(eventData) {
        const [implementation] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'UPGRADE_EXECUTED',
            message: `Staged upgrade executed: ${implementation}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle upgrade rollbacks
     */
    async handleUpgradeRolledBack(eventData) {
        const [implementation, reason] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'UPGRADE_ROLLED_BACK',
            message: `Upgrade rolled back: ${implementation}, reason: ${reason}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle emergency pauses
     */
    async handleEmergencyPause(eventData) {
        const alert = {
            level: 'CRITICAL',
            type: 'EMERGENCY_PAUSE',
            message: 'EMERGENCY PAUSE ACTIVATED',
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
        
        // Trigger immediate incident response
        await this.triggerIncidentResponse('EMERGENCY_PAUSE', eventData);
    }

    /**
     * Handle emergency unpauses
     */
    async handleEmergencyUnpause(eventData) {
        const alert = {
            level: 'HIGH',
            type: 'EMERGENCY_UNPAUSE',
            message: 'Emergency pause deactivated',
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle ownership transfer starts
     */
    async handleOwnershipTransferStarted(eventData) {
        const [previousOwner, newOwner] = eventData.args;
        
        const alert = {
            level: 'HIGH',
            type: 'OWNERSHIP_TRANSFER_STARTED',
            message: `Ownership transfer started: ${previousOwner} → ${newOwner}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    /**
     * Handle ownership transfers
     */
    async handleOwnershipTransferred(eventData) {
        const [previousOwner, newOwner] = eventData.args;
        
        const alert = {
            level: 'CRITICAL',
            type: 'OWNERSHIP_TRANSFERRED',
            message: `Ownership transferred: ${previousOwner} → ${newOwner}`,
            data: eventData,
            timestamp: Date.now()
        };

        await this.sendAlert(alert);
    }

    // ============ ALERT SYSTEM ============

    /**
     * Send alert through configured channels
     */
    async sendAlert(alert) {
        this.metrics.alertsSent++;
        this.alertHistory.push(alert);
        
        // Limit alert history size
        if (this.alertHistory.length > this.config.maxAlertHistory) {
            this.alertHistory = this.alertHistory.slice(-this.config.maxAlertHistory);
        }

        console.log(`🚨 ${alert.level} ALERT: ${alert.message}`);

        // Send to configured channels
        const promises = [];
        
        if (this.config.notifications.console) {
            promises.push(this.sendConsoleAlert(alert));
        }
        
        if (this.config.notifications.webhook) {
            promises.push(this.sendWebhookAlert(alert));
        }
        
        if (this.config.notifications.email) {
            promises.push(this.sendEmailAlert(alert));
        }
        
        if (this.config.notifications.slack) {
            promises.push(this.sendSlackAlert(alert));
        }

        await Promise.allSettled(promises);
        
        // Save alert to file
        this.saveAlert(alert);
    }

    /**
     * Send console alert
     */
    async sendConsoleAlert(alert) {
        const emoji = this.getAlertEmoji(alert.level);
        const timestamp = new Date().toISOString();
        
        console.log(`\n${emoji} [${timestamp}] ${alert.level} ALERT`);
        console.log(`📋 Type: ${alert.type}`);
        console.log(`💬 Message: ${alert.message}`);
        console.log(`🔗 Transaction: ${alert.data.transactionHash}`);
        console.log(`📦 Block: ${alert.data.blockNumber}\n`);
    }

    /**
     * Send webhook alert
     */
    async sendWebhookAlert(alert) {
        if (!this.config.notifications.webhook.url) return;

        try {
            const response = await fetch(this.config.notifications.webhook.url, {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({
                    ...alert,
                    source: 'Ozak Proxy Monitor',
                    environment: this.config.environment
                })
            });

            if (!response.ok) {
                throw new Error(`Webhook failed: ${response.status}`);
            }
        } catch (error) {
            console.error('❌ Webhook alert failed:', error.message);
        }
    }

    /**
     * Send Slack alert
     */
    async sendSlackAlert(alert) {
        if (!this.config.notifications.slack.webhookUrl) return;

        const color = this.getSlackColor(alert.level);
        const emoji = this.getAlertEmoji(alert.level);

        const payload = {
            attachments: [{
                color: color,
                title: `${emoji} ${alert.level} Alert: ${alert.type}`,
                text: alert.message,
                fields: [
                    {
                        title: 'Transaction',
                        value: alert.data.transactionHash,
                        short: true
                    },
                    {
                        title: 'Block',
                        value: alert.data.blockNumber.toString(),
                        short: true
                    },
                    {
                        title: 'Contract',
                        value: alert.data.contractAddress,
                        short: false
                    }
                ],
                ts: Math.floor(alert.timestamp / 1000)
            }]
        };

        try {
            const response = await fetch(this.config.notifications.slack.webhookUrl, {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify(payload)
            });

            if (!response.ok) {
                throw new Error(`Slack webhook failed: ${response.status}`);
            }
        } catch (error) {
            console.error('❌ Slack alert failed:', error.message);
        }
    }

    // ============ UTILITY FUNCTIONS ============

    /**
     * Get emoji for alert level
     */
    getAlertEmoji(level) {
        const emojis = {
            'LOW': '🟢',
            'MEDIUM': '🟡',
            'HIGH': '🟠',
            'CRITICAL': '🔴'
        };
        return emojis[level] || '⚪';
    }

    /**
     * Get Slack color for alert level
     */
    getSlackColor(level) {
        const colors = {
            'LOW': 'good',
            'MEDIUM': 'warning',
            'HIGH': 'danger',
            'CRITICAL': 'danger'
        };
        return colors[level] || '#808080';
    }

    /**
     * Check if implementation is in allowlist
     */
    async checkImplementationAllowlist(implementation) {
        try {
            const proxyAdmin = this.contracts.get('proxyAdmin');
            if (!proxyAdmin) return false;
            
            return await proxyAdmin.contract.isImplementationAllowed(implementation);
        } catch (error) {
            console.error('❌ Error checking allowlist:', error.message);
            return false;
        }
    }

    /**
     * Trigger incident response procedures
     */
    async triggerIncidentResponse(type, eventData) {
        console.log(`🚨 TRIGGERING INCIDENT RESPONSE FOR: ${type}`);
        
        // Execute configured incident response actions
        if (this.config.incidentResponse?.enabled) {
            // Could trigger automated responses like:
            // - Notification to on-call team
            // - Automated pause of operations
            // - Snapshot of current state
            // - Integration with incident management system
        }
    }

    /**
     * Save event to persistent storage
     */
    saveEvent(eventData) {
        if (!this.config.persistence?.enabled) return;

        const logFile = join(this.config.persistence.directory, 'events.jsonl');
        const logEntry = JSON.stringify(eventData) + '\n';
        
        appendFileSync(logFile, logEntry);
    }

    /**
     * Save alert to persistent storage
     */
    saveAlert(alert) {
        if (!this.config.persistence?.enabled) return;

        const alertFile = join(this.config.persistence.directory, 'alerts.jsonl');
        const alertEntry = JSON.stringify(alert) + '\n';
        
        appendFileSync(alertFile, alertEntry);
    }

    /**
     * Load alert history from persistent storage
     */
    loadAlertHistory() {
        if (!this.config.persistence?.enabled) return;

        try {
            const alertFile = join(this.config.persistence.directory, 'alerts.jsonl');
            if (existsSync(alertFile)) {
                const content = readFileSync(alertFile, 'utf8');
                const lines = content.trim().split('\n').filter(line => line);
                this.alertHistory = lines.slice(-this.config.maxAlertHistory).map(line => JSON.parse(line));
            }
        } catch (error) {
            console.error('❌ Error loading alert history:', error.message);
        }
    }

    /**
     * Start metrics collection
     */
    startMetricsCollection() {
        setInterval(() => {
            const uptime = Date.now() - this.metrics.uptime;
            console.log(`📊 Metrics - Events: ${this.metrics.eventsProcessed}, Alerts: ${this.metrics.alertsSent}, Uptime: ${Math.floor(uptime / 1000)}s`);
        }, this.config.metricsInterval || 60000);
    }

    /**
     * Get current metrics
     */
    getMetrics() {
        return {
            ...this.metrics,
            uptime: Date.now() - this.metrics.uptime,
            alertHistory: this.alertHistory.length
        };
    }

    /**
     * Graceful shutdown
     */
    async shutdown() {
        console.log('🛑 Shutting down event monitor...');
        
        // Remove all listeners
        for (const [contractName, contractData] of this.contracts) {
            contractData.contract.removeAllListeners();
        }
        
        // Save final state
        if (this.config.persistence?.enabled) {
            const stateFile = join(this.config.persistence.directory, 'monitor-state.json');
            const state = {
                metrics: this.getMetrics(),
                lastBlocks: Object.fromEntries(
                    Array.from(this.contracts.entries()).map(([name, data]) => [name, data.lastBlock])
                ),
                shutdownTime: Date.now()
            };
            writeFileSync(stateFile, JSON.stringify(state, null, 2));
        }
        
        console.log('✅ Event monitor shutdown complete');
        process.exit(0);
    }
}

// Export the monitor class
export default ProxyEventMonitor;

// CLI usage
if (require.main === module) {
    const configPath = process.argv[2] || './monitoring-config.json';
    
    try {
        const config = JSON.parse(readFileSync(configPath, 'utf8'));
        const monitor = new ProxyEventMonitor(config);
        monitor.startMonitoring();
    } catch (error) {
        console.error('❌ Failed to start monitor:', error.message);
        process.exit(1);
    }
}