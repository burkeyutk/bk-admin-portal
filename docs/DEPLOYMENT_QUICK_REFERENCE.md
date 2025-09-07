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

**Note:** This project uses a CloudFormation-only deployment strategy. All deployment configuration comes from CloudFormation stack outputs. Local `.env` files are only used for development.

## 📁 File Structure

```
bk-admin-portal/
├── cloudformation/
│   ├── stack.yaml              # Main infrastructure template
│   └── cicd-pipeline.yaml      # CI/CD pipeline template
├── scripts/
│   ├── deploy.sh               # Main deployment orchestrator
│   ├── deploy_infrastructure.sh # Infrastructure deployment
│   ├── deploy_frontend_cf.sh   # Frontend deployment
│   ├── deploy_api_cf.sh        # API deployment
│   ├── load_env.sh             # Environment loader
│   └── demo_cf_only.sh         # CloudFormation demo
├── .github/workflows/
│   └── deploy.yml              # GitHub Actions workflow
└── docs/DEPLOYMENT_QUICK_REFERENCE.md  # This file
```

## 🏗️ AWS Resources Created

### CloudFormation Stack: `bk-admin-portal-{environment}`

**S3 Buckets:**
- `{env}-bk-admin-static-{account}` - Static assets
- `{env}-bk-lambda-code-{account}` - Lambda code artifacts

**Lambda Functions:**
- `{env}-bk-admin-frontend` - React Router SSR
- `{env}-bk-admin-api` - Express.js API

**Other Resources:**
- API Gateway REST API
- CloudFront Distribution
- IAM Roles and Policies
- CloudWatch Log Groups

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
```

### View Lambda Logs
```bash
aws logs tail /aws/lambda/bk-admin-frontend --follow
aws logs tail /aws/lambda/bk-admin-api --follow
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
aws lambda get-function --function-name bk-admin-frontend

# List S3 bucket contents
aws s3 ls s3://dev-bk-admin-static-123456789012/
```

## 💰 Cost Estimation

**Monthly costs for moderate usage:**
- Lambda: $5-20
- S3: $1-5
- CloudFront: $1-10
- API Gateway: $3.50 per million requests
- CloudWatch: $1-5

**Total: ~$10-45/month**

## 🔐 Security Notes

- S3 buckets are private by default
- CloudFront uses HTTPS
- Lambda functions have minimal IAM permissions
- API Gateway supports throttling and API keys

## 📞 Support

- Check CloudWatch logs for errors
- Review AWS CloudFormation console for stack events
- Consult `docs/DEPLOYMENT_QUICK_REFERENCE.md` for detailed documentation
- Create GitHub issue for bugs or questions
