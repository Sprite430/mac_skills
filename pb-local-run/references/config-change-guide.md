# 配置修改指南（改完要不要重新编译）

本文件是 SKILL.md 第 6 节的展开，供 AI 回答用户「改配置要不要重新编译、怎么改、公共配置怎么处理」以及首次初始化/生成 `bin/README.md` 时使用。所有结论来自 PB 产品化源码与真实项目核实；生成项目 README 时仍要以本项目实际的 pom、资源文件和读取代码为准。

## 1. 一句话原则

- **Spring Boot 3.x 首次初始化默认把推荐配置软链到 `<模块>/config/`**：软链指向源文件时，改 `src/main/resources` 源配置后 `bin/restart.sh`（或 stop 后 start）本地生效，**不重新编译**；但 war 未重新打包，提交/交付/脱离软链前必须 `bin/rebuild.sh`。
- **没有 `config/` 软链/覆盖的源配置、Java/JSP/JS、pom → `bin/rebuild.sh`**：源文件不会自动进入已编译产物。
- **也可在 `<模块>/config/` 放完整同名副本或指向项目外文件的软链**做临时覆盖（不改源文件）；改完 `restart.sh`，不重编译；`config/` 仅本地、不入库、不交付。
- **Tomcat 2.x 只改运行时 `<DOC_BASE>/WEB-INF/classes/` 下的配置副本 → `bin/restart.sh`，不重新编译；但这是临时改动，下次 rebuild 会被覆盖，长期生效改 `src/` 再 rebuild。Tomcat 模式不使用 3.x 的 `config/` 软链。**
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

   第一个存在的文件即被使用；**外部文件存在时整份以它为准，不与包内文件合并**。`PropertiesHander.getValue("hhtb", key)` 内部同样调用 `getProByClassPath("hhtb.properties")`。赣州已核实 `ganzhou.properties`（14 处调用）、`hhtb.properties`（`GZUserController`、`AutoSyncNetWorkTaskJob`、`GZAutoImportOfficalCardInfoJop`、`BankNoServiceImpl` 等）、common `ruleclear.properties` 走它；`trans.properties` 由产品类 `Context`、`PlatformUtils`、`FtpClientUtil` 等用同一工具读取。
4. **软链为什么可行**：`PropertiesHander.openConfigStream` 用 `File.exists()` 判断、`Files.newInputStream(file.toPath())` 打开；Java 默认跟随符号链接，因此 `<模块>/config/x.properties` 软链到真实源文件后，返回的就是源文件内容。Spring Boot 的 `file:./config/application.yml` 同样读取软链指向的文件（标准文件系统软链）。源文件被编辑后，下次重启读取到新内容。
5. **`application.yml` 的特殊点**：PB 3.5.0 `PropertiesHander.initSm4Config()` 用同一个 `openConfigStream("application.yml")` 读取 `jasypt.encryptor.password / vector` 来解密 `ENC(...)` 值；若放了外部 `config/application.yml`（软链或副本），它读的是外部这份，所以外部文件必须是完整合法 YAML 并保留 `jasypt.encryptor` 等原有段。软链指向完整源文件天然满足；手工副本推荐完整复制原文件后只改目标键。
6. **读取时机/缓存**：很多类用 `static Properties = getProByClassPath(...)` 或单例 `Context` 在启动/类加载时读一次；`getProByClassPath` 本身不做热更新。改源文件/副本后必须重启应用进程：`bin/restart.sh`。
7. **公共配置打包现实例（江西赣州 3.5.0）**：
   - `ganzhou/src/main/resources/application.yml`、`ganzhou.properties`、`hhtb.properties` → war 内 `WEB-INF/classes/`。
   - `common/src/main/resources/trans.properties`、`ruleclear.properties` → `common-3.5.0-001.jar` → war 内 `WEB-INF/lib/common-3.5.0-001.jar`。改 common 源文件要打进 war 必须重新编译（本 skill `rebuild.sh` 用 `-pl <模块> -am` 一并重打 common）；但软链到 `<模块>/config/trans.properties` 时，改 common 源文件后本地 `restart.sh` 就能生效（只是 war/common jar 未更新）。
   - Jilin 等其他 3.x 项目每个银行模块通常有自己的 `src/main/resources/trans.properties`、`application.yml`、`<bank>.properties`；模块自身资源在包内优先于 common jar。

### 2.2 推荐：`<模块>/config/` 软链指向源文件（首次初始化默认创建）

**用户体验**：第一次用 skill 初始化这个银行模块时，AI 已经建好软链。之后想改 `src/main/resources` 里的 `application.yml`、`ganzhou.properties`、`hhtb.properties`（以及已链接的公共 properties），**直接改源文件 → `bin/restart.sh` → `bin/status.sh` 为 0**，本地生效，不重新编译、不用同步副本。

