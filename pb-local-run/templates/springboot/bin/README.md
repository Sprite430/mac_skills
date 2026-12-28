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
| 本地配置覆盖 | `{{MODULE_NAME}}/config/`：首次用 pb-local-run 初始化时**默认已创建指向源配置文件的软链**（推荐方案，见 6.3）；也可放完整副本 |
| 运行期文件 | `logs/{{MODULE_NAME}}.pid`、`logs/{{MODULE_NAME}}.out`、`logs/realware/info.log` |

## 2. 常用操作速查（我想做什么）

| 我想做什么 | 命令（在 `{{MODULE_NAME}}/` 下） | 会不会重新编译 |
|---|---|---|
| 刚改完 Java/JSP/JS/static/pom 等代码，或改的源配置**没有**对应 `config/` 软链；首次运行；要求「重新编译后启动」 | `bin/rebuild.sh` | **会**（停止 → 编译 → 启动） |
| 改的是已软链到 `config/` 的源配置（如 `application.yml`、银行 `.properties`、公共 `trans.properties`，首次初始化默认已建好软链），只想**本地生效**；或改的是 `config/` 下副本；或改 `bin/env.sh`；或只想重启现有产物 | `bin/restart.sh` | **不会**（只停止 → 启动，直接读取现有 war 与 `config/` 软链/副本） |
| 要提交/交付/给其他人部署（需要新的自包含 war） | `bin/rebuild.sh` | **会** |
| 已有最新产物，只是拉起进程 | `bin/start.sh` | 不会 |
| 停止应用 | `bin/stop.sh` | 不会 |
| 检查是否已启动 / 是否就绪 | `bin/status.sh` | 不会，只读 |
| 看启动日志、排错 | `bin/logs.sh 200`、`bin/logs.sh app 200`、`bin/logs.sh -f` | 不会 |

记忆：**默认初始化已把可外置的源配置软链到 `config/`——改这些源配置 → `restart.sh` 本地生效；改 Java/JSP/没有软链的源配置 → `rebuild.sh`；交付或脱离软链前 → `rebuild.sh`。**

## 3. 脚本清单

| 脚本 | 作用 |
|---|---|
| `env.sh` | 公共配置（路径、端口、JDK、JVM 参数、Maven 参数）；被其他脚本 source，不单独执行，是唯一按项目修改的配置 |
| `start.sh [--no-wait]` | 后台启动并等待健康检查通过；已运行则幂等返回；端口被其他进程占用时只报告不杀 |
| `stop.sh` | 只停本模块 java 进程（`-jar <模块目录>/...`）；SIGTERM 优雅停机，超时再 SIGKILL；复查端口释放 |
| `restart.sh [--no-wait]` | **仅重启，不重新编译**：`stop.sh` → `start.sh`，用于 `config/` 软链指向的源配置改动、副本改动、env.sh 变更生效 |
| `rebuild.sh [--no-wait]` | **重新编译后启动**：`stop.sh` → 项目根 `mvn <MVN_EXTRA_ARGS> -DskipTests -pl <模块> -am clean package` → `start.sh`；编译失败不启动 |
| `status.sh` | 只读检查运行状态、PID、端口、健康检查、产物与日志位置 |
| `logs.sh [out\|app] [N\|-f]` | 看标准输出/错误日志或应用 logback 日志 |
| `README.md` | 本说明 |
| `../config/`（本地目录） | 推荐放指向源配置的软链（首次初始化默认创建）；也可放完整同名副本。仅本地使用，不提交、不交付；`rebuild.sh` 不会删除它 |

### 退出码（AI 与人工统一按退出码判断）

| 脚本 | 0 | 1 | 2 | 3 |
|---|---|---|---|---|
| `status.sh` | 运行且就绪 | 未运行且端口空闲 | 本模块未运行但端口被其他进程/兄弟模块占用 | 本模块进程在但健康检查未通过（启动中或异常） |
| `start.sh` / `restart.sh` / `rebuild.sh` | 成功且就绪（或 `--no-wait` 已拉起） | 失败/超时/编译失败 | 端口被其他进程占用，启动中止（不自动停它） | - |
| `stop.sh` | 已停止（含本来未运行且端口空闲） | 停不掉或端口未释放 | 本模块未运行但端口被别的进程占用（不处理） | - |

## 4. 典型流程

