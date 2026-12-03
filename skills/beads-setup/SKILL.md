---
description: Beads (bd) をリポジトリへ導入する、離脱させる、同期と git 操作の設定を確認する手順を定める。.beads の無いリポジトリで bd init を実行するとき、.beads-optout を扱うとき、bd prime が Git authority の no git operations の行を注入したとき、bd dolt push を検討するときに使う。
---

# Beads の導入・離脱・同期

判断の基準と記録の規律は `~/.claude/rules/placement.md` にある。本スキルには、導入と離脱と同期の手順だけを置く。

## 未導入リポジトリでの初期化

git リポジトリで長期タスクを扱うのに `.beads/` が無い場合、リポジトリ直下に `.beads-optout` が無いことを確認したうえで、次のコマンドで初期化してください。

```bash
bd init --stealth --skip-agents --non-interactive --init-if-missing
```

- `--stealth`: beads のファイルを `.git/info/exclude` で除外し、共有リポジトリを汚さない。git コミットも作らない
- `--skip-agents`: `CLAUDE.md`、`AGENTS.md`、プロジェクト側フックの生成を抑止する。フックはグローバルに導入済みで、重複させないため
- `--non-interactive`: 対話プロンプトを出さない
- `--init-if-missing`: 初期化済みなら何もせず正常終了する

フラグを省いた素の `bd init` は、`CLAUDE.md` と `AGENTS.md` とプロジェクト側フックを作成したうえで git コミットまで自動作成します。これらは意図しない変更になるため、上記のフラグを必ず付けてください。

## オプトアウト

リポジトリ直下に `.beads-optout` を置いたプロジェクトでは、Beads を初期化しても提案してもいけません。

```bash
touch .beads-optout
```

`.beads/` が無いプロジェクトではフックは何も出力しないため、未初期化のリポジトリはそれだけで Beads が動作しない状態です。初期化済みのリポジトリを離脱させるときは、必要なら `bd export` で退避したうえで `.beads/` を削除してください。

## 同期と git 操作

`bd prime` が示す Git authority と Git workflow は、Beads のコミット、同期、引き継ぎにだけ適用してください。依頼の達成に必要な通常のローカル git 操作は禁止されません。`no-git-ops` が true のままだと `Git authority: no git operations in this context` が注入されます。`bd init --stealth` は、グローバルの設定ファイル `~/.config/bd/config.yaml` があり、リポジトリ側の設定ファイルがまだ無いとき、`no-git-ops: true` をグローバルの設定へ書くことがあります。この挙動は bd v1.1.2 で実測し、v1.3.2 まで同じ処理であることをソースで確認しました。そのため、`setup-beads.sh` が `~/.claude/settings.json` の `env` に `BD_NO_GIT_OPS=false` を設定して固定します。この行が注入されたときは、`bd config show` で `no-git-ops` の値と出所を確認し、`env` が設定されていなければ `setup-beads.sh` の再実行を依頼者に提案してください。リモートを持たないリポジトリでは、`false` でも authority の行は残ります。

`git push` の扱いは `operation.md` の「外部への書き込みと公開を慎重に扱う」にしたがいます。`bd dolt push` もリモートへの送信なので、依頼者が明示的に指示したときだけ実行してください。ローカルの `.beads/` に書き込むだけで、セッションをまたぐ引き継ぎは成立します。
