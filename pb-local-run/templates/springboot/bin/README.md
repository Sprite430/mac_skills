# {{MODULE_NAME}} 模块本地启停与配置修改说明（pb-local-run 标准）

> 适用：PB 3.0 及以后（Spring Boot）的银行模块。脚本都在本目录 `bin/`，**以下命令默认在模块目录 `{{MODULE_NAME}}/` 下执行**。
> 本文是生成时按项目实际情况填写的说明；数值与 `bin/env.sh`、`bin/status.sh` 实际输出为准。改配置前先看第 6 节。

## 1. 本模块速览

| 项目 | 当前值 |
|---|---|
| 执行单元（模块目录） | `{{MODULE_NAME}}/`（与项目根 `pom.xml` 的 `<module>` 同名） |
| 可执行产物 | `{{APP_FILE_REL}}`（相对模块目录；动态名时取最新匹配的 `*.war`/`*.jar`） |
| HTTP 端口 / 上下文 | `{{APP_PORT}}` / `/{{CONTEXT_PATH}}` |
| 就绪检查 | `GET http://127.0.0.1:{{APP_PORT}}/{{CONTEXT_PATH}}/login.do` 返回 HTTP 200 才算启动成功 |
| 访问地址 | {{PUBLIC_URL}} |
| 首选 JDK | `{{JAVA_HOME_PREFERRED}}` |
| 运行方式 | `java -jar <产物>`，内嵌 Tomcat；工作目录固定为模块目录 |
| 运行期文件 | `logs/{{MODULE_NAME}}.pid`、`logs/{{MODULE_NAME}}.out`、`logs/realware/info.log` |

## 2. 常用操作速查（我想做什么）

| 我想做什么 | 命令（在 `{{MODULE_NAME}}/` 下） | 会不会重新编译 |
|---|---|---|
| 刚改完 Java/JSP/JS 等代码或 `src/main/resources` 源配置；首次运行；要求「重新编译后启动」 | `bin/rebuild.sh` | **会**（停止 → 编译 → 启动） |
| 只改 `<模块>/config/` 外部配置覆盖、只改 `bin/env.sh` 运行参数后让它生效；或只想重启已有产物 | `bin/restart.sh` | **不会**（只停止 → 启动） |
| 已有最新产物，只是拉起进程 | `bin/start.sh` | 不会 |
| 停止应用 | `bin/stop.sh` | 不会 |
| 检查是否已启动 / 是否就绪 | `bin/status.sh` | 不会，只读 |
| 看启动日志、排错 | `bin/logs.sh 200`、`bin/logs.sh app 200`、`bin/logs.sh -f` | 不会 |

记忆：**改了源码/源配置 → `rebuild.sh`；只改本地外部配置或 env.sh → `restart.sh`。**

## 3. 脚本清单

| 脚本 | 作用 |
|---|---|
| `env.sh` | 公共配置（路径、端口、JDK、JVM 参数、Maven 参数）；被其他脚本 source，不单独执行，是唯一按项目修改的配置 |
| `start.sh [--no-wait]` | 后台启动并等待健康检查通过；已运行则幂等返回；端口被其他进程占用时只报告不杀 |
| `stop.sh` | 只停本模块 java 进程（`-jar <模块目录>/...`）；SIGTERM 优雅停机，超时再 SIGKILL；复查端口释放 |
| `restart.sh [--no-wait]` | **仅重启，不重新编译**：`stop.sh` → `start.sh`，用于外部配置/env.sh 变更生效 |
| `rebuild.sh [--no-wait]` | **重新编译后启动**：`stop.sh` → 项目根 `mvn <MVN_EXTRA_ARGS> -DskipTests -pl <模块> -am clean package` → `start.sh`；编译失败不启动 |
| `status.sh` | 只读检查运行状态、PID、端口、健康检查、产物与日志位置 |
| `logs.sh [out\|app] [N\|-f]` | 看标准输出/错误日志或应用 logback 日志 |
| `README.md` | 本说明 |

### 退出码（AI 与人工统一按退出码判断）

| 脚本 | 0 | 1 | 2 | 3 |
|---|---|---|---|---|
| `status.sh` | 运行且就绪 | 未运行且端口空闲 | 本模块未运行但端口被其他进程/兄弟模块占用 | 本模块进程在但健康检查未通过（启动中或异常） |
| `start.sh` / `restart.sh` / `rebuild.sh` | 成功且就绪（或 `--no-wait` 已拉起） | 失败/超时/编译失败 | 端口被其他进程占用，启动中止（不自动停它） | - |
| `stop.sh` | 已停止（含本来未运行且端口空闲） | 停不掉或端口未释放 | 本模块未运行但端口被别的进程占用（不处理） | - |

