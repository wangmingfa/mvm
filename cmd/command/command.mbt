///|
#derive(Debug)
pub(all) enum Command {
  Help
  Version
  Upgrade(String?, Bool) // 可指定升级目标版本号，None 表示升级到最新版；Bool 为是否重新安装当前版本
  UpgradeList // 查询所有可用的 mvm 版本
  Setup(Bool, String?) // Bool: 是否使用前缀；String?: 指定管理的工具列表（"all" 或逗号分隔，None 表示交互选择）
  SelfUninstall(Bool) // Bool: 是否跳过确认（--force）
  Install(Tool, String?, Bool, Bool) // 第一个 Bool 为是否跳过 SHA256 校验，第二个 Bool 为是否不使用缓存
  Pin(Tool, String)
  Use(Tool, String?)
  Unuse(Tool)
  List(Tool?)
  Uninstall(Tool, String?)
  Which(Tool)
  Current(Tool?)
  Run(Tool, String, Array[String])
  CacheClean
  ConfigList
  ConfigSet(String, String)
  ConfigPreset(String)
  LangInstall(String) // 安装语言包：mvm lang install <json文件路径>
  LangList // 列出可用语言：mvm lang list
  LangRemove(String) // 移除语言包：mvm lang remove <lang_code>
  LangSet(String) // 设置当前语言：mvm lang set <lang_code>
}

///|
pub impl Show for Command with fn to_string(s) {
  match s {
    Help => "Help"
    Version => "Version"
    Upgrade(version, reinstall) =>
      "Upgrade(\{@utils.option_to_string(version)}, reinstall=\{reinstall})"
    UpgradeList => "UpgradeList"
    Setup(use_prefix, tools) =>
      "Setup(\{use_prefix}, \{@utils.option_to_string(tools)})"
    SelfUninstall(force) => "SelfUninstall(\{force})"
    Install(tool, version, skip_verify, no_cache) =>
      "Install(\{tool.to_string()}, \{@utils.option_to_string(version)}, skip_verify=\{skip_verify}, no_cache=\{no_cache})"
    Pin(tool, version) => "Pin(\{tool.to_string()}, \{version})"
    Use(tool, version) =>
      "Use(\{tool.to_string()}, \{@utils.option_to_string(version)})"
    Unuse(tool) => "Unuse(\{tool.to_string()})"
    List(Some(tool)) => "List(\{tool.to_string()})"
    List(None) => "List(All)"
    Uninstall(tool, version) =>
      "Uninstall(\{tool.to_string()}, \{@utils.option_to_string(version)})"
    Which(tool) => "Which(\{tool.to_string()})"
    Current(Some(tool)) => "Current(\{tool.to_string()})"
    Current(None) => "Current(All)"
    Run(tool, version, args) =>
      "Run(\{tool.to_string()}, \{version}, \{Repr(args)})"
    CacheClean => "CacheClean"
    ConfigList => "ConfigList"
    ConfigSet(key, value) => "ConfigSet(\{key}, \{value})"
    ConfigPreset(name) => "ConfigPreset(\{name})"
    LangInstall(path) => "LangInstall(\{path})"
    LangList => "LangList"
    LangRemove(code) => "LangRemove(\{code})"
    LangSet(code) => "LangSet(\{code})"
  }
}

///|
pub impl Show for Command with fn output(s, logger) {
  logger.write_string(Show::to_string(s))
}

///|
fn[T : Show] get_arg_value_from_args(
  args : Array[T],
  key : String,
  default? : String,
) -> String? {
  let find_arg_key = "--\{key}"
  let find_arg_key_with_equal = "\{find_arg_key}="
  for idx, arg in args {
    let arg_str = arg.to_string()
    if arg_str == find_arg_key {
      return args.get(idx + 1).map(v => v.to_string())
    }
    if arg_str.has_prefix(find_arg_key_with_equal) {
      return Some(arg_str[find_arg_key_with_equal.length():].to_owned())
    }
  }
  if default is Some(default) {
    return Some(default)
  }
  None
}

///|
test "get_arg_value" {
  let args = [
    "--log-level=debug", // key=value
     "--node", "24", // key value
  ]
  debug_inspect(
    get_arg_value_from_args(args, "log-level"),
    content=(
      #|Some("debug")
    ),
  )
  debug_inspect(
    get_arg_value_from_args(args, "node"),
    content=(
      #|Some("24")
    ),
  )
  debug_inspect(
    get_arg_value_from_args(args, "zig", default="v0.15.1"),
    content=(
      #|Some("v0.15.1")
    ),
  )
}

// =====================
// get_command 命令解析测试
// =====================

