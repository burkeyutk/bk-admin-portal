#!/bin/bash

# Updated API Deployment Script for BK Admin Portal
# This script deploys the API using CloudFormation-managed resources
# All configuration comes from CloudFormation stack outputs

set -euo pipefail

############################################
# SCRIPT SETUP
############################################
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_ROOT"

echo "📁 Running from project root: $PROJECT_ROOT"

# Set environment from command line or default
ENVIRONMENT="${1:-dev}"

############################################
# CONFIGURATION
############################################
# AWS Configuration
AWS_REGION="${AWS_REGION:-us-east-1}"
AWS_PROFILE="${AWS_PROFILE:-default}"

# Get stack outputs
STACK_NAME="bk-admin-portal-${ENVIRONMENT}"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Get CloudFormation stack outputs
get_stack_output() {
    local output_key="$1"
    aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query "Stacks[0].Outputs[?OutputKey=='$output_key'].OutputValue" \
        --output text
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed"
        exit 1
    fi
    
    if ! command -v jq &> /dev/null; then
        log_error "jq is not installed"
        exit 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity --profile "$AWS_PROFILE" &> /dev/null; then
        log_error "AWS credentials not configured for profile '$AWS_PROFILE'. Please run 'aws configure'"
        log_info "Note: If using temporary credentials, ensure AWS_SESSION_TOKEN is set"
        exit 1
    fi
    
    # Log credential type for debugging
    local caller_identity=$(aws sts get-caller-identity --profile "$AWS_PROFILE" --output json 2>/dev/null)
    if echo "$caller_identity" | jq -e '.UserId | startswith("ASIA")' &> /dev/null; then
        log_info "Using temporary credentials (session token detected)"
    else
        log_info "Using long-term credentials"
    fi
    
    # Check if stack exists
    if ! aws cloudformation describe-stacks --stack-name "$STACK_NAME" --profile "$AWS_PROFILE" --region "$AWS_REGION" &> /dev/null; then
        log_error "CloudFormation stack '$STACK_NAME' not found. Please deploy infrastructure first."
        exit 1
    fi
    
    log_success "Prerequisites check passed"
}

# Get resource names from CloudFormation
get_resource_names() {
    log_info "Getting resource names from CloudFormation stack..."
    
    LAMBDA_CODE_BUCKET=$(get_stack_output "LambdaCodeBucketName")
    LAMBDA_FUNCTION_NAME=$(get_stack_output "ApiLambdaFunctionName")
    API_GATEWAY_URL=$(get_stack_output "BackendApiGatewayUrl")
    
    if [[ -z "$LAMBDA_CODE_BUCKET" || -z "$LAMBDA_FUNCTION_NAME" || -z "$API_GATEWAY_URL" ]]; then
        log_error "Failed to get required resource names from CloudFormation stack"
        exit 1
    fi
    
    log_info "Lambda Code Bucket: $LAMBDA_CODE_BUCKET"
    log_info "Lambda Function: $LAMBDA_FUNCTION_NAME"
    log_info "API Gateway URL: $API_GATEWAY_URL"
}

# Build the API
build_api() {
    log_info "Building API..."
    
    cd api
    
    # Clean previous build
    rm -rf dist lambda-package || true
    
    # Build TypeScript
    npm run build
    
    # Return to project root
    cd "$PROJECT_ROOT"
    
    log_success "API build completed"
}

