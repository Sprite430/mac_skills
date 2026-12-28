# {{PROJECT_NAME}} 本地启停与配置修改说明（pb-local-run 标准，Tomcat 模式）

> 适用：PB 3.0 以前（PB 2.x/1.x）单模块 war 工程，由外部/共享 Tomcat 部署 exploded webapp。脚本在本目录 `bin/`，**以下命令默认在项目根目录 `{{PROJECT_NAME}}/` 下执行**。
> 本文是生成时按项目实际情况填写的说明；数值以 `bin/env.sh`、`bin/status.sh` 实际输出为准。改配置前先看第 6 节。

## 1. 本项目速览

| 项目 | 当前值 |
|---|---|
| 执行单元（项目根） | `{{PROJECT_NAME}}/` |
| webapp 根目录（DOC_BASE） | `{{DOC_BASE}}`（`DOC_BASE_REL={{DOC_BASE_REL}}`，由根 pom 的编译输出/webapp 配置决定） |
| 部署方式 | 共享 Tomcat：`CATALINA_HOME={{CATALINA_HOME}}`，默认 `CATALINA_BASE` 同安装目录；部署描述符 `conf/Catalina/localhost/{{CONTEXT_NAME}}.xml` 的 `docBase` 指向当前项目 |
| HTTP 端口 / 上下文 | `{{TOMCAT_PORT}}` / `/{{CONTEXT_NAME}}`；README 生成时的 CATALINA_BASE 为 `{{CATALINA_BASE}}` |
| 就绪检查 | `GET http://127.0.0.1:{{TOMCAT_PORT}}/{{CONTEXT_NAME}}/login.do` 返回 HTTP 200 才算启动成功 |
| 访问地址 | `http://127.0.0.1:{{TOMCAT_PORT}}/{{CONTEXT_NAME}}/` |
| 首选 JDK | `{{JAVA_HOME_PREFERRED}}` |
| 运行期文件 | 项目侧 `logs/tomcat.pid`、`logs/catalina-start.out`、`logs/previous-{{CONTEXT_NAME}}.xml`；Tomcat 自身日志在 `<CATALINA_BASE>/logs/`（如 `catalina.out`、`localhost.<日期>.log`） |

## 2. 常用操作速查（我想做什么）

| 我想做什么 | 命令（在项目根目录下） | 会不会重新编译 |
|---|---|---|
| 刚改完 Java/JSP/JS 或 `src/` 下源配置；首次运行；要求「重新编译后启动」 | `bin/rebuild.sh` | **会**（停止共享 Tomcat → `mvn clean package` → 部署启动） |
| 直接改了运行时 webapp 里的配置（`<DOC_BASE>/WEB-INF/classes/...`）或改了 `bin/env.sh` 后让它生效；或只想重启 | `bin/restart.sh` | **不会**（停止 → 重新部署启动现有 webapp） |
| 已有编译好的 webapp，只是启动 | `bin/start.sh` | 不会 |
| 停止 | `bin/stop.sh` | 不会 |
| 检查是否已启动 / 就绪 | `bin/status.sh` | 不会，只读 |
| 看日志 | `bin/logs.sh 200`、`bin/logs.sh localhost`、`bin/logs.sh start`、`bin/logs.sh -f` | 不会 |

记忆：**改了源码/`src` 源配置 → `rebuild.sh`；只改运行时配置或 env.sh → `restart.sh`。**

## 3. 共享 Tomcat 的特别约定（必须知道）

- 多个 PB 2.x 老项目通常共用同一个 Tomcat。`status.sh` 不只看端口：它会找运行中 Tomcat 的 `-Dcatalina.base`，读该目录下 `conf/Catalina/localhost/{{CONTEXT_NAME}}.xml` 的 `docBase`，与当前项目 `{{DOC_BASE}}` 比对。
- `status.sh` 退出码 2 表示：共享 Tomcat 正在跑，但部署的是**其他项目**（或端口被其他 Tomcat/非 Tomcat 进程占用）；此时当前项目并未启动。
- 按约定，**`start.sh` 发现共享实例被其他旧项目占用时会自动停掉它，再把 docBase 切到当前项目并启动**；`stop.sh` 也会停掉共享实例（打印被停实例的 CATALINA_BASE 与原 docBase）。停止/切换会影响正在用该 Tomcat 的其他人或工程，AI 报告时要说明这一点。
- 端口被**非 Tomcat** 进程占用时，`start.sh` 返回 2 且不杀任何进程：看输出 PID/命令，由用户决定怎么处理。
- 被覆盖前的旧部署描述符会备份到 `logs/previous-{{CONTEXT_NAME}}.xml`。

