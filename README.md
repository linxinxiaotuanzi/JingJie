<div align="center">

<img src="./images/logo.png" width="112" height="112" alt="JingJie Perimeter IDS/IPS Logo" />

# JingJie Perimeter IDS/IPS
### 靖界 · 边界入侵检测与防御系统

**Next-Generation Lightweight Commercial Perimeter IDS / IPS, Active Counter-AI Defense & Full-Traffic Forensics Platform**

<p>
  <a href="https://openips.fondness.com.cn">🏠 Website</a> &nbsp;|&nbsp;
  <a href="https://openips.fondness.com.cn/docs">📖 Docs</a> &nbsp;|&nbsp;
  <a href="https://openips.fondness.com.cn/whitepaper">📄 Whitepaper</a> &nbsp;|&nbsp;
  <a href="https://openips.fondness.com.cn/cloud">☁️ JingJie Cloud</a> &nbsp;|&nbsp;
  <a href="#-whats-new-in-v160">✨ v1.6.0</a> &nbsp;|&nbsp;
  <a href="#-5-minute-quick-start">🚀 Quick Start</a> &nbsp;|&nbsp;
  <a href="#-editions--free-30-day-enterprise-trial">📦 Editions</a> &nbsp;|&nbsp;
  <a href="./README_ZH.md">🇨🇳 中文版</a>
</p>

<p>
  <img src="https://img.shields.io/badge/Version-v1.6.0-059669?style=flat-square" alt="Version" />
  <img src="https://img.shields.io/badge/Platform-Linux%20amd64%20%7C%20arm64-007ec6?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/Engine%20Image-78%20MB%20scratch-10b981?style=flat-square" alt="Engine Image" />
  <img src="https://img.shields.io/badge/Memory-%3C%201%20GB%20RAM-2ea44f?style=flat-square" alt="Memory" />
  <img src="https://img.shields.io/badge/Rules-96%2C831%20Total%20Rules-6f42c1?style=flat-square" alt="Rules" />
  <img src="https://img.shields.io/badge/Taxonomy-20T%20%2F%2022V%20%2F%2016A%20CVSS-7c3aed?style=flat-square" alt="3D Taxonomy" />
  <img src="https://img.shields.io/badge/Fingerprints-24%2C953%20Asset%20FP-4f46e5?style=flat-square" alt="Asset Fingerprints" />
  <img src="https://img.shields.io/badge/DPI-4%2C489%20Apps%20%2F%2036%20Cats-0891b2?style=flat-square" alt="DPI" />
  <img src="https://img.shields.io/badge/Threat%20Intel-436K%2B%20O(1)%20IOC-d73a49?style=flat-square" alt="Threat Intel" />
  <img src="https://img.shields.io/badge/Deploy-Online%20%2F%20Air--Gapped-0366d6?style=flat-square" alt="Deploy" />
  <img src="https://img.shields.io/badge/Vendor-Beijing%20Qianyue%20Tech-1f6feb?style=flat-square" alt="Vendor" />
</p>

</div>

---

## 👋 Introduction

**JingJie Perimeter IDS/IPS** (**靖界 · 边界入侵检测与防御系统**), built by **Beijing Qianyue Technology Co., Ltd.**, is a self-hosted, next-generation lightweight perimeter intrusion detection, active prevention, and full-traffic forensics platform.

Eliminating bloated Elasticsearch / ELK stacks (which typically demand 16–32 GB of RAM), JingJie delivers a minimalist dual-container architecture powered by a **C/Rust high-speed data plane**, a **pure-Go deep control plane**, and a **hot/cold SQLite WAL storage engine** with **`< 1 GB` resident memory**.

It protects enterprise perimeters, internal networks, and air-gapped environments against `SQLi`, `XSS`, `RCE`, `LFI`, `JNDI`, `SSRF`, `XXE`, `SSTI`, `WebShell`, `C2 Beaconing`, `DNS Tunneling`, `Bruteforce`, `Lateral Movement`, `Automated AI Pentest Agents`, and `Sensitive Data Exfiltration`.

Supporting both `x86_64 (amd64)` and `ARM64 (aarch64)` Linux servers, VMs, and industrial security appliances, JingJie deploys in **5 minutes**—online or completely air-gapped.

---

## ✨ What's New in v1.6.0

- **96,831-Rule Unified Catalog Overhaul: Full CVSS Quantitative Grading, 58-Class 3D Taxonomy & 4 Upstream Metadata Columns**:
  - Unifies **`96,831` total rules** (**`95,746` signature rules** + **`149` semantic/AST rules** + **`936` behavioral & DPI rules**) with full CVSS quantitative scoring across 4 strict tiers (**Critical `1,678` / High `73,130` / Medium `6,706` / Low `14,232`**), cleanly separating background port scans (Low) from professional vulnerability scanners (Medium).
  - Expands the 3D taxonomy into **58 granular L1 categories (`20` Threat / `22` Vulnerability / `16` Asset)**—separating Ransomware, Cryptominers, WebShells, Tunneling/Proxies, Remote Admin Tools (RMM), and Adware/PUP while keeping all 9 defensive asset roots intact for full compatibility with **24,953 asset fingerprints** and historical alerts.
  - Persists **4 structured upstream metadata columns** (`flowbits_noalert`, creation year, update year, and upstream confidence) via boot-time structured backfill for accurate prerequisite-rule protection and legacy-rule aging.
