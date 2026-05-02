#!/usr/bin/env bash
# =============================================================================
# endpoint_health_parser.sh
# macOS Endpoint Health Log Parser for IT Operations
#
# Author:      Akshay Mahaldar
# Version:     1.0.0
# Platform:    macOS 12 (Monterey) and above
# Deployment:  Standalone or via Jamf Pro Policy
#
# Description:
#   Collects and parses key endpoint health metrics from a macOS device.
#   Outputs a structured health report to both the console and a local log
#   file. Designed for fleet-wide deployment via Jamf Pro or manual execution
#   by IT Operations teams managing macOS endpoints.
#
# Metrics Collected:
#   [1] System identity     — Hostname, serial number, macOS version, model
#   [2] Uptime & reboot     — Last reboot time and total uptime
#   [3] CPU load            — 1, 5, and 15-minute load averages
#   [4] Memory usage        — Used, free, and memory pressure state
#   [5] Disk utilisation    — Space used/available on the primary volume
#   [6] Failed logins       — Authentication failures in the last 24 hours
#   [7] Software updates    — Pending macOS/app updates awaiting installation
#   [8] Running processes   — Total count of active processes
#   [9] Network health      — Connectivity check and active interface
#  [10] FileVault status    — Full-disk encryption state
#
# Output:
#   Console output (for Jamf Pro policy logs)
#   /var/log/endpoint_health.log (persistent on-device log)
#
# Exit Codes:
#   0 = All checks passed (healthy)
#   1 = One or more WARNING conditions detected
#   2 = One or more CRITICAL conditions detected
# =============================================================================

set -euo pipefail

# =============================================================================
# CONFIGURATION — adjust thresholds to match your organisation's standards
# =============================================================================

readonly LOG_FILE="/var/log/endpoint_health.log"
readonly SCRIPT_VERSION="1.0.0"
readonly TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
readonly SEPARATOR="─────────────────────────────────────────────────────"

# Health thresholds
readonly DISK_WARNING_PERCENT=80      # Warn if disk usage exceeds this
readonly DISK_CRITICAL_PERCENT=90     # Critical if disk usage exceeds this
readonly CPU_WARNING_LOAD=4.0         # Warn if 1-min load average exceeds this
readonly FAILED_LOGIN_THRESHOLD=5     # Warn if failed logins exceed this count

# Colour codes for console output (disabled in Jamf log context)
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
BOLD='\033[1m'
RESET='\033[0m'

# Track worst health status across all checks
# 0=healthy, 1=warning, 2=critical
OVERALL_STATUS=0

# =============================================================================
# UTILITY FUNCTIONS
# =============================================================================

# Print a formatted section header
section_header() {
    local title="$1"
    echo ""
    echo -e "${BOLD}${BLUE}▶ ${title}${RESET}"
    echo "$SEPARATOR"
}

# Log output to both console and log file
log() {
    local message="$1"
    echo -e "$message"
    # Strip colour codes before writing to log file
    echo -e "$message" | sed 's/\x1B\[[0-9;]*[mK]//g' >> "$LOG_FILE"
}

# Print a PASS result
pass() {
    log "  ${GREEN}[PASS]${RESET}  $1"
}

# Print a WARNING result and update overall status
warn() {
    log "  ${YELLOW}[WARN]${RESET}  $1"
    [[ $OVERALL_STATUS -lt 1 ]] && OVERALL_STATUS=1
}

# Print a CRITICAL result and update overall status
critical() {
    log "  ${RED}[CRIT]${RESET}  $1"
    OVERALL_STATUS=2
}

# Print an INFO line (neutral, no status change)
info() {
    log "  ${BLUE}[INFO]${RESET}  $1"
}

# =============================================================================
# PRE-FLIGHT: Ensure script is running with sufficient privileges
# =============================================================================

if [[ $EUID -ne 0 ]]; then
    echo "⚠️  This script must be run as root (or via Jamf Pro policy)."
    echo "   Usage: sudo ./endpoint_health_parser.sh"
    exit 1
fi

# Initialise log file with a session separator
{
    echo ""
    echo "======================================================================"
    echo "  ENDPOINT HEALTH REPORT — $TIMESTAMP"
    echo "  Script Version: $SCRIPT_VERSION"
    echo "======================================================================"
} >> "$LOG_FILE"

# =============================================================================
# REPORT HEADER
# =============================================================================