## 4. 脚本清单与退出码

| 脚本 | 作用 |
|---|---|
| `env.sh` | 公共配置与探测函数；被其他脚本 source，不单独执行，是唯一按项目修改的配置 |
| `start.sh [--no-wait]` | 处理共享实例占用 → 写描述符指向当前项目 → `catalina.sh start` → 等就绪；已部署当前项目则幂等返回 |
| `stop.sh` | 停止使用当前 CATALINA_BASE 的 Tomcat 和监听 `TOMCAT_PORT` 的 Tomcat；SIGTERM → 超时 SIGKILL → 复查端口释放 |
| `restart.sh [--no-wait]` | **仅重启，不重新编译**：`stop.sh` → `start.sh`；让运行时配置/env.sh 变更生效 |
| `rebuild.sh [--no-wait]` | **重新编译后启动**：`stop.sh` → 项目根 `mvn <MVN_EXTRA_ARGS> -DskipTests clean package` → `start.sh`；编译失败不启动 |
| `status.sh` | 只读检查：实例 PID、CATALINA_HOME/BASE、当前 docBase、是否当前项目、端口、健康检查 |
| `logs.sh [catalina\|localhost\|start] [N\|-f]` | 看 `catalina.out` / 最新 `localhost.<日期>.log` / 最近一次 `catalina.sh start` 输出 |
| `README.md` | 本说明 |

| 脚本 | 0 | 1 | 2 | 3 |
|---|---|---|---|---|
| `status.sh` | 当前项目运行且就绪 | 未运行（实例与端口都空闲） | 共享实例正在跑其他项目 / 端口被其他 Tomcat 或非 Tomcat 进程占用（当前项目未启动） | 当前项目已部署但健康检查未过（启动中或异常） |
| `start.sh` / `restart.sh` / `rebuild.sh` | 成功且就绪（或 `--no-wait` 已拉起） | 失败/超时/编译失败/自动停旧失败 | 端口被非 Tomcat 进程占用，不自动停 | - |
| `stop.sh` | 已停止（含本来未运行且端口空闲） | 停不掉或端口未释放 | 未发现 Tomcat 且端口被非 Tomcat 进程占用（不处理） | - |

## 5. 典型流程

```bash
# 改完 Java/JSP/JS 或 src/ 下源配置后（会重新编译并部署到共享 Tomcat）
bin/rebuild.sh

# 只改了运行时 webapp 里的配置或 env.sh 后（不重新编译）
bin/restart.sh

# 启动 / 查看 / 停止
bin/start.sh
bin/status.sh          # echo $? 为 0 才算当前项目就绪；2 表示共享实例跑的是别的项目
bin/stop.sh

# 查看日志
bin/logs.sh 200        # catalina.out 最后 200 行
bin/logs.sh localhost  # 最新 localhost.<日期>.log（上下文部署失败看这里）
bin/logs.sh start      # catalina.sh start 的输出
bin/logs.sh -f         # 跟踪 catalina.out（Ctrl+C 退出）
```

- 老应用启动常需 30–90 秒；默认等待 120 秒，可 `START_WAIT_SECONDS=240 bin/start.sh`。AI 用 Bash 工具时把超时设到大于等待时间，或 `--no-wait` 后用 `status.sh` 复查。
- 编译失败（返回非 0）时应用处于停止状态；老项目多银行共用源码，若报无关银行编译错误，把 Maven 报错原样反馈用户，不要擅自改其他银行代码。

## 6. 改配置后要不要重新编译？（重点）

### 6.1 先分清两件事

- `src/` 是**源文件**（Java、JSP/JS 及 `trans.properties`、`*-context.xml`、`spring-views.properties` 等源配置）。根 pom 配置了 `<outputDirectory>` 把编译产物与资源直接写到 webapp 的 `WEB-INF/classes`（`DOC_BASE_REL` 决定是 `realware/` 还是 `target/realware/`）。改源文件后只有 `bin/rebuild.sh` 重新执行 Maven 才会重新生成/覆盖到运行时目录。
- `{{DOC_BASE}}/WEB-INF/classes/...` 是 Tomcat 直接读取的**运行时 exploded 目录**。Tomcat 模式下没有 Spring Boot 3.x 的 `config/` 外部覆盖目录，也**不会创建 `config/` 软链**；**临时本地改配置可以直接改运行时目录里的文件，然后 `bin/restart.sh`（不编译）**。但运行时改动不是源码，下一次 `rebuild.sh` 可能被覆盖/清空（尤其 `target/realware` 会被 `clean` 重建），要长期保留必须同步改回 `src/` 源文件再 `rebuild.sh`。