- **6 One-Click Intelligent Noise-Reduction Pools (with Deduplicated Net Counts & Hover Explanations)**:
  - Upgraded one-click policy bar covering **Normal Behavior (`10,628`)**, **Adware / PUP (`2,158`)**, **All Low Severity (`13,856`, automatically protecting `376` Flowbit prerequisite rules with real-time net incremental counts)**, **Legacy Pre-2018 Malware (`13,914`, preserving active evergreen families, APTs, WebShells, generic exploits & ICS)**, **Pre-2015 Legacy Web/CMS (`4,411`, opt-in without altering original CVE severity, strictly protecting CISA KEV & modern stacks)**, and **ICS Protocols (`452`)**.
  - Combining the 3 daily pools (Normal ∪ Low ∪ Legacy Malware) mutes **`26,249`** low-value noise rules while keeping **`69,497`** active high/medium-severity defense rules online (`65,086` when also muting Pre-2015 Legacy Web/CMS).
- **Deep Stage-2 Semantic & NDR False-Positive Reduction, Compressed Full-Traffic Retention & DLP `.zip` Evidence Vault**:
  - Hardened through multi-round full-protocol adversarial testing (achieving `0.00%` false-positive rate on standard benchmark corpora): separates normal heartbeats across **60+ enterprise infrastructure protocols** from C2 beaconing, suppresses false compromise alerts on HTTP 200 wrapped business/WAF denials, and expands passive version extraction across **60+ databases, middleware, and AI platforms**.
  - Enables elephant-flow truncation & automatic compressed full-traffic retention by default (without affecting isolated alert-evidence PCAPs) and adds a **`.zip` DLP exfiltration evidence vault** with role-scoped verification download and anti-evasion parsing.
- **SOC Analyst Workflow & Interactive Onboarding Upgrades**:
  - Introduces a **first-login 4-chapter, 20-step spotlight onboarding tour** covering 14 core modules, **auto-advance next alert** with **one-click Undo toast** & keyboard triage shortcuts inside the Alert Drawer, **±15-minute cross-module drill-down context**, and **`1280px` laptop viewport optimization**, building on the `78 MB` `FROM scratch` engine image, built-in Technical Whitepaper, free MITRE ATT&CK 3-Matrix KB, offline GeoIP, and Open API Gateway.

---

## 💡 How It Works

```mermaid
flowchart LR
    NET["Enterprise Perimeter / Core Switch<br/>Out-of-Band SPAN Mirror (IDS) or Dual-NIC Bridge (Inline IPS)"] --> ENG["High-Speed Data Plane Container<br/>95K+ Rules · 436K+ O(1) IOCs · 4,489 DPI Apps · 18-Protocol Audit · file-store v2 · Ring PCAP"]
    ENG -->|"Zero-Latency Stream Pipeline"| CTRL["Pure-Go Deep Control Plane Container<br/>4-Lang AST Semantic Engine (<0.1ms) · 10 NDR Engines · UEBA · DPI-DLP · HTTPS Decryption · Counter-AI"]
    CTRL --> DB["Hot/Cold SQLite WAL Engine<br/>Hot Config DB + Monthly Cold Log DB + O(1) Byte-Offset PCAP Index"]
    CTRL --> UI["Web Security Console (:9443) & SOC Command Screen<br/>Real-Time Alerts · Kill Chain · 3-Tier PCAP Export · Compliance · Reports"]
    CTRL --> SOAR["Active Defense & Integrations<br/>Inline DROP · Out-of-Band RST · Firewall / Cloud SG SOAR · SIEM Syslog"]
```

- **Zero-ELK Ultra-Light Footprint**: Runs smoothly under `< 1 GB` RAM with `< 10s` rule hot-reloads—no JVM tuning, no Elasticsearch cluster maintenance.
- **Zero-Downtime Deployment Flexibility**: Smoothly switch between **Out-of-Band IDS** (zero business impact), **Dual-NIC Inline Transparent Bridge IPS** (first-packet hardware-style `DROP`), and **Single-NIC NFQUEUE** (`--queue-bypass`). Every configuration change is syntax-validated before reload with automatic rollback on error.
- **Hardened Container Security**: Non-privileged runtime, non-root read-only control plane (`10001:10001`), `cap_drop: ALL`, and protected commercial rule sets validated with official digital signature verification and authorized device-binding checks before engine hot-reload.

