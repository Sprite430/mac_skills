#!/bin/bash
# @AI-Begin SBL6W 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：logs.sh —— 查看当前银行模块日志（辅助脚本）
#
# 用法（在模块目录下执行）：
#   bin/logs.sh            标准输出/错误日志（<模块>/logs/<APP_NAME>.out）最后 100 行
#   bin/logs.sh 300        标准输出最后 300 行
#   bin/logs.sh -f         持续跟踪标准输出日志（Ctrl+C 退出）
#   bin/logs.sh app        应用 logback 日志（logs/realware/info.log）最后 100 行
#   bin/logs.sh app 300    应用日志最后 300 行
#   bin/logs.sh app -f     持续跟踪应用日志
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

TARGET="out"
FOLLOW=0
LINES=100
for arg in "$@"; do
    case "${arg}" in
        -f|--follow) FOLLOW=1 ;;
        app|out)     TARGET="${arg}" ;;
        ''|*[!0-9]*) echo "[logs] 忽略无法识别的参数：${arg}" ;;
        *)           LINES="${arg}" ;;
    esac
done

if [ "${TARGET}" = "app" ]; then
    LOG_FILE_PATH="${APP_LOG_FILE}"
else
    LOG_FILE_PATH="${OUT_LOG}"
fi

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
# @AI-End SBL6W 20261225 DeepSeek