```bash
# 改完 Java/JSP/JS/static/pom 或没有 config/ 软链的源配置后（会重新编译）
bin/rebuild.sh

# 改的是 config/ 软链指向的源配置，或 config/ 下副本、env.sh 后（不重新编译，本地生效）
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

### 6.1 先分清三件事

- `src/main/resources/...` 是**源文件**，也是唯一可提交、最终要打进 war 的来源。默认情况下只有 `bin/rebuild.sh` 重新打包后改动才进 war。
- **`{{MODULE_NAME}}/config/` 是本地外部配置目录**（不在产物里）。Spring Boot / PB 启动时优先读这里；脚本启动前会 `cd` 到模块目录（`user.dir` = 模块目录），所以 `config/` 固定指模块目录下这个目录。
- **默认初始化已为可外置的源配置创建软链 `config/<同名> -> 源文件`**。软链指向源文件时，直接编辑 `src/main/resources` 的那个源文件，`bin/restart.sh` 本地读取的就是最新源内容——**本地不用重新编译**；但 `target` 下的 war **没有重新打包**，交付/脱离软链前仍要 `bin/rebuild.sh`。没有对应软链的源配置（或你改用副本覆盖）仍按“改源文件 → `rebuild.sh`”或“改副本 → `restart.sh`”。

### 6.2 本项目的配置文件在哪

| 配置类别 | 源文件（唯一可提交/打包来源） | 打包后在产物里的位置 | 本地修改入口（默认初始化已建软链；不重编译） |
|---|---|---|---|
| 应用总配置：端口、数据库 `datasource.*`、Redis、网关地址、日志级别等 `application.yml` | `{{MODULE_NAME}}/src/main/resources/application.yml` | war 内 `WEB-INF/classes/application.yml` | `{{MODULE_NAME}}/config/application.yml` 软链 → 源文件 |
| 银行个性 `.properties`（如 `<银行>.properties`，走 `PropertiesHander` 读取的） | 模块 `src/main/resources/<同名文件>` | war 内 `WEB-INF/classes/<同名文件>` | `{{MODULE_NAME}}/config/<同名文件>` 软链 → 源文件 |
| 公共 `trans.properties`、`ruleclear.properties` 等（`common/src/main/resources` 下、经 `PropertiesHander` 读取） | `common/src/main/resources/<同名文件>` | 打进 `common` 依赖 jar（war 内 `WEB-INF/lib/`） | `{{MODULE_NAME}}/config/<同名文件>` 软链 → `../../common/src/main/resources/<同名>`（本模块生效） |
| 应用代码里的 Java 常量、JSP、JS、static 静态资源 | `src/main/java`、`src/main/webapp`、`src/main/resources/static` | war 内对应目录 | 不支持外部覆盖/软链，必须 `rebuild.sh` |

> 说明：生成时请按本项目实际核实并填写真实的配置文件名、已创建的软链与打包位置：模块自己 `src/main/resources` 的资源进 war 的 `WEB-INF/classes/`；`common` 模块的资源打进 `common` 依赖 jar（war 内 `WEB-INF/lib/`）。
> 只有走 Spring Boot Environment（`application*.yml`）或产品 `grp.pt.pb.util.PropertiesHander.getProByClassPath/getValue` 的配置才保证支持 `config/` 软链/覆盖；直接 `@PropertySource("classpath:...")`、`getResourceAsStream`、`ResourceBundle`、写死路径读取或 `logback-spring.xml` 不认这个目录，按“改源文件/实际文件 → `rebuild.sh`”处理。未确认读取方式的配置不自动建软链。

### 6.3 快速本地改配置：`config/` 软链（推荐，首次初始化默认已创建）

#### 方式 A（推荐）：`config/<同名>` 是源文件的软链接

**首次使用 pb-local-run 初始化本模块时，AI 默认已为以下已确认可外置的配置建好软链**：Spring Boot 的 `application.yml`，以及模块/common 中经源码确认由 `PropertiesHander` 读取的 `.properties`（如银行个性配置、`trans.properties`、`ruleclear.properties` 等，以本项目实际清单为准）。用下面命令确认：

```bash
ls -l config
```

应看到每个链接指向存在的 `../src/main/resources/...` 或 `../../common/src/main/resources/...` 源文件。若 `config/` 不存在或缺少某个可外置配置的软链（首次初始化遗漏/被删除），在 `{{MODULE_NAME}}/` 下补建：

```bash
mkdir -p config

