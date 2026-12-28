---
name: pb-local-run
description: PB 国库集中支付柜面/代理银行项目（PB 2.x/3.x，3.0 前后）本地启停与配置修改规范。当需要启动、停止、仅重启、重新编译并启动、检查项目是否已启动、查看运行状态或日志，AI 要本地运行/测试 PB 柜面项目，或咨询/修改配置（数据库、application.yml、trans.properties、env.sh 等）要不要重新编译、怎么操作时使用：先检查执行单元下是否有标准 bin/ 脚本和 README.md，没有则按模板生成；Spring Boot 3.x 首次初始化时默认创建 <模块>/config/ 指向源配置文件的软链，让改源配置后 restart 即可本地生效。3.0 以前走共享外部 Tomcat 模式，3.0 及以后走 Spring Boot 银行模块模式。不适用于个人项目（SelfCounter 等）或非 PB 工具项目。
---

# PB 柜面项目本地启停与配置修改规范（pb-local-run）

本 skill 规定 PB 国库集中支付柜面项目「怎么启动、怎么停止、怎么仅重启、怎么重新编译后启动、怎么查是否已启动、改了配置要不要重新编译」的唯一标准：脚本和说明文档放哪、叫什么、什么行为、AI 按什么顺序调用、冲突与配置变更怎么处理。

## 1. 适用性判断（先做，不适用就停）

- **适用**：PB/PbServer 体系的国库集中支付柜面 / 代理银行柜面 Server 项目，含 PB 2.x（3.0 以前）与 PB 3.x（3.0 及以后）的产品化、地区个性化/银行定制工程。
- **不适用**：个人项目（如 `SelfCounter`、`SelfCounterApplication`、个人网银/自助设备类工程）、纯前端工程（如 `pb-web3`）、数据库脚本仓（如 `db/svn/trunk/Database`）、独立/迁移/命令行工具项目。遇到这些：明确告诉用户「该项目不适用 pb-local-run」并停止，**不生成任何脚本**。
- 拿不准是否属于柜面项目：问用户，不要猜。

版本与执行单元的详细判定见 `references/version-and-scope.md`。

## 2. 代际与执行单元

| 代际 | 判定依据（满足其一，细节见 reference） | 运行形态 | 执行单元 = 脚本落点 |
|---|---|---|---|
| **3.0 以前**（PB 2.x/1.x） | 根 pom 的 `pb.version` 或 `com.ctjsoft:pb` 版本 `< 3.0`；或结构特征：项目根有 `realware/` + `src/` 直接放 `grp/...` 包 + `src/*-context.xml`，无 `spring-boot-starter-parent` | 单模块 war，外部/共享 Tomcat 部署 exploded webapp | **项目根**：`<项目>/bin/` |
| **3.0 及以后**（PB 3.x） | 根 pom 的 `pb.version`（或解析后的 `com.ctjsoft:pb` 版本）`>= 3.0` 且用 `spring-boot-starter-parent`；根 pom `<modules>` 多模块，银行模块有 `src/main/java`、`src/main/resources` | Maven 多模块 Spring Boot，每银行一个可执行 war/jar 模块 | **本次要测试的那个银行模块**：`<项目>/<模块>/bin/` |

- 3.x **只给本次需要测试的那个银行模块**生成/使用脚本与 `config/` 软链（如江西的 `ganzhou`、吉林的 `abc`），`common` 等依赖模块不生成脚本。端口、产物、日志都归属模块，不跨模块共用脚本。
- 不知道测哪个模块时：依据用户描述、本次改动/报错文件所在模块路径判断；仍无法确定就问用户。
- 两代信号同时出现（过渡工程）或版本号是占位符解析不出：问用户实际用哪种容器运行，不猜。

## 3. 统一目录与脚本（硬规范）

### 3.1 目录与文件

固定为 `<执行单元>/bin/` 下 **7 个脚本 + 1 份 README.md**，名字一字不差，两套模式同名同义；**README.md 是标准交付的一部分，不是可选**：

