#!/usr/bin/env bash
# ============================================================
#  macOS 一键编译入口（Finder 中双击本文件即可在“终端”运行）
#
#  实际逻辑全部位于同目录的 compile.sh，macOS / Linux 共用一套，
#  避免两个脚本内容不同步。双击运行时终端窗口会在结束后停留，
#  方便查看编译结果。
#
#  用法：./compile.command [keep|clean|watch]
# ============================================================

set -u
cd "$(dirname "$0")" || exit 1

# 标记为图形界面启动：让 compile.sh / clean.sh 结束后等待回车
export LATEX_SCRIPT_RELAUNCHED=1

exec bash ./compile.sh "$@"