echo ""
echo -e "${BOLD}======================================================================"
echo -e "  ENDPOINT HEALTH REPORT"
echo -e "  Generated: $TIMESTAMP"
echo -e "  Script Version: $SCRIPT_VERSION"
echo -e "======================================================================${RESET}"

# =============================================================================
# CHECK 1: SYSTEM IDENTITY
# Collects device identity information for asset tracking and reporting.
# =============================================================================

section_header "SYSTEM IDENTITY"

HOSTNAME=$(hostname -f 2>/dev/null || hostname)
OS_VERSION=$(sw_vers -productVersion)
OS_BUILD=$(sw_vers -buildVersion)
MAC_MODEL=$(system_profiler SPHardwareDataType 2>/dev/null | awk '/Model Name/ {print substr($0, index($0,$3))}')
SERIAL=$(system_profiler SPHardwareDataType 2>/dev/null | awk '/Serial Number/ {print $NF}')
CURRENT_USER=$(stat -f "%Su" /dev/console 2>/dev/null || echo "unknown")
ARCHITECTURE=$(uname -m)

info "Hostname:      $HOSTNAME"
info "Logged-in User: $CURRENT_USER"
info "Model:         $MAC_MODEL"
info "Serial Number: $SERIAL"
info "macOS Version: $OS_VERSION (Build $OS_BUILD)"
info "Architecture:  $ARCHITECTURE"

# =============================================================================
# CHECK 2: UPTIME AND LAST REBOOT
# Extended uptime without a reboot can indicate missed updates or system issues.
# =============================================================================

section_header "UPTIME & LAST REBOOT"

BOOT_TIME=$(sysctl -n kern.boottime | awk '{print $4}' | tr -d ',')
BOOT_DATE=$(date -r "$BOOT_TIME" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "Unknown")
UPTIME_SECONDS=$(( $(date +%s) - BOOT_TIME ))
UPTIME_DAYS=$(( UPTIME_SECONDS / 86400 ))
UPTIME_HOURS=$(( (UPTIME_SECONDS % 86400) / 3600 ))

info "Last Reboot:   $BOOT_DATE"
info "Total Uptime:  ${UPTIME_DAYS} days, ${UPTIME_HOURS} hours"

if [[ $UPTIME_DAYS -gt 30 ]]; then
    warn "Device has not rebooted in ${UPTIME_DAYS} days — pending updates may be blocked"
elif [[ $UPTIME_DAYS -gt 14 ]]; then
    warn "Device uptime is ${UPTIME_DAYS} days — consider scheduling a restart"
else
    pass "Uptime is within acceptable range (${UPTIME_DAYS} days)"
fi

# =============================================================================
# CHECK 3: CPU LOAD AVERAGE
# High sustained load can indicate runaway processes or performance issues.
# =============================================================================

section_header "CPU LOAD AVERAGE"

LOAD_1MIN=$(sysctl -n vm.loadavg | awk '{print $2}')
LOAD_5MIN=$(sysctl -n vm.loadavg | awk '{print $3}')
LOAD_15MIN=$(sysctl -n vm.loadavg | awk '{print $4}')
CPU_CORES=$(sysctl -n hw.logicalcpu)

info "CPU Cores:     $CPU_CORES logical cores"
info "Load Average:  1m=$LOAD_1MIN  5m=$LOAD_5MIN  15m=$LOAD_15MIN"

# Compare load against threshold using awk for float comparison
IS_HIGH_LOAD=$(awk -v load="$LOAD_1MIN" -v threshold="$CPU_WARNING_LOAD" \
    'BEGIN {print (load > threshold) ? "yes" : "no"}')

if [[ "$IS_HIGH_LOAD" == "yes" ]]; then
    warn "1-minute load average ($LOAD_1MIN) exceeds threshold ($CPU_WARNING_LOAD)"
else
    pass "CPU load is within normal range"
fi

# =============================================================================
# CHECK 4: MEMORY USAGE
# Reports memory pressure state — macOS manages RAM dynamically.
# =============================================================================

section_header "MEMORY USAGE"

TOTAL_RAM_BYTES=$(sysctl -n hw.memsize)
TOTAL_RAM_GB=$(awk "BEGIN {printf \"%.1f\", $TOTAL_RAM_BYTES / 1073741824}")

