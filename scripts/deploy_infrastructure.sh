#!/bin/bash

# CloudFormation Stack Deployment Script for BK Admin Portal
# This script deploys the complete infrastructure stack
# All configuration comes from CloudFormation parameters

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

# Stack Configuration
STACK_NAME="bk-admin-portal-${ENVIRONMENT}"
TEMPLATE_FILE="cloudformation/stack.yaml"
CAPABILITIES="CAPABILITY_NAMED_IAM"

# Optional Parameters (can be set via environment variables)
DOMAIN_NAME="${DOMAIN_NAME:-}"
CERTIFICATE_ARN="${CERTIFICATE_ARN:-}"

# Cognito parameters (optional)
COGNITO_DOMAIN_PREFIX="${COGNITO_DOMAIN_PREFIX:-}"
COGNITO_CALLBACK_URL="${COGNITO_CALLBACK_URL:-}"
COGNITO_LOGOUT_URL="${COGNITO_LOGOUT_URL:-}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

############################################
# UTILITY FUNCTIONS
############################################
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if AWS CLI is available
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed. Please install it first."
        exit 1
    fi
    
    if ! command -v jq &> /dev/null; then
        log_error "jq is not installed. Please install it first."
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
    
    log_success "Prerequisites check passed"
}

# Validate CloudFormation template
validate_template() {
    log_info "Validating CloudFormation template..."
    
    if [[ ! -f "$TEMPLATE_FILE" ]]; then
        log_error "Template file not found: $TEMPLATE_FILE"
        exit 1
    fi
    
    aws cloudformation validate-template \
        --template-body "file://$TEMPLATE_FILE" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" >/dev/null
    
    log_success "Template validation passed"
}

# Check if stack exists
stack_exists() {
    aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" &> /dev/null
}

# Get stack status
get_stack_status() {
    aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].StackStatus' \
        --output text 2>/dev/null || echo "NOT_FOUND"
}

# Wait for stack operation to complete
wait_for_stack() {
    local operation="$1"
    log_info "Waiting for stack $operation to complete..."
    
    aws cloudformation wait "stack-${operation}-complete" \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION"
    
    local status=$(get_stack_status)
    if [[ "$status" == *"COMPLETE" ]]; then
        log_success "Stack $operation completed successfully"
    else
        log_error "Stack $operation failed with status: $status"
        exit 1
    fi
}

# Deploy the stack
deploy_stack() {
    log_info "Deploying CloudFormation stack: $STACK_NAME"
    
    # Build parameters
    local parameters="ParameterKey=Environment,ParameterValue=$ENVIRONMENT"
    
    if [[ -n "$DOMAIN_NAME" ]]; then
        parameters="$parameters ParameterKey=DomainName,ParameterValue=$DOMAIN_NAME"
    fi
    
    if [[ -n "$CERTIFICATE_ARN" ]]; then
        parameters="$parameters ParameterKey=CertificateArn,ParameterValue=$CERTIFICATE_ARN"
    fi
    
    if [[ -n "$COGNITO_DOMAIN_PREFIX" ]]; then
        parameters="$parameters ParameterKey=CognitoDomainPrefix,ParameterValue=$COGNITO_DOMAIN_PREFIX"
    fi
    
    if [[ -n "$COGNITO_CALLBACK_URL" ]]; then
        parameters="$parameters ParameterKey=CognitoCallbackUrl,ParameterValue=$COGNITO_CALLBACK_URL"
    fi
    
    if [[ -n "$COGNITO_LOGOUT_URL" ]]; then
        parameters="$parameters ParameterKey=CognitoLogoutUrl,ParameterValue=$COGNITO_LOGOUT_URL"
    fi
    
    if stack_exists; then
        log_info "Stack exists, updating..."
        aws cloudformation update-stack \
            --stack-name "$STACK_NAME" \
            --template-body "file://$TEMPLATE_FILE" \
            --parameters $parameters \
            --capabilities "$CAPABILITIES" \
            --profile "$AWS_PROFILE" \
            --region "$AWS_REGION"
        
        wait_for_stack "update"
    else
        log_info "Stack does not exist, creating..."
        aws cloudformation create-stack \
            --stack-name "$STACK_NAME" \
            --template-body "file://$TEMPLATE_FILE" \
            --parameters $parameters \
            --capabilities "$CAPABILITIES" \
            --profile "$AWS_PROFILE" \
            --region "$AWS_REGION"
        
        wait_for_stack "create"
    fi
}

# Display stack outputs
show_outputs() {
    log_info "Stack outputs:"
    aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
        --output table
}

# Main execution
main() {
    log_info "Starting CloudFormation deployment..."
    log_info "Environment: $ENVIRONMENT"
    log_info "Stack Name: $STACK_NAME"
    log_info "AWS Profile: $AWS_PROFILE"
    log_info "AWS Region: $AWS_REGION"
    
    check_prerequisites
    validate_template
    deploy_stack
    show_outputs
    
    log_success "CloudFormation deployment completed successfully!"
    log_info "Next steps:"
    log_info "1. Deploy your application code using the deployment scripts"
    log_info "2. Update your DNS records to point to the CloudFront distribution"
    log_info "3. Test your application endpoints"
}

# Run main function
main "$@"
