# S3 MySQL Backup Script

A robust, production-ready bash script for automated MySQL database backups to Amazon S3. Features comprehensive error handling, credential validation, and support for both AWS CLI and s3cmd.

## Features

- **Automated Database Discovery**: Automatically detects and backs up all MySQL databases
- **Smart Credential Detection**: Checks for AWS credentials in multiple locations
- **Dual Upload Support**: Works with both AWS CLI and s3cmd
- **Comprehensive Error Handling**: Proper exit codes, error trapping, and cleanup
- **Detailed Logging**: Color-coded output with clear success/failure indicators
- **Configurable Exclusions**: Exclude system databases or custom databases
- **Compression**: Gzip compression with configurable compression levels
- **File Size Reporting**: Human-readable file size display
- **Connection Validation**: Tests MySQL connectivity before backup
- **Graceful Cleanup**: Automatically removes temporary files on success or failure
- **Environment Variable Configuration**: Configure all settings via environment variables

## Requirements

### System Dependencies

- `bash` (version 4.0+)
- `mysql` client
- `mysqldump`
- `gzip`
- Either `aws` CLI or `s3cmd`

### Installation

#### Install AWS CLI (Recommended)

```bash
# On Ubuntu/Debian
sudo apt-get update
sudo apt-get install awscli

# On CentOS/RHEL/Fedora
sudo yum install awscli

# On macOS
brew install awscli

# Using pip
pip install awscli
```

#### Or Install s3cmd (Alternative)

```bash
# On Ubuntu/Debian
sudo apt-get install s3cmd

# On CentOS/RHEL
sudo yum install s3cmd

# On macOS
brew install s3cmd
```

## Configuration

### AWS Credentials

The script checks for AWS credentials in the following order:

1. **Environment Variables** (highest priority)
   ```bash
   export AWS_ACCESS_KEY_ID="your_access_key"
   export AWS_SECRET_ACCESS_KEY="your_secret_key"
   export AWS_DEFAULT_REGION="us-east-1"  # Optional
   ```

2. **AWS Credentials File** (`~/.aws/credentials`)
   ```ini
   [default]
   aws_access_key_id = your_access_key
   aws_secret_access_key = your_secret_key
   ```

3. **s3cmd Configuration** (`~/.s3cfg`) - only if using s3cmd
   ```bash
   s3cmd --configure
   ```

### Configure AWS CLI (First Time Setup)

```bash
aws configure
```

You'll be prompted for:
- AWS Access Key ID
- AWS Secret Access Key
- Default region name (e.g., `us-east-1`)
- Default output format (e.g., `json`)

### Script Configuration

All configuration is done via environment variables. You can set them directly in your shell or create a configuration file:

#### Option 1: Environment Variables

```bash
export S3_BUCKET="my-backup-bucket"
export MYSQL_PASSWORD="your_mysql_password"
export MYSQL_USER="root"
export MYSQL_HOST="localhost"

./s3mysqlbackup.sh
```

#### Option 2: Configuration File

Create a `.env` file:

```bash
# MySQL Configuration
MYSQL_USER=root
MYSQL_PASSWORD=your_mysql_password
MYSQL_HOST=localhost
MYSQL_PORT=3306

# S3 Configuration
S3_BUCKET=my-backup-bucket
S3_PREFIX=mysql-backups

# Backup Configuration
BACKUP_DIR=/tmp/mysql-backups
COMPRESSION_LEVEL=6
EXCLUDED_DATABASES="information_schema performance_schema mysql sys test"

# Upload Tool (auto, aws, or s3cmd)
UPLOAD_TOOL=auto
```

Then run with:

```bash
source .env && ./s3mysqlbackup.sh
```

### Configuration Options

| Variable | Default | Description |
|----------|---------|-------------|
| `MYSQL_USER` | `root` | MySQL username |
| `MYSQL_PASSWORD` | _(empty)_ | MySQL password |
| `MYSQL_HOST` | `localhost` | MySQL host |
| `MYSQL_PORT` | `3306` | MySQL port |
| `S3_BUCKET` | _(required)_ | S3 bucket name (without `s3://` prefix) |
| `S3_PREFIX` | `mysql-backups` | Folder path within bucket |
| `BACKUP_DIR` | `/tmp/mysql-backups` | Temporary local backup directory |
| `COMPRESSION_LEVEL` | `6` | Gzip compression level (1-9, 1=fastest, 9=best) |
| `EXCLUDED_DATABASES` | `information_schema performance_schema mysql sys` | Space-separated list of databases to skip |
| `UPLOAD_TOOL` | `auto` | Upload tool: `auto`, `aws`, or `s3cmd` |

## Usage

### Basic Usage

```bash
# Make script executable
chmod +x s3mysqlbackup.sh

# Set required configuration
export S3_BUCKET="my-backup-bucket"
export MYSQL_PASSWORD="your_password"

# Run the backup
./s3mysqlbackup.sh
```

### Example Output

