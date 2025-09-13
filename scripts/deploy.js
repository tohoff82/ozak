import { ethers, upgrades } from 'hardhat';
import { writeFileSync, existsSync, readFileSync, mkdirSync } from 'fs';
import { join } from 'path';

/**
 * Comprehensive Deployment Script for Ozak Proxy Infrastructure
 * 
 * This script provides a complete deployment pipeline with:
 * - Pre-deployment validation
 * - Sequential contract deployment
 * - Configuration and verification
 * - Post-deployment testing
 * - Rollback procedures
 * - State persistence
 * 
 * @author Ozak Team
 */

class OzakDeploymentManager {
    constructor(network, config) {
        this.network = network;
        this.config = config;
        this.deploymentState = {
            network,
            timestamp: Date.now(),
            contracts: {},
            transactions: [],
            errors: [],
            completed: false
        };
        this.loadExistingState();
    }

    // ============ MAIN DEPLOYMENT FLOW ============

    /**
     * Execute complete deployment pipeline
     */
    async deploy() {
        console.log(`🚀 Starting Ozak Proxy Infrastructure deployment on ${this.network}`);
        
        try {
            // Pre-deployment validation
            await this.validateEnvironment();
            await this.validateConfiguration();
            
            // Core infrastructure deployment
            await this.deployTimelockController();
            await this.deployProxyAdmin();
            await this.deployTimelockProxyAdmin();
            
            // Beacon infrastructure
            await this.deployUpgradeableBeacon();
            await this.deployStagedUpgradeableBeacon();
            await this.deployPausableBeacon();
            
            // Security utilities
            await this.deploySecurityContracts();
            
            // Configuration and verification
            await this.configureContracts();
            await this.verifyDeployment();
            
            // Post-deployment setup
            await this.setupMonitoring();
            await this.runPostDeploymentTests();
            
            this.deploymentState.completed = true;
            this.saveDeploymentState();
            
            console.log('✅ Deployment completed successfully!');
            this.printDeploymentSummary();
            
        } catch (error) {
            console.error('❌ Deployment failed:', error.message);
            this.deploymentState.errors.push({
                timestamp: Date.now(),
                error: error.message,
                stack: error.stack
            });
            this.saveDeploymentState();
            
            // Attempt rollback if requested
            if (this.config.autoRollback) {
                await this.rollback();
            }
            
            throw error;
        }
    }

    // ============ PRE-DEPLOYMENT VALIDATION ============

    /**
     * Validate deployment environment
     */
    async validateEnvironment() {
        console.log('🔍 Validating deployment environment...');
        
        const [deployer] = await ethers.getSigners();
        console.log(`📋 Deployer address: ${deployer.address}`);
        
        // Check balance
        const balance = await deployer.getBalance();
        const minBalance = ethers.utils.parseEther(this.config.minDeployerBalance || '0.1');
        
        if (balance.lt(minBalance)) {
            throw new Error(`Insufficient balance: ${ethers.utils.formatEther(balance)} ETH`);
        }
        
        console.log(`💰 Deployer balance: ${ethers.utils.formatEther(balance)} ETH`);
        
        // Check network
        const networkId = await deployer.getChainId();
        console.log(`🌐 Network ID: ${networkId}`);
        
        if (this.config.expectedNetworkId && networkId !== this.config.expectedNetworkId) {
            throw new Error(`Network mismatch: expected ${this.config.expectedNetworkId}, got ${networkId}`);
        }
        
        // Check gas price
        const gasPrice = await ethers.provider.getGasPrice();
        console.log(`⛽ Current gas price: ${ethers.utils.formatUnits(gasPrice, 'gwei')} gwei`);
        
        if (this.config.maxGasPrice) {
            const maxGasPrice = ethers.utils.parseUnits(this.config.maxGasPrice.toString(), 'gwei');
            if (gasPrice.gt(maxGasPrice)) {
                throw new Error(`Gas price too high: ${ethers.utils.formatUnits(gasPrice, 'gwei')} gwei`);
            }
        }
        
        console.log('✅ Environment validation complete');
    }

