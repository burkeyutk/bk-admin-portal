#!/bin/bash

# Updated Frontend Deployment Script for BK Admin Portal
# This script deploys the frontend using CloudFormation-managed resources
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
    
    need() {
        command -v "$1" >/dev/null 2>&1 || { log_error "Missing required command: $1"; exit 1; }
    }
    
    need aws
    need zip
    need npm
    need node
    need rsync
    need jq
    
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
    
    STATIC_BUCKET=$(get_stack_output "StaticAssetsBucketName")
    LAMBDA_CODE_BUCKET=$(get_stack_output "LambdaCodeBucketName")
    LAMBDA_FUNCTION_NAME=$(get_stack_output "FrontendLambdaFunctionName")
    CLOUDFRONT_DISTRIBUTION_ID=$(get_stack_output "CloudFrontDistributionId")
    
    if [[ -z "$STATIC_BUCKET" || -z "$LAMBDA_CODE_BUCKET" || -z "$LAMBDA_FUNCTION_NAME" || -z "$CLOUDFRONT_DISTRIBUTION_ID" ]]; then
        log_error "Failed to get required resource names from CloudFormation stack"
        exit 1
    fi
    
    log_info "Static Bucket: $STATIC_BUCKET"
    log_info "Lambda Code Bucket: $LAMBDA_CODE_BUCKET"
    log_info "Lambda Function: $LAMBDA_FUNCTION_NAME"
    log_info "CloudFront Distribution: $CLOUDFRONT_DISTRIBUTION_ID"
}

# Clean and build
clean_and_build() {
    log_info "Cleaning and building application..."
    
    # Clean previous artifacts
    rm -rf ./node_modules ./.parcel-cache ./dist_lambda ./dist_zip ./build || true
    mkdir -p ./dist_lambda ./dist_zip
    
    # Install dependencies
    log_info "Installing dependencies..."
    npm ci
    
    # Build the application
    log_info "Building application..."
    npm run frontend:build
    
    # Verify build output
    if [[ ! -d "./build/client" ]]; then
        log_error "Client build directory not found. Expected ./build/client"
        exit 1
    fi
    
    if [[ ! -f "./build/server/index.js" ]]; then
        log_error "Server build not found. Expected ./build/server/index.js"
        exit 1
    fi
    
    log_success "Build completed successfully"
}

# Package Lambda function
package_lambda() {
    log_info "Packaging Lambda function..."
    
    # Copy runtime files
    cp ./package.json ./package-lock.json "./dist_lambda/"
    cp ./index.js "./dist_lambda/"
    
    # Copy server build
    mkdir -p ./dist_lambda/build
    rsync -a --delete ./build/server/ ./dist_lambda/build/server/
    
    # Install production dependencies
    log_info "Installing production dependencies..."
    pushd ./dist_lambda >/dev/null
    npm ci --omit=dev
    popd >/dev/null
    
    # Create Lambda zip
    log_info "Creating Lambda deployment package..."
    pushd ./dist_lambda >/dev/null
    zip -rq ../dist_zip/lambda.zip .
    popd >/dev/null
    
    log_success "Lambda package created"
}

# Deploy static assets to S3
deploy_static_assets() {
    log_info "Deploying static assets to S3..."
    
    local client_dir="./build/client"
    
    # Upload non-HTML assets with long cache
    aws s3 sync "$client_dir" "s3://$STATIC_BUCKET/" \
        --profile "$AWS_PROFILE" --region "$AWS_REGION" \
        --delete \
        --exclude "*.html" \
        --cache-control "public, max-age=31536000, immutable"
    
    # Upload HTML files with no-cache
    find "$client_dir" -type f -name "*.html" | while read -r html; do
        local key="${html#"$client_dir/"}"
        log_info "Uploading HTML: $html → s3://$STATIC_BUCKET/$key"
        aws s3 cp "$html" "s3://$STATIC_BUCKET/$key" \
            --profile "$AWS_PROFILE" --region "$AWS_REGION" \
            --cache-control "no-cache, no-store, must-revalidate" \
            --content-type "text/html; charset=utf-8"
    done
    
    log_success "Static assets deployed to S3"
}

# Deploy Lambda function
deploy_lambda() {
    log_info "Deploying Lambda function..."
    
    local lambda_zip_path="./dist_zip/lambda.zip"
    local timestamp=$(date +%Y%m%d-%H%M%S)
    local s3_key="lambda-artifacts/frontend-$timestamp.zip"
    
    # Upload to S3 (for larger packages)
    log_info "Uploading Lambda code to S3..."
    aws s3 cp "$lambda_zip_path" "s3://$LAMBDA_CODE_BUCKET/$s3_key" \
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

# Invalidate CloudFront cache
invalidate_cloudfront() {
    log_info "Creating CloudFront invalidation..."
    
    aws cloudfront create-invalidation \
        --distribution-id "$CLOUDFRONT_DISTRIBUTION_ID" \
        --paths "/*" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" >/dev/null
    
    log_success "CloudFront invalidation created"
}

# Clean up
cleanup() {
    log_info "Cleaning up deployment artifacts..."
    rm -rf "$PROJECT_ROOT/dist_lambda" "$PROJECT_ROOT/dist_zip"
    
    # Clean up build folder
    if [[ -d "$PROJECT_ROOT/build" ]]; then
        rm -rf "$PROJECT_ROOT/build"
        log_info "Removed build directory"
    fi
}

# Main deployment function
main() {
    log_info "Starting frontend deployment..."
    log_info "Environment: $ENVIRONMENT"
    log_info "AWS Profile: $AWS_PROFILE"
    log_info "AWS Region: $AWS_REGION"
    
    check_prerequisites
    get_resource_names
    clean_and_build
    package_lambda
    deploy_static_assets
    deploy_lambda
    invalidate_cloudfront
    cleanup
    
    log_success "Frontend deployment completed successfully!"
    
    # Show deployment info
    local cloudfront_url=$(get_stack_output "CloudFrontUrl")
    log_info "Application URL: $cloudfront_url"
    log_info "CloudFront Distribution: $CLOUDFRONT_DISTRIBUTION_ID"
}

# Run main function
main "$@"
