#!/bin/bash

#############################################################################
# S3 MySQL Backup Script
#
# Automated MySQL database backup utility with Amazon S3 integration
# Supports both AWS CLI and s3cmd for uploads
#
# Version: 2.0
# Updated: 2025
#############################################################################

set -euo pipefail  # Exit on error, undefined variables, and pipe failures

#############################################################################
# Configuration
#############################################################################

# MySQL Configuration
MYSQL_USER="${MYSQL_USER:-root}"
MYSQL_PASSWORD="${MYSQL_PASSWORD:-}"
MYSQL_HOST="${MYSQL_HOST:-localhost}"
MYSQL_PORT="${MYSQL_PORT:-3306}"

# S3 Configuration
S3_BUCKET="${S3_BUCKET:-}"
S3_PREFIX="${S3_PREFIX:-mysql-backups}"

# Backup Configuration
BACKUP_DIR="${BACKUP_DIR:-/tmp/mysql-backups}"
RETENTION_DAYS="${RETENTION_DAYS:-30}"
COMPRESSION_LEVEL="${COMPRESSION_LEVEL:-6}"

# Excluded databases (space-separated)
EXCLUDED_DATABASES="${EXCLUDED_DATABASES:-information_schema performance_schema mysql sys}"

# Upload tool preference (aws or s3cmd)
UPLOAD_TOOL="${UPLOAD_TOOL:-auto}"

# Colors for output
readonly COLOR_RESET='\033[0m'
readonly COLOR_RED='\033[1;31m'
readonly COLOR_GREEN='\033[1;32m'
readonly COLOR_YELLOW='\033[1;33m'
readonly COLOR_BLUE='\033[1;34m'
readonly COLOR_MAGENTA='\033[0;35m'
readonly COLOR_CYAN='\033[1;36m'

#############################################################################
# Functions
#############################################################################

# Print banner
print_banner() {
    echo -e ""
    echo -e " .  ____  .    ______________________________"
    echo -e " |/      \|   |                              |"
    echo -e "[| ${COLOR_RED}♥    ♥${COLOR_RESET} |]  | S3 MySQL Backup Script v.2.0 |"
    echo -e " |___==___|  /                     © 2025 |"
    echo -e "              |______________________________|"
    echo -e ""
}

# Logging functions
log_info() {
    echo -e "${COLOR_CYAN}[INFO]${COLOR_RESET} $*"
}

log_success() {
    echo -e "${COLOR_GREEN}[SUCCESS]${COLOR_RESET} $*"
}

log_warning() {
    echo -e "${COLOR_YELLOW}[WARNING]${COLOR_RESET} $*"
}

log_error() {
    echo -e "${COLOR_RED}[ERROR]${COLOR_RESET} $*" >&2
}

log_step() {
    echo -e "${COLOR_BLUE}▸${COLOR_RESET} $*"
}

# Error handler
error_exit() {
    log_error "$1"
    cleanup
    exit "${2:-1}"
}

# Cleanup function
cleanup() {
    if [[ -d "$BACKUP_DIR" ]]; then
        log_step "Cleaning up temporary files..."
        rm -rf "$BACKUP_DIR"
    fi
}

# Trap errors and interruptions
trap 'error_exit "Script interrupted" 130' INT TERM
trap 'error_exit "Script failed on line $LINENO" $?' ERR

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check for required commands
check_dependencies() {
    log_step "Checking dependencies..."

    local missing_deps=()

    if ! command_exists mysql; then
        missing_deps+=("mysql")
    fi

    if ! command_exists mysqldump; then
        missing_deps+=("mysqldump")
    fi

    if ! command_exists gzip; then
        missing_deps+=("gzip")
    fi

    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        error_exit "Missing required dependencies: ${missing_deps[*]}"
    fi

    log_success "All required dependencies found"
}

