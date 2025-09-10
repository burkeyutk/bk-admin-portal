#!/bin/bash

# CloudFormation Stack Deletion Script for BK Admin Portal
# This script safely deletes the existing stack before redeployment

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

# Show usage information
show_usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Safely delete BK Admin Portal CloudFormation stack

OPTIONS:
    -e, --environment ENV     Environment name (dev, staging, prod) [default: dev]
    -p, --profile PROFILE     AWS profile to use [default: default]
    -r, --region REGION       AWS region [default: us-east-1]
    --force                   Skip confirmation prompts
    --backup                  Create backup before deletion
    -h, --help                Show this help message

EXAMPLES:
    # Delete dev environment stack
    $0 -e dev

    # Delete with backup
    $0 -e dev --backup

    # Force delete without confirmation
    $0 -e dev --force

ENVIRONMENT VARIABLES:
    AWS_REGION                AWS region
    AWS_PROFILE               AWS profile
    ENVIRONMENT               Environment name
EOF
}

# Parse command line arguments
parse_arguments() {
    FORCE_DELETE="false"
    CREATE_BACKUP="false"
    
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
            --force)
                FORCE_DELETE="true"
                shift
                ;;
            --backup)
                CREATE_BACKUP="true"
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

# Check prerequisites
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
        exit 1
    fi
    
    # Check if stack exists
    if ! aws cloudformation describe-stacks --stack-name "$STACK_NAME" --profile "$AWS_PROFILE" --region "$AWS_REGION" &> /dev/null; then
        log_error "CloudFormation stack '$STACK_NAME' not found."
        exit 1
    fi
    
    log_success "Prerequisites check passed"
}

# Get stack information
get_stack_info() {
    log_info "Getting stack information..."
    
    STACK_STATUS=$(aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].StackStatus' \
        --output text)
    
    log_info "Stack Status: $STACK_STATUS"
    
    # Get resource count
    RESOURCE_COUNT=$(aws cloudformation list-stack-resources \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query 'StackResourceSummaries | length(@)')
    
    log_info "Resources in stack: $RESOURCE_COUNT"
}

# Create backup
create_backup() {
    if [[ "$CREATE_BACKUP" == "true" ]]; then
        log_info "Creating backup..."
        
        BACKUP_DIR="./backup-$(date +%Y%m%d-%H%M%S)"
        mkdir -p "$BACKUP_DIR"
        
        # Backup stack outputs
        aws cloudformation describe-stacks \
            --stack-name "$STACK_NAME" \
            --profile "$AWS_PROFILE" \
            --region "$AWS_REGION" \
            --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
            --output table > "$BACKUP_DIR/stack-outputs.txt"
        
        # Backup stack parameters
        aws cloudformation describe-stacks \
            --stack-name "$STACK_NAME" \
            --profile "$AWS_PROFILE" \
            --region "$AWS_REGION" \
            --query 'Stacks[0].Parameters[*].[ParameterKey,ParameterValue]' \
            --output table > "$BACKUP_DIR/stack-parameters.txt"
        
        # Backup S3 bucket contents if they exist
        STATIC_BUCKET=$(aws cloudformation describe-stacks \
            --stack-name "$STACK_NAME" \
            --profile "$AWS_PROFILE" \
            --region "$AWS_REGION" \
            --query "Stacks[0].Outputs[?OutputKey=='StaticAssetsBucketName'].OutputValue" \
            --output text 2>/dev/null || echo "")
        
        if [[ -n "$STATIC_BUCKET" ]]; then
            log_info "Backing up static assets from $STATIC_BUCKET..."
            aws s3 sync "s3://$STATIC_BUCKET/" "$BACKUP_DIR/static-assets/" --profile "$AWS_PROFILE" || log_warning "Failed to backup static assets"
        fi
        
        log_success "Backup created in: $BACKUP_DIR"
    fi
}

# Confirm deletion
confirm_deletion() {
    if [[ "$FORCE_DELETE" == "true" ]]; then
        return 0
    fi
    
    log_warning "You are about to delete the CloudFormation stack: $STACK_NAME"
    log_warning "This will permanently delete ALL resources in the stack!"
    log_warning "This action cannot be undone."
    
    echo ""
    log_info "Stack Information:"
    log_info "  Name: $STACK_NAME"
    log_info "  Environment: $ENVIRONMENT"
    log_info "  Status: $STACK_STATUS"
    log_info "  Resources: $RESOURCE_COUNT"
    echo ""
    
    read -p "Are you sure you want to continue? Type 'DELETE' to confirm: " -r
    if [[ ! $REPLY == "DELETE" ]]; then
        log_info "Deletion cancelled"
        exit 0
    fi
}

