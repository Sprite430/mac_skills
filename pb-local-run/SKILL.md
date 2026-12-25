---
name: pb-local-run
description: PB 国库集中支付柜面/代理银行项目（PB 2.x/3.x，3.0 前后）本地启停规范。当需要启动、停止、重新编译并启动、重启、检查项目是否已启动、查看运行状态或看日志，以及 AI 要本地运行/测试 PB 柜面项目时使用：先检查执行单元下是否有标准 bin/ 脚本，没有则按模板生成。3.0 以前走共享外部 Tomcat 模式，3.0 及以后走 Spring Boot 银行模块模式。不适用于个人项目（SelfCounter 等）或非 PB 工具项目。
---

# PB 柜面项目本地启停规范（pb-local-run）

本 skill 规定 PB 国库集中支付柜面项目「怎么启动、怎么停止、怎么查是否已启动、怎么重新编译后启动」的唯一标准：脚本放哪、叫什么、什么行为、AI 按什么顺序调用、遇到冲突怎么处理。所有项目一律按本规范执行，不再即兴写一次性命令。

## 1. 适用性判断（先做，不适用就停）

- **适用**：PB/PbServer 体系的国库集中支付柜面 / 代理银行柜面 Server 项目，含 PB 2.x（3.0 以前）与 PB 3.x（3.0 及以后）的产品化、地区个性化/银行定制工程。
- **不适用**：个人项目（如 `SelfCounter`、`SelfCounterApplication`、个人网银/自助设备类工程）、纯前端工程（如 `pb-web3`）、数据库脚本仓（如 `db/svn/trunk/Database`）、独立/迁移/命令行工具项目。遇到这些：明确告诉用户「该项目不适用 pb-local-run」并停止，**不生成任何脚本**。
- 拿不准是否属于柜面项目：问用户，不要猜。

版本与执行单元的详细判定见 `references/version-and-scope.md`。

## 2. 代际与执行单元

| 代际 | 判定依据（满足其一，细节见 reference） | 运行形态 | 执行单元 = 脚本落点 |
|---|---|---|---|
| **3.0 以前**（PB 2.x/1.x） | 根 pom 的 `pb.version` 或 `com.ctjsoft:pb` 版本 `< 3.0`；或结构特征：项目根有 `realware/` + `src/` 直接放 `grp/...` 包 + `src/*-context.xml`，无 `spring-boot-starter-parent` | 单模块 war，外部/共享 Tomcat 部署 exploded webapp | **项目根**：`<项目>/bin/` |
| **3.0 及以后**（PB 3.x） | 根 pom 的 `pb.version`（或解析后的 `com.ctjsoft:pb` 版本）`>= 3.0` 且用 `spring-boot-starter-parent`；根 pom `<modules>` 多模块，银行模块有 `src/main/java`、`src/main/resources` | Maven 多模块 Spring Boot，每银行一个可执行 war/jar 模块 | **本次要测试的银行模块**：`<项目>/<模块>/bin/` |

- 3.x **只给本次需要测试的那个银行模块**生成/使用脚本（如江西的 `ganzhou`、吉林的 `abc`），`common` 等依赖模块不生成。端口、产物、日志都归属模块，不跨模块共用脚本。
- 不知道测哪个模块时：依据用户描述、本次改动/报错文件所在模块路径判断；仍无法确定就问用户。
- 两代信号同时出现（过渡工程）或版本号是占位符解析不出：问用户实际用哪种容器运行，不猜。

## 3. 统一目录与脚本（硬规范）

### 3.1 目录与文件名

固定为 `<执行单元>/bin/` 下六个文件，名字一字不差，两套模式同名同义：

| 文件名 | 作用 | 退出码 |
|---|---|---|
| `env.sh` | **唯一按项目修改的配置**（路径、JDK、端口、上下文、健康检查、JVM 参数、Maven 参数）。由其他脚本 source，不单独执行 | - |
| `start.sh` | 后台启动并等待健康检查通过；已运行则幂等返回；支持 `--no-wait` | 0 成功/已运行；1 失败或超时；2 被其他进程占用 |
| `stop.sh` | 停止本单元托管实例；先 SIGTERM 再超时 SIGKILL，最后复查端口释放 | 0 已停止；1 停不掉/端口未释放；2 未运行但端口被非托管进程占用 |
| `status.sh` | **检查是否已启动**：只读；输出 PID、端口、HTTP 探测、产物与日志位置 | 0 运行且就绪；1 未运行；2 被其他项目/进程占用；3 进程在但未就绪 |
| `rebuild.sh` | **重新编译后启动**：停止 → 编译 → 启动（编译失败立即返回，不启动） | 0 成功就绪；非 0 失败 |
| `logs.sh` | 辅助看日志：标准输出/应用日志（Spring Boot）或 catalina.out / localhost / start 输出（Tomcat） | 0 有输出；1 日志不存在 |

