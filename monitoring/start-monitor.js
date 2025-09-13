#!/usr/bin/env node

/**
 * Ozak Proxy Infrastructure Event Monitor Startup Script
 * 
 * This script provides a convenient way to start the event monitoring system
 * with proper environment configuration and error handling.
 */

const fs = require('fs');
const path = require('path');
const ProxyEventMonitor = require('./event-monitor').default;

// Default configuration paths
const CONFIG_PATHS = [
    './monitoring-config.json',
    './monitoring/monitoring-config.json',
    './config/monitoring.json'
];

// Environment configuration
const ENV_CONFIG = {
    development: {
        rpcUrl: process.env.RPC_URL_DEV || 'http://localhost:8545',
        processHistorical: false,
        metricsInterval: 30000
    },
    staging: {
        rpcUrl: process.env.RPC_URL_STAGING || 'https://goerli.infura.io/v3/YOUR_KEY',
        processHistorical: true,
        metricsInterval: 60000
    },
    production: {
        rpcUrl: process.env.RPC_URL_PROD || 'https://mainnet.infura.io/v3/YOUR_KEY',
        processHistorical: false,
        metricsInterval: 60000
    }
};

/**
 * Load and validate configuration
 */
function loadConfiguration() {
    const environment = process.env.NODE_ENV || 'development';
    const configFile = process.argv[2];
    
    console.log(`🔧 Loading configuration for environment: ${environment}`);
    
    // Find configuration file
    let configPath = configFile;
    if (!configPath) {
        configPath = CONFIG_PATHS.find(path => fs.existsSync(path));
        if (!configPath) {
            throw new Error('Configuration file not found. Please provide a path or create monitoring-config.json');
        }
    }
    
    console.log(`📄 Using configuration file: ${configPath}`);
    
    // Load base configuration
    const baseConfig = JSON.parse(fs.readFileSync(configPath, 'utf8'));
    
    // Apply environment-specific overrides
    const envConfig = ENV_CONFIG[environment] || {};
    const config = { ...baseConfig, ...envConfig, environment };
    
    // Override with environment variables
    if (process.env.RPC_URL) {
        config.rpcUrl = process.env.RPC_URL;
    }
    
    if (process.env.SLACK_WEBHOOK_URL) {
        config.notifications.slack.enabled = true;
        config.notifications.slack.webhookUrl = process.env.SLACK_WEBHOOK_URL;
    }
    
    if (process.env.WEBHOOK_URL) {
        config.notifications.webhook.enabled = true;
        config.notifications.webhook.url = process.env.WEBHOOK_URL;
    }
    
    return config;
}

/**
 * Validate configuration
 */
function validateConfiguration(config) {
    console.log('✅ Validating configuration...');
    
    // Check required fields
    if (!config.rpcUrl) {
        throw new Error('RPC URL is required');
    }
    
    if (!config.contracts || Object.keys(config.contracts).length === 0) {
        throw new Error('At least one contract must be configured for monitoring');
    }
    
    // Validate contract configurations
    for (const [name, contractConfig] of Object.entries(config.contracts)) {
        if (!contractConfig.address) {
            throw new Error(`Contract ${name} is missing address`);
        }
        
        if (!contractConfig.abi) {
            throw new Error(`Contract ${name} is missing ABI path`);
        }
        
        // Check if ABI file exists
        const abiPath = path.resolve(contractConfig.abi);
        if (!fs.existsSync(abiPath)) {
            console.warn(`⚠️  ABI file not found for ${name}: ${abiPath}`);
        }
    }
    
    // Create persistence directory if needed
    if (config.persistence?.enabled) {
        const logDir = config.persistence.directory;
        if (!fs.existsSync(logDir)) {
            fs.mkdirSync(logDir, { recursive: true });
            console.log(`📁 Created log directory: ${logDir}`);
        }
    }
    
    console.log('✅ Configuration validation complete');
}

/**
 * Setup signal handlers for graceful shutdown
 */
function setupSignalHandlers(monitor) {
    const shutdown = () => {
        console.log('\n🛑 Received shutdown signal...');
        monitor.shutdown();
    };
    
    process.on('SIGINT', shutdown);
    process.on('SIGTERM', shutdown);
    
    // Handle uncaught exceptions
    process.on('uncaughtException', (error) => {
        console.error('❌ Uncaught exception:', error);
        monitor.shutdown();
    });
    
    process.on('unhandledRejection', (reason, promise) => {
        console.error('❌ Unhandled rejection at:', promise, 'reason:', reason);
    });
}

/**
 * Display startup banner
 */
function displayBanner() {
    console.log(`
╔══════════════════════════════════════════════════════════════╗
║                    Ozak Proxy Event Monitor                 ║
║                     v1.0.0 - Production Ready               ║
╠══════════════════════════════════════════════════════════════╣
║  Real-time monitoring for proxy infrastructure events       ║
║  - Upgrade tracking and validation                          ║
║  - Security event detection and alerting                    ║
║  - Automated incident response triggers                     ║
║  - Comprehensive audit logging                              ║
╚══════════════════════════════════════════════════════════════╝
`);
}

/**
 * Main startup function
 */
async function main() {
    try {
        displayBanner();
        
        // Load and validate configuration
        const config = loadConfiguration();
        validateConfiguration(config);
        
        // Create monitor instance
        console.log('🚀 Initializing event monitor...');
        const monitor = new ProxyEventMonitor(config);
        
        // Setup signal handlers
        setupSignalHandlers(monitor);
        
        // Start monitoring
        await monitor.startMonitoring();
        
        console.log('✅ Event monitor is running successfully');
        console.log('Press Ctrl+C to stop monitoring\n');
        
    } catch (error) {
        console.error('❌ Failed to start event monitor:', error.message);
        
        if (process.env.NODE_ENV === 'development') {
            console.error(error.stack);
        }
        
        process.exit(1);
    }
}

// Run if called directly
if (require.main === module) {
    main();
}

module.exports = { loadConfiguration, validateConfiguration };