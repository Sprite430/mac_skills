# Tomcat 模式（3.0 以前，外部/共享 Tomcat）

## 1. 共享实例模型（为什么不能只看端口）

PB 2.x 老项目是单模块 Maven war：源码直接编译进 webapp 的 `WEB-INF/classes`，由外部 Tomcat 部署 exploded 目录。

- 本机 Tomcat 安装：`/Users/zhangchengke/env/tomcat/apache-tomcat-6.0.9`、`apache-tomcat-7.0.99`、`apache-tomcat-8.5.99`、`apache-tomcat-9.0.99`，HTTP 端口均在各自 `conf/server.xml` 的 `<Connector port="8080" ...>`。
- 老项目**共用同一个 Tomcat 安装目录作为 CATALINA_BASE**。部署方式是在 `<CATALINA_BASE>/conf/Catalina/localhost/realware.xml` 写 Context 描述符，`docBase` 指向某个项目的 webapp 目录。实测：
  ```xml
  <!-- apache-tomcat-7.0.99/conf/Catalina/localhost/realware.xml -->
  <Context path="/realware"
           docBase="/Users/zhangchengke/Documents/ZKJN/code/svn/pbclient_BankCustom/trunk/XinJiang/XinJiang/realware"
           reloadable="false" debug="0" privileged="true" />
  ```
- 同一个 Tomcat、同一个 `/realware` 上下文同一时刻只能服务一个 `docBase`。所以「端口 8080 有 Tomcat 在跑」不代表当前项目已启动：**必须读运行中 Tomcat 的 `-Dcatalina.base`，再看该目录下 `realware.xml` 的 `docBase` 规范化后是否等于当前项目的 `DOC_BASE`**。
- 本机也可能同时存在别的 Tomcat 实例（例如 IDEA 启动的 Tomcat，`catalina.base` 在 `~/Library/Caches/JetBrains/...` 或 `/tmp/...`）。模板通过 `ps` 中 `org.apache.catalina.startup.Bootstrap` + `-Dcatalina.base=` 识别真实实例，通过 `lsof` 找端口占用者，不写死路径。

## 2. 交互规则（用户已确认）

| 启动前状态 | start.sh 行为 |
|---|---|
| 共享 Tomcat 正在运行且 `docBase` == 当前项目 `DOC_BASE` | 幂等：同步 PID 文件，提示已在运行，返回 0 |
| 共享 Tomcat 正在运行但部署的是其他项目 | 打印当前 docBase（占用者）与当前项目 docBase → 调 `stop.sh` 自动停止该实例 → 写描述符指向当前项目 → `catalina.sh start` → 等就绪 |
| 本 `CATALINA_BASE` 无进程，但端口被另一个 `CATALINA_BASE` 的 Tomcat 占用（如 IDEA 启动） | 若其 `docBase` == 当前项目：视为已启动返回 0；否则自动停止该 Tomcat 再部署启动当前项目 |
| 端口被**非 Tomcat** 进程占用 | 不杀任何进程；打印占用 PID/命令行；返回 **2**，由 AI 报告用户决定 |
| 共享实例和端口都空闲 | 直接写描述符 → 启动 → 等就绪 |

`stop.sh` 直接调用时：停止使用当前 `CATALINA_BASE` 的 Tomcat 和监听 `TOMCAT_PORT` 的 Tomcat（含其他项目/外部入口的实例，并打印其 docBase 提示）；不停止非 Tomcat 进程（返回 2 或 1）。

## 3. env.sh 填空表（生成脚本时必改）

模板：`templates/tomcat/bin/`。只改 `env.sh` 的「必改：项目相关」，替换 `__PROJECT__`。

