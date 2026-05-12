#!/usr/bin/env bash
##
# WordPress セキュリティチェック（pre-commit フック用）
#
# チェック対象: ステージされた PHP ファイル
# 使い方:
#   直接実行:  bash scripts/security-check.sh
#   pre-commit: scripts/setup-hooks.sh で自動設定
##

set -euo pipefail

# カラー定義
RED='\033[0;31m'
YELLOW='\033[0;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# カウンター
ERRORS=0
WARNINGS=0

# -------------------------------------------------------
# ユーティリティ
# -------------------------------------------------------
error() {
    echo -e "${RED}❌ ERROR:${NC} $1"
    ERRORS=$((ERRORS + 1))
}

warn() {
    echo -e "${YELLOW}⚠️  WARN:${NC} $1"
    WARNINGS=$((WARNINGS + 1))
}

info() {
    echo -e "${BLUE}ℹ️  INFO:${NC} $1"
}

success() {
    echo -e "${GREEN}✅ PASS:${NC} $1"
}

# -------------------------------------------------------
# ステージされた PHP ファイルを取得
# -------------------------------------------------------
get_staged_php_files() {
    if git rev-parse --verify HEAD >/dev/null 2>&1; then
        git diff --cached --name-only --diff-filter=ACM HEAD | grep -E '\.php$' || true
    else
        git diff --cached --name-only --diff-filter=ACM | grep -E '\.php$' || true
    fi
}

# 引数でファイルが指定された場合はそちらを使用、なければ staged files
if [ $# -gt 0 ]; then
    FILES="$*"
else
    FILES=$(get_staged_php_files)
fi

if [ -z "$FILES" ]; then
    info "チェック対象の PHP ファイルがありません"
    exit 0
fi

echo ""
echo -e "${BLUE}=== WordPress セキュリティチェック ===${NC}"
echo ""

# -------------------------------------------------------
# 1. 機密ファイルのコミット防止
# -------------------------------------------------------
echo -e "${BLUE}--- 機密ファイルチェック ---${NC}"

STAGED_ALL=$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null || true)

if echo "$STAGED_ALL" | grep -qE '(^|/)\.env$'; then
    error ".env ファイルがステージされています。コミットしないでください。"
fi

if echo "$STAGED_ALL" | grep -qE '(^|/)wp-config\.php$'; then
    error "wp-config.php がステージされています。コミットしないでください。"
fi

if echo "$STAGED_ALL" | grep -qiE '\.(pem|key|p12|pfx)$'; then
    error "秘密鍵ファイルがステージされています。コミットしないでください。"
fi

if echo "$STAGED_ALL" | grep -qiE '(^|/)\.env\..+$'; then
    error ".env.* ファイルがステージされています（.env.example は除く）"
fi

if [ $ERRORS -eq 0 ]; then
    success "機密ファイルチェック"
fi

# -------------------------------------------------------
# 2. PHP 構文チェック
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- PHP 構文チェック ---${NC}"

SYNTAX_OK=true
for FILE in $FILES; do
    if [ -f "$FILE" ]; then
        if ! php -l "$FILE" >/dev/null 2>&1; then
            error "構文エラー: $FILE"
            SYNTAX_OK=false
        fi
    fi
done

if [ "$SYNTAX_OK" = true ]; then
    success "PHP 構文チェック"
fi

# -------------------------------------------------------
# 3. 危険な関数の検出
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- 危険な関数チェック ---${NC}"

DANGEROUS_FUNCS=(
    'eval\s*\('
    '\bexec\s*\('
    '\bsystem\s*\('
    'passthru\s*\('
    'shell_exec\s*\('
    'proc_open\s*\('
    'popen\s*\('
    '\bassert\s*\(\s*\$'
    'create_function\s*\('
    'preg_replace\s*\(.*/[a-z]*e[a-z]*\s*,'
)

DANGEROUS_OK=true
for FILE in $FILES; do
    if [ -f "$FILE" ]; then
        for PATTERN in "${DANGEROUS_FUNCS[@]}"; do
            MATCHES=$(grep -nE "$PATTERN" "$FILE" 2>/dev/null || true)
            if [ -n "$MATCHES" ]; then
                while IFS= read -r LINE; do
                    error "危険な関数: $FILE:$LINE"
                done <<< "$MATCHES"
                DANGEROUS_OK=false
            fi
        done
    fi
done

if [ "$DANGEROUS_OK" = true ]; then
    success "危険な関数チェック"
fi

# -------------------------------------------------------
# 4. サニタイズ漏れの検出
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- サニタイズチェック ---${NC}"

