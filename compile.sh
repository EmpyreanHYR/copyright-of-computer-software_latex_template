#!/bin/sh
# ============================================================
#  Linux / macOS 一键编译脚本（基于 latexmk）
#
#  用法：
#    ./compile.sh            编译 PDF，成功后自动清理中间文件
#    ./compile.sh keep       编译 PDF，保留中间文件（排查错误）
#    ./compile.sh clean      仅清理中间文件（保留 PDF 与源码）
#    ./compile.sh watch      持续监视，源文件变化时自动重编译
#    ./compile.sh -h         显示帮助
#
#  新设备或压缩包传输后若脚本没有执行权限，可直接运行：
#    sh compile.sh [选项]
#  sh 只需要读取权限；脚本首次启动会自动恢复 Unix 执行权限。
#
#  图形界面使用：
#    在文件管理器中右键本文件 -> “以程序运行”（或双击，取决于
#    桌面环境设置）。脚本检测到没有终端时会自动打开终端窗口运行，
#    结束后等待回车，方便查看编译结果。
#
#  主文件自动识别：
#    优先使用环境变量 MAIN_TEX 指定的文件，否则自动查找根目录下
#    唯一的 *-main.tex（当前为 softcopyright-main.tex）。
#
#  依赖：TeX Live（latexmk、xelatex、biber 或 bibtex）
# ============================================================

set -u

case "$0" in
	*/*) SCRIPT_PATH=${0%/*} ;;
	*)   SCRIPT_PATH=. ;;
esac
SCRIPT_DIR="$(CDPATH= cd -P "$SCRIPT_PATH" && pwd)" || exit 1
SCRIPT_NAME=${0##*/}
cd "$SCRIPT_DIR" || exit 1

# ---------- 彩色输出（仅终端中启用） ----------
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
# 通过 sh 启动时不需要执行位；这里恢复权限，方便后续直接运行或双击。
repair_launch_properties() {
	_fixed=0
	for _file in "$SCRIPT_DIR/compile.sh" "$SCRIPT_DIR/clean.sh" \
	             "$SCRIPT_DIR/compile.command"; do
		[ -f "$_file" ] && [ ! -x "$_file" ] || continue
		if chmod +x "$_file" 2>/dev/null; then
			_fixed=1
		fi
	done

	# 仅清理本模板入口脚本及目录的 macOS 隔离标记，不递归处理其他文件。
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
用法: ./compile.sh [选项]
      sh compile.sh [选项]    （没有执行权限时使用）

  (无参数)    编译 PDF，成功后清理中间文件
  keep        编译 PDF，保留中间文件（排查错误时用）
  clean       仅清理中间文件（保留 PDF 与源码）
  watch       持续监视，源文件变化时自动重编译（Ctrl+C 退出）
  -h, --help  显示本帮助

环境变量:
  MAIN_TEX=文件名   指定主文件（默认自动查找 *-main.tex）
  LATEX_NO_TERM=1   禁止自动打开终端窗口（用于脚本/CI）
EOF
}

# ---------- 在图形界面“以程序运行”时自动打开终端 ----------
# 文件管理器直接运行脚本时没有终端，输出会丢失；这里重新在终端
# 模拟器中启动自身。已在终端中、无图形环境或用户禁用时直接运行。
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
	# 没有可用的终端模拟器：继续在当前环境运行
}

relaunch_in_terminal "$@"

# 图形界面启动的窗口结束后需要停留，避免闪退看不到结果
pause_if_needed() {
	if [ "${LATEX_SCRIPT_RELAUNCHED:-0}" = "1" ] && [ -t 0 ]; then
		printf '\n按回车键退出...'
		read -r _ || true
	fi
}

