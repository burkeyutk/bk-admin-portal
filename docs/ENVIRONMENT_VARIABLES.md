# Environment Variables Management Guide

## Overview
This guide explains how to manage environment variables for the BK Admin Portal project using a **CloudFormation-only approach**. All deployment configuration comes from CloudFormation stack outputs - no local `.env` files are used for deployment.

## CloudFormation-Only Strategy

The project uses CloudFormation stacks to manage AWS resources, and **all deployment configuration comes from these stack outputs**:

```
CloudFormation Stack Outputs → Deployment Scripts → AWS Resources
```

### Key Principles:
1. **Deployment scripts use only CloudFormation outputs** - no `.env` files
2. **`.env` files are for local development only** - not used in deployment
3. **AWS resource names come from CloudFormation** (S3 buckets, Lambda functions, etc.)
4. **Application secrets** should use AWS Secrets Manager or Parameter Store
5. **Deployment parameters** are passed via environment variables or command line

## File Structure

```
bk-admin-portal/
├── .env                    # Local development only (not used in deployment)
├── .env.example            # Template for local development
├── scripts/
│   ├── load_env.sh         # CloudFormation-only for deployment
│   ├── deploy.sh           # Main deployment script
│   └── ...
└── cloudformation/
    └── stack.yaml          # AWS infrastructure with outputs
```

## Environment Variable Categories

### 1. CloudFormation-Managed (from stack outputs)
These come automatically from your CloudFormation stack:
- `STATIC_BUCKET` - S3 bucket for static assets
- `LAMBDA_CODE_BUCKET` - S3 bucket for Lambda code
- `FRONTEND_LAMBDA_FUNCTION` - Frontend Lambda function name
- `API_LAMBDA_FUNCTION` - API Lambda function name
- `API_GATEWAY_URL` - API Gateway endpoint URL
- `CLOUDFRONT_DISTRIBUTION_ID` - CloudFront distribution ID
- `CLOUDFRONT_URL` - CloudFront distribution URL

### 2. Deployment Configuration (environment variables)
These are set via environment variables or command line:
- `AWS_REGION` - AWS region for deployment (default: us-east-1)
- `AWS_PROFILE` - AWS CLI profile to use (default: default)
- `ENVIRONMENT` - Environment name (dev, staging, prod)

### 3. Local Development (in .env files)
These are for local development only:
- `NODE_ENV` - Node.js environment (development/production)
- `PORT` - Local development server port
- `ASSET_BASE_URL` - Base URL for assets in local builds

### 4. Application Secrets (AWS Secrets Manager)
These should be stored securely:
- `DATABASE_URL` - Database connection string
- `JWT_SECRET` - JWT secret for authentication
- `EXTERNAL_API_KEY` - External service API keys

## Usage

### Deployment (CloudFormation-Only)

Deployment scripts get all configuration from CloudFormation:

```bash
# Deploy infrastructure first
./scripts/deploy_infrastructure.sh dev

# Deploy applications (uses CloudFormation outputs only)
./scripts/deploy_frontend_cf.sh dev
./scripts/deploy_api_cf.sh dev

# Or deploy everything
./scripts/deploy.sh dev
```

**No `.env` files are used in deployment!**

### Local Development

For local development, use the `.env` file:

```bash
# Copy template
cp .env.example .env

# Edit for local development
nano .env

# Load for local development
source scripts/load_env.sh dev development
```

### Setting Deployment Parameters

Set deployment parameters via environment variables:

```bash
# Set AWS configuration
export AWS_REGION=us-east-1
export AWS_PROFILE=my-profile

# Set optional parameters
export DOMAIN_NAME=admin.mycompany.com
export CERTIFICATE_ARN=arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012

# Deploy
./scripts/deploy_infrastructure.sh dev
```

## AWS Lambda Environment Variables

Lambda environment variables are configured in the CloudFormation template:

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

### 1. Use AWS Secrets Manager for Sensitive Data
```bash
# Store a secret
aws secretsmanager create-secret \
  --name "bk-admin-portal/dev/database-url" \
  --secret-string "postgresql://user:pass@host:5432/db"

# Retrieve in Lambda
aws secretsmanager get-secret-value \
  --secret-id "bk-admin-portal/dev/database-url"
```

### 2. Environment-Specific Secrets
- Use different secret names for different environments
- Example: `bk-admin-portal/dev/jwt-secret`, `bk-admin-portal/prod/jwt-secret`

### 3. Never Commit Sensitive Data
- Add `.env*` files to `.gitignore`
- Use `.env.example` as a template
- Store sensitive values in AWS Systems Manager Parameter Store or AWS Secrets Manager

## Adding New Environment Variables

### 1. For CloudFormation-Managed Resources
Add outputs to your CloudFormation template:
```yaml
# In cloudformation/stack.yaml
Outputs:
  NewResourceName:
    Description: 'New resource name'
    Value: !Ref NewResource
    Export:
      Name: !Sub '${Environment}-NewResourceName'
```

### 2. For Local Development
Add to `.env.example`:
```bash
# New local development variable
NEW_LOCAL_VAR=default_value
```

### 3. For Application Secrets
Use AWS Secrets Manager:
```bash
# Store secret
aws secretsmanager create-secret \
  --name "bk-admin-portal/dev/new-secret" \
  --secret-string "secret-value"
```

## Troubleshooting

### Common Issues

1. **CloudFormation stack not found:**
   ```bash
   # Check if stack exists
   aws cloudformation describe-stacks --stack-name bk-admin-portal-dev
   
   # Deploy infrastructure first
   ./scripts/deploy_infrastructure.sh dev
   ```

2. **Environment variables not loading:**
   ```bash
   # Test the loader script
   ./scripts/load_env.sh dev deployment
   
   # Check CloudFormation outputs
   aws cloudformation describe-stacks --stack-name bk-admin-portal-dev --query "Stacks[0].Outputs"
   ```

3. **AWS credentials not working:**
   ```bash
   # Check AWS configuration
   aws configure list
   
   # Test credentials
   aws sts get-caller-identity --profile $AWS_PROFILE
   ```

4. **Local development issues:**
   ```bash
   # Check .env file exists
   ls -la .env
   
   # Create from template
   cp .env.example .env
   
   # Load for development
   source scripts/load_env.sh dev development
   ```

## Examples

### Deployment Commands
```bash
# Deploy infrastructure
./scripts/deploy_infrastructure.sh dev

# Deploy with custom domain
DOMAIN_NAME=admin.mycompany.com CERTIFICATE_ARN=arn:aws:acm:... ./scripts/deploy_infrastructure.sh prod

# Deploy applications
./scripts/deploy_frontend_cf.sh dev
./scripts/deploy_api_cf.sh dev
```

### Local Development
```bash
# .env for local development
AWS_REGION=us-east-1
AWS_PROFILE=dev-profile
ENVIRONMENT=dev
NODE_ENV=development
PORT=3000
```

### CloudFormation Outputs (automatically loaded)
```bash
# These come from CloudFormation stack outputs
STATIC_BUCKET=dev-bk-admin-static-123456789012
LAMBDA_CODE_BUCKET=dev-bk-lambda-code-123456789012
FRONTEND_LAMBDA_FUNCTION=dev-bk-admin-frontend
API_LAMBDA_FUNCTION=dev-bk-admin-api
API_GATEWAY_URL=https://abc123.execute-api.us-east-1.amazonaws.com/dev
CLOUDFRONT_URL=https://d1234567890.cloudfront.net
```