- **禁止**自造别名或放别处：不要 `restart.sh`、不要 `docs/local-run/start-local.sh`、不要 `run.sh`/`deploy.sh`，也不要把脚本放项目根或 `scripts/`。重启 = `rebuild.sh`（重新编译后启动）；没有「不重编译的 restart」这个标准动作。
- 模板中的非 `env.sh` 脚本是通用逻辑，**逐项目原样复制，不按项目重写逻辑**；项目差异全部写进 `env.sh` 的「必改：项目相关」一节。
- 每个标准脚本头部都带 `pb-local-run 标准脚本 | 模式：<springboot|tomcat>（...）` 字样，用于识别是否本规范生成。

### 3.2 运行期文件（统一落 `<执行单元>/logs/`）

| 模式 | 运行期文件 |
|---|---|
| Spring Boot | `logs/<APP_NAME>.pid`、`logs/<APP_NAME>.out`（标准输出/错误，每次 start 覆盖）、`logs/realware/info.log`（应用 logback 日志，由应用生成） |
| Tomcat | `logs/tomcat.pid`（CATALINA_PID）、`logs/catalina-start.out`（catalina.sh start 输出）、`logs/previous-realware.xml`（被覆盖前的共享描述符备份）；Tomcat 自身日志仍在 `<CATALINA_BASE>/logs/` |

`logs/` 属于运行期产物，不应提交版本库；交付走 `pb-delivery`，不要打包 logs/PID。若发现 `logs/` 未被忽略，提醒用户，不擅自改 `.gitignore`/SVN 属性。

## 4. AI 执行流程（用户让你启动/运行/测试项目时按序执行）

1. **判代际、定执行单元**：按第 2 节；3.x 先确定银行模块。
2. **先查是否已有标准脚本**（每次运行/测试前都做）：
   ```bash
   ls -la <执行单元>/bin 2>/dev/null
   grep -l "pb-local-run 标准脚本" <执行单元>/bin/*.sh 2>/dev/null
   ```
   - 六个文件齐全且都带标准标记 → 直接进入第 3 步。
   - `bin/` 不存在或缺少文件 → 按第 5 节按模板生成后再执行。
   - 同名文件存在但**不带**标准标记（遗留脚本，例如赣州早期的 `ganzhou/bin/restart.sh`、云南的 `yunnanxyb/docs/local-run/*`）→ 不自动覆盖、也不把它当标准脚本调用；向用户说明发现遗留脚本，征得同意后再替换（可先将旧文件改名备份）或补齐标准六件套。旧脚本一律不引用。
3. **按场景选择动作**（在 `<执行单元>` 目录下执行）：

   | 场景 | 命令 |
   |---|---|
   | 刚改完代码要验证；首次运行且不确定有无最新产物；要求「重新编译后启动/重启」 | `bin/rebuild.sh` |
   | 产物已是最新，只需拉起（或其后台被停过） | `bin/start.sh` |
   | 问「启动了没有/状态如何」、启动后复查 | `bin/status.sh` |
   | 要求停止 | `bin/stop.sh` |
   | 启动失败要看原因 | `bin/logs.sh`、`bin/logs.sh 200`、`bin/logs.sh app 200`（Tomcat：`logs.sh`、`logs.sh localhost`、`logs.sh start`） |

   - 启动/重编最长会阻塞 `START_WAIT_SECONDS`（默认 120s）：用 Bash 工具时把超时设到大于它（如 240000ms），或 `bin/start.sh --no-wait` 后隔几秒调 `bin/status.sh` 复查。不要重复并发拉起。
4. **以退出码和健康检查为准**，不看「端口在监听」就宣布成功：
   - `status.sh` 返回 0 且健康检查 HTTP 码在允许列表 → 才算已启动并就绪。
   - `start.sh`/`rebuild.sh` 返回 0 → 已就绪；返回非 0 → 读取输出中的日志路径与最后几行，再 `logs.sh` 定位，如实报告失败原因，不得声称成功。
   - `status.sh` 返回 3 → 进程在但没就绪：看日志；可能仍在启动、DB/Redis/网关不可达、启动报错。
