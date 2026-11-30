# ShellGuard — Testing Guide (Kali Linux VM)

Four levels, from "safest and fastest" to "most realistic". Do them in
order. Everything in Levels 1–3 is **DRY-RUN safe**: nothing touches
your firewall and no `sudo` is needed.

> Wherever you see an *expected output*, that is what the code printed
> when it was tested. If yours differs, see Troubleshooting at the end.

---

## 0. One-time setup on Kali

```bash
unzip ShellGuard_Starter_Code.zip && cd ShellGuard
chmod +x sentinel.sh simulate_attack.sh reset.sh unblock-cron.sh \
         vault/*.sh vault/modules/*.sh extras/*.sh tests/run_tests.sh
```
Kali's terminal uses zsh, but every script starts with `#!/bin/bash`,
so just run them as `./script.sh`.

---

## Level 1 — Automatic test suite (30 seconds)

```bash
./tests/run_tests.sh
```
It feeds known test data into each script and checks for the known
correct result. It runs in a temporary copy, so your own data is safe.

**Expected last lines:**
```
==============================================
 RESULT: 39 passed, 0 failed
==============================================
```
Sections: 1 Parser · 2 Tracker · 3 Sentinel end-to-end · 4 Unblock ·
5 Vault + tamper detection · 6 Password tester · 7 ACL auditor ·
8 Port scanner. **Run this before every demo** and after any code change.

---

## Level 2 — Test data replay (one scenario at a time)

`--replay FILE` makes Sentinel read a log file once and exit, so results
are the same every time. Run `./reset.sh` between runs (otherwise an IP
already blocked stays blocked).

| Test file | What it contains | Command | Expected result |
|---|---|---|---|
| `normal_activity.log` | Only successful logins / cron | `./sentinel.sh --replay tests/data/normal_activity.log` | No `[WATCH]` lines, no block |
| `below_threshold.log` | 4 failures from 10.0.0.20 | `... below_threshold.log` | Counts reach `4/5`, **no block** |
| `single_attacker.log` | 8 failures from 10.0.0.99 | `... single_attacker.log` | `[BLOCKED] 10.0.0.99` at the 5th failure, then Vault runs |
| `invalid_user.log` | 6 "Invalid user" lines, 172.16.0.5 | `... invalid_user.log` | `[BLOCKED] 172.16.0.5` |
| `sshd_session_format.log` | Newer OpenSSH process name (`sshd-session`) | `... sshd_session_format.log` | `[BLOCKED] 10.9.9.9` |
| `whitelisted.log` | 10 failures from 127.0.0.1 | `... whitelisted.log` | `[SKIP] 127.0.0.1 is on the whitelist` |
| `multi_attacker.log` | 3 IPs mixed: .60 (7), .50 (6), .70 (2) | `... multi_attacker.log` | .60 and .50 blocked, **.70 not** |

Example — `below_threshold.log`:
```
[WATCH] 10.0.0.20 -> 1/5 failures in the last 60s
[WATCH] 10.0.0.20 -> 2/5 failures in the last 60s
[WATCH] 10.0.0.20 -> 3/5 failures in the last 60s
[WATCH] 10.0.0.20 -> 4/5 failures in the last 60s
```
(no block: 4 is under the threshold of 5)

Example — `multi_attacker.log` (excerpt):
```
[WATCH] 10.0.0.60 -> 5/5 failures in the last 60s
[DRY-RUN] Would run firewall command to block: 10.0.0.60
[BLOCKED] 10.0.0.60 — 5 failed SSH logins in 60s
[WATCH] 10.0.0.50 -> 5/5 failures in the last 60s
[DRY-RUN] Would run firewall command to block: 10.0.0.50
[BLOCKED] 10.0.0.50 — 5 failed SSH logins in 60s
```
10.0.0.70 only ever reaches `2/5`.

**Make your own test data:** copy any file in `tests/data/` and edit it.
Each line only needs the words `sshd`, `Failed password` (or
`Invalid user`) and `from <IP>`. Change the number of lines to move above
or below the threshold of 5.

**Try changing settings:** edit `MAX_FAILS` in `config/thresholds.conf`
(for example to 3), re-run `below_threshold.log`, and it now blocks.

---

## Level 3 — Live demo, two terminals (use this for your viva)

```bash
./reset.sh                              # start clean

# Terminal 1
./sentinel.sh --source sample           # leave running

# Terminal 2
./simulate_attack.sh 10.0.0.99          # fires 8 fake failures, 1 per second
```
**Terminal 1 should show, one line per second:**
```
[WATCH] 10.0.0.99 -> 1/5 failures in the last 60s
 ...
[WATCH] 10.0.0.99 -> 5/5 failures in the last 60s
[DRY-RUN] Would run firewall command to block: 10.0.0.99
[BLOCKED] 10.0.0.99 — 5 failed SSH logins in 60s
[Vault] Starting snapshot: auto-block-10.0.0.99 -> .../vault/output/...
[Vault]   running module: 01_system_info
 ... (6 modules)
[Vault] Snapshot complete: .../report.txt
```
Then show the evidence:
```bash
cat vault/output/auto-block-10.0.0.99_*/report.txt | less
cat data/blocklist.log        # 1699...,10.0.0.99,ACTIVE,5 failed SSH logins in 60s
```

