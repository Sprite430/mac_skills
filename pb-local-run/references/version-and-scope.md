# 适用范围、代际判定与执行单元

## 1. 适用范围

本规范只服务 **PB/PbServer 国库集中支付柜面（代理银行柜面 Server）项目**：产品化主线、地区个性化、银行定制工程，无论 PB 2.x 还是 PB 3.x。

不适用，遇到直接说明并停止：

- 个人项目：`SelfCounter`、`SelfCounterApplication`、个人网银、自助设备/个人客户端类工程（用户明确说明个人项目可能不适用）。
- 纯前端：`pb-web3` 等 Vue/前端工程。
- 数据库脚本仓：`db/svn/trunk/Database`。
- 独立工具、迁移工具、命令行工具，或没有 `realware/`/PB 包结构/`GAP_MODULE` 等 PB 特征的工程。

判断项目是否 PB 可参考 `pb-server-developer` 的 `references/version-detection.md`。拿不准时问用户。

## 2. 代际判定（3.0 是分界线）

### 2.1 优先：读 Maven 版本

1. 读项目根 `pom.xml`（3.x 根 pom；2.x 单模块根 pom）：
   - 查找 `<pb.version>` 属性值，如 `<pb.version>3.5.0</pb.version>`、`<pb.version>3.4.12</pb.version>`。
   - 没有该属性时，查 `dependencyManagement`/`dependencies` 里 `com.ctjsoft:pb`（或 `PbServer:Pb`）的版本（可能是 `${pb.version}` 或直接写死）。
   - 仍解析不出时，在项目根尝试 `mvn -o -q help:evaluate -Dexpression=pb.version -DforceStdout`，或读本地仓库实际解析到的 `com/ctjsoft/pb` 版本。
2. 比较主版本：
   - `major < 3`（1.x、2.x，如 `2.0.0beta`、`2.1.0`、`2.1.1`）→ **3.0 以前 → Tomcat 模式**。
   - `major >= 3`（3.2、3.3、3.4、3.5…，含 3.0 本身）→ **3.0 及以后 → Spring Boot 模式**。

### 2.2 辅助：结构特征

| 信号 | 3.0 以前（Tomcat） | 3.0 及以后（Spring Boot） |
|---|---|---|
| 项目根目录 | `realware/`、`overlays/`、`src/`、`unity/`、`pom.xml`、`target/` | `pom.xml`（`<packaging>pom</packaging>` + `<modules>`）、`common/`、若干银行模块目录 |
| 源码位置 | `src/grp/...`、`src/com/...` 直接放包；大量 `src/*-context.xml`、`src/springmvc-servlet.xml`、`src/spring-views.properties` | `<模块>/src/main/java`、`<模块>/src/main/resources`、`<模块>/src/main/webapp/WEB-INF/views(custom)` |
| 框架 | 无 `spring-boot-starter-parent`；war overlay 打产品化 `pb` war；外部容器部署 | 根 pom 继承 `spring-boot-starter-parent`；模块用 `spring-boot-maven-plugin` repackage 成可执行 war/jar |
| IDEA 运行配置 | `.idea/workspace.xml` 里有 `TomcatRunConfigurationFactory`，部署 `war exploded`，`CONTEXT_PATH=/realware` | 银行模块 `*Application` 启动类，Spring Boot 运行配置 |
| pom 编译输出 | 根 pom `<outputDirectory>` 写到 `${basedir}/realware/WEB-INF/classes` 或 `${basedir}/target/realware/WEB-INF/classes` | 各模块默认 `target/classes`；产物 `target/<finalName>.war|jar` |

版本号与结构冲突（如过渡工程同时有 Tomcat 与 Spring Boot 配置）：以运行时实际形态为准，问用户。

## 3. 执行单元定位

### 3.0 以前：项目根

单模块工程，脚本放 `<项目根>/bin/`。例：

- `/Users/zhangchengke/Documents/ZKJN/code/GuiZhou_Server_Unity`（PB 2.0.0beta，`realware/`，`outputDirectory=${basedir}/realware/WEB-INF/classes`）
- `/Users/zhangchengke/Documents/ZKJN/code/HaiNan_Server_Maven`（`outputDirectory=${basedir}/target/realware/WEB-INF/classes`，`webappDirectory=${basedir}/target/realware`，`warSourceDirectory=${basedir}/realware`）
- `/Users/zhangchengke/Documents/ZKJN/code/svn/pbclient_BankCustom/trunk/XinJiang/XinJiang`（PB 2.1.0，`realware/`）
- 同类：`BOC_JiangSu_Server`（JDK1.6、Tomcat 6 时代）、`pbclient_BankCustom/trunk/*` 下多数银行定制工程。

### 3.0 及以后：本次要测试的银行模块

脚本放 `<项目根>/<银行模块>/bin/`。只生成被测模块，不给 `common`、父 pom 或未被测试的其他银行模块生成。已见项目：

| 项目根 | 模块（根 pom `<modules>`） | 说明 |
|---|---|---|
| `.../Git/jiangxi/JiangXiApplication` | `common`、`ganzhou` | pb 3.5.0；`ganzhou` 打包可执行 war，`finalName=realware` → `ganzhou/target/realware.war` |
| `.../Git/jilin/JilinApplication` | `common`、`boc`、`rcb`、`cib`、`abc` | pb 3.4.12；各银行模块 war，`finalName=${project.artifactId}-${project.version}-${build.time}` 动态名 |
| `.../Git/guizhou/guizhouapplication` | `common`、`abc`、`cib`、`nxs`（部分模块被注释） | pb 3.4.12 |
| `.../Git/yunnan/yunnanapplication` | `ynsocial`、`common`、`ynboc`、`yunnanxyb` | pb 3.5.0；模块 `finalName` 也是动态 `${build.time}` |
| `.../code/PbServerApplication` | `pb` 等产品化基线模块 | 产品化主线，同样按模块处理 |

选择规则：用户指定了银行/省分行 → 用对应模块；未指定 → 看本次改动/报错/要测的页面属于哪个模块目录；仍不明确 → 列模块问用户。

## 4. 两代对照速记

| | 3.0 以前 | 3.0 及以后 |
|---|---|---|
| 典型版本 | 1.x / 2.0 / 2.1 | 3.0 / 3.2 / 3.3 / 3.4 / 3.5 |
| 容器 | 外部/共享 Tomcat（本机 Tomcat 6/7/85/9） | Spring Boot 内嵌 Tomcat，`java -jar` 可执行 war/jar |
| 模板 | `templates/tomcat/bin/` | `templates/springboot/bin/` |
| 详细说明 | `references/tomcat-mode.md` | `references/springboot-mode.md` |
