{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  repositoryDirectory = builtins.dirOf config.programs.nh.darwinFlake;

  playSystemSound = name: {
    type = "command";
    command = "afplay /System/Library/Sounds/${name}.aiff";
    async = true;
  };

  # 上流の shebang は /usr/bin/env python3 で、起動元の PATH 次第で macOS 付属の python3 に当たるため、
  # Nix の python3 に固定する。
  japaneseGuardHookScript = pkgs.runCommand "japanese-guard.py" { } ''
    substitute ${inputs.claude-code-japanese-guard}/hooks/japanese-guard.py $out \
      --replace-fail '#!/usr/bin/env python3' '#!${lib.getExe pkgs.python3}'
    chmod +x $out
  '';

  # command に store パスを書くと、版を上げるたびに merge-claude-settings.jq が古い hook を残すため、
  # home.file で固定パスに置いたスクリプトを指す。
  japaneseGuardHook = {
    type = "command";
    command = "~/.claude/hooks/japanese-guard.py";
  };

  # 版は Nix で固定できず Claude Code のキャッシュが持つため、上流に追従させて端末間の差を残さない。
  githubMarketplace = repo: {
    autoUpdate = true;
    source = {
      source = "github";
      inherit repo;
    };
  };

  declaredSettings = (pkgs.formats.json { }).generate "claude-settings.json" {
    "$schema" = "https://json.schemastore.org/claude-code-settings.json";

    advisorModel = "fable";
    askUserQuestionTimeout = "never";
    autoCompactEnabled = true;
    autoUpdatesChannel = "latest";
    editorMode = "normal";
    language = "日本語";
    preferredNotifChannel = "ghostty";
    switchModelsOnFlag = false;
    tui = "fullscreen";

    # 未導入の端末では、起動後に Claude Code がマーケットプレイスを clone してプラグインを取得する。
    # ここで true にしたものは /plugin で無効化しても switch のたびに戻る。
    # 仕事用リポジトリを参照する swo-front-plugins は、その clone がない端末で読み込めないため宣言しない。
    enabledPlugins = {
      "code-review@claude-plugins-official" = true;
      "codex@openai-codex" = true;
      "figma@claude-plugins-official" = true;
      # Codex と共用し、プラグインに含まれない in-progress も使うため agent-skills.nix から配る。
      # キーを消すだけでは既存の settings.json に true が残り、同じ skill が二重に入る。
      "mattpocock-skills@mattpocock" = false;
      "pr-review-toolkit@claude-plugins-official" = true;
      "pstack@pstack-claude-code-ja" = true;
      "quint-llm-kit@quint-llm-kit" = true;
      "security-guidance@claude-plugins-official" = true;
      "storybook@storybook" = true;
    };

    env = {
      CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR = "1";
      CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1";
      DISABLE_ERROR_REPORTING = "1";
      ENABLE_LSP_TOOL = "1";
    };

    # claude-plugins-official は組み込みのため宣言しない。
    # 有効なプラグインがないものも、どの端末でも /plugin から選べるように並べる。
    # 名前は各リポジトリの marketplace.json の name に合わせる。Claude Code は宣言した名前ではなく、その name で登録する。
    extraKnownMarketplaces = {
      agent-browser = githubMarketplace "vercel-labs/agent-browser";
      anthropic-agent-skills = githubMarketplace "anthropics/skills";
      chrome-devtools-plugins = githubMarketplace "ChromeDevTools/chrome-devtools-mcp";
      claude-community = githubMarketplace "anthropics/claude-plugins-community";
      cursor-plugins = githubMarketplace "cursor/plugins";
      knowledge-work-plugins = githubMarketplace "anthropics/knowledge-work-plugins";
      mattpocock = githubMarketplace "mattpocock/skills";
      openai-codex = githubMarketplace "openai/codex-plugin-cc";
      pstack-claude-code-ja = githubMarketplace "lc-semba-ryuichiro/pstack-claude-code-ja";
      quint-llm-kit = githubMarketplace "quint-co/quint-llm-kit";
      storybook = githubMarketplace "storybookjs/mcp";
    };

    hooks = {
      # 待ち状態の種類を音で聞き分けられるようにする。
      Notification = [
        {
          matcher = "idle_prompt";
          hooks = [ (playSystemSound "Submarine") ];
        }
        {
          matcher = "permission_prompt";
          hooks = [ (playSystemSound "Ping") ];
        }
      ];
      # 「次の一手」の箱は画面に出てからでは差し戻せないため、ツール呼び出しの時点で止める。
      # matcher を wrap_up だけにすると完全一致として扱われ、MCP の接頭辞が付いた実際の名前に当たらない。
      PreToolUse = [
        {
          matcher = "mcp__.*__wrap_up";
          hooks = [ japaneseGuardHook ];
        }
      ];
      # 通知音のグループへ足すと、適用済みの settings.json に元のグループが残り、通知音が二重に鳴る。
      Stop = [
        { hooks = [ (playSystemSound "Funk") ]; }
        { hooks = [ japaneseGuardHook ]; }
      ];
    };

    permissions = {
      defaultMode = "auto";

      allow = [
        "Bash(cat:*)"
        "Bash(echo:*)"
        "Bash(ls:*)"
        "Bash(mkdir:*)"
        "Bash(npm init:*)"
        "Bash(npm install:*)"
        "Bash(pnpm install:*)"
        "Bash(yarn install:*)"
        "WebSearch"
      ];

      ask = [
        "Bash(git checkout:*)"
        "Bash(git push:*)"
        "Bash(git reset:*)"
        "Bash(rm:*)"
      ];

      # 取り消せない操作、秘密情報への接触、レビューや検査の迂回を、許可の確認ごと塞ぐ。
      deny = [
        "Bash(brew install:*)"
        "Bash(chmod 777:*)"
        "Bash(gh repo delete:*)"
        "Bash(git commit --no-verify:*)"
        "Bash(git config:*)"
        "Bash(git push --force:*)"
        "Bash(git push -f:*)"
        "Bash(git push origin --force:*)"
        "Bash(git push origin -f:*)"
        "Bash(git rebase:*)"
        "Bash(nc:*)"
        "Bash(npm publish:*)"
        "Bash(pnpm publish:*)"
        "Bash(psql:*)"
        "Bash(sudo:*)"
        "Bash(wget:*)"
        "Edit(**/.env)"
        "Edit(**/.env.*.local)"
        "Edit(**/.env.dev*)"
        "Edit(**/.env.local)"
        "Edit(**/.env.prod*)"
        "Edit(**/.env.stag*)"
        "Edit(~/.ssh/**)"
        "Read(**/.env)"
        "Read(**/.env.*.local)"
        "Read(**/.env.dev*)"
        "Read(**/.env.local)"
        "Read(**/.env.prod*)"
        "Read(**/.env.stag*)"
        "Read(~/.ssh/**)"
      ];
    };

    statusLine = {
      type = "command";
      command = "bash ~/.claude/scripts/statusline.sh";
    };
  };
in
{
  home.file.".claude/scripts/statusline.sh" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repositoryDirectory}/claude/.claude/scripts/statusline.sh";
    force = true;
  };

  # /setup-pstack がこのファイルを丸ごと上書きするため、store ではなくリポジトリへ向け、再実行の結果を差分で残す。
  home.file.".claude/rules/pstack-models.md" = {
    source = config.lib.file.mkOutOfStoreSymlink "${repositoryDirectory}/claude/.claude/rules/pstack-models.md";
    force = true;
  };

  home.file.".claude/hooks/japanese-guard.py".source = japaneseGuardHookScript;

  # 本体とランチャーは公式の自動更新に任せ、共有する指示だけを配置する。
  home.file.".claude/CLAUDE.md".source = ../../../../claude/.claude/CLAUDE.md;

  # settings.json はプラグインや画面上の変更で Claude Code 自身も書き換えるため、ファイルごと置き換えず、
  # 宣言した項目だけを既存の設定へ重ねる。重ね方は merge-claude-settings.jq とそのテストを参照。
  home.activation.mergeClaudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings_file="$HOME/.claude/settings.json"
    run mkdir -p "$HOME/.claude"
    if [[ -f $settings_file ]]; then
      merged_file="$(mktemp "$HOME/.claude/.settings.json.XXXXXX")"
      ${lib.getExe pkgs.jq} -s -f ${../../../scripts/merge-claude-settings.jq} "$settings_file" ${declaredSettings} >"$merged_file"
      run mv "$merged_file" "$settings_file"
    else
      run install -m 0644 ${declaredSettings} "$settings_file"
    fi
  '';
}
