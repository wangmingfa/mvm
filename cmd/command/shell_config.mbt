///|
/// Shell 配置类型：不同 shell 的 PATH 配置语法与配置文件均不同
priv enum ShellConfig {
  /// POSIX 风格（zsh / bash / ksh / sh / dash），export 语法
  Posix(String)
  /// tcsh / csh，setenv 语法
  Csh(String)
  /// fish，fish_add_path 语法（写入 conf.d/mvm.fish）
  Fish(String)
  /// nushell，$env.PATH prepend 语法
  NuShell(String)
}

///|
/// 根据 shell 路径与 home 目录解析对应的 shell 配置（纯函数，便于测试）
/// in_fish：当前进程是否运行在 fish 中（通过 FISH_VERSION 环境变量判断）
fn shell_config_for(
  shell : String,
  home : String,
  in_fish~ : Bool = false,
) -> ShellConfig {
  // fish / nushell 作为嵌套子 shell 启动时 $SHELL 不会改变，
  // 优先用它们自身导出的版本环境变量判断
  if in_fish || shell.contains("fish") {
    ShellConfig::Fish(@fs_ext.join_path(home, ".config/fish/conf.d/mvm.fish"))
  } else if shell.contains("zsh") {
    ShellConfig::Posix(@fs_ext.join_path(home, ".zshrc"))
  } else if shell.contains("bash") {
    let profile = match @os.get_os_name() {
      MacOS => @fs_ext.join_path(home, ".bash_profile")
      _ => @fs_ext.join_path(home, ".bashrc")
    }
    ShellConfig::Posix(profile)
  } else if shell.contains("nushell") || shell.has_suffix("/nu") {
    ShellConfig::NuShell(@fs_ext.join_path(home, ".config/nushell/env.nu"))
  } else if shell.contains("tcsh") {
    ShellConfig::Csh(@fs_ext.join_path(home, ".tcshrc"))
  } else if shell.contains("csh") {
    ShellConfig::Csh(@fs_ext.join_path(home, ".cshrc"))
  } else {
    ShellConfig::Posix(@fs_ext.join_path(home, ".profile"))
  }
}

///|
/// 根据 $SHELL 检测 shell 类型及其配置文件路径
fn detect_shell_config() -> ShellConfig {
  let shell = @env.get_env_var("SHELL").unwrap_or("")
  let home = @env.get_env_var("HOME").unwrap_or("")
  shell_config_for(
    shell,
    home,
    in_fish=@env.get_env_var("FISH_VERSION") is Some(_),
  )
}

///|
/// 提取配置文件路径（用于成功提示中的 source 命令）
fn shell_config_path(config : ShellConfig) -> String {
  match config {
    ShellConfig::Posix(path) => path
    ShellConfig::Csh(path) => path
    ShellConfig::Fish(path) => path
    ShellConfig::NuShell(path) => path
  }
}

///|
fn detect_shell_profile() -> String {
  shell_config_path(detect_shell_config())
}

///|
/// 读取 shell 配置文件内容，不存在则创建空文件
async fn read_or_create_profile(profile_path : String) -> String {
  if !@fs.exists(profile_path) {
    @fs.write_file(profile_path, "", create_mode=CreateOrTruncate)
  }
  @fs.read_file(profile_path).text()
}

///|
/// 将新增行追加到配置文件并输出结果提示
async fn append_shell_profile(
  profile_path : String,
  content : String,
  new_lines : String,
) -> Unit {
  if new_lines != "" {
    let new_content = content + new_lines + "\n"
    @fs.write_file(profile_path, new_content, create_mode=CreateOrTruncate)
    // 已将 PATH 配置写入
    @log.info(@i18n.t("setup.path_configured", args={ "path": profile_path }))
  } else {
    // PATH 已配置，无需修改
    @log.info(
      @i18n.t("setup.path_already_configured", args={ "path": profile_path }),
    )
  }
}

///|
/// 判断配置列表中是否已存在指定路径的配置
fn has_config(configs : Array[ShellConfig], path : String) -> Bool {
  configs.iter().any(s => shell_config_path(s) == path)
}

