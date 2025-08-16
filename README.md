# infra-backups

Automated backup solution for infrastructure applications and databases, supporting Dockerized environments and remote servers. Backups are uploaded to Cloudflare R2 object storage.

## Features

- Backs up databases (Postgres, ClickHouse) from Docker containers on local or remote servers via SSH
- Configurable via YAML and environment variables
- Uploads backup files to Cloudflare R2
- Supports multiple servers and apps

## Project Structure

```
config.yml           # Main configuration file (servers, apps, databases)
scripts/
  backup-runner.sh   # Main backup script
  r2-dry-run.sh      # (Optional) R2 upload test script
.env.example         # Example environment file
```

## Prerequisites

- Bash
- [yq](https://github.com/mikefarah/yq) (YAML processor)
- [awscli](https://aws.amazon.com/cli/) (for R2 uploads)
- Docker (on target servers)
- SSH access to remote servers

## Setup

1. **Clone the repository**
2. **Copy and edit the environment file:**
   ```sh
   cp .env.example .env
   # Edit .env with your credentials and server info
   ```
3. **Edit `config.yml`** to define your servers, apps, and databases.
4. **Ensure required tools are installed:**
   - `yq`, `aws`, `docker`, `ssh`

## Configuration

### .env

See `.env.example` for required variables:

- `SSH_USER_<server>` / `SSH_HOST_<server>` / `SSH_KEY_<server>`: SSH credentials per server
- `R2_ACCOUNT_ID`, `R2_ACCESS_KEY`, `R2_SECRET_KEY`, `R2_BUCKET_NAME`: Cloudflare R2 credentials

### config.yml

Define servers, apps, and databases. Example:

```yaml
servers:
  - name: hostinger-2
    apps:
      - myapp
apps:
  myapp:
    type: docker
    path: /srv/myapp
    databases:
      - type: postgres
        service: db
        db_name: mydb
```

## Usage

Run the backup script:

```sh
bash scripts/backup-runner.sh
```

- The script will loop through all servers and apps, dump databases, and upload backups to R2.
- For remote servers, ensure SSH keys are set up and accessible.

## Notes

- Only Docker-based apps with Postgres or ClickHouse databases are supported.
- Backups are named with server, app, db, and timestamp.
- Temporary backup files are deleted after upload.

## Troubleshooting

- Ensure all environment variables are set and correct.
- Check that `yq` and `aws` are installed and in your PATH.
- For SSH issues, verify key paths and permissions.

## License

MIT
