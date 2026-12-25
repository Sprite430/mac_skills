#!/bin/bash
# @AI-Begin TCE8N 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat 部署 exploded webapp）
# 文件名：env.sh —— 启停脚本公共配置与探测函数，由同目录其他脚本 source，不单独执行
#
# 生成脚本时：只修改下面「必改：项目相关」一节并替换 __PROJECT__ 占位符；
# 其余脚本（start/stop/status/rebuild/logs）原样复制模板，不要逐项目改写逻辑。
#
# 共享实例模型：
#   - 本机多个 PB 2.x 老项目共用同一套 Tomcat（同一个 CATALINA_HOME/CATALINA_BASE），
#     通过 <CATALINA_BASE>/conf/Catalina/localhost/<CONTEXT_NAME>.xml 的 docBase 指向当前 webapp，
#     同一时刻只服务一个 docBase。
#   - start.sh 若发现共享实例正被其他项目占用，会先自动停止它，再把 docBase 切到本项目并启动。
# ============================================================================

# ------------------------------ 必改：项目相关 ------------------------------
# 项目显示名（用于日志/状态输出）
PROJECT_NAME="__PROJECT__"
# 部署上下文名：conf/Catalina/localhost/<CONTEXT_NAME>.xml 的文件名，URL 前缀 /<CONTEXT_NAME>
CONTEXT_NAME="realware"
# webapp 根目录（相对项目根），以根 pom 的 outputDirectory / webappDirectory / warSourceDirectory 判断：
#   贵州 GuiZhou_Server_Unity、新疆 XinJiang：realware（编译输出 realware/WEB-INF/classes）
#   海南 HaiNan_Server_Maven：target/realware（编译输出 target/realware/WEB-INF/classes）
DOC_BASE_REL="realware"
# 共享 Tomcat 安装目录（CATALINA_HOME）：按项目要求的 Tomcat 大版本，从本机
# /Users/zhangchengke/env/tomcat/apache-tomcat-<版本> 中选，可参考项目 .idea/workspace.xml 的
# APPLICATION_SERVER_NAME。本机现有 6.0.9 / 7.0.99 / 8.5.99 / 9.0.99。
CATALINA_HOME_PREFERRED="/Users/zhangchengke/env/tomcat/apache-tomcat-7.0.99"
# HTTP 端口：必须与 <CATALINA_BASE>/conf/server.xml 中 Connector port 一致
TOMCAT_PORT="8080"
# 就绪探针：该 URL 返回 HEALTH_OK_CODES 之一才判定启动成功（PB 登录页 login.do 返回 200）
HEALTH_PATH="/login.do"
HEALTH_OK_CODES="200"
# 首选 JDK（按 pom source/target 与项目说明选）。本机现有 1.6.0.jdk / jdk-1.8.jdk / openjdk-17.jdk；
# 老项目一般用 JDK 8；不存在时回退 调用方 JDK_HOME → $JAVA_HOME → /usr/libexec/java_home → PATH java
JAVA_HOME_PREFERRED="/Library/Java/JavaVirtualMachines/jdk-1.8.jdk/Contents/Home"

# ------------------------------ 可选：运行调优 ------------------------------
# Tomcat JVM 参数（作为 JAVA_OPTS 传给 catalina.sh）
TOMCAT_JAVA_OPTS="${TOMCAT_JAVA_OPTS:--Xms512m -Xmx2048m -Dfile.encoding=UTF-8 -Duser.timezone=Asia/Shanghai}"
# start.sh 等待就绪 / stop.sh 等待停机的最大秒数
START_WAIT_SECONDS="${START_WAIT_SECONDS:-120}"
STOP_WAIT_SECONDS="${STOP_WAIT_SECONDS:-30}"
# Maven：默认离线 -o（内网 Nexus 不通时走本地仓库）；需强制更新快照时以 MVN_EXTRA_ARGS="-U" 覆盖
MVN_BIN="${MVN_BIN:-mvn}"
MVN_EXTRA_ARGS="${MVN_EXTRA_ARGS--o}"

