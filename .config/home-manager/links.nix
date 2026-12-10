# links.txt の link / each / alias を home.file に変換する。
# mkOutOfStoreSymlink でリポジトリの作業ツリーを直接指すので、ホームでの編集がそのままリポジトリに入る。
{
  config,
  lib,
  dotfilesDir,
  homeDirectory,
  profile,
  ...
}:
let
  toRepo = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/${path}";

  lines = lib.splitString "\n" (builtins.readFile "${dotfilesDir}/links.txt");
  fields = line: lib.filter (s: builtins.isString s && s != "") (builtins.split "[[:space:]]+" line);
  # @minimal の印は列から外し、minimal の構成では印の付いた行だけを残す
  isTag = s: lib.hasPrefix "@" s;
  parsed = lib.filter (e: e != [ ] && !(lib.hasPrefix "#" (builtins.head e))) (map fields lines);
  inProfile = e: profile != "minimal" || builtins.elem "@minimal" e;

  # 追加プロファイルの名前（ローカル設定 claude-profiles に 1 行 1 つ）。lib/dotfiles.sh の claude_profiles と同じ決め方をする。
  # ローカル設定が無く ~/.claude-personal があれば、その PC は個人プロファイルだけを使う構成なので personal とみなす
  profilesFile = "${homeDirectory}/.config/dotfiles/local/claude-profiles";
  claudeProfiles =
    if builtins.pathExists profilesFile then
      # 名前はディレクトリ名になるので、英数字と . _ - だけを使える（lib/dotfiles.sh も同じ条件で絞る）
      lib.filter (s: builtins.match "[A-Za-z0-9._-]+" s != null) (
        map (l: lib.trim (builtins.head (lib.splitString "#" l))) (
          lib.splitString "\n" (builtins.readFile profilesFile)
        )
      )
    else if builtins.pathExists "${homeDirectory}/.claude-personal" then
      [ "personal" ]
    else
      [ ];
  # ホームのパスに {profile} がある行は、追加プロファイルの名前ごとに展開する
  expand =
    e:
    if lib.hasInfix "{profile}" (builtins.elemAt e 1) then
      map (n: [ (builtins.head e) (builtins.replaceStrings [ "{profile}" ] [ n ] (builtins.elemAt e 1)) ] ++ lib.drop 2 e) claudeProfiles
    else
      [ e ];
  entries = lib.concatMap expand (map (lib.filter (s: !(isTag s))) (lib.filter inProfile parsed));

  # link <ホーム> [<リポジトリ>]
  linkEntry =
    e:
    let
      home = builtins.elemAt e 1;
      repo = if builtins.length e > 2 then builtins.elemAt e 2 else home;
    in
    {
      ${home}.source = toRepo repo;
    };

  # each <ディレクトリ>: リポジトリにある直下の項目を 1 件ずつリンクする
  eachEntry =
    e:
    let
      dir = builtins.elemAt e 1;
      children = lib.filterAttrs (name: _: name != ".DS_Store") (builtins.readDir "${dotfilesDir}/${dir}");
    in
    lib.mapAttrs' (name: _: lib.nameValuePair "${dir}/${name}" { source = toRepo "${dir}/${name}"; }) children;

  # alias <ホーム> <ホーム>: ホームの別の場所を指す
  aliasEntry = e: {
    ${builtins.elemAt e 1}.source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/${builtins.elemAt e 2}";
  };

  ofKind = kind: lib.filter (e: builtins.head e == kind) entries;
in
{
  home.file = lib.mkMerge (map linkEntry (ofKind "link") ++ map eachEntry (ofKind "each") ++ map aliasEntry (ofKind "alias"));
  home.sessionVariables.DOTFILES_DIR = dotfilesDir;
}