---

## 🖼️ Features & Live Console Preview

All 19 screenshots below are captured directly from a live production **JingJie Perimeter IDS/IPS** console (`1440×900`), organized from **SOC Situational Awareness** through **Full-Traffic Forensics & Core Detection Engines**, **Advanced Defense Layers**, **Asset Fingerprinting & Open Ecosystem**, and **Compliance & Reporting**.

### 1. SOC Command Center Big Screen
A dark-mode cyber command dashboard engineered for SOC war rooms, exercise monitoring, and executive briefings. Powered by real-time WebSocket streaming, it unifies **external/internal attack-path topology arcs, overall security posture score, attack vector distribution, top targeted departments, Counter-AI defense stats**, and a **live threat ticker wall**.

![JingJie SOC Command Center Big Screen](./images/02-bigscreen.png)

---

### 2. Situational Overview Dashboard
Operational cockpit presenting engine health, active rule inventory, daily threat trends, **Stage-2 semantic false-positive noise reduction metrics**, and real-time throughput plus **Today / 3-Day / 7-Day / 30-Day** traffic analytics at a glance.

![JingJie Dashboard Overview](./images/01-dashboard.png)

---

### 3. Real-Time Alert Center · 4-Stage Detection & Sub-ms Semantic Dual-Kernel
Built to end traditional IDS alert fatigue and tell defenders not only *what attacked*, but *whether it succeeded*:
- **Pure-Go 4-Language AST Semantic Engine (`< 0.1 ms`)**: Combines compiler-grade SQL / JavaScript / Shell / PHP AST parsers with a custom lexical state machine. Automatically strips double URL, Unicode/Hex, HTML entity, and SQL inline comment obfuscation before validating real syntax for `SQLi`, `XSS`, `RCE`, `LFI`, `JNDI`, `SSRF`, `XXE`, and `SSTI`, enhanced with asset-context denoising. Benign traffic is folded as **Suspected False Positive**; signature-evading payloads are caught independently by syntax analysis.
- **Automated Attack Outcome Classification**: Correlates HTTP status codes, sensitive responses, risky file drops, and outbound callbacks to distinguish **🔴 Suspected Compromise**, **🟡 Attack Attempt**, and **🟢 Blocked**. Optional on-demand AI triage supports DeepSeek, Qwen, and private Ollama.
- **Raw vs. Decoded Diff & Instant 3-Tier PCAP Export**: Side-by-side comparison of raw captured bytes vs. fully decoded exploit commands, with one-click PCAP download, blocking, and whitelisting.

![Real-Time Alert Center & Semantic Verification Drawer](./images/03-alerts-semantic.png)

---

### 4. Attack Chain Investigation · Left-to-Right Kill Chain Timeline
Automatically correlates fragmented alerts by attacker source into a visual left-to-right **MITRE ATT&CK 3-Matrix Kill Chain timeline (Enterprise / ICS / Mobile · 202 techniques · 96 malware/tools · 46 APT groups · 38 response SOPs, free cloud hot-updates across all editions)**, enriched with **free offline GeoIP attribution across all editions**, composite risk scoring, and semantic-bypass indicators. Drill down into any node's raw payload, slice its PCAP, or ban the source across your perimeter in one click.

![Attack Chain Investigation Kill Chain](./images/04-incidents-killchain.png)

---

### 5. Full-Traffic Forensics · Interactive Waveform, A ↔ B Slicing & Isolated Alert PCAP Archive
Eliminates slow full-disk PCAP scans with a pure-Go zero-latency ring-buffer capture engine, SQLite byte-offset indexing, and dual-directory retention:
- **Dual-Directory Retention**: Full-Traffic Ring Buffer (`/data/logs/pcaps`, default **10 GB / 1 day**) plus physically isolated **Alert Forensics Archive** (`/data/logs/alert-pcaps`, default **10 GB / 30 days**) so high-volume traffic never overwrites historical alert evidence.
- **Interactive Waveform & Arbitrary Slicing**: Drag-brush any time window on the live waveform, filter by **All Traffic / Single IP or CIDR / Pairwise A ↔ B**, multi-port, protocol, or Rule SID, preview bidirectional Request/Response & Hex inline, and stream-export up to **1 GB / 2M packets** via **`O(1)` `ReadAt` offset slicing**.
- Also supports **3-tier alert PCAP export** (*Full Session / Request+Response / Matched Payload*), **batch ZIP export of up to 20 alerts**, and **Drag-and-Drop Offline PCAP / PCAPNG Analysis**.

![Full-Traffic Forensics & O(1) PCAP Slicing](./images/11-traffic-forensics.png)

---

