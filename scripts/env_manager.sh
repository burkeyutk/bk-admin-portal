#!/bin/bash

# Environment Variables Manager for BK Admin Portal
# Quick reference script for managing environment variables
# Uses branch-based environment strategy with single .env file per branch

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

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

# Show help
show_help() {
    echo "Environment Variables Manager for BK Admin Portal"
    echo "Uses branch-based environment strategy with single .env file per branch"
    echo ""
    echo "Usage: $0 <command> [environment]"
    echo ""
    echo "Commands:"
    echo "  list                    List current branch environment file"
    echo "  show [env]              Show variables for current branch (or specified env)"
    echo "  edit                    Edit current branch .env file"
    echo "  create                  Create .env file from template"
    echo "  load [env]              Load environment variables"
    echo "  test [env]              Test environment configuration"
    echo "  help                    Show this help message"
    echo ""
    echo "Note: Each branch should have its own .env file with environment-specific configuration"
    echo ""
    echo "Examples:"
    echo "  $0 list"
    echo "  $0 show dev"
    echo "  $0 edit staging"
    echo "  $0 load prod"
}

# List current branch environment file
list_env_files() {
    log_info "Current branch environment file:"
    echo ""
    
    if [[ -f "$PROJECT_ROOT/.env.example" ]]; then
        echo "  📄 .env.example (template)"
    fi
    
    if [[ -f "$PROJECT_ROOT/.env" ]]; then
        echo "  ✅ .env (current branch)"
    else
        echo "  ❌ .env (missing - create from template)"
    fi
    
    echo ""
    echo "Note: Each branch should have its own .env file"
}

# Show environment variables
show_env() {
    local env="${1:-}"
    local env_file="$PROJECT_ROOT/.env"
    
    if [[ ! -f "$env_file" ]]; then
        log_error "Environment file $env_file not found"
        log_info "Create it from template: $0 create"
        return 1
    fi
    
    log_info "Environment variables for current branch:"
    echo ""
    
    # Load and display variables
    source "$SCRIPT_DIR/load_env.sh" "${env:-dev}"
}

# Edit environment file
edit_env() {
    local env_file="$PROJECT_ROOT/.env"
    
    if [[ ! -f "$env_file" ]]; then
        log_warning "Environment file $env_file not found. Creating from template..."
        cp "$PROJECT_ROOT/.env.example" "$env_file"
        log_success "Created $env_file from template"
    fi
    
    log_info "Opening $env_file for editing..."
    ${EDITOR:-nano} "$env_file"
}

# Create new environment file
create_env() {
    local env_file="$PROJECT_ROOT/.env"
    
    if [[ -f "$env_file" ]]; then
        log_warning "Environment file $env_file already exists"
        read -p "Overwrite? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "Cancelled"
            return 0
        fi
    fi
    
    if [[ ! -f "$PROJECT_ROOT/.env.example" ]]; then
        log_error "Template file .env.example not found"
        return 1
    fi
    
    cp "$PROJECT_ROOT/.env.example" "$env_file"
    
    log_success "Created $env_file"
    log_info "You can now edit it with: $0 edit"
}

# Load environment variables
load_env() {
    local env="${1:-dev}"
    log_info "Loading environment variables for current branch..."
    source "$SCRIPT_DIR/load_env.sh" "$env"
}

# Test environment configuration
test_env() {
    local env="${1:-dev}"
    local env_file="$PROJECT_ROOT/.env"
    
    if [[ ! -f "$env_file" ]]; then
        log_error "Environment file $env_file not found"
        log_info "Create it from template: $0 create"
        return 1
    fi
    
    log_info "Testing environment configuration for current branch..."
    
    # Load environment variables
    source "$SCRIPT_DIR/load_env.sh" "$env"
    
    # Test AWS credentials
    log_info "Testing AWS credentials..."
    if aws sts get-caller-identity --profile "$AWS_PROFILE" &> /dev/null; then
        log_success "AWS credentials are valid"
    else
        log_error "AWS credentials are invalid or not configured"
        return 1
    fi
    
    # Test CloudFormation stack
    log_info "Testing CloudFormation stack..."
    local stack_name="bk-admin-portal-${ENVIRONMENT}"
    if aws cloudformation describe-stacks --stack-name "$stack_name" --profile "$AWS_PROFILE" --region "$AWS_REGION" &> /dev/null; then
        log_success "CloudFormation stack '$stack_name' exists"
    else
        log_warning "CloudFormation stack '$stack_name' not found"
    fi
    
    log_success "Environment configuration test completed"
}

# Main function
main() {
    local command="${1:-help}"
    local environment="${2:-}"
    
    case "$command" in
        "list")
            list_env_files
            ;;
        "show")
            if [[ -z "$environment" ]]; then
                log_error "Environment required for 'show' command"
                show_help
                exit 1
            fi
            show_env "$environment"
            ;;
        "edit")
            edit_env
            ;;
        "create")
            create_env
            ;;
        "load")
            load_env "$environment"
            ;;
        "test")
            test_env "$environment"
            ;;
        "help"|"-h"|"--help")
            show_help
            ;;
        *)
            log_error "Unknown command: $command"
            show_help
            exit 1
            ;;
    esac
}

# Run main function
main "$@"
