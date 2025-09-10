# BK Admin Portal - Quick Deployment Reference

## 🚀 Quick Start Commands

### Deploy Everything
```bash
# Development
./scripts/deploy.sh

# Production
./scripts/deploy.sh -e prod

# With custom domain
DOMAIN_NAME=admin.example.com CERTIFICATE_ARN=arn:aws:acm:... ./scripts/deploy.sh -e prod
```

### Deploy Individual Components
```bash
# Infrastructure only
./scripts/deploy.sh --infrastructure-only

# Frontend only
./scripts/deploy.sh --frontend-only

# API only
./scripts/deploy.sh --api-only
```

## 📋 Prerequisites Checklist

- [ ] AWS CLI installed and configured
- [ ] Node.js 20.x installed
- [ ] jq installed
- [ ] AWS credentials with sufficient permissions
- [ ] Git repository cloned

## 🔧 Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `ENVIRONMENT` | Environment name (dev/staging/prod) | `dev` |
| `AWS_PROFILE` | AWS profile to use | `default` |
| `AWS_REGION` | AWS region | `us-east-1` |
| `DOMAIN_NAME` | Custom domain name (optional) | - |
| `CERTIFICATE_ARN` | ACM certificate ARN (required if domain) | - |

**Note:** This project uses a CloudFormation-only deployment strategy. All deployment configuration comes from CloudFormation stack outputs.

## 📁 File Structure

```
bk-admin-portal/
├── cloudformation/
│   ├── stack.yaml              # Main infrastructure template
├── scripts/
│   ├── deploy.sh               # Main deployment orchestrator
│   ├── deploy_infrastructure.sh # Infrastructure deployment
│   ├── deploy_frontend.sh   # Frontend deployment
│   ├── deploy_api.sh        # API deployment
│   └── delete_stack.sh         # Stack cleanup script
└── docs/DEPLOYMENT_QUICK_REFERENCE.md  # This file
```

## 🏗️ AWS Resources Created

### CloudFormation Stack: `bk-admin-portal-{environment}`

**S3 Buckets:**
- `bk-admin-portal-static-{env}-{account}` - Static assets
- `bk-admin-portal-lambda-code-{env}-{account}` - Lambda code artifacts

**Lambda Functions:**
- `bk-admin-portal-frontend-{env}` - React Router SSR
- `bk-admin-portal-api-{env}` - Express.js API

**Other Resources:**
- API Gateway REST API
- CloudFront Distribution
- IAM Roles and Policies
- CloudWatch Log Groups
- Cognito User Pool and Identity Pool

## 🔍 Useful Commands

### Check Stack Status
```bash
aws cloudformation describe-stacks --stack-name bk-admin-portal-dev
```

### View Stack Outputs
```bash
aws cloudformation describe-stacks \
  --stack-name bk-admin-portal-dev \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table
```

### Test API Health
```bash
# Get API URL from stack outputs
API_URL=$(aws cloudformation describe-stacks \
  --stack-name bk-admin-portal-dev \
  --query "Stacks[0].Outputs[?OutputKey=='ApiGatewayUrl'].OutputValue" \
  --output text)

curl $API_URL/health
curl $API_URL/status
```

### View Lambda Logs
```bash
aws logs tail /aws/lambda/bk-admin-portal-frontend --follow
aws logs tail /aws/lambda/bk-admin-portal-api --follow
```

### Invalidate CloudFront Cache
```bash
DISTRIBUTION_ID=$(aws cloudformation describe-stacks \
  --stack-name bk-admin-portal-dev \
  --query "Stacks[0].Outputs[?OutputKey=='CloudFrontDistributionId'].OutputValue" \
  --output text)

aws cloudfront create-invalidation \
  --distribution-id $DISTRIBUTION_ID \
  --paths "/*"
```

## 🚨 Troubleshooting

### Common Issues

1. **Stack deployment fails**
   - Check AWS permissions
   - Verify template syntax
   - Check for resource name conflicts

2. **Lambda function not updating**
   - Check S3 bucket permissions
   - Verify Lambda role has S3 access
   - Check CloudWatch logs for errors

3. **CloudFront not serving latest content**
   - Create invalidation
   - Check S3 bucket policy
   - Verify CloudFront origin configuration

4. **API Gateway CORS errors**
   - Check Lambda function CORS headers
   - Verify API Gateway CORS configuration

### Debug Commands

```bash
# Check AWS credentials
aws sts get-caller-identity

# Validate CloudFormation template
aws cloudformation validate-template --template-body file://cloudformation/stack.yaml

# Check Lambda function status
aws lambda get-function --function-name bk-admin-portal-frontend

# List S3 bucket contents
aws s3 ls s3://bk-admin-portal-static-dev-123456789012/
```

## 📞 Support

- Check CloudWatch logs for errors
- Review AWS CloudFormation console for stack events
- Consult `docs/DEPLOYMENT_QUICK_REFERENCE.md` for detailed documentation