#!/bin/bash
# @AI-Begin TCS7K 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat）
# 文件名：start.sh —— 把当前项目部署到共享 Tomcat 并启动，等待登录页就绪
#
# 用法（在项目根目录下执行）：
#   bin/start.sh            部署并启动，等待健康检查通过才返回 0
#   bin/start.sh --no-wait  只执行 catalina.sh start，不等待就绪
# 退出码：
#   0 已在运行（当前项目）或启动成功且就绪；1 启动失败/超时/停止旧实例失败；2 端口被非 Tomcat 进程占用
#
# 共享实例冲突处理（按约定自动处理）：
#   - 共享 Tomcat 正在运行且 docBase 就是当前项目 → 幂等返回 0
#   - 共享 Tomcat 正在运行但部署的是其他项目 → 自动 stop.sh 停掉它，改写 docBase 指向当前项目再启动
#   - 端口被另一个 CATALINA_BASE 的 Tomcat（如 IDEA 启动的）占用：
#       若其 docBase 已是当前项目 → 视为已启动返回 0；否则自动停掉该 Tomcat 后再启动本项目
#   - 端口被非 Tomcat 进程占用 → 不自动停止任何进程，打印占用者并返回 2
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

NO_WAIT=0
if [ "${1:-}" = "--no-wait" ]; then
    NO_WAIT=1
fi

# 1) 前置校验：Tomcat 与 webapp 目录必须存在
if [ ! -x "${CATALINA_HOME}/bin/catalina.sh" ]; then
    echo "[start] 找不到 Tomcat：${CATALINA_HOME}/bin/catalina.sh（请检查 env.sh 的 CATALINA_HOME_PREFERRED）"
    exit 1
fi
if [ ! -d "${DOC_BASE}" ]; then
    echo "[start] webapp 目录不存在：${DOC_BASE}（请先执行 ${SCRIPT_DIR}/rebuild.sh，或检查 env.sh 的 DOC_BASE_REL）"
    exit 1
fi
mkdir -p "${LOCAL_LOG_DIR}"
OURS_NORM="$(norm_path "${DOC_BASE}")"

# 2) 运行态检查与冲突处理
BASE_PID="$(tomcat_base_pids | head -n 1 || true)"
if [ -n "${BASE_PID}" ]; then
    CUR_DOC="$(descriptor_docbase "${CATALINA_BASE}")"
    CUR_NORM="$(norm_path "${CUR_DOC}")"
    if [ -n "${CUR_DOC}" ] && [ "${CUR_NORM}" = "${OURS_NORM}" ]; then
        echo "${BASE_PID}" > "${CATALINA_PID}"
        echo "[start] ${PROJECT_NAME} 已在共享 Tomcat 上部署运行 (PID ${BASE_PID})，无需重复启动。"
        exit 0
    fi
    echo "[start] 共享 Tomcat（${CATALINA_BASE}）正在运行 (PID ${BASE_PID})，但部署的不是当前项目："
    echo "[start]   当前实例 docBase：${CUR_DOC:-（未配置 ${CONTEXT_FILE}）}"
    echo "[start]   当前项目 docBase：${DOC_BASE}"
    echo "[start] 按约定自动停止占用实例，再部署并启动当前项目 ..."
    if ! "${SCRIPT_DIR}/stop.sh"; then
        echo "[start] 自动停止占用实例失败，启动中止。"
        exit 1
    fi
    sleep 1
else
    PORT_PID="$(listening_pids "${TOMCAT_PORT}" | head -n 1 || true)"
    if [ -n "${PORT_PID}" ]; then
        if is_tomcat_pid "${PORT_PID}"; then
            OTHER_BASE="$(tomcat_base_of_pid "${PORT_PID}")"
            OTHER_DOC="$(descriptor_docbase "${OTHER_BASE}")"
            if [ -n "${OTHER_DOC}" ] && [ "$(norm_path "${OTHER_DOC}")" = "${OURS_NORM}" ]; then
                echo "[start] 检测到外部入口启动的 Tomcat (PID ${PORT_PID}, CATALINA_BASE=${OTHER_BASE}) 正在运行当前项目，无需重复启动。"
                exit 0
            fi
            echo "[start] 端口 ${TOMCAT_PORT} 被另一个 Tomcat 实例占用 (PID ${PORT_PID})："
            echo "[start]   CATALINA_BASE=${OTHER_BASE:-未知}，docBase=${OTHER_DOC:-未知}"
            echo "[start] 按约定自动停止该实例，再启动当前项目 ..."
            if ! "${SCRIPT_DIR}/stop.sh"; then
                echo "[start] 自动停止占用实例失败，启动中止。"
                exit 1
            fi
            sleep 1
        else
            echo "[start] 启动中止：端口 ${TOMCAT_PORT} 被非 Tomcat 进程占用 (PID ${PORT_PID})，不自动停止任何进程："
            echo "[start]   $(proc_cmd "${PORT_PID}" | cut -c1-240)"
            echo "[start] 请确认占用者来源并征得用户同意后再处理。"
            exit 2
        fi
    fi
