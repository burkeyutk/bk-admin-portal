#!/usr/bin/env bash
set -euo pipefail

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

############################################
# CONFIG — update these for your environment
############################################
# AWS
AWS_REGION="${AWS_REGION:-us-east-1}"
AWS_PROFILE="${AWS_PROFILE:-default}"

# Lambda
LAMBDA_FUNCTION_NAME="${LAMBDA_FUNCTION_NAME:-bk-admin-ssr}"
USE_S3_FOR_LAMBDA_CODE="${USE_S3_FOR_LAMBDA_CODE:-false}"
LAMBDA_CODE_BUCKET="${LAMBDA_CODE_BUCKET:-bk-lambda-code-artifacts}"
LAMBDA_CODE_PREFIX="${LAMBDA_CODE_PREFIX:-lambda-artifacts}"
STATIC_BUCKET="${STATIC_BUCKET:-bk-admin-static}"
STATIC_PREFIX="${STATIC_PREFIX:-}"          # e.g. web, app, prod, etc.
CLOUDFRONT_DISTRIBUTION_ID="${CLOUDFRONT_DISTRIBUTION_ID:-E3GINB13MVXUT5}"

# Build commands/paths
# RR build should output both client & server bundles under ./build/
BUILD_CMD="${BUILD_CMD:-npm run frontend:build}"
SERVER_ENTRY_REL="${SERVER_ENTRY_REL:-./build/server/index.js}"  # what the Lambda handler will import
SERVER_RUNTIME_FILE="${SERVER_RUNTIME_FILE:-index.js}"           # Lambda entry (e.g., wrapper that imports build/server)

# Cache headers for static assets
CACHE_CONTROL_IMMUTABLE="public, max-age=31536000, immutable"
CACHE_CONTROL_HTML="no-cache, no-store, must-revalidate"

############################################
# PREREQUISITES CHECK
############################################
need() {
  command -v "$1" >/dev/null 2>&1 || { echo "❌ Missing required command: $1"; exit 1; }
}
need aws
need zip
need npm
need node
need rsync

echo "➡️  Using AWS profile: $AWS_PROFILE, region: $AWS_REGION"
aws sts get-caller-identity --profile "$AWS_PROFILE" >/dev/null

############################################
# CLEAN & INSTALL (dev deps for build)
############################################
echo "🧹 Cleaning previous artifacts…"
rm -rf ./node_modules ./.parcel-cache ./dist_lambda ./dist_zip ./build || true
mkdir -p ./dist_lambda ./dist_zip

echo "📦 Installing development dependencies (npm ci)…"
npm ci

############################################
# BUILD
############################################
echo "🏗️  Building app with: $BUILD_CMD"
$BUILD_CMD

# Determine client assets directory:
CLIENT_DIR=""
if [[ -d "./build/client" ]]; then
  CLIENT_DIR="./build/client"
elif [[ -d "./build" ]]; then
  CLIENT_DIR="./build"
else
  echo "❌ Could not find client build directory. Expected ./build or ./build/client"
  exit 1
fi
echo "📂 Client assets dir: $CLIENT_DIR"

# Verify server build entry exists
if [[ ! -f "$SERVER_ENTRY_REL" ]]; then
  echo "❌ Server entry not found at $SERVER_ENTRY_REL"
  echo "   Make sure your React Router server build outputs there."
  exit 1
fi

############################################
# RUNTIME PACKAGE
############################################
echo "📁 Assembling Lambda runtime folder (dist_lambda)…"
# Copy only the files needed by Lambda
cp ./package.json ./package-lock.json "./dist_lambda/"
cp "$SERVER_RUNTIME_FILE" "./dist_lambda/"  # this should require/import $SERVER_ENTRY_REL at runtime

# Keep the same structure inside dist_lambda:
# - dist_lambda/index.js
# - dist_lambda/build/server/index.js
# - (only server assets; client assets are served from S3)
mkdir -p ./dist_lambda/build
rsync -a --delete ./build/server/ ./dist_lambda/build/server/

# Install production-only dependencies inside dist_lambda
echo "📦 Installing production dependencies (omit dev) inside dist_lambda…"
pushd ./dist_lambda >/dev/null
npm ci --omit=dev
popd >/dev/null