### 6.2 本项目配置在哪、怎么改

| 配置类别 | 源文件（长期修改，改完 `rebuild.sh`） | 运行时文件（Tomcat 实际读取，临时改这里） | 依据/备注 |
|---|---|---|---|
| 数据库连接、数据源、事务、Spring 容器配置 | `src/public-context.xml`（或项目实际的 `*-context.xml` / `app-context.xml`）等 | `<DOC_BASE>/WEB-INF/classes/public-context.xml` 等同名文件 | 由根 pom `<resources><directory>${basedir}/src</directory>` 复制到输出目录；数据库示例取自贵州项目实例，其他项目按实际核实 |
| 银行接口/核心通讯配置 `trans.properties` | `src/trans.properties`（若存在） | `<DOC_BASE>/WEB-INF/classes/trans.properties` | 同上 |
| 各银行/地区业务参数 `.properties`（如 `guizhou.properties`、`custom.properties`、`pb.properties` 等） | `src/<同名文件>` | `<DOC_BASE>/WEB-INF/classes/<同名文件>` | 以项目实际文件为准 |
| 页面路由/视图、日志等 `spring-views.properties`、`log4j.properties`、`*-context.xml` | `src/<同名文件>` | `<DOC_BASE>/WEB-INF/classes/<同名文件>` | 同上 |
| Java 类、JSP、JS、图片等 | `src/`、`{{DOC_BASE_REL}}/` 中的 web 资源 | `<DOC_BASE>/WEB-INF/classes`、JSP/JS 等 | 必须 `rebuild.sh`；不要手改编译后的 `.class` |

> 生成时请按本项目实际核实并改成真实文件名：先看根 pom 的 `<outputDirectory>`、`<webappDirectory>`、`<warSourceDirectory>`，再看 `src/` 顶层与 `<DOC_BASE>/WEB-INF/classes/` 实际文件。

### 6.3 临时本地改配置：直接改运行时文件（不重新编译）

以 `realware` 为运行时目录的项目为例（若 `DOC_BASE_REL=target/realware`，下面路径换成 `target/realware/...`）：

```bash
# 1) 先备份要改的运行时文件（放 logs/ 或 /tmp，别提交）
mkdir -p logs/config-backup
cp realware/WEB-INF/classes/trans.properties logs/config-backup/trans.properties.bak

# 2) 编辑 Tomcat 实际读取的运行时文件
vim realware/WEB-INF/classes/trans.properties
# 数据库示例：vim realware/WEB-INF/classes/public-context.xml

# 3) 重启让配置重新加载（不重新编译）
bin/restart.sh
bin/status.sh        # 退出码 0 才算就绪

# 4) 还原：恢复备份文件后再重启
cp logs/config-backup/trans.properties.bak realware/WEB-INF/classes/trans.properties
bin/restart.sh
```

必须知道的限制：

1. **运行时改动是临时的**：`rebuild.sh` 执行 `mvn ... clean package` 会由 Maven 根据 `src/` 重新编译/复制资源。`DOC_BASE_REL=realware` 的项目（如贵州）资源会从 `src/` 再复制回来覆盖你的改动；`DOC_BASE_REL=target/realware` 的项目（如海南）`clean` 会清掉整个 `target/realware` 再重建，运行时改动直接丢失。要长期生效请改 `src/` 源文件再 `rebuild.sh`，或把运行时改动同步回 `src/`。
2. **改完必须重启 Tomcat**：Spring 容器/XML 配置、静态 `Properties` 都在启动时加载，没有热加载；`bin/restart.sh` 会按共享约定停掉实例并重新部署当前项目。
3. **只影响当前机器，不是交付物**：不要把运行时临时改动当作正式修改；交付走源文件编译。
4. **Tomcat 模式不使用 3.x 的 `<模块>/config/` 外部覆盖标准**；老项目不要套用 Spring Boot 外部目录规则。
5. 运行时文件若为空/不存在，说明项目尚未编译成功或 `DOC_BASE_REL` 配置不对，先 `bin/rebuild.sh` 并检查 `env.sh`。
6. 数据库配置多为 XML（如 `public-context.xml` 里 `dataSource` bean 的 url/username/password/driver），改连接时保持 XML 结构合法；不要把真实密码写入本文档或提交。

### 6.4 长期生效配置：改 `src/` 源文件再重新编译

