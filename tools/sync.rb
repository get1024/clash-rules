# Run with the system Ruby on macOS. No gems are needed.
require "erb"
require "json"
require "yaml"
require "tempfile"

ROOT = File.expand_path("..", __dir__)
MAC = File.join(ROOT, "macos")
APP = File.expand_path("~/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev")

def yaml_at(path)
  YAML.safe_load(File.read(path))
end

def subscription_file(registry, uid, dir)
  item = registry.fetch("items").find { |row| row["uid"] == uid }
  name = item && item["file"]
  abort "Missing or invalid extension file in profiles.yaml" unless name && File.basename(name) == name
  File.join(dir, name)
end

def read_mac
  dir = File.join(APP, "profiles")
  registry = yaml_at(File.join(APP, "profiles.yaml"))
  active = registry.fetch("items").find { |row| row["uid"] == registry.fetch("current") }
  uid = active && active.dig("option", "rules")
  abort "Current subscription has no rules extension" unless uid
  rules = yaml_at(subscription_file(registry, uid, dir))
  providers = yaml_at(subscription_file(registry, "Merge", dir)).fetch("rule-providers", {})
  campus_script = File.read(subscription_file(registry, "Script", dir))
  unless campus_script == File.read(File.join(MAC, "Script.js"))
    abort "Global Script.js changed. Review the local diff and update macos/Script.js before exporting."
  end
  [rules, providers]
end

def select_providers(rules, available)
  unless rules.is_a?(Hash) && rules["prepend"].is_a?(Array) &&
         Array(rules["append"]).empty? && Array(rules["delete"]).empty?
    abort "This exporter expects prepended rules. Review any append/delete entries before migration."
  end
  # The repository contains only locally defined inline domain lists.
  names = rules["prepend"].select { |rule| rule.start_with?("RULE-SET,") }.map { |rule| rule.split(",")[1] }.uniq
  names.each_with_object({}) do |name, selected|
    provider = available.fetch(name) { abort "Missing global provider #{name}" }
    unless provider["type"] == "inline" && provider["behavior"] == "domain" &&
           provider["payload"].is_a?(Array) && (provider.keys - %w[type behavior payload]).empty? &&
           provider["payload"].all? { |host| host.is_a?(String) && host.match?(/\A[+*a-z0-9_.-]+\z/i) }
      abort "Review #{name} manually. Only inline domain providers can be exported."
    end
    selected[name] = provider
  end
end

def windows_rules(rule)
  kind, pattern, target = rule.split(",", 3)
  if kind == "PROCESS-NAME"
    filename = pattern.match?(/\.exe\z/i) ? pattern : "#{pattern}.exe"
    return ["PROCESS-NAME,#{filename},#{target}"]
  end
  return [rule] unless kind == "PROCESS-PATH-REGEX"

  # Recognize the observed macOS app-bundle patterns; constrain generic Windows
  # helper executables to the app's install directory.
  if (match = %r{\A/\(([\w |.-]+)\)\\\.app/Contents/\z}.match(pattern))
    names = match[1].split("|")
    choices = names.map { |name| Regexp.escape(name) }.join("|")
    result = names.map { |name| "PROCESS-NAME,#{name}.exe,#{target}" }
    sep = '[\\\\/]'
    install = "(?i)#{sep}(?:Programs|Program Files(?: \\(x86\\))?)#{sep}(?:#{choices})#{sep}.*\\.exe$"
    result << "PROCESS-PATH-REGEX,#{install},#{target}"
    store = names & %w[Codex ChatGPT]
    unless store.empty?
      packages = store.join("|")
      path = "(?i)#{sep}WindowsApps#{sep}OpenAI\\.(?:#{packages})(?:-Desktop)?_[^\\\\/]+#{sep}.*\\.exe$"
      result << "PROCESS-PATH-REGEX,#{path},#{target}"
    end
    return result
  end

  if pattern == '/(\.gemini/antigravity/bin/agentapi|Library/Application Support/Antigravity/bin/agy-node)$'
    path = '(?i)[\\\\/](?:\.gemini[\\\\/]antigravity[\\\\/]bin[\\\\/]agentapi|Antigravity[\\\\/]bin[\\\\/]agy-node)\.exe$'
    return ["PROCESS-PATH-REGEX,#{path},#{target}"]
  end
  if pattern.include?(".app/") || pattern.include?("Library/Application Support/")
    abort "Add a Windows equivalent in tools/sync.rb for: #{rule}"
  end
  [rule]
end

def write_changed(path, content)
  return if File.exist?(path) && File.read(path) == content
  Tempfile.create([".export-", ".tmp"], File.dirname(path)) do |file|
    file.write(content)
    file.flush
    File.chmod(0644, file.path)
    File.rename(file.path, path)
  end
  puts "Updated #{path.delete_prefix(ROOT + "/")}"
end

mode = ARGV.empty? ? "export" : ARGV.fetch(0)
abort "Usage: ruby tools/sync.rb [export|build]" unless %w[export build].include?(mode) && ARGV.length <= 1
rule_file = File.join(MAC, "subscription-rules.yaml")
provider_file = File.join(MAC, "rule-providers.yaml")
rules, available = if mode == "export"
                     read_mac
                   else
                     [yaml_at(rule_file), yaml_at(provider_file).fetch("rule-providers")]
                   end
providers = select_providers(rules, available)
adapted = rules.fetch("prepend").flat_map { |rule| windows_rules(rule) }.uniq
campus = File.read(File.join(MAC, "Script.js"))
abort "Expected the Verge main(config) entry point in macos/Script.js" unless campus.match?(/function main\(\s*config\s*\)/)
campus = campus.sub(/function main\(\s*config\s*\)/, "function applyMacDnsPolicy(config)")
template = File.read(File.join(__dir__, "windows.js.erb"))
output = ERB.new(template).result(binding)
write_changed(provider_file, YAML.dump({ "rule-providers" => providers }))
write_changed(rule_file, YAML.dump(rules))
write_changed(File.join(ROOT, "windows", "clash-rules.js"), output)