### The tamper-detection demo (examiners like this one)
```bash
cd vault/output/auto-block-10.0.0.99_*
sha256sum -c manifest.txt                 # every file: OK
echo hacked >> 02_processes.txt           # "attacker" edits the evidence
sha256sum -c manifest.txt                 # 02_processes.txt: FAILED
```

### Ban expiry demo
```bash
# make the ban look 2 hours old, then run the unblock job
sed -i 's/^[0-9]*,/1,/' data/blocklist.log
./unblock-cron.sh                         # [DRY-RUN] Would unblock ... [UNBLOCKED] 10.0.0.99
cat data/blocklist.log                    # status now EXPIRED
```

---

## Level 4 — Real Kali system (optional, more impressive)

This reads Kali's **real** SSH logs. Do this in the VM only, ideally after
taking a VM snapshot.

**4a. Set up logging and SSH**
```bash
sudo apt install rsyslog -y
sudo systemctl enable --now rsyslog
sudo systemctl enable --now ssh
```
(Kali often has no `/var/log/auth.log` until rsyslog is installed. Even
without it, Sentinel's `auto` mode reads the systemd journal instead, as
long as you run it with `sudo`.)

**4b. Real-log test through the system logger (DRY-RUN, safe)**
```bash
sudo ./reset.sh
# Terminal 1
sudo ./sentinel.sh                      # auto mode -> auth.log or journal
# Terminal 2
./simulate_attack.sh --system 10.0.0.99
```
Expected: the same `[WATCH] ... [BLOCKED]` sequence, and Terminal 1's
header says `Watching : /var/log/auth.log` or `systemd journal`.
Run `sudo ./reset.sh` afterwards: files created under sudo belong to root.

**4c. A genuine SSH failure**
`127.0.0.1` is on the whitelist, so SSH to yourself is skipped. For a
real test, remove that line from `config/whitelist.conf` (safe in DRY-RUN),
then:
```bash
for i in 1 2 3 4 5 6; do ssh wronguser@localhost; done   # type a wrong password each time
```
Better: attack from a second VM on the same network. Add your own
machine's IP to the whitelist before using `--live`.

**4d. Really block (`--live`) — only in a disposable VM**
```bash
sudo ./sentinel.sh --live
# after a block:
sudo iptables -L INPUT -n | grep 10.0.0.99     # shows a DROP rule
# remove it again:
sudo iptables -D INPUT -s 10.0.0.99 -j DROP
```

---

## Testing the three extra modules

**Password tester** — `./extras/password_tester.sh`, type each at the prompt:

| You type | Expected verdict |
|---|---|
| `abc` | Score 1 / 6 — WEAK |
| `Passw0rd` | Score 4 / 6 — MODERATE (no special character) |
| `Str0ng!Pass2026` | Score 6 / 6 — STRONG |

**Port scanner** — on a fresh Kali almost nothing is listening, so create
something to find:
```bash
./extras/port_scanner.sh                       # "No listening ports" or only approved ports
sudo systemctl start ssh                        # port 22 -> [OK] (approved)
python3 -m http.server 4444 &                   # rogue listener
./extras/port_scanner.sh                        # [HIDDEN]  Port 4444 ...
kill %1                                         # stop the rogue listener
```

**Permissions / ACL auditor**
```bash
mkdir /tmp/acltest && touch /tmp/acltest/risky.txt /tmp/acltest/safe.txt
chmod 666 /tmp/acltest/risky.txt ; chmod 644 /tmp/acltest/safe.txt
./extras/acl_audit.sh /tmp/acltest              # flags risky.txt only
chmod o-w /tmp/acltest/risky.txt                # apply the suggested fix
./extras/acl_audit.sh /tmp/acltest              # "None found. Good."
```
(`setfacl`/`getfacl` need `sudo apt install acl` if missing.)

---

## Known simplifications (say these before the examiner does)

1. **Time is measured when the log line arrives, not from the timestamp
   written inside it.** This is perfect for live monitoring. It is also
   why replaying a whole file counts all failures as "within 60 seconds".
2. **IPv4 only.** IPv6 attackers are not parsed.
3. **Per-IP counting:** a distributed attack from many IPs is not caught.
4. **Detection reads logs that sshd writes**, so it cannot see attacks on
   services that don't log there.
5. `--live` mode changes the firewall; iptables rules are lost on reboot
   unless saved.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `Permission denied` running a script | `chmod +x` it (see setup) |
| `cannot read /var/log/auth.log` with `--source file` | Install rsyslog (4a) and use `sudo`, or use `--source journal`/`auto` |
| `no journal access` | Run with `sudo`, or `sudo usermod -aG adm $USER` and log in again |
| Nothing is blocked in a demo | Run `./reset.sh` (the IP may already be blocked), and use `--source sample` with `simulate_attack.sh` (without `--system`) |
| Nothing happens with `simulate_attack.sh --system` | Sentinel must be running in `auto`/`journal`/`file` mode with `sudo`, not `--source sample` |
| `[SKIP] ... whitelist` | That IP is in `config/whitelist.conf` |
| `Permission denied` writing `data/...` after using sudo | Files are owned by root: `sudo ./reset.sh` |
| Tests fail after you edit code | Read the `[FAIL]` line: it names the exact behaviour that broke |