### 6. Application Protocol Identification (DPI) · 4,489 Apps (36 Categories) & Point-in-Time Host Scrubber
Identifies **4,489 application and port protocols across 36 enterprise categories**—covering **LLMs/AI tools, IM & conferencing, DevOps/Git, Cloud/CDN, databases, cloud drives, HR/Recruiting, media, and risky tunneling/mining tools**. Filter Top-200 sites by category pills and click any internal host to scrub its exact web visits at any point in time (e.g., `02:00`) at 60fps alongside bandwidth and restored files.

![Application Protocol Identification DPI](./images/07-dpi-apps.png)

---

### 7. DPI Data Loss Prevention (DPI-DLP) · Full-Channel Exfiltration Control
Unifies 220+ DPI channel classifiers, dual-mode HTTPS decryption, and restored file inspection (natively unpacking `.docx`, `.xlsx`, `.pptx`, `.sql`, and `.csv`):
- Ships with **48 precision DLP rules** featuring **GB11643 national ID checksum validation, Luhn bank card verification**, phone numbers, cloud AK/SK credentials, private keys, database connection strings, and custom confidential keywords.
- Prevents unauthorized leakage of source code, contracts, and PII via **public AI chatbots, personal cloud drives, code hosting platforms, or covert channels**, with automatic sample redaction and a built-in **live redaction test sandbox**.

![DPI Data Loss Prevention Center](./images/08-dpi-dlp.png)

---

### 8. Traffic File Restoration & Malware Evidence Forensics
Leveraging native `file-store v2`, automatically reconstructs files transferred over `HTTP`, `SMB`, `FTP`, and `SMTP`—including PHP/JSP WebShells, shell scripts, ELF/PE executables, and exported SQL/CSV/archive dumps. Automatically calculates **SHA-256 / MD5**, verifies real magic-byte file headers, classifies risk severity, and deduplicates stored evidence.

![Traffic File Restoration & Forensics](./images/10-file-restoration.png)

---

### 9. Full-Protocol Audit Logs · 18 Protocol Categories with Single-Flow Slicing
Captures rich structured metadata across **18 active protocol categories** to expose lateral movement and covert channels even when attackers use valid credentials—with structured field inspection and **single-flow `O(1)` PCAP slicing** on every log row:
- **Network Sessions**: `HTTP`, `DNS`, `SSL / TLS` (SNI/JA3/Cert), `SSH`, `RDP`, `ICMP`
- **C2 & Lateral Movement**: `SMB` (Commands/Shares), `LDAP`, `DCERPC`, `Kerberos`, `FTP`, `TELNET`, `SOCKS`
- **Mail, Database & Infrastructure**: `SMTP / IMAP / POP3`, `MySQL / PostgreSQL / Redis / SQL`, `DHCP`, `QUIC / HTTP3`, `SNMP / SIP / NFS / TFTP`

![Full-Protocol Audit Logs](./images/17-protocol-audit.png)

---

### 10. Rule Catalog & Whitelisting · 96,831 Unified Rules, 58-Class 3D Taxonomy & 6 One-Click Noise-Reduction Pools
- Unified catalog of **`96,831` rules** (**`95,746` signature rules**, **`149` semantic/AST rules**, and **`936` behavioral & DPI rules**) with full CVSS quantitative grading, 4 structured upstream metadata columns, and **20 Threat / 22 Vulnerability / 16 Asset** 3D classification.
- One-click protection presets (**Balanced Recommended ~47K high-value rules / Full Strict / High-Risk Active Drop**), **6 One-Click Noise-Reduction Pools** (Normal Behavior `10,628`, Adware/PUP `2,158`, All Low Severity `13,856` protecting `376` Flowbit rules, Legacy Malware `13,914`, Pre-2015 Legacy Web/CMS `4,411`, and ICS `452`), **Policy Zones**, URI-level whitelisting, and scanner maintenance windows.
- Protected commercial rule sets support cloud commercial rule sync and commercial offline rule packages (`.pkg`), verified via official digital signature verification and authorized device-binding validation before engine hot-reload.

![Rule Catalog & Whitelisting](./images/13-rules-catalog.png)

---

### 11. Threat Intelligence · 436K+ O(1) Hash IOCs & Crowd Defense
- Aggregates **436,000+ multi-source IOCs** (malicious IPs, C2/phishing domains, URLs, malware hashes) compiled into an **`O(1)` in-memory hash dataset** for near-zero latency impact.
- Supports scheduled daily cloud sync, offline air-gapped template imports, and an opt-in, privacy-redacted **Crowd Threat Intelligence** sharing network protected by multi-node anti-poisoning consensus.

![Threat Intelligence Center](./images/14-threat-intel.png)

---

