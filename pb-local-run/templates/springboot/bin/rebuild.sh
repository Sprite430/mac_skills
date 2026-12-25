#!/bin/bash
# @AI-Begin SBR2P 20261225 DeepSeek
# ============================================================================
# pb-local-run 标准脚本 | 模式：springboot（PB 3.0 及以后，Spring Boot 银行模块）
# 文件名：rebuild.sh —— 重新编译当前银行模块，然后启动（停止 → 编译 → 启动）
#
# 用法（在模块目录下执行）：
#   bin/rebuild.sh            重新编译并启动，等待就绪
#   bin/rebuild.sh --no-wait  重新编译并拉起进程，不等待就绪
# 退出码：0 编译成功且启动就绪（或 --no-wait 拉起成功）；非 0 = 停止失败、编译失败或启动失败
#
# 说明：
#   - 改完代码后统一用本脚本：第 1 步停止旧实例，第 2 步在项目根执行
#     mvn <MVN_EXTRA_ARGS> -DskipTests -pl <银行模块> -am clean package（-am 会一并构建依赖的 common）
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

# 前置检查：Maven 必须在，避免停了应用才发现无法编译
if ! command -v "${MVN_BIN}" >/dev/null 2>&1; then
    echo "[rebuild] 找不到 Maven：${MVN_BIN}（请检查 PATH 或 env.sh 的 MVN_BIN）"
    exit 1
fi
if [ ! -f "${PROJECT_HOME}/pom.xml" ]; then
    echo "[rebuild] 项目根目录没有 pom.xml：${PROJECT_HOME}"
    exit 1
fi

echo "[rebuild] 第 1 步：停止当前应用"
if ! "${SCRIPT_DIR}/stop.sh"; then
    echo "[rebuild] 停止失败（端口被非本模块进程占用或进程无法终止），中止重新编译启动。"
    exit 1
fi

echo "[rebuild] 第 2 步：重新编译（-pl ${MODULE_NAME} -am）"
cd "${PROJECT_HOME}" || { echo "[rebuild] 无法进入项目根目录 ${PROJECT_HOME}"; exit 1; }
# 让 Maven 与普通 java 命令使用同一套解析后的 JDK
if [ -n "${RESOLVED_JAVA_HOME}" ]; then
    export JAVA_HOME="${RESOLVED_JAVA_HOME}"
fi
echo "[rebuild] 执行：${MVN_BIN} ${MVN_EXTRA_ARGS} -DskipTests -pl ${MODULE_NAME} -am clean package"
echo "[rebuild] 目录：${PROJECT_HOME}，JDK：${JAVA_HOME:-沿用环境}"
# shellcheck disable=SC2086
"${MVN_BIN}" ${MVN_EXTRA_ARGS} -DskipTests -pl "${MODULE_NAME}" -am clean package
BUILD_EXIT=$?
if [ "${BUILD_EXIT}" -ne 0 ]; then
    echo "[rebuild] 编译失败 (exit=${BUILD_EXIT})，应用当前处于停止状态。"
    exit "${BUILD_EXIT}"
fi

# 编译后重新解析产物（兼容 finalName 含时间戳的通配符配置）
APP_FILE="$(resolve_app_file)"
if [ -z "${APP_FILE}" ] || [ ! -f "${APP_FILE}" ]; then
    echo "[rebuild] 编译命令返回成功但未找到产物：${APP_HOME}/${APP_FILE_REL}"
    echo "[rebuild] 请检查 env.sh 的 APP_FILE_REL 或模块 pom 的 finalName / packaging / spring-boot-maven-plugin。"
    exit 1
fi
echo "[rebuild] 编译成功：${APP_FILE} ($(ls -lh "${APP_FILE}" | awk '{print $5}'))"

echo "[rebuild] 第 3 步：启动应用"
if [ "${NO_WAIT}" -eq 1 ]; then
    "${SCRIPT_DIR}/start.sh" --no-wait
else
    "${SCRIPT_DIR}/start.sh"
fi
# @AI-End SBR2P 20261225 DeepSeek
