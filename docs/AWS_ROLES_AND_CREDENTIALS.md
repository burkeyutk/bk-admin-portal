# AWS Roles and Credentials - BK Admin Portal

## Overview

This document explains how the BK Admin Portal deployment system handles AWS authentication and role management.

## Current Authentication Method

The deployment system currently uses **direct AWS credentials** and does not support assumed roles or cross-account deployments.

### How It Works

1. **AWS Profile Configuration**: All deployment scripts use the `AWS_PROFILE` environment variable (defaults to `default`)
2. **Direct Credentials**: AWS CLI commands use `--profile "$AWS_PROFILE"` for authentication
3. **Single Account**: All resources are deployed to the same AWS account where credentials are configured

## Authentication Flow

```mermaid
graph TD
    A[User runs deployment script] --> B[Script checks AWS_PROFILE]
    B --> C[AWS CLI uses profile credentials]
    C --> D[CloudFormation creates resources]
    D --> E[Lambda functions deployed]
    E --> F[S3 assets uploaded]
    F --> G[CloudFront cache invalidated]
```

## Required AWS Permissions

The AWS credentials must have the following permissions:

### CloudFormation Permissions
- `cloudformation:*` - Full CloudFormation access
- `iam:*` - IAM role and policy management
- `lambda:*` - Lambda function management
- `s3:*` - S3 bucket and object management
- `apigateway:*` - API Gateway management
- `cloudfront:*` - CloudFront distribution management
- `logs:*` - CloudWatch logs access

### Specific Actions Required
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "cloudformation:*",
        "iam:*",
        "lambda:*",
        "s3:*",
        "apigateway:*",
        "cloudfront:*",
        "logs:*",
        "sts:GetCallerIdentity"
      ],
      "Resource": "*"
    }
  ]
}
```

## Configuration Methods

### 1. AWS CLI Configuration
```bash
# Configure default profile
aws configure

# Configure named profile
aws configure --profile my-profile

# Set profile for deployment
export AWS_PROFILE=my-profile
./scripts/deploy.sh
```

### 2. Environment Variables
```bash
# Set AWS credentials directly (long-term credentials)
export AWS_ACCESS_KEY_ID=AKIA...
export AWS_SECRET_ACCESS_KEY=...
export AWS_REGION=us-east-1

# Run deployment
./scripts/deploy.sh
```

#### Temporary Credentials (with Session Token)
```bash
# Set AWS credentials with session token (temporary credentials)
export AWS_ACCESS_KEY_ID=ASIA...
export AWS_SECRET_ACCESS_KEY=...
export AWS_SESSION_TOKEN=...
export AWS_REGION=us-east-1

# Run deployment
./scripts/deploy.sh
```

### 3. GitHub Actions
The GitHub Actions workflow uses repository secrets:
- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`
- `AWS_SESSION_TOKEN` (optional, for temporary credentials)

**Note:** The `AWS_SESSION_TOKEN` secret is optional. If you're using temporary credentials, add this secret to your repository. If you're using long-term credentials, you can omit this secret.

## Session Tokens and Temporary Credentials

### What is AWS_SESSION_TOKEN?

`AWS_SESSION_TOKEN` is used with temporary credentials obtained from:
- AWS STS `assume-role` operations
- AWS STS `get-session-token` operations
- AWS STS `assume-role-with-web-identity` operations
- AWS STS `assume-role-with-saml` operations

### How to Use Session Tokens

#### 1. Assume a Role Manually
```bash
# Assume a role and get temporary credentials
aws sts assume-role \
    --role-arn arn:aws:iam::123456789012:role/DeploymentRole \
    --role-session-name deployment-session

# Set the returned credentials
export AWS_ACCESS_KEY_ID=ASIA...
export AWS_SECRET_ACCESS_KEY=...
export AWS_SESSION_TOKEN=...
export AWS_REGION=us-east-1

# Run deployment
./scripts/deploy.sh
```

#### 2. Use AWS CLI Profile with Role
```bash
# Configure profile with role assumption
aws configure set role_arn arn:aws:iam::123456789012:role/DeploymentRole --profile deployment
aws configure set source_profile default --profile deployment

# Use the profile
export AWS_PROFILE=deployment
./scripts/deploy.sh
```

#### 3. Check if Session Token is Required
```bash
# Check current identity (will show if using temporary credentials)
aws sts get-caller-identity

# If using temporary credentials, you'll see:
# {
#   "UserId": "ASIA...:session-name",
#   "Account": "123456789012",
#   "Arn": "arn:aws:sts::123456789012:assumed-role/RoleName/session-name"
# }
```

### Session Token Requirements

- **Required**: When using temporary credentials from STS operations
- **Not Required**: When using long-term access keys (AKIA...)
- **Expiration**: Session tokens expire (typically 1-12 hours depending on the operation)
- **Security**: Session tokens provide additional security for temporary access

