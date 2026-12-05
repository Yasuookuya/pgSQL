# Unified pgsql + valkey — KiKAIWorks

Server : kkwsserver001 (192.168.254.200) — rootful docker, stack ~/Desktop/pgSQL
Connector: kkws-tunnel (host network) = tunnel d85fe3a8-47dd-4710-bf15-3ec32652ba43
   Token lives in ~/Desktop/pgSQL/.env. Do NOT start the `cloudflared` service in
   that compose file — it is a SECOND connector for the same tunnel, on a bridge
   network, and it breaks routing for every 001 hostname.

Reachability
   on-LAN (kkwsserver002, other LAN hosts) -> dial 192.168.254.200 directly
   from anywhere else                     -> cloudflared access tcp + service token (below)

Endpoints
   pgsql   192.168.254.200:5433   container `pgsql`   image pgvector/pgvector:pg16
           sql.kikaiworks.com     Cloudflare TCP route -> localhost:5433
   valkey  192.168.254.200:6379   container `kikaiworks_valkey`
           valkey.kikaiworks.com  Cloudflare TCP route -> localhost:6379
           (HTTP requests to these two hostnames return 403 by design — they are TCP routes)

=====================================================================
CREDENTIALS
=====================================================================

POSTGRESQL
  host      192.168.254.200      (off-LAN: sql.kikaiworks.com through a listener)
  port      5433
  user      kikaiworks_admin     (superuser)
  password  WgR-yJ-J_88kBPQjgNqsbqDdcygNRgWr

  databases hosted here:
    kikaiworks  - original shared DB (n8n sandbox / general use)
    wiki        - Wiki.js         migrated 2026-10-13 from kkwsserver002
    mattermost  - Mattermost      migrated 2026-10-13 from kkwsserver002
    superset    - Apache Superset migrated 2026-10-13 from kkwsserver002
    affine      - AFFiNE          migrated 2026-10-13 from kkwsserver002 (pgvector enabled)
    kimai, KKWS - pre-existing

  connection strings in use by the migrated apps (kkwsserver002):
    wiki        host=192.168.254.200 port=5433 db=wiki        user=kikaiworks_admin
    mattermost  postgres://kikaiworks_admin:<pw>@192.168.254.200:5433/mattermost?sslmode=disable
    superset    postgresql+psycopg2://kikaiworks_admin:<pw>@192.168.254.200:5433/superset
    affine      postgresql://kikaiworks_admin:<pw>@192.168.254.200:5433/affine

VALKEY (redis-compatible)
  host      192.168.254.200      (off-LAN: valkey.kikaiworks.com through a listener)
  port      6379
  password  I6KZz291eaix7pzS8u6d78pw62S5ecOv
  superset celery uses db 0:  redis://:I6KZz291eaix7pzS8u6d78pw62S5ecOv@192.168.254.200:6379/0

CLOUDFLARE ACCESS SERVICE TOKEN  (name: kkws-db-clients — needed by off-LAN clients)
  client id      dcebc98271fc677c3cea42ad6badf749.access
  client secret  cfast_JT5hWXXPUjxHEBLeqsZWs5t7cKoXi7jyT7B11qA67ad46d7c
  Requires the "Database" Access application to have a Service Auth policy attached.

=================================================
OPTION 1 (recommended) — TCP public hostname + cloudflared access
=====================================================================

--- 1. Dashboard: switch the hostnames to TCP ---

https://one.dash.cloudflare.com  ->  Networks  ->  Tunnels
  -> click tunnel  d85fe3a8-47dd-4710-bf15-3ec32652ba43
  -> tab "Public Hostname"

  If `sql.kikaiworks.com` already exists (currently Type = HTTP):
     Edit -> Type: TCP -> URL: localhost:5433 -> Save
  If it does not exist:
     Add a public hostname
       Subdomain: sql        Domain: kikaiworks.com     Path: (empty)
       Type: TCP             URL: localhost:5433
     Save

  Same for valkey:
     Subdomain: valkey     Domain: kikaiworks.com     Path: (empty)
     Type: TCP             URL: localhost:6379
     Save

  `localhost` is correct because kkws-tunnel runs with --network host, so
  localhost = the host where the containers publish their ports.

  (Do NOT start `kikaiworks_cloudflared_valkey` — its token points at a
   deleted tunnel and a second connector breaks routing.)

--- 2. Security: lock it to your own devices (do this, otherwise anyone
       who guesses the hostname can reach the DB ports) ---

  Zero Trust -> Access -> Service Auth -> Create Service Token
     name: kkws-db-clients     -> copy Client ID + Client Secret

  Zero Trust -> Access -> Applications -> Add an application -> Self-hosted
     Application name: kkws-db
     Public hostname: sql.kikaiworks.com     (+ add valkey.kikaiworks.com)
     Policy: Action = Service Auth ; Include = Service Token = kkws-db-clients
     Save