| 文件 | 作用 | 退出码 |
|---|---|---|
| `env.sh` | **唯一按项目修改的脚本配置**（路径、JDK、端口、上下文、健康检查、JVM 参数、Maven 参数）。由其他脚本 source，不单独执行 | - |
| `start.sh` | 后台启动并等待健康检查通过；已运行则幂等返回；支持 `--no-wait` | 0 成功/已运行；1 失败或超时；2 被其他进程占用 |
| `stop.sh` | 停止本单元托管实例；先 SIGTERM 再超时 SIGKILL，最后复查端口释放 | 0 已停止；1 停不掉/端口未释放；2 未运行但端口被非托管进程占用 |
| `restart.sh` | **仅重启，不重新编译**：`stop.sh` → `start.sh`。用于让 `<模块>/config/` 外部覆盖（含指向源文件的软链）、运行时配置修改、`env.sh` 运行参数生效，或单纯重新拉起现有产物；支持 `--no-wait` | 同 stop/start 失败语义：0 成功就绪；非 0 失败 |
| `status.sh` | **检查是否已启动**：只读；输出 PID、端口、HTTP 探测、产物与日志位置 | 0 运行且就绪；1 未运行；2 被其他项目/进程占用；3 进程在但未就绪 |
| `rebuild.sh` | **重新编译后启动**：停止 → 编译 → 启动（编译失败立即返回，不启动）；支持 `--no-wait` | 0 成功就绪；非 0 失败 |
| `logs.sh` | 辅助看日志：标准输出/应用日志（Spring Boot）或 catalina.out / localhost / start 输出（Tomcat） | 0 有输出；1 日志不存在 |
| `README.md` | **给用户看的本项目使用说明**：本单元实际取值、脚本速查、退出码、常用流程、`env.sh` 怎么改、配置修改与是否重新编译的对照表、外部 `config/` 软链/副本用法、本项目已建软链清单。按 `templates/<模式>/bin/README.md` 生成并替换占位符、按项目实际配置填写 | - |

- **记忆**：改 Java/JSP/JS/pom 或没有 `config/` 软链的源配置 → `rebuild.sh`；Spring Boot 3.x 中已被 `<模块>/config/<同名>` 软链指向的源配置，以及本地副本覆盖、Tomcat 运行时配置、`env.sh` → `restart.sh` 即可本地生效（`restart.sh` 不执行 Maven；但交付/脱离软链前仍须 `rebuild.sh`，因 war 未重新打包）。`rebuild.sh` 才编译。
- **禁止**自造别名或放别处：不要 `docs/local-run/start-local.sh`、`run.sh`/`deploy.sh`，也不要把脚本放项目根或 `scripts/`。`restart.sh` 是标准文件且只表示「不重编译重启」，不要把它实现成会编译；需要编译统一叫 `rebuild.sh`。
- 模板中的非 `env.sh` 脚本是通用逻辑，**逐项目原样复制，不按项目重写逻辑**；项目差异全部写进 `env.sh` 的「必改：项目相关」，说明差异写进 `README.md`。
- 每个标准脚本头部都带 `pb-local-run 标准脚本 | 模式：<springboot|tomcat>（...）` 字样，用于识别是否本规范生成。
- Spring Boot 3.x 的本地外部配置目录固定为 **`<模块>/config/`**（仅本地、不入库、不交付）：**首次用本 skill 初始化该模块时默认创建指向源配置文件的软链**（`application.yml`、经 `PropertiesHander` 读取的 `.properties` 等，见 5.2 与 6.1）；也可放完整同名副本或指向项目外文件的软链。由 Spring Boot 与 PB `PropertiesHander` 优先读取。Tomcat 2.x 不使用此目录。

### 3.2 运行期文件（统一落 `<执行单元>/logs/`）

| 模式 | 运行期文件 |
|---|---|
| Spring Boot | `logs/<APP_NAME>.pid`、`logs/<APP_NAME>.out`（标准输出/错误，每次 start 覆盖）、`logs/realware/info.log`（应用 logback 日志，由应用生成） |
| Tomcat | `logs/tomcat.pid`（CATALINA_PID）、`logs/catalina-start.out`（catalina.sh start 输出）、`logs/previous-realware.xml`（被覆盖前的共享描述符备份）；Tomcat 自身日志仍在 `<CATALINA_BASE>/logs/` |