    /**
     * Validate deployment configuration
     */
    async validateConfiguration() {
        console.log('🔍 Validating deployment configuration...');
        
        // Check required parameters
        const required = ['timelockDelay', 'emergencyRole', 'adminRole'];
        for (const param of required) {
            if (!this.config[param]) {
                throw new Error(`Missing required configuration: ${param}`);
            }
        }
        
        // Validate addresses
        if (this.config.multiSigAdmin) {
            if (!ethers.utils.isAddress(this.config.multiSigAdmin)) {
                throw new Error(`Invalid multisig admin address: ${this.config.multiSigAdmin}`);
            }
        }
        
        // Validate timelock delay
        const minDelay = 24 * 60 * 60; // 24 hours
        if (this.config.timelockDelay < minDelay && this.network === 'mainnet') {
            throw new Error(`Timelock delay too short for mainnet: ${this.config.timelockDelay}s`);
        }
        
        console.log('✅ Configuration validation complete');
    }

    // ============ CONTRACT DEPLOYMENT ============

    /**
     * Deploy TimelockController
     */
    async deployTimelockController() {
        console.log('📜 Deploying TimelockController...');
        
        if (this.deploymentState.contracts.TimelockController) {
            console.log('⏭️  TimelockController already deployed, skipping...');
            return;
        }

        const TimelockController = await ethers.getContractFactory('TimelockController');
        
        const proposers = this.config.proposers || [];
        const executors = this.config.executors || [];
        const admin = this.config.timelockAdmin || ethers.constants.AddressZero;
        
        const timelock = await TimelockController.deploy(
            this.config.timelockDelay,
            proposers,
            executors,
            admin
        );
        
        await timelock.deployed();
        await this.waitForConfirmations(timelock.deployTransaction);
        
        this.deploymentState.contracts.TimelockController = {
            address: timelock.address,
            txHash: timelock.deployTransaction.hash,
            blockNumber: timelock.deployTransaction.blockNumber
        };
        
        console.log(`✅ TimelockController deployed at: ${timelock.address}`);
        this.saveDeploymentState();
    }

    /**
     * Deploy ProxyAdmin
     */
    async deployProxyAdmin() {
        console.log('📜 Deploying ProxyAdmin...');
        
        if (this.deploymentState.contracts.ProxyAdmin) {
            console.log('⏭️  ProxyAdmin already deployed, skipping...');
            return;
        }

        const ProxyAdmin = await ethers.getContractFactory('ProxyAdmin');
        const proxyAdmin = await ProxyAdmin.deploy();
        
        await proxyAdmin.deployed();
        await this.waitForConfirmations(proxyAdmin.deployTransaction);
        
        this.deploymentState.contracts.ProxyAdmin = {
            address: proxyAdmin.address,
            txHash: proxyAdmin.deployTransaction.hash,
            blockNumber: proxyAdmin.deployTransaction.blockNumber
        };
        
        console.log(`✅ ProxyAdmin deployed at: ${proxyAdmin.address}`);
        this.saveDeploymentState();
    }

    /**
     * Deploy TimelockProxyAdmin
     */
    async deployTimelockProxyAdmin() {
        console.log('📜 Deploying TimelockProxyAdmin...');
        
        if (this.deploymentState.contracts.TimelockProxyAdmin) {
            console.log('⏭️  TimelockProxyAdmin already deployed, skipping...');
            return;
        }

        const TimelockProxyAdmin = await ethers.getContractFactory('TimelockProxyAdmin');
        const timelockAddress = this.deploymentState.contracts.TimelockController.address;
        
        const timelockProxyAdmin = await TimelockProxyAdmin.deploy(timelockAddress);
        
        await timelockProxyAdmin.deployed();
        await this.waitForConfirmations(timelockProxyAdmin.deployTransaction);
        
        this.deploymentState.contracts.TimelockProxyAdmin = {
            address: timelockProxyAdmin.address,
            txHash: timelockProxyAdmin.deployTransaction.hash,
            blockNumber: timelockProxyAdmin.deployTransaction.blockNumber
        };
        
        console.log(`✅ TimelockProxyAdmin deployed at: ${timelockProxyAdmin.address}`);
        this.saveDeploymentState();
    }

    /**
     * Deploy UpgradeableBeacon
     */
    async deployUpgradeableBeacon() {
        console.log('📜 Deploying UpgradeableBeacon...');
        
        if (this.deploymentState.contracts.UpgradeableBeacon) {
            console.log('⏭️  UpgradeableBeacon already deployed, skipping...');
            return;
        }

        // Deploy a dummy implementation for initial beacon setup
        const DummyImplementation = await ethers.getContractFactory('DummyImplementation');
        const dummyImpl = await DummyImplementation.deploy();
        await dummyImpl.deployed();
        
        const UpgradeableBeacon = await ethers.getContractFactory('UpgradeableBeacon');
        const beacon = await UpgradeableBeacon.deploy(dummyImpl.address);
        
        await beacon.deployed();
        await this.waitForConfirmations(beacon.deployTransaction);
        
        this.deploymentState.contracts.UpgradeableBeacon = {
            address: beacon.address,
            txHash: beacon.deployTransaction.hash,
            blockNumber: beacon.deployTransaction.blockNumber,
            initialImplementation: dummyImpl.address
        };
        
        console.log(`✅ UpgradeableBeacon deployed at: ${beacon.address}`);
        this.saveDeploymentState();
    }