# Detect and validate upload tool
detect_upload_tool() {
    log_step "Detecting upload tool..."

    if [[ "$UPLOAD_TOOL" == "auto" ]]; then
        if command_exists aws; then
            UPLOAD_TOOL="aws"
        elif command_exists s3cmd; then
            UPLOAD_TOOL="s3cmd"
        else
            error_exit "Neither 'aws' CLI nor 's3cmd' found. Please install one of them."
        fi
    else
        if ! command_exists "$UPLOAD_TOOL"; then
            error_exit "Specified upload tool '$UPLOAD_TOOL' not found"
        fi
    fi

    log_success "Using upload tool: $UPLOAD_TOOL"
}

# Check AWS credentials
check_aws_credentials() {
    log_step "Checking AWS credentials..."

    # Check environment variables first
    if [[ -n "${AWS_ACCESS_KEY_ID:-}" ]] && [[ -n "${AWS_SECRET_ACCESS_KEY:-}" ]]; then
        log_success "AWS credentials found in environment variables"
        return 0
    fi

    # Check AWS credentials file
    local aws_credentials_file="$HOME/.aws/credentials"
    if [[ -f "$aws_credentials_file" ]]; then
        if grep -q "aws_access_key_id" "$aws_credentials_file" && \
           grep -q "aws_secret_access_key" "$aws_credentials_file"; then
            log_success "AWS credentials found in $aws_credentials_file"
            return 0
        fi
    fi

    # Check s3cmd config if using s3cmd
    if [[ "$UPLOAD_TOOL" == "s3cmd" ]]; then
        local s3cmd_config="$HOME/.s3cfg"
        if [[ -f "$s3cmd_config" ]]; then
            if grep -q "access_key" "$s3cmd_config" && \
               grep -q "secret_key" "$s3cmd_config"; then
                log_success "S3 credentials found in $s3cmd_config"
                return 0
            fi
        fi
    fi

    error_exit "No AWS credentials found. Please configure credentials in ~/.aws/credentials or set AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY environment variables"
}

# Validate configuration
validate_config() {
    log_step "Validating configuration..."

    if [[ -z "$S3_BUCKET" ]]; then
        error_exit "S3_BUCKET is not set. Please configure it."
    fi

    if [[ -z "$MYSQL_PASSWORD" ]]; then
        log_warning "MYSQL_PASSWORD is empty. Attempting to connect without password..."
    fi

    # Remove 's3://' prefix if present
    S3_BUCKET="${S3_BUCKET#s3://}"

    log_success "Configuration validated"
}

# Test MySQL connection
test_mysql_connection() {
    log_step "Testing MySQL connection..."

    local mysql_opts=(
        -h"$MYSQL_HOST"
        -P"$MYSQL_PORT"
        -u"$MYSQL_USER"
    )

    if [[ -n "$MYSQL_PASSWORD" ]]; then
        mysql_opts+=(-p"$MYSQL_PASSWORD")
    fi

    if ! mysql "${mysql_opts[@]}" -e "SELECT 1;" >/dev/null 2>&1; then
        error_exit "Failed to connect to MySQL server"
    fi

    log_success "MySQL connection successful"
}