赣州示例命令（实际已由首次初始化建好；仅供新建/补齐时参考）：

```bash
cd <项目根>/<模块>            # 例：.../JiangXiApplication/ganzhou
mkdir -p config
# 模块自身资源：目标相对 config/ 目录是 ../src/main/resources/
ln -s ../src/main/resources/application.yml       config/application.yml
ln -s ../src/main/resources/ganzhou.properties    config/ganzhou.properties
ln -s ../src/main/resources/hhtb.properties       config/hhtb.properties
# common 公共资源（模块自身没有同名文件时）：相对 config/ 是 ../../common/src/main/resources/
ln -s ../../common/src/main/resources/trans.properties      config/trans.properties
ln -s ../../common/src/main/resources/ruleclear.properties  config/ruleclear.properties
ls -l config          # 每个箭头必须指向存在且可读的源文件
```

默认创建范围（AI 先核实读取方式再建，不盲目链所有 properties）：

- `<模块>/src/main/resources/application.yml`（或项目实际使用的 `application.yaml` / `application-*.yml` 等 Spring Boot 配置文件）。
- 模块源码或 common 源码里通过 `PropertiesHander.getProByClassPath("x.properties")` 或 `PropertiesHander.getValue("x", key)` 读取的、存在于 `<模块>/src/main/resources/x.properties` 的文件。
- 模块自身没有、但 `common/src/main/resources/x.properties` 存在且本模块使用的公共配置（如赣州 `trans.properties`、`ruleclear.properties`）。
- 读取方式未确认的（`@PropertySource("classpath:...")`、`getResourceAsStream`、`ResourceBundle`、`logback-spring.xml` 等）不自动建链，README 归入“改源/实际文件 + rebuild”。

规则/边界：

- **软链只让本地运行时生效**：war 内还是旧打包值。要提交后给别人、交付、部署，或以后删除软链仍希望生效，必须 `bin/rebuild.sh`。`git diff` 会显示你改了源配置。
- **必须指向完整合法的源文件**：悬空软链 `File.exists()` 为假，会静默回退到包内旧配置/或 Spring Boot 忽略，表现为“改了不生效”。用 `ls -l config` 核对。
- **不覆盖已有文件/软链**：首次初始化前检查 `[ -e link ] || [ -L link ]`；同名普通文件（用户自建副本）或已有软链一律保留并报告。替换需用户明确同意。
- **不改源文件内容/不新建业务副本**：初始化只建链接，不修改任何配置值。
- **`config/` 仅本地**：不要提交、不要交付；提醒用户别 `git add .`。可 `.gitignore` 忽略 `config/`（需用户同意，不自动改）。
- **改端口**：源/外部 `application.yml` 改 `server.port` 后同步 `bin/env.sh` 的 `APP_PORT`（及 `CONTEXT_PATH`），否则健康检查探测旧端口失败。
- **改完必须重启**：`bin/restart.sh`；`status.sh` 0 为就绪。
- **源与当前 war 不一致提醒**：初始化建链后若某源配置与 war 内打包版本不同，报告/README 要说明：下次 `restart.sh` 会用源文件版本；交付前 `rebuild.sh`。

### 2.3 备选：完整同名副本或指向项目外文件的软链（临时覆盖，不改源文件）

适用：不想动 git 里的源文件、临时连另一套库/接口，或想把本机配置放到仓库外。步骤（`<模块>/` 下）：

```bash
mkdir -p config
cp src/main/resources/application.yml config/application.yml          # 完整副本，application 类
cp src/main/resources/<文件名>.properties config/<文件名>.properties   # 完整副本，PropertiesHander 类
# 或指向仓库外文件：ln -s /绝对路径/my-application.yml config/application.yml
# 编辑副本/外部文件的目标键
bin/restart.sh
bin/status.sh     # 退出码 0 就绪
```

- 外部文件必须完整（`PropertiesHander` 整份替代；`config/application.yml` 保留 `jasypt.encryptor` 等原有段）。若直接 `ln -s` 到外部同一文件的软链则天然完整。
- 若同名文件实际来自 `common/src/main/resources`（如赣州 `trans.properties`、`ruleclear.properties`），可从 `../common/src/main/resources/<文件名>` 复制到 `<模块>/config/<文件名>`，或软链 `../../common/src/main/resources/<文件名>`；外部覆盖只作用于当前模块，common jar 不变。
- 还原：删除或移走 `config/` 下对应文件/软链 → `bin/restart.sh`。`rebuild.sh` 的 `clean` 只删 `target/`，不会删 `<模块>/config/`；外部覆盖在重编后仍生效，改源配置不生效时先检查它。
- 数据库常见结构（PB 3.x，具体以本项目 application.yml 为准）：顶层 `datasource.url/username/password/driver/dbStyle/druidDBType 等`，下面 `spring.datasource.*`、Druid、Quartz 等通过 `${datasource.xxx}` 占位符引用；环境切换改顶层对应值，数据库类型变化还可能涉及驱动依赖（pom 变化要重编）。

