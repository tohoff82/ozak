#!/usr/bin/env node

/**
 * Storage Layout Checker
 * 
 * This script validates storage layout continuity between contract versions
 * to prevent storage collisions during upgrades.
 * 
 * Usage:
 *   node storage-layout-checker.js <command> [options]
 * 
 * Commands:
 *   generate <contract>     Generate storage layout for a contract
 *   compare <old> <new>     Compare two storage layouts
 *   validate <dir>          Validate all contracts in directory
 *   watch <dir>             Watch directory for changes and validate
 */

import { readFileSync, existsSync, mkdirSync, writeFileSync, readdirSync, statSync } from 'fs';
import { join } from 'path';
import { createHash } from 'crypto';

class StorageLayoutChecker {
    constructor() {
        this.layouts = new Map();
        this.config = this.loadConfig();
    }

    /**
     * Load configuration from package.json or default config
     */
    loadConfig() {
        const defaultConfig = {
            contractsDir: './contracts',
            layoutsDir: './storage-layouts',
            ignoredContracts: ['Migrations'],
            storageSlotPatterns: {
                // Standard EIP-1967 slots
                implementation: '0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc',
                admin: '0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103',
                beacon: '0xa3f0ad74e5423aebfd80d3ef4346578335a9a72aeaee59ff6cb3582b35133d50'
            },
            warnings: {
                gapSizeThreshold: 10, // Warn if storage gap is too small
                maxSlotNumber: 1000   // Warn if slot number is very high
            }
        };

        try {
            const packageJson = JSON.parse(readFileSync('./package.json', 'utf8'));
            return { ...defaultConfig, ...(packageJson.storageLayoutChecker || {}) };
        } catch (e) {
            return defaultConfig;
        }
    }

    /**
     * Parse Solidity contract to extract storage layout information
     */
    parseContract(contractPath) {
        const content = readFileSync(contractPath, 'utf8');
        const layout = {
            contractName: this.extractContractName(content),
            filePath: contractPath,
            variables: [],
            mappings: [],
            structs: [],
            constants: [],
            gaps: [],
            hash: this.calculateHash(content),
            timestamp: new Date().toISOString()
        };

        // Extract storage variables
        this.extractStorageVariables(content, layout);
        
        // Extract mappings
        this.extractMappings(content, layout);
        
        // Extract structs
        this.extractStructs(content, layout);
        
        // Extract storage gaps
        this.extractStorageGaps(content, layout);
        
        // Extract constants
        this.extractConstants(content, layout);

        return layout;
    }

    /**
     * Extract contract name from Solidity source
     */
    extractContractName(content) {
        const match = content.match(/contract\s+([a-zA-Z_][a-zA-Z0-9_]*)/);
        return match ? match[1] : 'Unknown';
    }

    /**
     * Calculate hash of contract content
     */
    calculateHash(content) {
        return createHash('sha256').update(content).digest('hex');
    }

    /**
     * Extract storage variables from contract
     */
    extractStorageVariables(content, layout) {
        // Remove comments and strings to avoid false matches
        const cleanContent = this.cleanContent(content);
        
        // Match storage variable declarations
        const variablePattern = /^\s*(uint256|uint128|uint64|uint32|uint16|uint8|int256|int128|int64|int32|int16|int8|bool|address|bytes32|bytes16|bytes8|bytes4|bytes1|string)\s+(private|internal|public|)\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*;/gm;
        
        let match;
        let slotNumber = 0;
        
        while ((match = variablePattern.exec(cleanContent)) !== null) {
            const [, type, visibility, name] = match;
            
            layout.variables.push({
                name,
                type,
                visibility: visibility || 'internal',
                slot: slotNumber,
                size: this.getTypeSize(type),
                line: this.getLineNumber(content, match.index)
            });
            
            slotNumber += Math.ceil(this.getTypeSize(type) / 32);
        }
    }