## Current Limitations

### ❌ Not Supported
- **Cross-account deployments**: Cannot deploy to different AWS accounts
- **Multi-account strategies**: Cannot use different accounts for different environments

### ✅ What Works
- **Single account deployments**: All environments in the same AWS account
- **Profile switching**: Can use different AWS profiles
- **Environment separation**: Uses CloudFormation stack names to separate environments
- **Temporary credentials**: Full support for `AWS_SESSION_TOKEN` with temporary credentials
- **Assumed roles**: Can use AWS profiles with role assumption

## Automatic Credential Detection

The deployment scripts now automatically detect and report the type of credentials being used:

### Credential Type Detection
- **Temporary Credentials**: When using `AWS_SESSION_TOKEN`, scripts will log "Using temporary credentials (session token detected)"
- **Long-term Credentials**: When using access keys without session token, scripts will log "Using long-term credentials"

### How It Works
The scripts check the `UserId` field from `aws sts get-caller-identity`:
- **ASIA...**: Indicates temporary credentials (session token in use)
- **AKIA...**: Indicates long-term credentials (no session token)

## Deployment Scripts Authentication

### Main Deployment Script (`deploy.sh`)
```bash
# Uses AWS_PROFILE environment variable
AWS_PROFILE="${AWS_PROFILE:-default}"

# Passes profile to sub-scripts
export AWS_REGION AWS_PROFILE ENVIRONMENT
bash "$SCRIPT_DIR/deploy_infrastructure.sh"
```

### Infrastructure Script (`deploy_infrastructure.sh`)
```bash
# Checks AWS credentials
if ! aws sts get-caller-identity --profile "$AWS_PROFILE" &> /dev/null; then
    log_error "AWS credentials not configured for profile '$AWS_PROFILE'"
    exit 1
fi

# Uses profile in all AWS CLI calls
aws cloudformation create-stack \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION" \
    ...
```

### API Deployment Script (`deploy_api.sh`)
```bash
# Gets resource names from CloudFormation
aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION" \
    ...

# Deploys Lambda function
aws lambda update-function-code \
    --function-name "$LAMBDA_FUNCTION_NAME" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION" \
    ...
```

### Frontend Deployment Script (`deploy_frontend.sh`)
```bash
# Uploads to S3
aws s3 sync "$client_dir" "s3://$STATIC_BUCKET/" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION" \
    ...

# Updates Lambda function
aws lambda update-function-code \
    --function-name "$LAMBDA_FUNCTION_NAME" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION" \
    ...
```

## CloudFormation Stack IAM Roles

The CloudFormation stack creates the following IAM roles:

### Frontend Lambda Role
```yaml
FrontendLambdaRole:
  Type: AWS::IAM::Role
  Properties:
    RoleName: !Sub 'bk-admin-portal-frontend-lambda-role-${Environment}'
    AssumeRolePolicyDocument:
      Version: '2012-10-17'
      Statement:
        - Effect: Allow
          Principal:
            Service: lambda.amazonaws.com
          Action: sts:AssumeRole
```

### API Lambda Role
```yaml
ApiLambdaRole:
  Type: AWS::IAM::Role
  Properties:
    RoleName: !Sub 'bk-admin-portal-api-lambda-role-${Environment}'
    AssumeRolePolicyDocument:
      Version: '2012-10-17'
      Statement:
        - Effect: Allow
          Principal:
            Service: lambda.amazonaws.com
          Action: sts:AssumeRole
```

## Troubleshooting Authentication Issues

### Common Issues

1. **"AWS credentials not configured"**
   ```bash
   # Check if profile exists
   aws configure list --profile my-profile
   
   # Configure profile
   aws configure --profile my-profile
   ```

2. **"Access Denied" errors**
   ```bash
   # Check current identity
   aws sts get-caller-identity --profile my-profile
   
   # Check permissions
   aws iam get-user --profile my-profile
   ```

3. **"Profile not found"**
   ```bash
   # List available profiles
   aws configure list-profiles
   
   # Use correct profile name
   export AWS_PROFILE=correct-profile-name
   ```

4. **"Session token required" or "Invalid session token"**
   ```bash
   # Check if you're using temporary credentials
   aws sts get-caller-identity
   
   # If using temporary credentials, ensure session token is set
   export AWS_SESSION_TOKEN=your-session-token
   
   # Or use a profile with role assumption
   aws configure set role_arn arn:aws:iam::123456789012:role/DeploymentRole --profile deployment
   export AWS_PROFILE=deployment
   ```

5. **"Session token expired"**
   ```bash
   # Re-assume the role to get new temporary credentials
   aws sts assume-role \
       --role-arn arn:aws:iam::123456789012:role/DeploymentRole \
       --role-session-name deployment-session
   
   # Update environment variables with new credentials
   export AWS_ACCESS_KEY_ID=ASIA...
   export AWS_SECRET_ACCESS_KEY=...
   export AWS_SESSION_TOKEN=...
   ```

