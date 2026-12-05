# cloudflared client-side access listeners (Step 3) — DONE

Tunnel: d85fe3a8-47dd-4710-bf15-3ec32652ba43 (kkws-tunnel, kkwsserver001)
Access app: "Database" (sql.kikaiworks.com + valkey.kikaiworks.com)
Service token: kkws-db-clients  (stored in each client's protected env file)

Both clients now expose the DBs at 127.0.0.1 on their own machine:
  postgres -> 127.0.0.1:5433   (user kikaiworks_admin / db kikaiworks)
  valkey   -> 127.0.0.1:6379   (AUTH required)

These are CLIENT-SIDE listeners only. They do not register a tunnel connector.

--------------------------------------------------------------------------------
CLIENT 1 — this Windows box (KIKAIWORKS\Suryan Consulting)
--------------------------------------------------------------------------------
cloudflared : already installed, v2026.9.1
              "C:\Program Files (x86)\cloudflared\cloudflared.exe"
installer   : none needed. winget is not present on this box.
service mgr : Windows Scheduled Tasks (NSSM IS installed but creating a service
              requires elevation and this session is un-elevated).

Files (ACL on cf-token.cmd restricted to the owner, inheritance removed):
  %LOCALAPPDATA%\cf-access\cf-token.cmd    <- service token (PROTECTED)
  %LOCALAPPDATA%\cf-access\cf-pgsql.cmd    <- supervisor loop + access tcp 5433
  %LOCALAPPDATA%\cf-access\cf-valkey.cmd   <- supervisor loop + access tcp 6379

Tasks (run as the logged-on user, RunLevel Limited, no elevation needed):
  cf-pgsql , cf-valkey
    trigger      : AtLogOn (MSFT_TaskLogonTrigger)
    settings     : RestartOnFailure interval PT1M, count 999; ExecutionTimeLimit
                   unlimited; hidden; MultipleInstances=IgnoreNew
    supervisor   : wrapper loops forever (cloudflared -> ping ~5s -> restart), so a
                   dead listener comes back in ~6s regardless of Task Scheduler.
                   Verified by killing the listener twice: recovered twice in ~6s.

Commands:
  schtasks /query /tn cf-pgsql /v /fo LIST
  powershell -NoProfile -Command "Start-ScheduledTask -TaskName cf-pgsql"
  powershell -NoProfile -Command "Stop-ScheduledTask  -TaskName cf-pgsql"
  netstat -ano | findstr "5433 6379"

NOTE: logon-triggered, so it starts when you log in. To run with no user logged
in, convert to NSSM services from an ELEVATED prompt:
  nssm install cf-pgsql  "C:\Program Files (x86)\cloudflared\cloudflared.exe" ^
     access tcp --hostname sql.kikaiworks.com --url 127.0.0.1:5433 ^
     --service-token-id <ID> --service-token-secret <SECRET>
  (NSSM stores args in the registry, so the secret leaves the .cmd file.)

Replaced: a stale manual listener (PID 35220, `access tcp` with NO service token,
log C:\Users\Suryan Consulting\pg_tunnel.log) which no longer worked.

Left alone: a pre-existing Windows SERVICE named "Cloudflared"
  binPath = cloudflared.exe tunnel run --token-file C:\ProgramData\cloudflared\token
  -> this is a TUNNEL CONNECTOR on this machine, not part of this setup.
     Ask the user what it is for; do not delete without asking.

--------------------------------------------------------------------------------
CLIENT 2 — kkwsserver002 (Linux Mint 22.3, amd64, systemd 255)
--------------------------------------------------------------------------------
cloudflared : NOT installed -> installed v2026.10.0 as the static binary at
              ~/.local/bin/cloudflared   (no root: no passwordless sudo, so
              no apt/.deb, no /usr/local/bin, no system units)
installer   : curl -fsSL -o ~/.local/bin/cloudflared \
                https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64
service mgr : systemd USER units (linger=yes already set -> start at boot)

Files:
  ~/.config/cf-db-access/env              (chmod 600) CF_ACCESS_CLIENT_ID/SECRET
  ~/.config/systemd/user/cf-pgsql.service
  ~/.config/systemd/user/cf-valkey.service

Units: Restart=always, RestartSec=5, StartLimitIntervalSec=0,
       WantedBy=default.target, EnvironmentFile=%h/.config/cf-db-access/env.
       network-online.target does NOT exist in user scope, so there is no
       ordering dependency — cloudflared retries and Restart=always covers it.

Commands:
  systemctl --user status cf-pgsql cf-valkey
  systemctl --user restart cf-pgsql
  journalctl --user -u cf-pgsql -n 20
  ss -ltn | grep -E '5433|6379'

--------------------------------------------------------------------------------
VERIFY (end-to-end, both clients, verified working)
--------------------------------------------------------------------------------
  psql "host=127.0.0.1 port=5433 user=kikaiworks_admin dbname=kikaiworks" \
       -c "select version();"
      -> PostgreSQL 16.15 (Debian 16.15-1.pgdg12+2) on x86_64-pc-linux-gnu
  redis-cli -h 127.0.0.1 -p 6379 -a '<valkey pass>' PING     -> PONG

  Raw results (2026-10-13), identical from BOTH clients:
    valkey  : AUTH +OK | PING +PONG | DBSIZE 5 | valkey_version 8.1.10
    postgres: 16.15 | user/db kikaiworks_admin/kikaiworks | 209 tables

  (No pip on either box, so the check ran through `uv run --with pg8000`.
   002 needed: curl -LsSf https://astral.sh/uv/install.sh | sh)

--------------------------------------------------------------------------------
NOT DONE / NOTES
--------------------------------------------------------------------------------
- kkwsserver001 was NOT configured as a client (it reaches the DBs natively).
- Access policy: the Service Auth policy on the "Database" app IS working —
  proven by the successful token-authenticated connections above (a missing
  policy would have failed the websocket handshake).
- Don't run a second connector for tunnel d85fe3a8/d0b3e44b anywhere.
