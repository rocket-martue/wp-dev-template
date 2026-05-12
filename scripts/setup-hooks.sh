#!/usr/bin/env bash
##
# Git フックセットアップスクリプト
#
# pre-commit フックにセキュリティチェックを登録します。
# 使い方: bash scripts/setup-hooks.sh
##

set -euo pipefail

HOOK_DIR=$(git rev-parse --git-dir)/hooks
PRE_COMMIT="$HOOK_DIR/pre-commit"

# hooks ディレクトリがなければ作成
mkdir -p "$HOOK_DIR"

# 既存の pre-commit フックをバックアップ
if [ -f "$PRE_COMMIT" ]; then
    cp "$PRE_COMMIT" "${PRE_COMMIT}.bak"
    echo "既存の pre-commit フックをバックアップしました: ${PRE_COMMIT}.bak"
fi

# pre-commit フックを作成
cat > "$PRE_COMMIT" << 'HOOK'
#!/usr/bin/env bash
##
# pre-commit hook
# セキュリティチェックを実行してからコミットを許可する
##

# プロジェクトルートを取得
PROJECT_ROOT=$(git rev-parse --show-toplevel)

# セキュリティチェックスクリプトが存在すれば実行
if [ -f "$PROJECT_ROOT/scripts/security-check.sh" ]; then
    bash "$PROJECT_ROOT/scripts/security-check.sh"
    exit $?
else
    echo "⚠️ scripts/security-check.sh が見つかりません。スキップします。"
    exit 0
fi
HOOK

chmod +x "$PRE_COMMIT"

echo "✅ pre-commit フックをセットアップしました: $PRE_COMMIT"
echo ""
echo "テスト実行:"
echo "  bash scripts/security-check.sh"
echo ""
echo "フックを無効化してコミットする場合:"
echo "  git commit --no-verify"