`logs/` 属于运行期产物，不应提交版本库；交付走 `pb-delivery`，不要打包 logs/PID。若发现 `logs/` 未被忽略，提醒用户，不擅自改 `.gitignore`/SVN 属性。`<模块>/config/`（初始化的软链或用户放的副本）同样仅本地使用，不提交、不交付；提醒用户不要 `git add .` 把 `config/` 加进去。

## 4. AI 执行流程（用户让你启动/运行/测试项目或问配置怎么改时按序执行）

1. **判代际、定执行单元**：按第 2 节；3.x 先确定银行模块。
2. **先查是否已有标准脚本、说明与 config 软链**（每次运行/测试/问配置前都做）：
   ```bash
   ls -la <执行单元>/bin 2>/dev/null
   grep -l "pb-local-run 标准脚本" <执行单元>/bin/*.sh 2>/dev/null
   ls -la <模块>/config 2>/dev/null    # 仅 Spring Boot 3.x
   ```
   - 7 个脚本齐全且都带标准标记、且存在 `bin/README.md` → 直接进入下一步（再检查 config 软链）。
   - `bin/` 不存在或缺少脚本 → 按第 5 节按模板生成缺失的标准脚本与 README。
   - 脚本齐全但缺 `README.md`（或 README 是旧版没有配置/软链说明）→ 按对应模板补齐/更新 `README.md` 并填项目实际配置、实际软链，不改已有脚本。
   - 同名脚本存在但**不带**标准标记（遗留脚本，例如早期的 `ganzhou/bin/restart.sh`、云南的 `yunnanxyb/docs/local-run/*`）→ 不自动覆盖、也不把它当标准脚本调用；向用户说明发现遗留脚本，征得同意后再替换（可先将旧文件改名备份）。
   - **Spring Boot 3.x：首次初始化或 `config/` 缺失/缺少推荐软链时，按 5.2 默认创建指向源配置文件的软链**（只建软链、不改业务配置值；已有同名普通文件或软链一律不覆盖并报告）。Tomcat 2.x 跳过。
3. **按场景选择动作**（在 `<执行单元>` 目录下执行）：

   | 场景 | 命令 |
   |---|---|
   | 刚改完 Java/JSP/JS/pom，或源配置没有对应 `<模块>/config/` 软链/覆盖，要验证；首次运行且不确定有无最新产物；要求「重新编译后启动」 | `bin/rebuild.sh` |
   | Spring Boot 3.x：改的是已被 `<模块>/config/<同名>` 软链指向的源配置（如 `application.yml`、`ganzhou.properties`、`hhtb.properties`、公共 `trans.properties` 等），只想本地生效；或改的是 `config/` 副本；或改 Tomcat 运行时配置/`env.sh`；只想重启现有产物 | `bin/restart.sh`（不重编译；提交/交付/脱离软链前仍须 `rebuild.sh` 更新 war） |
   | 产物已是最新，只需拉起（或其后台被停过） | `bin/start.sh` |
   | 要求停止 | `bin/stop.sh` |
   | 问「启动了没有/状态如何」、启动后复查 | `bin/status.sh` |
   | 要求看日志/启动失败排查 | `bin/logs.sh`、`bin/logs.sh 200`、`bin/logs.sh app 200`（Tomcat：`logs.sh`、`logs.sh localhost`、`logs.sh start`） |

   - 启动/重编最长会阻塞 `START_WAIT_SECONDS`（默认 120s）：用 Bash 工具时把超时设到大于它（如 240000ms），或 `bin/start.sh --no-wait` 后隔几秒调 `bin/status.sh` 复查。不要重复并发拉起。
4. **以退出码和健康检查为准**，不看「端口在监听」就宣布成功：
   - `status.sh` 返回 0 且健康检查 HTTP 码在允许列表 → 才算已启动并就绪。
   - `start.sh`/`restart.sh`/`rebuild.sh` 返回 0 → 已就绪；返回非 0 → 读取输出中的日志路径与最后几行，再 `logs.sh` 定位，如实报告失败原因，不得声称成功。
   - `status.sh` 返回 3 → 进程在但没就绪：看日志；可能仍在启动、DB/Redis/网关不可达、启动报错。