## 4. 典型流程

```bash
# 改完代码或 src/main/resources 源配置后（会重新编译）
bin/rebuild.sh

# 只改本地外部配置或 env.sh 后（不重新编译）
bin/restart.sh

# 只想拉起 / 停止 / 查看状态
bin/start.sh
bin/status.sh          # echo $? 为 0 才算就绪；不要只看端口
bin/stop.sh

# 查看日志
bin/logs.sh 200        # 标准输出/启动报错最后 200 行
bin/logs.sh app 200    # 应用 logback 日志最后 200 行
bin/logs.sh -f         # 跟踪标准输出（Ctrl+C 退出）
```

- `start.sh` / `restart.sh` 最长阻塞 `START_WAIT_SECONDS`（默认 120 秒）：AI 用 Bash 工具时把超时设到大于它（如 240000ms），或加 `--no-wait` 后用 `bin/status.sh` 复查。
- `status.sh` 返回 2：端口被占用。可能占端口的是同一项目另一个银行模块或别的程序；脚本不自动停，先看输出里的占用 PID 与命令行，确认来源后再处理。
- `rebuild.sh` 编译失败时返回非 0，应用处于停止状态，不会用旧进程冒充新包；看输出里的 Maven 报错日志。

## 5. 怎么改 `bin/env.sh`（脚本自身参数，不需要重新编译）

| 变量 | 作用 | 修改后怎么生效 |
|---|---|---|
| `APP_NAME` / `MODULE_NAME` | 日志/状态显示名；`mvn -pl` 的模块名 | `restart.sh` 或下次 `rebuild.sh` |
| `APP_FILE_REL` | 可执行产物相对路径；动态 finalName 用通配符（如 `target/abc-*-*.war`） | 下次 `start.sh`/`rebuild.sh` |
| `APP_PORT` / `CONTEXT_PATH` / `HEALTH_PATH` / `HEALTH_OK_CODES` | 健康检查用的端口、上下文、探针路径与允许 HTTP 码；**必须与实际运行配置一致** | `restart.sh`；若改端口还要同步改应用配置（见第 6 节） |
| `JAVA_HOME_PREFERRED` | 首选 JDK 路径（本机默认 java 可能不是项目要求的版本） | `restart.sh`；编译也让 Maven 用同一 JDK |
| `JAVA_OPTS` | JVM 参数（内存、时区、编码等）；也可调用时用同名环境变量临时覆盖 | `restart.sh` |
| `START_WAIT_SECONDS` / `STOP_WAIT_SECONDS` | 等待就绪/停机的秒数 | 下次 `start.sh`/`stop.sh` |
| `MVN_EXTRA_ARGS` | Maven 额外参数，默认 `-o` 离线；需更新快照时 `MVN_EXTRA_ARGS="-U" bin/rebuild.sh` | 下次 `rebuild.sh` |
| `APP_LOG_REL` | 应用自身日志路径（`logs.sh app` 使用） | 下次 `logs.sh` |

注意：`env.sh` 只管脚本运行参数，**数据库、Redis、trans 等业务配置不要写进 env.sh**。`env.sh` 改动本身无需编译；应用正在运行时用 `bin/restart.sh` 重新加载。

## 6. 改配置后要不要重新编译？（重点）

### 6.1 先分清两件事

- `src/main/resources/...` 是**源文件**，只有 `bin/rebuild.sh` 重新编译打包后才会进入可执行产物；只改源文件然后 `start.sh`/`restart.sh` **不会生效**（运行的仍是旧 war/jar 里的旧配置）。
- `<模块>/config/` 是**本地外部配置覆盖目录**，不在产物里，Spring Boot / PB 启动时优先读取；放完整同名文件改完，用 `bin/restart.sh`（或 `stop.sh` 后 `start.sh`）重启即可生效，**不用重新编译**。脚本启动前会 `cd` 到模块目录（`user.dir` = 模块目录），所以这个 `config/` 固定指 `<模块>/config/`。

### 6.2 本项目的配置文件在哪