///|
/// 收集需要写入 PATH 配置的 shell 配置列表：
/// 当前 shell 始终包含（保证首次安装可用），磁盘上已存在的
/// 其他 shell 配置文件也一并写入，避免"从哪个 shell 安装就只配哪个"
async fn collect_shell_configs() -> Array[ShellConfig] {
  let home = @env.get_env_var("HOME").unwrap_or("")
  let configs = [detect_shell_config()]
  // 常规 rc 文件：存在即写入
  let rc_profiles = [
    ShellConfig::Posix(@fs_ext.join_path(home, ".zshrc")),
    ShellConfig::Posix(@fs_ext.join_path(home, ".bashrc")),
    ShellConfig::Posix(@fs_ext.join_path(home, ".bash_profile")),
    ShellConfig::Posix(@fs_ext.join_path(home, ".profile")),
    ShellConfig::Csh(@fs_ext.join_path(home, ".tcshrc")),
    ShellConfig::Csh(@fs_ext.join_path(home, ".cshrc")),
  ]
  for config in rc_profiles {
    let path = shell_config_path(config)
    if @fs.exists(path) && !has_config(configs, path) {
      configs.push(config)
    }
  }
  // fish / nushell：安装目录存在即视为使用该 shell
  if @fs.exists(@fs_ext.join_path(home, ".config/fish")) {
    let config = ShellConfig::Fish(
      @fs_ext.join_path(home, ".config/fish/conf.d/mvm.fish"),
    )
    if !has_config(configs, shell_config_path(config)) {
      configs.push(config)
    }
  }
  if @fs.exists(@fs_ext.join_path(home, ".config/nushell")) {
    let config = ShellConfig::NuShell(
      @fs_ext.join_path(home, ".config/nushell/env.nu"),
    )
    if !has_config(configs, shell_config_path(config)) {
      configs.push(config)
    }
  }
  configs
}

///|
/// 为单个 shell 配置生成尚未写入的 PATH 配置行
fn path_entry_lines(
  content : String,
  entries : Array[String],
  config : ShellConfig,
) -> String {
  let mut new_lines = ""
  for entry in entries {
    let missing = match config {
      ShellConfig::Posix(_) =>
        // 检查是否已存在 PATH 配置（两种模式：开头或中间）
        !content.contains("export PATH=\"\{entry}:") &&
        !content.contains(":\{entry}:")
      _ => !content.contains(entry)
    }
    if missing {
      new_lines += match config {
        ShellConfig::Posix(_) => "\nexport PATH=\"\{entry}:$PATH\""
        ShellConfig::Csh(_) => "\nsetenv PATH \"\{entry}:$PATH\""
        ShellConfig::Fish(_) => "\nfish_add_path \"\{entry}\""
        ShellConfig::NuShell(_) =>
          "\n$env.PATH = ($env.PATH | prepend \"\{entry}\")"
      }
    }
  }
  new_lines
}

///|
/// 为所有检测到的 shell 配置统一写入 PATH
async fn configure_path_unix(bin_dir : String, npm_dir : String) -> Unit {
  let entries = [bin_dir, npm_dir]
  for config in collect_shell_configs() {
    let profile_path = shell_config_path(config)
    // fish 的 conf.d 目录可能不存在，先确保目录存在
    if config is ShellConfig::Fish(_) {
      let home = @env.get_env_var("HOME").unwrap_or("")
      @fs_ext.ensure_dir(@fs_ext.join_path(home, ".config/fish/conf.d"))
    }
    let content = read_or_create_profile(profile_path)
    let new_lines = path_entry_lines(content, entries, config)
    append_shell_profile(profile_path, content, new_lines)
  }
}

///|
/// 过滤掉包含任一给定子串的行，返回新内容
fn filter_lines_not_containing(
  content : String,
  entries : Array[String],
) -> String {
  let kept : Array[String] = []
  for line in content.split("\n") {
    let line = line.to_owned()
    let mut matched = false
    for entry in entries {
      if entry != "" && line.contains(entry) {
        matched = true
        break
      }
    }
    if !matched {
      kept.push(line)
    }
  }
  kept.join("\n")
}
