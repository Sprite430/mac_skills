#!/bin/bash
# @AI-Begin SBT4M 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：stop.sh —— 停止当前银行模块应用
#
# 用法（在模块目录下执行）：
#   bin/stop.sh
# 退出码：
#   0 已停止（含本来就不在运行且端口空闲）；1 进程无法终止或端口未释放；2 本模块未运行但端口被其他进程占用
#
# 说明：
#   - 只停止本模块目录启动的 java 进程（-jar <模块目录>/...），不会误杀其他银行模块或同机其他服务
#   - 先发 SIGTERM 触发 Spring Boot 优雅停机，等待 STOP_WAIT_SECONDS 秒，超时再 SIGKILL
#   - 结束时清理 PID 文件并复查端口是否释放
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

PIDS="$(app_pids | awk 'NF && !seen[$0]++' | tr '\n' ' ')"

if [ -z "$(printf '%s' "${PIDS}" | tr -d '[:space:]')" ]; then
    rm -f "${PID_FILE}"
    echo "[stop] ${APP_NAME} 未在运行。"
    PORT_PID="$(listening_pids "${APP_PORT}" | head -n 1 || true)"
    if [ -n "${PORT_PID}" ]; then
        echo "[stop] 注意：端口 ${APP_PORT} 被其他进程占用 (PID ${PORT_PID})，不属于本模块 ${APP_NAME}，不处理："
        echo "[stop]   $(ps -o command= -p "${PORT_PID}" 2>/dev/null | cut -c1-240)"
        exit 2
    fi
    exit 0
fi

echo "[stop] 正在停止 ${APP_NAME}：PID ${PIDS}（SIGTERM 优雅停机，最多等待 ${STOP_WAIT_SECONDS}s）"
for p in ${PIDS}; do
    kill "${p}" 2>/dev/null || true
done

# 等待进程退出
ELAPSED=0
REMAIN=""
while [ "${ELAPSED}" -lt "${STOP_WAIT_SECONDS}" ]; do
    REMAIN=""
    for p in ${PIDS}; do
        if kill -0 "${p}" 2>/dev/null; then
            REMAIN="${REMAIN} ${p}"
        fi
    done
    if [ -z "${REMAIN}" ]; then
        break
    fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
done

# 超时强制终止
if [ -n "${REMAIN}" ]; then
    echo "[stop] ${STOP_WAIT_SECONDS}s 内未退出，执行强制终止 SIGKILL：${REMAIN}"
    for p in ${REMAIN}; do
        kill -9 "${p}" 2>/dev/null || true
    done
    sleep 1
fi
rm -f "${PID_FILE}"

# 复查端口释放
LEFT="$(listening_pids "${APP_PORT}" | tr '\n' ' ')"
if [ -n "$(printf '%s' "${LEFT}" | tr -d '[:space:]')" ]; then
    echo "[stop] 停止后端口 ${APP_PORT} 仍有进程监听，请手工检查："
    for p in ${LEFT}; do
        echo "[stop]   PID ${p}: $(ps -o command= -p "${p}" 2>/dev/null | cut -c1-220)"
    done
    exit 1
fi
echo "[stop] 已停止（耗时约 ${ELAPSED}s），端口 ${APP_PORT} 已释放。"
exit 0
# @AI-End SBT4M 20261225 DeepSeek
