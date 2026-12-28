# Spring Boot 模式（3.0 及以后，银行模块）

## 1. 形态

PB 3.x 项目为 Maven 多模块：根 pom 继承 `spring-boot-starter-parent`，`common` 等公共定制为 jar，每个银行一个独立可运行的 Spring Boot 模块（war 或 jar，经 `spring-boot-maven-plugin` repackage 成可执行包）。本地直接用 `java -jar <产物>` 启动，内嵌 Tomcat 以 `provided`/`lib-provided` 方式提供，无需外部容器。

- **执行单元 = 本次要测试的银行模块**，脚本放 `<项目根>/<银行模块>/bin/`；只给被测模块生成。
- 标准启动：`java -jar <模块>/target/<产物>`，工作目录固定为模块目录（保证应用相对路径日志如 `logs/realware/info.log` 落在模块下）。
- 就绪判定：`GET http://127.0.0.1:<APP_PORT>/<CONTEXT_PATH><HEALTH_PATH>`（默认 `/realware/login.do`）返回 200。端口监听不等于就绪。
- 模板目录含 7 个脚本 + `README.md` 使用说明模板；生成时 README 必须落盘并填入项目实际配置信息与实际 `config/` 软链清单（见 `references/config-change-guide.md` 第 5 节）。
- **首次初始化默认创建 `<模块>/config/` 软链**：指向源文件 `application.yml` 及经 `PropertiesHander` 读取的 `.properties`（模块自身优先，common 公共配置如 trans/ruleclear 按需），详见 5.2 与第 6 节。

## 2. env.sh 填空表（生成脚本时必改）

模板：`templates/springboot/bin/`。只改 `env.sh` 的「必改：项目相关」，替换 `__MODULE__`。

| 变量 | 含义 | 从哪里取 / 真实样例 |
|---|---|---|
| `APP_NAME` | 显示名/日志文件名 | 模块目录名，如 `ganzhou`、`abc`、`yunnanxyb` |
| `MODULE_NAME` | `mvn -pl` 的模块名 | 根 pom `<module>` 列表里的名字，一般等于目录名；`-am` 会连同依赖的 `common` 一起构建 |
| `APP_FILE_REL` | 可执行产物（相对模块目录） | 读模块 pom 的 `<packaging>`、`<finalName>`、`spring-boot-maven-plugin`。固定名：江西 `ganzhou` → `target/realware.war`（`finalName=realware`，war）；动态名（`<finalName>${project.artifactId}-${project.version}-${build.time}</finalName>`，见吉林 `abc`、云南 `yunnanxyb`）→ 写通配符，如 `target/abc-*-*.war` 或 `target/yunnanxyb-*-*.war`，脚本按修改时间取最新匹配并排除 `*.original`。**不得编造文件名**，按实际 pom/构建产物填写 |
| `APP_PORT` | 应用 HTTP 端口 | 模块 `src/main/resources/application.yml`（或 `bootstrap.yml`/`application-*.properties`）的 `server.port`，或启动类/配置类。样例：江西 `ganzhou` 9090；吉林 `boc`/`rcb` 9090（不可同时启）、`cib` 9092、`abc` 9004；云南 `yunnanxyb` 9085 |
| `CONTEXT_PATH` | 上下文路径 | 同上 `server.servlet.context-path`（2.x 是 `server.context-path`）；PB 默认 `realware` |
| `HEALTH_PATH` / `HEALTH_OK_CODES` | 就绪探针 | 默认 `/login.do`、`200`；若不同模块登录入口/返回码不同按实际改（可写多个允许码如 `"200 302"`） |
| `JAVA_HOME_PREFERRED` | 运行与 Maven 的 JDK | 看根 pom 的 `java.version`/`maven.compiler.source`（PB 3.x 一般 JDK 8）。本机 `/usr/libexec/java_home` 默认可能是 17，必须显式填 `/Library/Java/JavaVirtualMachines/jdk-1.8.jdk/Contents/Home`；项目要求 17 时才填 openjdk-17 |
| `JAVA_OPTS` | JVM 参数 | 默认 `-Xms1g -Xmx3g -XX:ReservedCodeCacheSize=512m -Duser.timezone=Asia/Shanghai -Dfile.encoding=UTF-8`（大 classpath 需要较大 CodeCache）；机器内存紧张可调小 |
| `APP_LOG_REL` | 应用自身日志（`logs.sh app`） | 默认 `logs/realware/info.log`（PB 应用相对模块目录生成）；不同项目先确认再改 |
| `MVN_EXTRA_ARGS` | Maven 额外参数 | 默认 `-o`（离线，内网 Nexus 常不可达而本地仓库齐全）；需联网/更新快照：`MVN_EXTRA_ARGS="-U" bin/rebuild.sh` |
| `START_WAIT_SECONDS` / `STOP_WAIT_SECONDS` | 就绪/停机等待 | 默认 120 / 30；PB 应用启动常需 1–2 分钟，不够可传环境变量调大 |