    /**
     * Deploy StagedUpgradeableBeacon
     */
    async deployStagedUpgradeableBeacon() {
        console.log('📜 Deploying StagedUpgradeableBeacon...');
        
        if (this.deploymentState.contracts.StagedUpgradeableBeacon) {
            console.log('⏭️  StagedUpgradeableBeacon already deployed, skipping...');
            return;
        }

        const StagedUpgradeableBeacon = await ethers.getContractFactory('StagedUpgradeableBeacon');
        const initialImpl = this.deploymentState.contracts.UpgradeableBeacon.initialImplementation;
        
        const stagedBeacon = await StagedUpgradeableBeacon.deploy(initialImpl);
        
        await stagedBeacon.deployed();
        await this.waitForConfirmations(stagedBeacon.deployTransaction);
        
        this.deploymentState.contracts.StagedUpgradeableBeacon = {
            address: stagedBeacon.address,
            txHash: stagedBeacon.deployTransaction.hash,
            blockNumber: stagedBeacon.deployTransaction.blockNumber
        };
        
        console.log(`✅ StagedUpgradeableBeacon deployed at: ${stagedBeacon.address}`);
        this.saveDeploymentState();
    }

    /**
     * Deploy PausableBeacon
     */
    async deployPausableBeacon() {
        console.log('📜 Deploying PausableBeacon...');
        
        if (this.deploymentState.contracts.PausableBeacon) {
            console.log('⏭️  PausableBeacon already deployed, skipping...');
            return;
        }

        const PausableBeacon = await ethers.getContractFactory('PausableBeacon');
        const initialImpl = this.deploymentState.contracts.UpgradeableBeacon.initialImplementation;
        
        const pausableBeacon = await PausableBeacon.deploy(initialImpl);
        
        await pausableBeacon.deployed();
        await this.waitForConfirmations(pausableBeacon.deployTransaction);
        
        this.deploymentState.contracts.PausableBeacon = {
            address: pausableBeacon.address,
            txHash: pausableBeacon.deployTransaction.hash,
            blockNumber: pausableBeacon.deployTransaction.blockNumber
        };
        
        console.log(`✅ PausableBeacon deployed at: ${pausableBeacon.address}`);
        this.saveDeploymentState();
    }

    /**
     * Deploy security utility contracts
     */
    async deploySecurityContracts() {
        console.log('📜 Deploying security contracts...');
        
        // Deploy TwoStepOwnable
        if (!this.deploymentState.contracts.TwoStepOwnable) {
            const TwoStepOwnable = await ethers.getContractFactory('TwoStepOwnable');
            const twoStepOwnable = await TwoStepOwnable.deploy();
            await twoStepOwnable.deployed();
            
            this.deploymentState.contracts.TwoStepOwnable = {
                address: twoStepOwnable.address,
                txHash: twoStepOwnable.deployTransaction.hash
            };
            
            console.log(`✅ TwoStepOwnable deployed at: ${twoStepOwnable.address}`);
        }
        
        // Deploy InitializationGuard
        if (!this.deploymentState.contracts.InitializationGuard) {
            const InitializationGuard = await ethers.getContractFactory('InitializationGuard');
            const initGuard = await InitializationGuard.deploy();
            await initGuard.deployed();
            
            this.deploymentState.contracts.InitializationGuard = {
                address: initGuard.address,
                txHash: initGuard.deployTransaction.hash
            };
            
            console.log(`✅ InitializationGuard deployed at: ${initGuard.address}`);
        }
        
        this.saveDeploymentState();
    }

    // ============ CONFIGURATION ============

    /**
     * Configure deployed contracts
     */
    async configureContracts() {
        console.log('⚙️ Configuring contracts...');
        
        await this.configureTimelockRoles();
        await this.configureProxyAdmins();
        await this.configureBeaconPermissions();
        await this.transferOwnership();
        
        console.log('✅ Contract configuration complete');
    }

