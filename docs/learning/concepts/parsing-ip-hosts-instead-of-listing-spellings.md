### Parsing a host instead of listing its spellings (loopback check)

| Field | Value |
|---|---|
| File | `lib/core/config/loopback_host.dart`, `lib/core/config/app_config.dart` |
| Class / method | `isLoopbackHost`, `AppConfig.validateSupabaseUrl` |
| Explanation | One machine has many valid names: `127.0.0.1`, `127.1`, `0x7f.0.0.1`, `2130706433`, `0.0.0.0`, `[::1]`, `[0:0:0:0:0:0:0:1]`, `[::ffff:127.0.0.1]` and `x.localhost`. A list of strings always misses one; parsing the address into numbers and comparing the numbers does not. |
| Why it is used here | A production build must never be built against a developer machine by mistake (QA133-04, RQA-A-06). |
| How it works in Porta | The function reads IPv4 the way `inet_aton` does (1 to 4 parts; decimal, octal or hex) and IPv6 into eight 16-bit groups, then checks `127.0.0.0/8`, `0.0.0.0/8`, `::1`, `::` and the IPv4-mapped forms. |
| Possible exam question | Why is `https://2130706433` refused although it contains no dot? |
