<div align="center">

<img src="./images/logo.png" width="112" height="112" alt="靖界 · 边界入侵检测与防御系统 Logo" />

# 靖界 · 边界入侵检测与防御系统
### JingJie Perimeter IDS/IPS

**靖安边疆，明晰安全之界 —— 新一代轻量级商业边界入侵检测、主动防御与全流量取证平台**

<p>
  <a href="https://openips.fondness.com.cn">🏠 官方门户</a> &nbsp;|&nbsp;
  <a href="https://openips.fondness.com.cn/docs">📖 帮助文档</a> &nbsp;|&nbsp;
  <a href="https://openips.fondness.com.cn/whitepaper">📄 技术白皮书</a> &nbsp;|&nbsp;
  <a href="https://openips.fondness.com.cn/cloud">☁️ 靖界安全云</a> &nbsp;|&nbsp;
  <a href="#-v160-核心更新亮点">✨ v1.6.0 更新</a> &nbsp;|&nbsp;
  <a href="#-5-分钟快速部署">🚀 快速部署</a> &nbsp;|&nbsp;
  <a href="#-三大版本梯队对比">📦 版本对比</a> &nbsp;|&nbsp;
  <a href="./README.md">🇺🇸 English</a>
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
  <img src="https://img.shields.io/badge/Vendor-%E5%8C%97%E4%BA%AC%E6%BD%9C%E6%9C%88%E7%A7%91%E6%8A%80-1f6feb?style=flat-square" alt="Vendor" />
</p>

</div>

---

## 👋 简介（Introduction）

**靖界 · 边界入侵检测与防御系统（JingJie Perimeter IDS/IPS）** 是由 **北京潜月科技有限公司** 打造的新一代轻量级企业边界安全与全流量取证平台。

系统彻底摒弃臃肿的 Elasticsearch / ELK 集群，以 **「C/Rust 高速数据面 + 纯 Go 深度控制面 + 自研 SQLite WAL 冷热分库」** 极简双容器形态，将常驻内存压至 **`< 1 GB`**，全面覆盖 `SQLi`、`XSS`、`RCE`、`LFI`、`JNDI`、`SSRF`、`XXE`、`SSTI`、`WebShell`、`C2 Beaconing`、`DNS Tunnel`、`Bruteforce`、`Lateral Movement`、`AI Pentest Agent`、`Sensitive Data Exfiltration` 等全栈网络攻击与数据泄露威胁。

无论是百兆小微边界、千兆政企/医院/高校出口、纯断网专网，还是 2000 元级国产化信创工控硬件盒子（`x86_64` / `ARM64` 鲲鹏、飞腾、麒麟、统信 UOS），均可 **5 分钟开箱即用**。

---

## ✨ v1.6.0 核心更新亮点

![靖界 v1.6.0 重磅发布](./images/jingjie-v1.6-launch-poster-cn.jpg)

- **全景规则库 `96,831` 条科学重构：全库 CVSS 量化定级 × 58 类精细三维分类 × 4 列上游结构化元数据**：
  - 全景规则库涵盖 **`96,831` 条**（特征规则 **`95,746` 条** + 语义/AST **`149` 条** + 行为与 DPI **`936` 条**），全量完成 CVSS 量化定级与四级硬分档（危急 `1,678` / 高危 `73,130` / 中危 `6,706` / 低危 `14,232`），扫描探测精准区分为背景泛扫（低危）与专业渗透漏扫（中危）；
  - 三维分类体系由粗放混装升级为 **58 个独立大类（`20` 威胁 / `22` 漏洞 / `16` 资产）**：独立拆出勒索软件、挖矿木马、WebShell 与后门管理、内网穿透与代理隧道、远程控制与运维工具及广告软件/PUP，完整保留全部 9 大防守资产根类并同步回刷存量历史告警，与 **24,953 条应用指纹** 平滑兼容；
  - 新增入库 **4 列上游结构化元数据**（前置依赖标记 `flowbits_noalert`、规则创建年份、更新年份与上游置信度），开机自动完成结构化回填，大幅提升关联前置规则保护与历史老旧规则识别准确度。
- **6 大一键智能降噪池（含去重净关实时统计与悬停白话安全依据）**：
  - 规则管理页全面升级 **6 大一键智能降噪策略**：**关闭正常行为（`10,628` 条）**、**关闭广告软件/PUP（`2,158` 条）**、**关闭全部低危（`13,856` 条，自动保护 `376` 条 Flowbit 关联前置规则并实时展示去重净增数）**、**关闭陈旧历史木马（`13,914` 条，严格保留现役常青家族、APT、WebShell、通用攻击与工控规则）**、**关闭 2015 年前古董 Web/CMS（`4,411` 条，可选降噪、不改原定级、永久保护 CISA KEV 与现代组件）** 及 **关闭工控协议（`452` 条）**；
  - 日常三池并集（正常 ∪ 低危 ∪ 陈旧木马）可一键静音 **`26,249` 条** 低价值噪音，稳稳保留 **`69,497` 条** 核心活跃高/中危实战规则（叠加古董 Web/CMS 保留 `65,086` 条）。