### 2.4 启动时指定外部文件的边界

Spring Boot 2.7 支持 `--spring.config.additional-location=file:/绝对路径/application.yml`（命令行参数，或 JVM `-Dspring.config.additional-location=...`；`spring.config.location` 会替换默认位置，优先用 additional）。但：

- 它只作用于 Spring Boot Environment 读取的 `application*.yml/properties` 配置；**对 `ganzhou.properties`、`hhtb.properties`、`trans.properties` 等 `PropertiesHander` 文件无效**，这些只认 `user.dir/config` → `user.dir` → classpath。
- PB 3.5 `initSm4Config` 读取 jasypt 走 `PropertiesHander` 自己的查找路径，不会跟随 Spring 启动参数指定的外部 yml。
- 本 skill 标准 `start.sh` 当前不把命令行参数透传给应用；要用得改 `env.sh`/脚本，容易漏。
- 因此需要同时改 `application.yml` 和 `.properties` 时，不推荐依赖启动参数；统一用 `<模块>/config/` 软链/副本。仅改 `application.yml` 且明确不用 config/ 时才考虑启动参数方式。

### 2.5 长期/公共配置：改源文件并重新编译打包

适用：要提交、交付、给同事/其他环境复用，或配置读取方式不认 `config/`。

```bash
# 模块自身配置
vim <模块>/src/main/resources/application.yml
vim <模块>/src/main/resources/<文件名>.properties
cd <模块> && bin/rebuild.sh
# 公共 common 配置（影响多个银行）
vim common/src/main/resources/trans.properties
cd <模块> && bin/rebuild.sh     # -am 重编 common 并打进本模块产物；其他银行模块需各自 rebuild
```

有软链时本地 `restart.sh` 已能读到源改动，但 `rebuild.sh` 才会把改动打进 war/common jar，使交付物自包含、脱离软链仍生效。`rebuild.sh` 不会删除 `config/` 软链，构建后仍优先读源文件（内容一致）。

### 2.6 边界：哪些配置不一定认 `config/`

只有走 Spring Boot Environment（`application*.yml`/`application*.properties` 的标准属性）或 PB `PropertiesHander.getProByClassPath/getValue` 的读取方式保证支持外部 `config/`（软链或副本）。以下方式直接读 classpath 或自定义路径，通常**不认** `<模块>/config/`，外部放软链/文件无效，必须改源文件/对应文件后重编或按其自身支持的外部路径处理：

- `@PropertySource("classpath:xxx.properties")`（例如产品里 `classpath:pb-...` 的版本配置）
- `getClass().getResourceAsStream("/xxx")`、`ResourceBundle`、`PropertiesLoaderUtils` 直接读 classpath（不经 PropertiesHander）
- `logback-spring.xml` / `logging.config: classpath:...` 等日志框架配置（外部化方式不同，不要套用本目录约定）
- 写死绝对/相对路径的 `new FileInputStream(...)`（除非常量路径恰好指向可在本地修改的位置）

判断方法：在模块与 common 源码中 grep 配置文件名，看读取方式；不确定时按“改源文件 + `bin/rebuild.sh`”保守处理，并在 README 注明未核实项，也不自动建软链。

## 3. Tomcat 模式（PB 2.x，3.0 以前）

### 3.1 结构

- 单模块 war：根 pom `<sourceDirectory>${basedir}/src</sourceDirectory>`、`<outputDirectory>` 直接指向 webapp 的 `WEB-INF/classes`（贵州 `realware/WEB-INF/classes`；海南 `target/realware/WEB-INF/classes`，`warSourceDirectory` 为 `realware`，`webappDirectory` 为 `target/realware`）。
- 资源（`.properties`、`*-context.xml` 等）位于 `src/` 顶层，Maven 构建时从 `src/` 排除 `.java` 后复制到 `<outputDirectory>`。
- Tomcat 直接读 exploded `DOC_BASE`，没有 Spring Boot 3.x 的 `<模块>/config/` 外部覆盖/软链标准，首次初始化不创建 config 软链。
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
| 模块 `src/main/resources/*` 源配置：已被 `config/` 软链指向 | 本地不要；交付/脱离软链要 | 本地 `restart.sh`；交付前 `rebuild.sh` | 要（`src/*`） | `rebuild.sh` |
| 模块 `src/main/resources/*` 源配置：没有软链/覆盖 | 要 | `rebuild.sh` | 要（`src/*`） | `rebuild.sh` |
| common 公共源配置：已软链到 `<模块>/config/` | 本地本模块不要；交付/其他模块要 | 本地 `restart.sh`；交付前 `rebuild.sh`（`-am`） | 常见为单模块，无此层 | `rebuild.sh` |
| 本地外部 `<模块>/config/<完整同名副本>` 或指向项目外文件的软链 | 不要 | `restart.sh` | 不适用 | - |
| 运行时 `<DOC_BASE>/WEB-INF/classes/<文件>` | 不适用 | - | 不要（临时） | `restart.sh` |
| `bin/env.sh` 运行参数 | 不要 | `restart.sh` | 不要 | `restart.sh` |
| 删除外部软链/覆盖或还原运行时备份 | 不要 | `restart.sh` | 不要 | `restart.sh` |

