# 配置修改指南（改完要不要重新编译）

本文件是 SKILL.md 第 6 节的展开，供 AI 回答用户「改配置要不要重新编译、怎么改、公共配置怎么处理」以及生成 `bin/README.md` 时使用。所有结论来自 PB 产品化源码与真实项目核实；生成项目 README 时仍要以本项目实际的 pom、资源文件和读取代码为准。

## 1. 一句话原则

- **改 `src/`（Java、JSP/JS、`src/main/resources` 源配置、common 源配置、pom）→ 必须 `bin/rebuild.sh`**：源文件不会自动进入已编译的 war/webapp。
- **Spring Boot 3.x 只改本地外部覆盖 `<模块>/config/`，或只改 `bin/env.sh`、想重启现有产物 → `bin/restart.sh`（或 stop 后 start），不重新编译。**
- **Tomcat 2.x 只改运行时 `<DOC_BASE>/WEB-INF/classes/` 下的配置副本 → `bin/restart.sh`，不重新编译；但这是临时改动，下次 rebuild 会被覆盖，长期生效改 `src/` 再 rebuild。**
- 改完配置都要**重启进程**才生效（无热加载）；`status.sh` 退出码 0 才算成功。

## 2. Spring Boot 模式（PB 3.x）

### 2.1 加载机制（已核实）

1. 脚本 `start.sh` 先 `cd "${APP_HOME}"`（模块目录）再 `java -jar`，所以 JVM `user.dir` = `<项目根>/<银行模块>`。
2. **Spring Boot 2.7.x 默认外部化配置**：启动时除包内 `classpath:/application.yml`（可执行 war 内即 `WEB-INF/classes/application.yml`）外，还按优先级读取 `file:./config/application.yml`、`file:./application.yml` 等外部文件；同名属性外部覆盖包内，未覆盖的键仍来自包内。因此 `<模块>/config/application.yml` 是 Spring Boot 原生支持的本地覆盖入口，无需改代码/启动参数。
3. **PB `PropertiesHander.getProByClassPath(fileName)` 也优先读外部文件**：PB `pb-3.2.2.32`、`pb-3.3.4`、`pb-3.4.12`、`pb-3.5.0` 产品化源码中 `DEFAULT_SEARCH_LOCATIONS = {"file:/config/", "file:/", "/config/", "/"}`；`file:` 路径把 `file:` 替换为 `System.getProperty("user.dir")`，即依次查找：
   - `<模块>/config/<fileName>`（最高）
   - `<模块>/<fileName>`
   - classpath `/config/<fileName>`
   - classpath `/<fileName>`（最终打到产物里的文件）
   
   第一个存在的文件即被使用；**外部文件存在时整份以它为准，不与包内文件合并**。`trans.properties`、`ganzhou.properties`（经 grep 确认的调用）等都走这个工具类；产品代码里的 `Context`、`PlatformUtils`、`FtpClientUtil` 等也用它读 `trans.properties`。
4. **`application.yml` 的特殊点**：PB 3.5.0 `PropertiesHander.initSm4Config()` 用同一个 `openConfigStream("application.yml")` 读取 `jasypt.encryptor.password / vector` 来解密 `ENC(...)` 值；若放了外部 `config/application.yml`，它读的是外部这份，所以外部副本必须保留 `jasypt.encryptor` 等原有段，推荐**完整复制原文件后只改目标键**。
5. **读取时机/缓存**：很多类用 `static Properties = getProByClassPath(...)` 或单例 `Context` 在启动/类加载时读一次；`getProByClassPath` 本身不做热更新。改外部文件后必须重启应用进程：`bin/restart.sh`。
6. **公共配置打包现实例（江西赣州 3.5.0）**：
   - `ganzhou/src/main/resources/application.yml`、`ganzhou.properties`、`hhtb.properties` → war 内 `WEB-INF/classes/`。
   - `common/src/main/resources/trans.properties`、`ruleclear.properties` → `common-3.5.0-001.jar` → war 内 `WEB-INF/lib/common-3.5.0-001.jar`。改 `common` 源文件必须重新编译打包（本 skill 的 `rebuild.sh` 用 `-pl <模块> -am` 一并重打 common）。
   - Jilin 等其他 3.x 项目每个银行模块通常有自己的 `src/main/resources/trans.properties`、`application.yml`、`<bank>.properties`；模块自身资源在包内优先于 common jar。

### 2.2 标准做法 A：临时本地覆盖（不重编译）

适用：本机临时换数据库/Redis、连不同测试环境、调接口 IP/端口、开关某个配置验证问题。只影响当前机器当前模块，不提交、不交付。

步骤（在 `<模块>/` 下）：