--- 3. Each client machine (Windows / Linux / macOS) ---

  Install cloudflared:
    Windows : winget install --id Cloudflare.cloudflared
    Debian  : curl -L -o /tmp/cf.deb https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb && sudo dpkg -i /tmp/cf.deb
    macOS   : brew install cloudflared

  Open the tunnels locally (one process per hostname, keep them running):

    cloudflared access tcp --hostname sql.kikaiworks.com \
      --url 127.0.0.1:5433 \
      --service-token-id <CLIENT_ID> --service-token-secret <CLIENT_SECRET>

    cloudflared access tcp --hostname valkey.kikaiworks.com \
      --url 127.0.0.1:6379 \
      --service-token-id <CLIENT_ID> --service-token-secret <CLIENT_SECRET>

  Then point your clients at 127.0.0.1:
    psql   "host=127.0.0.1 port=5433 user=kikaiworks_admin dbname=kikaiworks"
    pgAdmin: 127.0.0.1 : 5433
    redis-cli -h 127.0.0.1 -p 6379 -a '<valkey password>' PING

  Keep it alive on Linux (systemd):
    /etc/systemd/system/cf-pgsql.service
      [Unit]
      Description=cloudflared access tcp -> sql.kikaiworks.com
      After=network-online.target
      [Service]
      ExecStart=/usr/local/bin/cloudflared access tcp --hostname sql.kikaiworks.com --url 127.0.0.1:5433 --service-token-id ID --service-token-secret SECRET
      Restart=always
      RestartSec=5
      [Install]
      WantedBy=multi-user.target
    (duplicate as cf-valkey.service with --url 127.0.0.1:6379)
    systemctl daemon-reload && systemctl enable --now cf-pgsql cf-valkey

  Keep it alive on Windows: wrap the same command in a Scheduled Task
  ("At log on", restart on failure) or with NSSM:
    nssm install cf-pgsql "C:\Program Files (x86)\cloudflared\cloudflared.exe" access tcp --hostname sql.kikaiworks.com --url 127.0.0.1:5433 --service-token-id ID --service-token-secret SECRET

=====================================================================
OPTION 2 — WARP private network (no per-client command, needs LAN bind)
=====================================================================

  Clients join your Zero Trust org with WARP and dial the server's LAN IP
  directly. Simpler for users, but needs postgres listening on the LAN IP.

  --- 1. Bind postgres on the LAN interface ---
    edit ~/Desktop/pgSQL/docker-compose.yml :
      ports:
        - "5433:5432"          # was 127.0.0.1:5433:5432
    then:  cd ~/Desktop/pgSQL && docker compose up -d postgres
    (valkey already publishes 0.0.0.0:6379 — nothing to change)

  --- 2. Route the host through the tunnel ---
    Zero Trust -> Networks -> Routes -> Add route
      Tunnel: d85fe3a8-47dd-4710-bf15-3ec32652ba43
      Network: 192.168.254.200/32
      (optionally also 192.168.254.0/24 if you want the whole LAN)
    Save

  --- 3. Clients ---
    Install Cloudflare WARP, log in to the Zero Trust org, enable.
    Then connect straight to:
      psql "host=192.168.254.200 port=5433 user=kikaiworks_admin dbname=kikaiworks"
      redis-cli -h 192.168.254.200 -p 6379 -a '<valkey password>'

=====================================================================
VERIFY
=====================================================================
  # from a client, with the access listener running (Option 1)
  psql "host=127.0.0.1 port=5433 user=kikaiworks_admin dbname=kikaiworks" -c "select version();"
  redis-cli -h 127.0.0.1 -p 6379 -a '<pass>' PING     # -> PONG

  # server side sanity
  ssh kkwsserver001 'docker exec pgsql pg_isready -U kikaiworks_admin -d kikaiworks'
  ssh kkwsserver001 'docker exec kikaiworks_valkey valkey-cli -a "<pass>" ping'
  ssh kkwsserver001 'docker logs kkws-tunnel | tail -5'   # look for the new TCP ingress

=====================================================================
GOTCHAS
=====================================================================
- One public hostname = one type. An existing HTTP entry for sql/valkey must be
  edited to TCP, not added a second time.
- A TCP hostname still shows a CNAME to <tunnel-id>.cfargotunnel.com in DNS;
  do not delete it.
- Without an Access policy, the only protection on 6379/5433 is the password.
  Put the Service Auth policy in place.
- Never run a second connector for the same tunnel from a bridge network —
  only kkws-tunnel.

=====================================================================
CONSOLIDATION 2026-10-13 (what changed)
=====================================================================
Migrated into the unified pgsql above and REMOVED from kkwsserver002:
  wiki_postgres, superset_postgres, superset_redis,
  affine_postgres, affine_redis, mattermost_db
Also removed: the second cloudflared connector that was mis-routing 002 hostnames.

Verified after migration (user tables / rows, source -> target):
  wiki 32/149 -> 32/149 | mattermost 97/12358 -> 97/12359
  superset 54/32345 -> 54/32345 | affine 91/6055 -> 91/6055
All four apps answer on their local ports and on their public hostnames.

Safety net kept on kkwsserver002:
  dumps      ~/migration/{wiki,mattermost,superset,affine}.dump
  volumes    kikaiworks_wiki_postgres_data, apachesuperset_superset_db,
             apachesuperset_superset_redis, affine_affine_pgdata,
             kikaiworks-mattermost_mm-db  (containers gone, data still on disk)

n8n has NO database of its own (SQLite in volume kikaiworks_n8n_data); the sandbox
and runner reach the unified DBs over the LAN: nc 192.168.254.200 5433|6379 -> OK.

Client-side access listeners (this Windows box + kkwsserver002):
  see README-CLIENTS-SETUP.md
