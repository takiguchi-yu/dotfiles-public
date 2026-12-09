{
  description = "Home Manager configuration";

  inputs = {
    # Specify the source of Home Manager and Nixpkgs.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # ユーザー名・ホーム・リポジトリの場所は実行環境から取るので、--impure で評価する。
  outputs =
    { nixpkgs, home-manager, ... }:
    let
      username = builtins.getEnv "USER";
      homeDirectory = builtins.getEnv "HOME";
      dotfilesDir =
        let
          fromEnv = builtins.getEnv "DOTFILES_DIR";
        in
        if fromEnv != "" then fromEnv else "${homeDirectory}/git/private/dotfiles-public";
      # 構成の種類はローカル設定 profile に書く（setup.sh --minimal が minimal と書く）。無ければ full。
      # 出力名を 1 つにしておくと、どの PC でも `home-manager switch --impure`（hms）がその PC の構成を選ぶ。
      profileFile = "${homeDirectory}/.config/dotfiles/local/profile";
      profile =
        if builtins.pathExists profileFile then
          nixpkgs.lib.trim (builtins.readFile profileFile)
        else
          "full";
      entry =
        if profile == "full" then
          ./home.nix
        else if profile == "minimal" then
          ./core.nix
        else
          throw "${profileFile} は full か minimal にしてください: ${profile}";
      pkgs = nixpkgs.legacyPackages.${builtins.currentSystem};
    in
    {
      homeConfigurations.${username} = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          entry
          ./links.nix
        ];
        extraSpecialArgs = {
          inherit
            username
            homeDirectory
            dotfilesDir
            profile
            ;
        };
      };
    };
}