- **二阶语义与 NDR 正常心跳/C2 精准分流 × 全流量压缩留存 × DLP `.zip` 证据库**：
  - 历经多轮全协议红蓝对抗深度治理，在标准基准语料实测中保持极低误报（实测误报率 `0.00%`）与高召回表现：二阶 AST 语义引擎深度适配企业研发/办公复杂载荷与 HTTP 200 业务拒访页防误判；NDR 引擎理顺 **60+ 企业核心基础设施协议** 正常心跳与 C2 边界；被动资产指纹扩充 **60+ 国产数据库、中间件与 AI 平台** 精确版本提取；
  - 全流量溯源默认启用大象流首包截断与自动压缩长留存（告警专属取证 PCAP 物理目录独立留存不受影响）；DPI-DLP 新增 **`.zip` 外泄文件证据库**（支持 GB/TB 容量控制与三权权限核实下载）与反绕过解析升级。
- **一线 SOC 值守体验与新手引导全面升级**：
  - 上线 **首次登录 4 章节 20 步聚光灯交互式新手引导**（覆盖全站 14 大核心模块，支持章节直跳与随时重开）；
  - 告警详情抽屉新增 **「处置后自动下一条」**、**全键盘流式处置 + 一键撤销 Toast**、**±15 分钟跨模块上下文联动溯源** 及 **`1280px` 笔记本屏深度适配**（载荷可视区大幅提升），同步完整继承 `78 MB` 精简 `FROM scratch` 检测引擎镜像、内置技术白皮书、免费 MITRE ATT&CK 三大矩阵、离线 GeoIP 与 Open API 开放网关。

---

## 💡 工作原理与极简架构（How It Works）

```mermaid
flowchart LR
    NET["企业边界 / 核心交换机<br/>旁路 SPAN 镜像 (IDS) 或 双网卡串联 (Inline IPS)"] --> ENG["高速数据面容器<br/>9.5万+规则 · 43万+ O(1) IOC · 4,489 DPI · 18类协议解析 · file-store v2 · 环形录包"]
    ENG -->|"零延迟流式管线"| CTRL["纯 Go 深度控制面容器<br/>四语言 AST 语义引擎 (<0.1ms) · 10大 NDR · UEBA 基线 · DPI-DLP · 双模 HTTPS 解密 · Counter-AI"]
    CTRL --> DB["SQLite WAL 冷热分库<br/>热配置库 + 按月冷日志库 + O(1) 字节偏移索引"]
    CTRL --> UI["Web 安全控制台 (:9443) & SOC 态势指挥大屏<br/>实时告警 · Kill Chain 攻击链 · 三档切包 · 等保 2.0 · 报表推送"]
    CTRL --> SOAR["主动防御与联动<br/>串联 DROP · 旁路 RST · SOAR 防火墙/云安全组 · SIEM Syslog"]
```

- **去 ELK 化轻量化底座**：双容器常驻内存 `< 1 GB`，规则热重载 `< 10s`，彻底告别动辄 16G~32G 内存的传统态势套件。
- **零断网部署弹性**：支持 **旁路监测（IDS，零侵入）**、**串联透明桥接（Inline IPS，首包硬阻断）** 与 **NFQUEUE 网关串联** 平滑切换，所有变更强制语法预检、失败自动回滚。
- **商业级容器加固**：无特权容器运行、控制台非 root 只读文件系统、`cap_drop: ALL`，受保护的商业规则集经官方数字签名校验与授权设备绑定校验后安全完成引擎热重载。

---

## 🖼️ 全景功能与实机界面预览

以下全部 19 张实机截图均来自 **靖界 · 边界入侵检测与防御系统** 真实运行环境（`1440×900` 实机直出），按 **态势指挥大屏 → 全流量溯源与日常核心检测 → 进阶纵深防线 → 应用指纹/开放生态 → 合规与报表闭环** 全景展示。

### 1. SOC 态势指挥大屏 · 一屏统揽全域攻防
专为政企指挥中心、护网重保值班室与客户展厅打造的暗夜赛博指挥视角——通过 WebSocket 实时推送，将 **外部与内网攻防地理飞线拓扑、全域安全指数评分、攻击场景分布、Top 受告警部门热力排行、AI 渗透反制战报** 与 **实时威胁播报墙** 融于一屏，开箱即享旗舰级态势大屏。

![靖界 SOC 态势指挥大屏](./images/02-bigscreen.png)

---

### 2. 态势大盘驾驶舱 · 引擎脉搏与降噪成效一目了然
一屏掌握引擎健康状态、活跃规则集、今日威胁事件、**二阶语义降噪自动剔除的疑似误报数量**，以及设备实时吞吐与 **今日 / 近 3 天 / 近 7 天 / 近 30 天** 多周期流量趋势。

