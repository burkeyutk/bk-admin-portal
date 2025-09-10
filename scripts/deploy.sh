#!/bin/bash

# Complete Deployment Script for BK Admin Portal
# This script orchestrates the entire deployment process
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

# AWS configuration (can be set via environment variables or command line)
AWS_PROFILE="${AWS_PROFILE:-default}"
AWS_REGION="${AWS_REGION:-us-east-1}"

# Deployment options (can be set via environment variables)
DEPLOY_INFRASTRUCTURE="${DEPLOY_INFRASTRUCTURE:-true}"
DEPLOY_FRONTEND="${DEPLOY_FRONTEND:-true}"
DEPLOY_API="${DEPLOY_API:-true}"

# Optional parameters (can be set via environment variables)
DOMAIN_NAME="${DOMAIN_NAME:-}"
CERTIFICATE_ARN="${CERTIFICATE_ARN:-}"

# Cognito parameters (optional)
COGNITO_DOMAIN_PREFIX="${COGNITO_DOMAIN_PREFIX:-}"
COGNITO_CALLBACK_URL="${COGNITO_CALLBACK_URL:-}"
COGNITO_LOGOUT_URL="${COGNITO_LOGOUT_URL:-}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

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

log_step() {
    echo -e "${CYAN}[STEP]${NC} $1"
}

# Show usage information
show_usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Deploy BK Admin Portal to AWS using CloudFormation

OPTIONS:
    -e, --environment ENV     Environment name (dev, staging, prod) [default: dev]
    -p, --profile PROFILE     AWS profile to use [default: default]
    -r, --region REGION       AWS region [default: us-east-1]
    -d, --domain DOMAIN       Domain name for the application (optional)
    -c, --certificate ARN     ACM Certificate ARN for HTTPS (required if domain provided)
    --cognito-domain PREFIX   Cognito domain prefix for hosted UI (optional)
    --cognito-callback URL   Cognito callback URL (optional)
    --cognito-logout URL     Cognito logout URL (optional)
    --infrastructure-only      Deploy only infrastructure
    --frontend-only           Deploy only frontend
    --api-only                Deploy only API
    --skip-infrastructure     Skip infrastructure deployment
    --skip-frontend           Skip frontend deployment
    --skip-api                Skip API deployment
    -h, --help                Show this help message

EXAMPLES:
    # Deploy everything to dev environment
    $0

    # Deploy to production with custom domain
    $0 -e prod -d admin.example.com -c arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012

    # Deploy only infrastructure
    $0 --infrastructure-only

    # Deploy only frontend (assuming infrastructure exists)
    $0 --frontend-only

ENVIRONMENT VARIABLES:
    AWS_REGION                AWS region
    AWS_PROFILE               AWS profile
    ENVIRONMENT               Environment name
    DOMAIN_NAME               Domain name
    CERTIFICATE_ARN           ACM Certificate ARN
    COGNITO_DOMAIN_PREFIX     Cognito domain prefix
    COGNITO_CALLBACK_URL      Cognito callback URL
    COGNITO_LOGOUT_URL        Cognito logout URL
    DEPLOY_INFRASTRUCTURE     Deploy infrastructure (true/false)
    DEPLOY_FRONTEND           Deploy frontend (true/false)
    DEPLOY_API                Deploy API (true/false)
EOF
}

# Parse command line arguments
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -e|--environment)
                ENVIRONMENT="$2"
                shift 2
                ;;
            -p|--profile)
                AWS_PROFILE="$2"
                shift 2
                ;;
            -r|--region)
                AWS_REGION="$2"
                shift 2
                ;;
            -d|--domain)
                DOMAIN_NAME="$2"
                shift 2
                ;;
            -c|--certificate)
                CERTIFICATE_ARN="$2"
                shift 2
                ;;
            --cognito-domain)
                COGNITO_DOMAIN_PREFIX="$2"
                shift 2
                ;;
            --cognito-callback)
                COGNITO_CALLBACK_URL="$2"
                shift 2
                ;;
            --cognito-logout)
                COGNITO_LOGOUT_URL="$2"
                shift 2
                ;;
            --infrastructure-only)
                DEPLOY_INFRASTRUCTURE="true"
                DEPLOY_FRONTEND="false"
                DEPLOY_API="false"
                shift
                ;;
            --frontend-only)
                DEPLOY_INFRASTRUCTURE="false"
                DEPLOY_FRONTEND="true"
                DEPLOY_API="false"
                shift
                ;;
            --api-only)
                DEPLOY_INFRASTRUCTURE="false"
                DEPLOY_FRONTEND="false"
                DEPLOY_API="true"
                shift
                ;;
            --skip-infrastructure)
                DEPLOY_INFRASTRUCTURE="false"
                shift
                ;;
            --skip-frontend)
                DEPLOY_FRONTEND="false"
                shift
                ;;
            --skip-api)
                DEPLOY_API="false"
                shift
                ;;
            -h|--help)
                show_usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                show_usage
                exit 1
                ;;
        esac
    done
}