# Empty S3 buckets
empty_s3_buckets() {
    log_info "Emptying S3 buckets..."
    
    # Get S3 bucket names from stack outputs
    local static_bucket=$(aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query "Stacks[0].Outputs[?OutputKey=='StaticAssetsBucketName'].OutputValue" \
        --output text 2>/dev/null || echo "")
    
    local lambda_bucket=$(aws cloudformation describe-stacks \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION" \
        --query "Stacks[0].Outputs[?OutputKey=='LambdaCodeBucketName'].OutputValue" \
        --output text 2>/dev/null || echo "")
    
    # Function to safely empty a bucket with timeout protection
    empty_bucket_safely() {
        local bucket_name="$1"
        local bucket_type="$2"
        
        log_info "Emptying $bucket_type bucket: $bucket_name"
        
        # Check if bucket exists and has content
        if ! aws s3 ls "s3://$bucket_name" --profile "$AWS_PROFILE" &> /dev/null; then
            log_info "$bucket_type bucket is already empty or doesn't exist"
            return 0
        fi
        
        # Use timeout to prevent hanging (5 minutes max)
        if timeout 300 bash -c "
            # First try simple recursive delete
            log_info 'Attempting simple recursive delete...'
            aws s3 rm 's3://$bucket_name' --recursive --profile '$AWS_PROFILE' 2>/dev/null
            
            # Check if bucket is empty
            if ! aws s3 ls 's3://$bucket_name' --profile '$AWS_PROFILE' &> /dev/null; then
                log_success '$bucket_type bucket emptied successfully'
                exit 0
            fi
            
            # If still has content, try removing versions
            log_info 'Bucket still has content, removing versions...'
            
            # Remove all object versions
            aws s3api list-object-versions --bucket '$bucket_name' --profile '$AWS_PROFILE' --query 'Versions[].{Key:Key,VersionId:VersionId}' --output json | \
            jq -r '.[] | \"\(.Key) \(.VersionId)\"' | \
            while read -r key version_id; do
                if [[ -n \"\$key\" && -n \"\$version_id\" ]]; then
                    aws s3api delete-object --bucket '$bucket_name' --key \"\$key\" --version-id \"\$version_id\" --profile '$AWS_PROFILE' 2>/dev/null || true
                fi
            done
            
            # Remove delete markers
            aws s3api list-object-versions --bucket '$bucket_name' --profile '$AWS_PROFILE' --query 'DeleteMarkers[].{Key:Key,VersionId:VersionId}' --output json | \
            jq -r '.[] | \"\(.Key) \(.VersionId)\"' | \
            while read -r key version_id; do
                if [[ -n \"\$key\" && -n \"\$version_id\" ]]; then
                    aws s3api delete-object --bucket '$bucket_name' --key \"\$key\" --version-id \"\$version_id\" --profile '$AWS_PROFILE' 2>/dev/null || true
                fi
            done
            
            # Final cleanup
            aws s3 rm 's3://$bucket_name' --recursive --profile '$AWS_PROFILE' 2>/dev/null || true
            
            log_success '$bucket_type bucket emptied successfully'
        "; then
            log_success "$bucket_type bucket emptied successfully"
        else
            local exit_code=$?
            if [[ $exit_code -eq 124 ]]; then
                log_warning "$bucket_type bucket emptying timed out after 5 minutes"
                log_warning "You may need to manually empty the bucket: $bucket_name"
            else
                log_warning "Failed to empty $bucket_type bucket: $bucket_name"
            fi
        fi
    }
    
    # Empty static assets bucket
    if [[ -n "$static_bucket" ]]; then
        empty_bucket_safely "$static_bucket" "static assets"
    fi
    
    # Empty lambda code bucket
    if [[ -n "$lambda_bucket" ]]; then
        empty_bucket_safely "$lambda_bucket" "lambda code"
    fi
}

# Delete the stack
delete_stack() {
    log_info "Deleting CloudFormation stack: $STACK_NAME"
    
    aws cloudformation delete-stack \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION"
    
    log_info "Stack deletion initiated. Waiting for completion..."
    
    # Wait for deletion to complete
    aws cloudformation wait stack-delete-complete \
        --stack-name "$STACK_NAME" \
        --profile "$AWS_PROFILE" \
        --region "$AWS_REGION"
    
    log_success "Stack deletion completed successfully!"
}

# Check for deletion failures
check_deletion_status() {
    log_info "Checking deletion status..."
    
    # Check if stack still exists
    if aws cloudformation describe-stacks --stack-name "$STACK_NAME" --profile "$AWS_PROFILE" --region "$AWS_REGION" &> /dev/null; then
        log_error "Stack still exists. Deletion may have failed."
        log_info "Check the CloudFormation console for details."
        exit 1
    else
        log_success "Stack successfully deleted"
    fi
}

# Main execution
main() {
    log_info "Starting CloudFormation stack deletion..."
    log_info "Environment: $ENVIRONMENT"
    log_info "Stack Name: $STACK_NAME"
    log_info "AWS Profile: $AWS_PROFILE"
    log_info "AWS Region: $AWS_REGION"
    
    parse_arguments "$@"
    check_prerequisites
    get_stack_info
    create_backup
    confirm_deletion
    empty_s3_buckets
    delete_stack
    check_deletion_status
    
    log_success "Stack deletion process completed!"
}

# Run main function
main "$@"
