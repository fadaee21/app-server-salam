# Full-Stack App Deployment Guide (React + Express + Prisma + MySQL on Docker)

This guide documents the complete process of setting up a fresh Ubuntu server, installing Docker, cloning a project from a self-hosted Gitea instance, and deploying a full-stack Docker Compose application (React/Vite + Nginx frontend, Node.js/Express/Prisma backend, MySQL database).

The guide is split into two parts:

- **Part 1** — The "normal" path, assuming unrestricted internet access.
- **Part 2** — The actual path required under Iranian internet restrictions (DNS blocks, Docker Hub blocks, npm registry blocks, Prisma binary host blocks), including all workarounds used.

---

## Part 1: Standard Setup (No Internet Restrictions)

If your server has unrestricted access to Docker Hub, npm, GitHub/Prisma CDNs, etc., the process is straightforward.

### 1. Update the system

```bash
apt update && apt upgrade -y
apt install -y curl wget git build-essential ca-certificates gnupg lsb-release
```

### 2. Install Docker

```bash
curl -fsSL https://get.docker.com -o get-docker.sh
sh get-docker.sh
systemctl enable docker
systemctl start docker
docker compose version
```

### 3. Set up SSH access to your Git server (Gitea or GitHub)

```bash
ssh-keygen -t ed25519 -C "server-key" -f ~/.ssh/id_ed25519 -N ""
cat ~/.ssh/id_ed25519.pub
```

Add the printed public key to your Git hosting provider (Gitea: Settings → SSH/GPG Keys → Add Key).

### 4. Clone the project

```bash
cd /opt
git clone git@<server-or-host>:<user>/<repo>.git
cd <repo>
```

### 5. Create the `.env` file

The `.env` file is gitignored and must be created manually. Example:

```
DB_PASSWORD=Str0ngP@ssw0rd123
DB_NAME=appdb
VITE_API_URL=http://<server-ip>:3001
```

Notes:
- Avoid `$` in `DB_PASSWORD` — Docker Compose treats `$` as variable interpolation.
- `VITE_API_URL` must point to wherever the frontend will reach the backend API.

### 6. Backend Dockerfile (standard version)

With unrestricted internet, Prisma can download its query/schema engine binaries automatically — no manual binary placement needed:

```dockerfile
FROM node:20
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
RUN npx prisma generate
RUN chmod +x start.sh
EXPOSE 3001
CMD ["./start.sh"]
```

### 7. Build and run

```bash
docker compose up -d --build
```

### 8. Verify

```bash
docker compose ps
docker compose logs -f
```

Access:
- Backend: `http://<server-ip>:3001/messages`
- Frontend: `http://<server-ip>`

---

## Part 2: Setup Under Iranian Internet Restrictions

Due to widespread DNS-level disruptions and blocks on Docker Hub, npm registry, and Prisma's binary CDN, the standard process above fails at multiple points. Below is the actual sequence of fixes applied, in order.

### Background: the problems encountered