```
 .  ____  .    ______________________________
 |/      \|   |                              |
[| ♥    ♥ |]  | S3 MySQL Backup Script v.2.0 |
 |___==___|  /                     © 2025 |
              |______________________________|

▸ Checking dependencies...
[SUCCESS] All required dependencies found
▸ Detecting upload tool...
[SUCCESS] Using upload tool: aws
▸ Checking AWS credentials...
[SUCCESS] AWS credentials found in /home/user/.aws/credentials
▸ Validating configuration...
[SUCCESS] Configuration validated
▸ Testing MySQL connection...
[SUCCESS] MySQL connection successful
▸ Creating backup directory...
[SUCCESS] Backup directory created: /tmp/mysql-backups

[INFO] Starting backup to s3://my-bucket/mysql-backups/20250114-153045/

━━━ Database: myapp_db ━━━
▸ Dumping database...
[SUCCESS] Database dumped successfully (45.2 MiB)
▸ Uploading to S3...
[SUCCESS] Uploaded successfully

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[INFO] Backup Summary:
[SUCCESS] Successful: 3

[SUCCESS] Jobs a goodun!
```

## Automation with Cron

### Daily Backup at 3 AM

```bash
# Edit crontab
crontab -e

# Add this line (adjust paths as needed)
0 3 * * * export S3_BUCKET="my-backup-bucket" && export MYSQL_PASSWORD="password" && /path/to/s3mysqlbackup.sh >> /var/log/mysql-backup.log 2>&1
```

### Using a Configuration File

Create `/etc/mysql-backup/config`:

```bash
MYSQL_USER=backup_user
MYSQL_PASSWORD=secure_password
S3_BUCKET=my-backup-bucket
S3_PREFIX=mysql-backups
```

Secure the configuration file:

```bash
sudo chmod 600 /etc/mysql-backup/config
sudo chown root:root /etc/mysql-backup/config
```

Cron entry:

```bash
0 3 * * * source /etc/mysql-backup/config && /path/to/s3mysqlbackup.sh >> /var/log/mysql-backup.log 2>&1
```

### Advanced Cron Setup with Log Rotation

Create a wrapper script `/usr/local/bin/mysql-backup-wrapper.sh`:

```bash
#!/bin/bash

LOG_FILE="/var/log/mysql-backup.log"
CONFIG_FILE="/etc/mysql-backup/config"

# Rotate log if larger than 10MB
if [ -f "$LOG_FILE" ] && [ $(stat -c%s "$LOG_FILE") -gt 10485760 ]; then
    mv "$LOG_FILE" "$LOG_FILE.old"
fi

# Run backup
source "$CONFIG_FILE"
/path/to/s3mysqlbackup.sh >> "$LOG_FILE" 2>&1

# Check exit status
if [ $? -ne 0 ]; then
    echo "MySQL backup failed at $(date)" | mail -s "Backup Failed" admin@example.com
fi
```

Make it executable:

```bash
sudo chmod +x /usr/local/bin/mysql-backup-wrapper.sh
```

Cron entry:

```bash
0 3 * * * /usr/local/bin/mysql-backup-wrapper.sh
```

## S3 Bucket Structure

Backups are organized by timestamp:

```
s3://my-backup-bucket/
└── mysql-backups/
    ├── 20250114-030000/
    │   ├── 1736823600 - Monday 14 January 2025 @ 0300 - database1.sql.gz
    │   ├── 1736823600 - Monday 14 January 2025 @ 0300 - database2.sql.gz
    │   └── 1736823600 - Monday 14 January 2025 @ 0300 - database3.sql.gz
    ├── 20250115-030000/
    │   ├── 1736910000 - Tuesday 15 January 2025 @ 0300 - database1.sql.gz
    │   └── ...
    └── ...
```

## Restoring from Backup

### Download and Restore a Database

```bash
# List available backups
aws s3 ls s3://my-backup-bucket/mysql-backups/ --recursive

# Download a specific backup
aws s3 cp s3://my-backup-bucket/mysql-backups/20250114-030000/1736823600\ -\ Monday\ 14\ January\ 2025\ @\ 0300\ -\ mydb.sql.gz .

# Decompress and restore
gunzip < "1736823600 - Monday 14 January 2025 @ 0300 - mydb.sql.gz" | mysql -u root -p
```

### Using s3cmd

```bash
# List backups
s3cmd ls s3://my-backup-bucket/mysql-backups/

# Download
s3cmd get "s3://my-backup-bucket/mysql-backups/20250114-030000/1736823600 - Monday 14 January 2025 @ 0300 - mydb.sql.gz"

# Restore
gunzip < "1736823600 - Monday 14 January 2025 @ 0300 - mydb.sql.gz" | mysql -u root -p
```

## Security Best Practices

### 1. Protect Your Configuration

```bash
# Store credentials securely
chmod 600 .env

# Never commit credentials to git
echo ".env" >> .gitignore
```

### 2. Use IAM Roles (EC2/ECS)

If running on AWS infrastructure, use IAM roles instead of access keys:

```bash
# No credentials needed - uses instance role
export UPLOAD_TOOL=aws
export S3_BUCKET=my-backup-bucket
./s3mysqlbackup.sh
```

### 3. Least Privilege S3 Permissions