SANITIZE_OK=true
for FILE in $FILES; do
    if [ -f "$FILE" ]; then
        # $_GET, $_POST, $_REQUEST の直接使用（サニタイズなし）
        # sanitize_ や wp_unslash で囲まれていないパターンを検出
        MATCHES=$(grep -nE '\$_(GET|POST|REQUEST|SERVER|COOKIE)\[' "$FILE" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            while IFS= read -r LINE; do
                # sanitize_ や esc_ で囲まれている場合はスキップ
                if ! echo "$LINE" | grep -qE '(sanitize_|esc_|wp_unslash|absint|intval|wp_verify_nonce)'; then
                    warn "サニタイズ漏れの可能性: $FILE:$LINE"
                    SANITIZE_OK=false
                fi
            done <<< "$MATCHES"
        fi
    fi
done

if [ "$SANITIZE_OK" = true ]; then
    success "サニタイズチェック"
fi

# -------------------------------------------------------
# 5. エスケープ漏れの検出
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- エスケープチェック ---${NC}"

ESCAPE_OK=true
for FILE in $FILES; do
    if [ -f "$FILE" ]; then
        # echo $variable パターン（エスケープなし）
        MATCHES=$(grep -nE '^\s*echo\s+\$' "$FILE" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            while IFS= read -r LINE; do
                if ! echo "$LINE" | grep -qE '(esc_html|esc_attr|esc_url|esc_js|esc_textarea|wp_kses|wp_json_encode)'; then
                    warn "エスケープ漏れの可能性: $FILE:$LINE"
                    ESCAPE_OK=false
                fi
            done <<< "$MATCHES"
        fi
    fi
done

if [ "$ESCAPE_OK" = true ]; then
    success "エスケープチェック"
fi

# -------------------------------------------------------
# 6. SQL インジェクション検出
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- SQL インジェクションチェック ---${NC}"

SQL_OK=true
for FILE in $FILES; do
    if [ -f "$FILE" ]; then
        # $wpdb->query() に直接変数を渡すパターン
        MATCHES=$(grep -nE '\$wpdb->(query|get_results|get_row|get_var|get_col)\s*\(' "$FILE" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            while IFS= read -r LINE; do
                if ! echo "$LINE" | grep -qE '\$wpdb->prepare'; then
                    # 静的クエリ（変数なし）はスキップ
                    if echo "$LINE" | grep -qE '\$[a-zA-Z_]'; then
                        warn "SQL prepare 未使用の可能性: $FILE:$LINE"
                        SQL_OK=false
                    fi
                fi
            done <<< "$MATCHES"
        fi
    fi
done

if [ "$SQL_OK" = true ]; then
    success "SQL インジェクションチェック"
fi

# -------------------------------------------------------
# 7. extract() の使用検出
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- extract() チェック ---${NC}"

EXTRACT_OK=true
for FILE in $FILES; do
    if [ -f "$FILE" ]; then
        MATCHES=$(grep -nE '\bextract\s*\(' "$FILE" 2>/dev/null || true)
        if [ -n "$MATCHES" ]; then
            while IFS= read -r LINE; do
                error "extract() の使用: $FILE:$LINE"
                EXTRACT_OK=false
            done <<< "$MATCHES"
        fi
    fi
done

if [ "$EXTRACT_OK" = true ]; then
    success "extract() チェック"
fi

# -------------------------------------------------------
# 8. phpcs チェック（利用可能な場合）
# -------------------------------------------------------
echo ""
echo -e "${BLUE}--- WPCS チェック ---${NC}"

if command -v phpcs >/dev/null 2>&1; then
    PHPCS_OK=true
    for FILE in $FILES; do
        if [ -f "$FILE" ]; then
            if ! phpcs --standard=phpcs.xml --warning-severity=0 -q "$FILE" >/dev/null 2>&1; then
                warn "WPCS 違反あり: $FILE （詳細: phpcs $FILE）"
                PHPCS_OK=false
            fi
        fi
    done

    if [ "$PHPCS_OK" = true ]; then
        success "WPCS チェック"
    fi
else
    info "phpcs が見つかりません。スキップします。"
fi

# -------------------------------------------------------
# 結果サマリー
# -------------------------------------------------------
echo ""
echo -e "${BLUE}=== チェック結果 ===${NC}"
echo ""

if [ $ERRORS -gt 0 ]; then
    echo -e "${RED}❌ エラー: ${ERRORS} 件${NC}"
fi

if [ $WARNINGS -gt 0 ]; then
    echo -e "${YELLOW}⚠️  警告: ${WARNINGS} 件${NC}"
fi

if [ $ERRORS -eq 0 ] && [ $WARNINGS -eq 0 ]; then
    echo -e "${GREEN}✅ すべてのチェックをパスしました${NC}"
fi

echo ""

# エラーがあればコミットを阻止
if [ $ERRORS -gt 0 ]; then
    echo -e "${RED}コミットを中止しました。エラーを修正してください。${NC}"
    exit 1
fi

# 警告のみの場合は続行（必要に応じて exit 1 に変更可能）
if [ $WARNINGS -gt 0 ]; then
    echo -e "${YELLOW}警告がありますが、コミットは続行します。${NC}"
    echo -e "${YELLOW}修正を推奨します。${NC}"
fi

exit 0