# vm_stat reports pages; page size is typically 16384 bytes on Apple Silicon
PAGE_SIZE=$(vm_stat | awk '/page size/ {print $8}')
PAGES_FREE=$(vm_stat | awk '/Pages free/ {gsub(/\./, "", $3); print $3}')
PAGES_ACTIVE=$(vm_stat | awk '/Pages active/ {gsub(/\./, "", $3); print $3}')
PAGES_WIRED=$(vm_stat | awk '/Pages wired/ {gsub(/\./, "", $4); print $4}')
PAGES_COMPRESSED=$(vm_stat | awk '/Pages stored in compressor/ {gsub(/\./, "", $5); print $5}')

FREE_GB=$(awk "BEGIN {printf \"%.1f\", ($PAGES_FREE * $PAGE_SIZE) / 1073741824}")
ACTIVE_GB=$(awk "BEGIN {printf \"%.1f\", ($PAGES_ACTIVE * $PAGE_SIZE) / 1073741824}")
WIRED_GB=$(awk "BEGIN {printf \"%.1f\", ($PAGES_WIRED * $PAGE_SIZE) / 1073741824}")

# Memory pressure is the most meaningful macOS memory health signal
MEM_PRESSURE=$(memory_pressure 2>/dev/null | awk '/System-wide/ {print $NF}' || echo "Unknown")

info "Total RAM:     ${TOTAL_RAM_GB} GB"
info "Active:        ${ACTIVE_GB} GB"
info "Wired:         ${WIRED_GB} GB"
info "Free:          ${FREE_GB} GB"
info "Memory Pressure: $MEM_PRESSURE"

case "$MEM_PRESSURE" in
    "Normal")  pass "Memory pressure is Normal" ;;
    "Warn")    warn "Memory pressure is elevated — device may be under memory stress" ;;
    "Critical") critical "Memory pressure is CRITICAL — applications may be force-quitting" ;;
    *)         info "Memory pressure state could not be determined" ;;
esac

# =============================================================================
# CHECK 5: DISK UTILISATION
# Low disk space is one of the most common causes of macOS performance issues.
# =============================================================================

section_header "DISK UTILISATION"

DISK_INFO=$(df -H / | tail -1)
DISK_TOTAL=$(echo "$DISK_INFO" | awk '{print $2}')
DISK_USED=$(echo "$DISK_INFO" | awk '{print $3}')
DISK_AVAIL=$(echo "$DISK_INFO" | awk '{print $4}')
DISK_PERCENT=$(echo "$DISK_INFO" | awk '{gsub(/%/, "", $5); print $5}')

info "Volume:        Macintosh HD (/)"
info "Total:         $DISK_TOTAL"
info "Used:          $DISK_USED ($DISK_PERCENT%)"
info "Available:     $DISK_AVAIL"

if [[ $DISK_PERCENT -ge $DISK_CRITICAL_PERCENT ]]; then
    critical "Disk usage is CRITICAL at ${DISK_PERCENT}% — immediate action required"
elif [[ $DISK_PERCENT -ge $DISK_WARNING_PERCENT ]]; then
    warn "Disk usage is ${DISK_PERCENT}% — approaching capacity (threshold: ${DISK_WARNING_PERCENT}%)"
else
    pass "Disk usage is healthy at ${DISK_PERCENT}%"
fi

# =============================================================================
# CHECK 6: FAILED LOGIN ATTEMPTS
# Repeated failures may indicate a brute-force attempt or user account issue.
# =============================================================================

section_header "FAILED LOGIN ATTEMPTS (Last 24 Hours)"

# Query the macOS unified log for authentication failures
FAILED_LOGINS=$(log show \
    --predicate 'eventMessage CONTAINS "authentication failure" OR eventMessage CONTAINS "Failed to authenticate"' \
    --last 24h \
    --style syslog 2>/dev/null | grep -c "failure\|Failed" || true)

info "Failed login attempts: $FAILED_LOGINS (last 24 hours)"

if [[ $FAILED_LOGINS -ge $FAILED_LOGIN_THRESHOLD ]]; then
    warn "Elevated failed login count ($FAILED_LOGINS) detected — review for suspicious activity"
else
    pass "Failed login count ($FAILED_LOGINS) is within acceptable range"
fi

# =============================================================================
# CHECK 7: PENDING SOFTWARE UPDATES
# Unpatched devices are a primary attack vector in endpoint security.
# =============================================================================

section_header "PENDING SOFTWARE UPDATES"

# softwareupdate -l can be slow; capture output
UPDATE_OUTPUT=$(softwareupdate -l 2>&1)

if echo "$UPDATE_OUTPUT" | grep -q "No new software available"; then
    pass "No pending software updates — device is fully patched"
