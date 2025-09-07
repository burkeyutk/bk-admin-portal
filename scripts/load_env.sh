#!/bin/bash

# Environment Variables Loader for BK Admin Portal
# This script loads environment variables from CloudFormation stack outputs
# For deployment: CloudFormation outputs only
# For local development: CloudFormation outputs + .env fallback

set -euo pipefail

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Function to get CloudFormation stack outputs
get_stack_outputs() {
    local environment="${1:-dev}"
    local stack_name="bk-admin-portal-${environment}"
    local aws_profile="${AWS_PROFILE:-default}"
    local aws_region="${AWS_REGION:-us-east-1}"
    
    echo "Getting CloudFormation stack outputs for: $stack_name"
    
    # Check if AWS CLI is available and stack exists
    if command -v aws &> /dev/null; then
        if aws cloudformation describe-stacks --stack-name "$stack_name" --profile "$aws_profile" --region "$aws_region" &> /dev/null; then
            echo "CloudFormation stack found, getting outputs..."
            
            # Get stack outputs and export them as environment variables
            aws cloudformation describe-stacks \
                --stack-name "$stack_name" \
                --profile "$aws_profile" \
                --region "$aws_region" \
                --query "Stacks[0].Outputs[*].[OutputKey,OutputValue]" \
                --output text | while read -r key value; do
                if [[ -n "$key" && -n "$value" ]]; then
                    # Convert CloudFormation output keys to environment variable names
                    case "$key" in
                        "StaticAssetsBucketName")
                            export STATIC_BUCKET="$value"
                            echo "  STATIC_BUCKET: $value"
                            ;;
                        "LambdaCodeBucketName")
                            export LAMBDA_CODE_BUCKET="$value"
                            echo "  LAMBDA_CODE_BUCKET: $value"
                            ;;
                        "FrontendLambdaFunctionName")
                            export FRONTEND_LAMBDA_FUNCTION="$value"
                            echo "  FRONTEND_LAMBDA_FUNCTION: $value"
                            ;;
                        "ApiLambdaFunctionName")
                            export API_LAMBDA_FUNCTION="$value"
                            echo "  API_LAMBDA_FUNCTION: $value"
                            ;;
                        "ApiGatewayUrl")
                            export API_GATEWAY_URL="$value"
                            echo "  API_GATEWAY_URL: $value"
                            ;;
                        "CloudFrontDistributionId")
                            export CLOUDFRONT_DISTRIBUTION_ID="$value"
                            echo "  CLOUDFRONT_DISTRIBUTION_ID: $value"
                            ;;
                        "CloudFrontUrl")
                            export CLOUDFRONT_URL="$value"
                            echo "  CLOUDFRONT_URL: $value"
                            ;;
                    esac
                fi
            done
            
            echo "CloudFormation outputs loaded successfully"
            return 0
        else
            echo "CloudFormation stack '$stack_name' not found or AWS credentials not configured"
            return 1
        fi
    else
        echo "AWS CLI not available, skipping CloudFormation outputs"
        return 1
    fi
}

# Function to load environment variables from .env file (for local development only)
load_env() {
    local env_file="$1"
    
    if [[ -f "$env_file" ]]; then
        echo "Loading local development environment variables from: $env_file"
        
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
        
        echo "Local development environment variables loaded successfully"
    else
        echo "Warning: Local development environment file $env_file not found"
        return 1
    fi
}

# Function to show current environment variables
show_env() {
    echo "Current environment variables:"
    echo "  AWS_REGION: ${AWS_REGION:-not set}"
    echo "  AWS_PROFILE: ${AWS_PROFILE:-not set}"
    echo "  ENVIRONMENT: ${ENVIRONMENT:-not set}"
    echo "  NODE_ENV: ${NODE_ENV:-not set}"
    echo "  PORT: ${PORT:-not set}"
    echo ""
    echo "CloudFormation-managed resources:"
    echo "  STATIC_BUCKET: ${STATIC_BUCKET:-not set}"
    echo "  LAMBDA_CODE_BUCKET: ${LAMBDA_CODE_BUCKET:-not set}"
    echo "  FRONTEND_LAMBDA_FUNCTION: ${FRONTEND_LAMBDA_FUNCTION:-not set}"
    echo "  API_LAMBDA_FUNCTION: ${API_LAMBDA_FUNCTION:-not set}"
    echo "  API_GATEWAY_URL: ${API_GATEWAY_URL:-not set}"
    echo "  CLOUDFRONT_DISTRIBUTION_ID: ${CLOUDFRONT_DISTRIBUTION_ID:-not set}"
    echo "  CLOUDFRONT_URL: ${CLOUDFRONT_URL:-not set}"
}

# Main function
main() {
    local environment="${1:-dev}"
    local env_file="$PROJECT_ROOT/.env"
    local mode="${2:-deployment}"  # "deployment" or "development"
    
    echo "Loading environment configuration for: $environment"
    echo "Mode: $mode"
    
    # Set environment first
    export ENVIRONMENT="$environment"
    
    # Always try to get CloudFormation outputs first
    if get_stack_outputs "$environment"; then
        echo "CloudFormation outputs loaded successfully"
    else
        echo "CloudFormation outputs not available"
        if [[ "$mode" == "deployment" ]]; then
            echo "ERROR: CloudFormation stack required for deployment"
            exit 1
        fi
    fi
    
    # For local development, also load .env file as fallback
    if [[ "$mode" == "development" ]]; then
        if load_env "$env_file"; then
            echo "Additional local development variables loaded from .env"
        else
            echo "Using default local development environment variables"
            # Set defaults if file doesn't exist
            export AWS_REGION="${AWS_REGION:-us-east-1}"
            export AWS_PROFILE="${AWS_PROFILE:-default}"
            export NODE_ENV="${NODE_ENV:-development}"
            export PORT="${PORT:-3000}"
        fi
    fi
    
    show_env
}

# If script is run directly, execute main function
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
