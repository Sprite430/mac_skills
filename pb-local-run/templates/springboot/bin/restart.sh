#!/bin/bash
# @AI-Begin SRS2R 20261228 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：restart.sh —— 仅重启，不重新编译（stop.sh → start.sh）
#
# 用法（在模块目录下执行）：
#   bin/restart.sh            重启并等待就绪
#   bin/restart.sh --no-wait  重启后只拉起进程，不等待就绪
# 退出码：0 重启成功且就绪（或 --no-wait 已拉起）；非 0 = 停止失败或启动失败（同子脚本退出码）
#
# 适用场景（不重新编译即可生效的改动）：
#   - 修改了 <模块>/config/ 下的外部配置覆盖（application.yml、trans.properties 等完整副本）
#   - 修改了 bin/env.sh 里的运行参数（JAVA_OPTS、APP_PORT、JDK 等）
#   - 只是想重新拉起当前已有产物
# 不适用的场景（必须重新编译）：
#   - 修改了 src/main/resources 源配置、Java 代码、JSP/JS/static 等 -> 请用 bin/rebuild.sh
# 说明：本脚本不执行 Maven，不改变 target 下的产物；加载的是现有产物 + 当前外部配置。
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

NO_WAIT=0
if [ "${1:-}" = "--no-wait" ]; then
    NO_WAIT=1
elif [ -n "${1:-}" ]; then
    echo "[restart] 未知参数：$1"
    echo "[restart] 用法：bin/restart.sh [--no-wait]"
    exit 2
fi

echo "[restart] 仅重启，不重新编译（需要重新编译请改用 bin/rebuild.sh）"
echo "[restart] 第 1 步：停止当前应用"
if ! "${SCRIPT_DIR}/stop.sh"; then
    echo "[restart] 停止失败，中止重启。"
    exit 1
fi
# 端口释放后稍作停顿，避免极少数情况下端口回收延迟
sleep 1
echo "[restart] 第 2 步：重新启动应用（加载当前 env.sh / 外部 config/ 与现有产物）"
if [ "${NO_WAIT}" -eq 1 ]; then
    "${SCRIPT_DIR}/start.sh" --no-wait
else
    "${SCRIPT_DIR}/start.sh"
fi
# @AI-End SRS2R 20261228 DeepSeek