### 12. Dual-Mode HTTPS Decryption & Full-Plaintext Semantic Audit
Eliminates encrypted blind spots while safeguarding private keys at rest with **high-strength encrypted storage**:
- **Inbound HTTPS Offload Gateway (`:9445`)**: Protects your own Web/API endpoints with zero client certificate installation.
- **Outbound Enterprise Root CA Proxy (`:9446`)**: Inspects outbound encrypted enterprise traffic.
- Decrypted requests and responses feed directly into **296 anti-evasion semantic rules** and the **DLP engine**, supporting out-of-band alerting or **real-time HTTP 403 blocking**, built-in CC rate limiting, credential masking, and one-click self-testing.

![Dual-Mode HTTPS Decryption Audit Center](./images/09-https-decrypt.png)

---

### 13. Counter-AI Active Defense · Automated AI Pentest Detection & Deception
Purpose-built to defend against autonomous LLM-driven penetration testing agents (PentestGPT / Claude / Codex / MCP Agents):
- **5-Dimensional AI Behavioral Scoring**: Detects LLM think-execute cadence (2.5s–28s inference rhythm), Observe-Mutate error-driven payload adaptation, rapid cross-category probing, headless agent fingerprints, and API path enumeration.
- **4 Compliant Perimeter Deception Defenses**: On dedicated decoy port (`:9088`), deploy **Token-Burning Tarpit Mazes** (slow-drip responses + synthetic Swagger/admin trees), **Defensive Prompt Guidance**, and **Canary Credential Attribution**—draining attacker token budgets while triggering automated firewall/SOAR bans.

![Counter-AI Active Defense Center](./images/06-counter-ai.png)

---

### 14. MLPS 2.0 Compliance & Audit Evidence Center (GB/T 22239-2019 Level 3)
- Automated scoring and evidence checks across **14 national compliance clauses**, complete with **One-Click Baseline Hardening** and **One-Click Compliance Evidence Report Export (HTML / PDF / Markdown)**.
- Enforces true **Separation of Duties (3-Role RBAC)** (`admin`, `analyst`, `auditor` hard-enforced on the backend), strong password policies, login lockout, offline TOTP 2FA, management IP allowlisting, **180-day compliance log retention lock**, and real-time **SIEM Syslog (`CEF / RFC5424 / JSON`)** forwarding.

![Compliance & Audit Evidence Center](./images/05-compliance.png)

---

### 15. Security Analytics & Sensor Health Reports
Generate executive-ready organization-wide or **per-department security reports** alongside **sensor operational health reports** (throughput, packet drop rate, decoder stats, disk watermark). Supports scheduled automated delivery (Email / Feishu / DingTalk / WeCom) and one-click export in **PDF, HTML, Markdown, and Excel CSV**.

![Analytics & Sensor Reports Center](./images/16-reports.png)

---

### 16. Self-Learning UEBA Traffic Baselines & 10 Real-Time NDR Engines
- **UEBA Behavioral Modeling**: Continuously learns 7–14 day normal outbound habits, active hours, and known domains per internal host to catch rule-less anomalies like sudden late-night database exfiltration;
- **10 Pure-Go Real-Time NDR Engines**: Covers encrypted JA3/JA4 fingerprinting, DNS tunneling/DGA, WebShell static tainting, PE/ELF heuristics, 5-layer anti-FP C2 Beaconing, AD attacks (Kerberoasting/BloodHound), Stratum cryptomining, DoH shadow channels, and 45s Exploit-to-Egress compromise correlation.

![Self-Learning UEBA Traffic Baselines](./images/20-ueba-baseline.png)

![10 Real-Time NDR Behavioral Engines](./images/23-ndr-engine.png)

---

### 17. Application Fingerprint Library · 24,953 Fingerprints & Version-Aware Denoising
- Combines **24,953 verified protocol/content fingerprints** across 8 evidence dimensions (HTTP headers, anti-404 paths, HTML title/body, TLS certs, SSH banners, SNMP, L7 protocols, and DPI linkage) with **passive + active extraction** and **custom AND/OR/NOT multi-condition rules**.
- Automatically tags assets across 370+ L3 products and extracts software versions to power **Asset-Context Mutual-Exclusion Denoising** and **Version-Aware Targeted Denoising**.

![Application Fingerprint Library](./images/24-asset-fingerprints.png)

---

### 18. Open API Gateway · Scoped Integration for SOC / SOAR / CMDB
- Standardized REST Open API across all editions (**Community read-only**, **Pro read/write automation**, **Enterprise unlimited quota & IP allowlisting**) with token lifecycle governance linked to creator account status.

![Open API Gateway](./images/25-openapi-gateway.png)

---

### 19. MITRE ATT&CK Full 3-Matrix Knowledge Base (Free Across All Editions)
- Built-in **Enterprise / ICS / Mobile** matrices with **202 techniques, 96 malware/tools, 46 APT groups, and 38 incident response SOPs**, updated free via cloud hot-sync or 9-in-1 offline `.pkg`.

![MITRE ATT&CK 3-Matrix Knowledge Base](./images/26-mitre-kb.png)

---

## 🚀 5-Minute Quick Start

### 1. System & Hardware Requirements