else
    PENDING_COUNT=$(echo "$UPDATE_OUTPUT" | grep -c "^\*" || true)
    warn "$PENDING_COUNT software update(s) pending installation"
    # List the pending updates for visibility
    echo "$UPDATE_OUTPUT" | grep "^\*" | while read -r line; do
        info "  Pending: $line"
    done
fi

# =============================================================================
# CHECK 8: RUNNING PROCESS COUNT
# An unusually high process count can indicate malware or runaway services.
# =============================================================================

section_header "RUNNING PROCESSES"

PROCESS_COUNT=$(ps aux | wc -l | tr -d ' ')
# Subtract 1 for the header line
PROCESS_COUNT=$(( PROCESS_COUNT - 1 ))

info "Active processes: $PROCESS_COUNT"

if [[ $PROCESS_COUNT -gt 500 ]]; then
    warn "Unusually high process count ($PROCESS_COUNT) — investigate for runaway processes"
else
    pass "Process count ($PROCESS_COUNT) is within normal range"
fi

# =============================================================================
# CHECK 9: NETWORK CONNECTIVITY
# Verifies the device can reach external DNS — critical for MDM check-ins.
# =============================================================================

section_header "NETWORK CONNECTIVITY"

ACTIVE_INTERFACE=$(route get default 2>/dev/null | awk '/interface/ {print $2}')
LOCAL_IP=$(ipconfig getifaddr "$ACTIVE_INTERFACE" 2>/dev/null || echo "Unavailable")

info "Active Interface: $ACTIVE_INTERFACE"
info "Local IP:         $LOCAL_IP"

# Note: On macOS, ping -W is in milliseconds (unlike Linux where it is seconds)
# -W 3000 = 3 second timeout, which is correct for a network reachability check
if ping -c 1 -W 3000 8.8.8.8 &>/dev/null; then
    pass "External network connectivity confirmed (8.8.8.8 reachable)"
else
    critical "No external network connectivity — MDM check-in and updates will fail"
fi

# Note: 'host -W' is Linux-only and not valid on macOS
# Using dig with explicit timeout — available natively on all macOS versions
if dig +time=5 +tries=1 apple.com &>/dev/null; then
    pass "DNS resolution working correctly"
else
    warn "DNS resolution failed — check DNS configuration"
fi

# =============================================================================
# CHECK 10: FILEVAULT ENCRYPTION STATUS
# All managed devices should have full-disk encryption enabled per CIS standards.
# =============================================================================

section_header "FILEVAULT DISK ENCRYPTION"

FV_STATUS=$(fdesetup status 2>/dev/null || echo "Unknown")

info "FileVault Status: $FV_STATUS"

if echo "$FV_STATUS" | grep -q "FileVault is On"; then
    pass "FileVault encryption is enabled — device is compliant"
elif echo "$FV_STATUS" | grep -q "FileVault is Off"; then
    critical "FileVault is DISABLED — device is non-compliant with encryption policy"
else
    warn "FileVault status could not be determined"
fi

# =============================================================================
# SUMMARY REPORT
# =============================================================================

echo ""
echo -e "${BOLD}======================================================================"
echo -e "  HEALTH CHECK SUMMARY"
echo -e "======================================================================${RESET}"

case $OVERALL_STATUS in
    0)
        echo -e "  ${GREEN}${BOLD}✓ OVERALL STATUS: HEALTHY${RESET}"
        echo "  All checks passed. No action required."
        ;;
    1)
        echo -e "  ${YELLOW}${BOLD}⚠ OVERALL STATUS: WARNING${RESET}"
        echo "  One or more checks require attention. Review WARN items above."
        ;;
    2)
        echo -e "  ${RED}${BOLD}✗ OVERALL STATUS: CRITICAL${RESET}"
        echo "  One or more critical issues detected. Immediate action required."
        ;;
esac

echo ""
echo "  Report saved to: $LOG_FILE"
echo "  Timestamp:       $TIMESTAMP"
echo -e "${BOLD}======================================================================${RESET}"
echo ""

# Log the final summary status
{
    echo ""
    echo "OVERALL STATUS: $([ $OVERALL_STATUS -eq 0 ] && echo 'HEALTHY' || [ $OVERALL_STATUS -eq 1 ] && echo 'WARNING' || echo 'CRITICAL')"
    echo "======================================================================"
} >> "$LOG_FILE"

exit $OVERALL_STATUS
