#!/bin/sh
# ============================================================
#  Linux/macOS 清理 LaTeX 编译中间文件（保留 PDF 与源码）
#
#  用法：
#    ./clean.sh            清理中间文件（保留 PDF）
#    ./clean.sh --all      彻底清理（连 PDF 一起删除）
#    ./clean.sh -h         显示帮助
#
#  没有执行权限时可直接运行：
#    sh clean.sh [选项]
#
#  图形界面中可右键本文件 -> “以程序运行”，脚本会自动打开
#  终端窗口运行，结束后等待回车。
#
#  说明：无需 latexmk，按常见 LaTeX 产物扩展名直接清理；
#        同时清理 \include 生成的 texfile/*.aux 等分章文件。
# ============================================================

set -u

case "$0" in
	*/*) SCRIPT_PATH=${0%/*} ;;
	*)   SCRIPT_PATH=. ;;
esac
SCRIPT_DIR="$(CDPATH= cd -P "$SCRIPT_PATH" && pwd)" || exit 1
SCRIPT_NAME=${0##*/}
cd "$SCRIPT_DIR" || exit 1

if [ -t 1 ]; then
	C_INFO="$(printf '\033[36m')"
	C_OK="$(printf '\033[32m')"
	C_ERR="$(printf '\033[31m')"
	C_RESET="$(printf '\033[0m')"
else
	C_INFO=; C_OK=; C_ERR=; C_RESET=
fi
info()  { printf '%s==> %s%s\n' "$C_INFO" "$*" "$C_RESET"; }
ok()    { printf '%s[OK] %s%s\n' "$C_OK" "$*" "$C_RESET"; }
error() { printf '%s[错误] %s%s\n' "$C_ERR" "$*" "$C_RESET" >&2; }

# ---------- 修复新设备或传输后丢失的启动属性 ----------
repair_launch_properties() {
	_fixed=0
	for _file in "$SCRIPT_DIR/compile.sh" "$SCRIPT_DIR/clean.sh" \
	             "$SCRIPT_DIR/compile.command"; do
		[ -f "$_file" ] && [ ! -x "$_file" ] || continue
		if chmod +x "$_file" 2>/dev/null; then
			_fixed=1
		fi
	done

	if [ "$(uname -s 2>/dev/null)" = "Darwin" ] &&
	   command -v xattr >/dev/null 2>&1; then
		for _file in "$SCRIPT_DIR" "$SCRIPT_DIR/compile.sh" \
		             "$SCRIPT_DIR/clean.sh" "$SCRIPT_DIR/compile.command"; do
			xattr -d com.apple.quarantine "$_file" 2>/dev/null || true
		done
	fi

	if [ "$_fixed" -eq 1 ]; then
		info "已恢复脚本执行权限，后续可直接运行或双击。"
	fi
}

repair_launch_properties

usage() {
	cat <<'EOF'
用法: ./clean.sh [选项]
      sh clean.sh [选项]    （没有执行权限时使用）

  (无参数)    清理编译中间文件（保留 PDF 与源码）
  -a, --all   彻底清理（连 PDF 一起删除）
  -h, --help  显示本帮助

环境变量:
  LATEX_NO_TERM=1   禁止自动打开终端窗口（用于脚本/CI）
EOF
}

# ---------- 图形界面“以程序运行”时自动打开终端 ----------
relaunch_in_terminal() {
	[ "${LATEX_SCRIPT_RELAUNCHED:-0}" = "1" ] && return 0
	# 已在终端中（或标准输入/输出连接到终端）时无需重开窗口
	if [ -t 0 ] || [ -t 1 ]; then return 0; fi
	[ -n "${LATEX_NO_TERM:-}" ] && return 0
	if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
		return 0
	fi

	for _term in x-terminal-emulator gnome-terminal konsole xfce4-terminal \
	             mate-terminal tilix xterm; do
		command -v "$_term" >/dev/null 2>&1 || continue
		export LATEX_SCRIPT_RELAUNCHED=1
		case "$_term" in
			gnome-terminal)
				exec "$_term" -- sh "$SCRIPT_DIR/$SCRIPT_NAME" "$@" ;;
			*)
				exec "$_term" -e sh "$SCRIPT_DIR/$SCRIPT_NAME" "$@" ;;
		esac
	done
}

relaunch_in_terminal "$@"

# ---------- 参数解析 ----------
REMOVE_PDF=0
NO_PAUSE=0

pause_if_needed() {
	if [ "${NO_PAUSE:-0}" -eq 0 ] && [ "${LATEX_SCRIPT_RELAUNCHED:-0}" = "1" ] && [ -t 0 ]; then
		printf '\n按回车键退出...'
		read -r _ || true
	fi
}

for arg in "$@"; do
	case "$arg" in
		-a|--all)   REMOVE_PDF=1 ;;
		--no-pause) NO_PAUSE=1 ;;
		-h|--help)  usage; pause_if_needed; exit 0 ;;
		*)
			error "未知参数：$arg"
			usage
			pause_if_needed
			exit 2
			;;
	esac
done

# ---------- 清理 ----------
removed=0
remove_glob() {
	for _pattern in "$@"; do
		for _file in $_pattern; do
			[ -e "$_file" ] || continue
			if rm -f "$_file"; then
				removed=$((removed + 1))
			fi
		done
	done
}

info "清理 LaTeX 编译中间文件（保留 PDF 与源码）..."

remove_glob \
	./*.aux ./*.log ./*.out ./*.toc ./*.lof ./*.lot \
	./*.fls ./*.fdb_latexmk ./*.synctex.gz ./*.xdv \
	./*.bbl ./*.blg ./*.bcf ./*.run.xml \
	./*.bbl-SAVE-ERROR ./*.bcf-SAVE-ERROR \
	./*.thm ./*.nav ./*.snm ./*.vrb ./*.bak \
	./texfile/*.aux ./texfile/*.log

if [ "$REMOVE_PDF" -eq 1 ]; then
	info "彻底清理：同时删除生成的 PDF..."
	remove_glob ./*-main.pdf ./main.pdf
fi

if [ "$removed" -eq 0 ]; then
	ok "没有需要清理的中间文件。"
else
	ok "清理完成，共删除 $removed 个文件。"
fi

pause_if_needed
exit 0
