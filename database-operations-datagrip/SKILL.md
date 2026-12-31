---
name: database-operations-datagrip
description: 数据库操作接口（DBO-1）的 DataGrip 适配器：仅当用户启用或指定 DataGrip 后端时使用。用于通过 DataGrip MCP 对真实数据库定位数据源、查看 Schema 与数据库对象、查询或预览实时数据、执行已确认的 SQL 变更。Triggers include 查库、查表数据或结构、DataGrip 数据源、Schema、连接串、连库、在真实数据库执行 SQL. Do not use for SQL syntax explanations, query drafting, code-only SQL edits, or database concepts that require no live access. 后端不明确或用户指定了其他 database-operations-* 适配器时不要使用本 skill，先向用户确认。
---

# database-operations-datagrip — 数据库操作接口 · DataGrip 适配器

接口版本：DBO-1。本 skill 是 `database-operations-*` 接口族的 DataGrip 实现：第 1 节是与后端无关的统一契约，第 2–4 节是 DataGrip 适配细节。全局规则只认接口；用户启用或指定本 skill，即表示当前数据库后端是 DataGrip。同一任务只用一套后端，不与其他适配器混用。

## 1. 统一契约（DBO-1，与后端无关）

所有经本接口访问真实数据库的任务都遵循：

- **先定位唯一目标**：连接/数据源、库、Schema/owner 任何一项有歧义，先向用户说明并提问，不猜、不静默择一。
- **默认只读**：优先使用适配器声明的只读原语；控制字段、条件与返回行数，只取完成任务所需的数据。
- **写入须逐次确认**：`INSERT`、`UPDATE`、`DELETE`、`MERGE`、`CREATE`、`ALTER`、`DROP`、`TRUNCATE`、`GRANT`、`REVOKE` 等 DML/DDL、多语句脚本、Redis 写命令、连接或凭据变更均属外部状态变更。每次具体执行前，向用户说明：目标连接/数据源与 Schema、完整 SQL 或命令、影响范围、事务/回滚方式、验证查询，并取得用户对该次操作的明确确认；一次确认不沿用于后续操作，代码修改授权不等于数据库写入授权。
- **凭据不落对话**：不输出密码、令牌、连接凭据，不读取或回显不必要的大批量业务数据。
- **单一通道**：只用当前适配器提供的 MCP 工具，不编写或运行 Python、Shell、sqlplus、redis-cli、ORM/驱动脚本或其它连接层绕过；后端未启用、未运行或拒绝权限时如实报告阻塞，不静默切换后端。
- **如实报告**：没有拿到真实工具返回，不得声称表/字段存在、查询成功、数据值如何或变更已执行。

### 原语映射（DBO-1 → DataGrip）

| 原语 | 语义 | DataGrip 实现（`execute_tool` 的 `command` 工具名） |
| --- | --- | --- |
| DBO-1 locate_connection | 定位连接/数据源 | `list_database_connections` |
| DBO-2 verify_connection | 验证连通性 | `test_database_connection`（只验证连通，不用于身份匹配或在多个候选中择一） |
| DBO-3 resolve_scope | 确认库 / Schema | `list_database_schemas` |
| DBO-4 inspect_object | 对象与列定义 | `list_schema_objects`、`get_database_object_description`、`introspect_schema` |
| DBO-5 read_query | 只读查询 | `execute_sql_query`（只发只读语句）；`fetch_query_result` 分页取回；`cancel_sql_query` 取消长查询 |
| DBO-6 preview_rows | 小范围预览 | `preview_table_data` |
| DBO-7 explain_readonly | 只读估计执行计划（可选） | `execute_sql_query` 执行数据库自身的 `EXPLAIN`；不带 `ANALYZE`，不支持时如实报告 |
| DBO-8 execute_write | 受控写入 | `execute_sql_query`，先完成写入确认契约 |
| DBO-9 execute_script | 脚本执行（可选） | 未实测确认 DataGrip 对多语句的支持前，降级为逐条 DBO-8，每条单独确认 |
| DBO-10 manage_session | 有状态会话管理（可选） | 不适用：DataGrip MCP 无对应会话原语，连接生命周期由 IDE 管理 |
| DBO-11 present_to_user | 桌面展示（可选，人机协作） | 不提供独立原语：DataGrip IDE 自带的结果视图不属于本接口的 MCP 工具 |
| DBO-12 execute_redis | Redis 命令（可选） | 本适配器未映射：不把 Redis 命令伪装成 SQL 经 `execute_sql_query` 发送；Redis 操作由用户切到支持该原语的适配器 |

辅助能力（不占 DBO 原语编号）：`list_recent_sql_queries` 只提供近期查询线索，仅供定位参考，不当作事实依据。

## 2. DataGrip 适配器约束

