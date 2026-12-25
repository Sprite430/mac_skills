#!/bin/bash
# @AI-Begin SBE8N 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：env.sh —— 启停脚本公共配置，由同目录其他脚本 source，不单独执行
#
# 生成脚本时：只修改下面「必改：项目相关」一节并替换 __MODULE__ 占位符；
# 其余脚本（start/stop/status/rebuild/logs）原样复制模板，不要逐项目改写逻辑。
# ============================================================================

# ------------------------------ 必改：项目相关 ------------------------------
# 银行模块名（= 模块目录名；用于日志/状态文件名与显示）
APP_NAME="__MODULE__"
# mvn -pl 使用的模块名（根 pom <modules> 里的名字，通常与目录名一致）
MODULE_NAME="__MODULE__"
# 可执行产物：相对模块目录的路径。pom <finalName> 固定时写精确路径（如 target/realware.war）；
# finalName 含时间戳等动态段时写通配符（如 target/abc-*-*.war），运行时自动取最新匹配的产物。
APP_FILE_REL="target/realware.war"
# 应用 HTTP 端口与上下文：取自模块 application.yml 的 server.port / server.servlet.context-path
APP_PORT="9090"
CONTEXT_PATH="realware"
# 就绪探针：该 URL 返回 HEALTH_OK_CODES 之一才判定启动成功（默认 PB 登录页 login.do 返回 200）
HEALTH_PATH="/login.do"
HEALTH_OK_CODES="200"
# 首选 JDK（按项目要求二选一：pom maven.compiler.source / java.version）。本机不存在时依次回退：
# 调用方 JDK_HOME → $JAVA_HOME → /usr/libexec/java_home → PATH 中的 java
JAVA_HOME_PREFERRED="/Library/Java/JavaVirtualMachines/jdk-1.8.jdk/Contents/Home"

# ------------------------------ 可选：运行调优 ------------------------------
# JVM 参数：大 classpath 下放大 CodeCache，避免默认 128m 偏小导致 JIT 被禁用
JAVA_OPTS="${JAVA_OPTS:--Xms1g -Xmx3g -XX:ReservedCodeCacheSize=512m -Duser.timezone=Asia/Shanghai -Dfile.encoding=UTF-8}"
# start.sh 等待就绪 / stop.sh 等待优雅停机的最大秒数
START_WAIT_SECONDS="${START_WAIT_SECONDS:-120}"
STOP_WAIT_SECONDS="${STOP_WAIT_SECONDS:-30}"
# Maven：默认离线 -o（内网 Nexus 不通时走本地仓库）；需强制更新快照时以 MVN_EXTRA_ARGS="-U" 覆盖
MVN_BIN="${MVN_BIN:-mvn}"
MVN_EXTRA_ARGS="${MVN_EXTRA_ARGS--o}"
# 应用自身 logback 日志（logs.sh app 使用；相对模块目录，由应用启动时生成）
APP_LOG_REL="logs/realware/info.log"

# ========================= 以下为通用路径与工具（一般不用改） =========================
# 模块目录（bin 的上一级）与项目根目录（模块的上一级）
APP_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_HOME="$(cd "${APP_HOME}/.." && pwd)"
# 运行期状态文件统一落在 <模块>/logs/（PID、标准输出、应用日志）
LOG_DIR="${APP_HOME}/logs"
PID_FILE="${LOG_DIR}/${APP_NAME}.pid"
OUT_LOG="${LOG_DIR}/${APP_NAME}.out"
APP_LOG_FILE="${APP_HOME}/${APP_LOG_REL}"
PUBLIC_URL="http://127.0.0.1:${APP_PORT}/${CONTEXT_PATH}/"
HEALTH_URL="http://127.0.0.1:${APP_PORT}/${CONTEXT_PATH}${HEALTH_PATH}"

# 解析可执行产物绝对路径：精确路径直接返回；通配符取修改时间最新的匹配文件，排除 Spring Boot 留存的 *.original
resolve_app_file() {
    local pattern="${APP_HOME}/${APP_FILE_REL}"
    if [ -f "${pattern}" ]; then
        printf '%s' "${pattern}"
        return 0
    fi
    local f newest="" newest_t=0 t
    for f in ${pattern}; do
        [ -f "${f}" ] || continue
        case "${f}" in
            *.original) continue ;;
        esac
        t="$(stat -f %m "${f}" 2>/dev/null || stat -c %Y "${f}" 2>/dev/null || echo 0)"
        if [ "${t}" -ge "${newest_t}" ]; then
            newest="${f}"
            newest_t="${t}"
        fi
    done
    printf '%s' "${newest}"
}
APP_FILE="$(resolve_app_file)"

# 解析 JDK：JDK_HOME(调用方显式指定) → JAVA_HOME_PREFERRED → $JAVA_HOME → /usr/libexec/java_home → PATH
RESOLVED_JAVA_HOME=""
JAVA_BIN=""
if [ -n "${JDK_HOME:-}" ] && [ -x "${JDK_HOME}/bin/java" ]; then
    RESOLVED_JAVA_HOME="${JDK_HOME}"
elif [ -n "${JAVA_HOME_PREFERRED}" ] && [ -x "${JAVA_HOME_PREFERRED}/bin/java" ]; then
    RESOLVED_JAVA_HOME="${JAVA_HOME_PREFERRED}"
elif [ -n "${JAVA_HOME:-}" ] && [ -x "${JAVA_HOME}/bin/java" ]; then
    RESOLVED_JAVA_HOME="${JAVA_HOME}"
elif [ -x /usr/libexec/java_home ]; then
    _JH="$(/usr/libexec/java_home 2>/dev/null || true)"
    if [ -n "${_JH}" ] && [ -x "${_JH}/bin/java" ]; then
        RESOLVED_JAVA_HOME="${_JH}"
    fi
fi
if [ -n "${RESOLVED_JAVA_HOME}" ]; then
    JAVA_BIN="${RESOLVED_JAVA_HOME}/bin/java"
fi
if [ -z "${JAVA_BIN}" ]; then
    JAVA_BIN="$(command -v java 2>/dev/null || echo java)"
fi

# 列出本模块应用的 java 进程 PID：命令行含 "-jar <模块目录>/..." 且可执行文件是 java。
# 以模块目录为锚点而非具体产物名，兼容动态 finalName 以及产物被重新构建替换后的存量进程。
app_pids() {
    local anchor="-jar ${APP_HOME}/"
    ps -axo pid=,command= | awk -v a="${anchor}" 'index($0, a) > 0 && $2 ~ /(^|\/)java$/ {print $1}'
}

# 列出监听指定 TCP 端口的进程 PID
listening_pids() {
    lsof -nP -iTCP:"${1}" -sTCP:LISTEN -t 2>/dev/null | sort -u
}

# 探测健康检查 URL，只输出 HTTP 状态码；连接不上时 curl 输出 000
probe_http_code() {
    curl -s -o /dev/null -m 5 -w '%{http_code}' "${HEALTH_URL}" 2>/dev/null || true
}

# 判断 HTTP 状态码是否在 HEALTH_OK_CODES（空格分隔的允许列表）中
health_ok() {
    case " ${HEALTH_OK_CODES} " in
        *" ${1:-000} "*) return 0 ;;
        *) return 1 ;;
    esac
}
# @AI-End SBE8N 20261225 DeepSeek
