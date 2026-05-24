# Isaac Sim WebRTC Docker

Run **NVIDIA Isaac Sim 5.1.0 in headless WebRTC streaming mode** inside Docker, with:

- **WebRTC streaming** — headless rendering via `runheadless.sh`, accessed from the Isaac Sim WebRTC Streaming Client
- **GPU isolation** — pin the container to a single GPU (device isolation)
- **Auto-restart** — `restart: unless-stopped` brings the container back on crash/error (optional autoheal for hangs)
- **Persistent state** — caches, assets, configs and data are bind-mounted to the host so they survive container recreation
- **Explicit port forwarding** — WebRTC port published on `0.0.0.0` (reachable over LAN / Tailscale; bypasses `ufw`)

See [`CLAUDE.md`](./CLAUDE.md) for the detailed (Korean) design notes.

## Quick start

```bash
# 1) (first time) create data dirs with correct permissions for the container user (uid 1234)
chmod +x bootstrap.sh && ./bootstrap.sh

# 2) prepare config
cp .env.example .env        # adjust GPU_DEVICE_ID / WEBRTC_PORT if needed

# 3) launch
docker compose up -d
docker compose logs -f      # first boot compiles shaders, takes a few minutes
```

### Connect

Use the **Isaac Sim WebRTC Streaming Client** (a separate NVIDIA client app). Enter the server address and connect on port **49100**:

- Same machine: `127.0.0.1`
- LAN: host LAN IP (e.g. `192.168.1.78`)
- Tailscale: host Tailscale IP (e.g. `100.81.108.32`)

The port is published as `0.0.0.0:49100` (tcp+udp), so it is reachable on every host interface.

## How it works

| Requirement | Mechanism |
|---|---|
| WebRTC streaming | `entrypoint: ./runheadless.sh` (`isaacsim.exp.full.streaming.kit`, `omni.kit.livestream.webrtc`); signal+media multiplexed on port **49100** |
| GPU isolation | `deploy.resources.reservations.devices.device_ids: ["1"]` exposes only one GPU (RTX 3090 has no MIG, so device isolation instead of a hard VRAM cap) |
| Auto-restart | `restart: unless-stopped` restarts on non-zero exit; `healthcheck` (curl on 49100) detects hangs; optional `docker-compose.autoheal.yml` restarts unhealthy containers |
| Persistent state | host `isaac-data/` bind-mounted to the Isaac Sim cache/data/log paths (HOME=`/isaac-sim`, uid 1234) |
| Port forwarding | bridge network + `ports: 0.0.0.0:49100:49100/tcp,udp`; Docker's iptables rules bypass `ufw` |

## Configuration (`.env`)

| Variable | Default | Description |
|---|---|---|
| `ISAAC_SIM_VERSION` | `5.1.0` | Isaac Sim image tag |
| `CONTAINER_NAME` | `isaac-sim-webrtc` | container name |
| `GPU_DEVICE_ID` | `1` | GPU index to pin (0 = display-attached, 1 = headless) |
| `DATA_ROOT` | `./isaac-data` | persistent data root |
| `WEBRTC_PORT` | `49100` | published WebRTC signal+media port (bound to 0.0.0.0) |

## Commands

| Action | Command |
|---|---|
| Start | `docker compose up -d` |
| Logs | `docker compose logs -f` |
| Status / health | `docker compose ps` |
| Restart | `docker compose restart` |
| Stop (no auto-restart) | `docker compose stop` |
| Remove (data kept) | `docker compose down` |
| Start with hang-recovery | `docker compose -f docker-compose.yml -f docker-compose.autoheal.yml up -d` |
| Check GPU usage | `nvidia-smi` |

## Troubleshooting

- **Container stays `unhealthy`**: the healthcheck curls `http://localhost:49100/` inside the container; if Isaac Sim hasn't finished booting (first boot ~2–3 min) it can stay `starting` until the WebRTC server is up.
- **Signaling works (HTTP 501) but no video**: some setups route media over an extra UDP port (e.g. `47998`); add `"47998:47998/udp"` to `ports:` in `docker-compose.yml`.
- **Permission errors writing cache**: ensure `isaac-data/` is writable by uid 1234 — rerun `bootstrap.sh` or `chmod -R 777 isaac-data`.
- **Want both GPUs**: set `GPU_DEVICE_ID` or change `device_ids` to `["0","1"]`.

## Notes

- A hard per-container VRAM (GB) limit is **not** possible on an RTX 3090 (no MIG; Docker has no VRAM cap option). The container pins one whole GPU instead.
- `PUBLIC_IP` is **not** read by Isaac Sim 5.1.0, so it is not used here.