# ========================= 以下为通用路径与工具（一般不用改） =========================
# 项目根目录（bin 的上一级）
PROJECT_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# CATALINA_HOME：调用方覆盖优先，否则用上面的首选版本
CATALINA_HOME="${CATALINA_HOME:-${CATALINA_HOME_PREFERRED}}"
# 共享实例：CATALINA_BASE 默认就是安装目录本身（与人工共用同一个 Tomcat 一致）；
# 需要隔离演练时可用同名环境变量指定独立 CATALINA_BASE。
CATALINA_BASE="${CATALINA_BASE:-${CATALINA_HOME}}"
# 本项目 webapp 根目录（绝对路径，写入 realware.xml 的 docBase）
DOC_BASE="${DOC_BASE:-${PROJECT_HOME}/${DOC_BASE_REL}}"
PUBLIC_URL="http://127.0.0.1:${TOMCAT_PORT}/${CONTEXT_NAME}/"
HEALTH_URL="http://127.0.0.1:${TOMCAT_PORT}/${CONTEXT_NAME}${HEALTH_PATH}"
# 项目侧运行期状态统一放 <项目>/logs/（PID、catalina.sh start 输出、被覆盖前的描述符备份）
LOCAL_LOG_DIR="${PROJECT_HOME}/logs"
CATALINA_PID="${LOCAL_LOG_DIR}/tomcat.pid"
CONFIG_DIR="${CATALINA_BASE}/conf/Catalina/localhost"
CONTEXT_FILE="${CONFIG_DIR}/${CONTEXT_NAME}.xml"
CATALINA_OUT_FILE="${CATALINA_BASE}/logs/catalina.out"
PREVIOUS_CONTEXT_BACKUP="${LOCAL_LOG_DIR}/previous-${CONTEXT_NAME}.xml"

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

# 列出监听指定 TCP 端口的进程 PID
listening_pids() {
    lsof -nP -iTCP:"${1}" -sTCP:LISTEN -t 2>/dev/null | sort -u
}

# 输出某 PID 的完整命令行
proc_cmd() {
    ps -o command= -p "${1}" 2>/dev/null
}

# 判断 PID 是否为 Tomcat 进程（主类 org.apache.catalina.startup.Bootstrap）
is_tomcat_pid() {
    [ -n "${1:-}" ] || return 1
    proc_cmd "${1}" | grep -q "org.apache.catalina.startup.Bootstrap"
}

# 取某 Tomcat 进程的 CATALINA_BASE：优先 -Dcatalina.base，取不到回退 -Dcatalina.home
tomcat_base_of_pid() {
    local b
    b="$(proc_cmd "${1}" | tr ' ' '\n' | sed -n 's/^-Dcatalina\.base=//p' | head -n 1 | tr -d '"')"
    if [ -z "${b}" ]; then
        b="$(proc_cmd "${1}" | tr ' ' '\n' | sed -n 's/^-Dcatalina\.home=//p' | head -n 1 | tr -d '"')"
    fi
    printf '%s' "${b}"
}

# 列出使用当前 CATALINA_BASE 的 Tomcat 进程 PID（真正的共享实例）
tomcat_base_pids() {
    local marker=" -Dcatalina.base=${CATALINA_BASE} "
    ps -axo pid=,command= | awk -v b="${marker}" 'index($0, b) > 0 && index($0, "org.apache.catalina.startup.Bootstrap") > 0 {print $1}'
}

# 读取某 CATALINA_BASE 当前描述符里登记的 docBase（文件不存在或无该属性时输出空）
descriptor_docbase() {
    local f="${1}/conf/Catalina/localhost/${CONTEXT_NAME}.xml"
    [ -n "${1:-}" ] && [ -f "${f}" ] || return 0
    sed -nE 's/.*docBase="([^"]+)".*/\1/p' "${f}" | head -n 1
}

# 规范化目录真实路径（解析符号链接、macOS /tmp→/private/tmp、去掉末尾 /），用于比较 docBase 是否指向当前项目
norm_path() {
    local p="${1:-}"
    [ -n "${p}" ] || { printf ''; return 0; }
    p="${p%/}"
    if [ -d "${p}" ]; then
        (cd "${p}" 2>/dev/null && pwd -P) || printf '%s' "${p}"
    else
        printf '%s' "${p}"
    fi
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
# @AI-End TCE8N 20261225 DeepSeek
