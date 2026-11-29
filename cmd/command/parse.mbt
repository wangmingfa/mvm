///|
fn Command::new_with_version(
  command_type : String,
  tool : String,
  version? : String,
  skip_verify~ : Bool = false,
  no_cache~ : Bool = false,
) -> Command raise {
  let t = Tool::from_string(tool)
  match command_type {
    "install" => Install(t, version, skip_verify, no_cache)
    "pin" => {
      guard version is Some(version) else {
        // pin参数无效
        raise fail(@i18n.t("command.pin_invalid_args"))
      }
      Pin(t, version)
    }
    "use" => Use(t, version)
    "uninstall" => Uninstall(t, version)
    // 无效的命令类型
    _ =>
      raise fail(
        @i18n.t("command.invalid_command_type", args={
          "command_type": command_type,
        }),
      )
  }
}

///|
fn parse_with_version(
  command_type : String,
  options : String,
  skip_verify~ : Bool = false,
  no_cache~ : Bool = false,
) -> Command raise {
  match options.split("@").to_array() {
    [before, after] =>
      Command::new_with_version(
        command_type,
        before.to_owned(),
        version=after.to_owned(),
        skip_verify~,
        no_cache~,
      )
    [tool] =>
      Command::new_with_version(
        command_type,
        tool.to_owned(),
        skip_verify~,
        no_cache~,
      )
    // 无效的参数
    _ =>
      raise fail(@i18n.t("command.invalid_args", args={ "options": options }))
  }
}

///|
/// 从参数数组中提取 install 命令的 flags，返回 (skip_verify, no_cache, 剩余位置参数)
fn _extract_install_flags(
  args : ArrayView[String],
) -> (Bool, Bool, Array[String]) {
  let mut skip_verify = false
  let mut no_cache = false
  let positional : Array[String] = []
  for arg in args {
    match arg {
      "--skip-verify" => skip_verify = true
      "--no-cache" => no_cache = true
      _ => positional.push(arg)
    }
  }
  (skip_verify, no_cache, positional)
}

///|
/// 从参数数组中提取 upgrade 命令的 flags，返回 (reinstall, 剩余位置参数)
fn _extract_upgrade_flags(args : ArrayView[String]) -> (Bool, Array[String]) {
  let mut reinstall = false
  let positional : Array[String] = []
  for arg in args {
    match arg {
      "--reinstall" | "-r" => reinstall = true
      _ => positional.push(arg)
    }
  }
  (reinstall, positional)
}

///|
/// 从参数数组中提取 setup 命令的 flags，返回 (use_prefix, tools, 剩余位置参数)
/// --prefix/-p → use_prefix=true
/// --tools=value/-t value → tools=Some(value)
fn _extract_setup_flags(
  args : ArrayView[String],
) -> (Bool, String?, Array[String]) {
  let mut use_prefix = false
  let mut tools : String? = None
  let positional : Array[String] = []
  let args_arr = args.to_owned()
  let mut i = 0
  while i < args_arr.length() {
    let arg = args_arr[i]
    match arg {
      "--prefix" | "-p" => use_prefix = true
      "--tools=" =>
        // --tools= 空值情况
        tools = Some("")
      _ if arg.has_prefix("--tools=") =>
        // --tools=value 形式，"--tools=" 共 8 个字符
        tools = Some(arg[8:].to_owned())
      "--tools" | "-t" =>
        // --tools value 形式，需要取下一个参数
        if i + 1 < args_arr.length() {
          tools = Some(args_arr[i + 1])
          i += 1
        } else {
          tools = Some("")
        }
      _ => positional.push(arg)
    }
    i += 1
  }
  (use_prefix, tools, positional)
}

