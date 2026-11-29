///|
/// 执行 self-uninstall：彻底卸载 mvm 自身
/// 删除 MVM_HOME 目录，并清理写入各 shell 配置文件中的 PATH 行
async fn run_self_uninstall(force : Bool) -> CommandResult {
  let result = CommandResult::success()
  let os = @os.get_os_name()
  let mvm_home = @tools.mvm_home()
  let bin_dir = @tool_def.mvm_bin_home()
  let npm_dir = @tool_def.mvm_npm_pkg_home()

  // 展示将要执行的操作
  print_to(
    result,
    @utils.yellow(
      @i18n.t("self_uninstall.will_remove", args={ "dir": mvm_home }),
    ),
  )
  print_to(result, @i18n.t("self_uninstall.path_note"))
  print_to(result, "")

  // 非交互环境必须显式 --force 才允许执行
  if !@stdio.is_stdin_tty() && !force {
    raise fail(@i18n.t("self_uninstall.need_force"))
  }
  // 交互环境下二次确认
  if @stdio.is_stdin_tty() {
    let confirmed = @promptx.confirm(@i18n.t("self_uninstall.confirm_prompt"))
    guard confirmed else {
      print_to(result, @i18n.t("self_uninstall.cancelled"))
      return result
    }
  }

  match os {
    MacOS | Linux => {
      // 清理各 shell 配置文件中的 PATH 行
      remove_path_entries_unix(bin_dir, npm_dir)
      // 最后删除 MVM_HOME（mvm 自身正在运行，Unix 下允许删除）
      @fs_ext.remove_dir(mvm_home)
    }
    Windows => {
      // 清理用户 PATH 环境变量
      remove_path_entries_windows(bin_dir, npm_dir)
      // mvm.exe 正在运行无法删除自身，失败时提示手动删除
      @fs_ext.remove_dir(mvm_home) catch {
        _ =>
          print_to(
            result,
            @utils.yellow(
              @i18n.t("self_uninstall.win_locked", args={ "dir": mvm_home }),
            ),
          )
      }
    }
    _ => ()
  }

  print_to(result, @i18n.t("self_uninstall.success"))
  result
}

///|
/// 从各 shell 配置文件中移除 mvm 写入的 PATH 行（Unix）
async fn remove_path_entries_unix(bin_dir : String, npm_dir : String) -> Unit {
  let home = @env.get_env_var("HOME").unwrap_or("")
  let entries = [bin_dir, npm_dir]
  // POSIX 风格（export）与 csh 风格（setenv）配置：按行过滤
  let line_profiles = [
    ".zshrc", ".bashrc", ".bash_profile", ".profile", ".tcshrc", ".cshrc",
  ]
  for name in line_profiles {
    let path = @fs_ext.join_path(home, name)
    if @fs.exists(path) {
      let content = @fs.read_file(path).text()
      let new_content = filter_lines_not_containing(content, entries)
      if new_content != content {
        @fs.write_file(path, new_content, create_mode=CreateOrTruncate)
      }
    }
  }
  // fish：删除 conf.d/mvm.fish
  let fish_conf = @fs_ext.join_path(home, ".config/fish/conf.d/mvm.fish")
  if @fs.exists(fish_conf) {
    @fs_ext.remove_if_exists(fish_conf)
  }
  // nushell：从 env.nu 中按行过滤
  let nu_env = @fs_ext.join_path(home, ".config/nushell/env.nu")
  if @fs.exists(nu_env) {
    let content = @fs.read_file(nu_env).text()
    let new_content = filter_lines_not_containing(content, entries)
    if new_content != content {
      @fs.write_file(nu_env, new_content, create_mode=CreateOrTruncate)
    }
  }
}

///|
/// 从 Windows 用户 PATH 环境变量中移除 mvm 目录
async fn remove_path_entries_windows(
  bin_dir : String,
  npm_dir : String,
) -> Unit {
  let temp_script = @fs_ext.join_path(bin_dir, "_uninstall_path.ps1")
  let mut script = "$entries = @('\{bin_dir}', '\{npm_dir}')\n"
  script += "$currentPath = [Environment]::GetEnvironmentVariable('PATH', 'User')\n"
  script += "$parts = $currentPath -split ';' | Where-Object {\n"
  script += "    $p = $_.TrimEnd('\\')\n"
  script += "    -not ($entries | Where-Object { $p -eq $_.TrimEnd('\\') })\n"
  script += "}\n"
  script += "[Environment]::SetEnvironmentVariable('PATH', ($parts -join ';'), 'User')\n"
  @fs.write_file(temp_script, script, create_mode=CreateOrTruncate)
  let _ = @process.run("powershell", [
    "-ExecutionPolicy", "Bypass", "-File", temp_script,
  ])
  let _ = @fs_ext.remove_if_exists(temp_script)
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