```bash
mkdir -p config
cp src/main/resources/application.yml config/application.yml          # 完整副本，application 类
cp src/main/resources/<文件名>.properties config/<文件名>.properties   # 完整副本，PropertiesHander 类
# 编辑 config/ 下副本的目标键
bin/restart.sh
bin/status.sh     # 退出码 0 就绪
```

- 若同名文件实际来自 `common/src/main/resources`（如赣州 `trans.properties`、`ruleclear.properties`），完整副本从 `../common/src/main/resources/<文件名>` 复制到 `<模块>/config/<文件名>`；外部覆盖只作用于当前模块，common jar 不变。
- 若模块自身和 common 都有同名文件，以模块自身打包进去的那份为副本来源，外部 config 仍优先于两者。
- 改端口：外部 `application.yml` 改 `server.port` 后必须同步 `bin/env.sh` 的 `APP_PORT`（及上下文对应 `CONTEXT_PATH`），否则健康检查探测旧端口失败。
- 还原：删除或移走 `config/` 下对应文件 → `bin/restart.sh`。`rebuild.sh` 的 `mvn clean` 只删 `target/`，不会删 `<模块>/config/`，外部覆盖在重编后仍生效，改源配置不生效时先检查它。
- 数据库常见结构（PB 3.x，具体以本项目 application.yml 为准）：顶层 `datasource.url/username/password/driver/dbStyle/druidDBType 等`，下面 `spring.datasource.*`、Druid、Quartz 等通过 `${datasource.xxx}` 占位符引用；环境切换改顶层对应值，数据库类型变化还可能涉及驱动依赖（pom 变化要重编）。

### 2.3 标准做法 B：长期生效（改源文件，必须重新编译）

适用：要提交到版本库、给同事/交付复用、改公共配置、或外部 `config/` 不生效的读取方式。

```bash
# 模块自身配置
vim <模块>/src/main/resources/application.yml
vim <模块>/src/main/resources/trans.properties
cd <模块> && bin/rebuild.sh
# 公共 common 配置（影响多个银行）
vim common/src/main/resources/trans.properties
cd <模块> && bin/rebuild.sh     # -am 重编 common 并打进本模块产物；其他银行模块需要各自 rebuild
```

### 2.4 边界：哪些配置不一定认 `config/`

只有走 Spring Boot Environment（`application*.yml`/`application*.properties` 的标准属性）或 PB `PropertiesHander.getProByClassPath/getValue` 的读取方式保证支持外部 `config/`。以下方式直接读 classpath 或自定义路径，通常**不认** `<模块>/config/`，外部放文件无效，必须改源文件/对应文件后重编或按其自身支持的外部路径处理：

- `@PropertySource("classpath:xxx.properties")`（例如产品里 `classpath:pb-...` 的版本配置）
- `getClass().getResourceAsStream("/xxx")`、`ResourceBundle`、`PropertiesLoaderUtils` 直接读 classpath（不经 PropertiesHander）
- `logback-spring.xml` / `logging.config: classpath:...` 等日志框架配置（外部化方式不同，不要套用本目录约定）
- 写死绝对/相对路径的 `new FileInputStream(...)`（除非常量路径恰好指向可在本地修改的位置）

判断方法：在模块与 common 源码中 grep 配置文件名，看读取方式；不确定时按“改源文件 + `bin/rebuild.sh`”保守处理，并在 README 注明未核实项。

## 3. Tomcat 模式（PB 2.x，3.0 以前）

### 3.1 结构

- 单模块 war：根 pom `<sourceDirectory>${basedir}/src</sourceDirectory>`、`<outputDirectory>` 直接指向 webapp 的 `WEB-INF/classes`（贵州 `realware/WEB-INF/classes`；海南 `target/realware/WEB-INF/classes`，`warSourceDirectory` 为 `realware`，`webappDirectory` 为 `target/realware`）。
- 资源（`.properties`、`*-context.xml` 等）位于 `src/` 顶层，Maven 构建时从 `src/` 排除 `.java` 后复制到 `<outputDirectory>`。
- Tomcat 直接读 exploded `DOC_BASE`，没有 Spring Boot 3.x 的 `<模块>/config/` 外部覆盖标准。
- 贵州 2.0.0beta 实例：数据库在 `src/public-context.xml`，接口配置在 `src/trans.properties`，业务参数如 `src/guizhou.properties`，运行时对应 `realware/WEB-INF/classes/` 下同名文件。

### 3.2 临时本地改（不重编译）