5. **冲突处理规则**：
   - **Tomcat 模式**：`start.sh`/`restart.sh`/`rebuild.sh` 发现共享实例被其他旧项目占用（或端口被其他/IDEA 启动的 Tomcat 占用）时，**自动停止占用实例**、打印原 docBase 与提示，再部署当前项目启动——这是用户确认过的约定；报告时要说明已停掉原实例。端口被**非 Tomcat** 进程占用时脚本返回 2 且不杀任何进程：AI 报告占用 PID/命令行，询问用户，不得自行 `kill`。
   - **Spring Boot 模式**：端口被其他进程/其他银行模块占用时 `start.sh` 返回 2，**不自动停止**。AI 报告占用者；若占用者是同一项目另一个银行模块，需用户确认后走那个模块的标准 `stop.sh`；其他进程由用户决定，AI 不自行 `kill -9`、不 `pkill java`、不 `lsof | xargs kill`。
6. **配置类问题**：用户问「换个配置怎么改、要不要重新编译、公共配置怎么办」时，先读 `<执行单元>/bin/README.md` 的第 6 节与 `references/config-change-guide.md`，按第 6 节矩阵回答，并说明具体文件路径、命令、是否重编、如何还原。**Spring Boot 3.x 优先推荐已初始化的 `config/` 软链方案：改源文件 → `bin/restart.sh` 本地生效，不重编译；交付前再 `rebuild.sh`。** AI 不主动修改业务配置值（数据库、密码、密钥等），也不主动新建含独立业务值的副本；只做只读检查、创建指向源文件的软链与文档指导，除非用户明确授权并提供要改的值。
7. **收尾报告**：说明执行了哪个动作、退出码、PID、访问地址、日志路径；失败时给出关键日志行；文档/初始化时说明写了哪个 README、创建了哪些 `config/` 软链（跳过哪些及原因）、依据哪些实际文件。

## 5. 生成标准脚本、README 与首次 config 软链

**授权边界**：用户明确说出「启动/停止/重启/重新编译并启动/运行/测试/看看启动了没」本项目等直接运行意图时，视为授权 AI：在目标执行单元的 `bin/` 下**新增**标准脚本与 `README.md`，并在 Spring Boot 3.x 首次初始化时于 `<模块>/config/` 创建指向现有源配置文件的推荐软链。软链只建立引用、不修改任何配置值。生成只涉及 `<执行单元>/bin/*.sh`、`bin/README.md`、`<模块>/config/` 推荐软链（以及运行期 `logs/`）；不改 Java/JSP/JS/pom、不修改任何配置值或其他模块，不新建含独立业务值的配置副本（数据库/密码/接口地址等）——这些需用户明确授权。

### 5.1 生成步骤

1. 选模板：3.0 以前 → `templates/tomcat/bin/`；3.0 及以后 → `templates/springboot/bin/`（相对本 skill 目录）。
2. 读项目事实，填 `env.sh` 的「必改：项目相关」一节并替换 `__PROJECT__` / `__MODULE__` 占位符（取值方法见 `references/tomcat-mode.md`、`references/springboot-mode.md` 的填空表）。必须从项目文件读取，不得编造端口/产物名。
3. 按 `references/config-change-guide.md` 第 5 节核实本项目实际配置（源文件、打包位置、读取方式），填 `README.md` 模板的全部 `{{...}}` 占位符并写清真实配置表与示例；不得把模板示例里的其他项目文件名/端口原样留下。
4. 复制：`mkdir -p <执行单元>/bin`，**7 个脚本 + `README.md`** 全部从模板复制；**只修改 `env.sh` 的占位符与必改配置、`README.md` 的占位符与项目实际内容**，其他脚本逐字保留逻辑；`chmod +x <执行单元>/bin/*.sh`。
5. **Spring Boot 3.x 首次初始化：按 5.2 创建 `<模块>/config/` 推荐软链**（Tomcat 2.x 跳过）。已有 `config/` 同名普通文件或软链一律保留不覆盖并记录。
6. AI 标记：模板脚本自带 `# @AI-Begin <ID5> <DATE8> DeepSeek` / `# @AI-End ...` 成对标记；落盘当天若与模板日期不同，把生成文件的 DATE8 改为生成当天北京时间（yyyyMMdd），每个文件内保持同一 ID5 成对。`README.md` 是 Markdown 文档不需要 AI 标记；软链不是代码文件无标记。
7. 自检：`bash -n <执行单元>/bin/*.sh` 全部通过；`grep -n '{{' <执行单元>/bin/README.md` 无残留占位符；Spring Boot 3.x 用 `ls -l <模块>/config` 确认每个软链目标存在且可读（`[ -f 链接 ]` 为真）；README 与实际软链一致；先跑 `bin/status.sh`（只读）记录初始状态再决定下一步；按用户要求执行 `rebuild.sh`/`restart.sh`/`start.sh` 等。
8. 向用户汇报：写了哪些文件（含 README）、创建了哪些软链（及跳过项）、依据什么填的端口/产物/JDK/Tomcat 版本/配置文件清单、初始状态。若发现源配置与当前 war 内打包版本不一致，如实提醒：下次 `restart.sh` 会用源文件版本，交付前要 `rebuild.sh`。

