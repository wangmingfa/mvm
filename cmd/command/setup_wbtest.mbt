///|
test "shell_config_for 识别各 shell" {
  let home = "/home/u"
  // zsh / bash / 兜底
  assert_true(
    match shell_config_for("/usr/bin/zsh", home) {
      ShellConfig::Posix(path) => path == "/home/u/.zshrc"
      _ => false
    },
  )
  assert_true(
    match shell_config_for("/bin/bash", home) {
      ShellConfig::Posix(path) => path == "/home/u/.bashrc"
      _ => false
    },
  )
  assert_true(
    match shell_config_for("/bin/sh", home) {
      ShellConfig::Posix(path) => path == "/home/u/.profile"
      _ => false
    },
  )
  // fish：SHELL 直接指向 fish
  assert_true(
    match shell_config_for("/usr/bin/fish", home) {
      ShellConfig::Fish(path) => path == "/home/u/.config/fish/conf.d/mvm.fish"
      _ => false
    },
  )
  // fish：嵌套子 shell 场景，$SHELL 仍是 bash 但 FISH_VERSION 存在
  assert_true(
    match shell_config_for("/bin/bash", home, in_fish=true) {
      ShellConfig::Fish(path) => path == "/home/u/.config/fish/conf.d/mvm.fish"
      _ => false
    },
  )
  // nushell：完整名称与以 /nu 结尾两种形式
  assert_true(
    match shell_config_for("/usr/bin/nushell", home) {
      ShellConfig::NuShell(path) => path == "/home/u/.config/nushell/env.nu"
      _ => false
    },
  )
  assert_true(
    match shell_config_for("/usr/bin/nu", home) {
      ShellConfig::NuShell(path) => path == "/home/u/.config/nushell/env.nu"
      _ => false
    },
  )
  // tcsh / csh
  assert_true(
    match shell_config_for("/usr/bin/tcsh", home) {
      ShellConfig::Csh(path) => path == "/home/u/.tcshrc"
      _ => false
    },
  )
  assert_true(
    match shell_config_for("/usr/bin/csh", home) {
      ShellConfig::Csh(path) => path == "/home/u/.cshrc"
      _ => false
    },
  )
}

///|
test "filter_lines_not_containing 按子串过滤行" {
  let content = "line1\nexport PATH=\"/home/u/.mvm/bin:$PATH\"\nline3"
  assert_eq(
    filter_lines_not_containing(content, ["/home/u/.mvm/bin"]),
    "line1\nline3",
  )
  // 无匹配时原样返回
  assert_eq(filter_lines_not_containing(content, ["/other/path"]), content)
  // 空条目不参与匹配
  assert_eq(filter_lines_not_containing(content, []), content)
  // 多条目任一命中即过滤
  let multi = "a\nnpm-pkg\nb"
  assert_eq(filter_lines_not_containing(multi, ["npm-pkg"]), "a\nb")
  // 空内容
  assert_eq(filter_lines_not_containing("", ["x"]), "")
}
