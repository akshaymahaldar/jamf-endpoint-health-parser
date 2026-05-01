# Jamf Pro Deployment Guide

## Deploying the Endpoint Health Parser as a Jamf Pro Policy

This guide walks through deploying `endpoint_health_parser.sh` across your macOS fleet using Jamf Pro. No additional tools or licensing are required beyond your existing Jamf Pro instance.

---

## Step 1: Upload the Script to Jamf Pro

1. Log in to your **Jamf Pro** console
2. Navigate to **Settings** (⚙️ top right) → **Computer Management** → **Scripts**
3. Click **New**
4. Fill in the following:

| Field | Value |
|-------|-------|
| **Display Name** | `Endpoint Health Parser v1.0` |
| **Category** | `IT Operations` (create if it does not exist) |
| **Info** | `Collects 10 endpoint health metrics and logs to /var/log/endpoint_health.log` |
| **Priority** | `After` |

5. In the **Script** tab, paste the full contents of `endpoint_health_parser.sh`
6. Click **Save**

---

## Step 2: Create a Policy

1. Navigate to **Computers** → **Policies**
2. Click **New**

### General Tab

| Field | Value |
|-------|-------|
| **Display Name** | `Daily Endpoint Health Check` |
| **Enabled** | ✅ Checked |
| **Trigger** | `Recurring Check-in` |
| **Execution Frequency** | `Once every day` |
| **Category** | `IT Operations` |

### Scripts Tab

1. Click **Configure**
2. Add `Endpoint Health Parser v1.0`
3. Set **Priority** to `After`

### Scope Tab

| Setting | Recommendation |
|---------|---------------|
| **Target** | All Managed Computers (or a test group first) |
| **Exclusions** | Add any exclusion groups if needed |

**Recommended rollout approach:**
- Week 1: Scope to a test group of 5–10 devices
- Week 2: Review logs and adjust thresholds if needed
- Week 3: Expand scope to full fleet

---

## Step 3: Review Policy Logs

After the policy runs on enrolled devices:

1. Navigate to **Computers** → select a device → **History** → **Policy Logs**
2. Find `Daily Endpoint Health Check`
3. Click **Show** under Logs

The full health report will be visible, including all PASS, WARN, and CRIT results.

---

## Step 4 (Optional): Create Smart Groups by Health Status

Use the script's exit codes to automatically group devices by health status.

### Create a "Devices with Critical Health Issues" Smart Group

1. Navigate to **Computers** → **Smart Computer Groups** → **New**
2. Name it: `Endpoint Health - CRITICAL`
3. Add criteria:

```
Policy Name | is | Daily Endpoint Health Check
AND
Last Policy Status | is | Failed
```

> Exit code 2 (CRITICAL) causes Jamf to mark the policy as "Failed", while exit code 1 (WARNING) marks it as "Completed with errors". This allows you to scope remediation policies or alerts to affected devices automatically.

---

## Step 5 (Optional): View the On-Device Log

SSH into any enrolled Mac (or use Jamf Remote) and run:

```bash
cat /var/log/endpoint_health.log
```

Each script execution appends a timestamped session to this file, creating a historical health record on the device.

---

## Recommended Maintenance

| Action | Frequency |
|--------|-----------|
| Review policy logs for CRIT/WARN devices | Daily |
| Adjust thresholds in script as fleet evolves | Quarterly |
| Update script version in Jamf after changes | On each revision |
| Audit Smart Group membership | Weekly |

---

> **Author:** Akshay Mahaldar — System Operations Engineer