    /**
     * Configure timelock roles
     */
    async configureTimelockRoles() {
        console.log('👥 Configuring timelock roles...');
        
        const TimelockController = await ethers.getContractFactory('TimelockController');
        const timelock = TimelockController.attach(this.deploymentState.contracts.TimelockController.address);
        
        const PROPOSER_ROLE = await timelock.PROPOSER_ROLE();
        const EXECUTOR_ROLE = await timelock.EXECUTOR_ROLE();
        const TIMELOCK_ADMIN_ROLE = await timelock.TIMELOCK_ADMIN_ROLE();
        
        // Grant roles to configured addresses
        if (this.config.additionalProposers) {
            for (const proposer of this.config.additionalProposers) {
                await timelock.grantRole(PROPOSER_ROLE, proposer);
                console.log(`✅ Granted PROPOSER_ROLE to ${proposer}`);
            }
        }
        
        if (this.config.additionalExecutors) {
            for (const executor of this.config.additionalExecutors) {
                await timelock.grantRole(EXECUTOR_ROLE, executor);
                console.log(`✅ Granted EXECUTOR_ROLE to ${executor}`);
            }
        }
        
        // Grant TimelockProxyAdmin the EXECUTOR_ROLE
        const timelockProxyAdminAddress = this.deploymentState.contracts.TimelockProxyAdmin.address;
        await timelock.grantRole(EXECUTOR_ROLE, timelockProxyAdminAddress);
        console.log(`✅ Granted EXECUTOR_ROLE to TimelockProxyAdmin`);
    }

    /**
     * Configure proxy admins
     */
    async configureProxyAdmins() {
        console.log('🔧 Configuring proxy admins...');
        
        // Transfer ProxyAdmin ownership to TimelockProxyAdmin
        const ProxyAdmin = await ethers.getContractFactory('ProxyAdmin');
        const proxyAdmin = ProxyAdmin.attach(this.deploymentState.contracts.ProxyAdmin.address);
        
        const timelockProxyAdminAddress = this.deploymentState.contracts.TimelockProxyAdmin.address;
        await proxyAdmin.transferOwnership(timelockProxyAdminAddress);
        
        console.log(`✅ Transferred ProxyAdmin ownership to TimelockProxyAdmin`);
    }

    /**
     * Configure beacon permissions
     */
    async configureBeaconPermissions() {
        console.log('🔧 Configuring beacon permissions...');
        
        const contracts = ['StagedUpgradeableBeacon', 'PausableBeacon'];
        const timelockAddress = this.deploymentState.contracts.TimelockController.address;
        
        for (const contractName of contracts) {
            if (this.deploymentState.contracts[contractName]) {
                const Contract = await ethers.getContractFactory(contractName);
                const contract = Contract.attach(this.deploymentState.contracts[contractName].address);
                
                await contract.transferOwnership(timelockAddress);
                console.log(`✅ Transferred ${contractName} ownership to Timelock`);
            }
        }
    }

    /**
     * Transfer ownership to multisig if configured
     */
    async transferOwnership() {
        if (!this.config.multiSigAdmin) {
            console.log('⏭️  No multisig configured, skipping ownership transfer');
            return;
        }

        console.log('👥 Transferring ownership to multisig...');
        
        // Transfer timelock admin to multisig
        const TimelockController = await ethers.getContractFactory('TimelockController');
        const timelock = TimelockController.attach(this.deploymentState.contracts.TimelockController.address);
        
        const TIMELOCK_ADMIN_ROLE = await timelock.TIMELOCK_ADMIN_ROLE();
        const [deployer] = await ethers.getSigners();
        
        // Grant admin role to multisig
        await timelock.grantRole(TIMELOCK_ADMIN_ROLE, this.config.multiSigAdmin);
        console.log(`✅ Granted TIMELOCK_ADMIN_ROLE to multisig: ${this.config.multiSigAdmin}`);
        
        // Revoke admin role from deployer
        await timelock.revokeRole(TIMELOCK_ADMIN_ROLE, deployer.address);
        console.log(`✅ Revoked TIMELOCK_ADMIN_ROLE from deployer: ${deployer.address}`);
    }

    // ============ VERIFICATION ============

    /**
     * Verify deployment integrity
     */
    async verifyDeployment() {
        console.log('🔍 Verifying deployment...');
        
        await this.verifyContractDeployments();
        await this.verifyConfiguration();
        await this.verifyPermissions();
        
        console.log('✅ Deployment verification complete');
    }