## 3. 脚本行为细则

### start.sh
1. `app_pids`：在 `ps` 中匹配命令行含 `-jar <模块目录>/...` 且可执行文件是 java 的进程 → 已运行则写 PID 文件、提示、返回 0（幂等）。
2. 产物不存在（`APP_FILE` 为空或 `target` 下无匹配）→ 提示先 `rebuild.sh`，返回 1。
3. 本模块进程不存在但 `lsof` 显示 `APP_PORT` 被监听 → 打印占用 PID/命令，返回 2，**不自动停止**（可能是同项目另一银行模块，或残留进程）。
4. `cd <模块目录>`；截断 `logs/<APP_NAME>.out`；`nohup <JAVA_BIN> $JAVA_OPTS -jar <APP_FILE> >> out 2>&1 &`；PID 写 `logs/<APP_NAME>.pid`。
5. 轮询健康检查直到返回允许码：进程提前退出 → 打印 `out` 末尾 30 行并返回 1；超时 → 打印最后 HTTP 码与日志路径返回 1（进程保留，可用 `status.sh` 复查）；成功打印 PID、耗时、访问地址返回 0。`--no-wait` 则拉起后立即返回 0。

### stop.sh
只找本模块 java 进程（同一匹配规则），SIGTERM 优雅停机等 `STOP_WAIT_SECONDS`，超时 SIGKILL；清 PID 文件；复查 `APP_PORT`：仍被监听返回 1；本模块本来就不在运行且端口空闲返回 0；本模块不在但端口被别人占返回 2（不处理）。

### status.sh
只读。退出码：0 运行且健康检查通过；1 未运行且端口空闲；2 本模块未运行但端口被其他进程占用（打印占用者命令，便于判断是否为兄弟银行模块）；3 本模块进程在但健康检查未通过（启动中或异常，打印日志路径）。运行中会输出 PID、启动时间、完整命令、端口监听 PID、产物大小、日志与访问地址。

### restart.sh（仅重启，不重新编译）
`stop.sh` → 停 1 秒 → `start.sh [--no-wait]`；不执行 Maven、不改产物。用于 `<模块>/config/` 外部覆盖或 `bin/env.sh` 改动生效、单纯重新拉起。`stop.sh` 失败（如端口被其他模块占）中止并返回非 0；子脚本的退出码原样返回。只接受 `--no-wait`，其他参数报用法错误。改了 `src/main/resources` 源配置/Java/JSP/JS 仍必须 `rebuild.sh`，`restart.sh` 不会让源文件改动生效。

### rebuild.sh（重新编译后启动）
1. 解析 `--no-wait`（只影响启动等待）；拒绝未知参数。
2. 预检 `mvn` 与项目根 `pom.xml`。
3. `stop.sh`；失败（包括端口被其他模块占用返回 2）则中止——**不替别的模块做决定**。
4. `cd 项目根`；`export JAVA_HOME=<解析出的 JDK>`；执行
   `mvn <MVN_EXTRA_ARGS> -DskipTests -pl <MODULE_NAME> -am clean package`
   `-am` 一并构建 `common` 等依赖；不能用 `-am` 之外遗漏 common 的方式只打单模块，否则新 common 不生效。
5. 非 0 → 报错返回，应用处于停止状态（旧进程已停，不会拿旧实例冒充新包）。
6. 重新解析产物（动态名取最新）并校验存在。
7. `start.sh [--no-wait]`。

### logs.sh
`logs.sh [N|-f]` 看 `logs/<APP_NAME>.out`（标准输出/启动报错）；`logs.sh app [N|-f]` 看应用 logback 日志（默认 `logs/realware/info.log`）。

## 4. 真实项目样例（env.sh 取值）