///|
test "get_command: 基本命令" {
  // 无参数 → Help
  guard! @utils.to_result(() => get_command([])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Help))
  // --help → Help
  guard! @utils.to_result(() => get_command(["--help"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Help))
  // -h → Help
  guard! @utils.to_result(() => get_command(["-h"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Help))
  // --version → Version
  guard! @utils.to_result(() => get_command(["--version"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Version))
  // -v → Version
  guard! @utils.to_result(() => get_command(["-v"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Version))
}

///|
test "get_command: install 命令" {
  // install node@20
  guard! @utils.to_result(() => get_command(["install", "node@20"])) is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), false, false)),
  )
  // i node@20 (缩写)
  guard! @utils.to_result(() => get_command(["i", "node@20"])) is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), false, false)),
  )
  // install node (无版本号)
  guard! @utils.to_result(() => get_command(["install", "node"])) is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, None, false, false)),
  )
  // install node@20 --skip-verify
  guard! @utils.to_result(() => {
      get_command(["install", "node@20", "--skip-verify"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), true, false)),
  )
  // install node@20 --no-cache
  guard! @utils.to_result(() => {
      get_command(["install", "node@20", "--no-cache"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), false, true)),
  )
  // install node@20 --skip-verify --no-cache
  guard! @utils.to_result(() => {
      get_command(["install", "node@20", "--skip-verify", "--no-cache"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), true, true)),
  )
  // install bun@lts
  guard! @utils.to_result(() => get_command(["install", "bun@lts"])) is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Bun, Some("lts"), false, false)),
  )
  // install go@1.23
  guard! @utils.to_result(() => get_command(["install", "go@1.23"])) is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Go, Some("1.23"), false, false)),
  )
}

///|
test "get_command: install 灵活 flag 位置" {
  // --skip-verify 在工具参数前
  guard! @utils.to_result(() => {
      get_command(["install", "--skip-verify", "node@20"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), true, false)),
  )
  // --no-cache 在工具参数前
  guard! @utils.to_result(() => {
      get_command(["install", "--no-cache", "node@20"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), false, true)),
  )
  // 两个 flag 在工具参数前
  guard! @utils.to_result(() => {
      get_command(["install", "--skip-verify", "--no-cache", "node@20"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), true, true)),
  )
  // flag 在前和在后的组合
  guard! @utils.to_result(() => {
      get_command(["install", "--no-cache", "node@20", "--skip-verify"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), true, true)),
  )
  // 缩写 i 也支持灵活位置
  guard! @utils.to_result(() => get_command(["i", "--skip-verify", "node@20"]))
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Install(Node, Some("20"), true, false)),
  )
}