# Validate configuration
validate_config() {
    log_info "Validating configuration..."
    
    # Validate environment
    if [[ ! "$ENVIRONMENT" =~ ^(dev|staging|prod)$ ]]; then
        log_error "Invalid environment: $ENVIRONMENT. Must be one of: dev, staging, prod"
        exit 1
    fi
    
    # Validate domain and certificate
    if [[ -n "$DOMAIN_NAME" && -z "$CERTIFICATE_ARN" ]]; then
        log_error "Certificate ARN is required when domain name is provided"
        exit 1
    fi
    
    # Check if at least one component is being deployed
    if [[ "$DEPLOY_INFRASTRUCTURE" == "false" && "$DEPLOY_FRONTEND" == "false" && "$DEPLOY_API" == "false" ]]; then
        log_error "At least one component must be deployed"
        exit 1
    fi
    
    log_success "Configuration validation passed"
}

# Show deployment plan
show_deployment_plan() {
    log_info "Deployment Plan:"
    log_info "==============="
    log_info "Environment: $ENVIRONMENT"
    log_info "AWS Profile: $AWS_PROFILE"
    log_info "AWS Region: $AWS_REGION"
    
    if [[ -n "$DOMAIN_NAME" ]]; then
        log_info "Domain: $DOMAIN_NAME"
        log_info "Certificate: $CERTIFICATE_ARN"
    fi
    
    log_info ""
    log_info "Components to deploy:"
    
    if [[ "$DEPLOY_INFRASTRUCTURE" == "true" ]]; then
        log_info "  ✓ Infrastructure (CloudFormation stack)"
    else
        log_info "  ✗ Infrastructure (skipped)"
    fi
    
    if [[ "$DEPLOY_FRONTEND" == "true" ]]; then
        log_info "  ✓ Frontend (React Router app)"
    else
        log_info "  ✗ Frontend (skipped)"
    fi
    
    if [[ "$DEPLOY_API" == "true" ]]; then
        log_info "  ✓ API (Express.js Lambda)"
    else
        log_info "  ✗ API (skipped)"
    fi
    
    log_info ""
}

# Deploy infrastructure
deploy_infrastructure() {
    if [[ "$DEPLOY_INFRASTRUCTURE" == "true" ]]; then
        log_step "Deploying Infrastructure"
        
        export AWS_REGION AWS_PROFILE ENVIRONMENT DOMAIN_NAME CERTIFICATE_ARN COGNITO_DOMAIN_PREFIX COGNITO_CALLBACK_URL COGNITO_LOGOUT_URL
        bash "$SCRIPT_DIR/deploy_infrastructure.sh"
        
        log_success "Infrastructure deployment completed"
    else
        log_info "Skipping infrastructure deployment"
    fi
}

# Deploy frontend
deploy_frontend() {
    if [[ "$DEPLOY_FRONTEND" == "true" ]]; then
        log_step "Deploying Frontend"
        
        export AWS_REGION AWS_PROFILE ENVIRONMENT
        bash "$SCRIPT_DIR/deploy_frontend.sh"
        
        log_success "Frontend deployment completed"
    else
        log_info "Skipping frontend deployment"
    fi
}

# Deploy API
deploy_api() {
    if [[ "$DEPLOY_API" == "true" ]]; then
        log_step "Deploying API"
        
        export AWS_REGION AWS_PROFILE ENVIRONMENT
        bash "$SCRIPT_DIR/deploy_api.sh"
        
        log_success "API deployment completed"
    else
        log_info "Skipping API deployment"
    fi
}

# Show final information
show_final_info() {
    log_success "Deployment completed successfully!"
    log_info ""
    log_info "Next Steps:"
    
    if [[ "$DEPLOY_INFRASTRUCTURE" == "true" ]]; then
        log_info "1. Infrastructure is deployed and ready"
    fi
    
    if [[ "$DEPLOY_FRONTEND" == "true" || "$DEPLOY_API" == "true" ]]; then
        log_info "2. Application is deployed and accessible"
        
        # Try to get CloudFront URL
        local stack_name="bk-admin-portal-${ENVIRONMENT}"
        local cloudfront_url=$(aws cloudformation describe-stacks \
            --stack-name "$stack_name" \
            --profile "$AWS_PROFILE" \
            --region "$AWS_REGION" \
            --query "Stacks[0].Outputs[?OutputKey=='CloudFrontUrl'].OutputValue" \
            --output text 2>/dev/null || echo "")
        
        if [[ -n "$cloudfront_url" ]]; then
            log_info "   Application URL: $cloudfront_url"
        fi
    fi
    
    if [[ -n "$DOMAIN_NAME" ]]; then
        log_info "3. Update your DNS records to point to the CloudFront distribution"
    fi
    
    log_info "4. Test your application endpoints"
    log_info "5. Monitor CloudWatch logs for any issues"
}

# Main execution
main() {
    log_info "Starting BK Admin Portal deployment..."
    
    parse_arguments "$@"
    validate_config
    show_deployment_plan
    
    # Confirm deployment
    if [[ "$ENVIRONMENT" == "prod" ]]; then
        log_warning "You are about to deploy to PRODUCTION environment!"
        read -p "Are you sure you want to continue? (yes/no): " -r
        if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
            log_info "Deployment cancelled"
            exit 0
        fi
    fi
    
    # Execute deployments in order
    deploy_infrastructure
    deploy_frontend
    deploy_api
    
    show_final_info
}

# Run main function
main "$@"
