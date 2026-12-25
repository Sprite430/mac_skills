#!/bin/bash
# @AI-Begin TCL6W 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat）
# 文件名：logs.sh —— 查看共享 Tomcat 日志（辅助脚本）
#
# 用法（在项目根目录下执行）：
#   bin/logs.sh              查看 catalina.out 最后 100 行（Tomcat 主日志）
#   bin/logs.sh 300          查看 catalina.out 最后 300 行
#   bin/logs.sh -f           持续跟踪 catalina.out（Ctrl+C 退出）
#   bin/logs.sh localhost    查看最新的 localhost.<日期>.log（应用部署/上下文错误）
#   bin/logs.sh localhost -f 持续跟踪最新 localhost 日志
#   bin/logs.sh start        查看最近一次 catalina.sh start 的输出（启动脚本层面报错）
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

TARGET="catalina"
FOLLOW=0
LINES=100
for arg in "$@"; do
    case "${arg}" in
        -f|--follow) FOLLOW=1 ;;
        catalina|localhost|start) TARGET="${arg}" ;;
        ''|*[!0-9]*) echo "[logs] 忽略无法识别的参数：${arg}" ;;
        *)           LINES="${arg}" ;;
    esac
done

LOG_BASE="${CATALINA_BASE}/logs"
LOG_FILE_PATH=""
case "${TARGET}" in
    catalina)
        LOG_FILE_PATH="${CATALINA_OUT_FILE}"
        ;;
    localhost)
        LOG_FILE_PATH="$(ls -t "${LOG_BASE}"/localhost.[0-9]*.log 2>/dev/null | head -n 1 || true)"
        if [ -z "${LOG_FILE_PATH}" ]; then
            echo "[logs] 未找到 localhost.<日期>.log：${LOG_BASE}"
            exit 1
        fi
        ;;
    start)
        LOG_FILE_PATH="${LOCAL_LOG_DIR}/catalina-start.out"
        ;;
esac

if [ ! -f "${LOG_FILE_PATH}" ]; then
    echo "[logs] 日志文件不存在：${LOG_FILE_PATH}"
    exit 1
fi

if [ "${FOLLOW}" -eq 1 ]; then
    echo "[logs] 跟踪 ${LOG_FILE_PATH}（Ctrl+C 退出）"
    exec tail -n "${LINES}" -f "${LOG_FILE_PATH}"
fi
echo "[logs] ${LOG_FILE_PATH} 最后 ${LINES} 行："
tail -n "${LINES}" "${LOG_FILE_PATH}"
# @AI-End TCL6W 20261225 DeepSeek
