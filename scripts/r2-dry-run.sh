#!/bin/bash
set -euo pipefail

# Load environment variables
if [ ! -f ".env" ]; then
    echo "❌ .env file not found. Please create it first."
    exit 1
fi

set -a
source .env
set +a

# Map R2 credentials to AWS CLI expected variables
export AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY"
export AWS_SECRET_ACCESS_KEY="$R2_SECRET_KEY"

# Validate required variables
required_vars=(R2_ACCOUNT_ID R2_BUCKET_NAME AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY)
for var in "${required_vars[@]}"; do
    if [ -z "${!var:-}" ]; then
        echo "❌ Missing required env var: $var"
        exit 1
    fi
done

ENDPOINT="https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"

echo "🔍 Checking access to bucket: $R2_BUCKET_NAME"
aws s3 ls "s3://${R2_BUCKET_NAME}" --endpoint-url "$ENDPOINT" >/dev/null
echo "✅ Bucket accessible"

# Create temporary test file
TMP_FILE=$(mktemp)
echo "R2 test file from $(hostname) at $(date)" > "$TMP_FILE"

echo "⬆️ Uploading test file to R2..."
aws s3 cp "$TMP_FILE" "s3://${R2_BUCKET_NAME}/r2-test.txt" --endpoint-url "$ENDPOINT"
echo "✅ Upload successful"

echo "🗑 Deleting test file from R2..."
aws s3 rm "s3://${R2_BUCKET_NAME}/r2-test.txt" --endpoint-url "$ENDPOINT"
echo "✅ Delete successful"

rm "$TMP_FILE"
echo "🎉 R2 Dry-run completed successfully!"