![靖界态势大盘](./images/01-dashboard.png)

---

### 3. 实时告警中心 · 四阶纵深检测 + 亚毫秒语义双内核
独创纯离线、亚毫秒级 **「四阶深度研判引擎」**，彻底终结传统 IDS 的“误报风暴”与“只报攻击、不知成败”痛点：
- **纯 Go 四语言 AST 语义引擎（`< 0.1 ms`）**：融合 SQL / JS / Shell / PHP 编译器级 AST 语法树解析与自研词法状态机，自动剥离双重 URL、Unicode/Hex、HTML 实体与 SQL 注释混淆，对 `SQLi` / `XSS` / `RCE` / `LFI` / `JNDI` / `SSRF` / `XXE` / `SSTI` 做真实语法校验，并联动资产上下文自动降噪——正常业务自动标记为 **「疑似误报」** 折叠降噪，变形绕过由独立语义引擎兜底揪出；
- **攻击结果自动定性**：结合 HTTP 状态码、敏感回显、高危文件落地与外联行为，自动标出 **🔴 疑似打穿**、**🟡 攻击尝试** 与 **🟢 已阻断**，并支持按需调用 DeepSeek / 通义千问 / 私有化 Ollama 生成中文深度处置建议；
- **原始 vs 解码对比 + 一键三档切包**：黑白双栏直观对比原始载荷与多层解码还原后的明文（如反弹 Shell），顶部一键导出三档精准 PCAP 或封禁/加白。

![实时告警中心与告警详情抽屉](./images/03-alerts-semantic.png)

---

### 4. 攻击链研判 · 从左到右 Kill Chain 横向时间轴
自动按攻击源聚合零散告警，依据时间先后与 **MITRE ATT&CK 三大矩阵（Enterprise / ICS / Mobile · 202 技术 · 96 恶意软件/工具 · 46 APT · 38 应急 SOP，全版本免费云端热更新）** 绘制从左到右的可视化攻击演化时间轴，同步标注**全版本免费的离线 GeoIP 归属地**、风险评分与独立语义检出节点；点击任意节点即可钻取原始载荷、导出单节点 PCAP 或一键全网封禁攻击源。

![攻击链研判图谱](./images/04-incidents-killchain.png)

---

### 5. 全流量溯源 · 交互式波形刷选、A ↔ B 互访切包与告警 PCAP 物理隔离
自研纯 Go 零延迟环形录包、SQLite 字节偏移索引与双目录物理隔离留存架构，彻底告别全盘扫描：
- **双目录物理隔离留存**：全流量环形目录（`/data/logs/pcaps`，默认 **10 GB / 1 天**，满额环形覆盖）与 **告警取证 PCAP 专属目录**（`/data/logs/alert-pcaps`，默认 **10 GB / 30 天**），大流量冲击永不冲掉历史告警证据；
- **任意时间段与任意 IP / 两机互访精准切包**：支持在实时波形图上直接拖拽刷选时段，按 **全网全流量 / 单 IP 或网段 / 两机互访 A ↔ B**、多端口、协议与规则 SID 毫秒级检索，抽屉内即时预览双向 Request/Response 与 Hex 报文，并通过 **`O(1)` `ReadAt` 字节偏移流式导出**（单次最高 1 GB / 200 万包）；
- 同步支持告警详情 **三档精准切包**、**最多 20 条告警批量打包 ZIP PCAP** 及 **离线 PCAP / PCAPNG 拖拽分析**。

![全流量溯源与 O(1) 切包](./images/11-traffic-forensics.png)

---

### 6. 应用协议识别（DPI） · 36 大类 4,489 条特征与单机时间点回溯
内置 **4,489 条应用与端口协议特征（覆盖 36 个企业大类）**，全面识别 **AI 大模型、IM 会议、研发开源、云与 CDN、数据库、网盘、招聘求职、视频游戏及高危穿透/挖矿**；全网网站排行支持大类胶囊筛选与 Top 200 检索，点击任意内网主机即可通过 **60fps 时间点回溯游标** 精准定位该主机在任意时刻（如 `02:00`）访问过的网站、上下行流量与还原文件。

![应用协议识别 DPI](./images/07-dpi-apps.png)

---

### 7. DPI 防数据泄露（DPI-DLP） · 全通道敏感外传管控
深度融合 220+ DPI 通道识别、双模 HTTPS 解密与流量文件还原（原生解包 `.docx / .xlsx / .pptx / .sql / .csv`）：
- 内置 **48 条精细 DLP 规则**，支持 **GB11643 身份证校验位数学验算、Luhn 银行卡号验算**、手机号、云厂商 AK/SK、私钥、数据库连接串及自定义密级关键词；
- 严防员工通过 **公网 AI 大模型、个人网盘、代码托管平台或隐蔽信道** 外传源码、合同与客户隐私，敏感样本自动打码脱敏存储，并配备 **在线脱敏检测沙箱** 随时调试策略。