fi

# 停止后确认没有残留的使用当前 CATALINA_BASE 的 Tomcat
if [ -n "$(tomcat_base_pids | head -n 1 || true)" ]; then
    echo "[start] 旧 Tomcat 实例仍未退出，启动中止。"
    exit 1
fi

# 3) 写入部署描述符，把共享实例的 docBase 指向当前项目；覆盖前备份旧描述符到项目 logs/
if [ ! -d "${CONFIG_DIR}" ]; then
    mkdir -p "${CONFIG_DIR}" 2>/dev/null || { echo "[start] 无法创建 ${CONFIG_DIR}"; exit 1; }
fi
if [ ! -w "${CONFIG_DIR}" ] && { [ ! -f "${CONTEXT_FILE}" ] || [ ! -w "${CONTEXT_FILE}" ]; }; then
    echo "[start] 没有写权限：${CONTEXT_FILE}"
    exit 1
fi
if [ -f "${CONTEXT_FILE}" ]; then
    cp -f "${CONTEXT_FILE}" "${PREVIOUS_CONTEXT_BACKUP}" 2>/dev/null || true
fi
if ! cat > "${CONTEXT_FILE}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<Context path="/${CONTEXT_NAME}" docBase="${DOC_BASE}" reloadable="false" debug="0" privileged="true" />
EOF
then
    echo "[start] 写入部署描述符失败：${CONTEXT_FILE}"
    exit 1
fi
echo "[start] 部署描述符：${CONTEXT_FILE} -> docBase=${DOC_BASE}"

# 4) 启动 Tomcat（catalina.sh start 会后台拉起并返回；退出码非 0 视为失败）
rm -f "${CATALINA_PID}"
export CATALINA_HOME CATALINA_BASE CATALINA_PID
if [ -n "${RESOLVED_JAVA_HOME}" ]; then
    export JAVA_HOME="${RESOLVED_JAVA_HOME}"
fi
export JAVA_OPTS="${TOMCAT_JAVA_OPTS}"
"${CATALINA_HOME}/bin/catalina.sh" start > "${LOCAL_LOG_DIR}/catalina-start.out" 2>&1
START_RC=$?
if [ "${START_RC}" -ne 0 ]; then
    echo "[start] catalina.sh start 失败 (exit=${START_RC})，输出如下："
    tail -n 30 "${LOCAL_LOG_DIR}/catalina-start.out" 2>/dev/null
    exit 1
fi
echo "[start] 已执行 catalina.sh start（CATALINA_BASE=${CATALINA_BASE}，JDK=${JAVA_HOME:-${JAVA_BIN}}）"

if [ "${NO_WAIT}" -eq 1 ]; then
    echo "[start] --no-wait：已跳过就绪等待，稍后用 ${SCRIPT_DIR}/status.sh 复查。"
    exit 0
fi

# 5) 等待就绪：轮询健康检查，同时检测 Tomcat 进程是否提前退出
ELAPSED=0
HTTP_CODE=""
PID=""
while [ "${ELAPSED}" -lt "${START_WAIT_SECONDS}" ]; do
    PID="$(tr -d '[:space:]' < "${CATALINA_PID}" 2>/dev/null || true)"
    if [ -z "${PID}" ]; then
        PID="$(tomcat_base_pids | head -n 1 || true)"
    fi
    if [ -z "${PID}" ] || ! kill -0 "${PID}" 2>/dev/null; then
        echo "[start] 启动失败：Tomcat 进程不存在或已退出。最近 catalina.out 输出："
        tail -n 30 "${CATALINA_OUT_FILE}" 2>/dev/null | cut -c1-240
        echo "[start] catalina.sh start 输出："
        tail -n 10 "${LOCAL_LOG_DIR}/catalina-start.out" 2>/dev/null | cut -c1-240
        rm -f "${CATALINA_PID}"
        exit 1
    fi
    HTTP_CODE="$(probe_http_code)"
    if health_ok "${HTTP_CODE}"; then
        echo "[start] 启动成功 (Tomcat PID=${PID})，用时约 ${ELAPSED}s，健康检查 HTTP ${HTTP_CODE}。"
        echo "[start] 访问地址：${PUBLIC_URL}"
        exit 0
    fi
    sleep 2
    ELAPSED=$((ELAPSED + 2))
done
echo "[start] 等待 ${START_WAIT_SECONDS}s 后 ${HEALTH_URL} 仍未就绪（最后 HTTP ${HTTP_CODE:-000}），Tomcat 进程 PID=${PID:-?} 仍存活。"
echo "[start] 请查看 ${SCRIPT_DIR}/logs.sh（catalina.out / localhost 日志），再执行 ${SCRIPT_DIR}/status.sh 复查。"
exit 1
# @AI-End TCS7K 20261225 DeepSeek
