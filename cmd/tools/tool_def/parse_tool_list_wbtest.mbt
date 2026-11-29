///|
test "parse_tool_list 解析逗号分隔的工具名" {
  // 常规解析
  let result = parse_tool_list("node,bun", _ => "")
  assert_eq(result.length(), 2)
  assert_eq(result[0].to_string(), "node")
  assert_eq(result[1].to_string(), "bun")
  // 空白字符串返回空列表
  assert_eq(parse_tool_list("", _ => "").length(), 0)
  // 前后空格被清理
  let trimmed = parse_tool_list(" node , go ", _ => "")
  assert_eq(trimmed.length(), 2)
  assert_eq(trimmed[0].to_string(), "node")
  assert_eq(trimmed[1].to_string(), "go")
  // 不支持的工具名被忽略（警告回调仍会收到名称）
  assert_eq(parse_tool_list("node,foo", _ => "").length(), 1)
}