1. 备份运行时文件到 `logs/` 或 `/tmp`。
2. 直接编辑 `<DOC_BASE>/WEB-INF/classes/<同名文件>`（或 webapp 下对应运行时配置）。
3. `bin/restart.sh`（仅重启共享 Tomcat 并重新部署当前项目，不执行 Maven），`bin/status.sh` 确认退出码 0。
4. 还原：恢复备份后 `bin/restart.sh`。

风险/限制：不是源码；下一次 `rebuild.sh` 会被 Maven 从 `src/` 覆盖（若 `DOC_BASE_REL=target/realware`，`mvn clean` 会删除整个目录重建，运行时改动直接丢失）；只在本机有效；XML/properties 改坏会导致启动失败，先备份。

### 3.3 长期生效（改 `src/`，必须重新编译）

编辑 `src/<同名文件>`（如 `src/trans.properties`、`src/public-context.xml`、`src/guizhou.properties`）→ `bin/rebuild.sh`（stop → `mvn clean package` → 部署启动）。`mvn package` 会把源码编译和资源复制到 `DOC_BASE`，无需手工拷贝。编译失败时应用保持停止。

## 4. 速查矩阵（写进每个项目 README）

| 改动 | Spring Boot 3.x 是否重编 | Spring Boot 动作 | Tomcat 2.x 是否重编 | Tomcat 动作 |
|---|---|---|---|---|
| Java / JSP / JS / static / pom 依赖 | 要 | `rebuild.sh` | 要 | `rebuild.sh` |
| 模块 `src/main/resources/*` 源配置 | 要 | `rebuild.sh` | 要（`src/*`） | `rebuild.sh` |
| common 公共源配置 | 要（`-am` 重打 common） | `rebuild.sh` | 常见为单模块，无此层 | `rebuild.sh` |
| 本地外部 `<模块>/config/<完整同名文件>` | 不要 | `restart.sh` | 不适用 | - |
| 运行时 `<DOC_BASE>/WEB-INF/classes/<文件>` | 不适用 | - | 不要（临时） | `restart.sh` |
| `bin/env.sh` 运行参数 | 不要 | `restart.sh` | 不要 | `restart.sh` |
| 删除外部覆盖/还原运行时备份 | 不要 | `restart.sh` | 不要 | `restart.sh` |

## 5. 生成/更新 README 的检查清单（AI 执行）

1. 生成标准脚本时**必须同时生成 `<执行单元>/bin/README.md`**（从对应模板复制并替换全部 `{{...}}` 占位符）。已生成脚本但没有 README 的项目，下次被调用时补齐。
2. 替换取值：`{{MODULE_NAME}}`、`{{PROJECT_NAME}}`、`{{APP_FILE_REL}}`、`{{APP_PORT}}`、`{{CONTEXT_PATH}}`、`{{JAVA_HOME_PREFERRED}}`、`{{PUBLIC_URL}}`、`{{DOC_BASE}}`、`{{DOC_BASE_REL}}`、`{{CATALINA_HOME}}`、`{{CATALINA_BASE}}`、`{{TOMCAT_PORT}}`、`{{CONTEXT_NAME}}` 等，以 `env.sh` 实际值为准；生成后检查 README 不含未替换的 `{{`。
3. 按项目实际核实配置表，不照抄模板示例：
   - 模块资源：`find <模块>/src/main/resources ../common/src/main/resources -maxdepth 2 -type f \( -name '*.properties' -o -name '*.yml' -o -name '*.yaml' \) -not -path '*/static/*'`。
   - 读取方式：`grep -rn --include='*.java' -E 'PropertiesHander|getProByClassPath|getValue\(|@PropertySource|getResourceAsStream|@Value' <模块>/src/main/java common/src/main/java`；确认哪些走 PropertiesHander、哪些走 Spring Environment、哪些可能只读 classpath。
   - 产物层级（只读查看，不改）：`unzip -l <模块>/target/<产物>.war | grep -E 'WEB-INF/classes/.*(yml|properties)|WEB-INF/lib/.*(common|模块).*\.jar'`；必要时对 common jar 再 `unzip -l` 看资源是否在内。
   - 2.x：读根 pom `outputDirectory/webappDirectory/warSourceDirectory`；看 `src/` 顶层 properties/xml 与 `DOC_BASE/WEB-INF/classes` 实际文件对照。
4. README 把“临时不编译”和“长期要重编”分开写清楚；提醒外部 `config/` 仅本地、不进版本库/交付；不要写真实密码、密钥到 README。
5. 回答用户配置问题时先看项目 `bin/README.md`；缺失就按本指南补，再按矩阵回答“要不要重编、改哪个文件、用什么命令”。
6. AI 不主动替用户创建/修改 `<模块>/config/` 下的业务配置（涉及真实数据库/密钥等）；除非用户明确授权并提供要改的值。文档只说明方法。