///|
pub fn get_command(argv : ArrayView[String]) -> Command raise {
  // 处理 install/i 命令（支持灵活的 flag 位置）
  if argv.length() >= 2 && (argv[0] == "install" || argv[0] == "i") {
    let (skip_verify, no_cache, positional) = _extract_install_flags(argv[1:])
    match positional.length() {
      0 =>
        // 请指定要安装的工具
        raise fail(@i18n.t("command.install_no_tool"))
      1 =>
        return parse_with_version(
          "install",
          positional[0],
          skip_verify~,
          no_cache~,
        )
      // install命令只接受一个工具参数
      _ => raise fail(@i18n.t("command.install_one_tool"))
    }
  }
  // 处理 upgrade 命令（支持 --reinstall/-r flag 和灵活的参数位置）
  if argv.length() >= 2 && argv[0] == "upgrade" {
    let (reinstall, positional) = _extract_upgrade_flags(argv[1:])
    match positional.length() {
      0 => return Upgrade(None, reinstall)
      1 => {
        let arg = positional[0]
        // --list/-l 查看版本列表，不是升级操作
        if arg == "--list" || arg == "-l" {
          return UpgradeList
        }
        return Upgrade(Some(arg), reinstall)
      }
      // upgrade命令参数无效
      _ => raise fail(@i18n.t("command.upgrade_invalid_args"))
    }
  }
  match argv {
    ["--help"] | ["-h"] | [] => Help
    ["--version"] | ["-v"] => Version
    ["upgrade"] => Upgrade(None, false)
    // setup 命令支持 --prefix/-p 和 --tools/-t 参数
    ["setup", ..] => {
      let (use_prefix, tools, positional) = _extract_setup_flags(argv[1:])
      // setup 不接受位置参数
      guard positional.length() == 0 else {
        raise fail(@i18n.t("command.setup_unexpected_args"))
      }
      Setup(use_prefix, tools)
    }
    ["pin", options] => parse_with_version("pin", options)
    ["self-uninstall"] => SelfUninstall(false)
    ["self-uninstall", "--force"] | ["self-uninstall", "-f"] =>
      SelfUninstall(true)
    ["use", options] => parse_with_version("use", options)
    ["unuse"] =>
      // 请指定要移除的工具
      raise fail(@i18n.t("command.unuse_no_tool"))
    ["unuse", tool] => Unuse(Tool::from_string(tool))
    // unuse命令只接受一个工具参数
    ["unuse", ..] => raise fail(@i18n.t("command.unuse_one_tool"))
    ["uninstall", options] | ["un", options] =>
      parse_with_version("uninstall", options)
    ["which"] =>
      // 请指定要查看的工具
      raise fail(@i18n.t("command.which_no_tool"))
    ["which", tool] => Which(Tool::from_string(tool))
    // which命令只接受一个工具参数
    ["which", ..] => raise fail(@i18n.t("command.which_one_tool"))
    ["current"] => Current(None)
    ["current", tool] => Current(Some(Tool::from_string(tool)))
    // current命令只接受一个工具参数
    ["current", ..] => raise fail(@i18n.t("command.current_one_tool"))
    ["run"] =>
      // 请指定要运行的工具和版本
      raise fail(@i18n.t("command.run_no_tool_version"))
    // Volta 兼容语法：mvm run --node 18 node app.js
    ["run", tool_flag, .. run_args] if tool_flag.has_prefix("--") => {
      @log.debug(
        @i18n.t("command.debug_volta_syntax_entry", args={
          "flag": tool_flag,
          "args": Repr(run_args).to_string(),
        }),
      )
      let tool_name = tool_flag[2:].to_owned()
      @log.debug(
        @i18n.t("command.debug_volta_tool_name", args={ "name": tool_name }),
      )
      match Tool::from_string_with_option_result(tool_name) {
        Some(t) => {
          guard run_args.length() >= 1 else {
            // 缺少版本号
            @log.debug(
              @i18n.t("command.debug_volta_missing_version", args={
                "flag": tool_flag,
              }),
            )
            raise fail(
              @i18n.t("command.run_volta_missing_version", args={
                "flag": tool_flag,
              }),
            )
          }
          let version = run_args[0]
          let cmd_args = run_args[1:].to_owned()
          @log.debug(
            @i18n.t("command.debug_volta_parsed", args={
              "tool": t.to_string(),
              "version": version,
              "cmd_args": Repr(cmd_args).to_string(),
            }),
          )
          Run(t, version, cmd_args)
        }
        None => {
          // 不支持的 -- 选项
          @log.debug(
            @i18n.t("command.debug_volta_unknown_tool", args={
              "flag": tool_flag,
            }),
          )
          raise fail(
            @i18n.t("command.run_volta_unknown_tool", args={ "flag": tool_flag }),
          )
        }
      }
    }
    // 位置参数语法：mvm run node@18 node -v 或 mvm run node npm -v
    ["run", tool_version, .. run_args] => {
      @log.debug(
        @i18n.t("command.debug_positional_syntax_entry", args={
          "tool_version": tool_version,
          "args": Repr(run_args).to_string(),
        }),
      )
      match tool_version.split("@").to_array() {
        // 支持：node@18
        [tool, version] => {
          let t = Tool::from_string(tool.to_owned())
          @log.debug(
            @i18n.t("command.debug_positional_parsed", args={
              "tool": t.to_string(),
              "version": version.to_owned(),
              "cmd_args": Repr(run_args).to_string(),
            }),
          )
          Run(t, version.to_owned(), run_args.to_owned())
        }
        // 也支持不传版本号（自动根据运行目录获取版本号）：node
        [tool] => {
          let t = Tool::from_string(tool.to_owned())
          @log.debug(
            @i18n.t("command.debug_positional_no_version", args={
              "tool": t.to_string(),
              "cmd_args": Repr(run_args).to_string(),
            }),
          )
          Run(t, "", run_args.to_owned())
        }
        // 无效的版本格式
        _ => {
          @log.debug(
            @i18n.t("command.debug_positional_invalid_format", args={
              "version": tool_version,
            }),
          )
          raise fail(
            @i18n.t("command.run_invalid_version_format", args={
              "version": tool_version,
            }),
          )
        }
      }
    }
    ["list"] | ["ls"] => List(None)
    ["list", tool] | ["ls", tool] => List(Some(Tool::from_string(tool)))
    ["cache", "clean"] => CacheClean
    // 请使用mvm cache clean清理缓存
    ["cache"] => raise fail(@i18n.t("command.cache_clean_hint"))
    // 不支持的cache子命令
    ["cache", ..] => raise fail(@i18n.t("command.cache_unsupported_sub"))
    ["config", "list"] | ["config", "ls"] | ["config", "l"] => ConfigList
    // 请使用mvm config list查看配置
    ["config"] => raise fail(@i18n.t("command.config_list_hint"))
    ["config", "set", key, value] => ConfigSet(key, value)
    ["config", "set", preset] => ConfigPreset(preset)
    // config set命令需要提供key和value
    ["config", "set", ..] => {
      let url = "https://cdn.gh-proxy.org/" + "$" + "URL"
      raise fail(@i18n.t("command.config_set_need_kv", args={ "url": url }))
    }
    // 不支持的config子命令
    ["config", subcommand, ..] =>
      raise fail(
        @i18n.t("command.config_unsupported_sub", args={
          "subcommand": subcommand,
        }),
      )
    ["lang", "install", path] => LangInstall(path)
    // 请指定语言包JSON文件路径
    ["lang", "install"] => raise fail(@i18n.t("command.lang_install_need_path"))
    ["lang", "list"] | ["lang", "ls"] => LangList
    ["lang", "remove", code] => LangRemove(code)
    // 请指定要移除的语言代码
    ["lang", "remove"] => raise fail(@i18n.t("command.lang_remove_need_code"))
    ["lang", "set", code] => LangSet(code)
    // 请指定要设置的语言代码
    ["lang", "set"] => raise fail(@i18n.t("command.lang_set_need_code"))
    // 请使用mvm lang list查看可用语言
    ["lang"] => raise fail(@i18n.t("command.lang_list_hint"))
    // 不支持的lang子命令
    ["lang", subcommand, ..] =>
      raise fail(
        @i18n.t("command.lang_unsupported_sub", args={
          "subcommand": subcommand,
        }),
      )
    // 命令缺少参数
    [cmd] =>
      raise fail(@i18n.t("error.command_missing_args", args={ "cmd": cmd }))
    _ => {
      // 无效的命令
      let msg = argv.join(" ")
      raise fail(@i18n.t("error.invalid_command", args={ "cmd": msg }))
    }
  }
}
