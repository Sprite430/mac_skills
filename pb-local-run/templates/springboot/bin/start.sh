#!/bin/bash
# @AI-Begin SBS7K 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：start.sh —— 后台启动当前银行模块，并等待健康检查通过
#
# 用法（在模块目录下执行）：
#   bin/start.sh            后台启动并等待就绪（健康检查通过才返回 0）
#   bin/start.sh --no-wait  只拉起进程，不等待就绪
# 退出码：
#   0 已在运行（幂等）或启动成功且就绪；1 启动失败/等待超时；2 端口被其他进程占用
#
# 说明：
#   - 幂等：按模块目录匹配到本模块 java 进程时直接返回 0，不重复启动，并同步 PID 文件
#   - 工作目录固定为模块目录，应用日志按相对路径落入 <模块>/logs/
#   - 标准输出/错误写入 <模块>/logs/<APP_NAME>.out（每次启动覆盖）
#   - 端口被非本模块进程占用时不自动停止任何进程，只报告占用者并以退出码 2 返回
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

NO_WAIT=0
if [ "${1:-}" = "--no-wait" ]; then
    NO_WAIT=1
fi

mkdir -p "${LOG_DIR}"

# 1) 幂等检查：本模块应用是否已在运行
RUNNING_PID="$(app_pids | head -n 1 || true)"
if [ -n "${RUNNING_PID}" ]; then
    echo "${RUNNING_PID}" > "${PID_FILE}"
    echo "[start] ${APP_NAME} 已在运行 (PID ${RUNNING_PID})，无需重复启动。"
    exit 0
fi
# PID 文件残留但已无对应本模块进程 → 清理，避免后续误判
if [ -f "${PID_FILE}" ]; then
    rm -f "${PID_FILE}"
fi

# 2) 产物校验
if [ -z "${APP_FILE}" ] || [ ! -f "${APP_FILE}" ]; then
    echo "[start] 未找到可执行产物：${APP_HOME}/${APP_FILE_REL}"
    echo "[start] 请先执行 ${SCRIPT_DIR}/rebuild.sh 重新编译并启动。"
    exit 1
fi

# 3) 端口冲突检查：本模块进程不存在但端口已被监听 → 其他程序/其他银行模块占用，不自动停止
PORT_PID="$(listening_pids "${APP_PORT}" | head -n 1 || true)"
if [ -n "${PORT_PID}" ]; then
    echo "[start] 启动中止：端口 ${APP_PORT} 已被其他进程占用 (PID ${PORT_PID})，不是本模块的 ${APP_NAME}。"
    echo "[start] 占用进程：$(ps -o command= -p "${PORT_PID}" 2>/dev/null | cut -c1-240)"
    echo "[start] 请确认占用者来源（同一项目其他银行模块/残留进程/其他软件）并征得用户同意后再处理，本脚本不会自动停止它。"
    exit 2
fi

# 4) 后台启动（nohup 脱离终端；标准输出与错误统一写入 OUT_LOG）
cd "${APP_HOME}" || { echo "[start] 无法进入模块目录 ${APP_HOME}"; exit 1; }
: > "${OUT_LOG}"
# shellcheck disable=SC2086
nohup "${JAVA_BIN}" ${JAVA_OPTS} -jar "${APP_FILE}" >> "${OUT_LOG}" 2>&1 &
NEW_PID=$!
echo "${NEW_PID}" > "${PID_FILE}"
echo "[start] 已拉起进程 PID=${NEW_PID}"
echo "[start] JDK：${JAVA_BIN}"
echo "[start] 产物：${APP_FILE}"
echo "[start] 应用输出日志：${OUT_LOG}"

# 5) 等待就绪：轮询健康检查，同时监测进程是否提前退出
if [ "${NO_WAIT}" -eq 1 ]; then
    echo "[start] --no-wait：已跳过就绪等待，稍后用 ${SCRIPT_DIR}/status.sh 复查。"
    exit 0
fi
ELAPSED=0
HTTP_CODE=""
while [ "${ELAPSED}" -lt "${START_WAIT_SECONDS}" ]; do
    if ! kill -0 "${NEW_PID}" 2>/dev/null; then
        echo "[start] 启动失败：进程已退出，最近输出如下："
        tail -n 30 "${OUT_LOG}" 2>/dev/null | cut -c1-240
        rm -f "${PID_FILE}"
        exit 1
    fi
    HTTP_CODE="$(probe_http_code)"
    if health_ok "${HTTP_CODE}"; then
        echo "[start] 启动成功 (PID=${NEW_PID})，用时约 ${ELAPSED}s，健康检查 HTTP ${HTTP_CODE}。"
        echo "[start] 访问地址：${PUBLIC_URL}"
        exit 0
    fi
    sleep 2
    ELAPSED=$((ELAPSED + 2))
done
echo "[start] 等待 ${START_WAIT_SECONDS}s 后 ${HEALTH_URL} 仍未就绪（最后 HTTP ${HTTP_CODE:-000}），进程仍存活 PID=${NEW_PID}。"
echo "[start] 请查看日志：${OUT_LOG}（或 ${SCRIPT_DIR}/logs.sh），再执行 ${SCRIPT_DIR}/status.sh 复查。"
exit 1
# @AI-End SBS7K 20261225 DeepSeek
