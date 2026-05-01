# 🖥️ macOS Endpoint Health Log Parser

> A Bash-based endpoint health monitoring script for macOS, deployable fleet-wide via Jamf Pro. Built as a portfolio project to demonstrate real-world IT operations automation.

---

## 📋 Table of Contents

- [The Problem](#the-problem)
- [The Solution](#the-solution)
- [What It Checks](#what-it-checks)
- [Prerequisites](#prerequisites)
- [Installation & Usage](#installation--usage)
- [Sample Output](#sample-output)
- [Deploying via Jamf Pro](#deploying-via-jamf-pro)
- [Configuration](#configuration)
- [Exit Codes](#exit-codes)
- [Skills Demonstrated](#skills-demonstrated)

---

## 🔴 The Problem

In a typical macOS fleet managed with Jamf Pro, IT Operations teams face a recurring challenge: **endpoint health issues go undetected until users raise support tickets.** By that point, the issue has already impacted productivity.

Common examples:

- A device reaches 95% disk utilisation and begins freezing — the user opens a P1 ticket
- FileVault is silently disabled after a failed OS update — a compliance audit flags it weeks later
- A device has not rebooted in 45 days and is running 3 major updates behind
- Repeated failed login attempts go unnoticed for days

Each of these is **reactive IT operations.** The script in this repo moves the team toward **proactive operations.**

---

## ✅ The Solution

A single Bash script that collects ten key health metrics from any macOS device, evaluates them against configurable thresholds, and outputs a structured report — to both the console (visible in Jamf Pro policy logs) and a persistent on-device log file at `/var/log/endpoint_health.log`.

When deployed as a Jamf Pro policy on a recurring schedule, this creates a consistent, automated health check across the entire macOS fleet — without requiring any third-party tools or additional licensing.

**Outcome (simulated):**

- Endpoint health issues identified proactively before user tickets are raised
- FileVault compliance verified automatically across all managed devices
- Disk space warnings surfaced 10–14 days before critical failure
- Failed login anomalies flagged for security review

---

## 📊 What It Checks

| # | Check | Threshold |
|---|-------|-----------|
| 1 | System Identity | Hostname, serial, OS version, model |
| 2 | Uptime & Last Reboot | Warning at 14 days, escalates at 30 days |
| 3 | CPU Load Average | Warning if 1-min load exceeds 4.0 |
| 4 | Memory Pressure | Reads macOS memory pressure state (Normal / Warn / Critical) |
| 5 | Disk Utilisation | Warning at 80%, Critical at 90% |
| 6 | Failed Login Attempts | Warning if more than 5 failures in 24 hours |
| 7 | Pending Software Updates | Flags any uninstalled updates |
| 8 | Running Process Count | Warning above 500 active processes |
| 9 | Network Connectivity | Pings 8.8.8.8 and checks DNS resolution |
| 10 | FileVault Status | Critical if FileVault is disabled |

Each check is evaluated independently and contributes to an **overall health status: HEALTHY, WARNING, or CRITICAL.**

---

## ⚙️ Prerequisites

- macOS 12 (Monterey) or later
- Root privileges (`sudo`) or Jamf Pro policy execution context
- No external dependencies — uses only native macOS tools

---

## 🚀 Installation & Usage

### Run manually on a single machine

```bash
# Clone the repository
git clone https://github.com/akshaymahaldar/jamf-endpoint-health-parser.git
cd jamf-endpoint-health-parser

# Make the script executable
chmod +x endpoint_health_parser.sh

# Run with root privileges
sudo ./endpoint_health_parser.sh
```

### View the persistent log

```bash
cat /var/log/endpoint_health.log
```

### Run silently and log only (no console output)

```bash
sudo ./endpoint_health_parser.sh > /dev/null
```

---

## 📄 Sample Output

```
======================================================================
  ENDPOINT HEALTH REPORT
  Generated: 2025-04-28 09:14:32
  Script Version: 1.0.0
======================================================================

▶ SYSTEM IDENTITY
─────────────────────────────────────────────────────
  [INFO]  Hostname:       macbook-pro-akshay.local
  [INFO]  Logged-in User: akshay
  [INFO]  Model:          MacBook Pro (14-inch, 2023)
  [INFO]  Serial Number:  XXXXXXXXXXX
  [INFO]  macOS Version:  14.4.1 (Build 23E224)
  [INFO]  Architecture:   arm64

▶ UPTIME & LAST REBOOT
─────────────────────────────────────────────────────
  [INFO]  Last Reboot:    2025-04-14 08:30:00
  [INFO]  Total Uptime:   14 days, 0 hours
  [WARN]  Device uptime is 14 days — consider scheduling a restart

▶ CPU LOAD AVERAGE
─────────────────────────────────────────────────────
  [INFO]  CPU Cores:      10 logical cores
  [INFO]  Load Average:   1m=1.42  5m=1.87  15m=2.10
  [PASS]  CPU load is within normal range

▶ MEMORY USAGE
─────────────────────────────────────────────────────
  [INFO]  Total RAM:      16.0 GB
  [INFO]  Active:         6.2 GB
  [INFO]  Wired:          3.1 GB
  [INFO]  Free:           2.4 GB
  [INFO]  Memory Pressure: Normal
  [PASS]  Memory pressure is Normal

▶ DISK UTILISATION
─────────────────────────────────────────────────────
  [INFO]  Volume:         Macintosh HD (/)
  [INFO]  Total:          494G
  [INFO]  Used:           387G (78%)
  [INFO]  Available:      107G
  [PASS]  Disk usage is healthy at 78%

▶ FAILED LOGIN ATTEMPTS (Last 24 Hours)
─────────────────────────────────────────────────────
  [INFO]  Failed login attempts: 2 (last 24 hours)
  [PASS]  Failed login count (2) is within acceptable range

▶ PENDING SOFTWARE UPDATES
─────────────────────────────────────────────────────
  [WARN]  2 software update(s) pending installation
  [INFO]    Pending: * macOS Sequoia 15.4 (15.4)
  [INFO]    Pending: * Safari 18.4 (18.4)

▶ RUNNING PROCESSES
─────────────────────────────────────────────────────
  [INFO]  Active processes: 312
  [PASS]  Process count (312) is within normal range

▶ NETWORK CONNECTIVITY
─────────────────────────────────────────────────────
  [INFO]  Active Interface: en0
  [INFO]  Local IP:         192.168.1.54
  [PASS]  External network connectivity confirmed (8.8.8.8 reachable)
  [PASS]  DNS resolution working correctly

▶ FILEVAULT DISK ENCRYPTION
─────────────────────────────────────────────────────
  [INFO]  FileVault Status: FileVault is On.
  [PASS]  FileVault encryption is enabled — device is compliant

======================================================================
  HEALTH CHECK SUMMARY
======================================================================
  ⚠ OVERALL STATUS: WARNING
  One or more checks require attention. Review WARN items above.

  Report saved to: /var/log/endpoint_health.log
  Timestamp:       2025-04-28 09:14:32
======================================================================
```

---

## 🍎 Deploying via Jamf Pro

See [jamf_deployment.md](./jamf_deployment.md) for the full step-by-step guide.

**Quick overview:**

1. In Jamf Pro, go to **Settings → Computer Management → Scripts**
2. Click **New** and paste the contents of `endpoint_health_parser.sh`
3. Set **Priority** to `After`
4. Create a new **Policy** and add the script
5. Set the **Trigger** to `Recurring Check-in`
6. Set the **Execution Frequency** to `Once every day`
7. Scope the policy to your target device group

Policy logs will capture the full report output. Combined with Jamf Pro's built-in reporting, you gain fleet-wide visibility with zero additional tooling.

---

## 🔧 Configuration

Edit the thresholds at the top of the script to match your organisation's standards:

```bash
readonly DISK_WARNING_PERCENT=80      # Warn if disk usage exceeds this
readonly DISK_CRITICAL_PERCENT=90     # Critical if disk usage exceeds this
readonly CPU_WARNING_LOAD=4.0         # Warn if 1-min load average exceeds this
readonly FAILED_LOGIN_THRESHOLD=5     # Warn if failed logins exceed this count
```

---

## 🚦 Exit Codes

| Code | Meaning |
|------|---------|
| `0` | All checks passed — device is HEALTHY |
| `1` | One or more WARNING conditions detected |
| `2` | One or more CRITICAL conditions detected |

Exit codes allow Jamf Pro to use **Smart Groups** to dynamically group devices by health status.

---

## 🧠 Skills Demonstrated

| Skill | Evidence |
|-------|---------|
| Bash scripting | Script structure, functions, conditionals, arithmetic |
| macOS internals | `vm_stat`, `sysctl`, `fdesetup`, `log show`, `softwareupdate` |
| Jamf Pro | Policy deployment pattern, exit code integration, script scoping |
| IT Operations thinking | Threshold-based alerting, proactive vs reactive monitoring |
| Documentation | Case study README, sample output, deployment guide |
| Security awareness | FileVault compliance, failed login monitoring, patch status |

---

> **Note:** This is a portfolio project built to demonstrate macOS endpoint management and Bash scripting skills in an IT Operations context. Metrics and thresholds are designed to reflect real-world Jamf Pro deployment scenarios.

---

**Author:** Akshay Mahaldar — System Operations Engineer | Berlin, Germany
**LinkedIn:** [linkedin.com/in/akshay-mahaldar](https://www.linkedin.com/in/akshay-mahaldar)