### 5.2 首次初始化默认创建 config 软链（仅 Spring Boot 3.x，推荐方案）

**为什么推荐软链**：`<模块>/config/<同名文件>` 指向源文件时，编辑 `src/main/resources` 源配置后只需 `bin/restart.sh`（不重编译）就按源文件生效；不用每次 `cp` 同步副本，也不会出现副本与源文件漂移。写进 README 作为首选做法。

**默认创建范围（必须按读取方式确认，不盲目链所有 properties）**：

1. Spring Boot Environment 配置：`<模块>/src/main/resources/application.yml`（若项目用 `application.yaml` 或实际存在 `application-*.yml` 等，按实际同名文件处理）。
2. 经 `grp.pt.pb.util.PropertiesHander.getProByClassPath("x.properties")` / `getValue("x", key)` 读取的模块 `.properties`：
   - 在 `<模块>/src/main/java` 与 `common/src/main/java` 中 grep `PropertiesHander`、`getProByClassPath`、`getValue(` 找到实际文件名（如赣州：`ganzhou.properties`、`hhtb.properties` 由模块源码读取；`ruleclear.properties` 由 common 读取）。
   - 若 `<模块>/src/main/resources/x.properties` 存在 → 链接指向它（模块自身资源优先）。
   - 否则若 `<common>/src/main/resources/x.properties` 存在且本模块用到 → 链接指向 common 源文件（如赣州 `trans.properties`、`ruleclear.properties`）。
3. 未确认读取方式的配置（`@PropertySource("classpath:...")`、`getResourceAsStream`、`ResourceBundle`、`logback-spring.xml` 等）**不自动建链**，在 README 归入「改源/改实际文件后 `rebuild.sh`」。没把握就跳过并在报告/README 说明，不要猜。

**创建命令模板**（`APP_HOME` 为模块目录，如 `.../JiangXiApplication/ganzhou`）：

```bash
cd <模块目录>
mkdir -p config
# 模块自身资源：相对 config/ 是 ../src/main/resources/
ln -s ../src/main/resources/application.yml       config/application.yml
ln -s ../src/main/resources/<模块经PropertiesHander读取的文件>.properties config/<同名>.properties
# common 公共资源（仅当模块自身无同名文件且本模块使用）：相对 config/ 是 ../../common/src/main/resources/
ln -s ../../common/src/main/resources/trans.properties config/trans.properties
ls -l config    # 确认箭头指向存在的源文件
```

**硬约束**：

- 目标源文件必须存在、非空且是完整合法配置；`ln -s` 的目标相对路径是相对 `config/` 目录解析。
- **不覆盖**：创建前检查 `[ -e <link> ] || [ -L <link> ]`，已有同名普通文件或软链（哪怕指向别处）都跳过并在报告/README 写明；只有用户明确同意才可替换（替换前建议记录原目标）。
- 不修改源文件内容、不改任何配置值；只是建链接。
- 软链仅本地使用：不要提交、不要交付。提醒用户 `config/` 为本地未跟踪目录。
- 创建后若发现某个源配置与当前 war 打包版本不一致，在报告/README 提醒：本地 `restart.sh` 会优先使用源文件内容；交付前 `rebuild.sh`。
- 后续每次使用本 skill 时若发现推荐软链缺失（例如上次没建或被删），按同一规则补齐；若用户已放副本则尊重现有文件不替换。

## 6. 配置修改规范（改配置要不要重新编译）