| Specification | Entry / Lab Test | Standard Production (Recommended) | High-Throughput / Multi-VLAN |
| :--- | :--- | :--- | :--- |
| **CPU / RAM** | `2 vCPU / 4 GB` | `4 vCPU / 8 GB` | `8+ vCPU / 16–32 GB` |
| **Disk** | `≥ 64 GB SSD` | `256–512 GB SSD` | `512 GB–2 TB NVMe SSD` |
| **Architectures** | `x86_64 (amd64)`, `aarch64 (arm64)` | Same | Same |
| **Operating Systems** | Ubuntu 20.04+ / Debian 11+ / CentOS 7+/8+ / Rocky / AlmaLinux / Anolis / openEuler / Kylin / UOS | Same | Same |
| **Container Runtime** | Docker `20.10+` & **Docker Compose v2** (`main.sh` installs automatically if missing) | Same | Same |

> [!TIP]
> For production deployments, allocate **at least 100 GB SSD** to accommodate log rotation, ring-buffer PCAP storage, and 180-day compliance retention.

---

### 2. Download the Offline Release Package

Clone this repository (or download `main.sh` and `docker-compose.yml`), then download the matching architecture archive from **GitHub Releases** into the same directory:

```text
.
├── main.sh                                # Fully automated one-click installer
├── docker-compose.yml                     # Production dual-container Compose file
├── jingjie-offline-v1.6.0-amd64.tar.gz    # For x86_64 / amd64 Linux hosts
├── jingjie-offline-v1.6.0-arm64.tar.gz    # For ARM64 / aarch64 Linux hosts
└── docker-offline/                        # (Optional) Offline Docker RPM/DEB packages for air-gapped hosts
```

---

### 3. Option A: Fully Automated One-Click Deploy (Recommended)

```bash
chmod +x main.sh
sudo ./main.sh
```

To deploy a specific offline package archive explicitly:

```bash
sudo ./main.sh jingjie-offline-v1.6.0-amd64.tar.gz
```

`main.sh` automatically executes 6 stages:
1. Detects host CPU architecture (`amd64`/`arm64`) and ensures Docker & Compose v2 are installed and running;
2. Validates the archive against tar path traversal / symlinks / control characters and unpacks into a `0700` isolated temp directory;
3. Verifies `SHA256SUMS` integrity;
4. Loads offline container images (`jingjie-engine` & `jingjie-server`) and cleans up temp files;
5. Checks port conflicts, atomically generates a `0600`-permissioned `.env`, and preserves existing Compose project volumes on upgrades;
6. Launches both containers and waits until both report `healthy`.

---

### 4. Option B: Fully Air-Gapped (No Internet) Deployment

If the target server has no internet access and does not have Docker installed yet:
1. Download the offline Docker `.rpm` or `.deb` packages (including `docker-compose-plugin`) on a matching online host;
2. Place them inside `./docker-offline/` next to `main.sh`;
3. Run `sudo ./main.sh`—the script automatically installs Docker offline and brings up JingJie with zero external network calls.

---

### 5. Option C: Manual Unpack or Pure Docker Compose

```bash
# Unpack archive & verify SHA-256 checksums
tar -xzf jingjie-offline-v1.6.0-amd64.tar.gz
cd jingjie-offline-v1.6.0-amd64
sha256sum -c SHA256SUMS

# Either run the bundled installer or load + compose directly
sudo ./install.sh
# OR:
docker load -i images.tar.gz && docker compose up -d
```

---

## 🔐 Access URLs & Default Credentials

Once both containers are `healthy`, open your browser:

| Service | Default URL | Notes |
| :--- | :--- | :--- |
| **HTTPS Console (Recommended)** | `https://<SERVER_IP>:9443` | Uses a self-signed cert on first boot; override with `OPENIPS_HTTPS_PORT` |
| **HTTP Console (Fallback)** | `http://<SERVER_IP>:9080` | LAN quick-access port; override with `OPENIPS_PORT` |
| **Counter-AI Decoy Port** | `http://<SERVER_IP>:9088` | Disabled by default; enable on demand in the console (`OPENIPS_DECOY_PORT`) |
| **HTTPS Decryption Ports** | `https://<SERVER_IP>:9445` / `http://<SERVER_IP>:9446` | Inbound offload / Outbound enterprise CA proxy; disabled by default |

### Built-in 3-Role RBAC Default Accounts

JingJie ships with three pre-configured Separation-of-Duties accounts (also documented in `DEPLOY_README.txt` inside the offline tarball):

| Role | Username | Default Password | Scope of Permissions |
| :--- | :---: | :---: | :--- |
| **System Admin (`admin`)** | `admin` | `JingJie@2026` | User & RBAC management, network/interface settings, backups, licensing, engine restarts |
| **Security Admin (`analyst`)** | `secadmin` | `SecAdmin@2026` | Alert triage & response, rules, threat intel, DPI-DLP, HTTPS decryption, blocking & SOAR |
| **Security Auditor (`auditor`)** | `auditor` | `Auditor@2026` | Global read-only inspection, security audit logs, compliance & analytics report export |