# 模块自身资源（目标相对 config/ 目录：../src/main/resources/）
ln -s ../src/main/resources/application.yml        config/application.yml
ln -s ../src/main/resources/<银行个性配置>.properties config/<银行个性配置>.properties

# 公共资源（仅当模块自身没有同名文件且本模块使用；相对 config/：../../common/src/main/resources/）
ln -s ../../common/src/main/resources/trans.properties config/trans.properties
# 其他经 PropertiesHander 读取的公共 properties 同理，按项目实际列出的清单补建

ls -l config        # 确认箭头指向存在且可读的源文件
```

日常使用——**直接改源文件，然后重启，不重新编译**：

```bash
# 在 {{MODULE_NAME}}/ 下；编辑的是 src/main/resources 里的源文件
vim src/main/resources/application.yml
vim src/main/resources/<银行个性配置>.properties
# 公共配置示例：vim ../common/src/main/resources/trans.properties

bin/restart.sh
bin/status.sh       # 退出码 0（就绪）即生效
```

软链方案必须知道的规则：

1. **为什么生效**：`config/` 中存在同名文件时，Spring Boot 与 PB `PropertiesHander` 都先读 `config/`；软链让它们直接读到源文件内容。不用 `cp` 同步副本，也不会副本漂移。
2. **只保证本地生效，war 未更新**：`restart.sh` 不打包；`target` 下 war 还是旧值。要提交/交付/给其他人部署，或删除软链后仍希望改动存在，必须 `bin/rebuild.sh` 重新打包（会把当前源文件打进 war）。
3. **改完必须重启进程**：配置在启动/类初始化时读取并缓存（`static Properties`、单例），无热加载。
4. **软链目标必须存在且文件合法**：悬空软链会静默回退到包内旧配置或导致解析失败。用 `ls -l config`、`bin/logs.sh 200` 排查；不要手改 war 内部配置。
5. **只影响本模块本机、不要提交**：`config/` 是本地目录（软链或副本），不要 `git add`、不要放进交付包。不要提交软链本身或本地配置。
6. **不要覆盖已有文件/软链**：建链前确认 `config/<同名>` 不存在或是你自己要补的；已有同名普通文件（副本）或指向别处的外部配置软链说明你/别人已定制，保留原样并按 6.2 表或方式 B 使用。要替换先备份原目标。
7. **改端口**：源 `application.yml` 改 `server.port` 后，同时把 `bin/env.sh` 的 `APP_PORT` 改成同一端口（上下文同理更新 `CONTEXT_PATH`），否则 `status.sh` 健康检查仍探测旧端口。
8. **启动参数不是替代品**：`--spring.config.additional-location` 只对 Spring Boot Environment 生效，对 `PropertiesHander` 的 `.properties` 无效，且标准脚本不透传应用参数；多个配置一起改统一用 `config/` 软链。

#### 方式 B（备选）：`config/<同名>` 放完整副本，或指向项目外文件的软链

适用：只想临时试另一套库/接口、不改 git 里的源文件，或想让本地配置放到仓库外。

```bash
mkdir -p config
# 完整复制原始文件（不要只写改动行）
cp src/main/resources/application.yml config/application.yml
cp ../common/src/main/resources/trans.properties config/trans.properties
# 或指向仓库外文件：ln -s /绝对路径/my-application.yml config/application.yml

# 编辑副本/外部文件后重启（不重新编译）
bin/restart.sh
bin/status.sh

