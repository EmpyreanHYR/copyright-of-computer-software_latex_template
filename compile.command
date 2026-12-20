#!/bin/sh
# ============================================================
#  macOS 一键编译入口（Finder 中双击本文件即可在“终端”运行）
#
#  实际逻辑全部位于同目录的 compile.sh，macOS / Linux 共用一套，
#  避免两个脚本内容不同步。双击运行时终端窗口会在结束后停留，
#  方便查看编译结果。
#
#  用法：./compile.command [keep|clean|watch]
#  没有执行权限或被 macOS 拦截时，在项目目录终端运行：
#        sh compile.command [keep|clean|watch]
#  首次通过 sh 启动会恢复执行权限并清理本模板脚本的下载隔离标记。
# ============================================================

set -u

case "$0" in
	*/*) SCRIPT_PATH=${0%/*} ;;
	*)   SCRIPT_PATH=. ;;
esac
SCRIPT_DIR="$(CDPATH= cd -P "$SCRIPT_PATH" && pwd)" || exit 1

# 标记为图形界面启动：让 compile.sh / clean.sh 结束后等待回车
export LATEX_SCRIPT_RELAUNCHED=1

exec sh "$SCRIPT_DIR/compile.sh" "$@"