### Debug Commands

```bash
# Check current AWS identity
aws sts get-caller-identity

# Check profile configuration
aws configure list

# Test CloudFormation access
aws cloudformation list-stacks --max-items 1

# Test S3 access
aws s3 ls

# Test Lambda access
aws lambda list-functions --max-items 1
```

## Future Enhancements

If cross-account or assumed role support is needed, the following changes would be required:

### 1. Deployment Scripts
- Add role assumption logic before AWS CLI calls
- Support temporary credentials from `aws sts assume-role`
- Add cross-account deployment options

### 2. GitHub Actions
- Use `aws-actions/configure-aws-credentials@v4` with `role-to-assume` parameter
- Support cross-account role assumptions

### 3. CloudFormation
- Add cross-account role assumptions if needed
- Support cross-account resource references

## Security Considerations

### Best Practices
- Use IAM roles instead of long-term access keys when possible
- Implement least privilege principle
- Use different profiles for different environments
- Regularly rotate access keys
- Monitor AWS CloudTrail for access patterns

### Current Security Model
- All resources created in the same AWS account
- Lambda functions use service-linked roles
- S3 buckets have appropriate access policies
- CloudFront uses Origin Access Identity (OAI)

## AWS Cognito Integration

The BK Admin Portal now includes comprehensive AWS Cognito support for user authentication and management.

### Cognito Resources Created

The CloudFormation stack creates the following Cognito resources:

#### 1. **Cognito User Pool**
- **Name**: `bk-admin-portal-users-{environment}`
- **Username**: Email-based authentication
- **Auto-verified**: Email verification required
- **Password Policy**: Strong password requirements (8+ chars, uppercase, lowercase, numbers, symbols)
- **Schema**: Email (required), Name (required), Family Name (optional)

#### 2. **Cognito User Pool Client**
- **Name**: `bk-admin-portal-client-{environment}`
- **Auth Flows**: SRP, Refresh Token, User Password
- **OAuth Scopes**: email, openid, profile
- **OAuth Flows**: implicit, code
- **Token Validity**: Access (1 hour), ID (1 hour), Refresh (30 days)

#### 3. **Cognito Identity Pool**
- **Name**: `bk-admin-portal-identity-{environment}`
- **Unauthenticated Access**: Disabled
- **Provider**: Cognito User Pool

#### 4. **Cognito User Pool Domain** (Optional)
- **Conditional**: Only created if `CognitoDomainPrefix` is provided
- **URL**: `{prefix}.auth.{region}.amazoncognito.com`

### Cognito Configuration Parameters

The following parameters can be configured during deployment:

| Parameter | Description | Required | Default |
|-----------|-------------|----------|---------|
| `CognitoDomainPrefix` | Domain prefix for hosted UI | No | - |
| `CognitoCallbackUrl` | OAuth callback URL | No | CloudFront URL + `/auth/callback` |
| `CognitoLogoutUrl` | OAuth logout URL | No | CloudFront URL + `/auth/logout` |

### Environment Variables

Cognito configuration is automatically provided to Lambda functions:

```bash
COGNITO_USER_POOL_ID=us-east-1_XXXXXXXXX
COGNITO_USER_POOL_CLIENT_ID=XXXXXXXXXXXXXXXXXXXXXXXXXX
COGNITO_IDENTITY_POOL_ID=us-east-1:xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
COGNITO_REGION=us-east-1
```

### Deployment Examples

#### Basic Deployment (No Custom Domain)
```bash
./scripts/deploy.sh -e dev
```

#### With Custom Cognito Domain
```bash
./scripts/deploy.sh -e dev \
  --cognito-domain myapp-auth \
  --cognito-callback https://myapp.com/auth/callback \
  --cognito-logout https://myapp.com/auth/logout
```

#### Using Environment Variables
```bash
export COGNITO_DOMAIN_PREFIX=myapp-auth
export COGNITO_CALLBACK_URL=https://myapp.com/auth/callback
export COGNITO_LOGOUT_URL=https://myapp.com/auth/logout
./scripts/deploy.sh -e dev
```

### Cognito Outputs

The CloudFormation stack provides the following Cognito-related outputs:

- `CognitoUserPoolId`: User Pool ID (exported as `bk-admin-portal-CognitoUserPoolId-{env}`)
- `CognitoUserPoolClientId`: User Pool Client ID (exported as `bk-admin-portal-CognitoUserPoolClientId-{env}`)
- `CognitoIdentityPoolId`: Identity Pool ID (exported as `bk-admin-portal-CognitoIdentityPoolId-{env}`)
- `CognitoUserPoolDomain`: User Pool Domain URL (exported as `bk-admin-portal-CognitoUserPoolDomain-{env}`)
- `CognitoHostedUIUrl`: Complete hosted UI login URL (exported as `bk-admin-portal-CognitoHostedUIUrl-{env}`)