完整规则、源码依据、示例与生成 README 的检查清单见 `references/config-change-guide.md`；任何配置修改指导必须遵守其结论。

### 6.1 Spring Boot 模式（PB 3.x）

- **加载机制（已核实）**：Spring Boot 2.7 默认读取 `file:./config/application.yml`（工作目录由脚本固定为模块目录）并高于包内 `WEB-INF/classes/application.yml`；PB 3.2.2.32 / 3.3.4 / 3.4.12 / 3.5.0 的 `PropertiesHander.getProByClassPath` 依次查找 `file:<user.dir>/config/` → `file:<user.dir>/` → classpath `/config/` → classpath `/`。外部文件存在时**整份替代**，不合并。`application.yml` 还被 PB `PropertiesHander.initSm4Config()` 用于读取 `jasypt.encryptor.*` 解密 `ENC(...)`，外部文件须保留该段。
- **推荐做法：`<模块>/config/` 软链指向源文件（首次初始化默认已按 5.2 建好）**
  - 直接编辑源文件（如 `src/main/resources/application.yml`、`ganzhou.properties`、`hhtb.properties`）→ `bin/restart.sh` → `bin/status.sh` 返回 0 即本地生效，**不用重新编译**。公共 `trans.properties`、`ruleclear.properties` 若已软链到 `common/src/main/resources`，改公共源文件后 `restart.sh` 同样本地生效。
  - `restart.sh` 只是重启进程读取现有 war + 外部 config 当前指向的源文件；**war 内没有更新**。要提交/交付/给别人部署，或软链删除后仍希望生效，必须 `bin/rebuild.sh` 重新打包（`-pl <模块> -am` 重打 common）。
  - 软链目标必须存在且是完整合法文件；悬空/损坏软链会被跳过或回退到包内旧配置。编辑源文件后 `git diff` 能看到源码改动。
  - 例：`ln -sfn ../src/main/resources/application.yml config/application.yml`（模块资源）；`ln -sfn ../../common/src/main/resources/trans.properties config/trans.properties`（公共资源）。
- **备选做法：完整同名副本/指向项目外文件的软链（临时覆盖、不改源文件）**：`cp src/main/resources/<文件> config/<同名>` 或 `ln -s /项目外路径/x.yml config/application.yml` → 改副本/外部文件 → `bin/restart.sh`。必须完整副本，不合并；`config/` 仅本机、不提交、不交付；删除文件/软链后 `restart.sh` 回到包内配置。`rebuild.sh` 的 `clean` 只删 `target`，不会删 `<模块>/config/`。
- **重启必需**：配置多在启动/类初始化时读取缓存（很多 `static Properties`/单例），无热加载；改完必须 `restart.sh` 或 `rebuild.sh`。
- **启动参数指定外部文件的边界**：Spring Boot 支持 `--spring.config.additional-location=file:/.../application.yml`（或 JVM `-Dspring.config.additional-location=...`），但只作用于 Spring Boot Environment（`application*.yml`），对 `PropertiesHander` 读取的 `.properties` 无效，PB 读取 jasypt 也不跟随该参数；且本 skill 的标准 `start.sh` 不透传应用命令行参数。三个文件一起改时统一用 `config/` 软链/副本，不依赖启动参数。
- **公共配置**：`common/src/main/resources/`（如赣州 `trans.properties`、`ruleclear.properties`）打进 common jar；默认可软链到 `<模块>/config/`（注意 `../../common/...` 相对路径）只影响该模块运行；长期改源文件后交付仍需 `rebuild.sh`（`-am` 重打 common；其他银行模块各自 rebuild）。模块自身与 common 同名时模块资源优先。
- **边界**：只有 Spring Boot Environment（`application*.yml`）或 `PropertiesHander` 读取的配置保证认 `config/`；`@PropertySource("classpath:...")`、`getResourceAsStream`、`ResourceBundle`、`logback-spring.xml` 等 classpath 专属读取不认软链/覆盖，按「改源文件/实际文件 → `rebuild.sh`」处理。
- **端口/上下文**：改 `server.port`（源/外部）时必须同步 `env.sh` 的 `APP_PORT`（上下文对应 `CONTEXT_PATH`），否则健康检查失败；`env.sh` 改动无需编译，`restart.sh` 生效。
- **数据库**：PB 3.x 常见在 `application.yml` 顶层 `datasource.*`，被 `${datasource.xxx}` 引用；软链存在时改源 `application.yml` 后 `restart.sh` 本地生效；交付前 `rebuild.sh`。驱动依赖变更属于 pom，必须 rebuild。

