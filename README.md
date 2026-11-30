# ShellGuard — Linux & Shell Programming Mini-Project (CSET-213)

An automated Linux intrusion detection, blocking, and forensic evidence
system — plus three standalone security utilities, all built entirely
from core Linux commands and shell scripting.

## Quick demo (safe, no sudo/root needed) — works on Kali

```bash
chmod +x sentinel.sh simulate_attack.sh reset.sh unblock-cron.sh \
         vault/*.sh vault/modules/*.sh extras/*.sh tests/run_tests.sh

./tests/run_tests.sh                       # 39 automatic checks, expect "0 failed"

# Terminal 1 — watch the demo log (DRY-RUN by default: no firewall changes)
./sentinel.sh --source sample
# Terminal 2 — fake a brute-force attack
./simulate_attack.sh 10.0.0.99
# Then read the evidence Vault collected:
cat vault/output/auto-block-10.0.0.99_*/report.txt
./reset.sh                                 # wipe runtime data between runs
```

Sentinel options: `--source auto|file|journal|sample`, `--replay FILE`
(read a test log once and exit), `--live` (really change the firewall).
On Kali, `auto` uses `/var/log/auth.log` if present, otherwise the systemd
journal (needs `sudo`), otherwise the sample log.

**See `TESTING.md` for the full test guide with expected outputs.**

Try the three standalone modules any time, independently:
```bash
./extras/password_tester.sh
./extras/port_scanner.sh
./extras/acl_audit.sh /etc
```

## Project structure

```
ShellGuard/
├── sentinel.sh              # Module 1: detect + block (main watcher)
├── simulate_attack.sh        # demo helper — fakes an attack for viva
├── reset.sh                  # wipes runtime data between demos
├── TESTING.md                # how to test + expected outputs
├── tests/                    # run_tests.sh + test log files (tests/data)
├── unblock-cron.sh           # lifts expired bans (register via cron)
├── lib/
│   ├── parser.sh              # extract attacker IP from a log line
│   ├── tracker.sh             # sliding-window failure counting
│   └── blocker.sh             # firewall block/unblock + triggers Vault
├── vault/                    # Module 2: forensic evidence capture
│   ├── snapshot.sh
│   ├── modules/               # one file per category of evidence
│   ├── hash_verify.sh         # SHA-256 chain-of-custody
│   └── report_generator.sh
├── extras/                   # Modules 3, 4, 5: standalone utilities
│   ├── password_tester.sh     # Module III syllabus: Password Tester
│   ├── port_scanner.sh        # Module III syllabus: Close Hidden Ports
│   └── acl_audit.sh           # Module I/III syllabus: Permissions & ACLs
├── config/
│   ├── thresholds.conf         # sensitivity + DRY_RUN safety switch
│   ├── whitelist.conf           # IPs never to block
│   └── known_ports.conf         # ports considered "approved"
└── data/                      # generated at runtime + bundled sample log
```

## Why DRY_RUN exists

Blocking real IPs needs `sudo` and a real firewall, which most college
lab machines won't let you touch (and you don't want to risk locking
yourself out mid-demo anyway). `config/thresholds.conf` has `DRY_RUN=1`
by default — detection, counting, and evidence capture all genuinely
run; only the final firewall command is replaced with a printed line
showing exactly what would have been executed. Set `DRY_RUN=0` only
inside a disposable test VM where you control the network.

See `ShellGuard_Master_Project_Document` (docx/pdf) for the full
theory, syllabus mapping, rubric mapping, limitations, and viva
question bank.