## 5. 首次初始化与生成 README 的检查清单（AI 执行）

1. 生成标准脚本、README 时：
   - 生成 `<执行单元>/bin/README.md`（从对应模板复制并替换全部 `{{...}}` 占位符）；已生成脚本但缺 README 的项目，下次被调用时补齐。
   - **Spring Boot 3.x 默认创建 `<模块>/config/` 推荐软链**（每次发现缺失时补齐）：先 `mkdir -p config`；按 2.2 的默认范围 grep 确认读取方式；对每个确认的文件 `[ -e link ] || [ -L link ]` 不存在才 `ln -s`；创建后 `ls -l config` 且 `[ -f link ]` 校验；已有普通文件/软链保留并记录；Tomcat 跳过。
2. 替换 README 取值：`{{MODULE_NAME}}`、`{{PROJECT_NAME}}`、`{{APP_FILE_REL}}`、`{{APP_PORT}}`、`{{CONTEXT_PATH}}`、`{{JAVA_HOME_PREFERRED}}`、`{{PUBLIC_URL}}`、`{{DOC_BASE}}`、`{{DOC_BASE_REL}}`、`{{CATALINA_HOME}}`、`{{CATALINA_BASE}}`、`{{TOMCAT_PORT}}`、`{{CONTEXT_NAME}}` 等，以 `env.sh` 实际值为准；生成后检查 README 不含未替换的 `{{`。Spring Boot README 必须按实际写清已创建的 `config/` 软链清单（例如赣州：`application.yml`、`ganzhou.properties`、`hhtb.properties`、`trans.properties`、`ruleclear.properties`）以及可选的公共链接方式；模板示例不能原样留成别的项目事实。
3. 按项目实际核实配置表，不照抄模板示例：
   - 模块资源：`find <模块>/src/main/resources ../common/src/main/resources -maxdepth 2 -type f \( -name '*.properties' -o -name '*.yml' -o -name '*.yaml' \) -not -path '*/static/*'`。
   - 读取方式：`grep -rn --include='*.java' -E 'PropertiesHander|getProByClassPath|getValue\(|@PropertySource|getResourceAsStream|@Value' <模块>/src/main/java common/src/main/java`；确认哪些走 PropertiesHander、哪些走 Spring Environment、哪些可能只读 classpath。赣州 `hhtb.properties` 经 `PropertiesHander.getValue("hhtb", ...)` 读取，确认支持 `config/` 软链。
   - 产物层级（只读查看，不改）：`unzip -l <模块>/target/<产物>.war | grep -E 'WEB-INF/classes/.*(yml|properties)|WEB-INF/lib/.*(common|模块).*\.jar'`；必要时对 common jar 再 `unzip -l` 看资源是否在内。
   - 2.x：读根 pom `outputDirectory/webappDirectory/warSourceDirectory`；看 `src/` 顶层 properties/xml 与 `DOC_BASE/WEB-INF/classes` 实际文件对照。
4. README 把“软链改源→restart 本地生效但不更新 war”“交付前必须 rebuild”“完整副本临时覆盖”“Tomcat 运行时改”分开写清楚；提醒 `config/` 仅本地、不进版本库/交付；不要写真实密码、密钥到 README。
5. 回答用户配置问题时先看项目 `bin/README.md`；缺失就按本指南补，再按矩阵回答“要不要重编、改哪个文件、用什么命令”。Spring Boot 3.x 优先讲软链方案并确认 `config/` 软链是否已建好；未建则按 2.2 补齐。
6. 边界：AI 默认只创建指向现有源文件的软链，不修改任何配置值；不主动新建含独立业务值的 `config/` 副本或修改数据库/密码/接口地址等，除非用户明确授权并提供要改的值。创建软链后若源配置与当前 war 打包版本不一致，要提醒用户：本地 `restart.sh` 会优先使用源文件，交付前 `rebuild.sh`。