    /**
     * Verify all contracts are deployed correctly
     */
    async verifyContractDeployments() {
        console.log('📋 Verifying contract deployments...');
        
        for (const [name, deployment] of Object.entries(this.deploymentState.contracts)) {
            const code = await ethers.provider.getCode(deployment.address);
            if (code === '0x') {
                throw new Error(`Contract ${name} has no code at ${deployment.address}`);
            }
            console.log(`✅ ${name} verified at ${deployment.address}`);
        }
    }

    /**
     * Verify contract configuration
     */
    async verifyConfiguration() {
        console.log('⚙️ Verifying configuration...');
        
        // Verify timelock delay
        const TimelockController = await ethers.getContractFactory('TimelockController');
        const timelock = TimelockController.attach(this.deploymentState.contracts.TimelockController.address);
        
        const actualDelay = await timelock.getMinDelay();
        if (actualDelay.toNumber() !== this.config.timelockDelay) {
            throw new Error(`Timelock delay mismatch: expected ${this.config.timelockDelay}, got ${actualDelay}`);
        }
        
        console.log(`✅ Timelock delay verified: ${actualDelay} seconds`);
    }

    /**
     * Verify permissions are set correctly
     */
    async verifyPermissions() {
        console.log('🔐 Verifying permissions...');
        
        const TimelockController = await ethers.getContractFactory('TimelockController');
        const timelock = TimelockController.attach(this.deploymentState.contracts.TimelockController.address);
        
        const EXECUTOR_ROLE = await timelock.EXECUTOR_ROLE();
        const timelockProxyAdminAddress = this.deploymentState.contracts.TimelockProxyAdmin.address;
        
        const hasExecutorRole = await timelock.hasRole(EXECUTOR_ROLE, timelockProxyAdminAddress);
        if (!hasExecutorRole) {
            throw new Error('TimelockProxyAdmin does not have EXECUTOR_ROLE');
        }
        
        console.log('✅ Permissions verified');
    }

    // ============ POST-DEPLOYMENT ============

    /**
     * Setup monitoring for deployed contracts
     */
    async setupMonitoring() {
        console.log('📊 Setting up monitoring...');
        
        const monitoringConfig = {
            environment: this.network,
            contracts: {}
        };
        
        // Add deployed contracts to monitoring config
        for (const [name, deployment] of Object.entries(this.deploymentState.contracts)) {
            monitoringConfig.contracts[name.toLowerCase()] = {
                address: deployment.address,
                startBlock: deployment.blockNumber || 0
            };
        }
        
        // Save monitoring configuration
        const monitoringPath = join(__dirname, '../monitoring/deployment-config.json');
        writeFileSync(monitoringPath, JSON.stringify(monitoringConfig, null, 2));
        
        console.log(`✅ Monitoring configuration saved to ${monitoringPath}`);
    }

    /**
     * Run post-deployment tests
     */
    async runPostDeploymentTests() {
        console.log('🧪 Running post-deployment tests...');
        
        // Basic smoke tests
        await this.testTimelockFunctionality();
        await this.testProxyAdminFunctionality();
        await this.testBeaconFunctionality();
        
        console.log('✅ Post-deployment tests passed');
    }

    /**
     * Test timelock functionality
     */
    async testTimelockFunctionality() {
        console.log('🕐 Testing timelock functionality...');
        
        const TimelockController = await ethers.getContractFactory('TimelockController');
        const timelock = TimelockController.attach(this.deploymentState.contracts.TimelockController.address);
        
        // Test getting minimum delay
        const minDelay = await timelock.getMinDelay();
        console.log(`✅ Timelock minimum delay: ${minDelay} seconds`);
        
        // Test role checking
        const PROPOSER_ROLE = await timelock.PROPOSER_ROLE();
        const [deployer] = await ethers.getSigners();
        const hasProposerRole = await timelock.hasRole(PROPOSER_ROLE, deployer.address);
        
        if (hasProposerRole) {
            console.log('✅ Deployer has PROPOSER_ROLE');
        }
    }

    /**
     * Test proxy admin functionality
     */
    async testProxyAdminFunctionality() {
        console.log('🔧 Testing proxy admin functionality...');
        
        const ProxyAdmin = await ethers.getContractFactory('ProxyAdmin');
        const proxyAdmin = ProxyAdmin.attach(this.deploymentState.contracts.ProxyAdmin.address);
        
        // Test owner
        const owner = await proxyAdmin.owner();
        const expectedOwner = this.deploymentState.contracts.TimelockProxyAdmin.address;
        
        if (owner === expectedOwner) {
            console.log('✅ ProxyAdmin ownership correctly transferred');
        } else {
            throw new Error(`ProxyAdmin owner mismatch: expected ${expectedOwner}, got ${owner}`);
        }
    }