1. DNS resolution itself was failing (`curl: (28) Resolving timed out`) — the server couldn't resolve **any** domain names, including Iranian mirrors.
2. `get.docker.com` (Docker's official install script) was unreachable.
3. `registry-1.docker.io` (Docker Hub) timed out when pulling images directly.
4. The default npm registry was unreliable for `npm install` inside Docker builds.
5. `binaries.prisma.sh` (Prisma's engine binary CDN) was completely blocked, causing `npx prisma generate` to fail during Docker build.

### Step 1: Fix DNS resolution

Symptom:
```
curl -m 5 -I http://mirror.arvancloud.ir/ubuntu/
curl: (28) Resolving timed out after 5001 milliseconds
```

This means the server's DNS resolver itself was broken/unreachable — not a problem with the specific mirror.

**Temporary fix** (test immediately):
```bash
echo "nameserver 185.208.181.130" > /etc/resolv.conf
echo "nameserver 194.225.152.10" >> /etc/resolv.conf
```

**Permanent fix** (so it survives reboots, since `systemd-resolved` manages `/etc/resolv.conf`):

```bash
nano /etc/systemd/resolved.conf
```

Set:
```ini
[Resolve]
DNS=185.208.181.130 194.225.152.10
```

Then:
```bash
systemctl restart systemd-resolved
ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
```

**Why this works:** `185.208.181.130` is Liara's DNS server, which can resolve domains (including Liara's own mirrors) even when upstream/international DNS is disrupted. The symlink step restores `/etc/resolv.conf` as a dynamic file managed by `systemd-resolved`, but now pointing at the working DNS servers configured in `resolved.conf` — so the fix persists across reboots/network changes.

### Step 2: Point apt at Liara's Ubuntu mirror

Once DNS worked, `apt update` against `archive.ubuntu.com` was still slow/unreliable internationally. Liara provides a local Ubuntu mirror.

Backup original sources:
```bash
cp /etc/apt/sources.list.d/ubuntu.sources /etc/apt/sources.list.d/ubuntu.sources.bak
```

Edit:
```bash
nano /etc/apt/sources.list.d/ubuntu.sources
```

Replace contents with:
```
Types: deb
URIs: http://linux-mirror.liara.ir/repository/ubuntu
Suites: noble noble-updates noble-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://linux-mirror.liara.ir/repository/ubuntu-security
Suites: noble-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
```

Then:
```bash
apt update && apt upgrade -y
apt install -y curl wget git build-essential ca-certificates gnupg lsb-release
```

### Step 3: Install Docker via apt (not get.docker.com)

`get.docker.com` was unreachable (curl hung indefinitely). Since apt now points to a working mirror, Docker is available directly from Ubuntu's repo:

```bash
apt install -y docker.io
systemctl enable docker
systemctl start docker
docker --version
docker compose version
```

If the compose plugin isn't included:
```bash
apt install -y docker-compose-v2
```

### Step 4: Configure a Docker Hub mirror

Symptom:
```
docker pull node:20
Error response from daemon: failed to resolve reference "docker.io/library/node:20":
failed to do request: Head "https://registry-1.docker.io/v2/library/node/manifests/20":
dial tcp ...: i/o timeout
```

Direct Docker Hub access was blocked. Configure a registry mirror:

```bash
nano /etc/docker/daemon.json
```

Contents:
```json
{
  "registry-mirrors": ["https://docker.arvancloud.ir"]
}
```

Restart Docker and test:
```bash
systemctl restart docker
docker pull node:20
```

This succeeded using ArvanCloud's Docker mirror. (Liara's `registry.liara.ir` mirror was tried in earlier attempts and timed out — Arvan's worked for this server.)

### Step 5: Set up Gitea (self-hosted Git server) for code transfer

Since GitHub access was also unreliable, code was hosted on a self-hosted Gitea instance running in Docker on the same server.

**5a. Transfer the Gitea image from local machine (where Docker Hub works) to the server:**

On local machine:
```bash
docker save -o gitea.tar gitea/gitea:latest
scp gitea.tar liara-server:/opt/docker-images/
```

On server:
```bash
cd /opt/docker-images
docker load -i gitea.tar
docker images   # verify gitea/gitea:latest is listed
```

**5b. Run Gitea:**

```bash
docker run -d \
  --name gitea \
  -p 3000:3000 \
  -p 2222:22 \
  -v /opt/gitea/data:/data \
  --restart unless-stopped \
  gitea/gitea:latest
```

- `-p 3000:3000` → web UI
- `-p 2222:22` → SSH for git operations (host port 2222 → container port 22, since the host's own SSH already uses port 22)
- `-v /opt/gitea/data:/data` → persistent storage

**5c. Complete the web setup** at `http://<server-ip>:3000`:
- Database type: SQLite3 (simplest, no extra DB needed)
- Server Domain: `<server-ip>`
- SSH Server Port: `22` (the container's internal port — external clients use 2222 via the port mapping)
- Set up an admin account

**5d. Generate an SSH key on the server** (so the server itself can clone/push via Gitea over SSH):

```bash
ssh-keygen -t ed25519 -C "server-key" -f ~/.ssh/id_ed25519 -N ""
cat ~/.ssh/id_ed25519.pub
```

Add this public key in Gitea: Settings → SSH/GPG Keys → Add Key.

Add Gitea's host key to known_hosts (since it's on a non-default port):
```bash
ssh-keyscan -p 2222 <server-ip> >> ~/.ssh/known_hosts
```

Test:
```bash
ssh -p 2222 -T git@<server-ip>
```

**5e. Clone the project:**

```bash
cd /opt
git clone ssh://git@<server-ip>:2222/<gitea-user>/<repo>.git
cd <repo>
```

### Step 6: Create `.env`

Same as Part 1, Step 5 — create manually since it's gitignored:

```bash
nano .env
```
```
DB_PASSWORD=Str0ngP@ssw0rd123
DB_NAME=appdb
VITE_API_URL=http://<server-ip>:3001
```

### Step 7: Fix npm registry for backend Dockerfile

The default npm registry was unreliable inside the Docker build. Switched to an Iranian npm mirror:

```dockerfile
RUN npm config set registry https://npm.iranserver.com/repository/npm/ && npm install
```

This made `npm install` succeed reliably during the build.

### Step 8: Work around blocked Prisma engine binaries

This was the final and trickiest blocker.

**Symptom:**
```
RUN npx prisma generate
Error: request to https://binaries.prisma.sh/all_commits/<hash>/debian-openssl-3.0.x/libquery_engine.so.node.sha256 failed
```

`binaries.prisma.sh` is completely blocked from the server, so Prisma cannot download its query engine / schema engine binaries during `npx prisma generate`.

**Solution: download the binaries on a machine where `binaries.prisma.sh` IS reachable (e.g. local Mac), then transfer them to the server and have the Dockerfile use the pre-downloaded binaries instead of letting Prisma fetch them.**

**8a. On local machine (Mac), download the exact engine binaries** matching the Prisma version (`5.22.0`) and the commit hash shown in the error (`605197351a3c8bdd595af2d2a9bc3025bca48ea2`), for the `debian-openssl-3.0.x` platform (matches the `node:20` Debian-based image):

```bash
curl -L -o libquery_engine.so.node.gz \
  https://binaries.prisma.sh/all_commits/605197351a3c8bdd595af2d2a9bc3025bca48ea2/debian-openssl-3.0.x/libquery_engine.so.node.gz
gunzip libquery_engine.so.node.gz

curl -L -o schema-engine.gz \
  https://binaries.prisma.sh/all_commits/605197351a3c8bdd595af2d2a9bc3025bca48ea2/debian-openssl-3.0.x/schema-engine.gz
gunzip schema-engine.gz
```

**8b. Transfer to server, into the backend folder:**

```bash
scp libquery_engine.so.node schema-engine liara-server:/opt/<repo>/backend/
```

**8c. Update `backend/Dockerfile`** to place these binaries where Prisma expects them, and point Prisma's environment variables at them so `npx prisma generate` uses the local files instead of downloading:

```dockerfile
FROM node:20
WORKDIR /app
COPY package*.json ./
RUN npm config set registry https://npm.iranserver.com/repository/npm/ && npm install
COPY . .

# Place pre-downloaded Prisma engine binaries (binaries.prisma.sh is blocked)
RUN mkdir -p /app/prisma-engines && \
    mv /app/libquery_engine.so.node /app/prisma-engines/ && \
    mv /app/schema-engine /app/prisma-engines/ && \
    chmod +x /app/prisma-engines/*

ENV PRISMA_QUERY_ENGINE_LIBRARY=/app/prisma-engines/libquery_engine.so.node
ENV PRISMA_SCHEMA_ENGINE_BINARY=/app/prisma-engines/schema-engine
ENV PRISMA_QUERY_ENGINE_BINARY=/app/prisma-engines/libquery_engine.so.node

# Generate Prisma client at build time, using local engines (no network needed)
RUN npx prisma generate

RUN chmod +x start.sh
EXPOSE 3001
CMD ["./start.sh"]
```

**Note:** these binary files were copied into `backend/` and committed to the repo so they're present on `COPY . .`. If you'd rather not commit large binaries, an alternative is to `scp` them directly into the build context on the server before each build and rely on `.dockerignore` rules carefully — but committing them is simpler for reproducibility.

### Step 9: Build and run

```bash
cd /opt/<repo>
docker compose up -d --build
```

### Step 10: Verify

```bash
docker compose ps
docker compose logs -f
```

Access:
- Backend: `http://<server-ip>:3001/messages`
- Frontend: `http://<server-ip>`

---

## Key Lessons / Reference Notes

- **DNS and registry/mirror configs are independent layers.** Even with apt pointed at a working mirror, Docker Hub pulls and npm installs each need their own mirror/registry configuration. And DNS itself sits below all of them — if DNS is broken, nothing else works regardless of mirror config.
- **`docker-compose` (hyphenated) vs `docker compose` (plugin)**: Docker Desktop v2+ and modern Docker Engine use the `docker compose` subcommand. The standalone `docker-compose` binary is deprecated.
- **Silent failures mask root causes**: an `npm install` that silently produces an empty `node_modules` can cause confusing downstream errors (e.g. Prisma failing) that look unrelated to the real (network/registry) cause. Always verify each layer (`npm install`, `npx prisma generate`) independently when debugging Docker build failures.
- **Prisma engine binaries are version- and commit-specific.** The exact URL depends on the Prisma version (`5.22.0` here) and an internal engine commit hash, which appears in the error message when the download fails — use that hash to construct the correct download URL.
- **`/etc/resolv.conf` managed by systemd-resolved**: directly overwriting this file works temporarily but gets reset. Configure `/etc/systemd/resolved.conf` instead, then restore the symlink.
- **SSH host key changes after server rebuilds**: expected when an old server is destroyed and a new one created with the same IP. Remove the stale entry with `ssh-keygen -R` and re-accept the new key.
- **Mirrors used successfully in this setup:**
  - DNS: `185.208.181.130` (Liara), `194.225.152.10`
  - Ubuntu packages: `http://linux-mirror.liara.ir/repository/ubuntu`
  - Docker Hub: `https://docker.arvancloud.ir` (registry mirror)
  - npm: `https://npm.iranserver.com/repository/npm/`
  - Prisma engine binaries: downloaded externally (e.g. local Mac) and transferred via `scp`, since no working mirror was found for `binaries.prisma.sh`