///|
test "get_command: use/pin/unuse 命令" {
  // use node@20
  guard! @utils.to_result(() => get_command(["use", "node@20"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Use(Node, Some("20"))))
  // use node (无版本号)
  guard! @utils.to_result(() => get_command(["use", "node"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Use(Node, None)))
  // pin node@20.18.0
  guard! @utils.to_result(() => get_command(["pin", "node@20.18.0"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Pin(Node, "20.18.0")))
  // unuse node
  guard! @utils.to_result(() => get_command(["unuse", "node"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Unuse(Node)))
}

///|
test "get_command: list/current/which 命令" {
  // list
  guard! @utils.to_result(() => get_command(["list"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(List(None)))
  // ls (缩写)
  guard! @utils.to_result(() => get_command(["ls"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(List(None)))
  // list node
  guard! @utils.to_result(() => get_command(["list", "node"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(List(Some(Node))))
  // current
  guard! @utils.to_result(() => get_command(["current"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Current(None)))
  // current node
  guard! @utils.to_result(() => get_command(["current", "node"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Current(Some(Node))))
  // which node
  guard! @utils.to_result(() => get_command(["which", "node"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Which(Node)))
}

///|
test "get_command: run 命令（位置参数新语法）" {
  // run node@18 node -v
  guard! @utils.to_result(() => get_command(["run", "node@18", "node", "-v"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Run(Node, "18", ["node", "-v"])))
  // run node npm -v (无版本号)
  guard! @utils.to_result(() => get_command(["run", "node", "npm", "-v"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Run(Node, "", ["npm", "-v"])))
  // run bun@1.1.0 bun run dev
  guard! @utils.to_result(() => {
      get_command(["run", "bun@1.1.0", "bun", "run", "dev"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Run(Bun, "1.1.0", ["bun", "run", "dev"])),
  )
}

///|
test "get_command: run 命令（Volta 兼容语法）" {
  // run --node 18 node app.js
  guard! @utils.to_result(() => {
      get_command(["run", "--node", "18", "node", "app.js"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Run(Node, "18", ["node", "app.js"])),
  )
  // run --bun 1.1.0 bun run dev
  guard! @utils.to_result(() => {
      get_command(["run", "--bun", "1.1.0", "bun", "run", "dev"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Run(Bun, "1.1.0", ["bun", "run", "dev"])),
  )
  // run --go 1.23 go version
  guard! @utils.to_result(() => {
      get_command(["run", "--go", "1.23", "go", "version"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(Run(Go, "1.23", ["go", "version"])),
  )
}

///|
test "get_command: upgrade 命令" {
  // upgrade（升级到最新版）
  guard! @utils.to_result(() => get_command(["upgrade"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Upgrade(None, false)))
  // upgrade v1.0.0（升级到指定版本）
  guard! @utils.to_result(() => get_command(["upgrade", "v1.0.0"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Upgrade(Some("v1.0.0"), false)))
  // upgrade --list（查看版本列表）
  guard! @utils.to_result(() => get_command(["upgrade", "--list"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(UpgradeList))
  // upgrade -l（查看版本列表）
  guard! @utils.to_result(() => get_command(["upgrade", "-l"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(UpgradeList))
  // upgrade --reinstall（重新安装当前版本）
  guard! @utils.to_result(() => get_command(["upgrade", "--reinstall"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Upgrade(None, true)))
  // upgrade -r（重新安装当前版本，缩写）
  guard! @utils.to_result(() => get_command(["upgrade", "-r"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Upgrade(None, true)))
  // upgrade --reinstall v1.0.0（重新安装指定版本）
  guard! @utils.to_result(() => {
      get_command(["upgrade", "--reinstall", "v1.0.0"])
    })
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Upgrade(Some("v1.0.0"), true)))
  // upgrade v1.0.0 --reinstall（flag 在后）
  guard! @utils.to_result(() => {
      get_command(["upgrade", "v1.0.0", "--reinstall"])
    })
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Upgrade(Some("v1.0.0"), true)))
}

///|
test "get_command: setup/cache/config 命令" {
  // setup
  guard! @utils.to_result(() => get_command(["setup"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(false, None)))
  // setup --prefix
  guard! @utils.to_result(() => get_command(["setup", "--prefix"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(true, None)))
  // setup -p
  guard! @utils.to_result(() => get_command(["setup", "-p"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(true, None)))
  // setup --tools all
  guard! @utils.to_result(() => get_command(["setup", "--tools", "all"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(false, Some("all"))))
  // setup --tools=node,bun
  guard! @utils.to_result(() => get_command(["setup", "--tools=node,bun"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(false, Some("node,bun"))))
  // setup -t node,bun
  guard! @utils.to_result(() => get_command(["setup", "-t", "node,bun"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(false, Some("node,bun"))))
  // setup -p --tools all
  guard! @utils.to_result(() => get_command(["setup", "-p", "--tools", "all"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(Setup(true, Some("all"))))
  // cache clean
  guard! @utils.to_result(() => get_command(["cache", "clean"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(CacheClean))
  // config list
  guard! @utils.to_result(() => get_command(["config", "list"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(ConfigList))
  // config ls
  guard! @utils.to_result(() => get_command(["config", "ls"])) is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(ConfigList))
  // config set github_proxy https://example.com/$URL
  guard! @utils.to_result(() => {
      get_command(["config", "set", "github_proxy", "https://example.com/$URL"])
    })
    is Ok(cmd)
  debug_inspect(
    cmd,
    content=@debug.to_string(
      ConfigSet("github_proxy", "https://example.com/$URL"),
    ),
  )
  // config set china (预设)
  guard! @utils.to_result(() => get_command(["config", "set", "china"]))
    is Ok(cmd)
  debug_inspect(cmd, content=@debug.to_string(ConfigPreset("china")))
}

///|
test "get_command: 错误命令" {
  // unuse 无参数 → 报错
  guard! @utils.to_result(() => get_command(["unuse"])) is Err(_)
  // which 无参数 → 报错
  guard! @utils.to_result(() => get_command(["which"])) is Err(_)
  // run 无参数 → 报错
  guard! @utils.to_result(() => get_command(["run"])) is Err(_)
  // run 使用未知的 --flag → 报错
  guard! @utils.to_result(() => get_command(["run", "--unknown", "1.0", "cmd"]))
    is Err(_)
  // run 使用 --flag 但缺版本号 → 报错
  guard! @utils.to_result(() => get_command(["run", "--node"])) is Err(_)
  // 不存在的命令 → 报错
  guard! @utils.to_result(() => get_command(["foobar"])) is Err(_)
  // pin 无版本号 → 报错
  guard! @utils.to_result(() => get_command(["pin", "node"])) is Err(_)
}