5. **冲突处理规则**：
   - **Tomcat 模式**：`start.sh`/`rebuild.sh` 发现共享实例被其他旧项目占用（或端口被其他/IDEA 启动的 Tomcat 占用）时，**自动停止占用实例**、打印原 docBase 与提示，再部署当前项目启动——这是用户确认过的约定。端口被**非 Tomcat** 进程占用时脚本返回 2 且不杀任何进程：AI 报告占用 PID/命令行，询问用户，不得自行 `kill`。
   - **Spring Boot 模式**：端口被其他进程/其他银行模块占用时 `start.sh` 返回 2，**不自动停止**。AI 报告占用者；若占用者是同一项目另一个银行模块，需用户确认后走那个模块的标准 `stop.sh`；其他进程由用户决定，AI 不自行 `kill -9`、不 `pkill java`、不 `lsof | xargs kill`。
6. **收尾报告**：说明执行了哪个动作、退出码、PID、访问地址、日志路径；失败时给出关键日志行。

## 5. 生成标准脚本（缺脚本且已获运行授权时）

**授权边界**：用户明确说出「启动/停止/重启/重新编译并启动/运行/测试/看看启动了没」本项目等直接运行意图时，视为授权 AI 在目标执行单元的 `bin/` 下**新增**标准脚本；仅阅读、分析、评审代码时不生成。生成只涉及 `<执行单元>/bin/*.sh`（以及脚本运行时自动产生的 `logs/`），不改业务代码、pom、配置或其他模块。

### 5.1 生成步骤

1. 选模板：3.0 以前 → `templates/tomcat/bin/`；3.0 及以后 → `templates/springboot/bin/`（相对本 skill 目录）。
2. 读项目事实，填 `env.sh` 的「必改：项目相关」一节并替换 `__PROJECT__` / `__MODULE__` 占位符（取值方法见 `references/tomcat-mode.md`、`references/springboot-mode.md` 的填空表）。必须从项目文件读取，不得编造端口/产物名。
3. 复制：`mkdir -p <执行单元>/bin`，六个文件全部从模板复制；**只修改 `env.sh` 的占位符与必改配置**，其他脚本逐字保留逻辑；`chmod +x <执行单元>/bin/*.sh`。
4. AI 标记：模板脚本自带 `# @AI-Begin <ID5> <DATE8> DeepSeek` / `# @AI-End ...` 成对标记；落盘当天若与模板日期不同，把生成文件的 DATE8 改为生成当天北京时间（yyyyMMdd），每个文件内保持同一 ID5 成对。
5. 自检：`bash -n <执行单元>/bin/*.sh` 全部通过；先跑 `bin/status.sh`（只读）记录初始状态再决定下一步；按用户要求执行 `rebuild.sh`/`start.sh` 等。
6. 向用户汇报：写了哪些文件、依据什么填的端口/产物/JDK/Tomcat 版本、初始状态。

## 6. 两种模式速览（细节见 references）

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

## 7. 禁止事项

- 不再使用 ij-debugger、`xdebug_*`、IDEA MCP、`idea` 相关工具来启动/调试项目；本项目本地运行一律走标准 `bin/` 脚本。
- 不要求用户手工去 IDEA 点运行；不临时手敲 `java -jar`、`mvn spring-boot:run`、`catalina.sh run` 绕过脚本。排障需要临时命令时先说明原因。
- 不跨代际套模板：3.0 以前不用 Spring Boot 模板，3.0 以后不用 Tomcat 模板。
- 不伪造结果：脚本返回非 0 或健康检查未过，不得汇报「启动成功」。
- 不修改业务代码、pom、其他银行模块脚本；不删除、不改写遗留脚本；不强杀未确认的进程。
- 不把 PID/日志等运行期文件当交付物。

## 8. 参考资料

- `references/version-and-scope.md` —— 适用范围、代际判定、执行单元定位、真实项目样例
- `references/tomcat-mode.md` —— 3.0 以前 Tomcat 模式：共享实例模型、env.sh 填空表、生成与排障
- `references/springboot-mode.md` —— 3.0 及以后 Spring Boot 模式：模块化启动、env.sh 填空表、特殊产物名与离线特例
- `templates/tomcat/bin/`、`templates/springboot/bin/` —— 两套六件套模板脚本