- **唯一入口**：`mcp__datagrip__execute_tool`。上表操作名是该入口 `command` 参数要调用的内部工具名，不是独立的 MCP 工具；`projectPath` 传 DataGrip 已打开的数据库管理项目路径。
- **`projectPath` 不是代码项目路径**：它必须指向 DataGrip 当前打开的数据库管理项目。不确定时按报错信息返回的实际已打开路径重试，不要把代码项目路径当作默认值。
- **不可用即阻塞**：DataGrip 未打开、MCP 不可用或连接异常时，直接报告阻塞及错误信息；即使用户要求改用脚本、Python、Shell、sqlplus 或其他连接层，也不切换连接方式。
- **只读靠流程约束**：路由入口不按语句类型区分只读与写入，`execute_sql_query` 既能查也能改；不能因为工具层没有拦截就发写语句。只读场景只发送 `SELECT`、元数据查看、小范围预览、只读 `EXPLAIN` 等不改变数据与结构的语句。
- **连接变更受控**：`create_database_connection`、`edit_database_connection` 属于外部状态变更，不自动创建或编辑数据源；仅当用户明确要求时按写入确认契约逐次执行。生产和联调数据源优先在 DataGrip 中配置为只读。

## 3. 工作流

按原语顺序处理数据库任务，任何一步无法唯一确定时先停下并向用户说明：

1. **确认代码项目**（前置输入，不涉及数据库工具）：优先使用用户给出的路径；否则按 Git/SVN 根目录或项目特征文件确定代码项目。
2. **确定连接五要素**（DBO-1 的前置输入）：数据库类型、主机、端口、数据库名或服务名，以及用户实际指定的环境。优先使用用户给出的完整连接标识：

   ```text
   数据库类型@host:port/数据库名或服务名
   ```

   `localhost` 与 `127.0.0.1` 可视为同一主机；类型、端口和数据库名/服务名仍必须一致。

   未提供完整连接标识时，从已确认的代码项目配置读取连接信息。优先检查 `db-config.json`，再检查 `application*.yml`、`application*.properties`、`.env*`。只解析启用配置；`default` 只能作为配置文件明确标记的候选，不能覆盖用户指定环境，也不能在存在多个启用环境/数据源时静默选择。多个环境或多个数据源必须列出并请用户选择，不按项目名、目录名或文件名猜测。

   常见 JDBC URL 至少要解析出：

   - Oracle `host:port:SID`、`@//host:port/service`、TNS 描述符中的 `SERVICE_NAME`
   - MySQL/PostgreSQL 等 `host:port/database`

3. **匹配数据源（DBO-1）**：调用 `list_database_connections`，按“类型 + 主机 + 端口 + 数据库名/服务名”完整匹配。无匹配或有多个候选时不创建数据源；`test_database_connection` 只能验证连通性，不能替代身份匹配或据此在多个候选中自动择一，仍有歧义就询问用户。
4. **验证并选择 Schema（DBO-2 → DBO-3）**：先对唯一匹配的数据源调用 `test_database_connection` 验证连通，再用 `list_database_schemas` 获取 Schema。表名、视图名或 SQL 未带 Schema 时，也必须先确认 owner/Schema；必须使用用户指定的精确 Schema 名称，相似名称不是同一个 Schema。无法唯一确定时先询问。
5. **检查对象并执行任务（DBO-4 → DBO-5/6/7；写入走 DBO-8/9）**：按需使用 `list_schema_objects`、`get_database_object_description`、`introspect_schema`、`preview_table_data`、`execute_sql_query`。SQL 使用 `Schema.表名` 全限定名，先确认实际表和列定义，再明确字段、条件、`LIKE`/大小写语义并限制返回量。结果集较大时用 `fetch_query_result` 分页补齐，长查询用 `cancel_sql_query` 取消。
6. **写入与报告（DBO-8/9）**：先按第 1 节写入确认契约取得用户对该次操作的明确确认，再执行；执行后用验证查询核对并报告实际影响。用户未确认前不发出写语句。

## 4. 错误处理与报告

- 连接标识不完整、多环境、多数据源或 Schema 有歧义：列出候选和缺少的信息，向用户提问。
- 表、视图或字段不存在：如实报告，不编造结构；必要时列出 DataGrip 返回的相近对象供确认。
- 连接错误：保留原始错误码/关键信息并说明下一步需要用户处理的网络、VPN、凭据或权限问题。
- 查询结果为空：报告“查询成功但无匹配数据”，不要推断为对象不存在。
- 写入失败：如实报告错误与已执行到的范围，不假设自动回滚；需要回滚时先说明将执行的补偿语句并再次取得用户确认。
- 没有真实的 DataGrip 返回结果时，不得声称表或字段存在、查询成功、数据值为何或变更已执行。

## 5. 不适用范围

- 只解释 SQL 语法、设计查询思路或讨论数据库概念，且不需要访问真实数据库。
- 通过脚本、Python、Shell、sqlplus、ORM、其他自建连接层或其他专用连接 skill 绕过本适配器；用户明确要求这些方式时也只报告当前后端阻塞。
- 仅修改代码中的 SQL 文本而不访问数据库；此时遵循对应代码项目 skill。
- 用户当前启用或明确指定的后端不是 DataGrip（例如指定了 `database-operations-dbx`）：不使用本 skill，交给用户指定的适配器；不要同时用两套后端执行同一任务。