| 变量 | 含义 | 从哪里取 / 真实样例 |
|---|---|---|
| `PROJECT_NAME` | 项目显示名 | 目录名，如 `GuiZhou_Server_Unity`、`XinJiang` |
| `CONTEXT_NAME` | 描述符文件名与 URL 前缀 | 老项目统一 `/realware`；看 `.idea/workspace.xml` 的 `CONTEXT_PATH` 值或 `realware/WEB-INF/web.xml` |
| `DOC_BASE_REL` | webapp 根目录（相对项目根） | 读根 pom：`<outputDirectory>` 以 `realware/WEB-INF/classes` 结尾且 `<webappDirectory>`/`<warSourceDirectory>` 为 `${basedir}/realware` → `realware`（贵州）；`<outputDirectory>` 为 `${basedir}/target/realware/WEB-INF/classes`、`<webappDirectory>` 为 `${basedir}/target/realware` → `target/realware`（海南）。确认目录内有 `WEB-INF/web.xml` |
| `CATALINA_HOME_PREFERRED` | 所用 Tomcat 安装目录 | 优先对照项目 `.idea/workspace.xml` 中 `TomcatRunConfigurationFactory` 的 `APPLICATION_SERVER_NAME`（如 `Tomcat 7.0.99`）→ `/Users/zhangchengke/env/tomcat/apache-tomcat-7.0.99`。项目要求其他大版本（如 JDK1.6 的江苏中行说明用 Tomcat 6）且本机有对应目录时改用对应目录，并告知用户 |
| `TOMCAT_PORT` | HTTP 端口 | 读 `$CATALINA_HOME/conf/server.xml` 中 `<Connector port="..." protocol="HTTP/1.1">`（或按 `CATALINA_BASE/conf/server.xml`），默认 8080 |
| `HEALTH_PATH` / `HEALTH_OK_CODES` | 就绪探针 | 默认 `/login.do` 期望 `200`（实际请求 `http://127.0.0.1:${TOMCAT_PORT}/realware/login.do`）；若该项目登录入口不同按实际改 |
| `JAVA_HOME_PREFERRED` | Tomcat 与 Maven 使用的 JDK | 看 pom `maven.compiler.source/target`（老项目多为 1.6/1.7/1.8）与 `.idea` 的 `ALTERNATIVE_JRE_PATH`；本机 `/Library/Java/JavaVirtualMachines/` 下有 `1.6.0.jdk`、`jdk-1.8.jdk`、`openjdk-17.jdk`，一般填 `jdk-1.8.jdk/Contents/Home`；只有明确需要 1.6 时才填 1.6 |
| `TOMCAT_JAVA_OPTS` | JVM 参数（作为 JAVA_OPTS 传给 catalina.sh） | 默认 `-Xms512m -Xmx2048m -Dfile.encoding=UTF-8 -Duser.timezone=Asia/Shanghai`，内存不足可调 |
| `MVN_EXTRA_ARGS` | Maven 额外参数 | 默认 `-o` 离线；内网可达需更新时 `MVN_EXTRA_ARGS="-U" bin/rebuild.sh` |

`CATALINA_BASE` 默认等于 `CATALINA_HOME`（共享安装目录本身），一般不用改；需要隔离演练时才用同名环境变量覆盖。

## 4. 脚本行为细则

### start.sh
1. 校验 `CATALINA_HOME/bin/catalina.sh` 存在、`DOC_BASE` 目录存在。
2. 按第 2 节处理运行态冲突。
3. 备份旧描述符到 `<项目>/logs/previous-realware.xml`，写入新 `realware.xml`：
   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <Context path="/realware" docBase="<DOC_BASE>" reloadable="false" debug="0" privileged="true" />
   ```
4. 导出 `CATALINA_HOME/CATALINA_BASE/CATALINA_PID/JAVA_HOME/JAVA_OPTS`，执行 `catalina.sh start`（输出到 `<项目>/logs/catalina-start.out`；退出码非 0 即失败）。
5. 轮询 `http://127.0.0.1:<TOMCAT_PORT>/realware/login.do` 返回 200 才算成功；期间 Tomcat 进程消失 → 打印 `catalina.out` 末尾并删除 PID 文件返回 1；超时返回 1（进程可能还在启动，用 `status.sh` 复查或调大 `START_WAIT_SECONDS`）。

### stop.sh
按 PID 发 SIGTERM（Tomcat shutdown hook 优雅关闭），等 `STOP_WAIT_SECONDS`（默认 30s），仍在则 SIGKILL；删除 `logs/tomcat.pid`；最后 `lsof` 复查端口释放，未释放返回 1。

### status.sh
退出码见 SKILL.md；Tomcat 模式下还会打印 `CATALINA_HOME/CATALINA_BASE`、运行实例的 `docBase`、是否当前项目、`logs/previous-realware.xml` 备份位置。共享实例被别的项目占用时退出码 2，并提示可直接 `start.sh` 自动切换。