# 还原：删除/移走 config/ 下对应文件/软链再重启，回到包内或软链默认值
rm config/application.yml
bin/restart.sh
```

副本方案规则：**必须完整副本**（PB `PropertiesHander` 遇到外部文件整份替代不合并；`config/application.yml` 要保留 `jasypt.encryptor` 等原有段与占位符定义）；`config/` 仅本机、不入库不交付；`rebuild.sh` 的 `clean` 只删 `target/` 不删 `config/`，副本会持续覆盖，直到删除。若之后改成软链，请先备份/移走副本避免混淆。

#### 数据库 / trans 示例（以本项目 `application.yml` 实际结构为准）

- **数据库**：PB 3.x 常见顶层 `datasource.*`（`url/username/password/driver/dbStyle/druidDBType` 等），`spring.datasource.*`、Druid 多数据源、Quartz 等用 `${datasource.xxx}` 引用同一组值，改顶层 `datasource` 即可。环境变化一般只改 `url`、`username`、`password`；数据库类型变化才连带 `driver/dbStyle/druidDBType` 及对应 JDBC 驱动依赖（pom 变化要 rebuild）。有软链时改源 `application.yml` → `restart.sh`；交付前 `rebuild.sh`。
- **`trans.properties`**：常用键 `IP`（银行接口 IP）、`Port`（端口）、`OutTime`（超时毫秒）、`TransInterface`（核心接口实现）、`TIPSInterface` 等。若公共 `trans.properties` 已软链到 `config/trans.properties`，改 `common/src/main/resources/trans.properties` 后 `restart.sh` 即对本模块本地生效；它不改 common jar/war，也不影响其他银行模块，交付前须 `rebuild.sh`。
- **其他经 `PropertiesHander` 读取的银行 `.properties`**：如已软链，直接改源文件 → `restart.sh`；否则完整副本或改源后 `rebuild.sh`。

### 6.4 长期生效 / 交付：重新编译打包

```bash
# 在模块目录 {{MODULE_NAME}}/ 下执行
# 已软链的源配置：本地 restart 已生效；提交代码后交付/打包仍要 rebuild 更新 war
bin/rebuild.sh        # -pl {{MODULE_NAME}} -am 会连同 common 一起重新打包

# 改公共配置（会影响多个银行都用的 common）：
vim ../common/src/main/resources/trans.properties
bin/rebuild.sh        # 重新编译 common 并重新打进本模块的 war；其余银行模块需各自 rebuild 才生效
```

- 源文件是唯一可提交、可交付、可复现的配置来源；`rebuild.sh` 把源改动打进 war/common jar，使产物脱离 `config/` 软链仍带新值。
- 源码/源配置改动若没有对应 `config/` 软链，本地 `restart.sh` 不会生效，必须 `rebuild.sh`。
- 若 `config/` 下是**完整副本或指向其它文件的软链**，它会盖过刚编进 war/common 的值；若是指向同一源文件的软链，内容一致不冲突。改源后不生效先检查 `config/` 是否有同名副本/指向别处的软链。

### 6.5 一张表决定

| 你改了什么 | 要重新编译吗 | 该执行的命令 |
|---|---|---|
| Java / JSP / JS / static / pom 依赖 | 要 | `bin/rebuild.sh` |
| 模块 `src/main/resources/*` 源配置，已被 `config/<同名>` 软链指向（默认初始化已建） | 本地生效**不要**；交付/脱离软链**要** | 本地 `bin/restart.sh`；交付前 `bin/rebuild.sh` |
| 模块 `src/main/resources/*` 源配置，没有对应 `config/` 软链 | 要 | `bin/rebuild.sh` |
| `common/src/main/resources/*` 公共源配置，已软链到 `config/` | 本地本模块生效**不要**；交付/其他模块**要** | 本地 `bin/restart.sh`；交付前 `bin/rebuild.sh`（`-am`） |
| `common/src/main/resources/*`，未软链 | 要 | `bin/rebuild.sh` |
| `config/` 下完整同名副本或指向项目外文件的软链 | **不要** | `bin/restart.sh` |
| `bin/env.sh` 中端口/内存/JDK/Maven 参数等 | **不要** | `bin/restart.sh`（Maven 参数下次 `rebuild.sh` 生效） |
| 删除 `config/` 软链/副本，想回到包内配置 | **不要** | 删除对应链接/文件后 `bin/restart.sh` |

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
| 改了 `config/` 软链指向的源配置不生效 | `ls -l config` 看软链是否存在、箭头目标是否存在；是否执行了 `bin/restart.sh` 且 `status.sh` 为 0；`config/` 中是否另有同名副本/指向别处的软链覆盖了它；确认该配置真的走 Spring Environment 或 `PropertiesHander` |
| 改了没有软链的 `src/main/resources` 源配置不生效 | 该文件不认 `config/` 或尚未建软链；需 `bin/rebuild.sh`；也可能是 `config/` 中存在同名副本/其它软链盖过了新值 |
| 改了源码/源配置，交付或别的机器仍是旧值 | `restart.sh` 只本地生效不更新 war；执行 `bin/rebuild.sh` 重新打包 |
| 想恢复默认配置 | 删除/移走 `config/` 下对应软链或副本，`bin/restart.sh`；若源文件本身已改，恢复源文件内容或用 git 还原 |
| 软链被误删/断了 | 按 6.3 方式 A 重新 `ln -s` 指向存在的源文件，`ls -l config` 校验后 `bin/restart.sh` |