### Accessing Cognito Information

#### From CloudFormation Stack
```bash
# Get User Pool ID
aws cloudformation describe-stacks \
  --stack-name bk-admin-portal-dev \
  --query "Stacks[0].Outputs[?OutputKey=='CognitoUserPoolId'].OutputValue" \
  --output text

# Get all Cognito outputs
aws cloudformation describe-stacks \
  --stack-name bk-admin-portal-dev \
  --query "Stacks[0].Outputs[?contains(OutputKey, 'Cognito')].[OutputKey,OutputValue]" \
  --output table
```

#### From Lambda Functions
```javascript
// Access Cognito configuration in Lambda
const userPoolId = process.env.COGNITO_USER_POOL_ID;
const clientId = process.env.COGNITO_USER_POOL_CLIENT_ID;
const identityPoolId = process.env.COGNITO_IDENTITY_POOL_ID;
const region = process.env.COGNITO_REGION;
```

### User Management

#### Creating Users
```bash
# Create a user in the User Pool
aws cognito-idp admin-create-user \
  --user-pool-id us-east-1_XXXXXXXXX \
  --username user@example.com \
  --user-attributes Name=email,Value=user@example.com Name=name,Value="John Doe" \
  --temporary-password TempPass123! \
  --message-action SUPPRESS
```

#### Listing Users
```bash
# List users in the User Pool
aws cognito-idp list-users \
  --user-pool-id us-east-1_XXXXXXXXX
```

#### Deleting Users
```bash
# Delete a user from the User Pool
aws cognito-idp admin-delete-user \
  --user-pool-id us-east-1_XXXXXXXXX \
  --username user@example.com
```

### Frontend Integration

#### React Router Integration
```javascript
// Example Cognito integration in React
import { CognitoUserPool, CognitoUser, AuthenticationDetails } from 'amazon-cognito-identity-js';

const userPool = new CognitoUserPool({
  UserPoolId: process.env.REACT_APP_COGNITO_USER_POOL_ID,
  ClientId: process.env.REACT_APP_COGNITO_CLIENT_ID
});

// Login
const authenticateUser = (username, password) => {
  const authenticationDetails = new AuthenticationDetails({
    Username: username,
    Password: password
  });

  const cognitoUser = new CognitoUser({
    Username: username,
    Pool: userPool
  });

  cognitoUser.authenticateUser(authenticationDetails, {
    onSuccess: (result) => {
      console.log('Login successful:', result);
    },
    onFailure: (err) => {
      console.error('Login failed:', err);
    }
  });
};
```

### Security Considerations

#### Best Practices
- **Password Policy**: Strong password requirements enforced
- **Email Verification**: Required for account activation
- **Token Expiration**: Short-lived access tokens (1 hour)
- **HTTPS Only**: All OAuth flows require HTTPS
- **CORS Configuration**: Properly configured for your domain

#### IAM Permissions
The Cognito Authenticated Role provides minimal permissions:
- Cognito Identity operations
- CloudWatch Logs access
- No AWS service access by default

### Troubleshooting Cognito

#### Common Issues

1. **"Invalid callback URL"**
   ```bash
   # Check callback URL configuration
   aws cognito-idp describe-user-pool-client \
     --user-pool-id us-east-1_XXXXXXXXX \
     --client-id XXXXXXXXXXXXXXXXXXXXXXXXXX
   ```

2. **"User not found"**
   ```bash
   # Check if user exists
   aws cognito-idp admin-get-user \
     --user-pool-id us-east-1_XXXXXXXXX \
     --username user@example.com
   ```

3. **"Token expired"**
   ```bash
   # Refresh token using refresh token
   aws cognito-idp admin-initiate-auth \
     --user-pool-id us-east-1_XXXXXXXXX \
     --client-id XXXXXXXXXXXXXXXXXXXXXXXXXX \
     --auth-flow REFRESH_TOKEN_AUTH \
     --auth-parameters REFRESH_TOKEN=your-refresh-token
   ```

### Monitoring and Logging

#### CloudWatch Logs
- **User Pool Logs**: `/aws/cognito/userpool/{user-pool-id}`
- **Identity Pool Logs**: `/aws/cognito/identitypool/{identity-pool-id}`

#### Metrics
- **SignIn Success Rate**: Monitor authentication success
- **Token Refresh Rate**: Monitor token usage patterns
- **User Registration Rate**: Track new user signups

## Related Documentation

- [Deployment Quick Reference](./DEPLOYMENT_QUICK_REFERENCE.md)
- [API Documentation](./API_README.md)
- [AWS CLI Configuration Guide](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-profiles.html)
- [AWS IAM Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