    /**
     * Test beacon functionality
     */
    async testBeaconFunctionality() {
        console.log('🔥 Testing beacon functionality...');
        
        const UpgradeableBeacon = await ethers.getContractFactory('UpgradeableBeacon');
        const beacon = UpgradeableBeacon.attach(this.deploymentState.contracts.UpgradeableBeacon.address);
        
        // Test implementation
        const implementation = await beacon.implementation();
        const expectedImpl = this.deploymentState.contracts.UpgradeableBeacon.initialImplementation;
        
        if (implementation === expectedImpl) {
            console.log('✅ Beacon implementation correctly set');
        } else {
            throw new Error(`Beacon implementation mismatch: expected ${expectedImpl}, got ${implementation}`);
        }
    }

    // ============ UTILITY FUNCTIONS ============

    /**
     * Wait for transaction confirmations
     */
    async waitForConfirmations(tx, confirmations = 2) {
        if (this.network === 'hardhat' || this.network === 'localhost') {
            return; // Skip confirmations for local networks
        }
        
        console.log(`⏳ Waiting for ${confirmations} confirmations...`);
        await tx.wait(confirmations);
    }

    /**
     * Load existing deployment state
     */
    loadExistingState() {
        const stateFile = join(__dirname, `../deployments/${this.network}-deployment.json`);
        
        if (existsSync(stateFile)) {
            const existingState = JSON.parse(readFileSync(stateFile, 'utf8'));
            this.deploymentState = { ...this.deploymentState, ...existingState };
            console.log(`📂 Loaded existing deployment state for ${this.network}`);
        }
    }

    /**
     * Save deployment state
     */
    saveDeploymentState() {
        const deploymentDir = join(__dirname, '../deployments');
        if (!existsSync(deploymentDir)) {
            mkdirSync(deploymentDir, { recursive: true });
        }
        
        const stateFile = join(deploymentDir, `${this.network}-deployment.json`);
        writeFileSync(stateFile, JSON.stringify(this.deploymentState, null, 2));
    }

    /**
     * Print deployment summary
     */
    printDeploymentSummary() {
        console.log('\n🎉 DEPLOYMENT SUMMARY');
        console.log('═'.repeat(50));
        console.log(`Network: ${this.network}`);
        console.log(`Timestamp: ${new Date(this.deploymentState.timestamp).toISOString()}`);
        console.log('\nDeployed Contracts:');
        
        for (const [name, deployment] of Object.entries(this.deploymentState.contracts)) {
            console.log(`📋 ${name}: ${deployment.address}`);
        }
        
        console.log('\nNext Steps:');
        console.log('1. Update monitoring configuration with deployed addresses');
        console.log('2. Verify contracts on block explorer');
        console.log('3. Start monitoring system');
        console.log('4. Notify team of successful deployment');
        console.log('═'.repeat(50));
    }

    // ============ ROLLBACK FUNCTIONALITY ============

    /**
     * Rollback deployment (emergency procedure)
     */
    async rollback() {
        console.log('🔄 Initiating deployment rollback...');
        
        // For now, this is mainly documentation
        // In a real scenario, you might:
        // 1. Pause all contracts
        // 2. Transfer ownership back
        // 3. Revoke permissions
        // 4. Document the rollback
        
        console.log('⚠️  Rollback procedures initiated');
        console.log('📋 Manual steps required:');
        console.log('1. Pause all operations');
        console.log('2. Notify stakeholders');
        console.log('3. Review error logs');
        console.log('4. Plan redeployment');
    }
}

// Export for use in other scripts
export default OzakDeploymentManager;

// CLI usage
if (require.main === module) {
    async function main() {
        const network = process.env.HARDHAT_NETWORK || 'localhost';
        const configFile = process.argv[2] || `./deployment-configs/${network}.json`;
        
        try {
            const config = JSON.parse(readFileSync(configFile, 'utf8'));
            const deploymentManager = new OzakDeploymentManager(network, config);
            
            await deploymentManager.deploy();
        } catch (error) {
            console.error('Deployment failed:', error.message);
            process.exit(1);
        }
    }
    
    main().catch(console.error);
}