############################################
# ZIP LAMBDA BUNDLE
############################################
echo "🗜️  Zipping Lambda bundle…"
pushd ./dist_lambda >/dev/null
zip -rq ../dist_zip/lambda.zip .
popd >/dev/null

LAMBDA_ZIP_PATH="./dist_zip/lambda.zip"
echo "✅ Lambda zip created at $LAMBDA_ZIP_PATH"

############################################
# UPLOAD CLIENT ASSETS TO S3
############################################
echo "☁️  Syncing client assets to s3://$STATIC_BUCKET/$STATIC_PREFIX …"
# Upload non-HTML assets with long immutable cache
aws s3 sync "$CLIENT_DIR" "s3://$STATIC_BUCKET/$STATIC_PREFIX" \
  --profile "$AWS_PROFILE" --region "$AWS_REGION" \
  --delete \
  --exclude "*.html" \
  --cache-control "$CACHE_CONTROL_IMMUTABLE"

# Upload HTML with no-cache (so index.html updates are picked up quickly)
find "$CLIENT_DIR" -type f -name "*.html" | while read -r html; do
  key="$STATIC_PREFIX/${html#"$CLIENT_DIR/"}"
  echo "   → Uploading HTML with no-cache: $html → s3://$STATIC_BUCKET/$key"
  aws s3 cp "$html" "s3://$STATIC_BUCKET/$key" \
    --profile "$AWS_PROFILE" --region "$AWS_REGION" \
    --cache-control "$CACHE_CONTROL_HTML" \
    --content-type "text/html; charset=utf-8"
done

############################################
# CLOUDFRONT INVALIDATION (optional)
############################################
if [[ -n "$CLOUDFRONT_DISTRIBUTION_ID" ]]; then
  echo "🌬️  Creating CloudFront invalidation for /$STATIC_PREFIX/*"
  aws cloudfront create-invalidation \
    --profile "$AWS_PROFILE" --region "$AWS_REGION" \
    --distribution-id "$CLOUDFRONT_DISTRIBUTION_ID" \
    --paths "/$STATIC_PREFIX/*"
fi

############################################
# DEPLOY LAMBDA CODE
############################################
echo "🚀 Updating Lambda function code: $LAMBDA_FUNCTION_NAME"

if [[ "$USE_S3_FOR_LAMBDA_CODE" == "true" ]]; then
  # Upload zip to S3 then point Lambda to it (better for >50MB)
  TS="$(date +%Y%m%d-%H%M%S)"
  S3_KEY="$LAMBDA_CODE_PREFIX/$LAMBDA_FUNCTION_NAME-$TS.zip"
  echo "   → Uploading code to s3://$LAMBDA_CODE_BUCKET/$S3_KEY"
  aws s3 cp "$LAMBDA_ZIP_PATH" "s3://$LAMBDA_CODE_BUCKET/$S3_KEY" \
    --profile "$AWS_PROFILE" --region "$AWS_REGION"

  echo "   → Pointing Lambda to S3 key"
  aws lambda update-function-code \
    --profile "$AWS_PROFILE" --region "$AWS_REGION" \
    --function-name "$LAMBDA_FUNCTION_NAME" \
    --s3-bucket "$LAMBDA_CODE_BUCKET" \
    --s3-key "$S3_KEY" \
    --publish >/dev/null
else
  # Direct zip upload (must be <50MB)
  aws lambda update-function-code \
    --profile "$AWS_PROFILE" --region "$AWS_REGION" \
    --function-name "$LAMBDA_FUNCTION_NAME" \
    --zip-file "fileb://$LAMBDA_ZIP_PATH" \
    --publish >/dev/null
fi

############################################
# CLEAN UP DEPLOYMENT ARTIFACTS
############################################
echo "🧹 Cleaning up deployment artifacts…"
rm -rf "$PROJECT_ROOT/dist_lambda" "$PROJECT_ROOT/dist_zip"

# Clean up build folder
if [[ -d "$PROJECT_ROOT/build" ]]; then
    rm -rf "$PROJECT_ROOT/build"
    echo "   Removed build directory"
fi

echo "✅ Deployment complete."
echo "   Lambda: $LAMBDA_FUNCTION_NAME"
echo "   Static S3: s3://$STATIC_BUCKET/$STATIC_PREFIX"