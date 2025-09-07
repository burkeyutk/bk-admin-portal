#!/bin/bash

# API deployment script for BK Admin Portal
# Deploys changes to existing Lambda function

set -e

############################################
# SCRIPT SETUP - Handle running from root directory
############################################
# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Get the project root directory (parent of scripts directory)
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Change to project root directory for all operations
cd "$PROJECT_ROOT"

echo "📁 Running from project root: $PROJECT_ROOT"

# Configuration
FUNCTION_NAME="bk-admin-api"
REGION="us-east-1"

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

# Check if AWS CLI is available
if ! command -v aws &> /dev/null; then
    log_error "AWS CLI is not installed"
    exit 1
fi

# Check AWS credentials
if ! aws sts get-caller-identity &> /dev/null; then
    log_error "AWS credentials not configured. Please run 'aws configure'"
    exit 1
fi

log_info "Starting API deployment..."

# Build the API
log_info "Building API..."
cd api
npm run build
cd ..

# Create deployment package
log_info "Creating deployment package..."
cd api

# Clean up any existing lambda-package directory
rm -rf lambda-package

# Create a temporary directory for the Lambda package
mkdir -p lambda-package

# Copy package.json
cp package.json lambda-package/

# Copy compiled JavaScript files (excluding unnecessary build artifacts)
cp -r dist/* lambda-package/
rm -f lambda-package/*.d.ts lambda-package/*.d.ts.map lambda-package/*.js.map lambda-package/*.map
find lambda-package -name "*.d.ts" -delete
find lambda-package -name "*.d.ts.map" -delete
find lambda-package -name "*.js.map" -delete
find lambda-package -name "*.map" -delete

# Install production dependencies
log_info "Installing production dependencies..."
cd lambda-package
# Use npm install instead of npm ci since there's no package-lock.json
npm install --omit=dev --silent
cd ..

# Create the deployment zip
log_info "Packaging Lambda deployment..."
cd lambda-package
zip -r ../../deployment.zip . -q
cd ..

# Clean up temporary directory
rm -rf lambda-package
cd ..

# Deploy to Lambda
log_info "Deploying to Lambda function: $FUNCTION_NAME"
aws lambda update-function-code \
    --function-name $FUNCTION_NAME \
    --zip-file "fileb://$PROJECT_ROOT/deployment.zip" \
    --region $REGION >/dev/null

# Cleanup
rm -f "$PROJECT_ROOT/deployment.zip"

# Clean up dist folder
if [[ -d "$PROJECT_ROOT/api/dist" ]]; then
    rm -rf "$PROJECT_ROOT/api/dist"
    log_info "Removed dist directory"
fi

log_success "API deployed successfully!"
log_info "Function: $FUNCTION_NAME"
log_info "Region: $REGION"