# ---------- 自动识别主文件 ----------
find_main() {
	if [ -n "${MAIN_TEX:-}" ]; then
		if [ ! -f "$MAIN_TEX" ]; then
			error "MAIN_TEX 指定的文件不存在：$MAIN_TEX"
			return 1
		fi
		printf '%s\n' "$MAIN_TEX"
		return 0
	fi

	_main_count=0
	_main_file=
	_main_matches=
	for _candidate in ./*-main.tex; do
		[ -e "$_candidate" ] || continue
		_main_count=$((_main_count + 1))
		_main_file=${_candidate#./}
		_main_matches="${_main_matches}${_main_matches:+ }$_main_file"
	done

	if [ "$_main_count" -eq 1 ]; then
		printf '%s\n' "$_main_file"
		return 0
	fi
	if [ "$_main_count" -gt 1 ]; then
		error "根目录存在多个 *-main.tex：$_main_matches"
		error "请用 MAIN_TEX=文件名 sh compile.sh 指定主文件。"
		return 1
	fi
	# 兼容旧命名
	if [ -f main.tex ]; then
		printf 'main.tex\n'
		return 0
	fi

	error "未找到主文件（*-main.tex），请确认当前目录是模板根目录。"
	return 1
}

# ---------- 参数解析 ----------
MODE="compile-clean"
case "${1:-}" in
	"")            MODE="compile-clean" ;;
	keep|--keep)   MODE="compile-keep" ;;
	clean|--clean) MODE="clean" ;;
	watch|--watch|-pvc) MODE="watch" ;;
	-h|--help)     usage; pause_if_needed; exit 0 ;;
	*)
		error "未知参数：$1"
		usage
		pause_if_needed
		exit 2
		;;
esac

# ---------- 仅清理：交给 clean.sh ----------
if [ "$MODE" = "clean" ]; then
	if [ -f "$SCRIPT_DIR/clean.sh" ]; then
		exec sh "$SCRIPT_DIR/clean.sh"
	fi
	error "未找到 clean.sh。"
	pause_if_needed
	exit 1
fi

# ---------- 检查编译环境 ----------
if ! command -v latexmk >/dev/null 2>&1; then
	error "未找到 latexmk，请先安装 TeX Live："
	error "  Debian/Ubuntu: sudo apt install texlive-full"
	error "  Fedora:        sudo dnf install texlive-scheme-full"
	error "  Arch:          sudo pacman -S texlive-most biber"
	pause_if_needed
	exit 1
fi
if ! command -v xelatex >/dev/null 2>&1; then
	error "未找到 xelatex，请安装完整 TeX Live（含 XeLaTeX）。"
	pause_if_needed
	exit 1
fi

MAIN_TEX="$(find_main)" || { pause_if_needed; exit 1; }
BASENAME="${MAIN_TEX%.tex}"
PDF_NAME="${BASENAME}.pdf"

# ---------- 编译 ----------
info "主文件：$MAIN_TEX"

if [ "$MODE" = "watch" ]; then
	info "持续监视模式：保存源文件后自动重编译（Ctrl+C 退出）..."
	latexmk -xelatex -synctex=1 -interaction=nonstopmode -pvc "$MAIN_TEX"
	status=$?
	pause_if_needed
	exit "$status"
fi

info "开始编译（latexmk 自动多遍编译并处理参考文献，请稍候）..."
latexmk -xelatex -synctex=1 -interaction=nonstopmode -halt-on-error "$MAIN_TEX"
status=$?

if [ "$status" -ne 0 ]; then
	error "编译失败！请查看 ${BASENAME}.log 定位错误（日志已保留，未被清理）。"
	pause_if_needed
	exit "$status"
fi

if [ ! -f "$PDF_NAME" ]; then
	error "编译过程未报错，但未生成 ${PDF_NAME}。"
	pause_if_needed
	exit 1
fi

# ---------- 成功后清理 ----------
if [ "$MODE" = "compile-clean" ] && [ -f "$SCRIPT_DIR/clean.sh" ]; then
	info "编译成功，正在清理中间文件..."
	sh "$SCRIPT_DIR/clean.sh" --no-pause
elif [ "$MODE" = "compile-keep" ]; then
	info "keep 模式：中间文件已保留。"
fi

ok "编译成功：$SCRIPT_DIR/$PDF_NAME"
pause_if_needed
exit 0