| 配置类别 | 源文件（长期修改，改完要 `rebuild.sh`） | 打包后在产物里的位置 | 快速本地覆盖（不重编译） |
|---|---|---|---|
| 应用总配置：端口、数据库 `datasource.*`、Redis、网关地址、日志级别等 `application.yml` | `{{MODULE_NAME}}/src/main/resources/application.yml` | war 内 `WEB-INF/classes/application.yml` | `{{MODULE_NAME}}/config/application.yml`（完整副本） |
| 银行个性 `.properties`（如 `<银行>.properties`，走 `PropertiesHander` 读取的） | 模块 `src/main/resources/<同名文件>` | war 内 `WEB-INF/classes/<同名文件>` | `{{MODULE_NAME}}/config/<同名文件>`（完整副本） |
| 公共 `trans.properties`、`ruleclear.properties` 等（`common/src/main/resources` 下、经 `PropertiesHander` 读取） | `common/src/main/resources/<同名文件>` | 打进 `common` 依赖 jar（war 内 `WEB-INF/lib/`） | `{{MODULE_NAME}}/config/<同名文件>`（完整副本，对本模块生效） |
| 应用代码里的 Java 常量、JSP、JS、static 静态资源 | `src/main/java`、`src/main/webapp`、`src/main/resources/static` | war 内对应目录 | 不支持外部覆盖，必须 `rebuild.sh` |

> 说明：生成时请按本项目实际核实并填写真实的配置文件名与打包位置：模块自己 `src/main/resources` 的资源进 war 的 `WEB-INF/classes/`；`common` 模块的资源打进 `common` 依赖 jar（war 内 `WEB-INF/lib/`）。
> 其他配置（例如 `hhtb.properties`、产品 jar 内默认配置等）是否支持 `config/` 取决于读取代码：只有走 Spring Boot Environment（`application*.yml`）或产品 `grp.pt.pb.util.PropertiesHander.getProByClassPath/getValue` 的才保证支持；直接 `@PropertySource("classpath:...")`、`getResourceAsStream`、`ResourceBundle` 或写死路径读取的不认 `config/`，按“源文件 → rebuild”处理。

### 6.3 快速本地改配置：`<模块>/config/` 外部覆盖（不重新编译）

通用示例（在 `{{MODULE_NAME}}/` 目录下执行；`<银行贷款配置>.properties` 换成项目实际文件名，不存在的文件跳过）：

```bash
# 1) 创建本地外部配置目录（只需一次）
mkdir -p config

# 2) 复制【完整】原始文件并只改需要的键（不要只写改动的那几行）
cp src/main/resources/application.yml config/application.yml        # 换数据库/Redis 等
cp src/main/resources/<银行个性配置>.properties config/<银行个性配置>.properties
cp ../common/src/main/resources/trans.properties config/trans.properties  # 公共银行接口配置（若本项目模块自身也有 trans.properties，以模块自身的那份为完整副本）

# 3) 编辑 config/ 下副本后，重启使其生效（不重新编译）
bin/restart.sh
bin/status.sh        # 退出码 0（就绪）才算生效

# 4) 不再需要覆盖时：删除/改名对应 config/ 文件，再重启回到产物内配置
rm config/application.yml
bin/restart.sh
```

必须遵守的规则：

1. **完整副本**：外部文件不是“只写改动行”的补丁。PB 的 `PropertiesHander` 一旦在 `config/` 找到同名文件就以它为准，不会与包内文件合并；`config/application.yml` 还必须保留 `jasypt.encryptor` 等原有段（PB 用它做 `ENC(...)` 解密），以及原有占位符定义。最稳妥就是复制完整原文件后只改目标键。
2. **改完必须重启**：应用在启动/类初始化时读取并缓存配置（很多类用 `static Properties` 或单例），没有热加载；`bin/restart.sh` 会停掉旧进程再起新进程。
3. **只影响本模块本机**：`config/` 是本地调试覆盖，不要提交版本库、不要放进交付包；它只在当前模块目录生效。`rebuild.sh` 的 `clean` 只删 `target/`，不会删 `<模块>/config/`，所以覆盖会在重新编译后继续生效，直到你删除它。
4. **数据库示例（以本项目 `application.yml` 实际结构为准）**：PB 3.x 常见形态是顶层 `datasource.*`（`url/username/password/driver/dbStyle/druidDBType` 等），`spring.datasource.*`、Druid 多数据源、Quartz 等用 `${datasource.xxx}` 占位符引用同一组值，此时改顶层 `datasource` 即可。环境变化一般只改 `url`、`username`、`password`；数据库类型变化才连带 `driver/dbStyle/druidDBType` 及对应 JDBC 驱动依赖（驱动依赖变了属于 pom 变更，要重新编译）。不要把真实密码写进文档或提交外部配置。
5. **`trans.properties` 示例**：常用键 `IP`（银行接口 IP）、`Port`（端口）、`OutTime`（超时毫秒）、`TransInterface`（核心接口实现）、`TIPSInterface` 等。改外部副本后重启生效；若该配置在 `common` 包里，外部 `config/trans.properties` 只覆盖当前模块运行，不改 common jar 本身。
6. **改端口**：若外部 `config/application.yml` 改了 `server.port`，同时把 `bin/env.sh` 的 `APP_PORT` 改成同一端口，否则 `start/status` 的健康检查仍探测旧端口会失败；改上下文同理更新 `CONTEXT_PATH`。
7. **边界**：只确认 Spring Boot 的 `application*.yml` 与 PB `PropertiesHander`（PB 3.2.2.32 / 3.3.4 / 3.4.12 / 3.5.0 源码均按 `file:<模块>/config/` → `file:<模块>/` → classpath 顺序查找）认这个目录；其它自定义读取方式不保证，先在代码里确认再使用，否则走 6.4。

