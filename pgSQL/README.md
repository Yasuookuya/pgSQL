# 🐘 PostgreSQL + Cloudflare Tunnel Deployment

Deploy PostgreSQL securely exposed via Cloudflare Tunnel at `sql.kikaiworks.com`.

## 📋 Prerequisites

- [Docker](https://docs.docker.com/get-docker/) and [Docker Compose](https://docs.docker.com/compose/install/)
- A domain managed on **Cloudflare** (e.g., `kikaiworks.com`)
- [Cloudflare Zero Trust](https://one.dash.cloudflare.com/) account (free tier works)

## 🚀 Step-by-Step Guide

### 1️⃣ Create a Cloudflare Tunnel

1. Go to **Cloudflare Zero Trust Dashboard** → [https://one.dash.cloudflare.com](https://one.dash.cloudflare.com)
2. Navigate to **Networks** → **Tunnels**
3. Click **Create a tunnel**
4. Select **Cloudflared** as the connector type
5. Name your tunnel (e.g., `pgsql-tunnel`) → Click **Save**
6. On the next screen, you'll see a **token** (a long string starting with `eyJ...`). **Copy that token** — you'll need it below.
7. **Save the tunnel** (you can add public hostname later). The tunnel must exist first so we can reference its name.

### 2️⃣ Configure the Deployment

1. Navigate to the `cloudflared` directory:
   ```bash
   cd cloudflared
   ```

2. Copy the environment template and edit it:
   ```bash
   cp .env.example .env
   ```

3. Edit `.env` with your credentials:
   ```ini
   # PostgreSQL Configuration
   POSTGRES_USER=postgres
   POSTGRES_PASSWORD=<your_strong_password>
   POSTGRES_DB=postgres

   # Cloudflare Tunnel Token (from step 1)
   TUNNEL_TOKEN=<paste_your_token_here>
   ```

### 3️⃣ Start PostgreSQL First

```bash
docker compose up -d postgres
```

This starts PostgreSQL so it's ready before we configure the tunnel. Check it's healthy:
```bash
docker compose ps
```

### 4️⃣ Configure Public Hostname (Cloudflare Tunnel)

Once PostgreSQL is running, go back to your tunnel in **Cloudflare Zero Trust Dashboard** → **Networks** → **Tunnels**, click **Configure** (or **Edit**) on your tunnel, then under **Public Hostname**:

1. Click **Add a public hostname**
   - **Subdomain**: `sql`
   - **Domain**: `kikaiworks.com`
   - **Type**: `TCP`
   - **Service**: `tcp://postgres:5432`
     *(Note: `postgres` is the Docker internal hostname — NOT `localhost`, because cloudflared connects over the Docker network)*

2. Click **Save**

> ⚠️ **Important**: The service must be `tcp://postgres:5432` (Docker service name), not `localhost`. The cloudflared container and postgres container are on the same Docker network (`pgsql-net`) and communicate via DNS.

### 5️⃣ Start the Cloudflare Tunnel

```bash
docker compose up -d cloudflared
```

Or start everything together if you haven't already:
```bash
docker compose up -d
```

This starts:
- **PostgreSQL** (`pgsql`) — database server
- **Cloudflared** (`cloudflared-tunnel`) — secure tunnel to Cloudflare

### 6️⃣ Verify Everything is Running

```bash
# Check container status
docker compose ps

# View PostgreSQL logs
docker compose logs postgres

# View tunnel logs
docker compose logs cloudflared

# Test PostgreSQL locally
docker compose exec postgres psql -U postgres -c "SELECT version();"
```

### 7️⃣ Connect from Anywhere

Use any PostgreSQL-compatible client (psql, DBeaver, TablePlus, etc.):

```
Host: sql.kikaiworks.com
Port: 5432
User: postgres (or your configured user)
Password: <your_password>
Database: postgres (or your configured database)
SSL: required (Cloudflare enforces TLS)
```

**Example with psql:**
```bash
psql -h sql.kikaiworks.com -p 5432 -U postgres -d postgres -W
```

## 🔐 Security Notes

- **For local pgAdmin access**: PostgreSQL is exposed on `localhost:5433` (port 5432 was already in use on the host). Connect using `localhost`, port `5433`.
- **For remote access**: PostgreSQL is only accessible through the Cloudflare Tunnel at `sql.kikaiworks.com:5432` using `cloudflared access tcp --hostname sql.kikaiworks.com --url localhost:5432`.
- **No public IP exposure** — your server's IP remains hidden. The direct host port binds to `127.0.0.1` only.
- **Cloudflare enforces TLS/SSL** — all traffic is encrypted.
- **Use a strong password** for PostgreSQL (at least 16 chars, mixed case + numbers + symbols).
- **Cloudflare Zero Trust** can add additional access controls (e.g., require email authentication).
- For production, consider adding **Cloudflare Access policies** under Zero Trust → Access → Applications.

## 🛑 Stopping / Restarting

```bash
# Stop containers (data persists in Docker volume)
docker compose down

# Stop and delete data volume (⚠️ destroys all data!)
docker compose down -v

# Restart
docker compose restart

# Update images
docker compose pull
docker compose up -d
```

## 📂 File Structure

```
cloudflared/
├── docker-compose.yml     # Service definitions
├── .env.example           # Environment variable template
├── .env                   # Your actual credentials (git-ignored)
├── postgres-init/
│   └── 01-init.sql        # Initial SQL scripts (runs on first startup)
└── README.md              # This file
```

## 💾 Data Persistence

PostgreSQL stores data in a Docker volume named `pgdata`. It persists across container restarts and is only deleted if you run `docker compose down -v`.

## 🤔 Troubleshooting

| Issue | Solution |
|-------|----------|
| `psql: error: connection to server ... refused` | Ensure containers are running: `docker compose ps` |
| Tunnel shows "disconnected" | Check your TUNNEL_TOKEN in `.env` is correct and the tunnel exists in Cloudflare dashboard |
| `FATAL: password authentication failed` | Verify POSTGRES_PASSWORD in `.env` and ensure `.env` was loaded (re-run `docker compose up -d`) |
| Want to reset everything | `docker compose down -v && docker compose up -d` (⚠️ destroys data!) |