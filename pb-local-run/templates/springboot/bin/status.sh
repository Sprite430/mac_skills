#!/bin/bash
# @AI-Begin SBS9Q 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：status.sh —— 检查当前银行模块是否已启动并就绪
#
# 用法（在模块目录下执行）：
#   bin/status.sh
# 退出码（AI 与人工统一按退出码判断，不要只看文本）：
#   0 = 运行中且健康检查通过（就绪）
#   1 = 未运行
#   2 = 本模块未运行，端口被其他进程占用（或其他模块）
#   3 = 进程在运行但健康检查未通过（启动中或异常）
# 说明：本脚本只读，不修改任何文件与进程。
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

print_artifact_and_logs() {
    if [ -n "${APP_FILE}" ] && [ -f "${APP_FILE}" ]; then
        echo "可执行产物：${APP_FILE} ($(ls -lh "${APP_FILE}" | awk '{print $5}'))"
    else
        echo "可执行产物：不存在（期望 ${APP_HOME}/${APP_FILE_REL}；请执行 bin/rebuild.sh）"
    fi
    echo "标准输出日志：${OUT_LOG}"
    echo "应用日志    ：${APP_LOG_FILE}"
}

echo "==================== ${APP_NAME} 状态（Spring Boot 模式） ===================="

PID="$(app_pids | head -n 1 || true)"

if [ -n "${PID}" ]; then
    echo "运行状态：运行中"
    echo "PID     ：${PID}"
    echo "启动时间：$(ps -o lstart= -p "${PID}" 2>/dev/null | sed 's/^ *//')"
    echo "进程命令：$(ps -o command= -p "${PID}" 2>/dev/null | cut -c1-200)"
    PORT_PID="$(listening_pids "${APP_PORT}" | head -n 1 || true)"
    if [ -n "${PORT_PID}" ]; then
        echo "端口监听：${APP_PORT} 已监听 (PID ${PORT_PID})"
    else
        echo "端口监听：${APP_PORT} 未监听（进程可能仍在启动，或 env.sh 的 APP_PORT 与配置不一致）"
    fi
    HTTP_CODE="$(probe_http_code)"
    print_artifact_and_logs
    echo "访问地址：${PUBLIC_URL}"
    echo "=========================================================="
    if health_ok "${HTTP_CODE}"; then
        echo "健康检查：GET ${HEALTH_URL} -> HTTP ${HTTP_CODE}（就绪）"
        exit 0
    fi
    echo "健康检查：GET ${HEALTH_URL} -> HTTP ${HTTP_CODE:-000}（未就绪）"
    exit 3
fi

# 本模块进程不存在：检查端口是否被其他进程/其他银行模块占用
PORT_PID="$(listening_pids "${APP_PORT}" | head -n 1 || true)"
if [ -n "${PORT_PID}" ]; then
    echo "运行状态：本模块 ${APP_NAME} 未运行，但端口 ${APP_PORT} 被其他进程占用 (PID ${PORT_PID})"
    echo "占用进程：$(ps -o command= -p "${PORT_PID}" 2>/dev/null | cut -c1-240)"
    print_artifact_and_logs
    echo "=========================================================="
    echo "结论：退出码 2 —— 端口冲突，需确认占用者是否为同一项目的其他银行模块。"
    exit 2
fi

echo "运行状态：未运行"
print_artifact_and_logs
echo "=========================================================="
echo "结论：退出码 1 —— 未运行；可用 bin/start.sh 或 bin/rebuild.sh 启动。"
exit 1
# @AI-End SBS9Q 20261225 DeepSeek
