#!/bin/bash

# Environment Variables Loader for BK Admin Portal
# This script loads environment variables from .env file
# For branch-based deployments, each branch should have its own .env file

set -euo pipefail

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Function to load environment variables from .env file
load_env() {
    local env_file="$1"
    
    if [[ -f "$env_file" ]]; then
        echo "Loading environment variables from: $env_file"
        
        # Export variables from .env file, ignoring comments and empty lines
        while IFS= read -r line || [[ -n "$line" ]]; do
            # Skip comments and empty lines
            if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "${line// }" ]]; then
                continue
            fi
            
            # Export the variable
            if [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
                export "$line"
            fi
        done < "$env_file"
        
        echo "Environment variables loaded successfully"
    else
        echo "Warning: Environment file $env_file not found"
        return 1
    fi
}

# Function to show current environment variables
show_env() {
    echo "Current environment variables:"
    echo "  AWS_REGION: ${AWS_REGION:-not set}"
    echo "  AWS_PROFILE: ${AWS_PROFILE:-not set}"
    echo "  ENVIRONMENT: ${ENVIRONMENT:-not set}"
    echo "  DOMAIN_NAME: ${DOMAIN_NAME:-not set}"
    echo "  CERTIFICATE_ARN: ${CERTIFICATE_ARN:-not set}"
}

# Main function
main() {
    local environment="${1:-dev}"
    local env_file="$PROJECT_ROOT/.env"
    
    echo "Loading environment configuration for: $environment"
    echo "Using single .env file (branch-based environment strategy)"
    
    # Load environment variables from single .env file
    if load_env "$env_file"; then
        # Override ENVIRONMENT if specified
        if [[ "$environment" != "dev" ]]; then
            export ENVIRONMENT="$environment"
            echo "Environment overridden to: $environment"
        fi
        show_env
    else
        echo "Using default environment variables"
        # Set defaults if file doesn't exist
        export AWS_REGION="${AWS_REGION:-us-east-1}"
        export AWS_PROFILE="${AWS_PROFILE:-default}"
        export ENVIRONMENT="${ENVIRONMENT:-$environment}"
        show_env
    fi
}

# If script is run directly, execute main function
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