# Get list of databases to backup
get_databases() {
    log_step "Retrieving database list..."

    local mysql_opts=(
        -h"$MYSQL_HOST"
        -P"$MYSQL_PORT"
        -u"$MYSQL_USER"
    )

    if [[ -n "$MYSQL_PASSWORD" ]]; then
        mysql_opts+=(-p"$MYSQL_PASSWORD")
    fi

    local all_databases
    all_databases=$(mysql "${mysql_opts[@]}" -e "SHOW DATABASES;" | tr -d "| " | grep -v "^Database$")

    local databases=()
    for db in $all_databases; do
        local excluded=false
        for excluded_db in $EXCLUDED_DATABASES; do
            if [[ "$db" == "$excluded_db" ]]; then
                excluded=true
                break
            fi
        done

        if [[ "$excluded" == false ]]; then
            databases+=("$db")
        fi
    done

    if [[ ${#databases[@]} -eq 0 ]]; then
        error_exit "No databases found to backup"
    fi

    log_success "Found ${#databases[@]} database(s) to backup"
    echo "${databases[@]}"
}

# Create backup directory
create_backup_dir() {
    log_step "Creating backup directory..."

    mkdir -p "$BACKUP_DIR"

    if [[ ! -d "$BACKUP_DIR" ]]; then
        error_exit "Failed to create backup directory: $BACKUP_DIR"
    fi

    log_success "Backup directory created: $BACKUP_DIR"
}

# Dump database
dump_database() {
    local db="$1"
    local output_file="$2"

    local mysqldump_opts=(
        -h"$MYSQL_HOST"
        -P"$MYSQL_PORT"
        -u"$MYSQL_USER"
    )

    if [[ -n "$MYSQL_PASSWORD" ]]; then
        mysqldump_opts+=(-p"$MYSQL_PASSWORD")
    fi

    mysqldump_opts+=(
        --force
        --opt
        --single-transaction
        --quick
        --lock-tables=false
        --databases "$db"
    )

    if ! mysqldump "${mysqldump_opts[@]}" | gzip "-$COMPRESSION_LEVEL" > "$output_file"; then
        return 1
    fi

    return 0
}

# Upload file to S3
upload_to_s3() {
    local local_file="$1"
    local s3_path="$2"

    case "$UPLOAD_TOOL" in
        aws)
            if ! aws s3 cp "$local_file" "s3://$s3_path" --no-progress; then
                return 1
            fi
            ;;
        s3cmd)
            if ! s3cmd put "$local_file" "s3://$s3_path" --no-progress 2>/dev/null; then
                return 1
            fi
            ;;
        *)
            error_exit "Unknown upload tool: $UPLOAD_TOOL"
            ;;
    esac

    return 0
}

# Get file size in human readable format
get_file_size() {
    local file="$1"

    if command_exists numfmt; then
        numfmt --to=iec-i --suffix=B "$(stat -c%s "$file")"
    else
        stat -c%s "$file" | awk '{print $1/1024/1024 " MB"}'
    fi
}

# Perform backup
perform_backup() {
    local databases
    read -ra databases <<< "$(get_databases)"

    local timestamp
    timestamp=$(date +"%s - %A %d %B %Y @ %H%M")

    local timestamp_short
    timestamp_short=$(date +"%Y%m%d-%H%M%S")

    log_info "Starting backup to ${COLOR_GREEN}s3://$S3_BUCKET/$S3_PREFIX/$timestamp_short/${COLOR_RESET}"
    echo ""

    local success_count=0
    local failure_count=0

    for db in "${databases[@]}"; do
        echo -e "${COLOR_BLUE}━━━ Database: $db ━━━${COLOR_RESET}"

        local filename="$timestamp - $db.sql.gz"
        local local_file="$BACKUP_DIR/$filename"
        local s3_path="$S3_BUCKET/$S3_PREFIX/$timestamp_short/$filename"

        # Dump database
        log_step "Dumping database..."
        if dump_database "$db" "$local_file"; then
            local file_size
            file_size=$(get_file_size "$local_file")
            log_success "Database dumped successfully ($file_size)"
        else
            log_error "Failed to dump database: $db"
            ((failure_count++))
            echo ""
            continue
        fi

        # Upload to S3
        log_step "Uploading to S3..."
        if upload_to_s3 "$local_file" "$s3_path"; then
            log_success "Uploaded successfully"
            ((success_count++))
        else
            log_error "Failed to upload: $db"
            ((failure_count++))
        fi

        # Remove local file
        rm -f "$local_file"
        echo ""
    done

    # Summary
    echo -e "${COLOR_CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${COLOR_RESET}"
    log_info "Backup Summary:"
    log_success "Successful: $success_count"

    if [[ $failure_count -gt 0 ]]; then
        log_error "Failed: $failure_count"
        return 1
    fi

    return 0
}

#############################################################################
# Main
#############################################################################

main() {
    print_banner

    check_dependencies
    detect_upload_tool
    check_aws_credentials
    validate_config
    test_mysql_connection
    create_backup_dir

    echo ""

    if perform_backup; then
        cleanup
        echo ""
        log_success "Jobs a goodun!"
        exit 0
    else
        cleanup
        error_exit "Backup completed with errors"
    fi
}

# Run main function
main "$@"