Create an IAM user with minimal permissions:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:PutObject",
        "s3:PutObjectAcl"
      ],
      "Resource": "arn:aws:s3:::my-backup-bucket/mysql-backups/*"
    }
  ]
}
```

### 4. MySQL Backup User

Create a dedicated MySQL user for backups:

```sql
CREATE USER 'backup'@'localhost' IDENTIFIED BY 'secure_password';
GRANT SELECT, LOCK TABLES, SHOW VIEW, TRIGGER ON *.* TO 'backup'@'localhost';
FLUSH PRIVILEGES;
```

### 5. Enable S3 Encryption

```bash
# Using AWS CLI with server-side encryption
# The script can be modified to add encryption flags
aws s3 cp file.sql.gz s3://bucket/path/ --sse AES256
```

## Troubleshooting

### Permission Denied Error

```bash
# Make script executable
chmod +x s3mysqlbackup.sh
```

### AWS Credentials Not Found

```bash
# Verify credentials file exists
cat ~/.aws/credentials

# Or set environment variables
export AWS_ACCESS_KEY_ID="your_key"
export AWS_SECRET_ACCESS_KEY="your_secret"
```

### MySQL Connection Failed

```bash
# Test MySQL connection manually
mysql -h localhost -u root -p -e "SELECT 1;"

# Check MySQL is running
sudo systemctl status mysql
```

### S3 Upload Failed

```bash
# Test AWS CLI access
aws s3 ls s3://my-backup-bucket/

# Check s3cmd configuration
s3cmd ls s3://my-backup-bucket/
```

### Script Errors

The script includes detailed error messages. Common issues:

- **"S3_BUCKET is not set"**: Set the `S3_BUCKET` environment variable
- **"Failed to connect to MySQL"**: Check MySQL credentials and connectivity
- **"No databases found to backup"**: Verify MySQL user has proper permissions

## Migration from Old Script

If you're upgrading from the old version:

1. **Update environment variables** - The old script used hardcoded values
2. **Configure AWS credentials** - Set up `~/.aws/credentials` or use environment variables
3. **Test the script** - Run manually before updating cron jobs
4. **Update cron entries** - Use the new environment variable approach

Example migration:

```bash
# Old script
# mysqlpass="password"
# bucket="s3://bucketname"

# New approach
export MYSQL_PASSWORD="password"
export S3_BUCKET="bucketname"  # No s3:// prefix needed
```

## Advanced Usage

### Backup Specific Databases Only

```bash
# Modify the script or filter in get_databases function
# Or create a wrapper script:

#!/bin/bash
export S3_BUCKET="my-backup-bucket"
export MYSQL_PASSWORD="password"
export EXCLUDED_DATABASES="information_schema performance_schema mysql sys unwanted_db1 unwanted_db2"

./s3mysqlbackup.sh
```

### Parallel Uploads

For faster uploads with large databases, you can modify the `upload_to_s3` function to use:

```bash
# AWS CLI with multipart uploads (automatic for large files)
aws s3 cp file.sql.gz s3://bucket/path/ --storage-class STANDARD_IA
```

### Custom Retention Policy

Create a cleanup script to delete old backups:

```bash
#!/bin/bash
# delete-old-backups.sh

BUCKET="my-backup-bucket"
PREFIX="mysql-backups"
RETENTION_DAYS=30

# Find and delete backups older than retention period
aws s3 ls "s3://$BUCKET/$PREFIX/" | while read -r line; do
    dir_date=$(echo "$line" | awk '{print $2}' | sed 's#/##')
    dir_timestamp=$(date -d "$dir_date" +%s 2>/dev/null || echo 0)
    current_timestamp=$(date +%s)
    age_days=$(( ($current_timestamp - $dir_timestamp) / 86400 ))

    if [ $age_days -gt $RETENTION_DAYS ]; then
        echo "Deleting old backup: $dir_date"
        aws s3 rm "s3://$BUCKET/$PREFIX/$dir_date/" --recursive
    fi
done
```

## Performance Considerations

- **Compression Level**: Default is 6 (balanced). Use 1 for speed, 9 for size
- **Network**: Upload speed depends on your bandwidth to S3
- **Database Size**: Large databases may take considerable time
- **Temporary Storage**: Ensure `/tmp` has sufficient space

## License

This script is provided as-is for use in backing up MySQL databases to Amazon S3.

## Credits

- Original concept based on [oodavid's gist](https://gist.github.com/2206527)
- Modernized and enhanced with production-ready features (2025)

## Support

For issues, questions, or contributions:

1. Check the Troubleshooting section
2. Review your configuration and credentials
3. Test components individually (MySQL connection, S3 access)
4. Check script logs for detailed error messages

## Changelog

### Version 2.0 (2025)
- Complete rewrite with modern bash best practices
- Added comprehensive error handling
- Implemented modular function-based architecture
- Added AWS credentials validation from `~/.aws`
- Support for both AWS CLI and s3cmd
- Environment variable configuration
- Color-coded logging output
- Automatic cleanup on errors
- File size reporting
- Connection validation
- Configurable compression levels
- Better database exclusion handling

### Version 0.1 (2012)
- Initial release
- Basic backup functionality
- s3cmd support