# Package Lambda function
package_lambda() {
    log_info "Creating Lambda deployment package..."
    
    cd api
    
    # Create temporary directory for Lambda package
    mkdir -p lambda-package
    
    # Copy package.json
    cp package.json lambda-package/
    
    # Copy compiled JavaScript files
    cp -r dist/* lambda-package/
    
    # Remove unnecessary files
    find lambda-package -name "*.d.ts" -delete
    find lambda-package -name "*.d.ts.map" -delete
    find lambda-package -name "*.js.map" -delete
    find lambda-package -name "*.map" -delete
    
    # Install production dependencies
    log_info "Installing production dependencies..."
    cd lambda-package
    npm install --omit=dev --silent
    cd ..
    
    # Create deployment zip
    log_info "Packaging Lambda deployment..."
    cd lambda-package
    zip -r ../api-deployment.zip . -q
    cd ..
    
    # Clean up temporary directory
    rm -rf lambda-package
    
    log_success "Lambda package created"
}

# Deploy Lambda function
deploy_lambda() {
    log_info "Deploying Lambda function..."
    
    local timestamp=$(date +%Y%m%d-%H%M%S)
    local s3_key="lambda-artifacts/api-$timestamp.zip"
    
    # Upload to S3
    log_info "Uploading Lambda code to S3..."
    aws s3 cp "api-deployment.zip" "s3://$LAMBDA_CODE_BUCKET/$s3_key" \
        --profile "$AWS_PROFILE" --region "$AWS_REGION"
    
    # Update Lambda function
    log_info "Updating Lambda function code..."
    aws lambda update-function-code \
        --function-name "$LAMBDA_FUNCTION_NAME" \
        --s3-bucket "$LAMBDA_CODE_BUCKET" \
        --s3-key "$s3_key" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --publish >/dev/null
    
    log_success "Lambda function deployed"
}

# Test API deployment
test_api() {
    log_info "Testing API deployment..."
    
    # Wait a moment for Lambda to be ready
    sleep 5
    
    # Test health endpoint
    local health_url="$API_GATEWAY_URL/health"
    log_info "Testing health endpoint: $health_url"
    
    local response=$(curl -s -o /dev/null -w "%{http_code}" "$health_url" || echo "000")
    
    if [[ "$response" == "200" ]]; then
        log_success "API health check passed"
    else
        log_error "API health check failed (HTTP $response)"
        log_info "You may need to wait a few minutes for the Lambda to be fully ready"
    fi
}

# Clean up
cleanup() {
    log_info "Cleaning up deployment artifacts..."
    
    # Remove the zip file from the api directory
    if [[ -f "$PROJECT_ROOT/api/api-deployment.zip" ]]; then
        rm -f "$PROJECT_ROOT/api/api-deployment.zip"
        log_info "Removed api-deployment.zip"
    fi
    
    # Clean up dist folder
    if [[ -d "$PROJECT_ROOT/api/dist" ]]; then
        rm -rf "$PROJECT_ROOT/api/dist"
        log_info "Removed dist directory"
    fi
    
    # Also clean up any temporary lambda-package directory if it exists
    if [[ -d "$PROJECT_ROOT/api/lambda-package" ]]; then
        rm -rf "$PROJECT_ROOT/api/lambda-package"
        log_info "Removed lambda-package directory"
    fi
    
    # Clean up any node_modules in lambda-package if it exists
    if [[ -d "$PROJECT_ROOT/api/lambda-package/node_modules" ]]; then
        rm -rf "$PROJECT_ROOT/api/lambda-package/node_modules"
        log_info "Removed lambda-package/node_modules"
    fi
    
    cd "$PROJECT_ROOT"
    log_success "Cleanup completed"
}

# Main deployment function
main() {
    log_info "Starting API deployment..."
    log_info "Environment: $ENVIRONMENT"
    log_info "AWS Profile: $AWS_PROFILE"
    log_info "AWS Region: $AWS_REGION"
    
    # Set up trap to ensure cleanup happens even on failure
    trap cleanup EXIT
    
    check_prerequisites
    get_resource_names
    build_api
    package_lambda
    deploy_lambda
    test_api
    
    log_success "API deployment completed successfully!"
    
    # Show deployment info
    log_info "API Gateway URL: $API_GATEWAY_URL"
    log_info "Lambda Function: $LAMBDA_FUNCTION_NAME"
    log_info ""
    log_info "Available endpoints:"
    log_info "  Health: $API_GATEWAY_URL/health"
    log_info "  Status: $API_GATEWAY_URL/api/status"
    log_info "  Panelists: $API_GATEWAY_URL/api/panelists"
    log_info "  Projects: $API_GATEWAY_URL/api/projects"
    log_info "  Reports: $API_GATEWAY_URL/api/reports"
    log_info "  Auth: $API_GATEWAY_URL/api/auth"
}

# Run main function
main "$@"
