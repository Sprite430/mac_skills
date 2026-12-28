#!/bin/bash
# @AI-Begin TRS2R 20261228 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat）
# 文件名：restart.sh —— 仅重启，不重新编译（stop.sh → start.sh）
#
# 用法（在项目根目录下执行）：
#   bin/restart.sh            重启并等待就绪
#   bin/restart.sh --no-wait  重启后只拉起 Tomcat，不等待就绪
# 退出码：0 重启成功且就绪（或 --no-wait 已拉起）；非 0 = 停止失败或启动失败（同子脚本退出码）
#
# 适用场景（不重新编译即可生效的改动）：
#   - 直接修改了运行时 webapp 目录 <DOC_BASE>/WEB-INF/classes 下的配置（*.properties、*-context.xml 等）
#   - 修改了 bin/env.sh 里的运行参数（TOMCAT_JAVA_OPTS、JAVA_HOME_PREFERRED、TOMCAT_PORT 等）
#   - 只是想重新拉起当前已有 webapp / 重新部署到共享 Tomcat
# 不适用的场景（必须重新编译）：
#   - 修改了 src/ 下的源配置、Java 代码、JSP/JS 等 -> 请用 bin/rebuild.sh
# 说明：本脚本不执行 Maven，不改变 DOC_BASE 下的文件；按共享 Tomcat 约定，
#       若共享实例当前跑的是其他旧项目，stop.sh 会一并停掉，随后部署并启动当前项目。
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
echo "[restart] 第 1 步：停止共享 Tomcat 上的运行实例"
if ! "${SCRIPT_DIR}/stop.sh"; then
    echo "[restart] 停止失败，中止重启。"
    exit 1
fi
# 端口释放后稍作停顿，避免极少数情况下端口回收延迟
sleep 1
echo "[restart] 第 2 步：重新部署并启动当前项目（加载当前 env.sh 与现有 webapp / 运行时配置）"
if [ "${NO_WAIT}" -eq 1 ]; then
    "${SCRIPT_DIR}/start.sh" --no-wait
else
    "${SCRIPT_DIR}/start.sh"
fi
# @AI-End TRS2R 20261228 DeepSeek