```bash
# 在项目根目录下
vim src/public-context.xml          # 数据库连接（或项目实际的 *-context.xml）
vim src/trans.properties            # 银行接口配置
vim src/guizhou.properties          # 银行业务参数（按实际文件名）
bin/rebuild.sh                      # stop → mvn clean package → 部署启动；源文件被编译/复制进 DOC_BASE
```

### 6.5 一张表决定

| 你改了什么 | 要重新编译吗 | 该执行的命令 |
|---|---|---|
| Java / JSP / JS / 静态资源 | 要 | `bin/rebuild.sh` |
| `src/` 下 `*.properties`（trans、银行参数等）、`*-context.xml`（含数据库）、`spring-views.properties` | 要 | `bin/rebuild.sh` |
| 直接改 `<DOC_BASE>/WEB-INF/classes/*` 运行时副本 | **不要**（临时，重启加载） | `bin/restart.sh` |
| `bin/env.sh` 中 Tomcat 版本/端口/JVM/JDK/Maven 参数 | **不要**（环境参数；端口要同时与 server.xml 一致） | `bin/restart.sh`（Maven 参数下次 `rebuild.sh` 生效） |
| 想还原运行时临时改动 | **不要** | 恢复备份/重新 `bin/rebuild.sh` 后重启 |

## 7. 怎么改 `bin/env.sh`（不需要重新编译）

| 变量 | 作用 | 修改后怎么生效 |
|---|---|---|
| `PROJECT_NAME` | 状态/日志显示名 | 下次脚本调用 |
| `CONTEXT_NAME` | 上下文名、描述符文件名、URL 前缀（默认 `realware`） | `restart.sh`；确认 Tomcat/项目的 context path 一致 |
| `DOC_BASE_REL` | webapp 根目录（相对项目根，如 `realware` 或 `target/realware`） | `rebuild.sh`/`restart.sh` 前确认目录存在 |
| `CATALINA_HOME_PREFERRED` | 外部 Tomcat 安装目录（按项目要求的大版本） | `restart.sh`；换 Tomcat 大版本要确认兼容 |
| `TOMCAT_PORT` | 健康检查与占用判定端口，必须与 `<CATALINA_BASE>/conf/server.xml` 一致 | `restart.sh`；改端口要改 server.xml 并同步此值 |
| `HEALTH_PATH` / `HEALTH_OK_CODES` | 就绪探针路径与允许 HTTP 码 | `restart.sh` 或下次 `start.sh` |
| `JAVA_HOME_PREFERRED` | Tomcat 与 Maven 使用的 JDK | `restart.sh`；编译也使用同一 JDK |
| `TOMCAT_JAVA_OPTS` | Tomcat JVM 参数（内存、编码、时区） | `restart.sh` |
| `START_WAIT_SECONDS` / `STOP_WAIT_SECONDS` | 等待就绪/停机秒数 | 下次 `start.sh`/`stop.sh` |
| `MVN_EXTRA_ARGS` | Maven 额外参数，默认 `-o` | 下次 `rebuild.sh` |

注意：`env.sh` 只管脚本运行参数；数据库、trans 等业务配置不要写进 env.sh，按第 6 节修改。

## 8. 常见问题

| 现象 | 处理 |
|---|---|
| `status.sh` 退出码 2，输出 docBase 是其他路径 | 共享 Tomcat 正在跑别的旧项目；`bin/start.sh` 会自动停旧启新，或先 `bin/stop.sh` |
| `start.sh` 退出码 2 | 端口被非 Tomcat 进程占用；按输出 PID/命令反馈用户，不自动杀 |
| 启动超时，日志 `ClassNotFoundException` / 页面 404 | 确认 `DOC_BASE_REL` 与 pom 输出目录一致、已 `rebuild.sh` 且编译成功；看 `bin/logs.sh localhost` |
| 启动失败提示数据库/Redis 连不上 | 是外部依赖或配置问题，看日志定位；临时改运行时配置后 `restart.sh`，长期改 `src/` 后 `rebuild.sh` |
| 改了 `src/` 配置不生效 / 重启后变回旧值 | 没有 `rebuild.sh`；或运行时曾手动改过被旧值覆盖；改源文件并 `rebuild.sh` |
| 改了运行时配置不生效 | 文件路径不对（不是 `<DOC_BASE>/WEB-INF/classes`）、未重启、XML 写坏、或 `DOC_BASE_REL` 与 pom 不一致 |
| 改了代码不生效 | 改完必须 `bin/rebuild.sh`；只 `start.sh` 启动的是已有 webapp |