### restart.sh（仅重启，不重新编译）
`stop.sh` → 停 1 秒 → `start.sh [--no-wait]`；不执行 Maven、不改 `DOC_BASE` 文件。用于让运行时 webapp 配置修改或 `env.sh` 参数生效、单纯重新部署启动当前项目。按共享约定 `stop.sh` 会停掉共享 Tomcat 当前实例（即使当前跑的是其他旧项目），随后 `start.sh` 部署启动当前项目并打印原 docBase。只接受 `--no-wait`；退出码同 stop/start。修改 `src/` 源配置/代码仍必须 `rebuild.sh`。

### rebuild.sh（重新编译后启动）
1. `stop.sh`（共享 Tomcat 先停）。
2. 项目根 `mvn <MVN_EXTRA_ARGS> -DskipTests clean package`，`JAVA_HOME` 固定为解析出的 JDK。
3. 校验 `DOC_BASE` 存在。
4. `start.sh`（写描述符、部署、等就绪）。

老项目编译输出位置由 pom 决定：贵州 `GuiZhou_Server_Unity` 输出到 `realware/WEB-INF/classes`，`mvn clean` 只清 `target/` 不会删 `realware/`；海南 `HaiNan_Server_Maven` 输出到 `target/realware/WEB-INF/classes`，每次构建重建该目录。无需手工拷贝 class/JSP。

编译失败：立即返回非 0，应用保持停止状态；老项目多银行源码共用，常见无关银行编译错误——如实把 Maven 报错反馈用户，**不要擅自改其他银行业务代码**来让编译过。

### logs.sh
- `logs.sh [N|-f]` → `<CATALINA_BASE>/logs/catalina.out`（Tomcat 主日志）。
- `logs.sh localhost [N|-f]` → 最新的 `<CATALINA_BASE>/logs/localhost.<日期>.log`（上下文部署失败看这里）。
- `logs.sh start` → `<项目>/logs/catalina-start.out`（catalina.sh 本身报错）。

## 5. 常见问题定位

| 现象 | 排查 |
|---|---|
| `status.sh` 退出码 2，提示 docBase 是其他路径 | 共享 Tomcat 正跑别的旧项目；`bin/start.sh` 会自动停旧启新；或先 `bin/stop.sh` |
| `start.sh` 退出码 2 | 端口被非 Tomcat 进程占用，按输出 PID/命令反馈用户，不自动杀 |
| 启动超时，日志有 `ClassNotFoundException` / 页面 404 | 确认 `DOC_BASE_REL` 与 pom 输出目录一致、已执行 `rebuild.sh` 且编译成功；看 `localhost.<日期>.log` 的应用启动异常 |
| 启动失败，日志提示数据库/Redis 连不上 | 属于运行依赖环境问题，报告用户；不要改业务配置或数据源 |
| 改了代码不生效 | 改完必须 `bin/rebuild.sh`；只 `start.sh` 启动的是已有编译产物 |
| 启动较慢 | 老应用常需 30–90s；可 `START_WAIT_SECONDS=240 bin/start.sh` |

## 6. 配置修改速览（详见 `references/config-change-guide.md`）

- Tomcat 直接读 exploded `<DOC_BASE>/WEB-INF/classes`（贵州 `realware/WEB-INF/classes`，海南 `target/realware/WEB-INF/classes`）。老项目源配置在 `src/` 顶层：`*.properties`（`trans.properties`、银行参数等）、`*-context.xml`（数据库如贵州 `src/public-context.xml`）、`spring-views.properties` 等，构建时从 `src/` 复制到输出目录。
- **临时本地改（不重编译）**：备份后直接编辑 `<DOC_BASE>/WEB-INF/classes/<同名文件>` → `bin/restart.sh` → `status.sh` 为 0。Tomcat 模式没有 Spring Boot 3.x 的 `<模块>/config/` 外部覆盖标准，也不创建 `config/` 软链。运行时手改不是源码：下次 `rebuild.sh` 会被 `src/` 覆盖；`DOC_BASE_REL=target/realware` 的项目 `clean` 会重建该目录，手改直接丢失。
- **长期生效**：编辑 `src/<同名文件>` → `bin/rebuild.sh`（stop → `mvn clean package` → start）。改完必须重启，Spring XML/容器/静态 Properties 无热加载。
- `bin/env.sh` 的 Tomcat/JVM/端口参数改动不用编译，`restart.sh` 生效；端口须与 `<CATALINA_BASE>/conf/server.xml` 一致。
- 生成 `<项目>/bin/README.md` 时按项目实际填表（模板中贵州/海南举例仅作参考），见 `references/config-change-guide.md` 第 5 节。
