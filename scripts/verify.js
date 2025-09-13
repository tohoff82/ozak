import { run } from 'hardhat';
import { existsSync, readFileSync } from 'fs';
import { join } from 'path';

/**
 * Contract Verification Script for Ozak Proxy Infrastructure
 * 
 * This script automatically verifies all deployed contracts on block explorers
 * using the deployment state and constructor arguments.
 */

class ContractVerifier {
    constructor(network, deploymentState) {
        this.network = network;
        this.deploymentState = deploymentState;
    }

    /**
     * Verify all deployed contracts
     */
    async verifyAll() {
        console.log(`🔍 Starting contract verification on ${this.network}...`);
        
        const verificationPromises = [];
        
        // Verify each contract
        for (const [contractName, deployment] of Object.entries(this.deploymentState.contracts)) {
            if (deployment.address) {
                verificationPromises.push(
                    this.verifyContract(contractName, deployment.address, deployment.constructorArgs || [])
                );
            }
        }
        
        // Execute all verifications in parallel
        const results = await Promise.allSettled(verificationPromises);
        
        // Report results
        let successful = 0;
        let failed = 0;
        
        results.forEach((result, index) => {
            const contractName = Object.keys(this.deploymentState.contracts)[index];
            
            if (result.status === 'fulfilled') {
                console.log(`✅ ${contractName} verified successfully`);
                successful++;
            } else {
                console.error(`❌ ${contractName} verification failed:`, result.reason);
                failed++;
            }
        });
        
        console.log(`\n📊 Verification Summary: ${successful} successful, ${failed} failed`);
        
        if (failed > 0) {
            console.log('\n🔧 To manually verify failed contracts:');
            console.log('npx hardhat verify --network <network> <address> <constructor-args>');
        }
    }

    /**
     * Verify a single contract
     */
    async verifyContract(contractName, address, constructorArgs = []) {
        try {
            console.log(`🔍 Verifying ${contractName} at ${address}...`);
            
            await run('verify:verify', {
                address: address,
                constructorArguments: constructorArgs,
                network: this.network
            });
            
            return { success: true, contractName, address };
            
        } catch (error) {
            // Some errors are expected (already verified, etc.)
            if (error.message.includes('Already Verified')) {
                console.log(`✅ ${contractName} already verified`);
                return { success: true, contractName, address };
            }
            
            throw error;
        }
    }

    /**
     * Get constructor arguments for a specific contract
     */
    getConstructorArgs(contractName, deployment) {
        switch (contractName) {
            case 'TimelockController':
                return [
                    this.deploymentState.config?.timelockDelay || 86400,
                    this.deploymentState.config?.proposers || [],
                    this.deploymentState.config?.executors || [],
                    this.deploymentState.config?.timelockAdmin || ethers.constants.AddressZero
                ];
                
            case 'TimelockProxyAdmin':
                return [this.deploymentState.contracts.TimelockController?.address];
                
            case 'StagedUpgradeableBeacon':
            case 'PausableBeacon':
            case 'UpgradeableBeacon':
                return [deployment.initialImplementation || ethers.constants.AddressZero];
                
            default:
                return [];
        }
    }
}

/**
 * Generate verification commands for manual verification
 */
function generateVerificationCommands(network, deploymentState) {
    console.log(`\n📝 Manual verification commands for ${network}:`);
    console.log('=' .repeat(60));
    
    for (const [contractName, deployment] of Object.entries(deploymentState.contracts)) {
        if (deployment.address) {
            const verifier = new ContractVerifier(network, deploymentState);
            const args = verifier.getConstructorArgs(contractName, deployment);
            const argsString = args.length > 0 ? ` ${args.map(arg => `"${arg}"`).join(' ')}` : '';
            
            console.log(`npx hardhat verify --network ${network} ${deployment.address}${argsString}`);
        }
    }
    
    console.log('=' .repeat(60));
}

/**
 * Main function for CLI usage
 */
async function main() {
    const network = process.env.HARDHAT_NETWORK || process.argv[2] || 'localhost';
    const deploymentFile = join(__dirname, `../deployments/${network}-deployment.json`);
    
    if (!existsSync(deploymentFile)) {
        throw new Error(`Deployment file not found: ${deploymentFile}`);
    }
    
    const deploymentState = JSON.parse(readFileSync(deploymentFile, 'utf8'));
    
    if (process.argv.includes('--generate-commands')) {
        generateVerificationCommands(network, deploymentState);
        return;
    }
    
    const verifier = new ContractVerifier(network, deploymentState);
    await verifier.verifyAll();
}

// Export for use in other scripts
export default { ContractVerifier, generateVerificationCommands };

// CLI usage
if (require.main === module) {
    main().catch((error) => {
        console.error('Verification failed:', error);
        process.exit(1);
    });
}