![DPI 全通道防数据泄露中心](./images/08-dpi-dlp.png)

---

### 8. 流量文件还原 · 无感剥离恶意样本与敏感导出
依托底层 `file-store v2` 能力，在规则触发或高危传输时**无感还原 HTTP / SMB / FTP / SMTP 中传输的完整文件**（PHP/JSP WebShell、Shell 脚本、ELF/PE 可执行程序、CSV/SQL/归档数据），自动计算 **SHA-256 / MD5**、校验文件魔术头、判定风险等级并按哈希去重入库。

![流量文件还原与样本取证](./images/10-file-restoration.png)

---

### 9. 协议审计日志 · 18 大类全协议深度解析与单流切包
原生深度解析 **18 大类全维度网络协议元数据**，洞穿合法凭据下的内网横向移动与隐蔽通信，且每条审计记录均支持一键展开结构化详情或 **单流 O(1) 切包取证**：
- **网络会话行为**：`HTTP`、`DNS`、`SSL / TLS`（SNI/JA3/证书）、`SSH`、`RDP`、`ICMP`
- **命令控制与横向行为**：`SMB`（命令/共享）、`LDAP`、`DCERPC`、`Kerberos`、`FTP`、`TELNET`、`SOCKS`
- **邮件、数据库与基础设施**：`SMTP / IMAP / POP3`、`MySQL / PostgreSQL / Redis / SQL`、`DHCP`、`QUIC / HTTP3`、`SNMP / SIP / NFS / TFTP`

![协议审计日志](./images/17-protocol-audit.png)

---

### 10. 警报规则与加白 · 96,831 条全景规则库、58 类三维分类与 6 大一键智能降噪
- 全景规则库共收录 **`96,831` 条**规则（特征规则 **`95,746` 条** + 语义/AST **`149` 条** + 行为与 DPI **`936` 条**），全量完成 CVSS 量化定级并按 **20 威胁 / 22 漏洞 / 16 资产** 立体归类，配合 4 列上游结构化元数据实现精准前置保护与历史规则识别；
- 提供 **「均衡推荐（出厂默认 ~4.7 万高价值规则，极低内存）/ 全量严格 / 护网高危阻断」** 三档一键预设，顶部内置 **6 大一键智能降噪池**（正常行为 `10,628`、广告软件/PUP `2,158`、全部低危 `13,856` 自动保护 `376` Flowbit、陈旧历史木马 `13,914`、2015 年前古董 Web/CMS `4,411`、工控协议 `452`），并支持 **Policy Zones 分区域差异化策略**、接口级 URI 白名单与漏扫静默窗；
- 受保护的商业规则集支持云端商业规则同步与商业离线规则包（`.pkg`）导入，经官方数字签名校验与授权设备绑定校验后自动完成引擎热重载。

![警报规则与加白](./images/13-rules-catalog.png)

---

### 11. 威胁情报库 · 43 万级 O(1) 哈希加速与全网协同联防
- 内置并持续同步 **436,000+ 条**多源威胁情报（恶意 IP / C2 域名 / 恶意 URL / 样本 Hash），底层编译为 **O(1) 内存哈希数据集**热加载，几乎零吞吐损耗；
- 支持每日定时自动同步、纯内网离线导入，以及 **隐私默认关闭、完全脱敏的「云端威胁情报协同联防（Crowd Threat Intel）」**，多节点共识防投毒反哺全网。

![威胁情报库](./images/14-threat-intel.png)

---

### 12. 双模 HTTPS 解密与全明文语义审计中心
彻底打通全流量加密盲区，托管私钥全程 **高强度加密落盘**：
- **入向 HTTPS 卸载网关（`:9445`）**：保护企业自有 Web / API 服务，访客无需安装根证书；
- **出向企业根 CA 审计代理（`:9446`）**：透视内网出向 HTTPS 流量；
- 解密后的完整请求与响应直通 **296 条多维语义防绕过引擎** 与 **DLP 防泄密引擎**，支持旁路审计或 **403 实时主动阻断**，内置防 CC 限流、凭据脱敏与一键在线自测。

![HTTPS 解密与全明文语义审计中心](./images/09-https-decrypt.png)

---

### 13. AI 渗透对抗中心（Counter-AI） · 自动化渗透检测与主动反制
针对自主 AI 渗透代理（PentestGPT / Claude / Codex / MCP Agent）的自动化试探：
- **5 维实时打分引擎**：识别 LLM 思考-执行节拍（2.5s~28s 推理周期）、报错驱动自适应变形（Observe-Mutate）、短时跨类全栈试探、无头 Agent 指纹与敏感 API 路径联想；
- **4 大边界合规反制策略**：独立诱饵端口（`:9088`）一键启用 **Token 消耗迷宫（Tarpit 慢速流 + 虚假 Swagger/管理目录树）**、**防御性提示词诱导** 与 **Canary 假凭据溯源**，实时消耗攻击方 Token 额度并联动防火墙/SOAR 封禁。

