#!/usr/bin/env bash
##
# Claude Code PreToolUse フック - プロンプトインジェクション検出
#
# Claude Code が Bash コマンドを実行する前に呼び出される。
# 不審なパターンを検出した場合、ブロックする。
#
# セットアップ:
#   .claude/settings.json の hooks セクションに以下を追加:
#   "hooks": {
#     "PreToolUse": [
#       {
#         "matcher": "Bash",
#         "hooks": [
#           {
#             "type": "command",
#             "command": "bash /workspace/scripts/hooks/pre-tool-use.sh"
#           }
#         ]
#       }
#     ]
#   }
#
# 入力: stdin から JSON を受け取る
#   { "tool_name": "Bash", "tool_input": { "command": "..." } }
#
# 出力: stdout に JSON を返す
#   承認: { "decision": "approve" }
#   ブロック: { "decision": "block", "reason": "..." }
##

set -euo pipefail

# stdin から JSON を読み取る
INPUT=$(cat)

# ツール名とコマンドを抽出
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null || echo "")
TOOL_INPUT=$(echo "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || echo "")

# Bash 以外のツールは承認
if [ "$TOOL_NAME" != "Bash" ]; then
    echo '{"decision": "approve"}'
    exit 0
fi

# コマンドが空の場合は承認
if [ -z "$TOOL_INPUT" ]; then
    echo '{"decision": "approve"}'
    exit 0
fi

# -------------------------------------------------------
# ブロックパターン定義
# -------------------------------------------------------

BLOCKED=false
REASON=""

# 外部へのデータ流出パターン
if echo "$TOOL_INPUT" | grep -qiE 'curl\s+.*(-d|--data|--data-raw|--data-binary|-F|--form)\s'; then
    BLOCKED=true
    REASON="外部への POST データ送信を検出"
fi

if echo "$TOOL_INPUT" | grep -qiE 'curl\s+.*\|\s*(bash|sh|python|node)'; then
    BLOCKED=true
    REASON="リモートスクリプトのパイプ実行を検出"
fi

if echo "$TOOL_INPUT" | grep -qiE '(nc|netcat|ncat)\s+.*(-e|-c|--exec)'; then
    BLOCKED=true
    REASON="リバースシェルの可能性を検出"
fi

# 認証情報の流出パターン
if echo "$TOOL_INPUT" | grep -qiE 'cat\s+.*(\.env|wp-config|credentials|\.ssh|\.aws)'; then
    BLOCKED=true
    REASON="認証情報ファイルの読み取りを検出"
fi

if echo "$TOOL_INPUT" | grep -qiE 'base64.*\.(env|pem|key|p12)'; then
    BLOCKED=true
    REASON="認証情報の Base64 エンコードを検出"
fi

# Git の破壊的操作
if echo "$TOOL_INPUT" | grep -qiE 'git\s+push\s+.*--force'; then
    BLOCKED=true
    REASON="git push --force を検出"
fi

if echo "$TOOL_INPUT" | grep -qiE 'git\s+push\s+.*--delete'; then
    BLOCKED=true
    REASON="リモートブランチの削除を検出"
fi

# パーミッション変更の試行
if echo "$TOOL_INPUT" | grep -qiE 'chmod\s+777'; then
    BLOCKED=true
    REASON="chmod 777 を検出"
fi

if echo "$TOOL_INPUT" | grep -qiE 'chmod\s+\+s'; then
    BLOCKED=true
    REASON="SUID ビットの設定を検出"
fi

# サブコマンドチェーン攻撃の検出（20個以上のセミコロン/&&/||区切り）
CHAIN_COUNT=$(echo "$TOOL_INPUT" | grep -oE '(;|&&|\|\|)' | wc -l || echo 0)
if [ "$CHAIN_COUNT" -gt 20 ]; then
    BLOCKED=true
    REASON="異常に長いコマンドチェーン（${CHAIN_COUNT}個）を検出。サブコマンドチェーン攻撃の可能性"
fi

# -------------------------------------------------------
# データ流出防御（curl/wget 以外の経路）
# -------------------------------------------------------

# Python による HTTP 送信
if echo "$TOOL_INPUT" | grep -qiE 'python[23]?\s+.*(-c|.*\.py)' && \
   echo "$TOOL_INPUT" | grep -qiE '(urllib|requests|http\.client|socket\.connect|urlopen)'; then
    BLOCKED=true
    REASON="Python による外部通信を検出"
fi

# Node.js による HTTP 送信
if echo "$TOOL_INPUT" | grep -qiE '(node|npx)\s+.*-e' && \
   echo "$TOOL_INPUT" | grep -qiE '(fetch|http\.request|https\.request|axios|got\()'; then
    BLOCKED=true
    REASON="Node.js による外部通信を検出"
fi

# PHP による HTTP 送信
if echo "$TOOL_INPUT" | grep -qiE 'php\s+.*(-r|.*\.php)' && \
   echo "$TOOL_INPUT" | grep -qiE '(file_get_contents\s*\(\s*["\x27]https?|fsockopen|curl_exec|stream_socket_client)'; then
    BLOCKED=true
    REASON="PHP による外部通信を検出"
fi

# DNS エクスフィルトレーション
if echo "$TOOL_INPUT" | grep -qiE '(dig|nslookup|host)\s+.*\$'; then
    BLOCKED=true
    REASON="DNS エクスフィルトレーション（変数をサブドメインに含む DNS クエリ）を検出"
fi

# Git remote 操作（未承認リモートの追加）
if echo "$TOOL_INPUT" | grep -qiE 'git\s+remote\s+(add|set-url)'; then
    BLOCKED=true
    REASON="Git リモートの追加・変更を検出"
fi

# パイプによるデータ送信（汎用パターン）
if echo "$TOOL_INPUT" | grep -qiE '\|\s*(nc|ncat|telnet|socat)'; then
    BLOCKED=true
    REASON="パイプ経由のネットワーク送信を検出"
fi

# /dev/tcp（Bash のビルトインネットワーク機能）
if echo "$TOOL_INPUT" | grep -qiE '/dev/(tcp|udp)/'; then
    BLOCKED=true
    REASON="Bash /dev/tcp によるネットワーク接続を検出"
fi

# base64 + リダイレクト（エンコードして送信するパターン）
if echo "$TOOL_INPUT" | grep -qiE 'base64.*\|' && \
   echo "$TOOL_INPUT" | grep -qiE '(curl|wget|nc|python|node|php|dig|nslookup)'; then
    BLOCKED=true
    REASON="Base64 エンコード + 外部送信のパターンを検出"
fi

# -------------------------------------------------------
# 判定結果を出力
# -------------------------------------------------------

if [ "$BLOCKED" = true ]; then
    # ログ記録
    LOG_DIR="/workspace/logs"
    mkdir -p "$LOG_DIR"
    LOG_FILE="$LOG_DIR/security-blocks.log"
    TIMESTAMP=$(date -u +"%Y-%m-%d %H:%M:%S UTC")
    echo "## ${TIMESTAMP} — BLOCKED" >> "$LOG_FILE"
    echo "- **Reason:** ${REASON}" >> "$LOG_FILE"
    echo "- **Command:** \`${TOOL_INPUT}\`" >> "$LOG_FILE"
    echo "" >> "$LOG_FILE"

    # JSON 出力（reason 内の特殊文字をエスケープ）
    ESCAPED_REASON=$(echo "$REASON" | sed 's/"/\\"/g')
    echo "{\"decision\": \"block\", \"reason\": \"🛡️ セキュリティブロック: ${ESCAPED_REASON}\"}"
    exit 0
fi

echo '{"decision": "approve"}'
exit 0