### 6.2 Tomcat 模式（PB 2.x，3.0 以前）

- Tomcat 直接读 exploded `DOC_BASE/WEB-INF/classes`（`realware/WEB-INF/classes` 或 `target/realware/WEB-INF/classes`，由根 pom 的输出/webapp 配置决定）；源配置在项目 `src/` 顶层（`*.properties`、`*-context.xml` 如数据库 `public-context.xml`、`trans.properties`、`spring-views.properties` 等），Maven 构建时复制到输出目录。
- **临时本地改（不重编译）**：备份后直接编辑 `<DOC_BASE>/WEB-INF/classes/<同名文件>` → `bin/restart.sh` → `status.sh` 确认。Tomcat 模式**没有** 3.x 的 `<模块>/config/` 外部覆盖/软链标准，不要为它建 config 软链。运行时改动不是源码：下次 `rebuild.sh` 会被 `src/` 覆盖（`target/realware` 会被 clean 重建直接丢失），要长期生效必须改回 `src/` 再 `rebuild.sh`。
- **长期改**：编辑 `src/<同名文件>` → `bin/rebuild.sh`（stop → `mvn clean package` → 启动）。改完必须重启，Spring 容器/XML/静态 Properties 无热加载。
- `env.sh` 中 Tomcat/JVM/端口参数改动不用编译，`restart.sh` 生效；端口必须与 `CATALINA_BASE/conf/server.xml` 一致。

### 6.3 速查（README 必须包含同样的表并落到本项目真实文件）

| 改动 | 是否重新编译 | 命令 |
|---|---|---|
| Java / JSP / JS / static / pom 依赖 | 要 | `rebuild.sh` |
| Spring Boot 3.x：源配置已被 `<模块>/config/<同名>` 软链指向（首次初始化默认） | 本地生效**不要**；交付/脱离软链**要** | 本地 `restart.sh`；交付前 `rebuild.sh` |
| Spring Boot 3.x：源配置没有对应 `config/` 软链/覆盖 | 要 | `rebuild.sh` |
| `common/src/main/resources/*` 公共源配置：已软链到 `<模块>/config/` | 本地本模块生效**不要**；交付/其他模块**要** | 本地 `restart.sh`；交付前 `rebuild.sh`（`-am`） |
| Tomcat 2.x：`src/*` 源配置 / 模块 `src/main/resources/*` | 要 | `rebuild.sh` |
| `<模块>/config/<完整同名副本>` 或指向项目外文件的软链 | **不要** | `restart.sh` |
| Tomcat `<DOC_BASE>/WEB-INF/classes/*` 运行时副本（临时） | **不要** | `restart.sh` |
| `bin/env.sh` 运行参数 | **不要** | `restart.sh`（Maven 参数下次 rebuild 生效） |
| 删除外部覆盖/软链或还原运行时备份 | **不要** | `restart.sh` |

## 7. 两种模式速览（细节见 references）

