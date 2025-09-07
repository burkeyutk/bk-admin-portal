# Environment Variables Management Guide

## Overview
This guide explains how to manage environment variables for the BK Admin Portal project using a branch-based deployment strategy. Each environment (dev, staging, prod) uses its own Git branch with a single `.env` file.

## Branch-Based Environment Strategy

Instead of multiple environment files, we use different Git branches for different environments:

```
bk-admin-portal/
├── dev/                    # Development branch
│   └── .env               # Development environment variables
├── staging/                # Staging branch  
│   └── .env               # Staging environment variables
└── prod/                   # Production branch
    └── .env               # Production environment variables
```

## File Structure

```
bk-admin-portal/
├── .env                    # Single environment file (current branch)
├── .env.example            # Template for environment variables
├── scripts/
│   ├── load_env.sh         # Environment loader script
│   ├── deploy.sh           # Main deployment script
│   └── ...
└── cloudformation/
    └── stack.yaml          # AWS infrastructure with Lambda environment variables
```

## Environment Variable Categories

### 1. AWS Configuration
- `AWS_REGION`: AWS region for deployment (default: us-east-1)
- `AWS_PROFILE`: AWS CLI profile to use (default: default)

### 2. Environment Settings
- `ENVIRONMENT`: Environment name (dev, staging, prod)
- `API_VERSION`: API version number
- `API_TIMEOUT`: API timeout in milliseconds

### 3. Domain Configuration (Optional)
- `DOMAIN_NAME`: Custom domain name for the application
- `CERTIFICATE_ARN`: ACM certificate ARN for HTTPS

### 4. Application Configuration
- `NODE_ENV`: Node.js environment (set automatically in Lambda)
- `DATABASE_URL`: Database connection string (when added)
- `JWT_SECRET`: JWT secret for authentication (when implemented)

## Usage

### Setting Environment Variables

1. **Copy the example file:**
   ```bash
   cp .env.example .env
   ```

2. **Edit environment-specific variables:**
   ```bash
   # Edit .env for current branch environment
   nano .env
   ```

3. **Load environment variables:**
   ```bash
   # Load current branch environment
   source scripts/load_env.sh
   
   # Or specify environment (overrides ENVIRONMENT variable)
   source scripts/load_env.sh staging
   ```

### Branch-Based Deployment

Each branch contains its own `.env` file with environment-specific configuration:

```bash
# Development branch
git checkout dev
# Edit .env for development settings
./scripts/deploy.sh

# Staging branch  
git checkout staging
# Edit .env for staging settings
./scripts/deploy.sh

# Production branch
git checkout prod
# Edit .env for production settings
./scripts/deploy.sh
```

## AWS Lambda Environment Variables

Environment variables for Lambda functions are configured in the CloudFormation template:

```yaml
# In cloudformation/stack.yaml
ApiLambdaFunction:
  Type: AWS::Lambda::Function
  Properties:
    Environment:
      Variables:
        NODE_ENV: production
        # Add your custom environment variables here
        DATABASE_URL: !Ref DatabaseUrl
        JWT_SECRET: !Ref JwtSecret
```

## Security Best Practices

### 1. Never Commit Sensitive Data
- Add `.env*` files to `.gitignore`
- Use `.env.example` as a template
- Store sensitive values in AWS Systems Manager Parameter Store or AWS Secrets Manager

### 2. Use AWS Secrets Manager for Sensitive Data
```bash
# Store a secret
aws secretsmanager create-secret \
  --name "bk-admin-portal/dev/database-url" \
  --secret-string "postgresql://user:pass@host:5432/db"

# Retrieve in Lambda
aws secretsmanager get-secret-value \
  --secret-id "bk-admin-portal/dev/database-url"
```

### 3. Environment-Specific Secrets
- Use different secret names for different environments
- Example: `bk-admin-portal/dev/jwt-secret`, `bk-admin-portal/prod/jwt-secret`

## Adding New Environment Variables

### 1. Update the Template
Add the new variable to `.env.example`:
```bash
# New service configuration
NEW_SERVICE_API_KEY=your_api_key_here
```

### 2. Update Branch Environment Files
Add the variable to each branch's `.env` file:
```bash
# In dev branch .env
NEW_SERVICE_API_KEY=dev_api_key

# In staging branch .env
NEW_SERVICE_API_KEY=staging_api_key

# In prod branch .env
NEW_SERVICE_API_KEY=prod_api_key
```

### 3. Update CloudFormation (if needed)
If the variable needs to be available in Lambda:
```yaml
ApiLambdaFunction:
  Properties:
    Environment:
      Variables:
        NODE_ENV: production
        NEW_SERVICE_API_KEY: !Ref NewServiceApiKey
```

### 4. Update Deployment Scripts
If the variable affects deployment:
```bash
# In deployment scripts
export NEW_SERVICE_API_KEY
```

## Troubleshooting

### Common Issues

1. **Environment file not found:**
   ```bash
   # Check if file exists
   ls -la .env
   
   # Create from template
   cp .env.example .env
   ```

2. **Variables not loading:**
   ```bash
   # Test the loader script
   ./scripts/load_env.sh
   
   # Check if variables are exported
   env | grep AWS_
   ```

3. **Wrong branch environment:**
   ```bash
   # Check current branch
   git branch
   
   # Switch to correct branch
   git checkout dev
   ```

4. **AWS credentials not working:**
   ```bash
   # Check AWS configuration
   aws configure list
   
   # Test credentials
   aws sts get-caller-identity --profile $AWS_PROFILE
   ```

## Examples

### Development Branch (.env)
```bash
# .env in dev branch
AWS_REGION=us-east-1
AWS_PROFILE=dev-profile
ENVIRONMENT=dev
API_VERSION=1.0.0
NODE_ENV=development
```

### Production Branch (.env)
```bash
# .env in prod branch
AWS_REGION=us-east-1
AWS_PROFILE=prod-profile
ENVIRONMENT=prod
API_VERSION=1.0.0
NODE_ENV=production
DOMAIN_NAME=admin.yourcompany.com
CERTIFICATE_ARN=arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012
```

This branch-based setup provides a clean, secure, and maintainable way to manage environment variables across different deployment environments while keeping each environment's configuration isolated in its own branch.