![AI 渗透对抗中心](./images/06-counter-ai.png)

---

### 14. 等保 2.0 合规体检与测评佐证中心（GB/T 22239-2019 第三级）
- 围绕安全通信网络、安全区域边界、安全管理中心 **14 项国标条款**实时核查打分，提供 **「一键基线加固」** 与 **「一键导出《等保测评佐证报告（HTML / PDF / Markdown）》」**；
- 原生落地 **真三权分立**（系统管理员 `admin` / 安全管理员 `analyst` / 安全审计员 `auditor` 后端硬权限隔离）、强口令、登录锁定、离线 TOTP 2FA、管理口白名单、**180 天合规留存锁** 与 **SIEM Syslog（CEF/RFC5424/JSON）实时外发**。

![等保 2.0 合规体检与测评佐证中心](./images/05-compliance.png)

---

### 15. 分析与探针报表中心 · 部门专项报告与定时推送
支持全公司汇总或 **按部门生成专项安全分析周报/月报**，同步提供 **探针性能巡检报表**（吞吐、丢包率、解码统计、留存水位）与 **定时自动推送**（邮件/飞书/钉钉/企微），一键导出 **PDF / HTML / Markdown / Excel CSV**。

![分析与探针报表中心](./images/16-reports.png)

---

### 16. UEBA 自学习流量基线 & 10 大 NDR 行为检测引擎
- **UEBA 异常外联建模**：自动学习每台内网主机过去 7~14 天的正常外联习惯、工作时段与常见域名基线，无须规则即可精准捕获“数据库半夜首次大流量外传”等异常失陷信号；
- **10 大纯 Go 实时 NDR 引擎**：涵盖加密流量 JA3/JA4、DNS 隧道/DGA、WebShell 静态污点、PE/ELF 启发式、5 层抗误报 C2 周期心跳、AD 域渗透（Kerberoasting/BloodHound）、Stratum 挖矿、DoH 影子通道及 45s 漏洞→外联双向失陷实锤关联。

![UEBA 自学习流量基线](./images/20-ueba-baseline.png)

![10 大实时 NDR 行为检测引擎](./images/23-ndr-engine.png)

---

### 17. 应用指纹识别库 · 24,953 条高精指纹与版本感知降噪
- 汇集 **24,953 条**覆盖 8 大真实协议/内容维度的应用指纹（HTTP 头/Cookie、防 404 路径、HTML 标题/正文、TLS 证书、SSH Banner、SNMP、L7 协议、DPI 联动），支持**被动流量提取 + 主动定时探测**与**自定义 AND / OR / NOT 多条件组合规则**；
- 自动为内网主机贴上 370+ 款 L3 产品标签并提取精确软件版本，直接驱动 **资产上下文互斥降噪** 与 **版本感知专项降噪**。

![应用指纹识别库](./images/24-asset-fingerprints.png)

---

### 18. Open API 开放网关 · 标准化 SOC / SOAR / CMDB 集成
- 全版本开放标准化 REST Open API（**社区版只读查询**、**专业版 Pro 读写自动化**、**企业版不限配额与来源 IP 白名单**），支持令牌权限与创建者账号状态自动联动。

![Open API 开放网关](./images/25-openapi-gateway.png)

---

### 19. MITRE ATT&CK 全三大矩阵知识库（全版本免费）
- 原生内置 **Enterprise / ICS / Mobile** 三大矩阵，覆盖 **202 项攻击技术、96 款恶意软件/工具、46 个 APT 组织与 38 套应急响应 SOP**，支持全版本免费云端热更新与九合一离线包导入。

![MITRE ATT&CK 三大矩阵知识库](./images/26-mitre-kb.png)

---

## 🚀 5 分钟快速部署

### 1. 环境与硬件选型要求

| 项目 | 最低 / 测试要求 | 推荐生产配置 | 高吞吐 / 多网段配置 |
| :--- | :--- | :--- | :--- |
| **CPU / 内存** | `2 核 / 4 GB` | `4 核 / 8 GB` | `8 核+ / 16 GB ~ 32 GB` |
| **硬盘空间** | `≥ 64 GB SSD` | `256 GB ~ 512 GB SSD` | `512 GB ~ 2 TB NVMe SSD` |
| **支持架构** | `x86_64 (amd64)`、`aarch64 (arm64)`（兼容鲲鹏、飞腾等国产平台） | 同左 | 同左 |
| **操作系统** | Ubuntu 20.04+ / Debian 11+ / CentOS 7+/8+ / Rocky / AlmaLinux / Anolis / openEuler / 银河麒麟 / 统信 UOS | 同左 | 同左 |
| **容器引擎** | Docker `20.10+` & **Docker Compose v2**（`main.sh` 支持自动安装或离线补装） | 同左 | 同左 |

> [!TIP]
> 生产环境磁盘**最低建议 100 GB SSD 起步**，以便为日志轮转、环形 PCAP 缓冲与 180 天等保合规留存预留充裕空间。