    /**
     * Extract mappings from contract
     */
    extractMappings(content, layout) {
        const mappingPattern = /mapping\s*\(\s*([^)]+)\s*=>\s*([^)]+)\s*\)\s+(private|internal|public|)\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*;/g;
        
        let match;
        while ((match = mappingPattern.exec(content)) !== null) {
            const [, keyType, valueType, visibility, name] = match;
            
            layout.mappings.push({
                name,
                keyType: keyType.trim(),
                valueType: valueType.trim(),
                visibility: visibility || 'internal',
                line: this.getLineNumber(content, match.index)
            });
        }
    }

    /**
     * Extract struct definitions
     */
    extractStructs(content, layout) {
        const structPattern = /struct\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*\{([^}]+)\}/g;
        
        let match;
        while ((match = structPattern.exec(content)) !== null) {
            const [, name, body] = match;
            const fields = this.parseStructFields(body);
            
            layout.structs.push({
                name,
                fields,
                line: this.getLineNumber(content, match.index)
            });
        }
    }

    /**
     * Extract storage gaps
     */
    extractStorageGaps(content, layout) {
        const gapPattern = /uint256\[\s*(\d+)\s*\]\s+private\s+(__gap|_gap|gap)(\w*)\s*;/g;
        
        let match;
        while ((match = gapPattern.exec(content)) !== null) {
            const [, size, , suffix] = match;
            
            layout.gaps.push({
                name: `__gap${suffix}`,
                size: parseInt(size),
                line: this.getLineNumber(content, match.index)
            });
        }
    }

    /**
     * Extract constants
     */
    extractConstants(content, layout) {
        const constantPattern = /(uint256|bytes32|address)\s+(?:public\s+|private\s+|internal\s+)?constant\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*=\s*([^;]+);/g;
        
        let match;
        while ((match = constantPattern.exec(content)) !== null) {
            const [, type, name, value] = match;
            
            layout.constants.push({
                name,
                type,
                value: value.trim(),
                line: this.getLineNumber(content, match.index)
            });
        }
    }

    /**
     * Parse struct fields
     */
    parseStructFields(body) {
        const fields = [];
        const fieldPattern = /^\s*([^;]+);\s*$/gm;
        
        let match;
        while ((match = fieldPattern.exec(body)) !== null) {
            const fieldDecl = match[1].trim();
            const parts = fieldDecl.split(/\s+/);
            
            if (parts.length >= 2) {
                fields.push({
                    type: parts[0],
                    name: parts[parts.length - 1],
                    size: this.getTypeSize(parts[0])
                });
            }
        }
        
        return fields;
    }

    /**
     * Remove comments and string literals to avoid false pattern matches
     */
    cleanContent(content) {
        // Remove single-line comments
        content = content.replace(/\/\/.*$/gm, '');
        
        // Remove multi-line comments
        content = content.replace(/\/\*[\s\S]*?\*\//g, '');
        
        // Remove string literals
        content = content.replace(/"[^"]*"/g, '""');
        content = content.replace(/'[^']*'/g, "''");
        
        return content;
    }

    /**
     * Get line number for a given character index
     */
    getLineNumber(content, index) {
        return content.substring(0, index).split('\n').length;
    }

    /**
     * Get the storage size of a Solidity type in bytes
     */
    getTypeSize(type) {
        const sizeMap = {
            'bool': 1,
            'uint8': 1, 'int8': 1,
            'uint16': 2, 'int16': 2,
            'uint32': 4, 'int32': 4,
            'uint64': 8, 'int64': 8,
            'uint128': 16, 'int128': 16,
            'uint256': 32, 'int256': 32,
            'address': 20,
            'bytes1': 1, 'bytes2': 2, 'bytes4': 4, 'bytes8': 8, 'bytes16': 16, 'bytes32': 32
        };
        
        return sizeMap[type] || 32; // Default to 32 bytes for unknown types
    }

    /**
     * Compare two storage layouts
     */
    compareLayouts(oldLayout, newLayout) {
        const issues = [];
        const warnings = [];

        // Check contract name
        if (oldLayout.contractName !== newLayout.contractName) {
            warnings.push({
                type: 'name_change',
                message: `Contract name changed from ${oldLayout.contractName} to ${newLayout.contractName}`
            });
        }

        // Compare variables
        this.compareVariables(oldLayout.variables, newLayout.variables, issues, warnings);
        
        // Compare mappings
        this.compareMappings(oldLayout.mappings, newLayout.mappings, issues, warnings);
        
        // Compare structs
        this.compareStructs(oldLayout.structs, newLayout.structs, issues, warnings);
        
        // Check storage gaps
        this.checkStorageGaps(oldLayout.gaps, newLayout.gaps, issues, warnings);

        return { issues, warnings };
    }

    /**
     * Compare storage variables between layouts
     */
    compareVariables(oldVars, newVars, issues, warnings) {
        // Check for removed variables
        for (const oldVar of oldVars) {
            const newVar = newVars.find(v => v.name === oldVar.name);
            if (!newVar) {
                issues.push({
                    type: 'variable_removed',
                    severity: 'error',
                    message: `Storage variable '${oldVar.name}' was removed`,
                    variable: oldVar
                });
            } else {
                // Check for type changes
                if (oldVar.type !== newVar.type) {
                    issues.push({
                        type: 'variable_type_changed',
                        severity: 'error',
                        message: `Variable '${oldVar.name}' type changed from ${oldVar.type} to ${newVar.type}`,
                        old: oldVar,
                        new: newVar
                    });
                }
                
                // Check for slot changes
                if (oldVar.slot !== newVar.slot) {
                    issues.push({
                        type: 'variable_slot_changed',
                        severity: 'error',
                        message: `Variable '${oldVar.name}' slot changed from ${oldVar.slot} to ${newVar.slot}`,
                        old: oldVar,
                        new: newVar
                    });
                }
            }
        }

        // Check for new variables in wrong positions
        for (const newVar of newVars) {
            const oldVar = oldVars.find(v => v.name === newVar.name);
            if (!oldVar) {
                // New variable should be at the end
                const maxOldSlot = Math.max(...oldVars.map(v => v.slot), -1);
                if (newVar.slot <= maxOldSlot) {
                    issues.push({
                        type: 'variable_inserted',
                        severity: 'error',
                        message: `New variable '${newVar.name}' inserted in slot ${newVar.slot}, should be appended after slot ${maxOldSlot}`,
                        variable: newVar
                    });
                }
            }
        }
    }

    /**
     * Compare mappings between layouts
     */
    compareMappings(oldMappings, newMappings, issues, warnings) {
        for (const oldMapping of oldMappings) {
            const newMapping = newMappings.find(m => m.name === oldMapping.name);
            if (!newMapping) {
                issues.push({
                    type: 'mapping_removed',
                    severity: 'error',
                    message: `Mapping '${oldMapping.name}' was removed`,
                    mapping: oldMapping
                });
            } else {
                if (oldMapping.keyType !== newMapping.keyType || oldMapping.valueType !== newMapping.valueType) {
                    issues.push({
                        type: 'mapping_type_changed',
                        severity: 'error',
                        message: `Mapping '${oldMapping.name}' type changed`,
                        old: oldMapping,
                        new: newMapping
                    });
                }
            }
        }
    }

    /**
     * Compare structs between layouts
     */
    compareStructs(oldStructs, newStructs, issues, warnings) {
        for (const oldStruct of oldStructs) {
            const newStruct = newStructs.find(s => s.name === oldStruct.name);
            if (!newStruct) {
                warnings.push({
                    type: 'struct_removed',
                    message: `Struct '${oldStruct.name}' was removed`
                });
            } else {
                // Compare struct fields
                for (let i = 0; i < oldStruct.fields.length; i++) {
                    const oldField = oldStruct.fields[i];
                    const newField = newStruct.fields[i];
                    
                    if (!newField) {
                        issues.push({
                            type: 'struct_field_removed',
                            severity: 'error',
                            message: `Field '${oldField.name}' removed from struct '${oldStruct.name}'`,
                            struct: oldStruct.name,
                            field: oldField
                        });
                    } else if (oldField.type !== newField.type || oldField.name !== newField.name) {
                        issues.push({
                            type: 'struct_field_changed',
                            severity: 'error',
                            message: `Field changed in struct '${oldStruct.name}' at position ${i}`,
                            struct: oldStruct.name,
                            old: oldField,
                            new: newField
                        });
                    }
                }
            }
        }
    }

    /**
     * Check storage gaps
     */
    checkStorageGaps(oldGaps, newGaps, issues, warnings) {
        const totalOldGap = oldGaps.reduce((sum, gap) => sum + gap.size, 0);
        const totalNewGap = newGaps.reduce((sum, gap) => sum + gap.size, 0);
        
        if (totalNewGap < totalOldGap) {
            warnings.push({
                type: 'storage_gap_reduced',
                message: `Storage gap reduced from ${totalOldGap} to ${totalNewGap} slots`
            });
        }
        
        if (totalNewGap < this.config.warnings.gapSizeThreshold) {
            warnings.push({
                type: 'storage_gap_small',
                message: `Storage gap is small (${totalNewGap} slots), consider increasing for future upgrades`
            });
        }
    }

    /**
     * Generate storage layout for a contract
     */
    async generateLayout(contractPath) {
        console.log(`Generating storage layout for ${contractPath}...`);
        
        const layout = this.parseContract(contractPath);
        
        // Save layout to file
        const layoutsDir = this.config.layoutsDir;
        if (!existsSync(layoutsDir)) {
            mkdirSync(layoutsDir, { recursive: true });
        }
        
        const layoutFile = join(layoutsDir, `${layout.contractName}.json`);
        writeFileSync(layoutFile, JSON.stringify(layout, null, 2));
        
        console.log(`Storage layout saved to ${layoutFile}`);
        
        // Display summary
        this.displayLayoutSummary(layout);
        
        return layout;
    }

    /**
     * Compare two layout files
     */
    async compareLayoutFiles(oldFile, newFile) {
        console.log(`Comparing storage layouts: ${oldFile} → ${newFile}`);
        
        const oldLayout = JSON.parse(readFileSync(oldFile, 'utf8'));
        const newLayout = JSON.parse(readFileSync(newFile, 'utf8'));
        
        const comparison = this.compareLayouts(oldLayout, newLayout);
        
        this.displayComparisonResults(comparison);
        
        return comparison;
    }

    /**
     * Display layout summary
     */
    displayLayoutSummary(layout) {
        console.log('\n📊 Storage Layout Summary:');
        console.log(`Contract: ${layout.contractName}`);
        console.log(`Variables: ${layout.variables.length}`);
        console.log(`Mappings: ${layout.mappings.length}`);
        console.log(`Structs: ${layout.structs.length}`);
        console.log(`Storage Gaps: ${layout.gaps.length} (${layout.gaps.reduce((sum, gap) => sum + gap.size, 0)} slots total)`);
        console.log(`Hash: ${layout.hash.substring(0, 8)}...`);
        
        if (layout.variables.length > 0) {
            console.log('\n📝 Variables:');
            layout.variables.forEach(v => {
                console.log(`  ${v.name}: ${v.type} (slot ${v.slot})`);
            });
        }
        
        if (layout.gaps.length > 0) {
            console.log('\n🕳️  Storage Gaps:');
            layout.gaps.forEach(g => {
                console.log(`  ${g.name}: ${g.size} slots`);
            });
        }
    }

    /**
     * Display comparison results
     */
    displayComparisonResults(comparison) {
        const { issues, warnings } = comparison;
        
        console.log('\n🔍 Storage Layout Comparison Results:\n');
        
        if (issues.length === 0 && warnings.length === 0) {
            console.log('✅ No storage layout issues found!');
            return;
        }
        
        if (issues.length > 0) {
            console.log('❌ Issues Found:');
            issues.forEach((issue, index) => {
                console.log(`${index + 1}. [${issue.severity.toUpperCase()}] ${issue.message}`);
            });
            console.log('');
        }
        
        if (warnings.length > 0) {
            console.log('⚠️  Warnings:');
            warnings.forEach((warning, index) => {
                console.log(`${index + 1}. ${warning.message}`);
            });
            console.log('');
        }
        
        // Exit with error code if there are issues
        if (issues.length > 0) {
            process.exit(1);
        }
    }

    /**
     * Validate all contracts in a directory
     */
    async validateDirectory(dir) {
        console.log(`Validating contracts in ${dir}...`);
        
        const contractFiles = this.findContractFiles(dir);
        const results = [];
        
        for (const file of contractFiles) {
            try {
                const layout = await this.generateLayout(file);
                results.push({ file, layout, success: true });
            } catch (error) {
                console.error(`Error processing ${file}: ${error.message}`);
                results.push({ file, error: error.message, success: false });
            }
        }
        
        console.log(`\n✅ Processed ${results.length} contracts`);
        console.log(`   Successful: ${results.filter(r => r.success).length}`);
        console.log(`   Failed: ${results.filter(r => !r.success).length}`);
        
        return results;
    }

    /**
     * Find all Solidity contract files in a directory
     */
    findContractFiles(dir) {
        const files = [];
        
        const scan = (currentDir) => {
            const entries = readdirSync(currentDir);
            
            for (const entry of entries) {
                const fullPath = join(currentDir, entry);
                const stat = statSync(fullPath);
                
                if (stat.isDirectory()) {
                    scan(fullPath);
                } else if (entry.endsWith('.sol')) {
                    files.push(fullPath);
                }
            }
        };
        
        scan(dir);
        return files;
    }
}

