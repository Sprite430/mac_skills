#!/bin/bash
# @AI-Begin TCS9Q 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat）
# 文件名：status.sh —— 检查当前项目是否已在共享 Tomcat 上启动并就绪
#
# 用法（在项目根目录下执行）：
#   bin/status.sh
# 退出码（AI 与人工统一按退出码判断，不要只看端口）：
#   0 = 当前项目正在运行且健康检查通过（就绪）
#   1 = 未运行（共享实例与端口都空闲）
#   2 = 共享 Tomcat 正在运行但部署的是其他项目 / 端口被其他 Tomcat 或非 Tomcat 进程占用（当前项目未启动）
#   3 = 当前项目已部署在运行中的 Tomcat 上，但健康检查未通过（启动中或异常）
# 说明：本脚本只读，不修改任何文件与进程。
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

print_artifact_and_logs() {
    if [ -d "${DOC_BASE}" ]; then
        echo "webapp 目录：${DOC_BASE}（存在）"
    else
        echo "webapp 目录：${DOC_BASE}（不存在，请先 bin/rebuild.sh 或检查 env.sh 的 DOC_BASE_REL）"
    fi
    echo "Tomcat 日志：${CATALINA_OUT_FILE}（也可用 bin/logs.sh）"
    echo "托管 PID 文件：${CATALINA_PID}"
}

# 输出健康检查结果并给出对应退出码（调用前已确认当前项目部署在 PID 为 $1 的 Tomcat 上）
report_health() {
    local pid="$1"
    local port_pid code
    port_pid="$(listening_pids "${TOMCAT_PORT}" | head -n 1 || true)"
    if [ -n "${port_pid}" ]; then
        echo "端口监听：${TOMCAT_PORT} 已监听 (PID ${port_pid})"
    else
        echo "端口监听：${TOMCAT_PORT} 未监听（实例可能仍在启动，或 env.sh 的 TOMCAT_PORT 与 server.xml 不一致）"
    fi
    code="$(probe_http_code)"
    print_artifact_and_logs
    echo "访问地址：${PUBLIC_URL}"
    echo "=========================================================="
    if health_ok "${code}"; then
        echo "健康检查：GET ${HEALTH_URL} -> HTTP ${code}（就绪）"
        return 0
    fi
    echo "健康检查：GET ${HEALTH_URL} -> HTTP ${code:-000}（未就绪）"
    return 3
}

echo "==================== ${PROJECT_NAME} 状态（Tomcat 模式，共享实例） ===================="
OURS_NORM="$(norm_path "${DOC_BASE}")"
BASE_PID="$(tomcat_base_pids | head -n 1 || true)"

if [ -n "${BASE_PID}" ]; then
    echo "运行状态：共享 Tomcat 实例运行中"
    echo "Tomcat PID：${BASE_PID}"
    echo "启动时间  ：$(ps -o lstart= -p "${BASE_PID}" 2>/dev/null | sed 's/^ *//')"
    echo "CATALINA_HOME：${CATALINA_HOME}"
    echo "CATALINA_BASE：${CATALINA_BASE}"
    CUR_DOC="$(descriptor_docbase "${CATALINA_BASE}")"
    echo "当前部署 docBase：${CUR_DOC:-（无 ${CONTEXT_FILE}）}"
    if [ -n "${CUR_DOC}" ] && [ "$(norm_path "${CUR_DOC}")" = "${OURS_NORM}" ]; then
        echo "部署项目：当前项目 ${PROJECT_NAME}"
        if report_health "${BASE_PID}"; then
            exit 0
        fi
        exit 3
    fi
    echo "部署项目：不是当前项目（当前项目 docBase=${DOC_BASE}）"
    print_artifact_and_logs
    echo "=========================================================="
    echo "结论：退出码 2 —— 当前项目未启动，共享实例被其他项目占用。可直接执行 bin/start.sh（会自动停止占用实例并部署当前项目）。"
    exit 2
fi

# 没有使用当前 CATALINA_BASE 的 Tomcat：检查端口是否被其他实例占用
PORT_PID="$(listening_pids "${TOMCAT_PORT}" | head -n 1 || true)"
if [ -n "${PORT_PID}" ]; then
    if is_tomcat_pid "${PORT_PID}"; then
        OTHER_BASE="$(tomcat_base_of_pid "${PORT_PID}")"
        OTHER_DOC="$(descriptor_docbase "${OTHER_BASE}")"
        echo "运行状态：未通过当前 CATALINA_BASE 运行；端口 ${TOMCAT_PORT} 被另一个 Tomcat 实例占用"
        echo "占用实例：PID ${PORT_PID}，CATALINA_BASE=${OTHER_BASE:-未知}，docBase=${OTHER_DOC:-未知}"
        if [ -n "${OTHER_DOC}" ] && [ "$(norm_path "${OTHER_DOC}")" = "${OURS_NORM}" ]; then
            echo "部署项目：当前项目 ${PROJECT_NAME}（外部入口启动，非本脚本托管）"
            if report_health "${PORT_PID}"; then
                exit 0
            fi
            exit 3
        fi
        print_artifact_and_logs
        echo "=========================================================="
        echo "结论：退出码 2 —— 当前项目未启动，端口被其他 Tomcat 项目占用。可执行 bin/start.sh（会自动停止该实例并部署当前项目）。"
        exit 2
    fi
    echo "运行状态：当前项目未运行；端口 ${TOMCAT_PORT} 被非 Tomcat 进程占用 (PID ${PORT_PID})"
    echo "占用进程：$(proc_cmd "${PORT_PID}" | cut -c1-240)"
    print_artifact_and_logs
    echo "=========================================================="
    echo "结论：退出码 2 —— 端口冲突，本脚本不会自动停止非 Tomcat 进程，请先确认占用者。"
    exit 2
fi

echo "运行状态：未运行（无使用 ${CATALINA_BASE} 的 Tomcat 进程，端口 ${TOMCAT_PORT} 空闲）"
print_artifact_and_logs
echo "=========================================================="
echo "结论：退出码 1 —— 未运行；可用 bin/start.sh 或 bin/rebuild.sh 启动。"
exit 1
# @AI-End TCS9Q 20261225 DeepSeek
