#!/bin/bash
# @AI-Begin TCT4M 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat）
# 文件名：stop.sh —— 停止共享 Tomcat 上正在运行的实例
#
# 用法（在项目根目录下执行）：
#   bin/stop.sh
# 退出码：
#   0 已停止（含本来就未运行且端口空闲）；1 进程无法终止或端口仍被占用；2 未发现 Tomcat 但端口被非 Tomcat 进程占用
#
# 停止范围（按共享实例约定）：
#   - 使用当前 CATALINA_BASE 的 Tomcat 进程（无论其 docBase 是当前项目还是其他项目，都会停止并打印原部署）
#   - 监听 TOMCAT_PORT 的 Tomcat 进程（含 IDEA 等外部入口启动、其他 CATALINA_BASE 的实例）
#   - 端口被非 Tomcat 进程占用时不会停止它，只报告并返回 2
# 停止方式：SIGTERM 优雅停机，等待 STOP_WAIT_SECONDS 秒，超时再 SIGKILL；最后复查端口释放。
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

COLLECT=""
# 1) 使用当前 CATALINA_BASE 的 Tomcat
for p in $(tomcat_base_pids || true); do
    COLLECT="${COLLECT} ${p}"
done
# 2) 监听 TOMCAT_PORT 的 Tomcat（其他 CATALINA_BASE / 外部入口启动的实例）
FOREIGN_PID=""
for p in $(listening_pids "${TOMCAT_PORT}" || true); do
    if is_tomcat_pid "${p}"; then
        COLLECT="${COLLECT} ${p}"
    else
        FOREIGN_PID="${FOREIGN_PID} ${p}"
    fi
done
PIDS="$(printf '%s\n' ${COLLECT} | awk 'NF && !seen[$0]++' | tr '\n' ' ')"

if [ -z "$(printf '%s' "${PIDS}" | tr -d '[:space:]')" ]; then
    rm -f "${CATALINA_PID}"
    echo "[stop] ${PROJECT_NAME} 未在运行（未发现使用 ${CATALINA_BASE} 或监听端口 ${TOMCAT_PORT} 的 Tomcat 进程）。"
    if [ -n "$(printf '%s' "${FOREIGN_PID}" | tr -d '[:space:]')" ]; then
        echo "[stop] 注意：端口 ${TOMCAT_PORT} 被非 Tomcat 进程占用，不属于本脚本处理范围，不停止："
        for p in ${FOREIGN_PID}; do
            echo "[stop]   PID ${p}: $(proc_cmd "${p}" | cut -c1-220)"
        done
        exit 2
    fi
    exit 0
fi

OURS_NORM="$(norm_path "${DOC_BASE}")"
echo "[stop] 正在停止 Tomcat 进程：${PIDS}（SIGTERM 优雅停机，最多等待 ${STOP_WAIT_SECONDS}s）"
for p in ${PIDS}; do
    B="$(tomcat_base_of_pid "${p}")"
    D="$(descriptor_docbase "${B}")"
    echo "[stop]   PID ${p}  CATALINA_BASE=${B:-未知}"
    if [ -n "${D}" ] && [ "$(norm_path "${D}")" != "${OURS_NORM}" ]; then
        echo "[stop]   提示：该实例当前部署的是其他项目 docBase=${D}，按共享实例约定一并停止。"
    fi
done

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
rm -f "${CATALINA_PID}"

# 复查端口是否释放
LEFT="$(listening_pids "${TOMCAT_PORT}" | tr '\n' ' ')"
if [ -n "$(printf '%s' "${LEFT}" | tr -d '[:space:]')" ]; then
    echo "[stop] 警告：停止后端口 ${TOMCAT_PORT} 仍有进程监听，未释放："
    for p in ${LEFT}; do
        echo "[stop]   PID ${p}: $(proc_cmd "${p}" | cut -c1-220)"
    done
    echo "[stop] 若为非 Tomcat 进程，本脚本不会自动停止它。"
    exit 1
fi
echo "[stop] 已停止（耗时约 ${ELAPSED}s），端口 ${TOMCAT_PORT} 已释放。"
exit 0
# @AI-End TCT4M 20261225 DeepSeek