### 6.4 长期生效 / 公共配置：改源文件再重新编译

```bash
# 在模块目录 {{MODULE_NAME}}/ 下执行
# 只改本模块源配置：src/main/resources/application.yml、银行 .properties、trans.properties 等
vim src/main/resources/application.yml
bin/rebuild.sh        # -pl {{MODULE_NAME}} -am 会连同 common 一起重新打包

# 改公共配置（会影响多个银行都用的 common）：
vim ../common/src/main/resources/trans.properties
bin/rebuild.sh        # 在 {{MODULE_NAME}}/ 下执行：重新编译 common 并重新打进本模块的 war；其余银行模块需各自 rebuild 才生效
```

- 源文件是唯一可提交、可交付、可复现的配置来源；改完必须 `bin/rebuild.sh` 才会进新产物。
- 若同时存在外部 `{{MODULE_NAME}}/config/trans.properties`，它会盖过你刚编进 war/common 的值；改完源文件若发现“不生效”，先检查 `config/` 是否有同名覆盖文件。

### 6.5 一张表决定

| 你改了什么 | 要重新编译吗 | 该执行的命令 |
|---|---|---|
| Java / JSP / JS / static / pom 依赖 | 要 | `bin/rebuild.sh` |
| 模块 `src/main/resources/*`（application.yml、银行 properties、trans.properties 等） | 要 | `bin/rebuild.sh` |
| `common/src/main/resources/*` 公共配置 | 要（重打 common 并打进模块） | `bin/rebuild.sh` |
| `<模块>/config/` 下外部完整副本（application.yml、trans.properties 等） | **不要** | `bin/restart.sh` |
| `bin/env.sh` 中端口/内存/JDK/Maven 参数等 | **不要** | `bin/restart.sh`（Maven 参数下次 `rebuild.sh` 生效） |
| 删除外部覆盖想回到包内配置 | **不要** | 删除/改名 `config/` 文件后 `bin/restart.sh` |

## 7. 日志与运行期文件

| 文件/目录 | 内容 |
|---|---|
| `logs/{{MODULE_NAME}}.out` | 标准输出/错误（nohup 重定向，每次 `start.sh` 覆盖）；启动失败先看它 |
| `logs/{{MODULE_NAME}}.pid` | 当前托管进程号（进程匹配以 `-jar <模块目录>/...` 为准） |
| `logs/realware/info.log` | 应用 logback 日志（`logs.sh app`） |

## 8. 常见问题

| 现象 | 处理 |
|---|---|
| `status.sh` 退出码 1 | 未运行；`bin/start.sh` 或 `bin/rebuild.sh` 启动 |
| 启动超时（`start.sh` 返回 1，进程仍存活） | 应用可能启动慢（PB 应用常需 1–2 分钟）或依赖（Oracle/Redis/网关）未就绪；`bin/status.sh` 复查、`bin/logs.sh 200` 看日志；可 `START_WAIT_SECONDS=240 bin/start.sh` |
| 启动失败进程已退出 | 看 `bin/logs.sh 200` 最后输出；数据库/端口/配置错误都在日志里，按真实报错处理 |
| `status.sh` 返回 2 或 `start.sh` 提示端口被占 | 占用者可能是同项目另一银行模块或其他程序；看输出 PID/命令，确认后由用户决定是否停止，不要盲杀 |
| 改了 `src/main/resources` 配置不生效 | 没重新编译或没打进产物；执行 `bin/rebuild.sh`；并检查是否存在外部 `config/` 同名覆盖 |
| 改了 `config/` 不生效 | 确认文件名与完整副本、文件位置是 `<模块>/config/`、已执行 `bin/restart.sh` 且 `status.sh` 为 0；确认该配置真的走 Spring Environment 或 `PropertiesHander` |
| 想恢复默认配置 | 删除或移走 `config/` 下对应覆盖文件，`bin/restart.sh` |
