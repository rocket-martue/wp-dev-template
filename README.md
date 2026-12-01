# WordPress Dev Container + Claude Code テンプレート

Docker + VSCode Dev Containers + Claude Code で構築する、安全な WordPress テーマ・プラグイン開発環境のテンプレートです。

## 特徴

- **Docker Compose** で WordPress + MySQL + phpMyAdmin + MailHog を一発起動
- **VSCode Dev Containers** でコンテナ内に直接接続して開発
- **Claude Code** のパーミッション設定で安全にAIアシスタントを活用
- **WPCS 3.0+** 準拠の phpcs が自動で使える
- **GitHub Actions** で PR 時にコーディング規約を自動チェック
- **MailHog** でメール送信テストが可能

## 必要なもの

- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [Visual Studio Code](https://code.visualstudio.com/)
- [Dev Containers 拡張機能](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)
- [Claude Pro / Team / Enterprise](https://claude.ai/) サブスクリプション（Claude Code の認証に必要）

## セットアップ

### 1. テンプレートをコピー

```bash
# リポジトリをクローン（または新しいプロジェクトにファイルをコピー）
git clone <this-repo> my-wp-project
cd my-wp-project
```

### 2. 環境変数を設定

```bash
cp .env.example .env
```

必要に応じて `.env` の値を変更してください。複数プロジェクトを同時に動かす場合はポート番号を変えます。

```env
WP_PORT=8080      # → 8090 など
PMA_PORT=8081     # → 8091 など
DB_PORT=13306     # → 13307 など
```

### 3. VSCode で Dev Container を起動

1. VSCode でプロジェクトフォルダを開く
2. コマンドパレット（`Ctrl+Shift+P` / `Cmd+Shift+P`）を開く
3. **「Dev Containers: Reopen in Container」** を選択
4. 初回はビルドに数分かかります（2回目以降はキャッシュが効きます）

### 4. WordPress の初期設定

ブラウザで http://localhost:8080 にアクセスし、WordPress のインストールウィザードを完了します。

### 5. Claude Code を起動

```bash
# Dev Container 内のターミナルで
claude
```

初回は認証が必要です。表示される URL にアクセスして Claude アカウントでログインしてください。

## 使い方

### アクセス先

| サービス | URL | 用途 |
|---|---|---|
| WordPress | http://localhost:8080 | サイト表示・管理画面 |
| phpMyAdmin | http://localhost:8081 | データベース管理 |
| MailHog | http://localhost:8025 | メール送信テスト |

### テーマ・プラグインの開発

開発対象のテーマやプラグインを `wp-content/` 以下に配置します。

```
wp-content/
├── themes/
│   └── my-theme/          # ここにテーマを作成
└── plugins/
    └── my-plugin/         # ここにプラグインを作成
```

これらのディレクトリはホスト側にマウントされているので、VSCode での編集がリアルタイムに WordPress に反映されます。

### WP-CLI

Dev Container 内で WP-CLI が使えます。

```bash
wp plugin list
wp theme list
wp cache flush
wp cron event list
wp option get blogname
```

### phpcs でコーディング規約チェック

```bash
# 特定のファイルをチェック
phpcs wp-content/plugins/my-plugin/my-plugin.php

# 自動修正
phpcbf wp-content/plugins/my-plugin/my-plugin.php

# プロジェクト全体をチェック
phpcs
```

### Claude Code での開発

```bash
# Claude Code を起動
claude

# 例: プラグインのコードレビューを依頼
# 「wp-content/plugins/my-plugin/ のコードを確認して、WPCS 違反があれば教えて」

# 例: 新しい機能の実装を依頼
# 「カスタム投稿タイプ 'portfolio' を追加するプラグインを作って」
```

Claude Code は `.claude/settings.json` のパーミッション設定に従って動作します。危険な操作は自動的にブロックまたは確認を求められます。

## 安全性の仕組み

このテンプレートは5層の防御で安全性を確保しています。
詳細は `SECURITY.md` を参照してください。

### 第1層: Docker による隔離

Claude Code は Dev Container 内で動作するため、ホストマシンのファイルシステムやネットワークに直接アクセスできません。本番サーバーの SSH 鍵や認証情報は一切コンテナに入りません。

### 第2層: Claude Code パーミッション設定

`.claude/settings.json` で3段階のアクセス制御を行います。

**deny（拒否）** — 絶対に実行できない操作:
- 本番サーバーへの接続（ssh, scp, rsync）
- 機密ファイルの読み取り（.env, wp-config.php）
- 危険なシステム操作（sudo, chmod 777）
- 外部ネットワークアクセス（curl, wget）

**ask（確認）** — 実行前に確認が必要な操作:
- データベース操作（wp db, mysql）
- Git push / merge / rebase
- パッケージのインストール（npm, composer）
- Docker Compose 操作

**allow（許可）** — 自由に実行できる操作:
- ファイルの読み取り
- テーマ・プラグインディレクトリへの書き込み
- phpcs / phpcbf の実行
- Git の基本操作（status, diff, add, commit）
- WP-CLI の参照系コマンド

### 第3層: CLAUDE.md によるプロジェクトルール

`CLAUDE.md` に記載されたルールにより、Claude Code の振る舞いを制御します。

- 作業前に必ず既存コードを確認すること
- WPCS 3.0+ に準拠すること
- 出力のエスケープ・入力のサニタイズを必ず行うこと
- セキュリティレビューチェックリストに従うこと

### 第4層: WPCS によるセキュリティ検査

PHP のセキュリティ検査は WordPress Coding Standards（`phpcs.xml` の `WordPress` 規約と `PHPCompatibilityWP`）に任せています。WPCS は次のような問題をエラーまたは警告として検出します。

- エスケープ漏れ（`WordPress.Security.EscapeOutput`）
- サニタイズ・検証漏れ（`WordPress.Security.ValidatedSanitizedInput`）
- nonce 検証漏れ（`WordPress.Security.NonceVerification`）
- プレースホルダを使わない SQL（`WordPress.DB.PreparedSQL`）
- 危険な関数（`eval`, `exec`, `system`, `extract`, `create_function`, `preg_replace` の `/e` 修飾子 等）

ただし `assert( $変数 )` は WPCS では検出されないため、レビュー時に確認してください。

```bash
# 手動実行（Dev Container 内）
composer phpcs
```

機密ファイル（`.env`, `.env.*`, `wp-config.php`）と秘密鍵（`*.pem`, `*.key`, `*.p12`, `*.pfx`）は `.gitignore` でコミット対象から外しています。ただし `.gitignore` は `git add -f` や、すでに追跡されているファイルを止めません。コミット時に機密ファイルを自動で拒否する検査は無いので、ステージした内容は `git status` で確認してください。

### 第5層: GitHub Actions CI

PR 作成時・push 時に以下のワークフローが自動実行されます。

- `.github/workflows/coding-standards.yml` — WPCS によるコーディング規約・セキュリティ検査（警告も失敗扱い）
- `.github/workflows/php-compatibility.yml` — 複数バージョンの PHP での構文チェック

## ディレクトリ構成

```
.
├── .claude/
│   ├── settings.json          # パーミッション設定（Git管理対象）
│   └── settings.local.json    # 個人設定（.gitignore対象）
├── .devcontainer/
│   ├── devcontainer.json      # Dev Container 設定
│   └── Dockerfile             # 開発コンテナイメージ定義
├── .github/
│   └── workflows/
│       ├── coding-standards.yml   # GitHub Actions CI（WPCS・セキュリティ）
│       ├── php-compatibility.yml  # GitHub Actions CI（PHP 構文）
│       ├── javascript-lint.yml    # GitHub Actions CI（ESLint）
│       ├── stylelint.yml          # GitHub Actions CI（Stylelint）
│       └── build-zip.yml          # 配布用 ZIP ビルド
├── scripts/
│   └── hooks/
│       └── pre-tool-use.sh    # Claude Code PreToolUse フック
├── wp-content/
│   ├── themes/                # テーマ開発ディレクトリ
│   └── plugins/               # プラグイン開発ディレクトリ
├── .editorconfig              # エディタ設定
├── .env.example               # 環境変数テンプレート
├── .gitignore                 # Git除外設定
├── CLAUDE.md                  # Claude Code プロジェクトルール
├── docker-compose.yml         # Docker 環境定義
├── phpcs.xml                  # WPCS 設定
├── README.md                  # このファイル
└── SECURITY.md                # セキュリティポリシー
```

## 案件への適用方法

### 新しい案件を始める場合

1. このテンプレートをコピー
2. `.env` でポート番号を変更（他の案件と被らないように）
3. `phpcs.xml` の `text_domain` を案件のテキストドメインに変更
4. `CLAUDE.md` に案件固有のルールを追記
5. `wp-content/themes/` または `wp-content/plugins/` にコードを配置

### Snow Monkey 案件の場合

```bash
# テーマはDocker内のWP管理画面からインストール
# カスタマイズプラグインを作成
mkdir -p wp-content/plugins/my-snow-monkey-plus
```

`CLAUDE.md` の Snow Monkey 固有ルールに従って開発します。

### 複数案件の同時開発

ポート番号を変えれば複数の環境を同時に起動できます。

```
案件A: WP=8080, PMA=8081, DB=13306
案件B: WP=8090, PMA=8091, DB=13307
案件C: WP=8100, PMA=8101, DB=13308
```

## よくある操作

### 環境の停止・再開

```bash
# 停止（データは保持される）
docker compose stop

# 再開
docker compose start

# 完全に削除（データも消える）
docker compose down -v
```

### データベースのバックアップ・復元

```bash
# バックアップ
wp db export backup.sql

# 復元
wp db import backup.sql
```

### 本番データの取り込み

本番の DB ダンプがある場合:

```bash
# Dev Container 内で
wp db import production-dump.sql

# URL の置換
wp search-replace 'https://example.com' 'http://localhost:8080' --all-tables
```

## トラブルシューティング

### コンテナが起動しない

```bash
# ログを確認
docker compose logs

# 再ビルド
docker compose build --no-cache
docker compose up -d
```

### ポートが競合する

`.env` でポート番号を変更してください。

### phpcs が動かない

```bash
# WPCS のインストール確認
phpcs -i
# 出力に WordPress, WordPress-Core, WordPress-Extra が含まれることを確認
```

### コミット時に「scripts/security-check.sh が見つかりません」と表示される

以前のバージョンで `scripts/setup-hooks.sh` を実行したクローンには、pre-commit フックが残っています。このスクリプトは廃止したので、フックを削除してください（コミットは止まりませんが、毎回メッセージが出ます）。

```bash
rm .git/hooks/pre-commit
```

セットアップ時に元のフックが `.git/hooks/pre-commit.bak` に退避されている場合は、必要に応じて戻してください。

### Claude Code の認証エラー

```bash
# 再認証
claude logout
claude
```

## 参考リンク

- [Claude Code ドキュメント](https://docs.anthropic.com/en/docs/claude-code/overview)
- [Claude Code Dev Containers](https://code.claude.com/docs/en/devcontainer)
- [Claude Code Sandboxing](https://code.claude.com/docs/en/sandboxing)
- [WordPress Coding Standards](https://developer.wordpress.org/coding-standards/)
- [WPCS GitHub](https://github.com/WordPress/WordPress-Coding-Standards)
- [Dev Containers Specification](https://containers.dev/)

## ライセンス

GPL-2.0-or-later