> [!CAUTION]
> **Security Notice**: Immediately change all three default passwords upon first login, enable **Offline TOTP 2FA** and **Management IP Allowlisting**, and **NEVER expose management ports `9443` / `9080` directly to the public internet**.

---

## 📦 Editions & Free 30-Day Enterprise Trial

All editions run on the exact same hardened offline container images with **unlimited internal assets across every tier** (maximizing asset-context false-positive denoising). Out of the box, JingJie runs as the **forever-free Community Edition** and unlocks higher tiers instantly via a signed `.lic` license file:

| Edition | Best For | Included Capabilities |
| :--- | :--- | :--- |
| **Community (Free Forever)** | Security researchers, labs, small perimeter monitoring | Out-of-band IDS, real-time alerts & hit-sample trajectories, **unlimited asset inventory & department CSV import**, **MITRE ATT&CK 3-matrix knowledge base (free cloud hot-updates)**, **free offline GeoIP attribution**, **Open API (read-only)**, **AI single-alert triage (BYO API Key / Ollama)**, **manual source IP block/unblock**, **traffic file restoration**, **basic DPI**, **SOC Command Big Screen (official branding)**, single-alert PCAP slicing, offline PCAP drag-and-drop analysis, 51K+ open rules, 45 basic semantic rules, 50 custom IOCs & free offline community `.pkg` |
| **Pro Edition** | Enterprise active defense & forensics productivity | Unlocks daily cloud commercial rule sync for **95K+ protected Pro commercial rules**, **436K+ commercial threat intel (unlimited IOCs)** & Crowd Defense, **Pro 4-language AST commercial semantic rules (cloud/offline sync)**, **Open API (read/write)**, **Inline Dual-NIC IPS + threshold auto-block + SOAR**, **Dual-Mode HTTPS Decryption**, **Attack Chain & compromise classification**, **Precision PCAP search & batch slicing**, **scheduled department reports**, unlimited assets / 5 users / 180-day retention; self-service purchase on [JingJie Cloud](https://openips.fondness.com.cn/cloud) (**¥1,500/quarter · ¥4,999/year**) with **24×7 automatic `.lic` issuance** |
| **Enterprise Compliance / Appliance** | Government, healthcare, universities, air-gapped networks & OEM | Everything in Pro + **full enterprise/exercise rules & air-gapped 9-in-1 commercial offline rule packages (`.pkg`, with official digital signature verification & authorized device-binding validation)**, **Open API (unlimited quota & IP allowlisting)**, **MLPS 2.0 Compliance Center + strict 3-Role RBAC + SIEM/Syslog**, **10 Pure-Go NDR behavioral engines + UEBA self-learning baselines**, **AI Automated Pentest Detection + `:9088` Counter-AI Deception Maze**, **4,489 DPI apps (36 categories) + 24,953 asset fingerprints + 296 full semantic rules + 48 DLP rules**, **Multi-Sensor Fleet Management**, **OEM deep white-labeling**, unlimited assets/users & 365-day retention |

> **Free 30-Day Enterprise Trial & One-Click Pull**: Export your host's `.req` license request file from **License & Updates**, submit it on [JingJie Cloud](https://openips.fondness.com.cn/cloud) to claim a **free 30-day Enterprise Trial** (evaluates Inline IPS, UEBA, 10 NDR engines, Counter-AI, Compliance, 3-Role RBAC & Fleet Management on Community/Trial edition rules & 50-IOC quota; excludes commercial offline rule packages and OEM) or purchase **Pro Edition**, then click **Pull Issued License** to activate automatically (see [Help Docs](https://openips.fondness.com.cn/docs)).

---

## ⚙️ Ports, Environment Variables & Network Modes

### 1. Custom Ports & Environment Variables

To override any default port during installation, pass environment variables with `sudo -E`:

```bash
OPENIPS_PORT=9081 OPENIPS_HTTPS_PORT=9444 sudo -E ./main.sh
```

| Variable | Default | Description |
| :--- | :--- | :--- |
| `OPENIPS_HTTPS_PORT` | `9443` | Host port for HTTPS Web Console |
| `OPENIPS_PORT` | `9080` | Host port for HTTP Web Console |
| `OPENIPS_DECOY_PORT` | `9088` | Host port for Counter-AI Deception Decoy |
| `OPENIPS_TLS_INBOUND_PORT` | `9445` | Host port for Inbound HTTPS Offload Gateway |
| `OPENIPS_TLS_OUTBOUND_PORT` | `9446` | Host port for Outbound Enterprise CA Proxy |
| `SURICATA_MODE` | `ids` | Initial detection mode (`ids` out-of-band / `ips` inline) |
| `SURICATA_INTERFACE` | *(auto-detect)* | Initial capture network interface (e.g. `eth0`, `ens192`) |
| `OPENIPS_CLOUD_URL` | `https://openips.fondness.com.cn` | Cloud license & feed sync base URL (unused in air-gapped mode) |
| `TZ` | `Asia/Shanghai` | Container timezone |

### 2. Supported Network Deployment Modes

| Mode | NIC Requirement | Network Risk | Typical Use Case |
| :--- | :--- | :--- | :--- |
| **Out-of-Band IDS** *(Default)* | 1 mirror NIC (switch SPAN / TAP) | **Zero downtime risk** | Core switch monitoring, compliance audit, zero-risk 7-day security assessment |
| **Inline Transparent Bridge IPS** | 2 inline NICs (Port A ⇄ Port B) | Inline traffic path (hardware Bypass recommended) | DMZ enforcement, real-time first-packet blocking |
| **Single-NIC NFQUEUE** | 1 NIC (`--queue-bypass`) | Auto-bypass on process exit | Existing Linux router / edge gateway hosts |

---

## 🛠️ Upgrades, Persistence & Daily Operations

### 1. Volumes
- `openips_data`: Persistent data volume storing configs, SQLite hot/cold DBs, logs, and active licenses (**preserved across restarts and upgrades**).
- `openips_rules_mem`: Isolated runtime working volume for protected rule sets shared read-only between containers and engine hot-reloads.

### 2. Seamless Version Upgrade (Online & Offline)
- **Online One-Click Upgrade (Recommended)**: Click **Check & Update** in the console (**About System**), or run on the host:
```bash
sudo ./main.sh upgrade
```
- **Offline Archive Upgrade**: Drop the newer `jingjie-offline-v1.6.0-<arch>.tar.gz` into the directory and re-run:
```bash
sudo ./main.sh
```
Both methods verify official digital signatures / SHA-256 checksums, automatically inherit the existing Compose project name, and **preserve all historical data, configurations, and active licenses** (with 30s automatic rollback on failure).

### 3. Common Operations Cheat Sheet

```bash
# Check container health and status
docker compose ps

# Follow live logs
docker compose logs -f

# Inspect last 200 log lines of console or detection engine
docker compose logs --tail=200 server
docker compose logs --tail=200 suricata

# Restart all services
docker compose restart

# Live CPU & memory usage
docker stats jingjie-server jingjie-engine

# Stop containers while preserving all data & license
docker compose down

# Full uninstall including ALL persistent volumes (IRREVERSIBLE!)
docker compose down -v
```

---

## ❓ FAQ

<details>
<summary><b>1. Port conflict error when running sudo ./main.sh?</b></summary>

Override the conflicting port(s) and preserve env vars with `sudo -E`:
```bash
OPENIPS_PORT=9081 OPENIPS_HTTPS_PORT=9444 sudo -E ./main.sh
```
</details>

<details>
<summary><b>2. Error: Docker Compose v2 plugin not found?</b></summary>

JingJie requires Docker Compose v2 (`docker compose`, space-separated) and does not support legacy Python `docker-compose` v1. Install `docker-compose-plugin` (or `docker-compose-v2` on Ubuntu/Debian) and re-run `sudo ./main.sh`.
</details>

<details>
<summary><b>3. How do I deploy on a completely air-gapped host without Docker?</b></summary>

Download the matching OS Docker `.rpm` or `.deb` packages (including `docker-compose-plugin`) on an online machine, place them in `./docker-offline/`, and run `sudo ./main.sh`.
</details>

<details>
<summary><b>4. How do I avoid losing data or licenses when upgrading?</b></summary>

Never run `docker compose down -v` and do not change the Compose project name (`jingjie` by default). Simply place the new `.tar.gz` in the same folder and execute `sudo ./main.sh`.
</details>

<details>
<summary><b>5. Does changing server hardware affect a commercial license?</b></summary>

Commercial licenses are bound to host hardware fingerprints. Regular software upgrades and container restarts never invalidate a license; if you plan to migrate to a new physical server or motherboard, export a config backup from the console and contact official support for license migration.
</details>

---

## 📄 License & Support

- **Copyright**: © **Beijing Qianyue Technology Co., Ltd.** (JingJie Security). All rights reserved.
- **Official Documentation**: [https://openips.fondness.com.cn/docs](https://openips.fondness.com.cn/docs) (Deployment, IDS/IPS setup, `.req` licensing & FAQ)
- **Issues & Feedback**: Please open a GitHub **Issue** with your OS (`cat /etc/os-release`), architecture (`uname -m`), and `docker compose ps` output (remember to redact private IPs and credentials).
- **Commercial Licensing, Partner & OEM Inquiries**: Submit a Procurement Consultation on the [Official Portal](https://openips.fondness.com.cn).