/**
 * CLI Interface
 */
async function main() {
    const args = process.argv.slice(2);
    const command = args[0];
    
    const checker = new StorageLayoutChecker();
    
    switch (command) {
        case 'generate':
            if (args.length < 2) {
                console.error('Usage: node storage-layout-checker.js generate <contract-file>');
                process.exit(1);
            }
            await checker.generateLayout(args[1]);
            break;
            
        case 'compare':
            if (args.length < 3) {
                console.error('Usage: node storage-layout-checker.js compare <old-layout> <new-layout>');
                process.exit(1);
            }
            await checker.compareLayoutFiles(args[1], args[2]);
            break;
            
        case 'validate':
            const dir = args[1] || './contracts';
            await checker.validateDirectory(dir);
            break;
            
        default:
            console.log('Storage Layout Checker');
            console.log('');
            console.log('Commands:');
            console.log('  generate <contract>     Generate storage layout for a contract');
            console.log('  compare <old> <new>     Compare two storage layouts');
            console.log('  validate <dir>          Validate all contracts in directory');
            console.log('');
            console.log('Examples:');
            console.log('  node storage-layout-checker.js generate ./contracts/MyContract.sol');
            console.log('  node storage-layout-checker.js compare old-layout.json new-layout.json');
            console.log('  node storage-layout-checker.js validate ./contracts');
            break;
    }
}

if (require.main === module) {
    main().catch(console.error);
}

export default { StorageLayoutChecker };