---

### 2. 下载发行包

克隆本仓库（或下载 `main.sh` 与 `docker-compose.yml`），然后前往本仓库右侧 **Releases** 页面下载与服务器 CPU 架构匹配的离线交付包并放到同一目录下：

```text
.
├── main.sh                                # 全自动一键部署脚本
├── docker-compose.yml                     # 生产级双容器编排文件
├── jingjie-offline-v1.6.0-amd64.tar.gz    # x86_64 服务器下载此包
├── jingjie-offline-v1.6.0-arm64.tar.gz    # ARM64（鲲鹏/飞腾等）服务器下载此包
└── docker-offline/                        # （可选）纯断网主机未装 Docker 时放置离线 rpm/deb 包
```

---

### 3. 方式一：全自动一键部署（推荐）

在 `main.sh` 所在目录直接执行：

```bash
chmod +x main.sh
sudo ./main.sh
```

如需显式指定某一个离线归档包：

```bash
sudo ./main.sh jingjie-offline-v1.6.0-amd64.tar.gz
```

`main.sh` 将全自动完成 6 个步骤：**① 识别架构并确保 Docker/Compose v2 就绪 → ② 防路径穿越/防符号链接安全解压 → ③ 校验 `SHA256SUMS` → ④ 导入离线镜像 → ⑤ 端口冲突预检与原子生成 `0600` `.env` → ⑥ 拉起双容器并等待 `healthy` 就绪**。

---

### 4. 方式二：纯内网断网环境（Air-Gapped）部署

如果目标机房完全断网且尚未安装 Docker：
1. 在同版本联网主机下载对应发行版的 Docker 离线安装包（`.rpm` 或 `.deb`，含 `docker-compose-plugin`）；
2. 将所有离线包放入同目录的 `docker-offline/` 文件夹；
3. 直接执行 `sudo ./main.sh`，脚本会自动离线安装 Docker 并完成全套部署。

---

### 5. 方式三：手动解压离线包 / 直接 Docker Compose 启动

```bash
# 解压离线交付包并校验完整性
tar -xzf jingjie-offline-v1.6.0-amd64.tar.gz
cd jingjie-offline-v1.6.0-amd64
sha256sum -c SHA256SUMS

# 二选一：运行包内一键脚本，或手工 load + compose 启动
sudo ./install.sh
# 或：
docker load -i images.tar.gz && docker compose up -d
```

---

## 🔐 访问地址与初始默认账号

部署完成并显示双容器 `healthy` 后，打开浏览器访问管理控制台：

| 入口名称 | 默认地址 | 说明 |
| :--- | :--- | :--- |
| **HTTPS 管理控制台（推荐）** | `https://<服务器IP>:9443` | 默认使用自签名证书，首次访问请在浏览器确认继续；可用 `OPENIPS_HTTPS_PORT` 覆盖 |
| **HTTP 备用入口** | `http://<服务器IP>:9080` | 局域网快速访问入口；可用 `OPENIPS_PORT` 覆盖 |
| **AI 反制诱捕端口** | `http://<服务器IP>:9088` | 默认关闭，企业版可在「AI 渗透对抗中心」按需开启；可用 `OPENIPS_DECOY_PORT` 覆盖 |
| **HTTPS 解密审计端口** | `https://<服务器IP>:9445` / `http://<服务器IP>:9446` | 分别为入向卸载 / 出向企业 CA 代理端口，默认关闭，按需开启 |

### 初始三权分立默认账号与密码

系统原生内置等保 2.0 三权分立角色账号（详细说明亦可查阅离线包内的 `DEPLOY_README.txt`）：

| 角色定位 | 默认用户名 | 初始默认密码 | 默认职责范围 |
| :--- | :---: | :---: | :--- |
| **系统管理员（`admin`）** | `admin` | `JingJie@2026` | 账号与三权配置、网络与网卡模式、系统备份、授权导入、引擎重启 |
| **安全管理员（`analyst`）** | `secadmin` | `SecAdmin@2026` | 告警研判与处置、规则/情报/DPI-DLP/HTTPS 解密、封禁与 SOAR 联动 |
| **安全审计员（`auditor`）** | `auditor` | `Auditor@2026` | 全局只读核查、安全审计日志查看、合规与分析报表导出 |

> [!CAUTION]
> **重要安全提醒**：首次登录后请**立即修改全部三个默认账号的初始密码**为强口令，强烈建议在控制台开启 **离线 TOTP 双因素认证（2FA）** 与 **管理口来源 IP 白名单**，并严禁将 `9443` / `9080` 管理端口直接暴露在公网！

---

## 📦 三大版本梯队对比

**靖界**全系列基于同一套深度加固离线镜像交付，未导入商业授权前默认永久免费运行**社区版**，**全版本不限资产台账**，通过 `.lic` 授权文件即可秒级解锁对应版本能力：

