#!/usr/bin/env bash
set -euo pipefail

# ─── Paths ──────────────────────────────────────────────────────────────
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_FILE="$ROOT_DIR/config.yml"
ENV_FILE="$ROOT_DIR/.env"

# ─── Load Environment ───────────────────────────────────────────────────
if [ -f "$ENV_FILE" ]; then
    export $(grep -v '^#' "$ENV_FILE" | xargs)
else
    echo "❌ .env file not found at $ENV_FILE"
    exit 1
fi

# ─── Helper to get .env values ──────────────────────────────────────────
get_env_value() {
    local key="$1"
    grep -E "^${key}=" "$ENV_FILE" | cut -d '=' -f2- || true
}

# ─── Backup Loop ────────────────────────────────────────────────────────
for server in $(yq e '.servers[].name' "$CONFIG_FILE"); do
    env_key_user="SSH_USER_${server//-/_}"
    env_key_host="SSH_HOST_${server//-/_}"
    env_key_keyfile="SSH_KEY_${server//-/_}"

    user=$(get_env_value "$env_key_user")
    host=$(get_env_value "$env_key_host")
    keyfile=$(get_env_value "$env_key_keyfile")

    [ -z "$user" ] && user=$(get_env_value "SSH_USER")
    [ -z "$host" ] && host=$(get_env_value "SSH_HOST")
    [ -z "$host" ] && host="localhost"

    ssh_bin="ssh"
    if [ -n "${keyfile:-}" ]; then
        ssh_bin="ssh -i $keyfile"
    fi

    echo "🔹 Backing up $server ($user@$host)..."

    apps=$(yq e ".servers[] | select(.name == \"$server\") | .apps[]" "$CONFIG_FILE")

    for app in $apps; do
        echo "  ➜ App: $app"
        app_type=$(yq e ".apps.$app.type" "$CONFIG_FILE")
        app_path=$(yq e ".apps.$app.path" "$CONFIG_FILE")

        if [ "$app_type" = "docker" ]; then
            db_count=$(yq e ".apps.$app.databases | length" "$CONFIG_FILE")

            for i in $(seq 0 $((db_count - 1))); do
                db_type=$(yq e ".apps.$app.databases[$i].type" "$CONFIG_FILE")
                service=$(yq e ".apps.$app.databases[$i].service" "$CONFIG_FILE")
                db_name=$(yq e ".apps.$app.databases[$i].db_name" "$CONFIG_FILE")

                timestamp=$(date +"%Y%m%d-%H%M%S")
                backup_file="${server}_${app}_${db_name}_${timestamp}.dump"

                echo "    📦 Dumping $db_type DB '$db_name'..."

                if [ "$db_type" = "postgres" ]; then
                    dump_cmd="pg_dump -U postgres $db_name"
                elif [ "$db_type" = "clickhouse" ]; then
                    # Double escape parentheses so zsh/bash does not expand
                    dump_cmd="clickhouse-client --query \\\"BACKUP DATABASE $db_name TO Disk\\\\\\('backups', '${db_name}_$timestamp'\\\\\\)\\\" && tar -czf - /var/lib/clickhouse/disks/backups/${db_name}_$timestamp"
                else
                    echo "    ❌ Unknown DB type: $db_type"
                    continue
                fi

                # ─── Execute Backup Command ───────────────────────────
                if [ "$host" = "localhost" ]; then
                    cd "$app_path" && docker compose exec -T "$service" bash -c "$dump_cmd" > "$backup_file"
                else
                    $ssh_bin "${user}@${host}" "cd $app_path && docker compose exec -T $service bash -c \"$dump_cmd\"" > "$backup_file"
                fi

                # ─── Upload to R2 ─────────────────────────────────────
                echo "    ☁ Uploading $backup_file to R2..."
                AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY" \
                AWS_SECRET_ACCESS_KEY="$R2_SECRET_KEY" \
                aws s3 cp "$backup_file" "s3://${R2_BUCKET_NAME}/$backup_file" \
                    --endpoint-url "https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"

                rm -f "$backup_file"
            done
        else
            echo "    ❌ Unsupported app type: $app_type"
        fi
    done

    echo "✅ Backup for $server completed."
done