| | Tomcat 模式（3.0 以前） | Spring Boot 模式（3.0 及以后） |
|---|---|---|
| 模板 | `templates/tomcat/bin/` | `templates/springboot/bin/` |
| 部署 | 共享 Tomcat：`CATALINA_HOME` 指向 `~/env/tomcat/apache-tomcat-<版本>`，默认 `CATALINA_BASE=CATALINA_HOME`；写 `conf/Catalina/localhost/realware.xml` 的 `docBase` 为项目 webapp（`realware` 或 `target/realware`，按 pom） | `java -jar <模块>/target/<可执行 war/jar>`，工作目录为模块目录；产物名支持通配符取最新（适配 `${build.time}` 动态 finalName） |
| 编译 | 项目根 `mvn <MVN_EXTRA_ARGS> -DskipTests clean package`；老项目编译输出直接写进 webapp，无需拷贝 | 项目根 `mvn <MVN_EXTRA_ARGS> -DskipTests -pl <模块> -am clean package`（一并编译 common） |
| 就绪判定 | `GET http://127.0.0.1:<TOMCAT_PORT>/realware/login.do` 返回 200（可配） | `GET http://127.0.0.1:<APP_PORT>/realware/login.do` 返回 200（可配） |
| 识别「是当前项目」 | 运行中 Tomcat 的 `-Dcatalina.base` 下 `realware.xml` 的 `docBase` 规范化后等于当前项目 `DOC_BASE`；外部/IDEA 启动的 Tomcat 按其自身 `catalina.base` 读取比较 | 进程命令行含 `-jar <模块目录>/...`；与端口占用者分开判断 |
| 占用冲突 | 其他项目/其他 Tomcat：自动停止再启动；非 Tomcat 进程：报错返回 2 | 一律不自动停，返回 2 报告占用者 |
| PID 依据 | 进程扫描 `org.apache.catalina.startup.Bootstrap` + `-Dcatalina.base=<BASE>`；`CATALINA_PID` 记录在项目 `logs/tomcat.pid` | 进程扫描 `-jar <模块目录>/...`；PID 文件 `logs/<APP_NAME>.pid` |
| 默认 JDK | `JAVA_HOME_PREFERRED` 首选 JDK 8（老项目 pom 多为 1.6/1.7/1.8；本机另有 1.6.0.jdk） | `JAVA_HOME_PREFERRED` 首选 JDK 8（本机 `/usr/libexec/java_home` 默认是 17，必须固定项目要求的 JDK） |
| 不重编译改配置 | 临时改 `<DOC_BASE>/WEB-INF/classes/<文件>` → `restart.sh`；长期改 `src/` → `rebuild.sh` | 首次初始化默认把推荐配置软链到 `<模块>/config/` → 改源文件后 `restart.sh` 本地生效；也可放完整副本；交付前 `rebuild.sh`；不改软链目标的其它源配置仍需 `rebuild.sh` |

## 8. 禁止事项

- 不再使用 ij-debugger、`xdebug_*`、IDEA MCP、`idea` 相关工具来启动/调试项目；本项目本地运行一律走标准 `bin/` 脚本。
- 不要求用户手工去 IDEA 点运行；不临时手敲 `java -jar`、`mvn spring-boot:run`、`catalina.sh run` 绕过脚本。排障需要临时命令时先说明原因。
- 不跨代际套模板：3.0 以前不用 Spring Boot 模板/config 软链规则，3.0 以后不用 Tomcat 模板。
- 不伪造结果：脚本返回非 0 或健康检查未过，不得汇报「启动成功」。
- 不把没有 `config/` 软链/覆盖的源配置改动或 Java 等源码改动说成 `restart.sh` 就能生效；有软链的源配置本地 `restart.sh` 生效但不得说成已进入 war/可交付（交付前必须 `rebuild.sh`）；不把本地 `config/` 覆盖或 Tomcat 运行时手改当成交付物。
- 默认只创建指向现有源文件的推荐软链（不改配置值）；不主动新建/填写含独立业务值的 `config/` 副本，不修改业务配置值（数据库/密码/接口地址等），不把真实密码/密钥写进 README、日志或提交物；修改业务配置值需用户明确授权并按其指示操作。
- 不覆盖 `<模块>/config/` 已有同名普通文件或软链；替换前必须征得用户同意并记录原目标。不修改业务代码、pom、其他银行模块脚本；不删除、不改写遗留脚本；不强杀未确认的进程。

## 9. 参考资料

- `references/version-and-scope.md` —— 适用范围、代际判定、执行单元定位、真实项目样例
- `references/tomcat-mode.md` —— 3.0 以前 Tomcat 模式：共享实例模型、env.sh 填空表、生成与排障
- `references/springboot-mode.md` —— 3.0 及以后 Spring Boot 模式：模块化启动、env.sh 填空表、特殊产物名与离线特例
- `references/config-change-guide.md` —— 配置修改与是否重新编译：加载机制源码依据、`config/` 软链初始化/副本规则、启动参数边界、Tomcat 运行时配置、README 生成检查清单
- `templates/tomcat/bin/`、`templates/springboot/bin/` —— 两套标准模板（7 个脚本 + README.md）