| 版本档位 | 适用定位 | 核心能力与权益 |
| :--- | :--- | :--- |
| **社区版（永久免费）** | 个人极客、安全研究、中小团队旁路监测 | 旁路 IDS、实时告警与聚合样本轨迹、**不限资产台账（含部门管理、CIDR/CSV 批量导入与上下文降噪）**、**MITRE ATT&CK 三大矩阵知识库（全版本免费云端热更新）**、**离线 GeoIP 归属地（全版本免费）**、**Open API（只读查询）**、**AI 单条研判（自备 Key / Ollama）**、**手动封禁/解封源 IP**、**流量文件还原**、**基础 DPI 应用识别**、**SOC 态势指挥大屏（官方品牌）**、单条 PCAP 切包、离线 PCAP 拖拽分析、5.1 万+ 开源规则、45 条基础语义、50 条自建 IOC 与安全云免费社区离线 `.pkg` |
| **专业版 Pro** | 企业实战防守、自动防御与取证提效 | 解锁 **9.5 万+ 受保护的 Pro 商业规则集**每日云端商业规则同步、**43 万+ 商业威胁情报（不限条数）** 与全网联防、**Pro 高阶 4 语言 AST 商业语义（云端/离线同步）**、**Open API（完整读写联动）**、**串联双网卡 IPS + 阈值自动封禁 + SOAR**、**双模 HTTPS 解密**、**攻击链与攻击结果判定**、**精准流量检索与批量切包**、**部门安全报表导出**、不限资产 / 5 账号 / 180 天留存；支持在 [靖界安全云](https://openips.fondness.com.cn/cloud) **微信扫码在线购买（3 个月起售 ¥1,500/季 · 年付 ¥4,999/年）**，付款后 **7×24 自动立即签发 `.lic`** |
| **企业合规版 / 硬件盒子** | 政企/医院/高校等保过审、护网、纯断网专网与 OEM | 包含专业版全部能力 + **9.5 万+ 全量护网专项规则与九合一商业离线规则包（`.pkg`，支持官方数字签名校验与授权设备绑定校验）**、**Open API（不限配额与来源 IP 白名单）**、**等保 2.0 合规中心 + 真三权分立 + SIEM/Syslog**、**纯 Go 10 大 NDR 行为引擎 + UEBA 自学习流量基线**、**AI 自动化渗透检测 + `:9088` 迷宫蜜罐反制**、**4,489 款（36 大类）全量 DPI + 24,953 条应用指纹 + 296 条全量语义 + DLP 48 条**、**多探针中心纳管**、**OEM 深度白标定制**与不限资产/账号/365 天留存 |

> **限时 30 天企业版免费试用 & 一键激活**：部署完成后，在控制台「授权与离线特征包」导出本机 `.req` 授权请求文件，前往 [靖界安全云](https://openips.fondness.com.cn/cloud) 即可**免费申领 30 天企业版试用授权**（完整体验串联 IPS、UEBA、10 大 NDR、AI 反制、等保三权与多探针；试用期采用社区/试用版规则与 50 条 IOC 配额，不含商业离线规则包与 OEM）或微信扫码购买 **专业版 Pro**；签发后联网设备点击 **「在线获取已签发授权」** 即可 1 秒自动激活（详见 [官方帮助文档](https://openips.fondness.com.cn/docs)）。

---

## ⚙️ 端口规划、环境变量与网络模式

### 1. 自定义端口与常用环境变量

当默认端口与宿主机已有业务冲突时，可直接通过环境变量覆盖并加 `sudo -E` 运行：

```bash
OPENIPS_PORT=9081 OPENIPS_HTTPS_PORT=9444 sudo -E ./main.sh
```

| 环境变量 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `OPENIPS_HTTPS_PORT` | `9443` | HTTPS 管理控制台宿主机端口 |
| `OPENIPS_PORT` | `9080` | HTTP 管理控制台宿主机端口 |
| `OPENIPS_DECOY_PORT` | `9088` | AI 渗透反制诱捕宿主机端口 |
| `OPENIPS_TLS_INBOUND_PORT` | `9445` | 入向 HTTPS 卸载网关宿主机端口 |
| `OPENIPS_TLS_OUTBOUND_PORT` | `9446` | 出向企业 CA 审计代理宿主机端口 |
| `SURICATA_MODE` | `ids` | 初始工作模式（`ids` 旁路监测 / `ips` 串联阻断） |
| `SURICATA_INTERFACE` | *(自动识别)* | 指定初始监听物理网卡名称（如 `eth0`、`ens192`） |
| `OPENIPS_CLOUD_URL` | `https://openips.fondness.com.cn` | 官方授权与特征库云端同步地址（纯内网可忽略） |
| `TZ` | `Asia/Shanghai` | 容器时区 |

### 2. 三种网络部署模式对比

| 部署模式 | 网卡要求 | 链路影响 | 适用场景 |
| :--- | :--- | :--- | :--- |
| **旁路监测（IDS）**<br>*默认推荐* | 1 张镜像监听网卡（接交换机 SPAN/TAP） | **零断网风险**，维护/断电不影响业务 | 核心交换机旁路监测、等保审计、7 天零风险安全体检 |
| **串联透明桥接（Inline IPS）** | 2 张业务串联口（入网口 A ⇄ 出网口 B） | 串接在链路中，建议配硬件光电 Bypass 工控机 | DMZ 严防、高危漏洞首包硬阻断 |
| **单口串联（NFQUEUE）** | 1 张网卡（Linux 网关配合 `--queue-bypass`） | 进程异常自动 bypass 直通 | 已有 Linux 软路由/边界网关的单机复用 |

---

## 🛠️ 升级、数据持久化与日常运维

### 1. 数据卷说明
- `openips_data`：持久化业务数据卷（配置、SQLite 冷热库、归档日志与已激活授权），**升级或重启不会丢失**。
- `openips_rules_mem`：运行态规则隔离工作卷，用于受保护规则集的容器间只读共享与引擎热重载。

### 2. 平滑升级至新版本（支持在线与离线双模式）
- **在线一键更新（推荐）**：在控制台「关于系统」点击在线更新，或在宿主机部署目录执行：
```bash
sudo ./main.sh upgrade
```
- **纯离线包升级**：将新版本离线包（如 `jingjie-offline-v1.6.0-<架构>.tar.gz`）放入本目录，直接重新执行：
```bash
sudo ./main.sh
```
两种方式均强制校验官方数字签名 / SHA-256 摘要，自动继承存量 Compose 项目名并**无缝保留全部历史数据、配置与已激活授权**（在线更新失败 30 秒自动回滚）。

### 3. 日常运维常用命令

```bash
# 查看容器运行状态与健康检查结果
docker compose ps

# 实时查看容器日志
docker compose logs -f

# 单独查看控制台或检测引擎最近 200 行日志
docker compose logs --tail=200 server
docker compose logs --tail=200 suricata

# 重启全部服务
docker compose restart

# 查看双容器实时 CPU 与内存占用
docker stats jingjie-server jingjie-engine

# 仅停止并移除容器（保留所有数据卷与授权）
docker compose down

# 彻底卸载并清空所有持久化数据（不可恢复，请谨慎操作！）
docker compose down -v
```

---

## ❓ 常见问题排查（FAQ）

<details>
<summary><b>1. 运行 sudo ./main.sh 提示端口已被占用？</b></summary>

使用环境变量切换空闲端口并加 `sudo -E` 透传参数即可：
```bash
OPENIPS_PORT=9081 OPENIPS_HTTPS_PORT=9444 sudo -E ./main.sh
```
</details>

<details>
<summary><b>2. 提示缺少 Docker Compose v2 插件？</b></summary>

本系统编排使用 Docker Compose v2（`docker compose`，空格分隔），不支持旧版 Python `docker-compose` v1。请安装 `docker-compose-plugin`（Ubuntu/Debian 也可安装 `docker-compose-v2`）后重新执行 `sudo ./main.sh`。
</details>

<details>
<summary><b>3. 纯内网断网服务器没有 Docker 怎么办？</b></summary>

在同发行版联网机器下载 Docker 与 `docker-compose-plugin` 的离线 `.rpm` 或 `.deb` 包，放入同级 `docker-offline/` 目录后再运行 `sudo ./main.sh`，脚本将自动优先离线安装。
</details>

<details>
<summary><b>4. 升级后如何确保历史数据与授权不丢失？</b></summary>

请勿手动修改 Compose 项目名（默认 `jingjie`）或执行 `docker compose down -v`。直接在新包同目录运行 `sudo ./main.sh` 会自动继承存量容器项目名并保留 `openips_data` 数据卷。
</details>

<details>
<summary><b>5. 更换服务器硬件或迁移主机对商业授权有影响吗？</b></summary>

商业授权与设备主板硬件特征强绑定。常规版本升级与容器重启完全不影响授权；如需更换物理服务器或跨机迁移，请先在控制台导出备份并联系官方技术支持协助迁移。
</details>

---

## 📄 版权与联系支持

- **出品厂商**：© **北京潜月科技有限公司**（JingJie Security）保留所有权利。
- **官方帮助文档**：[https://openips.fondness.com.cn/docs](https://openips.fondness.com.cn/docs)（安装部署、旁路/串联接入、`.req` 激活与 FAQ 速查）
- **问题反馈**：部署或使用问题欢迎在本仓库提交 **Issue**（请附 `cat /etc/os-release`、`uname -m` 与 `docker compose ps` 输出，并注意脱敏内网 IP 与凭据）。
- **渠道代理 / 等保集成 / OEM 硬件盒子合作**：欢迎通过 [靖界官方门户](https://openips.fondness.com.cn) 点击「采购咨询」联系北京潜月科技有限公司商务与技术支持团队。