| 项目 / 模块 | 版本 | 产物 | 端口/上下文 | 备注 |
|---|---|---|---|---|
| 江西 `JiangXiApplication/ganzhou` | 3.5.0 | `ganzhou/target/realware.war`（可执行 war，finalName=realware） | 9090 / realware | 登录页 `/realware/login.do` 返回 200 视为就绪；信创形态，现场 TongWeb 直接用该 war |
| 吉林 `JilinApplication/abc`（及 boc/rcb/cib） | 3.4.12 | `target/${artifactId}-${version}-${build.time}.war` 动态名 | 各模块端口见各自 application.yml（abc 9004、cib 9092、boc/rcb 9090） | 用 `target/abc-*-*.war` 通配；不同银行模块端口可能冲突，按模块独立脚本 |
| 贵州 `guizhouapplication/<模块>` | 3.4.12 | 模块 pom 决定（动态名需通配） | 读模块配置 | 仅对激活的银行模块生成 |
| 云南 `yunnanapplication/yunnanxyb` | 3.5.0 | 动态名 `target/yunnanxyb-*-*.war` | 9085 / realware | 见下节特例 |

## 5. 特例与降级

- **动态 finalName**：模板 `APP_FILE_REL` 支持 `*`/`?` 通配，取 `mtime` 最新且排除 `*.original`。`rebuild.sh` 构建后会重新解析再校验；`start/status/stop` 识别进程以 `-jar <模块目录>/` 为锚点，不依赖具体文件名。
- **离线无法走 Maven、只能用 javac + 解压类库拼接 classpath 的项目**（如历史上云南 `yunnanxyb/docs/local-run/rebuild-local.sh` 的临时做法）：属于例外。优先尝试正常 `mvn -o -pl <模块> -am -DskipTests clean package`；确实因内网 Nexus 离线缺依赖而失败时，如实报告用户并与其确认是否采用离线 javac 方案。若采用，仍保持 `<模块>/bin/` 标准 7 个脚本 + `README.md` 的文件名、退出码与用法约定，把编译命令、classpath、运行目录的差异收敛在 `env.sh`/`rebuild.sh` 中并注明原因；不要把 `/tmp` 写死路径、个人目录临时产物当成通用规范扩散到其他项目。
- **非 Maven/纯前端等**：不适用本规范。
- 外部依赖（Oracle、Redis、网关、监控服务等）未就绪会导致启动失败/超时：以日志为准报告，不修改项目数据源配置去绕过。

## 6. 配置修改速览（详见 `references/config-change-guide.md`）

- **推荐：首次初始化默认创建 `<模块>/config/` 软链指向源文件**：`application.yml`、模块经 `PropertiesHander` 读取的 `.properties`（如赣州 `ganzhou.properties`、`hhtb.properties`），以及模块使用且自身无同名的 common 公共配置（赣州 `trans.properties`、`ruleclear.properties`）。建链前用 grep 确认读取方式；已有同名普通文件或软链不覆盖并报告；不修改配置值。
  - 模块资源：`ln -s ../src/main/resources/<文件> <模块>/config/<同名>`；公共 common 资源：`ln -s ../../common/src/main/resources/<文件> <模块>/config/<同名>`（相对 `config/` 解析）。
  - 之后直接改源文件 → `bin/restart.sh` → `bin/status.sh` 为 0，本地读取源文件新值，**不重编译**；但 war 未更新，提交/交付/脱离软链前必须 `rebuild.sh`。
  - 软链只让本地生效；悬空软链会静默回退包内；`config/` 仅本地、不提交、不交付。
- **备选：完整副本或项目外文件软链**：完整同名文件放 `<模块>/config/` → `restart.sh`；整份替代不合并，`config/application.yml` 保留 `jasypt.encryptor.*` 等原有段；不改源文件的临时覆盖用这个。`rebuild.sh` 不删 `config/`；删掉副本/软链再 `restart.sh` 恢复包内默认。
- **启动参数边界**：`--spring.config.additional-location` / `-Dspring.config.additional-location` 只作用于 Spring Boot Environment（`application*.yml`），对 `PropertiesHander` 的 `.properties` 无效，PB jasypt 读取也不跟它；标准脚本不透传应用参数。多个文件一起改用 `config/` 软链。
- **不保证认 `config/` 的**：`@PropertySource("classpath:...")`、`getResourceAsStream`、`ResourceBundle`、`logback-spring.xml` 等直接读 classpath 的配置不自动建链，仍按改源/改实际文件后 `rebuild.sh` 处理。
- 改 `server.port`/上下文要同步 `bin/env.sh` 的 `APP_PORT`/`CONTEXT_PATH`，否则健康检查失败。
- 生成 README 时必须按项目实际核实配置表与已创建软链清单，不照抄赣州/模板示例；AI 默认只建软链，不修改业务配置值，不主动新建含真实数据库/密码的副本。
