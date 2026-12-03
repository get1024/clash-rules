// Use the current network's resolver for campus-only ShanghaiTech addresses.
function main(config) {
  if (config.dns && config.dns.enable) {
    const policy = config.dns["nameserver-policy"] || {};
    policy["+.shanghaitech.edu.cn"] = "system";
    config.dns["nameserver-policy"] = policy;
  }
  return config;
}
