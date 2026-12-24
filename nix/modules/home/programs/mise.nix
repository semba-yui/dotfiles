{ lib, pkgs, ... }:

let
  # 使うリポジトリが mise.toml の min_version で求める下限。これを下回る mise は、そのリポジトリでは
  # どのコマンドも動かない。
  miseVersionFloor = "2026.12.5";

  # nixpkgs の mise が下限に届くまで、上流の新しい版をソースからビルドする。nixpkgs が届いたらその版を
  # そのまま使うので、ここが nixpkgs より古い版へ戻すことはない。届いたら let ごと消してよい。
  # Why not nixpkgs.overlays: mise を使うのはこのモジュールだけで、overlay にするとほかのパッケージの
  #   評価まで同じ上書きを通ることになる。
  miseAtLeastFloor =
    if lib.versionAtLeast pkgs.mise.version miseVersionFloor then
      pkgs.mise
    else
      pkgs.mise.overrideAttrs (
        finalAttrs: _: {
          version = "2026.12.6";
          src = pkgs.fetchFromGitHub {
            owner = "jdx";
            repo = "mise";
            tag = "v${finalAttrs.version}";
            hash = "sha256-pNRzCKQ2bY4ljzJu6IunfXt1G6s7JKQVljOJh5nqH48=";
          };
          cargoHash = "sha256-G3mzWcUTevz0fgkYBnFP1Ne/thOS/5RKUTL2pWTD1lY=";
          # Why not テストを流す: nixpkgs のテストの除外一覧は nixpkgs の版に合わせてあり、上流で増えた
          #   ネットワークやサンドボックス外のコマンドに頼るテストで落ちうる。つなぎの間だけなので、
          #   版の確かさは上流の CI に任せる。
          doCheck = false;
        }
      );
in
{
  programs.mise = {
    enable = true;
    package = miseAtLeastFloor;
  };
}
