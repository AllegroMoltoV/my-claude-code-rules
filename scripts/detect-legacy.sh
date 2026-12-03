#!/usr/bin/env bash
#
# 以前の版のルール集が対象プロジェクトに残した痕跡を検出する。
# 対象のプロジェクトへは何も書き込まない。ログも作らない。
#
#   <このリポジトリ>/scripts/detect-legacy.sh                  # カレントディレクトリを調べる
#   <このリポジトリ>/scripts/detect-legacy.sh --target <dir>   # 指定したディレクトリを調べる
#
# 出力
#   [warn] 直す対象
#   [ask ] 依頼者の判断が要る対象
#   [info] 参考
#   [skip] 該当なし
#
# 終了コード
#   0 [warn] も [ask] も無い / 1 [warn] か [ask] がある / 2 使い方の誤り
#
# 直し方は project-bootstrap スキルの「ルール集の更新への対応」にある。

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${PWD}"

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "--target にはディレクトリを指定する" >&2; exit 2; }
      TARGET="$2"; shift 2 ;;
    -h|--help) sed -n '2,19p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "不明なオプション: $1" >&2; exit 2 ;;
  esac
done

if [ ! -d "${TARGET}" ]; then
  echo "対象ディレクトリが見つからない: ${TARGET}" >&2
  exit 2
fi
cd "${TARGET}" || exit 2

RETIRED="beads.md documentation.md project.md testing.md working-principles.md"
REF_PATTERN='working-principles\.md|rules/(project|testing|documentation|beads)\.md|`(project|documentation|testing|beads)\.md`'

WARN=0
ASK=0
warn() { echo "  [warn] $*"; WARN=$((WARN + 1)); }
ask()  { echo "  [ask ] $*"; ASK=$((ASK + 1)); }

# 対象が git の作業ツリーの直下であるときだけ、追跡の有無を判定する。
IS_GIT=0
if [ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ]; then
  IS_GIT=1
fi

# ルール集のリポジトリに全履歴があるときだけ、過去の版との一致を判定する。
# 浅い clone では過去の版のオブジェクトが無く、一致するものまで不一致に見える。
RULES_HISTORY=0
if [ "$(git -C "${REPO_ROOT}" rev-parse --is-shallow-repository 2>/dev/null)" = "false" ]; then
  RULES_HISTORY=1
fi

is_retired() {
  local name="$1" r
  for r in ${RETIRED}; do
    [ "${name}" = "${r}" ] && return 0
  done
  return 1
}

tracked_label() {
  if [ "${IS_GIT}" -eq 0 ]; then
    echo "追跡: 判定不能"
  elif git ls-files --error-unmatch -- "$1" >/dev/null 2>&1; then
    echo "追跡: あり"
  else
    echo "追跡: なし"
  fi
}

echo "=== 以前の版の痕跡: ${TARGET} ==="

# 1. プロジェクトの .claude/rules/ にある旧名のルール
echo "1. .claude/rules/ の旧名のルール"
FOUND=0
REF_FILES=""
for f in CLAUDE.md AGENTS.md CLAUDE.local.md; do
  [ -f "${f}" ] && REF_FILES="${REF_FILES}${f}"$'\n'
done
if [ -d .claude/rules ]; then
  for f in .claude/rules/*.md; do
    [ -f "${f}" ] || continue
    name="$(basename "${f}")"
    if is_retired "${name}"; then
      if [ "${RULES_HISTORY}" -eq 0 ]; then
        same="過去の版との一致: 判定不能"
      elif git -C "${REPO_ROOT}" cat-file -e "$(git hash-object --no-filters -- "${f}")" 2>/dev/null; then
        same="過去の版との一致: あり"
      else
        same="過去の版との一致: なし"
      fi
      warn "${f} (${same}、$(tracked_label "${f}"))"
      FOUND=1
    else
      echo "  [info] プロジェクト固有のルール: ${f}"
      REF_FILES="${REF_FILES}${f}"$'\n'
    fi
  done
fi
[ "${FOUND}" -eq 0 ] && echo "  [skip] 旧名のルールは無い"

# 2. 旧ファイル名への参照
echo "2. 旧ファイル名への参照"
FOUND=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    warn "${f}:${line%%:*} 行目"
    FOUND=1
  done < <(grep -n -E "${REF_PATTERN}" -- "${f}" 2>/dev/null)
done <<< "${REF_FILES}"
[ "${FOUND}" -eq 0 ] && echo "  [skip] 旧ファイル名への参照は無い"

# 3. v2.28.0 で廃止した置き場
echo "3. docs/reports と docs/logs"
FOUND=0
for d in docs/reports docs/logs; do
  [ -d "${d}" ] || continue
  FOUND=1
  n="$(find "${d}" -type f | wc -l | tr -d ' ')"
  if [ "${n}" -eq 0 ]; then
    echo "  [info] ${d} は空である"
  elif [ "${IS_GIT}" -eq 0 ]; then
    ask "${d} (ファイル ${n} 件、追跡: 判定不能)"
  else
    tracked="$(git ls-files -- "${d}" | wc -l | tr -d ' ')"
    refs="$(git grep -l -F -e "${d}" -- . ":(exclude)docs/reports" ":(exclude)docs/logs" 2>/dev/null | wc -l | tr -d ' ')"
    if [ -n "$(git remote)" ]; then remote="あり"; else remote="なし"; fi
    ask "${d} (ファイル ${n} 件、追跡 ${tracked} 件、リモート: ${remote}、このパスを参照する追跡ファイル ${refs} 件)"
  fi
done
[ "${FOUND}" -eq 0 ] && echo "  [skip] docs/reports と docs/logs は無い"

# 4. v2.30.0 で改名した置き場
echo "4. .prompts/DRAFT"
if [ -d .prompts/DRAFT ]; then
  if [ -d .prompts/DRAFTS ]; then
    warn ".prompts/DRAFT (.prompts/DRAFTS も存在する)"
  else
    warn ".prompts/DRAFT"
  fi
else
  echo "  [skip] .prompts/DRAFT は無い"
fi

# 5. handoff.md。大文字と小文字を区別しないファイルシステムで同じファイルを
# 2 回数えないよう、名前を決め打ちで調べず find の -iname で探す。
echo "5. handoff.md"
FOUND=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  FOUND=1
  f="${f#./}"
  lines="$(wc -l < "${f}" | tr -d ' ')"
  if [ "${lines}" -le 10 ] && grep -q -i -E 'beads|bd (show|ready|list)' -- "${f}"; then
    echo "  [info] ${f} は Beads を参照するだけの内容である"
  else
    ask "${f} (${lines} 行、$(tracked_label "${f}"))"
  fi
done < <(find . -maxdepth 3 \( -name .git -o -name node_modules -o -name .venv -o -name .beads \) -prune -o -type f -iname 'handoff.md' -print | sort)
[ "${FOUND}" -eq 0 ] && echo "  [skip] handoff.md は無い"

echo "=== [warn] ${WARN} 件、[ask] ${ASK} 件 ==="
if [ "${WARN}" -gt 0 ] || [ "${ASK}" -gt 0 ]; then
  exit 1
fi
exit 0
