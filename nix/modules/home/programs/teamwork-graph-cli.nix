{
  inputs,
  lib,
  pkgs,
  ...
}:

let
  teamworkGraphCliBinary = pkgs.callPackage ../../../packages/teamwork-graph-cli.nix { };
  teamworkGraphCliLauncher = pkgs.writeShellApplication {
    name = "twg";
    text = ''
      export DO_NOT_TRACK=1
      # TWG に認証情報の永続化を委ね、owner-only の auth.conf を使う公式デフォルトを上書きしない。
      exec ${lib.getExe teamworkGraphCliBinary} "$@"
    '';
  };
  # enableAll ではなく一覧を上流から作るのは、twg-setup だけを外すため。
  # 一覧を手で持つと、上流が rev を上げて追加した skill が黙って抜ける。
  twgCliSkills = lib.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir "${inputs.twg-cli}/skills")
  );
in
{
  imports = [ ./agent-skills.nix ];

  home.packages = [ teamworkGraphCliLauncher ];

  # skill が指示するサブコマンドは CLI の版で変わるため、CLI と同じモジュールで配る。
  programs.agent-skills = {
    sources.twg-cli = {
      path = inputs.twg-cli;
      subdir = "skills";
      filter.maxDepth = 1;
    };
    # twg-setup は公式インストーラで CLI と skills を入れ直す手順を agent に促し、
    # Nix の release lock と flake 入力が持つべきものを書き換えてしまうため配らない。
    skills.enable = lib.remove "twg-setup" twgCliSkills;
  };
}
