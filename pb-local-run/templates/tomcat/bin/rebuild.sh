#!/bin/bash
# @AI-Begin TCR2P 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：tomcat（PB 3.0 以前，外部/共享 Tomcat）
# 文件名：rebuild.sh —— 重新编译当前项目，再部署到共享 Tomcat 启动（停止 → 编译 → 启动）
#
# 用法（在项目根目录下执行）：
#   bin/rebuild.sh            重新编译并部署启动，等待就绪
#   bin/rebuild.sh --no-wait  重新编译并 catalina.sh start，不等待就绪
# 退出码：0 编译成功且启动就绪（或 --no-wait 拉起成功）；非 0 = 停止失败、编译失败或启动失败
#
# 说明：
#   - 改完代码后统一用本脚本：第 1 步停止共享 Tomcat 实例（含占用者），第 2 步在项目根执行
#     mvn <MVN_EXTRA_ARGS> -DskipTests clean package，第 3 步写描述符并启动
#   - 老项目 pom 的 outputDirectory 通常直接指向 webapp（如 realware/WEB-INF/classes 或
#     target/realware/WEB-INF/classes），编译完成即已写入 DOC_BASE，无需手工拷贝
#   - 编译失败会立即报错返回，此时应用处于停止状态（不会拿旧进程冒充新包）
#   - Maven 参数通过 env.sh 的 MVN_EXTRA_ARGS 调整，例如：MVN_EXTRA_ARGS="-U" bin/rebuild.sh
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/env.sh"

NO_WAIT=0
if [ "${1:-}" = "--no-wait" ]; then
    NO_WAIT=1
elif [ -n "${1:-}" ]; then
    echo "[rebuild] 未知参数：$1"
    echo "[rebuild] 用法：bin/rebuild.sh [--no-wait]（Maven 参数请通过环境变量 MVN_EXTRA_ARGS 传入）"
    exit 2
fi

# 前置检查：Maven 与 pom 必须在，避免停了应用才发现无法编译
if ! command -v "${MVN_BIN}" >/dev/null 2>&1; then
    echo "[rebuild] 找不到 Maven：${MVN_BIN}（请检查 PATH 或 env.sh 的 MVN_BIN）"
    exit 1
fi
if [ ! -f "${PROJECT_HOME}/pom.xml" ]; then
    echo "[rebuild] 项目根目录没有 pom.xml：${PROJECT_HOME}"
    exit 1
fi

echo "[rebuild] 第 1 步：停止共享 Tomcat 上的运行实例（若在运行）"
if ! "${SCRIPT_DIR}/stop.sh"; then
    echo "[rebuild] 停止失败（端口被非 Tomcat 进程占用或进程无法终止），中止重新编译启动。"
    exit 1
fi

echo "[rebuild] 第 2 步：重新编译（mvn ${MVN_EXTRA_ARGS} -DskipTests clean package）"
cd "${PROJECT_HOME}" || { echo "[rebuild] 无法进入项目根目录 ${PROJECT_HOME}"; exit 1; }
# 让 Maven 与 Tomcat 使用同一套解析后的 JDK（老项目多为 JDK 8，pom source/target 可能是 1.6）
if [ -n "${RESOLVED_JAVA_HOME}" ]; then
    export JAVA_HOME="${RESOLVED_JAVA_HOME}"
fi
echo "[rebuild] 执行：${MVN_BIN} ${MVN_EXTRA_ARGS} -DskipTests clean package"
echo "[rebuild] 目录：${PROJECT_HOME}，JDK：${JAVA_HOME:-沿用环境}"
# shellcheck disable=SC2086
"${MVN_BIN}" ${MVN_EXTRA_ARGS} -DskipTests clean package
BUILD_EXIT=$?
if [ "${BUILD_EXIT}" -ne 0 ]; then
    echo "[rebuild] 编译失败 (exit=${BUILD_EXIT})，应用当前处于停止状态。"
    echo "[rebuild] 若为老项目多银行共用源码导致的无关编译错误，请把 Maven 报错原样反馈给用户，不要擅自改动其他银行代码。"
    exit "${BUILD_EXIT}"
fi
if [ ! -d "${DOC_BASE}" ]; then
    echo "[rebuild] 编译命令返回成功但 webapp 目录不存在：${DOC_BASE}"
    echo "[rebuild] 请检查 env.sh 的 DOC_BASE_REL，或根 pom 的 outputDirectory / webappDirectory / warSourceDirectory。"
    exit 1
fi
echo "[rebuild] 编译成功，webapp 目录：${DOC_BASE}"

echo "[rebuild] 第 3 步：部署并启动当前项目"
if [ "${NO_WAIT}" -eq 1 ]; then
    "${SCRIPT_DIR}/start.sh" --no-wait
else
    "${SCRIPT_DIR}/start.sh"
fi
# @AI-End TCR2P 20261225 DeepSeek
